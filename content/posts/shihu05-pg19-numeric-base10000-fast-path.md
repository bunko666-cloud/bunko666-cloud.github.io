---
title: "石虎 × PG 19（五）：深入 PG 宇宙內部——直讀 NumericShort/NumericLong 讓 numeric[] 逆轉提速 4.84 倍"
date: 2026-12-17T23:54:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "numeric", "Rust", "pgrx", "效能調校"]
description: "第一輪基準測試裡，float8[] 已經快了 4 到 8 倍，唯獨 numeric[] 基礎統計反倒只有 0.65x 輸給 unnest()？這篇完整拆解我們如何放棄高層封裝、直接讀取 PostgreSQL 穩定的 NumericShort/NumericLong base-10000 內部格式，讓 numeric[] 一舉逆轉提速 4.84 倍。"
cover:
  image: "/images/posts/shihu05-pg19-numeric-base10000-fast-path/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19：直讀 NumericShort/NumericLong base-10000 快路徑"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 系列第 5 篇。
> 所有實測皆於 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + [shihu v0.1.0](https://github.com/bunko666-cloud/shihu)** 完成。

## 一盆冷水：`float8[]` 跑贏 8 倍，`numeric[]` 卻只跑出 0.65x？

在 `shihu` 第一輪優化跑完基準測試時，`float8[]` 全線已經衝上 **1.84x–8.72x**，看起來一片大好。但翻到 `S1 numeric[]`（10 萬列 × ~11.5 元素）的 `Q1 Basic (sum+mean+sd)` 那一行時，我們自己都愣住了：

- `shihu`：**521.04 ms**
- `LATERAL unnest()`：**337.46 ms**（**0.65x**，我們竟然跑輸原生的 `unnest()`！）

為什麼不展開陣列反而更慢？拿剖析思維一查，元兇立刻浮出水面：`pgrx` 的高層安全型別 `AnyNumeric` 底層是 `Box<[u8]>`。每當我們呼叫 `Array<AnyNumeric>::iter()` 走過一個元素，它就會在 Rust heap 上做一次 `malloc` + `memcpy` + `free`，再加上每次加法呼叫一次 `numeric_is_nan` 與 `numeric_add` FFI。

10 萬列 × 11.5 個元素 × 3 個函式（`sum` + `mean` + `stddev_samp`），光是那一個查詢就白白做了 **345 萬次 Rust heap 分配**和 **460 萬次 FFI 往返**！

## 關鍵架構決定：貼緊 PG 宇宙的穩定內部格式，才是真的 Extension

面對這個瓶頸，我們面臨兩個選擇：
- 繞道轉成字串或浮點數再算：快，但會引入與 PG 原生 `numeric` 不同的捨入誤差。
- **直讀 PostgreSQL 穩定的 `NumericShort` / `NumericLong` 內部二進位格式**：PostgreSQL 的 `numeric` 底層幾十年來都是極其穩定的 **base-10000（萬進位）`int16` 陣列**，標頭裡已經清清楚楚寫著正負號、權重（`weight`）、小數位數（`dscale`）以及 2-bit 特殊值旗標（`NaN` / `+Infinity` / `-Infinity`）。

既然我們寫的是 PostgreSQL Extension，就應該像真正的 PG 內部元件一樣，直接站在 PG 穩定結構的肩膀上。

### `numeric_fast.rs` 的四個核心設計

1. **零分配陣列走訪**：直接讀取 `ArrayType` 的原始資料指標與 null bitmap，整個陣列走完 **0 次 `Box<[u8]>` 分配**。
2. **2-bit 零 FFI 特殊值攔截**：解開短/長 varlena 標頭後，直接用位元遮罩檢查 `NUMERIC_SPECIAL` 旗標，一遇到 `NaN` / `+Infinity` / `-Infinity` 立刻報錯，完全不呼叫 FFI。
3. **單趟 `i128` 定點累加（`10000^-2` 刻度）與零 FFI `f64` 轉換**：99.9% 的真實商業金額、感測器小數都落在 8 位小數以內且總位數遠小於 38 位，整組陣列直接在 CPU 暫存器裡用 `i128` 一趟加完，最後才組出 **1 個** PG `Numeric` varlena 回傳；`shihu_mode` 亦直接用 `i128` 精確鍵排序，零 FFI 比較。
4. **自動無縫回退 PG 原生引擎**：一旦遇到超過 8 位小數（例如 18 位奈米級精度）或超過 38 位的超大數（例如 45 位數），立刻無縫切回 PostgreSQL 原生 `numeric_add` / `numeric_float8` / `numeric_cmp`，保證 100% 任意精度不溢位、不丟位數。

## 實測結果：`numeric[]` 全線逆轉，最高提速 4.84 倍

先驗證精確度——把一般 2 位小數金額、18 位高精度小數（觸發回退）、與 45 位超大數（觸發回退）同時跟 PG 原生 `unnest()` 逐位比對：

```sql
WITH cases(name, arr) AS (
    VALUES
    ('currency_2dp',  ARRAY[123.45, -123.45, 0.00, 50.25]::numeric[]),
    ('high_scale_18', ARRAY[0.000000000000123456, 1.000000000000000001, -0.5]::numeric[]),
    ('huge_45digits', ARRAY[123456789012345678901234567890123456789012345.12, 999999999999999999999999999999999999999999999.88]::numeric[])
)
SELECT
    c.name,
    shihu_sum(c.arr) AS shihu_total,
    shihu_sum(c.arr) = u.pg_sum AS sum_exact,
    shihu_mean(c.arr) = u.pg_avg AS mean_exact
FROM cases c
CROSS JOIN LATERAL (SELECT sum(x) AS pg_sum, avg(x) AS pg_avg FROM unnest(c.arr) x) u
ORDER BY c.name;
```

實跑輸出：

```text
     name      |                    shihu_total                    | sum_exact | mean_exact 
---------------+---------------------------------------------------+-----------+------------
 currency_2dp  |                                             50.25 | t         | t
 high_scale_18 |                              0.500000000000123457 | t         | t
 huge_45digits | 1123456789012345678901234567890123456789012345.00 | t         | t
(3 rows)
```

全數一字不差。再看 `S1 numeric[]`（10 萬列 × ~11.5 元素）在直讀改造前後的單核實測對比：

| 查詢 | 改造前（`AnyNumeric`） | 改造後（直讀 base-10000） | 相比 `unnest()` | 自身提速 |
|---|---:|---:|---:|---:|
| **Q1 Basic**（sum+mean+sd） | 521.04 ms (0.65x) | **106.81 ms** | **3.16x** | **4.88x** |
| **Q2 Percentiles**（p25/50/75/95） | 267.76 ms (1.42x) | **75.06 ms** | **5.01x** | **3.57x** |
| **Q3 10-metric Summary** | 399.57 ms (1.52x) | **187.05 ms** | **3.20x** | **2.14x** |
| **Q4 Weighted Mean + Mode** | 500.52 ms (1.02x) | **273.64 ms** | **1.87x** | **1.83x** |
| **Q5 H1 Rollup**（concat_agg+median） | 265.85 ms (2.24x) | **80.74 ms** | **7.27x** | **3.29x** |

這個改造帶來的收穫不只是快了 2 到 5 倍，更證實了一件事：**當你貼著 PostgreSQL 原生記憶體格式走，速度和精確度並不是二選一，而是同一件事。**

---

### 系列導覽
- 上一篇：[石虎 × PG 19（四）：加權平均、眾數與跨期彙總——`shihu_concat_agg` 為何比正規化明細表還快 2.39 倍](/posts/shihu04-pg19-weighted-mean-mode-concat-agg/)
- **第 5 篇（本篇）**：深入 PG 宇宙內部——直讀 `NumericShort`/`NumericLong` 讓 `numeric[]` 逆轉提速 4.84 倍
- 下一篇：[石虎 × PG 19（六）：雙引擎差分驗證與完整基準報告——Python (NumPy) × Base R × PG 19 實測總結](/posts/shihu06-pg19-dual-oracle-benchmark-guide/)
