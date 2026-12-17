---
title: "用雲豹（yunbao）改寫 PostgreSQL ASOF JOIN：冷鏈車隊停靠站時序對齊的新選擇"
date: 2026-12-17T10:45:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "ASOF JOIN", "冷鏈", "時序資料", "DuckDB", "Rust", "pgrx"]
description: "先前在《Oracle 26ai vs PostgreSQL 19 進階分析 SQL 實戰》裡，冷鏈車隊停靠站的時序對齊得手寫 LATERAL LIMIT 1 或匯出給 DuckDB 做 ASOF JOIN。現在有了雲豹（yunbao v0.4.0），不只原地就能做到與 LATERAL / ASOF LEFT JOIN 完全相同的語意，還多出線性插值與 max_gap 斷訊保護。"
cover:
  image: "/images/posts/yunbao-pg19-asof-join-cold-chain-rewrite/yunbao-hero.png"
  alt: "用雲豹（yunbao）在 PostgreSQL 19 改寫冷鏈車隊 ASOF JOIN 時序對齊"
---

> 本文是 [Oracle 26ai vs PostgreSQL 19 進階分析 SQL 實戰：MATCH_RECOGNIZE、MODEL 與 DuckDB ASOF JOIN](/posts/oracle26ai-pg19-analytical-sql-duckdb-asof/) 第四節「冷鏈車隊停靠站時序對齊」的**雲豹（yunbao v0.4.0）改寫版**。原文章完整保留不動，本文聚焦於**功能、寫法與語意對照**（不做效能壓測），並展示原生 `ASOF LEFT JOIN` 做不到的兩個實務升級。
>
> 驗證環境：**Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + [yunbao v0.4.0](https://github.com/bunko666-cloud/yunbao)**。

## 為什麼要重看同一道「冷鏈車隊停靠站」題目？

在先前那篇三引擎實戰裡，我們解過一道很經典的物流問題：**每台冷鏈車每隔幾分鐘回報一次車廂溫度，想知道貨車「實際到達門市」那一刻，車廂裡是幾度？**

當時 PostgreSQL 沒有原生 `ASOF JOIN`，所以只有兩條路：
- 留在 PostgreSQL 裡手寫 `LEFT JOIN LATERAL (SELECT ... WHERE r.reading_ts <= s.arr_ts ORDER BY r.reading_ts DESC LIMIT 1)`；
- 或者把資料匯出給 DuckDB，寫一行清爽的 `FROM stops s ASOF LEFT JOIN rd r ON ...`。

但其實「只拿到達前最近一筆讀數（LOCF）」本身還有兩個現場痛點：
1. **升溫過程會漏抓超溫**：09:05 還是 7°C、09:10 已經飆到 9°C；貨車在 **09:08** 到達門市時，車廂其實已經超過 8°C 了，只看「最近一筆」卻會以為它只有 7°C。
2. **感測器斷線會把舊資料當真**：如果車廂溫度計在 09:05 斷訊、09:40 才恢復，貨車在 **09:25** 到達門市時，原生 `LATERAL LIMIT 1` 和 `ASOF LEFT JOIN` 都會把 20 分鐘前的 6°C 貼給它，讓人誤以為這趟貨很安全。

現在 PostgreSQL 19 裝上 [雲豹（yunbao v0.4.0）](https://github.com/bunko666-cloud/yunbao) 之後，這道題有了全新解法。

## 先看結論（白話版）

| 需求 | 原生 PG `LATERAL LIMIT 1` | DuckDB `ASOF LEFT JOIN` | 雲豹 `yunbao v0.4.0`（PG 19 原地） |
| --- | --- | --- | --- |
| 最近一筆讀數（LOCF） | 可（手寫子查詢） | 原生語法 | `value_at / values_at(..., 'locf')`，結果逐列一致 |
| 到達當下線性插值 | 需自行抓前後兩筆手算 | 需額外加工 | 參數改 `'linear'` 一行搞定 |
| 感測器斷訊保護 | 需額外手寫時間差條件 | 需額外加區間條件 | 內建 `max_gap` 參數，逾時誠實回 `NULL` |
| 同份資料續算超溫分鐘數 | 重掃原表再寫視窗函數 | 另寫查詢 | 同一份 `series_state` 直接接 `time_in_range()` |
| 是否需匯出資料 | 否 | 是（離開交易庫） | 否（留在 PG 19 交易內） |

---

## 硬核實測：同一組冷鏈車隊資料，五種語意一次並排對照

我們設計一組精簡但涵蓋所有邊界的冷鏈車隊資料：
- **V1 貨車**：每 5 分鐘正常上報，在 `09:05 (7°C) → 09:10 (9°C)` 之間升溫穿越 8°C，並於 `09:08:00` 到達門市 `S-102`。
- **V2 貨車**：`09:05 (6°C)` 之後感測器斷線 35 分鐘，直到 `09:40 (11°C)` 才恢復，偏偏門市 `S-201` 就在斷訊正中央 `09:25:00` 到達。

### 實測一：原生 `LATERAL` vs 雲豹 `locf` / `linear` / `max_gap`

```sql
WITH rd(vehicle_id, reading_ts, temp_c) AS (
  VALUES
    (1, '2026-12-17 09:00+08'::timestamptz,  6.0::float8),
    (1, '2026-12-17 09:05+08',               7.0),
    (1, '2026-12-17 09:10+08',               9.0),
    (1, '2026-12-17 09:15+08',               7.0),
    (2, '2026-12-17 09:00+08',               5.0),
    (2, '2026-12-17 09:05+08',               6.0),
    -- V2 從 09:05 到 09:40 感測器斷訊 35 分鐘
    (2, '2026-12-17 09:40+08',              11.0),
    (2, '2026-12-17 09:45+08',               7.5)
),
stops(stop_id, vehicle_id, arr_ts) AS (
  VALUES
    ('S-101', 1, '2026-12-17 09:02:30+08'::timestamptz),
    ('S-102', 1, '2026-12-17 09:08:00+08'),
    ('S-103', 1, '2026-12-17 09:12:30+08'),
    ('S-201', 2, '2026-12-17 09:25:00+08'),
    ('S-202', 2, '2026-12-17 09:42:00+08')
),
v_state AS (
  SELECT vehicle_id, yunbao.series_agg(reading_ts, temp_c) AS st
  FROM rd
  GROUP BY vehicle_id
)
SELECT
  s.stop_id,
  'V' || s.vehicle_id AS truck,
  to_char(s.arr_ts, 'HH24:MI:SS') AS arr_time,
  lat.temp_c                                                                 AS pg_lateral,
  yunbao.value_at(vs.st, s.arr_ts, 'locf')                                   AS yb_locf,
  round(yunbao.value_at(vs.st, s.arr_ts, 'linear')::numeric, 2)              AS yb_linear,
  round(yunbao.value_at(vs.st, s.arr_ts, 'linear', '15 minutes')::numeric, 2) AS yb_linear_guard,
  yunbao.value_at(vs.st, s.arr_ts, 'locf', '15 minutes')                     AS yb_locf_guard
FROM stops s
JOIN v_state vs ON vs.vehicle_id = s.vehicle_id
LEFT JOIN LATERAL (
  SELECT r.temp_c
  FROM rd r
  WHERE r.vehicle_id = s.vehicle_id AND r.reading_ts <= s.arr_ts
  ORDER BY r.reading_ts DESC
  LIMIT 1
) lat ON true
ORDER BY s.stop_id;
```

實測輸出（PostgreSQL 19.0 + `yunbao 0.4.0`）：

| stop_id | truck | arr_time | pg_lateral | yb_locf | yb_linear | yb_linear_guard | yb_locf_guard |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |
| S-101 | V1 | 09:02:30 | 6 | 6 | 6.50 | 6.50 | 6 |
| **S-102** | V1 | 09:08:00 | **7** | **7** | **8.20** | **8.20** | 7 |
| S-103 | V1 | 09:12:30 | 9 | 9 | 8.00 | 8.00 | 9 |
| **S-201** | V2 | 09:25:00 | **6** | **6** | **8.86** | *(NULL)* | *(NULL)* |
| S-202 | V2 | 09:42:00 | 11 | 11 | 9.60 | 9.60 | 11 |

這張表把三層語意差異一次攤開：
1. **等價性驗證**：`pg_lateral` 與 `yb_locf` 五列完全一致（`6, 7, 9, 6, 11`），確認雲豹 LOCF 與原生 `LATERAL` / DuckDB `ASOF LEFT JOIN` 語意 100% 吻合。
2. **S-102 抓出隱藏超溫**：只看上一筆（7°C）會以為沒事，線性插值立刻算出到達當下其實已達 **8.20°C**。
3. **S-201 擋掉斷訊假象**：V2 在 09:05–09:40 斷訊 35 分鐘；原生 `LATERAL` 給了 20 分鐘前的 `6°C`（假安全），沒設 `max_gap` 的線性插值拉出假斜線 `8.86°C`，唯有帶上 `'15 minutes'` 保護的 `yb_linear_guard` 與 `yb_locf_guard` 誠實回傳 `NULL`。

---

### 實測二：每台車一次批次查詢 `values_at`

如果一台車一天跑幾十個停靠站，可以把該車的所有到達時間聚成陣列，一次交給 `yunbao.values_at()` 完成整車批次對齊：

```sql
WITH v_state AS (
  SELECT vehicle_id, yunbao.series_agg(reading_ts, temp_c) AS st
  FROM rd
  GROUP BY vehicle_id
),
v_stops AS (
  SELECT vehicle_id,
         array_agg(arr_ts ORDER BY arr_ts) AS arr_times
  FROM stops
  GROUP BY vehicle_id
)
SELECT
  'V' || vs.vehicle_id AS truck,
  to_char(v.ts, 'HH24:MI:SS') AS arr_time,
  round(v.val::numeric, 2) AS temp_linear_15m
FROM v_state vs
JOIN v_stops stp ON stp.vehicle_id = vs.vehicle_id
CROSS JOIN LATERAL yunbao.values_at(vs.st, stp.arr_times, 'linear', '15 minutes') v
ORDER BY vs.vehicle_id, v.ts;
```

實測輸出：

| truck | arr_time | temp_linear_15m |
| --- | --- | ---: |
| V1 | 09:02:30 | 6.50 |
| V1 | 09:08:00 | 8.20 |
| V1 | 09:12:30 | 8.00 |
| V2 | 09:25:00 | *(NULL)* |
| V2 | 09:42:00 | 9.60 |

---

### 實測三：同一份 `series_state` 順手接算「超溫 > 8°C 幾分鐘」

把溫度讀數聚成 `series_state` 還有一個好處——做完停靠站 ASOF 對齊後，不必再回頭掃原始表，同一份狀態直接接 `yunbao.time_in_range()` 就能算出每台車已確認的超溫分鐘數（且自動排除斷訊 35 分鐘空窗）：

```sql
WITH v_state AS (
  SELECT vehicle_id, yunbao.series_agg(reading_ts, temp_c) AS st
  FROM rd
  GROUP BY vehicle_id
)
SELECT
  'V' || vehicle_id AS truck,
  round((yunbao.time_in_range(st, 8.0, NULL, 'linear', '15 minutes') / 60.0)::numeric, 2) AS over_8c_min_guard
FROM v_state
ORDER BY vehicle_id;
```

實測輸出：

| truck | over_8c_min_guard |
| --- | ---: |
| V1 | 5.00 |
| V2 | 4.29 |

## 什麼時候該選哪一種？

- **原本就在分析管線裡用 DuckDB 跑整批 Parquet / CSV**：DuckDB 原生 `ASOF LEFT JOIN` 依然非常俐落。
- **資料原本就住在 PostgreSQL 裡，不想為了一題時序對齊匯出資料，或需要線性插值與 `max_gap` 斷訊保護**：用雲豹 `series_agg` + `value_at` / `values_at` 是目前最乾淨的原地解法。

> 相關文章：[Oracle 26ai vs PostgreSQL 19 進階分析 SQL 實戰（原文）](/posts/oracle26ai-pg19-analytical-sql-duckdb-asof/)、[雲豹 × PG 19（二）：ASOF 取值與不規則取樣重採樣](/posts/yunbao02-pg19-asof-join-resample/)、[雲豹 × PG 19（三）：冷鏈倉儲與主機 SLO](/posts/yunbao03-pg19-cold-chain-host-slo/)。

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。純功能與語意對照，無效能測試。*
