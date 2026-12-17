---
title: "台灣梅花鹿（meihualu）× PG 19 實戰（三）：30 分鐘逾時 Session 切分、跳出率與跨擴充聯動"
date: 2026-12-18T07:52:00+08:00
draft: false
tags: ["PostgreSQL 19", "meihualu", "台灣梅花鹿", "Session", "tstzrange"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/meihualu-hero.png"
  alt: "台灣梅花鹿 meihualu Session 切分與區間聯動"
---

在純 SQL 做 Session 切分（只要相鄰事件間隔超過 30 分鐘 = 1800 秒就切開新 Session），標準寫法需要兩層視窗函式：第一層 `lag(ts)` 算出時間差並標記 `is_new_session`，第二層再做 `SUM(is_new_session) OVER (...)` 累計編號，如果要算每個 Session 的停留秒數或跳出率，還得再包一層 `GROUP BY`。

`meihualu` 把這五個常用指標直接做成單趟 `O(n)`（未排序時 `O(n log n)`）的陣列函式：

- `meihualu_session_ids(ts, timeout_secs)`：回傳對應原陣列位置的 1-based Session 編號 `int4[]`（即使輸入時間戳亂序，回傳編號依然精確對應回原索引！）。
- `meihualu_session_count(ts, timeout_secs)`：直接算 Session 總數，在 2 萬使用者 × 25 事件單核實測只要 **11.32 ms**（純 SQL `170.92 ms`，**15.09×**）。
- `meihualu_session_durations(ts, timeout_secs)`：回傳每個 Session 的停留秒數 `float8[]`。
- `meihualu_session_bounce_rate(ts, timeout_secs)`：直接算出單一事件跳出率（0.0–1.0）。
- `meihualu_session_bounds(ts, timeout_secs)`：直接輸出每個 Session 的 `[start_ts, end_ts]` 為 PostgreSQL 原生 `tstzrange[]`！

## 與台灣藍鵲（`lanque`）無縫串接

正因為 `meihualu_session_bounds` 輸出標準 `tstzrange[]`，你可以直接把它交給同家族的台灣藍鵲（`lanque`）做區間運算——例如計算「使用者在系統維護時段內受影響的活躍 Session 重疊秒數」：

```sql
SELECT
    user_id,
    meihualu_session_count(ts_arr, 1800) AS sessions,
    round(meihualu_session_bounce_rate(ts_arr, 1800)::numeric, 3) AS bounce_rate,
    lanque_range_overlap_seconds(
        meihualu_session_bounds(ts_arr, 1800),
        ARRAY['[2025-06-01 02:00+08, 2025-06-01 03:00+08)'::tstzrange]
    ) AS impacted_seconds
FROM user_events_packed;
```

兩個擴充都不需要定義私有資料型別，只透過 PostgreSQL 原生 `tstzrange[]` 對話，這正是標準型別組合的威力。
