---
title: "雲豹 × PG 19（三）：冷鏈倉儲與主機 SLO——超過 8°C 幾分鐘？停機幾次、斷訊時間算誰的？"
date: 2026-12-17T10:20:04+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "時序資料", "冷鏈", "SLO", "Rust", "pgrx"]
description: "疫苗倉稽核問「這批貨超過 8°C 幾分鐘」，維運月報問「主機停機幾次、監控斷線那半小時算不算可用」。用雲豹（yunbao v0.4.0）的 time_in_range、bucket_time_in_range、state_duration 與 state_episodes，在 PostgreSQL 19 算出誠實的答案。"
cover:
  image: "/images/posts/yunbao03-pg19-cold-chain-host-slo/yunbao-hero.png"
  alt: "雲豹（yunbao）PostgreSQL 19 時序擴充：冷鏈超標時數與主機 SLO"
---

> **雲豹（yunbao）× PG 19 時序實戰** 系列第 3 篇（[上一篇：PostgreSQL 沒有原生 ASOF JOIN？](/posts/yunbao02-pg19-asof-join-resample/)）。
> 本篇所有 SQL 皆在 **Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + [yunbao v0.4.0](https://github.com/bunko666-cloud/yunbao)** 上實跑驗證。

## 「這批疫苗到底超過 8°C 幾分鐘？」——一個讓品保主管皺眉的早上

週一早上，冷鏈倉的品保主管收到藥廠的稽核信：**「請提供疫苗在倉內溫度高於 8°C 的累計分鐘數。」**

溫度探棒每 30 分鐘回報一次。工程師第一版 SQL 很直覺：

```sql
SELECT count(*) * 30 FROM fridge_log WHERE temp_c >= 8;
```

品保主管看了一眼就搖頭，因為這份數字有三個問題：

1. **超標很少剛好發生在回報那一刻**：溫度從 10°C 慢慢降回 6°C，真正跌回 8°C 的時間點落在兩筆讀數中間。只數「讀數 ≥ 8」的筆數，會把升溫與降溫的半段時間算錯。
2. **把讀數當成階梯，會高估或低估**：如果假設「下一筆讀數出現前一直維持前一筆溫度」，等於假設溫度是瞬間跳變的；實際上多數環境是漸變的。
3. **探棒離線的那一小時算誰的？** 如果報表寫「0 分鐘超標」，稽核員會問：你怎麼知道那段時間沒超標？

同一天，維運團隊的月報也遇到類似的尷尬：主機監控在凌晨 `00:20` 到 `00:50` 斷訊了 30 分鐘。報表把這段時間沿用最後一筆 `UP`，算出可用率 **91.7%**。主管只問了一句：**「那半小時，你其實不知道它是 UP 還是 DOWN 吧？」**

## 先看結論（白話版）

雲豹 `v0.4.0` 把「持續多久」這件事做成四個函式：

1. **`time_in_range(state, lower, upper, method, max_gap, unit)`**：算出數值落在門檻區間內的總時間。`linear` 會算出溫度真正穿越門檻的那一刻（例如 09:15），`locf` 則把每筆讀數當成階梯。
2. **`bucket_time_in_range(...)`**：同樣的計算逐小時（或任意寬度）拆開，並回報每桶的 `gap_seconds` 與 `status`，讓「沒資料」不會被寫成「0 分鐘超標」。
3. **`state_duration(state, max_gap, unit)`**：統計每個離散狀態（`UP` / `DOWN`…）的持續時間與占比；心跳間隔超過 `max_gap` 的空窗，誠實歸入 `is_unknown = true`、`state = NULL`。
4. **`state_episodes(state, max_gap, unit)`**：把連續相同狀態合併成一段一段事件，列出起訖時間，方便回答「停機幾次、每次從幾點到幾點」。

---

## 硬核實測：在 PostgreSQL 19.0 + yunbao 0.4.0 上跑過四種情境

以下皆在 **Rocky Linux 10.3（x86_64）**、**PostgreSQL 19.0**、**yunbao 0.4.0** 執行驗證（時區 `Asia/Taipei`）。

### 實測一：超過 8°C 幾分鐘？`linear` 45 分鐘 vs `locf` 60 分鐘

疫苗倉探棒在 `08:00`～`10:00` 依序回報 **6 → 8 → 10 → 6 → 5°C**：

```sql
WITH vaccine(ts, temp_c) AS (
  VALUES
    ('2026-12-17 08:00+08'::timestamptz,  6.0::float8),
    ('2026-12-17 08:30+08',              8.0),
    ('2026-12-17 09:00+08',             10.0),
    ('2026-12-17 09:30+08',              6.0),
    ('2026-12-17 10:00+08',              5.0)
),
ss AS (SELECT yunbao.series_agg(ts, temp_c) AS st FROM vaccine)
SELECT yunbao.time_in_range(st, 8.0, NULL, 'linear', NULL, '1 minute') AS over8_linear_min,
       yunbao.time_in_range(st, 8.0, NULL, 'locf',   NULL, '1 minute') AS over8_locf_min,
       yunbao.time_in_range(st, 2.0, 8.0,  'linear', NULL, '1 minute') AS in_2_8_linear_min
FROM ss;
```

實測輸出：

| over8_linear_min | over8_locf_min | in_2_8_linear_min |
| ---: | ---: | ---: |
| 45 | 60 | 75 |

解讀：

- **`linear` = 45 分鐘**：`08:30` 讀到剛好 8°C，之後升到 `09:00` 的 10°C，這 30 分鐘都在 8°C 以上；`09:00` 到 `09:30` 由 10°C 降回 6°C，直線在 **09:15** 穿過 8°C，所以只算 15 分鐘。合計 45 分鐘。
- **`locf` = 60 分鐘**：階梯法把 `09:00` 的 10°C 一路維持到 `09:30`，多算了 15 分鐘。
- **守恆檢查**：`linear` 下「≥ 8°C」45 分鐘加上「2～8°C」75 分鐘，正好等於兩小時共 120 分鐘。

門檻是含邊界的：`lower => 8` 代表 `v >= 8`，所以 `08:30` 剛好 8°C 也算在超標內。

---

### 實測二：逐小時拆解，順便看探棒離線的那一小時

先看原本兩小時的逐小時結果：

```sql
WITH vaccine(ts, temp_c) AS (
  VALUES
    ('2026-12-17 08:00+08'::timestamptz,  6.0::float8),
    ('2026-12-17 08:30+08',              8.0),
    ('2026-12-17 09:00+08',             10.0),
    ('2026-12-17 09:30+08',              6.0),
    ('2026-12-17 10:00+08',              5.0)
),
ss AS (SELECT yunbao.series_agg(ts, temp_c) AS st FROM vaccine)
SELECT to_char(b.bucket_start, 'HH24:MI') || '-' || to_char(b.bucket_end, 'HH24:MI') AS hour_slot,
       b.duration AS over8_min, b.covered_seconds, b.gap_seconds, b.readings, b.status
FROM ss,
LATERAL yunbao.bucket_time_in_range(ss.st, '2026-12-17 08:00+08', '2026-12-17 10:00+08', '1 hour',
                                   8.0, NULL, 'linear', NULL, '1 minute') b
ORDER BY b.bucket_start;
```

實測輸出：

| hour_slot | over8_min | covered_seconds | gap_seconds | readings | status |
| --- | ---: | ---: | ---: | ---: | --- |
| 08:00-09:00 | 30 | 3600 | 0 | 2 | ok |
| 09:00-10:00 | 15 | 3600 | 0 | 2 | ok |

兩桶合計 `30 + 15 = 45` 分鐘，與實測一的總數完全一致。

接著假設 `10:00` 之後探棒離線一小時，`11:00` 恢復時讀到 9°C，並設定 `max_gap => '30 minutes'`：

```sql
WITH vaccine(ts, temp_c) AS (
  VALUES
    ('2026-12-17 08:00+08'::timestamptz,  6.0::float8),
    ('2026-12-17 08:30+08',              8.0),
    ('2026-12-17 09:00+08',             10.0),
    ('2026-12-17 09:30+08',              6.0),
    ('2026-12-17 10:00+08',              5.0),
    -- 10:00 ~ 11:00 溫度探棒離線 60 分鐘
    ('2026-12-17 11:00+08',              9.0),
    ('2026-12-17 11:30+08',              9.0)
),
ss AS (SELECT yunbao.series_agg(ts, temp_c) AS st FROM vaccine)
SELECT to_char(b.bucket_start, 'HH24:MI') || '-' || to_char(b.bucket_end, 'HH24:MI') AS hour_slot,
       b.duration AS over8_min, b.covered_seconds, b.gap_seconds, b.readings, b.status
FROM ss,
LATERAL yunbao.bucket_time_in_range(ss.st, '2026-12-17 08:00+08', '2026-12-17 12:00+08', '1 hour',
                                   8.0, NULL, 'linear', '30 minutes', '1 minute') b
ORDER BY b.bucket_start;
```

實測輸出：

| hour_slot | over8_min | covered_seconds | gap_seconds | readings | status |
| --- | ---: | ---: | ---: | ---: | --- |
| 08:00-09:00 | 30 | 3600 | 0 | 2 | ok |
| 09:00-10:00 | 15 | 3600 | 0 | 2 | ok |
| 10:00-11:00 | *(NULL)* | 0 | 3600 | 1 | no_data |
| 11:00-12:00 | 30 | 1800 | 0 | 2 | partial |

`10:00`～`11:00` 的離線超過 30 分鐘上限，這一段不會被當成「維持 5°C」或「慢慢升到 9°C」，而是 `duration = NULL`、`gap_seconds = 3600`、`status = 'no_data'`。稽核報表可以誠實寫「此小時無有效監測資料」，而不是「0 分鐘超標」。`11:00-12:00` 只有前半小時有讀數（`11:30` 之後沒有資料），所以標成 `partial`。

---

### 實測三：主機 SLO——斷訊的 30 分鐘，`state_duration` 不替你假裝知道

主機每 10 分鐘送一次心跳：`00:00`、`00:10`、`00:20` 都是 `UP`；`00:20` 之後監控斷訊，直到 `00:50` 恢復仍是 `UP`；`00:55` 變成 `DOWN`，`01:00` 回到 `UP`。

```sql
WITH host(ts, st) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 'UP'),
    ('2026-12-17 00:10+08',              'UP'),
    ('2026-12-17 00:20+08',              'UP'),
    -- 00:20 ~ 00:50 監控斷訊 30 分鐘
    ('2026-12-17 00:50+08',              'UP'),
    ('2026-12-17 00:55+08',              'DOWN'),
    ('2026-12-17 01:00+08',              'UP')
),
hs AS (SELECT yunbao.state_agg(ts, st) AS s FROM host)
SELECT 'no max_gap' AS guard, coalesce(d.state, '(unknown)') AS state,
       d.is_unknown, d.duration AS seconds, round((d.pct * 100)::numeric, 1) AS pct
FROM hs, LATERAL yunbao.state_duration(hs.s, NULL, '1 second') d
UNION ALL
SELECT 'max_gap 15m', coalesce(d.state, '(unknown)'),
       d.is_unknown, d.duration, round((d.pct * 100)::numeric, 1)
FROM hs, LATERAL yunbao.state_duration(hs.s, '15 minutes', '1 second') d
ORDER BY 1 DESC, 3, 2;
```

實測輸出：

| guard | state | is_unknown | seconds | pct |
| --- | --- | --- | ---: | ---: |
| no max_gap | DOWN | f | 300 | 8.3 |
| no max_gap | UP | f | 3300 | 91.7 |
| max_gap 15m | DOWN | f | 300 | 8.3 |
| max_gap 15m | UP | f | 1500 | 41.7 |
| max_gap 15m | *(NULL)* | t | 1800 | 50.0 |

- 不設 `max_gap` 時，`00:20`～`00:50` 被沿用成 `UP`，可用率看起來是 **91.7%**。
- 設 `max_gap => '15 minutes'` 後，這 30 分鐘（**1800 秒，占 50.0%**）被列為 `is_unknown = true`、`state = NULL`，`UP` 只剩 1500 秒（41.7%）。

這裡有個實務細節：**`max_gap` 必須大於正常心跳間隔**。心跳每 10 分鐘一次，上限設 15 分鐘很合理；但如果心跳只在 `00:00`、`00:20` 出現、相隔 20 分鐘，這段正常間隔本身也會超過 15 分鐘而被算成未知。

---

### 實測四：停機幾次、從幾點到幾點？`state_episodes`

```sql
WITH host(ts, st) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 'UP'),
    ('2026-12-17 00:10+08',              'UP'),
    ('2026-12-17 00:20+08',              'UP'),
    -- 00:20 ~ 00:50 監控斷訊 30 分鐘
    ('2026-12-17 00:50+08',              'UP'),
    ('2026-12-17 00:55+08',              'DOWN'),
    ('2026-12-17 01:00+08',              'UP')
),
hs AS (SELECT yunbao.state_agg(ts, st) AS s FROM host)
SELECT coalesce(e.state, '(unknown)') AS state, e.is_unknown,
       to_char(e.start_ts, 'HH24:MI') AS start_t, to_char(e.end_ts, 'HH24:MI') AS end_t,
       e.duration AS seconds, e.readings
FROM hs, LATERAL yunbao.state_episodes(hs.s, '15 minutes', '1 second') e
ORDER BY e.start_ts;
```

實測輸出：

| state | is_unknown | start_t | end_t | seconds | readings |
| --- | --- | --- | --- | ---: | ---: |
| UP | f | 00:00 | 00:20 | 1200 | 2 |
| *(NULL)* | t | 00:20 | 00:50 | 1800 | 1 |
| UP | f | 00:50 | 00:55 | 300 | 1 |
| DOWN | f | 00:55 | 01:00 | 300 | 1 |

這張表直接回答月報的問題：這一小時內確認的停機有 **1 次**（`00:55`～`01:00`，300 秒），另外有一段 **`00:20`～`00:50` 的未知區間**（1800 秒）。把事件段加總：`UP` 1200 + 300 = 1500 秒、`DOWN` 300 秒、未知 1800 秒，和實測三的 `state_duration` 完全一致。

至於斷訊那 30 分鐘「算誰的」，雲豹不替你決定：它只負責把「不知道」獨立列出來。要算進不可用、排除在分母外，或要求監控供應商補資料，由 SLA 合約決定。

## 小結與下一篇預告

「超過幾分鐘」「停機幾次」看似只是加總，真正難的是**邊界怎麼切、斷訊怎麼算**。雲豹用 `linear` 找出真正穿越門檻的時刻，並在資料中斷超過 `max_gap` 時，用 `NULL` 與 `is_unknown = true` 誠實標示，讓稽核與 SLO 報表不必在「假裝正常」和「手寫一堆補洞邏輯」之間二選一。

下一篇換一個完全不同的陷阱：**64 位元網卡計數器與 `pg_stat_database`——為什麼 `float8` 會在 2^53 之後悄悄算錯？**

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。*
