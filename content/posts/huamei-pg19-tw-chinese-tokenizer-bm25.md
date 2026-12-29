---
title: "台灣畫眉 huamei 0.2.1：純台灣語料 Rust PostgreSQL 19 繁體中文斷詞、原生 GIN 全文檢索、Okapi BM25F 與獨立 CLI"
date: 2026-12-20T18:20:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "繁體中文斷詞", "GIN", "BM25", "台灣畫眉", "huamei"]
categories: ["台灣野生動物系列"]
description: "100% 零 OpenCC，以自建 Unihan 引擎，以國家教育研究院官方詞頻表、Unicode 18.0.0 Unihan 與 DAG 分詞邊界感知兩岸慣用語引擎打造純台灣繁體中文全文檢索擴充 huamei 0.2.1，提供 22 支 IMMUTABLE / PARALLEL SAFE 函式與 2.4 MiB 獨立 CLI。"
cover:
  image: "/images/huamei-hero.jpg"
  alt: "台灣畫眉 huamei：純台灣語料 Rust PostgreSQL 19 繁體中文斷詞、原生 GIN 與 Okapi BM25F"
---

PostgreSQL 內建的 `tsvector` 與 GIN 倒排索引對英文與歐陸語系表現極佳，但遇到台灣繁體中文長句時，少了詞彙邊界就會整段黏在一起，讓全文檢索與精準排序無從著手。過去常見的做法是把資料搬出資料庫，交給外部搜尋引擎或應用層腳本分詞再寫回，不只增加網路往返與同步延遲，也破壞了單一資料源的一致性。

**台灣畫眉（`huamei`）0.2.1** 是台灣野生動物系列的第 16 號 PostgreSQL 19 純 Rust 擴充套件。從設計第一天起，`huamei` 就以**純台灣在地化語料**為核心，直接把分詞、簡繁與兩岸慣用語對齊、原生 GIN 橋接、Okapi BM25 / BM25F 精排與 `<mark>` 摘要高亮全部搬進 PostgreSQL 記憶體內執行，並以同一份核心函式庫編譯出零依賴的獨立命令列工具。

## 純台灣官方與開源語料內嵌設計

`huamei` 不依賴任何外部詞典檔、Python 執行期或 C++ 函式庫，所有語料於編譯期壓縮內嵌，執行期透過 `OnceLock` 惰性載入一次即可跨查詢共用：

- **台灣繁體詞頻詞典（`tw_dict.tsv.gz`，849.1 KiB，162,325 筆）**：整合國家教育研究院（NAER）《COCT 通用詞頻表 114 年 12 月定稿》與《臺灣華語文能力基準詞表（TBCL）2026 修訂版》（CC BY），搭配 自建零 OpenCC Unihan 引擎`TWPhrases`（Apache-2.0）以及台灣地名、交通、法規與軟體工程常用詞彙，天然識別「台北捷運」、「悠遊卡」、「統一發票」、「載具歸戶」等在地詞組。
- **詞組級簡繁與台灣慣用語轉換**：內嵌 自建零 OpenCC Unihan 引擎`STPhrases`（49,302 筆）、`STCharacters`（3,881 筆）、`TWPhrases`（888 筆）與 `TWVariants`（40 筆），單趟最長前綴匹配解決一簡多繁與兩岸用語差異：
  - `huamei_s2t('皇后以后头发发展')` 輸出 `皇后以後頭髮發展`
  - `huamei_s2tw('软件数据库内存服务器网络信息')` 輸出 `軟體資料庫記憶體伺服器網路資訊`
  - 內建台灣異體字折疊（如「臺」折疊為「台」）與台灣高頻同義詞組（如「筆電」與「筆記型電腦」、「發票」與「統一發票」）。

## 三 Crate 工作區與 22 支純函式

整個專案採 Rust Workspace 三 crate 分層，讓資料庫擴充與命令列工具共用 100% 相同的演算法：

- `huamei-core`：DAG Viterbi 動態規劃分詞（`accurate` / `search` / `full` 三模式與 `custom_dict`）、自建零 OpenCC Unihan 引擎詞組級轉換、台灣同義詞展開、Okapi BM25、多欄位加權 BM25F、逐詞得分解釋與偏移量保留 `<mark>` 摘要。
- `huamei-pg`：以 `pgrx` 0.19 編譯為 `huamei.so`（4.8 MiB），提供 **22 支函式，全數標記為 `IMMUTABLE`、`PARALLEL SAFE`、`STRICT`**，可直接建置表達式 GIN 索引並完整參與 PostgreSQL 19 平行查詢。
- `huamei-cli`：單一可執行檔 `huamei`（2.4 MiB），提供 `normalize`、`s2t`、`s2tw`、`tokenize`、`bm25-explain` 與 `search` 本地目錄全文檢索。

| 分類 | 函式名稱 | 用途 |
| :--- | :--- | :--- |
| 正規化 | `huamei_normalize(text, opts)` | 全半形、小寫、自建零 OpenCC Unihan 引擎簡轉台繁、異體字折疊 |
| 正規化 | `huamei_s2t(text)` | 詞組級簡體轉繁體（一簡多繁消歧） |
| 正規化 | `huamei_s2tw(text)` | 簡體與大陸詞彙轉台灣正體慣用語 |
| 正規化 | `huamei_is_stopword(text)` | 判斷繁中／英文停用詞 |
| 分詞 | `huamei_tokenize(text, opts)` | DAG 分詞（支援 `accurate`、`search`、`full`、`custom_dict`） |
| 分詞 | `huamei_tokenize_positions(text, opts)` | 回傳含字元起訖偏移量與詞類的 JSON |
| 分詞 | `huamei_index_text(text, opts)` | 空白分隔詞元字串 |
| GIN 橋接 | `huamei_to_tsvector(text, opts)` | 產生帶位置資訊的原生 `tsvector` |
| GIN 橋接 | `huamei_to_tsvector_weighted(text, weight, opts)` | 產生帶權重（`A`/`B`/`C`/`D`）的 `tsvector` |
| GIN 橋接 | `huamei_tsquery_text(query, opts)` | 組合查詢語法（支援 `and`/`or`/`phrase`/`proximity`/`prefix`/`synonyms`） |
| GIN 橋接 | `huamei_to_tsquery(query, opts)` | 產生原生 `tsquery` 供 `@@` 索引檢索 |
| 排序 | `huamei_bm25_idf(df, total_docs)` | Okapi BM25 平滑 IDF 計算 |
| 排序 | `huamei_bm25_score(...)` | 單詞 BM25 分數 |
| 排序 | `huamei_bm25_doc(doc, query, avg_doc_len, opts)` | 單文件 BM25 精排分數 |
| 排序 | `huamei_bm25f_doc(fields, weights, query, opts)` | 多欄位加權 BM25F（例如標題權重 3.0、內文 1.0） |
| 排序 | `huamei_bm25_explain(doc, query, avg_doc_len, opts)` | 逐詞回傳 TF、IDF 與貢獻分數 JSON |
| 排序 | `huamei_bm25_rank(docs, query, opts)` | 批次文件語料庫級 BM25 排序與摘要 |
| 分析 | `huamei_snippet(doc, query, opts)` | 保留原始字元位置的 `<mark>` 高亮摘要 |
| 分析 | `huamei_term_freq(text, opts)` | 詞頻統計 JSON |
| 分析 | `huamei_keywords(text, top_k, opts)` | Top-K 關鍵詞擷取 |
| 分析 | `huamei_similarity(text_a, text_b, opts)` | 分詞餘弦相似度 |
| 版本 | `SELECT extversion FROM pg_extension WHERE extname = 'huamei'` | 擴充版本（沒有版本函式） |

## SQL 實戰範例

```sql
CREATE EXTENSION huamei;

-- 1. 詞組級簡轉繁與兩岸慣用語轉台灣正體
SELECT huamei_s2t('皇后以后头发发展') AS s2t_phrase,
       huamei_s2tw('软件数据库内存服务器网络信息') AS s2tw_idiom;

-- 2. 短語、鄰近度、前綴自動補全與台灣同義詞查詢
SELECT huamei_tsquery_text('台北資料庫', '{"operator":"phrase"}') AS q_phrase,
       huamei_tsquery_text('台北資料庫', '{"operator":"proximity","proximity":3}') AS q_prox,
       huamei_tsquery_text('台北資', '{"prefix":true}') AS q_prefix,
       huamei_tsquery_text('筆電', '{"synonyms":true}') AS q_syn;

-- 3. 多欄位加權 tsvector 與 BM25F 精排
SELECT huamei_to_tsvector_weighted('台北捷運悠遊卡', 'A')
    || huamei_to_tsvector_weighted('統一發票載具歸戶', 'B') AS weighted_tsv;

SELECT huamei_bm25f_doc(
         '{"title":"台北資料庫","body":"今日天氣晴朗"}'::jsonb,
         '{"title":3.0,"body":1.0}'::jsonb,
         '台北資料庫'
       ) AS title_score;
```

## PostgreSQL 19.0 實機驗證數據

在 Linux x86_64 PostgreSQL 19.0 測試環境下實測結果如下：

- **函式屬性查核**：`pg_proc` 實查 **22 / 22** 皆為 `IMMUTABLE`（`provolatile = 'i'`）與 `PARALLEL SAFE`（`proparallel = 's'`）。
- **5,000 筆資料 GIN 檢索＋BM25 精排**：`Bitmap Index Scan on idx_docs_5k_tsv` 耗時 **`0.018 ms`**，命中 50 筆並完成 BM25 Top-10 精排總執行時間 **`1.516 ms`**。
- **30,000 筆全表 BM25 掃描**：單核（`max_parallel_workers_per_gather = 0`）執行 **`834.194 ms`**；開啟 4 Worker 平行查詢（`Workers Launched: 4`）降至 **`282.436 ms`**，達成 **2.95× 平行加速**。
- **獨立 CLI 本地檢索**：執行 `huamei search` 掃描本部落格 117 篇 Markdown 文章並以 BM25 排序與產生 `<mark>` 摘要，耗時 **`401.95 ms`**。

## 一繁一簡，雙鳥同枝

![台灣畫眉 huamei 與朱䴉 zhuhuan 同枝合唱](/images/huamei-zhuhuan-duet-hero.jpg)

`huamei` 專注於純台灣繁體語料，與簡體中文姊妹專案[朱䴉 `zhuhuan`](/posts/zhuhuan-pg19-sc-chinese-tokenizer-bm25/) 各自保有純淨詞典、共享 13 大專業領域 591 組兩岸詞彙與 32 / 32 逐字零誤差雙向往返轉換。

## 取得原始碼與預編譯 CLI

- GitHub 專案頁：[bunko666-cloud/huamei](https://github.com/bunko666-cloud/huamei)
- 預編譯 CLI（Linux x86_64、macOS ARM64、macOS x86_64 與 `SHA256SUMS.txt`）：[huamei v0.2.1 Release](https://github.com/bunko666-cloud/huamei/releases/tag/v0.2.1)
