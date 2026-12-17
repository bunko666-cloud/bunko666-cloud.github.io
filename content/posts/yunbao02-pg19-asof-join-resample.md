---
title: "雲豹 × PG 19（二）：PostgreSQL 沒有原生 ASOF JOIN？用雲豹一次搞定不規則取樣、線性插值與斷訊保護"
date: 2026-12-17T10:14:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "ASOF JOIN", "時序資料", "插值", "Rust", "pgrx"]
description: "DuckDB、ClickHouse 都有原生 ASOF JOIN，PostgreSQL 每次對齊不同頻率的時間戳卻得手寫一堆 LATERAL ORDER BY LIMIT 1，還容易在感測器斷線時畫出假斜線。用雲豹（yunbao v0.4.0）的 value_at、values_at、state_at 與 resample，在 PG 19 一次解決。"
cover:
  image: "/images/posts/yunbao02-pg19-asof-join-resample/yunbao-hero.png"
  alt: "雲豹（yunbao）PostgreSQL 19 時序擴充：ASOF 取值與不規則取樣重採樣"
---

> **雲豹（yunbao）× PG 19 時序實戰** 系列第 2 篇（[上一篇：智慧電表的四個真實陷阱](/posts/yunbao01-pg19-smart-meter-tou/)）。
> 本篇所有 SQL 皆在 **Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + [yunbao v0.4.0](https://github.com/bunko666-cloud/yunbao)** 上實跑驗證。

## 為什麼每次做「事發當時的溫度／報價／主機狀態」，SQL 都寫到懷疑人生？

只要碰過時序資料，一定遇過這個問題：

- 訂單表（或告警表）記錄的是「事件發生的精確秒數」，例如 `10:02:30`、`10:20:00`；
- 感測器表（或行情報價、主機心跳）卻是不規則上報，例如 `10:00:00`、`10:05:00`、`10:35:00`。

你想把兩張表對起來，回答一個很直覺的問題：**「每筆事件發生當下，溫度是幾度？主機處於什麼狀態？」**

在 DuckDB、ClickHouse 或 kdb+ 裡，這叫 **`ASOF JOIN`**；但在 PostgreSQL 裡並沒有原生語法。大家常見的土法煉鋼是寫 `LEFT JOIN LATERAL (SELECT ... WHERE sensor.ts <= event.ts ORDER BY sensor.ts DESC LIMIT 1)`，寫完馬上撞到三個真實地雷：

1. **只能做 LOCF（拿上一筆），很難做線性插值**：連續物理量（溫度、壓力、功率）明明在兩個點之間線性變化，光拿「上一筆」在取樣間隔較大時會有明顯階梯誤差；想在原生 SQL 裡同時抓「前一筆＋後一筆」再算比例，查詢直接膨脹三倍。
2. **斷訊時會把過期資料當真**：感測器在 `10:05` 斷線，直到 `10:35` 才恢復。原生 `LIMIT 1` 會把 `10:05` 的舊數據直接貼給 `10:20` 的事件；如果硬做線性插值，又會憑空在 `10:05` 和 `10:35` 之間畫一條假斜線，掩蓋現場其實失聯了半小時。
3. **不規則取樣轉等距圖表很痛苦**：前端要畫每 5 分鐘一個點的折線圖，原生 SQL 得先 `generate_series` 再套兩層 `LATERAL`，還要自己補斷訊留白邏輯。

## 先看結論（白話版）

雲豹 `v0.4.0` 把這整套時間對齊語意濃縮成四個直覺函式：

1. **`value_at(state, t, 'linear' | 'locf')`**：單點 ASOF 查詢，支援線性插值與沿用前值；**絕不憑空外插**（早於第一筆一律回 `NULL`）。
2. **`values_at(state, timestamptz[], method, max_gap)`**：批次 ASOF 查詢，直接搭配 `max_gap` 斷訊保護——只要兩筆相鄰觀測間隔超過上限，就誠實回傳 `NULL`。
3. **`state_at(state, t, max_gap)`**：針對離散文字狀態（例如 `UP / DEGRADED / DOWN`）做 ASOF 查詢，超過心跳上限一樣誠實回傳 `NULL`，不把失聯誤判成穩定狀態。
4. **`resample(state, start, end, step, method, max_gap)`**：一行 SQL 把不規則取樣重採樣成等距時間格點，斷訊區間自動留空。

---

## 硬核實測：在 PostgreSQL 19.0 + yunbao 0.4.0 上跑過四種情境

以下皆在 **Rocky Linux 10.3（x86_64）**、**PostgreSQL 19.0**、**yunbao 0.4.0** 執行驗證（時區 `Asia/Taipei`）。

### 實測一：`value_at` 的線性插值 vs LOCF，以及邊界不外插原則

假設感測器在 `09:00`（20°C）、`09:04`（24°C）、`09:10`（30°C）各回報一次。我們刻意查詢四個時間點：早於第一筆、兩段中間點、以及晚於最後一筆。

```sql
WITH sensor_raw(ts, temp_c) AS (
  VALUES
    ('2026-12-17 09:00:00+08'::timestamptz, 20.0::float8),
    ('2026-12-17 09:04:00+08',              24.0),
    ('2026-12-17 09:10:00+08',              30.0)
),
ss AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st FROM sensor_raw
)
SELECT
  to_char(q.t, 'HH24:MI:SS') AS query_time,
  yunbao.value_at(ss.st, q.t, 'linear') AS linear_temp,
  yunbao.value_at(ss.st, q.t, 'locf')   AS locf_temp
FROM ss,
LATERAL (VALUES
  ('2026-12-17 08:59:00+08'::timestamptz),
  ('2026-12-17 09:02:00+08'),
  ('2026-12-17 09:07:00+08'),
  ('2026-12-17 09:12:00+08')
) q(t);
```

實測輸出：

| query_time | linear_temp | locf_temp |
| --- | ---: | ---: |
| 08:59:00 | *(NULL)* | *(NULL)* |
| 09:02:00 | 22 | 20 |
| 09:07:00 | 27 | 24 |
| 09:12:00 | *(NULL)* | 30 |

注意兩個邊界細節：
- `08:59:00` 早於最早觀測點，兩種方法都不回頭外插，誠實給 `NULL`。
- `09:12:00` 超過最後觀測點：`linear` 需要左右兩端點才插值，因此回 `NULL`；`locf`（Last Observation Carried Forward）則沿用最後已知值 `30`。

---

### 實測二：用 `values_at` 做批次 ASOF 對齊，對照有沒有 `max_gap` 保護的差別

感測器在 `10:05` 到 `10:35` 之間斷線了整整 30 分鐘。這段期間有三筆業務事件要對齊當時溫度，其中 `EV-02`（`10:20:00`）正好落在斷訊帶正中央：

```sql
WITH sensor_with_gap(ts, temp_c) AS (
  VALUES
    ('2026-12-17 10:00:00+08'::timestamptz, 22.0::float8),
    ('2026-12-17 10:05:00+08',              25.0),
    ('2026-12-17 10:35:00+08',              31.0),
    ('2026-12-17 10:40:00+08',              32.0)
),
ss AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st FROM sensor_with_gap
),
events(ev_id, ev_ts) AS (
  VALUES
    ('EV-01', '2026-12-17 10:02:30+08'::timestamptz),
    ('EV-02', '2026-12-17 10:20:00+08'),
    ('EV-03', '2026-12-17 10:37:30+08')
)
SELECT e.ev_id,
       to_char(e.ev_ts, 'HH24:MI:SS') AS ev_time,
       v_no_guard.val AS linear_no_guard,
       v_guard.val    AS linear_max_gap_10m
FROM events e
CROSS JOIN ss
LEFT JOIN LATERAL yunbao.values_at(ss.st, ARRAY[e.ev_ts], 'linear', NULL) v_no_guard ON true
LEFT JOIN LATERAL yunbao.values_at(ss.st, ARRAY[e.ev_ts], 'linear', '10 minutes') v_guard ON true
ORDER BY e.ev_id;
```

實測輸出：

| ev_id | ev_time | linear_no_guard | linear_max_gap_10m |
| --- | --- | ---: | ---: |
| EV-01 | 10:02:30 | 23.5 | 23.5 |
| EV-02 | 10:20:00 | 28 | *(NULL)* |
| EV-03 | 10:37:30 | 31.5 | 31.5 |

不設保護時，`EV-02` 會被默默算成 `28°C`（在兩筆相隔半小時的資料之間硬畫直線）；加上 `max_gap => '10 minutes'` 後，`EV-02` 誠實吐出 `NULL`，不讓假數字混進事故報告。

---

### 實測三：離散狀態 ASOF——`state_at` 搭配心跳逾時保護

對維運團隊來說，常查的是「某個時間點主機是 `UP`、`DEGRADED` 還是 `DOWN`」。假設主機 `11:12` 回報 `DOWN` 後就整整 38 分鐘沒音訊，直到 `11:50` 才送出 `UP`：

```sql
WITH host_events(ts, status) AS (
  VALUES
    ('2026-12-17 11:00:00+08'::timestamptz, 'UP'),
    ('2026-12-17 11:05:00+08',              'DEGRADED'),
    ('2026-12-17 11:12:00+08',              'DOWN'),
    ('2026-12-17 11:50:00+08',              'UP')
),
st AS (
  SELECT yunbao.state_agg(ts, status) AS s FROM host_events
)
SELECT to_char(q.t, 'HH24:MI:SS') AS check_time,
       yunbao.state_at(st.s, q.t)                 AS state_no_gap,
       yunbao.state_at(st.s, q.t, '15 minutes')   AS state_max_gap_15m
FROM st,
LATERAL (VALUES
  ('2026-12-17 11:03:00+08'::timestamptz),
  ('2026-12-17 11:08:00+08'),
  ('2026-12-17 11:30:00+08'),
  ('2026-12-17 11:55:00+08')
) q(t);
```

實測輸出：

| check_time | state_no_gap | state_max_gap_15m |
| --- | --- | --- |
| 11:03:00 | UP | UP |
| 11:08:00 | DEGRADED | DEGRADED |
| 11:30:00 | DOWN | *(NULL)* |
| 11:55:00 | UP | UP |

`11:30:00` 距離上一筆心跳已經 18 分鐘，超過 15 分鐘上限，`state_max_gap_15m` 立刻回 `NULL`（未知），避免把監控探針自己失聯算成主機狀態。

---

### 實測四：一行 `resample` 把不規則取樣轉成 5 分鐘等距格點

當前端圖表或模型需要固定的 5 分鐘格點，而原始資料只在 `10:00`、`10:06`、`10:30` 上報：

```sql
WITH sensor_with_gap(ts, temp_c) AS (
  VALUES
    ('2026-12-17 10:00:00+08'::timestamptz, 22.0::float8),
    ('2026-12-17 10:06:00+08',              28.0),
    ('2026-12-17 10:30:00+08',              30.0)
),
ss AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st FROM sensor_with_gap
)
SELECT to_char(r.ts, 'HH24:MI') AS grid_time,
       round(r.value::numeric, 2) AS temp_c
FROM ss,
LATERAL yunbao.resample(ss.st, '2026-12-17 10:00+08', '2026-12-17 10:30+08', '5 minutes', 'linear', '10 minutes') r;
```

實測輸出：

| grid_time | temp_c |
| --- | ---: |
| 10:00 | 22.00 |
| 10:05 | 27.00 |
| 10:10 | *(NULL)* |
| 10:15 | *(NULL)* |
| 10:20 | *(NULL)* |
| 10:25 | *(NULL)* |

`10:00` 與 `10:06` 只差 6 分鐘（小於 `max_gap` 10 分鐘），`10:05` 精準算出 `22 + (28-22) × 5/6 = 27.00`；接著 `10:06` 到 `10:30` 斷了 24 分鐘，中間四個格點全部自動留空，前端折線圖直接斷開，不會誤導值班人員。

## 小結與下一篇預告

透過 `series_agg` / `state_agg` 搭配 `value_at`、`values_at`、`state_at` 與 `resample`，PostgreSQL 不用等原生 `ASOF JOIN` 也能寫出比傳統 `LATERAL LIMIT 1` 更短、更快、而且內建斷訊保護的時間對齊查詢。

下一篇我們進入實務上最常決定「要不要賠錢」的合規與維運問題：**冷鏈倉儲超過 8°C 究竟幾分鐘？主機這週停機幾次、斷訊空窗又該算誰的？**

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。*
