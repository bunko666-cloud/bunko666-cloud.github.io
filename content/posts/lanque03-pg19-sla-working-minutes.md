---
title: "台灣藍鵲（lanque）× PG 19 實戰（三）：SLA 工作分鐘數、午休扣除與跨時區到期時間"
date: 2026-12-18T07:32:00+08:00
draft: false
tags: ["PostgreSQL 19", "lanque", "台灣藍鵲", "SLA", "工時計算", "時區"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/lanque-hero.png"
  alt: "台灣藍鵲 lanque SLA 工時與到期時間計算"
---

客服工單、IT 事故回應與金融審核最常遇到兩個對偶問題：

1. **正向計算**：工單在 `start_ts` 建立、`end_ts` 結案，實際消耗了多少**工作分鐘數**？（扣除下班時間、午休 12:00–13:00、週末與國定假日，但計入週六補班日）
2. **反向推算**：工單在 `start_ts` 建立，SLA 承諾為 240 工作分鐘（4 小時），精確的**到期時間點（deadline）**是什麼時候？

純 SQL 勉強能靠 `generate_series` 硬算出正向分鐘數，但反向推算 `lanque_sla_add_minutes`（給定起點與工作分鐘數求精確 `timestamptz`）幾乎無法用單一標準 SQL 表達式寫乾淨，往往只能退回應用層迴圈或 PL/pgSQL。

## 4 個 SLA 函式實戰範例

```sql
WITH cal AS (
    SELECT lanque_tw_holidays(2025) AS h,
           lanque_tw_makeup_days(2025) AS m
)
SELECT
    -- 1) 週五 11:30 建單、週一 10:15 結案（09:00-18:00，午休 12:00-13:00）
    --    週五上午 30 分 + 週五下午 300 分 + 週一上午 75 分 = 405.0 分鐘
    lanque_sla_minutes(
        '2025-03-07 11:30:00+08', '2025-03-10 10:15:00+08',
        '09:00', '18:00', '12:00', '13:00',
        cal.h, cal.m, 'Asia/Taipei'
    ) AS elapsed_mins,

    -- 2) 週五 16:30 建單，SLA 240 分鐘 -> 週五用掉 90 分，週一 09:00 再走 150 分 = 11:30
    lanque_sla_add_minutes(
        '2025-03-07 16:30:00+08', 240,
        '09:00', '18:00', '12:00', '13:00',
        cal.h, cal.m, 'Asia/Taipei'
    ) AS sla_deadline,

    -- 3) 判斷 12:30 是否為工作時間（午休中 -> false）
    lanque_is_working_time(
        '2025-03-07 12:30:00+08',
        '09:00', '18:00', '12:00', '13:00',
        cal.h, cal.m, 'Asia/Taipei'
    ) AS working_at_lunch,

    -- 4) 若 SLA 上限為 360 分鐘，逾時幾分鐘？（405 - 360 = 45.0）
    lanque_sla_breach_minutes(
        '2025-03-07 11:30:00+08', '2025-03-10 10:15:00+08', 360,
        '09:00', '18:00', '12:00', '13:00',
        cal.h, cal.m, 'Asia/Taipei'
    ) AS breach_mins
FROM cal;
```

若公司沒有午休扣除需求，只要把 `lunch_start` 與 `lunch_end` 傳成 `NULL` 即可。

## 固定偏移時區 `O(1)` 快路徑與 DST 支援

台灣（`Asia/Taipei`）、日本（`Asia/Tokyo`）、新加坡（`Asia/Singapore`）、香港（`Asia/Hong_Kong`）、UTC 等沒有日光節約時間的時區，每一天固定都是 86,400 秒。`lanque` 對這些常見固定偏移時區直接走整數快路徑：

- 把 `start_ts`、`end_ts` 轉為本地日期與當日微秒，頭尾兩天計算與 `[work_start, lunch_start)` 和 `[lunch_end, work_end)` 的重疊微秒數。
- 中間所有完整天數直接呼叫 `O(1)` 的 `business_days_between`，乘上單日有效工作微秒數即可，**完全不需逐日迴圈**，即使工單跨度長達一年也能在微秒等級算完。
- 遇到具夏令時間（DST）的時區（如 `America/New_York`、`Europe/London`），自動回退到 `chrono-tz` 的逐日精確轉換，並已通過 Python `zoneinfo` 跨春季跳時與秋季重疊時段的 Oracle 驗證（`max_abs_err = 0.000e+00`）。

在 5 萬筆獨立工單實測中，`lanque_sla_minutes` 僅需 **21.58 ms**，比純 SQL 的 **211.24 ms** 快了 **9.79×**。
