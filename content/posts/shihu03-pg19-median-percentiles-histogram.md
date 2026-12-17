---
title: "石虎 × PG 19（三）：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布"
date: 2026-12-17T23:52:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "中位數", "分位數", "直方圖", "陣列統計"]
description: "一筆 12,500 元的企業大單混在九筆 200 元散客裡，平均客單價瞬間被拉高將近 6 倍。這篇用石虎（shihu v0.1.0）在 PostgreSQL 19 實測 O(n) 中位數、一次算多個分位數、IQR、切尾平均與等寬直方圖，不拆表直接看清真實分布。"
cover:
  image: "/images/posts/shihu03-pg19-median-percentiles-histogram/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19：中位數、分位數、切尾平均與直方圖"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 系列第 3 篇。
> 所有 SQL 均在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + [shihu v0.1.0](https://github.com/bunko666-cloud/shihu)** 上實跑驗證。

## 為什麼「平均客單價 1,480 元」會讓門市店長一頭霧水？

門市日報表顯示台北一號店今天的平均客單價高達 **1,480 元**，總部行銷團隊以為客群突然升級，差點改推高單價組合。店長把今天 10 筆訂單攤開一看才笑出來：前面 9 筆都是 180 到 350 元的便當飲料，只是剛好有一家公司中午訂了 12,500 元的會議餐盒。

實務上想看懂一組數字的「真實長相」，光看平均數遠遠不夠，還需要同時看：
- **中位數（Median）與四分位距（IQR）**：不受單一極端值干擾的中心與離散範圍。
- **多分位數（P25 / P50 / P75 / P90 / P95）**：看尾部有多長。
- **切尾平均（Trimmed Mean）**：兩端各削掉 10% 極端值後的穩健平均。
- **直方圖（Histogram）**：直接把數值分桶，一眼看出哪個價位帶最集中。

## 先看結論（白話版）

1. **`shihu_median` 不做完整排序**：內部採用 `O(n)` 快速選擇演算法（`select_nth_unstable_by`），對長陣列比完整 `O(n log n)` 排序省下大量比較成本。
2. **一次要多個分位數，請用 `shihu_percentiles(arr, ARRAY[...])`**：只排一次序就把 P25、P50、P75、P90、P95 全部線性內插算出來（與 PostgreSQL 原生 `percentile_cont`、NumPy `linear`、R `type=7` 定義完全一致）。
3. **`shihu_histogram` 直接吐出每桶區間、筆數與占比**：支援自動範圍 `shihu_histogram(arr, bins)` 與固定區間 `shihu_histogram(arr, bins, min_val, max_val)`，方便不同門市之間用同一套刻度對比。

## PostgreSQL 19.0 真機實測

先用台北一號店那 10 筆訂單（9 筆散客 + 1 筆 12,500 元大單）一次比較所有穩健指標：

```sql
WITH order_dist(store, amts) AS (
    VALUES
    ('Taipei-01', ARRAY[180, 210, 220, 240, 250, 260, 280, 310, 350, 12500]::float8[])
)
SELECT
    store,
    round(shihu_mean(amts)::numeric, 2) AS raw_mean,
    round(shihu_median(amts)::numeric, 2) AS median,
    round(shihu_percentile(amts, 0.90)::numeric, 2) AS p90,
    shihu_percentiles(amts, ARRAY[0.25, 0.50, 0.75, 0.90, 0.95]) AS pcts,
    round(shihu_iqr(amts)::numeric, 2) AS iqr,
    round(shihu_trimmed_mean(amts, 0.10)::numeric, 2) AS trim10
FROM order_dist;
```

實跑輸出：

```text
   store   | raw_mean | median |   p90   |                         pcts                         |  iqr  | trim10 
-----------+----------+--------+---------+------------------------------------------------------+-------+--------
 Taipei-01 |  1480.00 | 255.00 | 1565.00 | {225,255,302.5,1564.9999999999957,7032.499999999987} | 77.50 | 265.00
(1 row)
```

對比一目了然：`raw_mean` 被拉到 `1480.00`，但 `median`（`255.00`）與上下各切掉 10% 的 `trim10`（`265.00`）立刻還原了真實散客水準，而且 `iqr`（`77.50`）說明中間一半的客單價其實非常集中。

接著用 `shihu_histogram` 把一般散客金額固定切成 `[0, 500]` 共 4 個等寬區間：

```sql
SELECT *
FROM shihu_histogram(
    ARRAY[180, 210, 220, 240, 250, 260, 280, 310, 350, 480]::float8[],
    4, 0, 500
);
```

實跑輸出：

```text
 bin_index | bin_low | bin_high | count | proportion 
-----------+---------+----------+-------+------------
         1 |       0 |      125 |     0 |          0
         2 |     125 |      250 |     4 |        0.4
         3 |     250 |      375 |     5 |        0.5
         4 |     375 |      500 |     1 |        0.1
(4 rows)
```

每一桶的 `bin_low`、`bin_high`、`count` 與占比 `proportion` 直接一張表就吐出來，前端圖表拿到就能直接畫。

### 效能實測：多分位數查詢最高快 **8.86 倍**

在單核基準測試 `Q2 Percentiles (p25/p50/p75/p95)` 中，對比 `LATERAL unnest()` + `percentile_cont`：

| 資料集 | `shihu_percentiles` | `LATERAL unnest()` | 加速倍率 |
|---|---:|---:|---:|
| S1 `float8[]`（10 萬列 × ~11.5） | **65.08 ms** | 284.38 ms | **4.37x** |
| S1 `numeric[]`（10 萬列 × ~11.5） | **75.06 ms** | 376.02 ms | **5.01x** |
| S2 `float8[]`（2 萬列 × 100） | **37.95 ms** | 328.40 ms | **8.65x** |
| S3 `float8[]`（2 千列 × 1,000） | **38.94 ms** | 345.04 ms | **8.86x** |

陣列越長、分位數越多，`shihu_percentiles` 省下展開與排序開銷的優勢就越誇張。

---

### 系列導覽
- 上一篇：[石虎 × PG 19（二）：一趟掃描、十項指標——`shihu_summary` 與基礎統計如何守住 `NaN` / `NULL` 邊界](/posts/shihu02-pg19-summary-dispersion-nan-guard/)
- **第 3 篇（本篇）**：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布
- 下一篇：[石虎 × PG 19（四）：加權平均、眾數與跨期彙總——`shihu_concat_agg` 為何比正規化明細表還快 2.39 倍](/posts/shihu04-pg19-weighted-mean-mode-concat-agg/)
