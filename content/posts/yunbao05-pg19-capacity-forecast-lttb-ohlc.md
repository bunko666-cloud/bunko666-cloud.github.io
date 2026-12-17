---
title: "雲豹 × PG 19（五）：容量預測與戰情室圖表——磁碟每天長幾 GB、LTTB 降採樣不漏尖峰、桶內 OHLC 與時間加權標準差"
date: 2026-12-17T10:22:09+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "時序資料", "容量規劃", "LTTB", "OHLC", "Rust", "pgrx"]
description: "磁碟還能撐幾天？戰情室圖表縮成 12 個點後尖峰不見了？每小時平均把瞬間飆高抹平了？用雲豹（yunbao v0.4.0）的 linear_trend、predict_at、lttb、bucket_ohlc 與 time_weighted_stats，在 PostgreSQL 19 直接回答。"
cover:
  image: "/images/posts/yunbao05-pg19-capacity-forecast-lttb-ohlc/yunbao-hero.png"
  alt: "雲豹（yunbao）PostgreSQL 19 時序擴充：容量預測與戰情室圖表"
---

> **雲豹（yunbao）× PG 19 時序實戰** 系列第 5 篇（[上一篇：64 位元網卡計數器與 pg_stat_database](/posts/yunbao04-pg19-64bit-counter-pg-stat/)）。
> 本篇所有 SQL 皆在 **Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + [yunbao v0.4.0](https://github.com/bunko666-cloud/yunbao)** 上實跑驗證。

## 週五下午，三個問題同時丟進維運群組

週五下午，維運群組一口氣出現三個問題：

1. **容量**：「資料庫主機的資料碟 500 GB，照這個速度長下去，什麼時候會滿？」每天午夜有一筆用量紀錄，但數字有時一天多 7 GB、有時多 12 GB，用最後兩天相減估出來的答案每天都不一樣。
2. **戰情室大螢幕**：「一天 1440 個點畫在一面牆上太密，縮成十幾個點之後，凌晨那根 CPU 尖峰就不見了。」有人用「每 N 筆取一筆」，剛好把尖峰跳過去。
3. **延遲報表**：「每小時平均延遲都很漂亮，但使用者一直抱怨偶爾很慢。」平均值把一小時裡的最高點抹平了；而且感測器取樣間隔不固定，直接對讀數做標準差，取樣密的時段權重就比較大。

## 先看結論（白話版）

1. **`linear_trend` + `predict_at`**：對整段歷史做最小平方直線擬合，得到「每天長幾 GB」與擬合優度 `r2`，再推算未來任一天的用量。
2. **`lttb`**：Largest-Triangle-Three-Buckets 降採樣，把大量點縮成指定數量，同時保留頭尾與視覺上最突出的尖峰、低點。
3. **`bucket_ohlc`**：每個時間桶回傳開盤、最高、最低、收盤，空桶明確標成 `status = 'empty'`，不會偷偷補值。
4. **`time_weighted_stats`**：依「持續時間」加權計算平均與標準差，支援 `linear` / `locf`，超過 `max_gap` 的斷訊另外計入 `gap_seconds`。

---

## 硬核實測：在 PostgreSQL 19.0 + yunbao 0.4.0 上跑過四種情境

以下皆在 **Rocky Linux 10.3（x86_64）**、**PostgreSQL 19.0**、**yunbao 0.4.0** 執行驗證（時區 `Asia/Taipei`）。

### 實測一：磁碟每天長幾 GB？什麼時候到 500 GB？

12 月 10 日到 16 日，每天午夜的資料碟用量（GB）：

```sql
WITH disk(ts, used_gb) AS (
  VALUES
    ('2026-12-10 00:00+08'::timestamptz, 412.0::float8),
    ('2026-12-11 00:00+08',              419.5),
    ('2026-12-12 00:00+08',              431.0),
    ('2026-12-13 00:00+08',              437.5),
    ('2026-12-14 00:00+08',              450.0),
    ('2026-12-15 00:00+08',              456.5),
    ('2026-12-16 00:00+08',              469.0)
),
ss AS (SELECT yunbao.series_agg(ts, used_gb) AS st FROM disk)
SELECT round(t.slope::numeric, 4) AS gb_per_day,
       round(t.intercept::numeric, 4) AS intercept_gb,
       round(t.r2::numeric, 6) AS r2,
       t.n,
       to_char(t.origin_ts, 'YYYY-MM-DD HH24:MI') AS origin_ts,
       round(yunbao.predict_at(ss.st, '2026-12-23 00:00+08')::numeric, 2) AS forecast_1223_gb,
       round(yunbao.predict_at(ss.st, '2026-12-30 00:00+08')::numeric, 2) AS forecast_1230_gb,
       round(((500 - yunbao.predict_at(ss.st, '2026-12-16 00:00+08')) / t.slope)::numeric, 2) AS days_from_1216_to_500gb
FROM ss, LATERAL yunbao.linear_trend(ss.st, '1 day') t;
```

實測輸出：

| gb_per_day | intercept_gb | r2 | n | origin_ts | forecast_1223_gb | forecast_1230_gb | days_from_1216_to_500gb |
| ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: |
| 9.4286 | 411.0714 | 0.994918 | 7 | 2026-12-10 00:00 | 533.64 | 599.64 | 3.43 |

- 七天資料擬合出每天約 **9.43 GB** 的成長，`r2 = 0.994918`，代表直線幾乎完全貼合。
- 12 月 23 日預測 **533.64 GB**、12 月 30 日 **599.64 GB**，都已超過 500 GB。
- 以 12 月 16 日的擬合值 467.64 GB 起算，距離 500 GB 還有 `(500 − 467.64) / 9.4286 ≈ 3.43` 天，也就是大約 **12 月 19 日**就會碰到上限。

直線外推只適合短期趨勢；如果中途有大量刪除或擴充，應該重新擬合。

---

### 實測二：`lttb` 縮成 12 個點，尖峰與低點都還在

模擬 100 分鐘、每分鐘一筆的 CPU 曲線，在第 33 分鐘插入一根 95 的尖峰，第 71 分鐘插入一個 −40 的低點：

```sql
WITH raw AS (
  SELECT '2026-12-17 00:00:00+08'::timestamptz + make_interval(mins => i) AS ts,
         CASE WHEN i = 33 THEN 95.0::float8
              WHEN i = 71 THEN -40.0
              ELSE (10.0 + sin(i / 5.0)) END AS cpu
  FROM generate_series(0, 99) i
),
ss AS (SELECT yunbao.series_agg(ts, cpu) AS st FROM raw)
SELECT 'raw 100 points' AS series, count(*) AS points, max(cpu) AS max_cpu, min(cpu) AS min_cpu,
       to_char(min(ts), 'HH24:MI') AS first_t, to_char(max(ts), 'HH24:MI') AS last_t
FROM raw
UNION ALL
SELECT 'lttb 12 points', count(*), max(l.val), min(l.val), to_char(min(l.ts), 'HH24:MI'), to_char(max(l.ts), 'HH24:MI')
FROM ss, LATERAL yunbao.lttb(ss.st, 12) l;
```

實測輸出：

| series | points | max_cpu | min_cpu | first_t | last_t |
| --- | ---: | ---: | ---: | --- | --- |
| raw 100 points | 100 | 95 | -40 | 00:00 | 01:39 |
| lttb 12 points | 12 | 95 | -40 | 00:00 | 01:39 |

縮成 12 點後，最大值仍是 **95**、最小值仍是 **−40**，頭尾時間也維持 00:00 與 01:39。

看看 `lttb` 實際挑了哪些點：

```sql
WITH raw AS (
  SELECT '2026-12-17 00:00:00+08'::timestamptz + make_interval(mins => i) AS ts,
         CASE WHEN i = 33 THEN 95.0::float8
              WHEN i = 71 THEN -40.0
              ELSE (10.0 + sin(i / 5.0)) END AS cpu
  FROM generate_series(0, 99) i
),
ss AS (SELECT yunbao.series_agg(ts, cpu) AS st FROM raw)
SELECT to_char(l.ts, 'HH24:MI') AS t, round(l.val::numeric, 2) AS cpu
FROM ss, LATERAL yunbao.lttb(ss.st, 12) l
ORDER BY l.ts;
```

實測輸出：

| t | cpu |
| --- | ---: |
| 00:00 | 10.00 |
| 00:08 | 11.00 |
| 00:19 | 9.39 |
| 00:29 | 9.54 |
| 00:33 | 95.00 |
| 00:40 | 10.99 |
| 00:54 | 9.02 |
| 01:08 | 10.86 |
| 01:11 | -40.00 |
| 01:19 | 9.91 |
| 01:29 | 9.13 |
| 01:39 | 10.81 |

對照「每 9 筆取 1 筆」的簡單抽樣（同樣得到 12 點）：

```sql
WITH raw AS (
  SELECT i, '2026-12-17 00:00:00+08'::timestamptz + make_interval(mins => i) AS ts,
         CASE WHEN i = 33 THEN 95.0::float8
              WHEN i = 71 THEN -40.0
              ELSE (10.0 + sin(i / 5.0)) END AS cpu
  FROM generate_series(0, 99) i
)
SELECT count(*) AS points, max(cpu) AS max_cpu, min(cpu) AS min_cpu
FROM raw WHERE i % 9 = 0;
```

實測輸出：

| points | max_cpu | min_cpu |
| ---: | ---: | ---: |
| 12 | 10.973847630878195 | 9.019063769933508 |

固定間隔抽樣的最大值只有約 10.97、最小值約 9.02，尖峰和低點都被跳過了。畫在大螢幕上，看起來就像什麼事都沒發生。

---

### 實測三：`bucket_ohlc` 讓每小時的最高、最低不被平均抹平

API 延遲（毫秒）在 09 點有四筆，10 點完全沒有資料，11 點只有一筆：

```sql
WITH latency(ts, ms) AS (
  VALUES
    ('2026-12-17 09:02+08'::timestamptz, 120.0::float8),
    ('2026-12-17 09:15+08',              180.0),
    ('2026-12-17 09:31+08',               95.0),
    ('2026-12-17 09:48+08',              140.0),
    ('2026-12-17 11:10+08',              210.0)
),
ss AS (SELECT yunbao.series_agg(ts, ms) AS st FROM latency)
SELECT to_char(b.bucket_start, 'HH24:MI') || '-' || to_char(b.bucket_end, 'HH24:MI') AS hour_slot,
       b.open, b.high, b.low, b.close, b.readings, b.status
FROM ss, LATERAL yunbao.bucket_ohlc(ss.st, '2026-12-17 09:00+08', '2026-12-17 12:00+08', '1 hour') b
ORDER BY b.bucket_start;
```

實測輸出：

| hour_slot | open | high | low | close | readings | status |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| 09:00-10:00 | 120 | 180 | 95 | 140 | 4 | ok |
| 10:00-11:00 | *(NULL)* | *(NULL)* | *(NULL)* | *(NULL)* | 0 | empty |
| 11:00-12:00 | 210 | 210 | 210 | 210 | 1 | ok |

09 點的四筆平均是 133.75 ms，看起來不差；但 `high = 180` 直接告訴你這一小時曾經衝到 180 ms。10 點沒有任何讀數，整列是 `NULL` 且 `status = 'empty'`，圖表可以留白，而不是畫成 0。

---

### 實測四：`time_weighted_stats`——取樣疏密不同時，用「時間」而不是「筆數」加權

某個環境溫度：`00:00`、`00:10` 是 20°C，`00:20`、`00:30` 是 26°C；接著 `00:30` 到 `01:30` 斷訊一小時，`01:30`、`01:40` 恢復為 22°C。

```sql
WITH temp(ts, temp_c) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 20.0::float8),
    ('2026-12-17 00:10+08',              20.0),
    ('2026-12-17 00:20+08',              26.0),
    ('2026-12-17 00:30+08',              26.0),
    ('2026-12-17 01:30+08',              22.0),
    ('2026-12-17 01:40+08',              22.0)
),
ss AS (SELECT yunbao.series_agg(ts, temp_c) AS st FROM temp)
SELECT m.method,
       round(s.twa::numeric, 3) AS twa,
       round(s.stddev::numeric, 3) AS tw_stddev,
       s.min_val, s.max_val, s.open_val, s.close_val,
       s.covered_seconds, s.gap_seconds, s.readings
FROM ss,
LATERAL (VALUES ('linear'), ('locf')) m(method),
LATERAL yunbao.time_weighted_stats(ss.st, m.method, '30 minutes') s
ORDER BY m.method;
```

實測輸出：

| method | twa | tw_stddev | min_val | max_val | open_val | close_val | covered_seconds | gap_seconds | readings |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| linear | 22.750 | 2.332 | 20 | 26 | 20 | 22 | 2400 | 3600 | 6 |
| locf | 22.000 | 2.449 | 20 | 26 | 20 | 22 | 2400 | 3600 | 6 |

對照一般的 `avg` 與母體標準差：

```sql
WITH temp(ts, temp_c) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 20.0::float8),
    ('2026-12-17 00:10+08',              20.0),
    ('2026-12-17 00:20+08',              26.0),
    ('2026-12-17 00:30+08',              26.0),
    ('2026-12-17 01:30+08',              22.0),
    ('2026-12-17 01:40+08',              22.0)
)
SELECT round(avg(temp_c)::numeric, 3) AS plain_avg,
       round(stddev_pop(temp_c)::numeric, 3) AS plain_stddev_pop
FROM temp;
```

實測輸出：

| plain_avg | plain_stddev_pop |
| ---: | ---: |
| 22.667 | 2.494 |

- `00:30`～`01:30` 的一小時斷訊超過 `max_gap = '30 minutes'`，被排除在計算之外，記為 `gap_seconds = 3600`；有效覆蓋時間是 2400 秒（40 分鐘）。
- `linear` 假設 `00:10` 到 `00:20` 之間溫度逐漸上升，時間加權平均 **22.750**；`locf` 假設維持 20°C 直到 `00:20`，平均 **22.000**。
- 一般平均 22.667 把每一筆讀數視為同等重要，沒有考慮兩筆之間隔了多久，也不知道中間斷訊過。

## 小結與下一篇預告

容量預測、圖表降採樣、每桶高低點、波動程度，這四件事在戰情室裡天天用到。雲豹把它們做成 `series_state` 上的函式：趨勢線附上 `r2`，`lttb` 保留尖峰，`bucket_ohlc` 誠實標記空桶，`time_weighted_stats` 以時間加權並把斷訊獨立列出。

最後一篇處理跨國與資料工程的細節：**跨國工廠夏令時間（23/25 小時日）、批次重跑去重與陣列打包表直查**。

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。*
