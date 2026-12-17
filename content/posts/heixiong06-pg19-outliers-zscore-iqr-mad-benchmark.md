---
title: "台灣黑熊 × PG 19（六）：Z-score 遮蔽效應與抗干擾 IQR／MAD 離群值偵測 + 雙引擎 751 項驗證與完整基準"
date: 2026-12-18T07:30:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "離群值偵測", "IQR", "MAD", "Benchmark"]
description: "為什麼溫度從 25°C 暴衝到 68.5°C，傳統 |Z-score| > 3 卻完全沒告警？這篇用 PostgreSQL 19 實測 Z-score 遮蔽效應、heixiong_outliers_iqr 與 heixiong_outliers_mad，並完整公開台灣黑熊 v0.1.0 的 751 項 Python/R 雙引擎差分驗證與 50,000 列單核基準報告。"
cover:
  image: "/images/posts/heixiong06-pg19-outliers-zscore-iqr-mad-benchmark/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）離群值偵測與雙引擎驗證、完整效能基準報告"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 系列完結篇（第 6 篇）。
> 實測環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0**。

## 為什麼溫度從 25°C 暴衝到 68.5°C，傳統 `|Z| > 3` 卻完全沒響警報？

產線溫度感測器 `FAB-TEMP-01` 的一個 10 筆量測窗裡，正常讀數都穩穩落在 `24.8–25.4°C`，只有第 9 筆突然飆到 **`68.5°C`**。

如果你用傳統規則「$|z| > 3.0$ 才告警」，來看看在 PostgreSQL 19.0 裡實跑 `heixiong_zscore`、IQR 與 MAD 的差別：

```sql
WITH sensor(device_id, readings) AS (
    VALUES
        ('FAB-TEMP-01', ARRAY[25.1, 25.3, 24.9, 25.2, 25.0, 25.4, 24.8, 25.1, 68.5, 25.2]::float8[])
)
SELECT
    device_id,
    (SELECT array_agg(round(v::numeric, 2)) FROM unnest(heixiong_zscore(readings)) v) AS zscores
FROM sensor;

WITH sensor(device_id, readings) AS (
    VALUES
        ('FAB-TEMP-01', ARRAY[25.1, 25.3, 24.9, 25.2, 25.0, 25.4, 24.8, 25.1, 68.5, 25.2]::float8[])
)
SELECT 'IQR' AS method, o.idx, o.val, o.bound AS detail
FROM sensor s, LATERAL heixiong_outliers_iqr(s.readings, 1.5) o
UNION ALL
SELECT 'MAD' AS method, m.idx, m.val, round(m.mod_zscore::numeric, 2)::text AS detail
FROM sensor s, LATERAL heixiong_outliers_mad(s.readings, 3.5) m;
```

PG 19.0 實跑輸出：

```text
  device_id  |                           zscores
-------------+--------------------------------------------------------------
 FAB-TEMP-01 | {-0.32,-0.30,-0.33,-0.31,-0.32,-0.30,-0.34,-0.32,2.85,-0.31}
(1 筆資料)

 method | idx | val  | detail
--------+-----+------+--------
 IQR    |   9 | 68.5 | high
 MAD    |   9 | 68.5 | 194.93
(2 筆資料)
```

這就是統計學上有名的 **遮蔽效應（Masking Effect）**：在 $n = 10$ 的小視窗裡，任何單一元素理論上的最大樣本 Z-score 都不會超過 $\frac{n - 1}{\sqrt{n}} \approx 2.846$！所以 `68.5°C` 靠自己把平均值與標準差一起拉高，Z-score 停在 **`2.85`**，硬生生躲過 `|z| > 3` 的警報。

反觀以中位數與四分位距為基底的 `heixiong_outliers_iqr` 與 Iglewicz-Hoaglin 修正 Z-score（`heixiong_outliers_mad`，公式 $0.6745 \cdot (x - \text{median}) / \text{MAD}$），完全不被單點異常污染，直接回傳 1-based 索引 **`idx = 9, val = 68.5`**（MAD 修正 Z-score 高達 **`194.93`**），一槍命中！

---

## 台灣黑熊 v0.1.0 雙引擎差分驗證總結

我們以獨立腳本對全部 19 個函式家族（38 個 `float8[]` 與 `numeric[]` SQL 函式）進行多組線性、非線性、平手排序、極端離群值、含 NULL 元素、`NaN`/`Inf` 邊界與退化輸入測試，同時與兩套獨立統計引擎逐筆比對：

- **對照引擎 1**：Python `3.12` + `NumPy 2.5.5` + `SciPy 1.18.1`
- **對照引擎 2**：Base R `4.6.2`
- **驗證總數**：**`751 / 751` 全數通過（0 失敗）**
- **最大相對誤差**：對 Python **`1.640e-12`**、對 Base R **`9.179e-12`**

## 完整單核效能基準報告（PostgreSQL 19.0）

- **環境**：Rocky Linux 10.3（`x86_64`）、PostgreSQL 19.0、`heixiong 0.1.0`（Rust `1.100.1`、`cargo-pgrx 0.19.5` release build）
- **資料集**：`50,000` 列 × `20` 元素（`1,000,000` 對數值，`50,000 / 50,000` 100% 獨立隨機陣列）
- **模式**：單核（`SET max_parallel_workers_per_gather = 0`）、Warm Cache、5 次中位數

| 測試案例 | `heixiong` (ms) | `LATERAL unnest()` (ms) | 加速倍數 |
|---|---:|---:|---:|
| `float8[]` / Q1 Pearson + OLS (`corr`, `slope`, `intercept`, `r2`) | 69.76 | 168.65 | **2.42×** |
| `float8[]` / Q2 OLS 7 指標摘要（`heixiong_ols`） | 71.40 | 142.72 | **2.00×** |
| `float8[]` / Q3 向量 Dot + L2 + Cosine | 49.72 | 178.18 | **3.58×** |
| `float8[]` / Q4 Spearman + Kendall $\tau_b$（SQL 僅算 Spearman） | 113.21 | 1399.88 | **12.37×** |
| `float8[]` / Q5 Welch's t 檢定（黑熊含精確 $p$ 值；SQL 僅算 t 值） | 86.21 | 189.97 | **2.20×** |
| `numeric[]` / Q1 Pearson + OLS (`corr`, `slope`, `intercept`, `r2`) | 98.36 | 454.67 | **4.62×** |
| `numeric[]` / Q2 向量 Dot + L2 + Cosine | 72.81 | 895.66 | **12.30×** |
| `numeric[]` / Q3 Welch's t 檢定（黑熊含精確 $p$ 值；SQL 僅算 t 值） | 94.94 | 335.98 | **3.54×** |

## 系列導覽與下一步

- [番外篇：3 列資料、5 分鐘看懂台灣黑熊（新手入門迷你案例）](/posts/heixiong07-pg19-five-minute-mini-example/)
- 開源倉庫與 Release：[github.com/bunko666-cloud/heixiong](https://github.com/bunko666-cloud/heixiong)（PostgreSQL License）
- 同家族 PostgreSQL 19 擴充：[雲豹（yunbao）時序分析](https://github.com/bunko666-cloud/yunbao)｜[石虎（shihu）單變量陣列統計](https://github.com/bunko666-cloud/shihu)
