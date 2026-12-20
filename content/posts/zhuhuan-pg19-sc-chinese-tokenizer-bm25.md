---
title: "朱䴉 zhuhuan 0.2.1：純 Rust PostgreSQL 19 簡體中文斷詞、清華 THUOCL 11 領域詞庫、原生 GIN 與 Okapi BM25F"
date: 2026-12-20T19:20:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "簡體中文斷詞", "GIN", "BM25", "朱䴉", "zhuhuan"]
categories: ["野生動物系列"]
description: "為提高繁簡各自語系的斷詞與檢索正確性，與台灣畫眉 huamei 互為鏡像的簡體中文純 Rust PG 19 擴充朱䴉 zhuhuan 0.2.1，整合 jieba 與清華 THUOCL 共 475,840 詞與 22 支純函式。"
cover:
  image: "/images/zhuhuan-hero.jpg"
  alt: "朱䴉 zhuhuan：純 Rust PostgreSQL 19 簡體中文斷詞、清華 THUOCL 11 領域詞庫、原生 GIN 與 Okapi BM25F"
---

為了讓繁體中文與簡體中文在全文檢索中都維持最高正確性、避免詞頻與兩岸慣用語互相稀釋，我們在[台灣畫眉 `huamei` 0.2.1](/posts/huamei-pg19-tw-chinese-tokenizer-bm25/)（純台灣繁體語料）之外，同步推出以簡體中文為核心的姊妹擴充——**朱䴉（`zhuhuan`）0.2.1**。兩者共享同一套純 Rust `IMMUTABLE` / `PARALLEL SAFE` 架構，但各自保有純淨的語料庫與同義詞表，一繁一簡、雙鳥並進。

## 三大寬鬆開源簡體中文語料融合（100% MIT / Apache-2.0）

`zhuhuan` 刻意排除 GPL 傳染性授權與無授權檔案，僅採用授權清晰、可安心公益與商用的開源語料，於編譯期壓縮內嵌：

- **簡體中文核心與領域詞頻詞典（`sc_dict.tsv.gz`，2.61 MiB，475,840 筆）**：
  - **`fxsjy/jieba`（MIT）**：納入 349,046 筆通用簡體中文基礎詞彙與詞頻權重。
  - **`thunlp/THUOCL` 清華大學開放中文詞庫（MIT）**：完整融合 IT、財經、法律、醫學、地名、成語、汽車、飲食、歷史名人、詩詞、動物共 11 大領域詞表，新增 126,788 筆專業領域詞並強化 28,951 筆高頻詞權重。
- **100% 零 OpenCC 的 Unicode 18.0.0 Unihan ＋ 語料驅動 1 對多消歧 ＋ DAG 分詞邊界感知繁→簡引擎**：完全自主生成（附可重現腳本 `scripts/build_tables.py`），包含 6,884 組 Unihan 單字對照、2,815 筆由簡體語料統計自動萃取的 1 對多歧義詞組與 575 筆（13 大專業領域，含 77 筆歷史譯詞對齊）兩岸雙向慣用語（只在 DAG 斷詞邊界替換，杜絕跨詞誤殺）：
  - `zhuhuan_tw2s('伺服器記憶體不足導致記憶體洩漏，海內存知己，天涯若比鄰')` 輸出 `服务器内存不足导致内存泄漏，海内存知己，天涯若比邻`
  - 與 `huamei_s2tw` 雙向串接通過 32 段涵蓋 13 大專業領域、歷史音譯與成語邊界陷阱的實測句 **32 / 32 逐字零誤差往返（Round-trip）**。

## 三 Crate 工作區與 22 支純函式

- `zhuhuan-core`：DAG Viterbi 動態規劃分詞（`accurate` / `search` / `full` 與 `custom_dict`）、零 OpenCC Unihan ＋ DAG 分詞邊界感知 T2S/TW2S 正規化、同義詞展開、Okapi BM25 / 多欄位加權 BM25F / 逐詞得分解釋與保留原始偏移量的 `<mark>` 高亮摘要。
- `zhuhuan-pg`：編譯為 `zhuhuan.so`（6.6 MiB），提供 **22 / 22 支 `IMMUTABLE`、`PARALLEL SAFE`、`STRICT`** 函式，與 `huamei` 介面完全鏡像對稱（`zhuhuan_normalize`、`zhuhuan_t2s`、`zhuhuan_tw2s`、`zhuhuan_to_tsvector_weighted`、`zhuhuan_bm25f_doc`、`zhuhuan_bm25_explain` 等）。
- `zhuhuan-cli`：單一可執行檔 `zhuhuan`（4.2 MiB），不需資料庫即可在終端機直接進行簡體目錄 BM25 檢索、分詞與繁簡轉換。

## SQL 實戰範例

```sql
CREATE EXTENSION zhuhuan;

-- 1. 繁轉簡與台灣詞彙轉大陸簡體慣用語
SELECT zhuhuan_t2s('臺灣數據庫的全文檢索') AS t2s_out,
       zhuhuan_tw2s('軟體資料庫記憶體伺服器網路資訊') AS tw2s_out;

-- 2. 短語、鄰近度、前綴與同義詞查詢
SELECT zhuhuan_tsquery_text('北京数据库', '{"operator":"phrase"}') AS q_phrase,
       zhuhuan_tsquery_text('北京数据库', '{"operator":"proximity","proximity":3}') AS q_prox,
       zhuhuan_tsquery_text('电脑', '{"synonyms":true}') AS q_syn;

-- 3. 多欄位加權 BM25F 與逐詞得分解釋
SELECT zhuhuan_bm25f_doc(
         '{"title":"人工智能数据库","body":"今天天气晴朗"}'::jsonb,
         '{"title":3.0,"body":1.0}'::jsonb,
         '人工智能数据库'
       ) AS title_score,
       zhuhuan_bm25_explain('人工智能与全文检索数据库调优实战', '人工智能数据库', 100.0);
```

## PostgreSQL 19.0 實機驗證數據

在 Linux x86_64 PostgreSQL 19.0 實機環境下測得：

- **函式屬性查核**：`pg_proc` 實查 **22 / 22** 全數為 `IMMUTABLE` 與 `PARALLEL SAFE`。
- **5,000 筆資料 GIN 檢索＋BM25 Top-10 精排**：`Bitmap Index Scan` 耗時 **`0.031 ms`**，整體 Execution Time **`0.869 ms`**。
- **30,000 筆全表 BM25 掃描**：單核 **`394.041 ms`**，開啟 4 Worker 平行查詢降至 **`328.801 ms`**。
- **獨立 CLI 跨語系檢索**：以簡體查詢詞 `PostgreSQL 19 数据库 全文检索` 執行 `zhuhuan search` 掃描本部落格 117 篇繁體 Markdown 文章，自動完成繁轉簡對齊並產生原文 `<mark>` 摘要，總耗時 **`383.91 ms`**。

## 一繁一簡，雙鳥同枝

![台灣畫眉 huamei 與朱䴉 zhuhuan 同枝合唱](/images/huamei-zhuhuan-duet-hero.jpg)

`zhuhuan` 專注於純簡體中文語料，與台灣繁體姊妹專案[台灣畫眉 `huamei`](/posts/huamei-pg19-tw-chinese-tokenizer-bm25/) 各自保有純淨詞典、共享 13 大專業領域 591 組兩岸詞彙與 32 / 32 逐字零誤差雙向往返轉換。

## 取得原始碼與預編譯 CLI

- GitHub 專案頁：[bunko666-cloud/zhuhuan](https://github.com/bunko666-cloud/zhuhuan)
- 預編譯 CLI（Linux x86_64、macOS ARM64、macOS x86_64 與 `SHA256SUMS.txt`）：[zhuhuan v0.2.1 Release](https://github.com/bunko666-cloud/zhuhuan/releases/tag/v0.2.1)
