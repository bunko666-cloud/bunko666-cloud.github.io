---
title: "台灣梅花鹿（meihualu）× PG 19 實戰（二）：ClickHouse 風格 windowFunnel 四種模式與多期留存分析"
date: 2026-12-18T07:51:00+08:00
draft: false
tags: ["PostgreSQL 19", "meihualu", "台灣梅花鹿", "windowFunnel", "留存分析", "漏斗"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/meihualu-hero.png"
  alt: "台灣梅花鹿 meihualu windowFunnel 與留存分析"
---

事件漏斗（`windowFunnel`）最棘手的地方在於「滑動時間視窗」與「重複重啟」：使用者可能在早上 09:00 點了 `view` 沒下單，下午 14:00 又點了 `view` 並在 14:15 完成 `cart → checkout → pay`。如果只拿第一次 `view` 當起點，下午這筆完美轉換就會因為超過 1 小時視窗而被錯判失敗！

`meihualu_window_funnel` 採用與 ClickHouse 同源的動態規劃狀態機：對每個漏斗階段 `k` 維護「能有效抵達階段 `k` 的**最晚起點時間戳**」，單趟 `O(n)` 掃描就能在任意重啟與雜訊事件中找出最大達成步數，並完整支援 4 種實務模式：

- `'default'`：標準漏斗，允許中間穿插其他非漏斗事件或同步驟事件。
- `'strict_order'`：嚴格順序，漏斗步驟之間若插進其他非預期的漏斗步驟即中斷該鏈。
- `'strict_deduplication'`：去重模式，同一步驟在尚未推進前重複出現即重置。
- `'strict_increase'`：時間戳必須嚴格遞增（`t[k] > t[k-1]`），排除同微秒併發事件。

## 實戰 SQL：漏斗人數、階段耗時與 7 日留存一次算完

```sql
WITH user_funnel AS (
    SELECT
        user_id,
        meihualu_window_funnel(
            3600, ts_arr, ev_arr,
            ARRAY['view', 'cart', 'checkout', 'pay'],
            'default'
        ) AS max_step,
        meihualu_funnel_step_times(
            3600, ts_arr, ev_arr,
            ARRAY['view', 'cart', 'checkout', 'pay']
        ) AS step_secs,
        meihualu_retention(
            ts_arr, ev_arr, 'view', 'pay', 86400, 7
        ) AS d0_to_d6_ret
    FROM user_events_packed
)
SELECT
    meihualu_funnel_counts(4, array_agg(max_step)) AS funnel_users_by_step,
    round(avg(step_secs[4])::numeric, 1) AS avg_view_to_pay_secs
FROM user_funnel;
```

當事件名稱已編碼成整數（`int4[]`）時，改呼叫 `meihualu_window_funnel_i32` 可完全省去字串比對開銷——在 50 萬筆事件單核實測中僅需 **28.09 ms**，比純 SQL 四層 CTE（**611.09 ms**）快了 **21.76×**。
