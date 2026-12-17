---
title: "台灣黑熊 × PG 19（三）：零展開 OLS 線性回歸與 numeric[] 萬進位快路徑——廣告 ROAS 斜率與預測實戰"
date: 2026-12-18T06:44:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "OLS", "線性回歸", "numeric", "ROAS"]
description: "只看相關係數不知道「多投一萬塊能多賺多少」。這篇用 PostgreSQL 19 實跑台灣黑熊的 heixiong_ols 與 heixiong_ols_predict，直接對財務金額 numeric[] 陣列走萬進位記憶體快路徑算出斜率、R²、斜率標準誤與預算預測，單核加速 4.62×。"
cover:
  image: "/images/posts/heixiong03-pg19-ols-regression-numeric-fast-path/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）OLS 線性回歸與 numeric[] 萬進位快路徑"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 系列第 3 篇。
> 實測環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0**。

## 相關係數只告訴你「方向」，OLS 才告訴你「多投一塊賺幾塊」

行銷部門把三個廣告通路過去 6 週的預算 `spend_k`（萬元）與帶回來的營收 `revenue_k`（萬元）存成精確金額欄位 `numeric[]`。主管問三個很實際的問題：

1. 每個通路的邊際回報（每多投 1 萬塊能增加幾萬營收，也就是斜率 $\hat{\beta}_1$）是多少？
2. 這條回歸線可不可靠（$R^2$、斜率標準誤 `std_err_slope`、殘差標準差 `residual_stddev`）？
3. 如果下週把預算拉到 80 萬元，模型預測營收會落在哪裡？

## 參數順序設計：完全對齊 PostgreSQL 原生 `regr_*(Y, X)`

為了讓熟悉 PostgreSQL 內建統計函式的工程師零心智負擔，台灣黑熊所有回歸函式的參數順序皆與 PostgreSQL `regr_slope(Y, X)` 一致——**第一個參數是應變數 `y`（營收），第二個參數是自變數 `x`（廣告費）**：

```sql
WITH ad_channels(channel, spend_k, revenue_k) AS (
    VALUES
        ('搜尋廣告', ARRAY[10.0, 20.0, 30.0, 40.0, 50.0, 60.0]::numeric[], ARRAY[52.5, 98.0, 149.0, 201.5, 248.0, 302.0]::numeric[]),
        ('社群影音', ARRAY[10.0, 20.0, 30.0, 40.0, 50.0, 60.0]::numeric[], ARRAY[40.0, 62.0, 88.0, 105.0, 142.0, 160.0]::numeric[]),
        ('線下看板', ARRAY[10.0, 20.0, 30.0, 40.0, 50.0, 60.0]::numeric[], ARRAY[80.0, 85.0, 78.0, 90.0, 82.0, 88.0]::numeric[])
)
SELECT
    c.channel,
    o.n,
    round(o.slope::numeric, 4)                                        AS roas_slope,
    round(o.intercept::numeric, 2)                                    AS base_rev,
    round(o.r2::numeric, 4)                                           AS r2,
    round(o.std_err_slope::numeric, 4)                                AS se_slope,
    round(o.residual_stddev::numeric, 2)                              AS resid_sd,
    round(heixiong_ols_predict(c.revenue_k, c.spend_k, 80.0)::numeric, 2) AS pred_at_80k
FROM ad_channels c
CROSS JOIN LATERAL heixiong_ols(c.revenue_k, c.spend_k) o;
```

PG 19.0 實跑輸出：

```text
 channel  | n | roas_slope | base_rev |   r2   | se_slope | resid_sd | pred_at_80k
----------+---+------------+----------+--------+----------+----------+-------------
 搜尋廣告 | 6 |     5.0000 |     0.17 | 0.9995 |   0.0552 |     2.31 |      400.17
 社群影音 | 6 |     2.4486 |    13.80 | 0.9921 |   0.1091 |     4.57 |      209.69
 線下看板 | 6 |     0.1229 |    79.53 | 0.2427 |   0.1085 |     4.54 |       89.36
(3 筆資料)
```

結果一目了然：
- **搜尋廣告**：邊際 ROAS `5.0000`、`r2 = 0.9995`、斜率標準誤僅 `0.0552`，擴量到 80 萬可望帶來 `400.17` 萬營收。
- **社群影音**：邊際 ROAS `2.4486`、`r2 = 0.9921`，穩定有效但效率低於搜尋。
- **線下看板**：截距高達 `79.53` 萬（自然基本盤），但斜率只有 `0.1229`、標準誤高達 `0.1085`、`r2 = 0.2427`——追加預算幾乎不會線性拉動短期營收，不該拿這條線去外推加碼。

## 為什麼 `numeric[]` 能快 4.62×？

在純 SQL 裡對 `numeric[]` 做回歸，必須把每個元素展開成 tuple，再逐筆呼叫 `numeric_float8` 轉型。台灣黑熊在 Rust 層直接解包 PostgreSQL 內部的 `NumericShort` / `NumericLong` 萬進位（base-10000）陣列結構，不經過字串格式化也不配置暫存記憶體，直接累加出 `f64` 送入單趟 Welford 雙變量累加器。

在 50,000 列 × 20 元素的 `numeric[]` 實測中，台灣黑熊完成 `corr + slope + intercept + r2` 僅需 **`98.36 ms`**，對比 `LATERAL unnest()` 的 **`454.67 ms`** 快了 **4.62×**，而且兩邊加總出來的浮點數精確對齊到小數點後第 9 位（`3004609.534440794`）。

---

- 上一篇：[台灣黑熊 × PG 19（二）：Pearson、Spearman 與 Kendall $\tau_b$ 實戰](/posts/heixiong02-pg19-correlation-pearson-spearman-kendall/)
- 下一篇：[台灣黑熊 × PG 19（四）：不裝 pgvector 也能做輕量特徵比對——Dot、L2、L1 與 Cosine 實戰](/posts/heixiong04-pg19-vector-similarity-no-pgvector/)
