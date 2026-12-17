---
title: "雲豹 × PG 19（六）：跨國工廠夏令時間（23/25 小時日）、批次重跑去重與陣列打包表直查"
date: 2026-12-17T10:22:54+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "時序資料", "夏令時間", "time_bucket", "資料品質", "Rust", "pgrx"]
description: "德國工廠的日報在三月底只有 23 小時、十月底卻有 25 小時；ETL 重跑讓同一天的彙總存了兩份；為了省空間把資料打包成陣列後又不想 unnest。用雲豹（yunbao v0.4.0）的 time_bucket、rollup skip_identical、quality_agg、explain 與 *_from_arrays 在 PostgreSQL 19 收尾。"
cover:
  image: "/images/posts/yunbao06-pg19-dst-dedup-array-packed/yunbao-hero.png"
  alt: "雲豹（yunbao）PostgreSQL 19 時序擴充：夏令時間、去重與陣列打包"
---

> **雲豹（yunbao）× PG 19 時序實戰** 系列第 6 篇（最終篇，[上一篇：容量預測與戰情室圖表](/posts/yunbao05-pg19-capacity-forecast-lttb-ohlc/)）。
> 本篇所有 SQL 皆在 **Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + [yunbao v0.4.0](https://github.com/bunko666-cloud/yunbao)** 上實跑驗證。

## 同一份日報，在德國工廠一年會錯兩次

集團在台北、德國、美國都有工廠。總部的資料平台每天凌晨把各廠的產線資料彙總成「每日一列」。平常一切正常，但德國廠的報表一年會出兩次怪事：

- **三月最後一個週日**：當地時鐘在 02:00 直接跳到 03:00，這一天只有 **23 小時**。
- **十月最後一個週日**：03:00 會倒回 02:00，這一天有 **25 小時**。

如果日報用「UTC 日期」或「固定 24 小時」切天，這兩天的產量會被切到隔壁一天，或是把 25 小時的產量塞進 24 小時的格子。

同一週，資料工程師又遇到兩個老問題：

- **ETL 重跑**：昨天的批次因為網路中斷重跑了一次，每日彙總表裡同一天多了一列。月底合併時，這一天的用量被算了兩次。
- **陣列打包表**：為了節省空間，歷史資料已經用 `array_agg()` 壓成「一台設備一小時一列」，每列放三個陣列。要算能耗時，大家又得先 `unnest()` 展開再 `GROUP BY`，又慢又容易寫錯。

## 先看結論（白話版）

1. **`time_bucket(width, ts, origin, tz)` / `time_bucket_range`**：指定 `'Europe/Berlin'` 後，以當地日曆切天，23 小時日與 25 小時日都會得到正確的一天。
2. **`rollup(state, 'skip_identical', NULL)`**：批次重跑造成的完全重複彙總，預設會直接報錯阻止你重複計算；確認是重跑造成的，再用 `skip_identical` 去重。
3. **`quality_agg` 與 `explain`**：前者列出缺口、突波、負差、重複與衝突；後者把彙總狀態展開成固定 UTC 的 JSON，方便除錯。
4. **`series_from_arrays` / `state_from_arrays` / `counter_from_arrays`**：直接從陣列欄位建立雲豹狀態，不必 `unnest()`。

---

## 硬核實測：在 PostgreSQL 19.0 + yunbao 0.4.0 上跑過四種情境

以下皆在 **Rocky Linux 10.3（x86_64）**、**PostgreSQL 19.0**、**yunbao 0.4.0** 執行驗證（時區 `Asia/Taipei`）。

### 實測一：柏林的一天，不一定是 24 小時

```sql
WITH days(label, probe) AS (
  VALUES
    ('normal day 2026-03-28',      '2026-03-28 12:00+01'::timestamptz),
    ('spring forward 2026-03-29',  '2026-03-29 12:00+02'),
    ('fall back 2026-10-25',       '2026-10-25 12:00+01')
)
SELECT d.label,
       to_char(yunbao.time_bucket('1 day', d.probe, NULL, 'Europe/Berlin') AT TIME ZONE 'Europe/Berlin', 'YYYY-MM-DD HH24:MI') AS berlin_day_start,
       to_char(lower(r.rng) AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC' AS start_utc,
       to_char(upper(r.rng) AT TIME ZONE 'UTC', 'YYYY-MM-DD HH24:MI') || ' UTC' AS end_utc,
       extract(epoch FROM upper(r.rng) - lower(r.rng)) / 3600.0 AS hours
FROM days d,
LATERAL (SELECT yunbao.time_bucket_range('1 day', d.probe, NULL, 'Europe/Berlin') AS rng) r;
```

實測輸出：

| label | berlin_day_start | start_utc | end_utc | hours |
| --- | --- | --- | --- | ---: |
| normal day 2026-03-28 | 2026-03-28 00:00 | 2026-03-27 23:00 UTC | 2026-03-28 23:00 UTC | 24.0000000000000000 |
| spring forward 2026-03-29 | 2026-03-29 00:00 | 2026-03-28 23:00 UTC | 2026-03-29 22:00 UTC | 23.0000000000000000 |
| fall back 2026-10-25 | 2026-10-25 00:00 | 2026-10-24 22:00 UTC | 2026-10-25 23:00 UTC | 25.0000000000000000 |

三天都從柏林當地的 00:00 開始，但實際長度分別是 **24、23、25 小時**。

再看看如果偷懶用 UTC 日期切天會怎樣：

```sql
WITH berlin_day AS (
  SELECT yunbao.time_bucket_range('1 day', '2026-03-29 12:00+02', NULL, 'Europe/Berlin') AS rng
),
hours AS (
  SELECT g.ts
  FROM berlin_day, generate_series(lower(rng), upper(rng) - interval '1 hour', interval '1 hour') g(ts)
)
SELECT count(*) AS hourly_buckets_in_berlin_day,
       count(DISTINCT yunbao.time_bucket('1 day', ts, NULL, 'Europe/Berlin')) AS distinct_berlin_days,
       count(DISTINCT date_trunc('day', ts)) AS distinct_utc_days
FROM hours;
```

實測輸出：

| hourly_buckets_in_berlin_day | distinct_berlin_days | distinct_utc_days |
| ---: | ---: | ---: |
| 23 | 1 | 2 |

柏林 3 月 29 日只有 23 個小時，用柏林時區切天全部落在同一天；但用 `date_trunc('day', ts)`（工作階段時區為 UTC）切，同一天的資料被拆成 **2 個 UTC 日**。

另外比對 `time_bucket` 與 Rust 版本 `time_bucket_rs`：

```sql
SELECT count(*) AS half_hour_points,
       count(*) FILTER (WHERE yunbao.time_bucket('1 day', ts, NULL, 'Europe/Berlin')
                        IS DISTINCT FROM yunbao.time_bucket_rs('1 day', ts, NULL, 'Europe/Berlin')) AS diffs
FROM generate_series('2026-03-28 00:00+00'::timestamptz, '2026-03-30 00:00+00', '30 minutes') g(ts);
```

實測輸出：

| half_hour_points | diffs |
| ---: | ---: |
| 97 | 0 |

97 個半小時點，兩者結果差異為 0。

---

### 實測二：批次重跑造成的重複彙總，`rollup` 預設拒絕吞下去

每日彙總表存的是雲豹的 `counter_state`。12 月 1 日的批次被重跑，同一天寫入了兩列完全相同的狀態：

```sql
CREATE TEMP TABLE daily_states (day date, cs yunbao.counter_state) ON COMMIT DROP;
INSERT INTO daily_states
SELECT '2026-12-01', yunbao.counter_agg(ts, kwh, 'reset', NULL, tstzrange('2026-12-01 00:00+08', '2026-12-02 00:00+08', '[)'))
FROM (VALUES ('2026-12-01 00:00+08'::timestamptz, 100.0), ('2026-12-01 23:45+08', 120.0)) v(ts, kwh);
-- 2026-12-01 批次重跑，寫入完全相同的狀態
INSERT INTO daily_states SELECT * FROM daily_states WHERE day = '2026-12-01';
INSERT INTO daily_states
SELECT '2026-12-02', yunbao.counter_agg(ts, kwh, 'reset', NULL, tstzrange('2026-12-02 00:00+08', '2026-12-03 00:00+08', '[)'))
FROM (VALUES ('2026-12-02 00:00+08'::timestamptz, 121.0), ('2026-12-02 23:45+08', 150.0)) v(ts, kwh);

SELECT day, count(*) AS rows_stored FROM daily_states GROUP BY day ORDER BY day;
```

實測輸出：

| day | rows_stored |
| --- | ---: |
| 2026-12-01 | 2 |
| 2026-12-02 | 1 |

直接合併：

```sql
SELECT yunbao.delta(yunbao.rollup(cs)) FROM daily_states;
```

實測輸出：

```text
錯誤:  yunbao: overlapping counter states cannot be rolled up: readings [2026-12-01T00:00:00+08:00, 2026-12-01T23:45:00+08:00] in bucket [2026-12-01T00:00:00+08:00, 2026-12-02T00:00:00+08:00) and readings [2026-12-01T00:00:00+08:00, 2026-12-01T23:45:00+08:00] in bucket [2026-12-01T00:00:00+08:00, 2026-12-02T00:00:00+08:00); use rollup(state, 'skip_identical', NULL) if these are exact duplicates
提示:  Use rollup(state, 'skip_identical', NULL) if these are exact duplicates. Partial overlaps cannot be de-duplicated from compact states; use counter_series_agg + bucket_usage.
```

預設行為是**報錯**，而不是默默把重複的那天算兩次。錯誤訊息也指出下一步：

```sql
SELECT yunbao.delta(yunbao.rollup(cs, 'skip_identical', NULL)) AS delta_skip_identical,
       yunbao.num_points(yunbao.rollup(cs, 'skip_identical', NULL)) AS points_after_dedup
FROM daily_states;
```

實測輸出：

| delta_skip_identical | points_after_dedup |
| ---: | ---: |
| 50 | 4 |

去重後兩天共 4 個讀數點，用量 **50**：12 月 1 日 100 → 120（+20），跨日 120 → 121（+1），12 月 2 日 121 → 150（+29）。

注意：`skip_identical` 只處理**完全相同**的重複；如果兩次批次的資料不完全一樣（部分重疊），錯誤提示建議改用 `counter_series_agg` 搭配 `bucket_usage` 從原始讀數重算。

---

### 實測三：`quality_agg` 找缺口與突波，`explain` 看狀態內容

電表每 15 分鐘一筆。`00:15` 之後離線 2 小時，`02:15` 補回累計值；`02:45` 出現一筆 160 的單點突波，下一筆又回到 112：

```sql
WITH meter_q(ts, kwh) AS (
  VALUES
    ('2026-12-01 00:00+08'::timestamptz, 100.0::float8),
    ('2026-12-01 00:15+08',              101.0),
    ('2026-12-01 02:15+08',              109.0),
    ('2026-12-01 02:30+08',              110.0),
    ('2026-12-01 02:45+08',              160.0),
    ('2026-12-01 03:00+08',              112.0)
),
q AS (
  SELECT 'delta' AS spike_mode, yunbao.quality_agg(ts, kwh, '30 minutes', 5.0, 'delta') AS j FROM meter_q
  UNION ALL
  SELECT 'rate', yunbao.quality_agg(ts, kwh, '30 minutes', 20.0, 'rate') FROM meter_q
)
SELECT spike_mode, j->>'spike_threshold' AS threshold, j->>'rows' AS rows, j->>'gaps' AS gaps,
       j->>'max_gap_seconds' AS max_gap_seconds, j->>'spikes' AS spikes,
       j->>'negative_deltas' AS negative_deltas, j->>'duplicates' AS duplicates, j->>'conflicts' AS conflicts
FROM q ORDER BY spike_mode;
```

實測輸出：

| spike_mode | threshold | rows | gaps | max_gap_seconds | spikes | negative_deltas | duplicates | conflicts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| delta | 5.0 | 6 | 1 | 7200.0 | 1 | 1 | 0 | 0 |
| rate | 20.0 | 6 | 1 | 7200.0 | 1 | 1 | 0 | 0 |

兩種模式都找到 **1 個缺口**（最長 7200 秒，也就是離線的 2 小時）、**1 個突波**（02:45 的 160）與 **1 個負差**（160 → 112）。`delta` 模式比較相鄰讀數的差；`rate` 模式的門檻單位是「每小時」，在抄表間隔不固定時比較合適。品質檢查只負責找出問題，不會修改讀數。

`explain` 則把彙總狀態攤開：

```sql
SELECT jsonb_pretty(yunbao.explain(yunbao.counter_agg(ts, kwh, 'reset'))) AS explain_json
FROM (VALUES ('2026-12-01 00:00+08'::timestamptz, 100.0), ('2026-12-01 01:00+08', 105.0)) v(ts, kwh);
```

實測輸出（節錄）：

```text
{
    "n": 2,
    "v": 3,
    "type": "counter_state",
    "delta": 5.0,
    "drops": 0,
    "policy": "reset",
    "last_ts": "2026-11-30T17:00:00+00:00",
    "first_ts": "2026-11-30T16:00:00+00:00",
    "last_val": 105.0,
    "timezone": "UTC",
    "first_val": 100.0,
    ...
}
```

輸入的是台北時間 `2026-12-01 00:00+08`，`explain` 固定以 **UTC** 顯示為 `2026-11-30T16:00:00+00:00`，並標明 `timezone: UTC`。跨時區除錯時，不必猜狀態裡的時間是哪個時區。

---

### 實測四：陣列打包表，不 `unnest()` 直接算

一台設備一小時一列，時間、功率、狀態、64 位元接收位元組各自打包成陣列：

```sql
CREATE TEMP TABLE packed_hourly (
  device_id text,
  hour_start timestamptz,
  ts_arr timestamptz[],
  watts_arr float8[],
  state_arr text[],
  rx_bytes_arr bigint[]
) ON COMMIT DROP;

WITH raw(device_id, ts, watts, st, rx_bytes) AS (
  VALUES
    ('node-01', '2026-12-17 00:00+08'::timestamptz, 100.0::float8, 'UP',       9007199254740992::bigint),
    ('node-01', '2026-12-17 00:30+08',              200.0,         'DEGRADED', 9007199254740995::bigint),
    ('node-01', '2026-12-17 01:00+08',              200.0,         'UP',       9007199254740999::bigint)
)
INSERT INTO packed_hourly
SELECT device_id,
       yunbao.time_bucket('1 hour', min(ts)),
       array_agg(ts ORDER BY ts),
       array_agg(watts ORDER BY ts),
       array_agg(st ORDER BY ts),
       array_agg(rx_bytes ORDER BY ts)
FROM raw
GROUP BY device_id;

SELECT device_id, to_char(hour_start, 'HH24:MI') AS hour_start, ts_arr, watts_arr, state_arr, rx_bytes_arr
FROM packed_hourly;
```

實測輸出：

| device_id | hour_start | ts_arr | watts_arr | state_arr | rx_bytes_arr |
| --- | --- | --- | --- | --- | --- |
| node-01 | 00:00 | {"2026-12-17 00:00:00+08","2026-12-17 00:30:00+08","2026-12-17 01:00:00+08"} | {100,200,200} | {UP,DEGRADED,UP} | {9007199254740992,9007199254740995,9007199254740999} |

直接查：

```sql
SELECT device_id,
       yunbao.integral(yunbao.series_from_arrays(ts_arr, watts_arr), 'linear', NULL, '1 hour') AS energy_wh,
       yunbao.time_in_range(yunbao.series_from_arrays(ts_arr, watts_arr), 150.0, NULL, 'linear', NULL, '1 minute') AS minutes_ge_150w,
       (SELECT duration FROM yunbao.state_duration(yunbao.state_from_arrays(ts_arr, state_arr), NULL, '1 minute') WHERE state = 'UP') AS up_minutes,
       yunbao.delta(yunbao.counter_from_arrays(ts_arr, rx_bytes_arr, 'reset')) AS rx_bytes_delta
FROM packed_hourly
WHERE device_id = 'node-01';
```

實測輸出：

| device_id | energy_wh | minutes_ge_150w | up_minutes | rx_bytes_delta |
| --- | ---: | ---: | ---: | ---: |
| node-01 | 175 | 45 | 30 | 7 |

- 能耗：前半小時 100 → 200 W 平均 150 W × 0.5 h = 75 Wh，後半小時 200 W × 0.5 h = 100 Wh，合計 **175 Wh**。
- 功率 ≥ 150 W：`00:00` 到 `00:30` 之間在 **00:15** 越過 150 W，所以 15 + 30 = **45 分鐘**。
- 狀態 `UP`：`00:00` 到 `00:30` 轉為 `DEGRADED`，**30 分鐘**。
- 64 位元接收位元組：`9007199254740999 − 9007199254740992 = 7`，即使超過 2^53 仍精確。

## 全系列總結

六篇走完，雲豹 v0.4.0 處理的其實是同一件事：**時序資料裡「時間」本身的規則**——對齊、缺漏、門檻、精度、時區與重複。

1. [第 1 篇：智慧電表的四個真實陷阱——抄表抖動、尖峰膨脹 4.6 倍、換錶空窗與斷線需量](/posts/yunbao01-pg19-smart-meter-tou/)
2. [第 2 篇：PostgreSQL 沒有原生 ASOF JOIN？用雲豹一次搞定不規則取樣、線性插值與斷訊保護](/posts/yunbao02-pg19-asof-join-resample/)
3. [第 3 篇：冷鏈倉儲與主機 SLO——超過 8°C 幾分鐘？停機幾次、斷訊時間算誰的？](/posts/yunbao03-pg19-cold-chain-host-slo/)
4. [第 4 篇：64 位元網卡計數器與 pg_stat_database——為什麼 float8 會在 2^53 之後悄悄算錯？](/posts/yunbao04-pg19-64bit-counter-pg-stat/)
5. [第 5 篇：容量預測與戰情室圖表——磁碟每天長幾 GB、LTTB 降採樣不漏尖峰、桶內 OHLC 與時間加權標準差](/posts/yunbao05-pg19-capacity-forecast-lttb-ohlc/)
6. 第 6 篇：跨國工廠夏令時間（23/25 小時日）、批次重跑去重與陣列打包表直查（本篇）

貫穿六篇的共同原則是：**資料不足或語意不明時，寧可回傳 `NULL`、`is_unknown` 或直接報錯，也不要悄悄給一個看起來合理的數字。**

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。*
