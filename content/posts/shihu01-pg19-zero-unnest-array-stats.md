---
title: "石虎 × PG 19（一）：告別 LATERAL unnest() 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（shihu）？"
date: 2026-12-17T23:50:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "陣列統計", "Rust", "pgrx", "效能調校"]
description: "每張批次單、每段感測窗在 PostgreSQL 裡存成一個陣列原本既省空間又好維護，卻在每次算平均、標準差或中位數時被迫 LATERAL unnest() 炸出百萬列 tuple？這篇介紹我們用 Rust（pgrx）打造的開源 PostgreSQL 19 擴充「石虎（shihu v0.1.0）」，如何把 unnest 搬進記憶體單趟算完。"
cover:
  image: "/images/posts/shihu01-pg19-zero-unnest-array-stats/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19 陣列統計擴充：告別 LATERAL unnest 爆炸"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 系列第 1 篇。
> [石虎（shihu v0.1.0）](https://github.com/bunko666-cloud/shihu) 是一套用 Rust（`pgrx 0.19.5`）撰寫、專為 PostgreSQL 19 打造的開源零展開（zero-unnest）精確陣列統計與分布分析擴充，共提供 22 個函式家族、91 個 `IMMUTABLE PARALLEL SAFE` SQL 實體。本系列每一篇都從真實業務痛點出發，在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + shihu 0.1.0** 上實跑驗證。

## 為什麼一個「好好的陣列欄位」，一做報表就把資料庫拖慢？

工廠量測系統每一分鐘把產線感測器的 100 筆高頻讀數打包成一個 `float8[]` 存在一列裡；電商結帳系統把每張批次訂單的品項金額存成 `numeric[]`。平常寫入飛快、磁碟體積也比拆成百萬列明細表小得多。

直到有一天，主管問了一個再正常不過的問題：「幫我算每一批的總額、平均、標準差和中位數。」

在純 SQL 裡，PostgreSQL 沒有內建直接對陣列算中位數或標準差的函式，於是大家很自然寫出標準解法：

```sql
SELECT
    b.batch_id,
    u.total,
    u.avg_amt,
    u.med_amt
FROM batch_orders b
CROSS JOIN LATERAL (
    SELECT
        sum(x) AS total,
        avg(x) AS avg_amt,
        percentile_cont(0.5) WITHIN GROUP (ORDER BY x) AS med_amt
    FROM unnest(b.amounts) AS x
) u;
```

資料量只有幾百列時，這段 SQL 優雅又好讀。但當資料表來到 10 萬列、每列平均 11.5 個元素時，PostgreSQL 必須先把這 10 萬個陣列**炸成 115 萬列臨時 tuple**，逐列餵進執行器（Executor）、聚合節點（Aggregate）和排序節點，最後再縮回 10 萬列。你明明只需要「在每個陣列內部算完就好」，資料庫卻為此跑了一整趟龐大的資料流管線。

## 先看結論（白話版）

1. **石虎（`shihu`）做的事情其實很純粹**：相當於把 `unnest()` 搬進 C/Rust 記憶體裡，直接在 PostgreSQL 原生陣列的連續記憶體上做單趟掃描與計算，**完全不產生任何展開 tuple**。
2. **速度快，而且語意完全對齊 PG 原生**：
   - `float8[]`、`bigint[]`、`int4[]` 直接透過零拷貝 slice 掃描。
   - `numeric[]` 直接讀取 PostgreSQL 內部穩定的 `NumericShort` / `NumericLong`（base-10000）格式，不只快，更避免了浮點轉換與 `unnest()` 之間的精度落差。
3. **單核全線領先 `LATERAL unnest()` 1.84x–8.86x**，而且所有函式都標記為 `IMMUTABLE PARALLEL SAFE`，大表查詢還能自動吃到 PostgreSQL 平行工作者（實測最高達 **12.43x**）。

## 22 個函式家族、91 個 SQL 實體全景

在 PostgreSQL 19.0 安裝 `shihu 0.1.0` 後，所有函式都以 `shihu_` 為前綴，涵蓋四大數值陣列型別（`float8[]`、`bigint[]`、`int4[]`、`numeric[]`）：

| 分類 | 函式家族 | 支援型別 |
|---|---|---|
| **基礎計數與加總** | `shihu_count`, `shihu_null_count`, `shihu_sum`, `shihu_mean`, `shihu_min`, `shihu_max`, `shihu_range` | `float8[]`, `bigint[]`, `int4[]`, `numeric[]` |
| **離散度與變異** | `shihu_var_samp`, `shihu_var_pop`, `shihu_stddev_samp`, `shihu_stddev_pop`, `shihu_mad` | `float8[]`, `bigint[]`, `int4[]`, `numeric[]` |
| **分位數與順序統計** | `shihu_median`, `shihu_percentile`, `shihu_percentiles`, `shihu_iqr`, `shihu_trimmed_mean` | `float8[]`, `bigint[]`, `int4[]`, `numeric[]` |
| **加權與眾數** | `shihu_weighted_mean`, `shihu_mode` | 4 種數值陣列（`shihu_mode` 另支援 `text[]`） |
| **摘要與分布** | `shihu_summary`（10 指標一次算完）、`shihu_histogram`（等寬自動/指定區間） | `float8[]`, `bigint[]`, `int4[]`, `numeric[]` |
| **跨列陣列彙總** | `shihu_concat_agg(anycompatiblearray)` | 任意陣列型別 |

## PostgreSQL 19.0 真機實測：10 秒上手

先確認環境與安裝結果（Rocky Linux 10.3 `x86_64` + PostgreSQL 19.0）：

```sql
SELECT version();
-- PostgreSQL 19.0 on x86_64-pc-linux-gnu, compiled by gcc (GCC) 14.4.1 20260724 (Red Hat 14.4.1-5), 64-bit

SELECT extname, extversion FROM pg_extension WHERE extname = 'shihu';
-- shihu | 0.1.0

SELECT count(*) AS shihu_funcs FROM pg_proc WHERE proname LIKE 'shihu_%';
-- 91
```

接著直接對三批 `numeric[]` 訂單金額一次算完非空筆數、NULL 數、總額、精確平均與中位數，不需要任何 `LATERAL unnest()`：

```sql
WITH batch_orders(batch_id, amounts) AS (
    VALUES
    ('B-101', ARRAY[1200.00, 1350.50, 980.00, 2100.00, 1450.25]::numeric[]),
    ('B-102', ARRAY[890.00, NULL, 910.00, 4800.00, 950.00]::numeric[]),
    ('B-103', ARRAY[320.00, 320.00, 340.00, 310.00]::numeric[])
)
SELECT
    batch_id,
    shihu_count(amounts) AS n,
    shihu_null_count(amounts) AS nulls,
    shihu_sum(amounts) AS total,
    round(shihu_mean(amounts), 2) AS avg_amt,
    round(shihu_median(amounts)::numeric, 2) AS med_amt
FROM batch_orders
ORDER BY batch_id;
```

實跑輸出：

```text
 batch_id | n | nulls |  total  | avg_amt | med_amt 
----------+---+-------+---------+---------+---------
 B-101    | 5 |     0 | 7080.75 | 1416.15 | 1350.50
 B-102    | 4 |     1 | 7550.00 | 1887.50 |  930.00
 B-103    | 4 |     0 | 1290.00 |  322.50 |  320.00
(3 rows)
```

把同樣的基礎統計（`sum` + `mean` + `stddev_samp`）放大到 10 萬列 × 平均 11.5 元素（115 萬個元素，每列陣列 100% 獨立隨機）單核實測：

- **`float8[]`**：`shihu` **49.90 ms** vs `LATERAL unnest()` **211.87 ms**（快 **4.25 倍**）。
- **`numeric[]`**：`shihu` **106.81 ms** vs `LATERAL unnest()` **337.36 ms**（快 **3.16 倍**）。

SQL 變短了、可讀性變高了，而且執行時間直接掉到原本的四分之一到三分之一。

---

### 系列導覽
- **第 1 篇（本篇）**：告別 `LATERAL unnest()` 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（`shihu`）？
- 下一篇：[石虎 × PG 19（二）：一趟掃描、十項指標——`shihu_summary` 與基礎統計如何守住 `NaN` / `NULL` 邊界](/posts/shihu02-pg19-summary-dispersion-nan-guard/)
- 專案原始碼與完整基準報表：[bunko666-cloud/shihu](https://github.com/bunko666-cloud/shihu)
