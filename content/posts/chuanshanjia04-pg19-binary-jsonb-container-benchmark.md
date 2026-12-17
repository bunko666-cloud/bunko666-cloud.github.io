---
title: "穿山甲（chuanshanjia）× PG 19（四）：從 744 ms 反輸到 79.51 ms 完勝 4.91×——手寫 PG 二進位 JsonbContainer 快路徑"
date: 2026-12-18T07:05:00+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "Rust", "pgrx", "Benchmark", "JSONB", "chuanshanjia", "穿山甲"]
categories: ["PostgreSQL 實戰"]
cover:
  image: "/images/chuanshanjia-hero.png"
  alt: "穿山甲二進位 JsonbContainer 效能基準測試"
  relative: false
---

寫 PostgreSQL 擴充套件最迷人的地方，就是**永遠不要相信「用 Rust 寫就一定快」，一切讓基準測試說話**。

在開發 `chuanshanjia v0.1.0` 的第一版時，我們直接用了 `pgrx::JsonB` 這個開箱即用的型別。結果一跑 30,000 筆 × 15 筆商品明細（共 45 萬個 JSONB 物件）的單核基準測試，數字當場給了我們一記重拳：

- **純 SQL `LATERAL jsonb_array_elements()`**：`302.41 ms`
- **第一版 `pgrx::JsonB`**：`744 ms`（居然反輸 2.5 倍！）

## 瓶頸在哪裡？

翻開 `pgrx::JsonB` 的 `FromDatum` 實作，真相立刻大白：為了把 PostgreSQL 的 `jsonb` 轉成 Rust 的 `serde_json::Value`，`pgrx` 內部先呼叫了 `pg_sys::jsonb_out()` 把整包二進位 `jsonb` 格式化成 JSON 純文字字串，接著再呼叫 `serde_json::from_str()` 把整串文字重新解析成一大棵堆積配置的 `HashMap`/`Vec` 樹！

明明我們只需要從每個物件裡抓出一個 `price` 數字，卻白白把整份 JSONB 做了「二進位 → 文字 → 樹狀堆積物件」的雙重序列化與配置。

## 解法：直讀 PostgreSQL 內部二進位 `JsonbContainer`

既然 PostgreSQL 的 `jsonb` 本身就是高度最佳化的二進位格式（物件的 key 已經按長度與字典序排好，可直接二分搜尋！），我們在 `src/jsonb_fast.rs` 與 `src/numeric_fast.rs` 裡完全繞開 `pgrx::JsonB`：

1. **自訂 `RawJsonb(pg_sys::Datum)`**：直接接收未複製的 `Datum` 並透過 `pg_detoast_datum_packed` 取得 `JsonbContainer` 指標，零文字序列化、零 `serde_json` 配置。
2. **`JsonbIteratorInit` + `JsonbIteratorNext(..., true)`**：以 `skipNested = true` 直接跳著走訪陣列裡的每個頂層物件。
3. **`findJsonbValueFromContainer`（`O(log k)` 二分搜尋）**：針對每個物件直接用 PG 核心的二進位搜尋抓出目標 key（支援點分隔巢狀路徑逐層下鑽）。
4. **`NumericShort` / `NumericLong` 萬進位直轉 `f64`**：在 PostgreSQL 裡 JSONB 數字底層存的是 `Numeric`；我們直接解讀 `n_header` 與 base-10000 `NumericDigit` 陣列，連 `numeric_float8` 的 FFI 呼叫都省了，同時保留對 `NaN`/`Infinity` 的完整防護。

## 優化前後實測成績（PostgreSQL 19.0，Rocky Linux 10.3 `x86_64`）

測試條件：30,000 筆訂單 × 15 筆商品明細（450,000 個物件），單核（`max_parallel_workers_per_gather = 0`），暖快取 5 次中位數，且每一條查詢都實際消費運算結果並核對 Checksum：

| 測試情境 | `chuanshanjia` (ms) | 純 SQL `LATERAL` (ms) | 加速倍率 | Checksum |
|---|---:|---:|---:|:---:|
| Q1 陣列四指標（`sum + avg + min + max`） | **118.85** | 302.41 | **2.54×** | 完全一致 |
| Q2 完整七指標含中位數與標準差（`csj_array_stats`） | **79.51** | 390.48 | **4.91×** | 完全一致 |
| Q3 加權總額（`sum(price × qty)`） | **60.21** | 163.90 | **2.72×** | 完全一致 |
| Q4 依分類加總輸出 `jsonb`（`csj_array_group_sum`） | **105.74** | 226.78 | **2.14×** | 完全一致 |

從 `744 ms` 壓到 `79.51 ms`（單趟七指標，含精確中位數與樣本標準差），整整快了將近 10 倍，也在單核下以 **4.91×** 完勝原生 `LATERAL`！
