---
title: "石虎 × PG 19（六）：雙引擎差分驗證與完整基準報告——Python (NumPy) × Base R × PG 19 實測總結"
date: 2026-12-17T23:55:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "NumPy", "R", "Benchmark", "架構選型"]
description: "統計擴充最怕「算得很快，但小數點第 6 位跟 Python/R 對不起來」。完結篇公開石虎（shihu v0.1.0）的 1,116 項 Python + Base R 雙引擎差分驗證結果、18 項完整基準報表，以及實務上「何時用陣列＋石虎、何時仍該正規化」的選型指南。"
cover:
  image: "/images/posts/shihu06-pg19-dual-oracle-benchmark-guide/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19：Python 與 R 雙引擎驗證與完整基準報告"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 系列第 6 篇（完結篇）。
> 完整開源專案與重現報告見 [bunko666-cloud/shihu](https://github.com/bunko666-cloud/shihu)（`v0.1.0`，PostgreSQL License）。

## 為什麼我們堅持同時拿 Python（NumPy）和 Base R 當裁判？

寫資料庫統計擴充，最容易踩的坑不是「寫不出來」，而是各家統計定義的細微差別：樣本標準差除 `n-1` 還是 `n`？分位數用線性內插（R `type=7` / NumPy `linear` / PG `percentile_cont`）還是最近鄰？切尾平均遇到非整數裁切數是無條件捨去還是線性加權？大數加上極小變異時會不會發生浮點災難性抵銷？

如果只拿自己寫的單元測試驗自己，很容易「程式和測試一起錯」。因此 `shihu v0.1.0` 在發佈前，直接用兩套獨立的業界標準數學引擎——**Python（NumPy）**與**純 Base R**——對全部統計函式跑了一輪自動化差分驗證。

## 雙引擎差分驗證成績單（0 失敗）

在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + `shihu 0.1.0`** 上，針對 30 組涵蓋常態、偏態、極端離群值、全等值、高重複值、大數、極小數、負數與 `NULL` 混合的資料集，共比對 **1,116 項指標**：

| 驗證項目 | 結果 |
|---|---|
| 測試案例數（Cases） | **30** |
| 總指標比對數（Metric Checks） | **1,116** |
| 最大相對誤差 vs Python (NumPy) | **`5.738e-16`**（機器精度等級） |
| 最大相對誤差 vs Base R | **`4.521e-16`**（機器精度等級） |
| 失敗數（Failures） | **0** |

換句話說，在 IEEE-754 雙精度浮點數的 15–17 位有效數字內，`shihu` 的每一個統計結果都與 NumPy 和 R 嚴格對齊；而 `numeric[]` 的 `shihu_sum`、`shihu_mean` 與 `shihu_mode` 更與 PostgreSQL 原生 `unnest()` 精確到最後一位完全一致。

## 完整 18 項單核基準總表（Warm Cache，5 次中位數）

為了避免重複陣列帶來虛假快取紅利，所有基準資料集（`S1` 10 萬列 × ~11.5 元素、`S2` 2 萬列 × 100 元素、`S3` 2 千列 × 1,000 元素）均驗證為 **100% 獨立隨機陣列**：

| 測試項目 | `shihu` (ms) | `LATERAL unnest()` (ms) | 加速倍率 | Temp Blocks (`shihu` / `unnest`) |
|---|---:|---:|---:|---:|
| S1 `float8[]` / Q1 Basic | 49.90 | 211.87 | **4.25x** | 0 / 0 |
| S1 `float8[]` / Q2 Percentiles | 65.08 | 284.38 | **4.37x** | 0 / 0 |
| S1 `float8[]` / Q3 10-metric Summary | 175.41 | 323.20 | **1.84x** | 0 / 0 |
| S1 `float8[]` / Q4 Weighted Mean + Mode | 61.24 | 370.45 | **6.05x** | 0 / 0 |
| S1 `numeric[]` / Q1 Basic | 106.81 | 337.36 | **3.16x** | 0 / 0 |
| S1 `numeric[]` / Q2 Percentiles | 75.06 | 376.02 | **5.01x** | 0 / 0 |
| S1 `numeric[]` / Q3 10-metric Summary | 187.05 | 597.88 | **3.20x** | 0 / 0 |
| S1 `numeric[]` / Q4 Weighted Mean + Mode | 273.64 | 510.76 | **1.87x** | 0 / 0 |
| S2 `float8[]` / Q1 Basic | 34.58 | 241.49 | **6.98x** | 0 / 0 |
| S2 `float8[]` / Q2 Percentiles | 37.95 | 328.40 | **8.65x** | 0 / 0 |
| S2 `float8[]` / Q3 10-metric Summary | 72.58 | 377.91 | **5.21x** | 0 / 0 |
| S2 `float8[]` / Q4 Weighted Mean + Mode | 51.70 | 452.46 | **8.75x** | 0 / 0 |
| S3 `float8[]` / Q1 Basic | 49.30 | 234.68 | **4.76x** | 0 / 0 |
| S3 `float8[]` / Q2 Percentiles | 38.94 | 345.04 | **8.86x** | 0 / 0 |
| S3 `float8[]` / Q3 10-metric Summary | 50.65 | 396.59 | **7.83x** | 0 / 0 |
| S3 `float8[]` / Q4 Weighted Mean + Mode | 69.94 | 479.88 | **6.86x** | 0 / 0 |
| S1 `float8[]` / Q5 H1 Rollup (`concat_agg`) | 70.20 | 497.34 | **7.08x** | 1,590 / 7,321 |
| S1 `numeric[]` / Q5 H1 Rollup (`concat_agg`) | 80.74 | 587.33 | **7.27x** | 2,141 / 5,919 |
| 參考組：115 萬列正規化明細表（`S1_detail`） | — | 192.91 | — | — / 0 |

開啟預設平行查詢後，S2 `Q3 10-metric Summary` 更進一步壓到 **30.09 ms（12.43x）**。

## 實務選型指南：什麼時候該用「陣列＋石虎」，什麼時候仍該正規化？

工具沒有銀彈，我們自己遵循這條非常清楚的界線：

- **適合用「陣列欄位 ＋ 石虎（`shihu`）」的場景**：
  1. 一列天然代表一個批次、一張單據、一段感測窗或一份抽樣結果，查詢時總是整組一起讀出統計。
  2. 需要頻繁做中位數、多分位數、IQR、切尾平均、直方圖或十項摘要，不想承擔 `LATERAL unnest()` 的 tuple 展開成本。
  3. 希望大幅降低資料表列數與 Tuple Header 膨脹，偶爾再透過 `shihu_concat_agg` 做跨月／跨季彙總。
- **仍然應該老實正規化拆明細表的場景**：
  1. 需要對陣列裡的「單一元素」建立 B-Tree 索引、外鍵（Foreign Key）參照或唯一約束。
  2. 會頻繁對批次裡單獨某一筆元素做 `UPDATE` 或 `DELETE`。
  3. 單一陣列動輒超過數十萬個元素且需要局部讀取（此時拆表搭配分區會更合適）。

## 結語

從**雲豹（`yunbao`）**專攻時序與狀態分析，到**石虎（`shihu`）**專攻零展開精確陣列統計，兩套 PostgreSQL 19 Rust 擴充走的是同一條路：**把資料庫本來就該在引擎內部一次算完的事情，用最貼近 PostgreSQL 原生記憶體與語意的方式做到極致。**

歡迎到 [bunko666-cloud/shihu](https://github.com/bunko666-cloud/shihu) 下載試跑、回饋場景或一起把這隻石虎養得更壯！

---

### 系列總覽
1. [石虎 × PG 19（一）：告別 `LATERAL unnest()` 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（`shihu`）？](/posts/shihu01-pg19-zero-unnest-array-stats/)
2. [石虎 × PG 19（二）：一趟掃描、十項指標——`shihu_summary` 與基礎統計如何守住 `NaN` / `NULL` 邊界](/posts/shihu02-pg19-summary-dispersion-nan-guard/)
3. [石虎 × PG 19（三）：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布](/posts/shihu03-pg19-median-percentiles-histogram/)
4. [石虎 × PG 19（四）：加權平均、眾數與跨期彙總——`shihu_concat_agg` 為何比正規化明細表還快 2.39 倍](/posts/shihu04-pg19-weighted-mean-mode-concat-agg/)
5. [石虎 × PG 19（五）：深入 PG 宇宙內部——直讀 `NumericShort`/`NumericLong` 讓 `numeric[]` 逆轉提速 4.84 倍](/posts/shihu05-pg19-numeric-base10000-fast-path/)
6. **石虎 × PG 19（六）**：雙引擎差分驗證與完整基準報告——Python (NumPy) × Base R × PG 19 實測總結（本篇）
