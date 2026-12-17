---
title: "台灣黑熊 × PG 19（一）：從單變量石虎走到雙變量——為什麼我們為 PostgreSQL 19 寫了台灣黑熊（heixiong）？"
date: 2026-12-18T06:40:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "雙變量統計", "Rust", "pgrx", "效能調校"]
description: "算完單一陣列的平均與中位數之後，真實業務馬上會問下一個問題：這兩個陣列有沒有相關？斜率是多少？A/B 兩組延遲差有沒有統計顯著？這篇介紹我們用 Rust（pgrx）打造的開源 PostgreSQL 19 擴充「台灣黑熊（heixiong v0.1.0）」，如何在零展開記憶體單趟中完成 19 組雙變量統計、OLS 回歸、向量比對、雙樣本檢定與離群值偵測。"
cover:
  image: "/images/posts/heixiong01-pg19-bivariate-array-stats/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）PostgreSQL 19 雙變量陣列統計擴充"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 系列第 1 篇。
> [台灣黑熊（heixiong v0.1.0）](https://github.com/bunko666-cloud/heixiong) 是一套用 Rust（`pgrx 0.19.5`）撰寫、專為 PostgreSQL 19 打造的開源零展開（zero-unnest）雙變量陣列統計、OLS 線性回歸、向量相似度、雙樣本假設檢定與離群值偵測擴充，共提供 **19 個函式家族、38 個 `IMMUTABLE PARALLEL SAFE` SQL 函式**。本系列所有 SQL 與數據皆在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0** 上實跑驗證。

## 當報表不再只問「這組數字的平均是多少」

有了 [石虎（shihu）](/posts/shihu01-pg19-zero-unnest-array-stats/) 之後，資料庫裡每一個打包好的 `float8[]` 或 `numeric[]` 陣列都能不經 `LATERAL unnest()` 直接算出平均、標準差、中位數與直方圖。

但業務問題永遠不會停在單一欄位。只要資料表裡一列同時存了**兩個陣列**，問題馬上升級：

- 行銷團隊想看每個通路的「每週廣告費陣列 `spend[]`」與「每週營收陣列 `revenue[]`」：相關係數多少？多投一萬塊能多賺幾萬（斜率）？
- 推薦與檢索系統想把商品的輕量特徵向量 `float8[]` 跟使用者偏好向量算 Cosine 相似度與歐氏距離，卻不想為 20 維小向量硬上整套索引系統。
- 工程團隊做 A/B Test，一列存對照組延遲陣列 `ctrl_ms[]`、另一列存實驗組延遲陣列 `treat_ms[]`：平均差 30 ms 是運氣還是真的變快？**雙尾 $p$ 值是多少？**
- 產線感測窗一分鐘打包 10 筆溫度，哪一個位置（`idx`）突然飆高？

在純 SQL 裡，這些問題要不是得寫多層 `LATERAL unnest(x, y)` 炸出百萬列暫存 tuple，就是 PostgreSQL 原生根本沒有內建（例如精確雙尾 $p$ 值、$O(n \log n)$ Kendall $\tau_b$、抗干擾 MAD 離群值偵測），最後只好把整張表拉出資料庫交給 Python 或 R 算。

## 台灣黑熊（`heixiong`）的五大核心能力

台灣黑熊延續石虎的「零展開＋直讀記憶體」設計，同時複用 `NumericShort` / `NumericLong` 萬進位快路徑直讀 `numeric[]`，把五大類分析收進 19 個函式家族（全部同時提供 `float8[]` 與 `numeric[]` 雙重載）：

| 類別 | 函式家族 | 解決的現場問題 |
|---|---|---|
| **相關與共變異數** | `heixiong_covar_samp`、`heixiong_covar_pop`、`heixiong_corr`、`heixiong_spearman`、`heixiong_kendall` | 線性與單調非線性相關、平手排序、抗離群值排序相關 |
| **OLS 線性回歸** | `heixiong_ols`（7 欄位）、`heixiong_ols_slope`、`heixiong_ols_intercept`、`heixiong_ols_r2`、`heixiong_ols_predict` | 斜率、截距、$R^2$、斜率標準誤、殘差標準差與單點預測（參數順序 `(y, x)` 對齊 PG `regr_*`） |
| **向量相似度與距離** | `heixiong_dot`、`heixiong_l2_distance`、`heixiong_l1_distance`、`heixiong_cosine_sim` | 輕量特徵比對、方向 vs 距離同時判斷 |
| **雙樣本假設檢定** | `heixiong_welch_t`、`heixiong_mann_whitney` | A/B Test 精確雙尾 $p$ 值（含不規則 Incomplete Beta 與無母數 tie-corrected 檢定） |
| **標準化與離群值偵測** | `heixiong_zscore`、`heixiong_outliers_iqr`、`heixiong_outliers_mad` | 保留 NULL 位置的 Z-score 轉換、1-based 異常索引定位 |

## 實機數據先看重點：2.00× 到 12.37× 單核加速 + 751 項雙引擎 0 誤差

在 **50,000 列 × 20 元素**（共 100 萬對數值、100% 獨立隨機陣列、單核 `max_parallel_workers_per_gather = 0`、Warm Cache 5 次中位數）的 PostgreSQL 19.0 實測中：

- `float8[]` Pearson + OLS 4 指標：`69.76 ms` vs `168.65 ms`（**2.42×**）
- `float8[]` 向量 Dot + L2 + Cosine：`49.72 ms` vs `178.18 ms`（**3.58×**）
- `float8[]` Spearman + Kendall $\tau_b$：`113.21 ms` vs `1399.88 ms`（**12.37×**，且 SQL 對照組只算 Spearman 尚未算 Kendall）
- `numeric[]` 向量 Dot + L2 + Cosine：`72.81 ms` vs `895.66 ms`（**12.30×**）

同時所有 38 個 SQL 函式皆通過 **Python（NumPy 2.5.5 + SciPy 1.18.1）與 Base R（4.6.2）雙引擎 751 項差分驗證，0 失敗**（對 Python 最大相對誤差 `1.640e-12`，對 R 最大相對誤差 `9.179e-12`）。

如果你第一次接觸台灣黑熊，也可以先花 5 分鐘看 [番外篇：3 列資料、5 分鐘看懂台灣黑熊](/posts/heixiong07-pg19-five-minute-mini-example/)，再一路往下讀完整 6 篇實戰！

---

- 下一篇：[台灣黑熊 × PG 19（二）：Pearson、Spearman 與 Kendall $\tau_b$ 實戰——為什麼一顆離群值就能把相關係數炸掉？](/posts/heixiong02-pg19-correlation-pearson-spearman-kendall/)
- 開源專案：[github.com/bunko666-cloud/heixiong](https://github.com/bunko666-cloud/heixiong)
