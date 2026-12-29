---
title: "台灣藍鵲（lanque）× PG 19 實戰（二）：台灣連假、週六補班日與 O(1) 營業日曆設計"
date: 2026-12-18T07:31:00+08:00
draft: false
tags: ["PostgreSQL 19", "lanque", "台灣藍鵲", "營業日曆", "台灣假日", "補班日"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/lanque-hero.png"
  alt: "台灣藍鵲 lanque 營業日曆與補班日設計"
---

台灣企業系統做帳務結算、票據交割或出貨日預估時，最容易踩到的兩個地雷就是**彈性放假**與**週六補班日**。單靠 `EXTRACT(ISODOW FROM d) < 6` 永遠不夠：2025 年 1 月 25 日到 2 月 2 日是春節連假，而 2 月 8 日星期六卻是正常上班的補班日；如果只維護一張假日黑名單，週六補班日就會被當成休假跳過。

`lanque` 的營業日模型採用清晰的三層判定規則：

1. 先檢查日期是否在 `holidays`（國定假日／特休黑名單）中：若在，一律非營業日。
2. 再檢查日期是否在 `makeup_days`（補班日白名單）中：若在，一律視為營業日。
3. 否則依週一至週五（`ISODOW ∈ {1..5}`）為營業日，週六、日為非營業日。

同時內建 `lanque_tw_holidays(year)` 與 `lanque_tw_makeup_days(year)`（涵蓋 2024–2027 年台灣行事曆），也可以隨時傳入公司自訂的 `date[]` 陣列，或是直接用 `||` 串接多年度假日。

## 8 個營業日曆函式一次看懂

```sql
WITH cal AS (
    SELECT lanque_tw_holidays(2025) AS h,
           lanque_tw_makeup_days(2025) AS m
)
SELECT
    -- 2025/01/24 加 1 個營業日 -> 直接跨過整個春節連假，落在 2025-02-03
    lanque_add_business_days('2025-01-24', 1, cal.h, cal.m) AS after_cny,
    -- 2025/02/07 (週五) 加 1 個營業日 -> 落在 2025-02-08 (週六補班日!)
    lanque_add_business_days('2025-02-07', 1, cal.h, cal.m) AS hits_makeup_sat,
    -- 2025/01/24 到 2025/02/10 的營業日數 (閉區間 [d1, d2]，起訖兩天都算)
    lanque_business_days_between('2025-01-24', '2025-02-10', cal.h, cal.m) AS biz_days,
    -- 2025 年 2 月最後一個營業日 (2/28 和平紀念日，所以是 2/27)
    lanque_month_end_business_day(2025, 2, cal.h, cal.m) AS feb_month_end
FROM cal;
```

## 為什麼能比 `generate_series` 快 46.22×？

純 SQL 寫 `lanque_business_days_between(d1, d2, h, m)` 時，必須對每一列 `generate_series(d1, d2, '1 day')` 展開成數十到數百列再逐列比對陣列。`lanque` 則在 Rust 裡直接用整數除法算掉所有完整週數：

- 任意兩個 PostgreSQL `DATE`（內部就是自 `2000-01-01` 起的 `i32` 天數）之間，總天數 `span = d2 - d1 + 1`（起訖兩天都算）。
- 完整週數 `full_weeks = span / 7` 直接貢獻 `full_weeks × 5` 個平日，剩下最多 6 天直接用模運算計算，完全不需要逐日迴圈。
- 假日與補班日則放入堆疊緩衝區 `DateBuf`（最多 64 筆零堆積配置，超過才回退 `Vec`），再依排序後的陣列一次掃描扣掉落在區間內的平日假日、加上落在區間內的週末補班日。

在 5 萬組跨 2024–2026、區間 5–131 天的不重複日期實測中，`lanque_business_days_between` 只花 **18.90 ms**，純 SQL 則需要 **873.32 ms**，加速比達 **46.22×**，且 5 萬筆總和 Checksum 與純 SQL 完全一致。
