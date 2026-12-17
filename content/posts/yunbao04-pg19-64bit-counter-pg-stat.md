---
title: "雲豹 × PG 19（四）：64 位元網卡計數器與 pg_stat_database——為什麼 float8 會在 2^53 之後悄悄算錯？"
date: 2026-12-17T10:21:17+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "時序資料", "計數器", "float8", "pg_stat_database", "Rust", "pgrx"]
description: "流量報表顯示某分鐘只多了 0 bytes，下一分鐘卻多了 4 bytes，實際是 1 和 2。問題出在 64 位元計數器超過 2^53 之後，float8 已經無法區分相鄰整數。用雲豹（yunbao v0.4.0）的 icounter_state 精確計算，並處理 32 位元歸零與 pg_stat_database 重啟歸零。"
cover:
  image: "/images/posts/yunbao04-pg19-64bit-counter-pg-stat/yunbao-hero.png"
  alt: "雲豹（yunbao）PostgreSQL 19 時序擴充：64 位元精確計數器"
---

> **雲豹（yunbao）× PG 19 時序實戰** 系列第 4 篇（[上一篇：冷鏈倉儲與主機 SLO](/posts/yunbao03-pg19-cold-chain-host-slo/)）。
> 本篇所有 SQL 皆在 **Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + [yunbao v0.4.0](https://github.com/bunko666-cloud/yunbao)** 上實跑驗證。

## 流量報表上的「0 bytes」與「4 bytes」

一家機房的網路工程師收到客訴：某台伺服器的對外流量圖，在深夜出現奇怪的鋸齒——某一分鐘顯示 **0 bytes**，下一分鐘卻跳成 **4 bytes**。他登入主機看 `/proc/net/dev`，計數器明明是每分鐘穩定增加 1～2 bytes 的小流量，沒有任何異常。

問題不在網卡，而在**數字被存進了 `float8`（`double precision`）**。

IEEE-754 雙精度浮點數只有 53 位元的有效精度。當累計位元組數超過 2^53 = 9,007,199,254,740,992（大約 9 PB）之後，`float8` 就無法表示每一個整數：相鄰的奇數會被四捨五入到最近的偶數。一台 10GbE 伺服器長期運轉，64 位元的 `rx_bytes` 累積到這個量級並不稀奇。

同樣的麻煩也出現在另外兩個地方：

- **舊設備的 32 位元計數器**：`ifInOctets` 到 4,294,967,295 之後會回到 0。直接「後減前」會得到一個巨大的負數。
- **`pg_stat_database`**：資料庫重啟或統計被重置後，`xact_commit`、`blks_hit` 會從 0 重新累計。用「最後一筆減第一筆」會算出負的交易數。

## 先看結論（白話版）

1. **整數欄位直接交給雲豹**：把 `bigint` 或 `integer` 欄位傳給 `counter_agg(ts, value)`，雲豹會自動使用精確整數狀態 `icounter_state`（內部以 128 位元整數累加），`delta()` 回傳 `numeric`，超過 2^53 也精確到個位數。
2. **不要先轉成 `float8`**：一旦轉了，遺失的精度就回不來，後面怎麼算都救不回那 1 byte。
3. **32 位元歸零用 rollover 參數**：告訴雲豹計數器的最大值 `4294967295`，它就能把「接近上限後掉到接近 0」認成正常歸零，而不是重置。
4. **重啟歸零用 `'reset'` 政策**：`pg_stat_database` 這類重啟後從 0 開始的計數器，下降那一步只計入重置後的新讀數，並用 `drops()` 告訴你發生了幾次重置。

---

## 硬核實測：在 PostgreSQL 19.0 + yunbao 0.4.0 上跑過三種情境

以下皆在 **Rocky Linux 10.3（x86_64）**、**PostgreSQL 19.0**、**yunbao 0.4.0** 執行驗證（時區 `Asia/Taipei`）。

### 實測一：超過 2^53 之後，`float8` 把 +1、+2 算成 0、+4

網卡 64 位元位元組計數器連續三次取樣：**9007199254740992 → 9007199254740993 → 9007199254740995**。

```sql
WITH rx(ts, bytes) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 9007199254740992::bigint),
    ('2026-12-17 00:01+08',              9007199254740993::bigint),
    ('2026-12-17 00:02+08',              9007199254740995::bigint)
)
SELECT to_char(ts, 'HH24:MI') AS sample_time,
       bytes AS counter_bigint,
       to_char(bytes::float8, 'FM9999999999999999') AS stored_as_float8,
       bytes - lag(bytes) OVER (ORDER BY ts) AS exact_step,
       bytes::float8 - lag(bytes::float8) OVER (ORDER BY ts) AS float8_step
FROM rx ORDER BY ts;
```

實測輸出：

| sample_time | counter_bigint | stored_as_float8 | exact_step | float8_step |
| --- | ---: | ---: | ---: | ---: |
| 00:00 | 9007199254740992 | 9007199254740992 | *(NULL)* | *(NULL)* |
| 00:01 | 9007199254740993 | 9007199254740992 | 1 | 0 |
| 00:02 | 9007199254740995 | 9007199254740996 | 2 | 4 |

`9007199254740993` 存成 `float8` 後變成 `9007199254740992`，`9007199254740995` 則變成 `9007199254740996`。於是每分鐘流量從 **1、2** 變成 **0、4**，總和雖然碰巧一樣，但每一分鐘的數字都是錯的——這正是流量圖鋸齒的來源。

再看雲豹的聚合結果：

```sql
WITH rx(ts, bytes) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 9007199254740992::bigint),
    ('2026-12-17 00:01+08',              9007199254740993::bigint),
    ('2026-12-17 00:02+08',              9007199254740995::bigint)
)
SELECT yunbao.delta(yunbao.counter_agg(ts, bytes))          AS exact_delta_numeric,
       pg_typeof(yunbao.delta(yunbao.counter_agg(ts, bytes))) AS exact_type,
       yunbao.delta(yunbao.counter_agg(ts, bytes::float8)) AS float8_delta,
       pg_typeof(yunbao.delta(yunbao.counter_agg(ts, bytes::float8))) AS float8_type
FROM rx;
```

實測輸出：

| exact_delta_numeric | exact_type | float8_delta | float8_type |
| ---: | --- | ---: | --- |
| 3 | numeric | 4 | double precision |

`bigint` 直接傳入時，`counter_agg` 產生 `icounter_state`，`delta` 精確回傳 `numeric` 的 **3**；先轉成 `float8` 則走 `counter_state`，得到 **4**。

> 小提醒：在這次 PostgreSQL 19.0 實測中，把 `float8` 直接轉成 `numeric` 顯示（例如 `9007199254740992::float8::numeric`）會得到 `9007199254740990`，因為這個轉換只保留 15 位有效數字。要檢查 `float8` 裡實際存的值，請改用 `to_char(..., 'FM9999999999999999')` 或轉回 `bigint`。

---

### 實測二：每小時 `icounter_state` 用 `rollup` 合併，跨小時的增量不會漏

把連續讀數按小時各自聚合成 `icounter_state`，再用 `rollup` 合併：

```sql
WITH rx(ts, bytes) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 9007199254740992::bigint),
    ('2026-12-17 00:30+08',              9007199254740993::bigint),
    ('2026-12-17 01:00+08',              9007199254740995::bigint),
    ('2026-12-17 01:30+08',              9007199254740999::bigint),
    ('2026-12-17 02:00+08',              9007199254741003::bigint)
),
hourly AS (
  SELECT date_trunc('hour', ts) AS h, yunbao.counter_agg(ts, bytes) AS cs
  FROM rx GROUP BY 1
)
SELECT to_char(h, 'HH24:MI') AS hour_start,
       yunbao.first_val(cs) AS first_val, yunbao.last_val(cs) AS last_val,
       yunbao.num_points(cs) AS points,
       yunbao.delta(cs) AS hour_delta
FROM hourly
UNION ALL
SELECT 'rollup', yunbao.first_val(yunbao.rollup(cs)), yunbao.last_val(yunbao.rollup(cs)),
       yunbao.num_points(yunbao.rollup(cs)), yunbao.delta(yunbao.rollup(cs)) FROM hourly
ORDER BY 1;
```

實測輸出：

| hour_start | first_val | last_val | points | hour_delta |
| --- | ---: | ---: | ---: | ---: |
| 00:00 | 9007199254740992 | 9007199254740993 | 2 | 1 |
| 01:00 | 9007199254740995 | 9007199254740999 | 2 | 4 |
| 02:00 | 9007199254741003 | 9007199254741003 | 1 | 0 |
| rollup | 9007199254740992 | 9007199254741003 | 5 | 11 |

每個小時自己的 `delta` 加起來只有 `1 + 4 + 0 = 5`，因為 `00:30 → 01:00`（+2）與 `01:30 → 02:00`（+4）這兩段跨小時的增量不屬於任何一個小時內部。`rollup` 會把相鄰小時的尾端與開頭接起來，得到 `9007199254741003 − 9007199254740992 = 11`，而且全程維持整數精確。

---

### 實測三：32 位元 `ifInOctets` 跨過 4,294,967,296 歸零

舊款交換器的 32 位元位元組計數器：**4294960000 → 4294966000 → 2500 → 9000**。第三筆已經繞回 0 之後。

```sql
WITH nic(ts, if_in_octets) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 4294960000::bigint),
    ('2026-12-17 00:05+08',              4294966000::bigint),
    ('2026-12-17 00:10+08',              2500::bigint),
    ('2026-12-17 00:15+08',              9000::bigint)
),
agg AS (
  SELECT yunbao.counter_agg(ts, if_in_octets, 'reset', NULL, NULL,
                            4294967295, 1, 1000000, 1000000) AS with_rollover,
         yunbao.counter_agg(ts, if_in_octets, 'reset') AS no_rollover
  FROM nic
)
SELECT yunbao.delta(with_rollover) AS delta_rollover,
       yunbao.rollover_count(with_rollover) AS rollovers,
       yunbao.drops(with_rollover) AS drops_rollover,
       yunbao.delta(no_rollover) AS delta_no_rollover,
       yunbao.drops(no_rollover) AS drops_no_rollover
FROM agg;
```

實測輸出：

| delta_rollover | rollovers | drops_rollover | delta_no_rollover | drops_no_rollover |
| ---: | ---: | ---: | ---: | ---: |
| 16296 | 1 | 0 | 15000 | 1 |

- 開啟 rollover（`rollover_max = 4294967295`、`rollover_step = 1`）後，`4294966000 → 2500` 被認成一次正常歸零：`(4294967295 − 4294966000) + 1 + 2500 = 3796`。總量 `6000 + 3796 + 6500 = 16296` bytes。
- 不開 rollover 時，同一次下降被當成重置（`drops = 1`），只計入歸零後的 2500，總量少算成 **15000**，正好少了歸零前剩下的 1296 bytes。

---

### 實測四：`pg_stat_database` 在資料庫重啟後歸零

監控每 2～4 分鐘抓一次 `pg_stat_database`。`00:05` 資料庫重啟，統計值歸零：

| 時間 | xact_commit | blks_hit | blks_read |
| --- | ---: | ---: | ---: |
| 00:00 | 1000000 | 50000000 | 100000 |
| 00:02 | 1000200 | 50002000 | 100200 |
| 00:04 | 1000400 | 50004000 | 100400 |
| 00:06 | 300 | 30000 | 300 |
| 00:10 | 700 | 70000 | 700 |

```sql
WITH samples(ts, xact_commit, blks_hit, blks_read) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 1000000::bigint, 50000000::bigint, 100000::bigint),
    ('2026-12-17 00:02+08',              1000200::bigint, 50002000::bigint, 100200::bigint),
    ('2026-12-17 00:04+08',              1000400::bigint, 50004000::bigint, 100400::bigint),
    -- 00:05 資料庫重啟，統計歸零
    ('2026-12-17 00:06+08',                  300::bigint,    30000::bigint,    300::bigint),
    ('2026-12-17 00:10+08',                  700::bigint,    70000::bigint,    700::bigint)
),
agg AS (
  SELECT yunbao.counter_agg(ts, xact_commit, 'reset') AS cx,
         yunbao.counter_agg(ts, blks_hit,    'reset') AS ch,
         yunbao.counter_agg(ts, blks_read,   'reset') AS cr
  FROM samples
)
SELECT yunbao.delta(cx) AS xact_commit_delta,
       yunbao.drops(cx) AS resets,
       round(yunbao.rate(cx)::numeric, 4) AS tps,
       yunbao.delta(ch) AS blks_hit_delta,
       yunbao.delta(cr) AS blks_read_delta,
       round((yunbao.delta(ch)::numeric / (yunbao.delta(ch) + yunbao.delta(cr))) * 100, 2) AS hit_ratio_pct
FROM agg;
```

實測輸出：

| xact_commit_delta | resets | tps | blks_hit_delta | blks_read_delta | hit_ratio_pct |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1100 | 1 | 1.8333 | 74000 | 1100 | 98.54 |

- 交易數：重啟前 `1000400 − 1000000 = 400`，重啟後從 0 累計到 700，合計 **1100**；`drops = 1` 記錄了這一次重置。
- 平均 TPS：1100 筆 ÷ 600 秒 = **1.8333**。
- 快取命中：`blks_hit` 增量 74000、`blks_read` 增量 1100，命中率 **98.54%**。

對照天真的寫法：

```sql
WITH samples(ts, xact_commit) AS (
  VALUES
    ('2026-12-17 00:00+08'::timestamptz, 1000000::bigint),
    ('2026-12-17 00:02+08',              1000200::bigint),
    ('2026-12-17 00:04+08',              1000400::bigint),
    ('2026-12-17 00:06+08',                  300::bigint),
    ('2026-12-17 00:10+08',                  700::bigint)
)
SELECT (array_agg(xact_commit ORDER BY ts DESC))[1] - (array_agg(xact_commit ORDER BY ts))[1] AS naive_last_minus_first
FROM samples;
```

實測輸出：

| naive_last_minus_first |
| ---: |
| -999300 |

「最後一筆減第一筆」得到 **−999300**，一個不可能的負交易數。

## 小結與下一篇預告

計數器的減法只有在「數字沒失真、沒有歸零、沒有重置」時才成立。雲豹的 `icounter_state` 讓 `bigint` 計數器全程保持整數精確，rollover 參數處理 32 位元繞回，`'reset'` 政策處理重啟歸零，並把每一次異常下降記錄在 `drops()` 與 `rollover_count()` 裡。

下一篇走向容量規劃與戰情室圖表：**磁碟每天長幾 GB、LTTB 降採樣不漏尖峰、桶內 OHLC 與時間加權標準差**。

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。*
