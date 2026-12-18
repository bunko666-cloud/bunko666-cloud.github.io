---
title: "台灣梅花鹿（meihualu）× PG 19 實戰（五）：一分鐘之內複製即跑的完整電商漏斗與路徑分析範例"
date: 2026-12-18T07:54:00+08:00
draft: false
tags: ["PostgreSQL 19", "meihualu", "台灣梅花鹿", "教學", "SQL"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/meihualu-hero.png"
  alt: "台灣梅花鹿 meihualu 一分鐘之內完整 SQL 範例"
---

想立刻在自己的 PostgreSQL 19 上體會 `meihualu` 的威力？下面這段腳本不需外部資料集，複製貼上進 `psql` 就能在一分鐘之內跑完「造資料 → 4 步漏斗 → Session 切分 → Top 路徑轉換 → 轉換耗時」整套流程：

```sql
CREATE EXTENSION IF NOT EXISTS meihualu;

WITH sample_users(user_id, ts_arr, ev_arr) AS (
    VALUES
    (101,
     ARRAY['2025-06-01 10:00+08','2025-06-01 10:02+08','2025-06-01 10:08+08','2025-06-01 10:15+08']::timestamptz[],
     ARRAY['view','cart','checkout','pay']),
    (102,
     ARRAY['2025-06-01 10:00+08','2025-06-01 10:03+08','2025-06-01 12:30+08','2025-06-01 12:35+08']::timestamptz[],
     ARRAY['view','view','cart','checkout']),
    (103,
     ARRAY['2025-06-01 11:00+08']::timestamptz[],
     ARRAY['view'])
)
SELECT
    user_id,
    meihualu_window_funnel(3600, ts_arr, ev_arr, ARRAY['view','cart','checkout','pay']) AS funnel_step,
    meihualu_funnel_step_times(3600, ts_arr, ev_arr, ARRAY['view','cart','checkout','pay']) AS step_secs,
    meihualu_session_count(ts_arr, 1800) AS sessions,
    meihualu_session_bounce_rate(ts_arr, 1800) AS bounce_rate,
    meihualu_path_compact(ts_arr, ev_arr, 10, true) AS journey,
    meihualu_time_between_events(ts_arr, ev_arr, 'view', 'pay', 'first') AS view_to_pay_secs
FROM sample_users
ORDER BY user_id;
```

執行後你會立刻看到：

- 使用者 `101` 在 15 分鐘內走完 4 步（`funnel_step = 4`、`step_secs = {0, 120, 480, 900}`、`view_to_pay_secs = 900`）。
- 使用者 `102` 因為 `10:03` 到 `12:30` 超過 1 小時漏斗視窗且超過 30 分鐘 Session 逾時，自動被判成 `funnel_step = 1`、`sessions = 2`，而 `journey` 乾淨壓縮為 `'view -> cart -> checkout'`。
- 使用者 `103` 只有一次事件，`sessions = 1`、`bounce_rate = 1.0`。

歡迎前往 [GitHub bunko666-cloud/meihualu](https://github.com/bunko666-cloud/meihualu) 取得 `v0.1.0` 原始碼，也歡迎到 [開源專案總覽](/projects/) 探索整個台灣野生動物 PostgreSQL 19 擴充家族！
