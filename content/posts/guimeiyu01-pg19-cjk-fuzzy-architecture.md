---
title: "櫻花鉤吻鮭（guimeiyu）× PG 19 實戰（1）：為什麼 PostgreSQL 需要原生的 Unicode／CJK 模糊比對與台灣主檔引擎"
date: 2026-12-18T08:10:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "guimeiyu", "CJK", "主檔清洗", "台灣野生動物擴充系列"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/guimeiyu-hero.png"
  alt: "櫻花鉤吻鮭 guimeiyu — PostgreSQL 19 Unicode/CJK 模糊比對與台灣主檔正規化擴充"
---

做 ERP、CRM 或電商後台的工程師幾乎都遇過同一個惡夢：同一家客戶在系統裡同時躺著「臺灣積體電路製造股份有限公司」、「台灣積體電路(股)公司」與「　台積電製造　」三筆主檔；同一個寄件地址同時出現「臺北市信義區松仁路三段十二號五樓之三」與「台北市信義區松仁路3段12號5樓-3」。

過去在 PostgreSQL 裡，團隊往往得把資料拉到應用層跑 Python，或是塞進一層又一層的 `regexp_replace` 與 `fuzzystrmatch`（ASCII-centric、且沒有中文門牌與台灣統編邏輯）。**櫻花鉤吻鮭（`guimeiyu`）** 就是為了把這整套「Unicode／CJK 模糊距離 + 台灣主檔清洗檢核 + 批次去重分群」直接搬進 PostgreSQL 19 核心而打造的 Rust（`pgrx`）擴充套件。

## 16 個 `IMMUTABLE PARALLEL SAFE` 函式全景

`guimeiyu v0.1.0` 提供 16 個純函式，全部標註 `IMMUTABLE PARALLEL SAFE`，可直接用於表達式索引（Expression Index）、`CHECK` 約束、生成欄位（Generated Column）與平行掃描：

| 模組 | 函式數量 | 核心能力 |
|---|---:|---|
| Unicode / CJK 距離與相似度 | 7 | `levenshtein`（含 `max_dist` 剪枝）、`damerau_levenshtein`、`levenshtein_sim`、`jaro`、`jaro_winkler`、`ngram_jaccard`、`ngram_dice` |
| 台灣／CJK 主檔清洗與檢核 | 5 | `normalize_cjk`、`normalize_tw_company`、`normalize_tw_address`、`tw_tax_id_valid`（2023 新規）、`tw_national_id_valid`（含新式統一證號） |
| 批次模糊配對與去重分群 | 4 | `best_match`、`best_match_score`、`fuzzy_match_company`、`dedup_clusters`（Union-Find 連通元件） |

## 實機驗證環境與總體成績

所有實測皆於 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + `pgrx 0.19.5`** 執行：

- **編譯品質**：`cargo pgrx package` **0 warnings**，16 / 16 函式皆驗證為 `IMMUTABLE PARALLEL SAFE`。
- **Python 獨立 Oracle**：**400 / 400** 筆全數通過，浮點最大絕對誤差 **`max_abs_err = 0.000e+00`**。
- **單核基準測試**（`SET max_parallel_workers_per_gather = 0`）：台灣統一編號 10 萬筆批次檢核達 **11.06×**（`10.03 ms` vs `110.97 ms`）、CJK Bigram Dice 2 萬組配對達 **6.57×**（`35.53 ms` vs `233.54 ms`）。

專案原始碼與 `v0.1.0` Release 已開源於 [bunko666-cloud/guimeiyu](https://github.com/bunko666-cloud/guimeiyu)。下一篇我們直接切入 Unicode／CJK 編輯距離與相似度演算法的實作細節。
