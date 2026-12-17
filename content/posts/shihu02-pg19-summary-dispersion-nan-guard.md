---
title: "石虎 × PG 19（二）：一趟掃描、十項指標——shihu_summary 與基礎統計如何守住 NaN / NULL 邊界"
date: 2026-12-17T23:51:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "shihu_summary", "Welford", "NaN", "Rust"]
description: "儀表板明明只要看一個陣列的十項摘要指標，寫十個函式重複掃十遍既浪費 CPU，遇到一筆 NaN 還可能靜默汙染整張報表？這篇實測 shihu_summary 單趟 Welford＋單次排序，以及對 NULL 與 NaN/Infinity 的防禦邊界。"
cover:
  image: "/images/posts/shihu02-pg19-summary-dispersion-nan-guard/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19：shihu_summary 十項指標與 NaN/NULL 防禦"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 系列第 2 篇。
> 所有 SQL 均在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + [shihu v0.1.0](https://github.com/bunko666-cloud/shihu)** 上實跑驗證。

## 半夜儀表板突然全變 `NaN`，到底是感測器壞了還是 SQL 寫錯？

產線監控系統每分鐘會收進一批溫度讀數存成 `float8[]`。工程師原本在查詢裡一口氣呼叫了 `count`、`null_count`、`sum`、`mean`、`stddev_samp`、`min`、`q1`、`median`、`q3`、`max` 十個指標，結果碰上兩個頭痛問題：

1. **同一條陣列被掃了十次、排序了三次**：算 `q1` 排一次、算 `median` 排一次、算 `q3` 又排一次，CPU 白白燒在重複搬動記憶體。
2. **一顆老鼠屎壞了一鍋粥**：某顆感測器故障送進了一個 `'NaN'::float8` 或 `'Infinity'::float8`，有些系統會靜默吐出 `NaN` 讓整張報表變空白，或是讓排序結果整個錯位，直到隔天早上開會才發現異常。

## 先看結論（白話版）

1. **一次要看多個摘要指標，直接用 `shihu_summary(arr)`**：它把 10 項核心指標包進同一個表值函式，內部只做**單趟 Welford 累加**（數值穩定，不怕大數相減丟失精度）加上**單次排序**求出 `min`、`q1`、`median`、`q3`、`max`。
2. **`NULL` 是「缺測值」，自動略過；`NaN` / `±Infinity` 是「非法汙染值」，立刻報錯**：
   - 陣列含 `NULL` 時，`shihu_count` 只算有效值、`shihu_null_count` 如實回報缺測筆數；全為 `NULL` 或空陣列時，計數回傳 `0`，其餘統計值誠實回傳 `NULL`。
   - 只要陣列裡夾帶任何一個 `NaN`、`Infinity` 或 `-Infinity`，`shihu` 會立即拋出 `ERRCODE_INVALID_PARAMETER_VALUE` 明確攔截，絕不讓壞資料默默混進報表。
3. **別忘了 `shihu_mad`（中位數絕對偏差）**：遇到偶發尖峰離群值時，標準差會瞬間暴漲 20 倍，而 `shihu_mad` 依然穩如泰山。

## PostgreSQL 19.0 真機實測

來看三條產線的溫度陣列：`Line-A` 平穩、`Line-B` 夾雜一筆缺測 `NULL` 與一筆 `31.2°C` 瞬間尖峰、`Line-C` 整批斷線全為 `NULL`：

```sql
WITH sensor_batches(line_id, temps) AS (
    VALUES
    ('Line-A', ARRAY[23.1, 23.4, 23.2, 23.5, 23.3, 23.2, 23.4]::float8[]),
    ('Line-B', ARRAY[22.0, 23.5, NULL, 24.8, 31.2, 22.9, 23.1]::float8[]),
    ('Line-C', ARRAY[NULL, NULL]::float8[])
)
SELECT
    b.line_id,
    s.count, s.null_count,
    round(s.mean::numeric, 3) AS mean,
    round(s.stddev_samp::numeric, 3) AS sd_samp,
    round(shihu_stddev_pop(b.temps)::numeric, 3) AS sd_pop,
    round(shihu_var_samp(b.temps)::numeric, 3) AS var_samp,
    round(shihu_mad(b.temps)::numeric, 3) AS mad,
    round(s.q1::numeric, 3) AS q1,
    round(s.median::numeric, 3) AS med,
    round(s.q3::numeric, 3) AS q3,
    round(shihu_range(b.temps)::numeric, 3) AS rng
FROM sensor_batches b
CROSS JOIN LATERAL shihu_summary(b.temps) s
ORDER BY b.line_id;
```

實跑輸出：

```text
 line_id | count | null_count |  mean  | sd_samp | sd_pop | var_samp |  mad  |   q1   |  med   |   q3   |  rng  
---------+-------+------------+--------+---------+--------+----------+-------+--------+--------+--------+-------
 Line-A  |     7 |          0 | 23.300 |   0.141 |  0.131 |    0.020 | 0.100 | 23.200 | 23.300 | 23.400 | 0.400
 Line-B  |     6 |          1 | 24.583 |   3.368 |  3.074 |   11.342 | 0.850 | 22.950 | 23.300 | 24.475 | 9.200
 Line-C  |     0 |          2 |        |         |        |          |       |        |        |        |      
(3 rows)
```

看 `Line-B` 這組數字特別有感：
- 中位數跟 `Line-A` 一模一樣都是 `23.300`，但因為多了一筆 `31.2°C` 尖峰，樣本標準差 `sd_samp` 從 `0.141` 暴漲到 `3.368`（將近 24 倍），而 `mad` 只溫和地從 `0.100` 上升到 `0.850`。
- `Line-C` 全為 `NULL` 時，`count = 0`、`null_count = 2`，其餘指標乾淨回傳 `NULL`，完全不會除以零報錯。

### 大表實測：`shihu_summary` 搭配平行查詢最高快 12.43 倍

在 2 萬列 × 100 元素（200 萬個 `float8` 元素）的基準測試 `Q3 10-metric Summary` 上：

| 模式 | `shihu_summary` | `LATERAL unnest()` | 加速倍率 |
|---|---:|---:|---:|
| 單核（`max_parallel_workers_per_gather = 0`） | **72.58 ms** | 377.91 ms | **5.21x** |
| 預設平行（`w=2` vs `w=0`） | **30.09 ms** | 373.96 ms | **12.43x** |

因為 `shihu_summary` 標記為 `IMMUTABLE PARALLEL SAFE`，PostgreSQL 規劃器能夠放心地把掃表與統計工作自動切分給平行工作者，200 萬個元素的 10 項完整摘要 30 毫秒就跑完。

---

### 系列導覽
- 上一篇：[石虎 × PG 19（一）：告別 `LATERAL unnest()` 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（`shihu`）？](/posts/shihu01-pg19-zero-unnest-array-stats/)
- **第 2 篇（本篇）**：一趟掃描、十項指標——`shihu_summary` 與基礎統計如何守住 `NaN` / `NULL` 邊界
- 下一篇：[石虎 × PG 19（三）：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布](/posts/shihu03-pg19-median-percentiles-histogram/)
