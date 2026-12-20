---
title: "台灣畫眉 huamei 0.1.1：純 Rust PostgreSQL 19 繁體中文斷詞、原生 GIN 全文檢索、Okapi BM25 精排與獨立 CLI"
date: 2026-12-20T17:30:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "huamei", "台灣畫眉", "Rust", "pgrx", "繁體中文斷詞", "全文檢索", "GIN", "BM25", "CLI", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 16 號成員台灣畫眉 huamei（v0.1.1）正式發布。三層純 Rust 架構（huamei-core + huamei-pg 5.6 MiB + 獨立 CLI 3.1 MiB），內嵌 354,544 筆台灣繁體正規化詞典與 3,881 筆 OpenCC 簡轉繁字表，零外部搜尋叢集與系統依賴。18 / 18 支 IMMUTABLE + PARALLEL SAFE 純函式涵蓋 DAG 三模式斷詞、單次查詢 custom_dict、GENERATED ALWAYS AS STORED + 原生 GIN 索引、Okapi BM25 精排與原文無損 <mark> 高亮。PG 19.0 實測 5,000 篇 GIN + BM25 + 摘要 0.585 ms、30,000 篇 4-Worker 平行查詢 264.457 ms，獨立 CLI 掃描 117 篇部落格長文 300.2 ms。"
---

在台灣企業與知識庫系統裡，中文全文檢索長期是一個尷尬的斷層。資料原本安安穩穩住在 PostgreSQL 裡，但一碰到繁體中文搜尋，現場團隊往往被迫在兩個極端之間做選擇：

- **留在資料庫硬撐 `LIKE '%...%'` 或 `pg_trgm`**：查詢慢、無法理解詞彙邊界，也解決不了台灣現場天天出現的「臺北／台北」、「簡體來函／繁體歸檔」、「全形空白與異體字」問題。
- **另外架一套外部搜尋叢集（Elasticsearch / OpenSearch / Meilisearch）**：為了解決斷詞與相關度排序，多養一套叢集、多寫一支 CDC 或排程同步腳本，結果資料延遲、權限不同步、異動回滾對不上，運維成本比主資料庫還高。

今天正式發布台灣野生動物 PostgreSQL 擴充家族第 16 號成員——**台灣畫眉（`huamei`，*Garrulax taewanus*）**。秉持台灣野生動物系列一貫的核心精神：**以函數式純函式觀念，讓運算直接在 PostgreSQL 記憶體內貼近資料執行，而不必把大量文件序列化搬出資料庫給外部服務算完再搬回來**。

- **GitHub 專案**：[bunko666-cloud/huamei](https://github.com/bunko666-cloud/huamei)（Apache-2.0，附 Jieba MIT 與 OpenCC Apache-2.0 授權聲明）
- **三平台獨立 CLI Release**：[v0.1.1 Release](https://github.com/bunko666-cloud/huamei/releases/tag/v0.1.1)（Linux x86_64、macOS ARM64、macOS x86_64）

## 三層純 Rust 架構與內嵌台灣詞庫

`huamei` 延續 `baseniao` 與 `lingjiaoxiao` 的三層 Cargo Workspace 設計，讓資料庫端與命令列端共享同一套純 Rust 演算法核心，做到 100% 位元一致：

- **`crates/huamei-core`**：DAG 最大對數機率中文斷詞引擎（支援 `accurate`、`search`、`full` 三模式與單次查詢 `custom_dict`）、OpenCC 簡轉繁與台灣異體字正規化、Okapi BM25 算分與語料排序、保留原文位移的 `<mark>` 摘要高亮、關鍵字萃取、TF-IDF 餘弦相似度，以及嚴格 `opts` JSONB 鍵名防呆（拼錯鍵名直接回報 SQLSTATE `22023` 並附拼字建議）。
- **`crates/huamei-pg`**：PostgreSQL 19 擴充套件（`pgrx 0.19.5`，`huamei.so` 僅 **5.6 MiB**），提供 **18 支**全數標記 `IMMUTABLE` + `PARALLEL SAFE` + `STRICT` 的純函式。
- **`crates/huamei-cli`**：獨立單檔多核命令列工具（`huamei` 僅 **3.1 MiB**），不需安裝 PostgreSQL 即可離線執行斷詞、簡轉繁、摘要高亮，以及本機整個資料夾的平行 BM25 全文檢索。

所有詞典與字表皆以 gzip 內嵌於編譯產物內，啟動時透過 `OnceLock` 載入記憶體，零外部詞檔路徑設定：

- **台灣繁體正規化詞典**（`tw_dict.tsv.gz`，1.7 MiB，**354,544 筆詞條**）：整合 `fxsjy/jieba`（`dict.txt.big`，MIT）轉台灣正體並疊加台灣科技、商業、金融、地理與日常專詞加權。
- **OpenCC 簡轉繁字表**（`s2t_chars.tsv.gz`，19 KiB，**3,881 筆對應**）：取自 OpenCC `STCharacters.txt`（Apache-2.0），並結合台灣常見異體字折疊（如 `臺→台`、`裏→裡`、`爲→為`、`峯→峰`、`羣→群`）。

## 18 支純函式一覽（18 / 18 IMMUTABLE + PARALLEL SAFE）

| 分類 | 函式 | 說明 |
|---|---|---|
| **正規化與停用詞** | `huamei_normalize(text, opts)` | 全形轉半形、簡轉繁、台灣異體字折疊與小寫正規化 |
| | `huamei_s2t(text)` | OpenCC 簡體轉繁體字元轉換 |
| | `huamei_is_stopword(text)` | 檢查內建繁體中文與英文停用詞表 |
| **DAG 斷詞** | `huamei_tokenize(text, opts)` | `accurate` / `search` / `full` 三模式斷詞 |
| | `huamei_tokenize_with_dict(text, custom_dict, opts)` | 單次查詢注入領域專有名詞陣列 |
| | `huamei_tokenize_positions(text, opts)` | 回傳 JSONB 詞元與原文精確字元位移（`start`、`end`） |
| **PG 原生 GIN 橋接** | `huamei_tsvector_text(text, opts)` | 輸出供 `to_tsvector('simple', ...)` 使用的空白分隔詞串 |
| | `huamei_tsquery_text(query, opts)` | 安全跳脫之 `simple` tsquery 表示式（支援 `&` 與 `\|`） |
| | `huamei_to_tsvector(text, opts)` | 直接回傳 `tsvector`，可於 `GENERATED ALWAYS AS ... STORED` 建 GIN 索引 |
| | `huamei_to_tsquery(query, opts)` | 直接回傳對應的 `tsquery`（空查詢回 `NULL`、零 NOTICE） |
| **文字分析** | `huamei_term_freq(text, opts)` | 詞頻統計 JSONB |
| | `huamei_keywords(text, top_k, opts)` | 先驗 IDF 加權關鍵字萃取 JSONB |
| | `huamei_similarity(text_a, text_b, opts)` | TF-IDF 餘弦相似度（`0.0` 到 `1.0`） |
| **Okapi BM25 與摘要** | `huamei_bm25_idf(doc_freq, total_docs)` | Okapi BM25 平滑逆文件頻率 IDF |
| | `huamei_bm25_score(tf, doc_len, avg_doc_len, doc_freq, total_docs, opts)` | 單詞項 Okapi BM25 分數計算 |
| | `huamei_bm25_doc(doc, query, avg_doc_len, opts)` | 單篇文件 BM25 分數，適合對 GIN 候選集做精排 |
| | `huamei_bm25_rank(docs[], query, opts)` | 針對文件陣列計算精確語料 IDF 與全局 BM25 排名 |
| | `huamei_snippet(text, query, opts)` | 保留原文拼寫與異體字的 `<mark>` 摘要高亮 |

## 單條 SQL 實戰：GIN 初篩 → BM25 精排 → 原文無損高亮

因為 `huamei_to_tsvector` 是真正的 `IMMUTABLE` 純函式，可以直接寫進 PostgreSQL 19 的產生欄位（`GENERATED ALWAYS AS ... STORED`）並建立原生 `GIN` 索引，不需要任何觸發器或外部同步程式：

```sql
CREATE EXTENSION huamei;

CREATE TABLE kb_docs (
  id int PRIMARY KEY,
  title text NOT NULL,
  body text NOT NULL,
  tsv tsvector GENERATED ALWAYS AS (huamei_to_tsvector(title || ' ' || body)) STORED
);

CREATE INDEX idx_kb_docs_tsv ON kb_docs USING gin (tsv);

SELECT id, title,
       round(huamei_bm25_doc(title || ' ' || body, '台北資料庫 BM25')::numeric, 4) AS score,
       huamei_snippet(body, '台北資料庫 BM25', '{"max_chars": 80}') AS snippet
FROM kb_docs
WHERE tsv @@ huamei_to_tsquery('台北資料庫 BM25')
ORDER BY score DESC, id ASC
LIMIT 5;
```

特別值得一提的是 `huamei_snippet` 的原文位移對應機制：即使使用者輸入「台北資料庫 BM25」去搜尋內文寫「臺北市資料庫」或簡體「资料库」的文件，比對時會自動套用正規化命中，輸出摘要時卻會依原始字元位移切回原文，得到：

```text
<mark>臺北</mark>市<mark>資料庫</mark>效能調校實戰：以 GIN 索引搭配 <mark>BM25</mark> 排序加速中文搜尋，讓繁簡異體字一次命中。
```

不會把原本公文或合約裡的「臺北」偷改成「台北」。

## PostgreSQL 19.0 實機驗證與基準數據

以下數據全數取自 Linux x86_64 本機 PostgreSQL 19.0 實機執行結果（`tests/verify.sql` 與 `logs/parallel_bench.log`）：

- **系統目錄稽核**：`pg_proc` 確認 **18 / 18** 支 `huamei_*` 函式全數為 `provolatile = 'i'`（`IMMUTABLE`）且 `proparallel = 's'`（`PARALLEL SAFE`）。
- **斷詞與專詞注入**：
  - `accurate` 模式：`臺北捷運悠遊卡與統一發票載具歸戶` → `{台北捷運,悠遊卡,與,統一,發票載具,歸戶}`
  - `search` 模式：`{台北,捷運,台北捷運,悠遊,悠遊卡,統一,發票,發票載具,歸戶}`
  - `custom_dict`：`雲林青川冷鏈與台中澄光環境檢測簽約` 注入 `ARRAY['青川冷鏈','澄光環境檢測']` → `{雲林,青川冷鏈,與,台中,澄光環境檢測,簽約}`
- **嚴格 `opts` 防呆**：傳入 `{"mod":"search"}` 立刻回報 SQLSTATE `22023`，訊息提示 `unknown option 'mod' (did you mean 'mode'? ...)`。
- **5,000 篇繁中文件 GIN + BM25 + 摘要查詢**：`EXPLAIN (ANALYZE, BUFFERS)` 驗證走 `Bitmap Index Scan on idx_kb_docs_tsv`，索引掃描耗時 **0.019 ms**，連同 BM25 精排與 `<mark>` 摘要整條查詢僅 **0.585 ms**。
- **30,000 篇繁中文件 Parallel Query 實測**：以 `huamei_tokenize(body, '{"mode":"search","remove_stopwords":true}')` 掃描 30,000 篇文件，4 Workers 平行查詢總耗時 **264.457 ms**（含 4 個 Worker 首次解壓內嵌詞典的冷啟動時間），對比單核心 `Seq Scan` 的 **447.729 ms**。
- **PG 19.0 與獨立 CLI 位元一致性**：對 `臺北市資料庫與简体资料库全文檢索` 斷詞，PostgreSQL 與 `huamei` CLI 輸出完全一致的 `["台北市","資料庫","與","簡體","資料庫","全文檢索"]`。

## 獨立 CLI 實測：0.3 秒搜完整座 Hugo 部落格

把 `huamei` CLI 直接指向本部落格的全部 **117 篇** Markdown 技術長文（平均每篇 1,614.6 個詞）執行平行 BM25 全文檢索：

```bash
huamei search /home/box/rustboy/blog/content/posts -q "台灣野生動物 PG 19 平行查詢" --top-k 5 -j 4
```

4 執行緒讀檔、斷詞、計算全局 Okapi BM25 排序並產出 `<mark>` 命中摘要，全程僅花 **300.2 ms**。對於不需要啟動資料庫的本機筆記、知識庫或 CI 文件檢索，也能直接用同一套純 Rust 引擎完成。
