---
title: "穿山甲（chuanshanjia）× PG 19（一）：告別 LATERAL 展開，用 Rust/pgrx 深入 JSONB 巢穴"
date: 2026-12-18T06:50:00+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "Rust", "pgrx", "JSONB", "chuanshanjia", "穿山甲"]
categories: ["PostgreSQL 實戰"]
cover:
  image: "/images/chuanshanjia-hero.png"
  alt: "穿山甲 (chuanshanjia) — PostgreSQL 19 JSONB 深度處理擴充套件"
  relative: false
---

在 PostgreSQL 專案裡，`jsonb` 幾乎是每個團隊的救命稻草：電商訂單明細、金流 Webhook 回傳、表單動態欄位、系統設定檔快照，全部往一個 `jsonb` 欄位塞進去就對了。

但蜜月期通常只維持到第一次要做報表與稽核的那天——當主管問你「請算一下每張訂單裡所有商品的總金額、中位數單價、按分類加總，順便比對前後兩版設定檔到底改了哪幾個深層欄位」時，你的 SQL 瞬間會長成三層巢狀的 `CROSS JOIN LATERAL jsonb_array_elements(...)` 加上一整頁遞迴 CTE。

這就是我們打造 **穿山甲（[chuanshanjia](https://github.com/bunko666-cloud/chuanshanjia)）** 的理由。穿山甲天生擅長鑽進深層地穴裡精準掘土，而 `chuanshanjia` 就是專為 PostgreSQL 19 設計、用 Rust（`pgrx 0.19.5`）編寫的 `jsonb` 深度處理擴充套件。

## 19 個 `IMMUTABLE PARALLEL SAFE` 函式總覽

`chuanshanjia v0.1.0` 提供四大類、共 19 個開箱即用的 SQL 函式，全數標記為 `IMMUTABLE PARALLEL SAFE`，可安心搭配表達式索引與並行查詢：

1. **零展開物件陣列統計（9 個）**：`csj_array_count`、`csj_array_sum`、`csj_array_avg`、`csj_array_min`、`csj_array_max`、`csj_array_stats`（單趟回傳 7 項指標含中位數與樣本標準差）、`csj_array_weighted_sum`、`csj_array_group_sum`、`csj_array_extract_f64`。全面支援點分隔巢狀路徑（如 `'meta.cost'`）。
2. **遞迴 Diff 與稽核（3 個）**：`csj_diff`、`csj_diff_summary`、`csj_changed_keys`，秒抓深層物件與陣列的新增、刪除與修改。
3. **深層合併與淨化（5 個）**：`csj_deep_merge`、`csj_strip_nulls_deep`、`csj_strip_empty`、`csj_pick`、`csj_omit`。
4. **扁平化與深度檢查（2 個）**：`csj_flatten`、`csj_max_depth`。

## 實測亮點（PostgreSQL 19.0，Rocky Linux 10.3 `x86_64`）

- **403 / 403** 項 Python Oracle 自動化驗算全數通過（`0` 失敗，最大相對誤差 `2.631e-15`）。
- 陣列統計走 PostgreSQL 內部二進位 `JsonbContainer` 直讀快路徑，在 **30,000 筆 × 15 筆明細（45 萬個物件）** 單核測試下，比純 SQL `LATERAL jsonb_array_elements()` 快上 **2.14× 到 4.91×**，且每一項 Checksum 完全一致。

## 台灣野生動物 PostgreSQL 19 擴充套件家族

- **雲豹（[yunbao](https://github.com/bunko666-cloud/yunbao)）**：時序與串流分析
- **石虎（[shihu](https://github.com/bunko666-cloud/shihu)）**：單變數陣列統計
- **台灣黑熊（[heixiong](https://github.com/bunko666-cloud/heixiong)）**：雙變數陣列統計與假設檢定
- **穿山甲（[chuanshanjia](https://github.com/bunko666-cloud/chuanshanjia)）**：零展開 JSONB 深度處理與分析

下一篇我們就實際走進電商訂單明細場景，看看 `csj_array_stats`、`csj_array_weighted_sum` 與 `csj_array_group_sum` 如何把整段 `LATERAL` 子查詢濃縮成一行直覺 SQL。
