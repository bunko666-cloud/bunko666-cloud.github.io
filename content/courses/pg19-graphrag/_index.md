---
title: "系列十｜PostgreSQL × GraphRAG 實戰：用 pggql + pgvector 打造可解釋企業知識圖譜"
description: "圖查詢三部曲・系列 C 收官作！用一顆 PostgreSQL 19.0 同時跑通 pgvector 1.0 + pg_trgm 1.6 + pggql 1.0.0：實機對照單跳 10/10 vs 4 跳純向量 0/10 → Hybrid GraphRAG 9/10（僅 1.664 ms、只多讀 2 個 shared buffer）、雙層原生 RLS（doc_chunks 4→0 + kg_main.nodes 2→3 跳）與 pg_dump -Fc 單快照零誤差還原。"
hideMeta: true
---

導入企業級 AI 知識庫（RAG）時，工程團隊最常掉進兩個極端：要嘛迷信「純向量 RAG 萬能」，結果遇到多跳因果問題直接斷鏈胡扯；要嘛盲目堆疊「向量庫＋獨立圖庫＋關聯庫」三套系統，換來雙寫延遲、權限漏洞與備份對不齊。

本系列是「圖查詢三部曲」的 **系列 C（收官作）**，貫徹實證派、不神話 GraphRAG 的立場：全課 **5 大模組、15 章節（15,805 字）**，所有召回率、執行耗時、雙層 RLS 與災難復原數據，全數在 rocky2（Rocky Linux 10.3）的 **PostgreSQL 19.0（Port `55701`）＋ `pg_gql 1.0.0`（`pggql 1.0.0-rc1`）＋ `vector 1.0.0`（`pgvector 1.0.0`）＋ `pg_trgm 1.6`** 實機驗證。pggql 已於 2026-12-16 發布正式版 `1.0.0`（tag `pggql-1.0.0`）；本頁數據仍是 `1.0.0-rc1` 時期的實測結果，未在 1.0.0 重新量測。

{{< youtube id="3PGVQRixf4k" title="系列十｜PostgreSQL 19 × GraphRAG 企業實戰：pggql + pgvector 打造可解釋知識圖譜（60 秒實機數據精華）" >}}

![單跳語意 10/10 vs 4 跳關聯純向量 0/10 → Hybrid GraphRAG 9/10 實證對照](/images/posts/pg19-graphrag/01-recall-single-vs-multihop.png)

## 實機驗證亮點

- **誠實召回率對照（`graphrag_lab`：305 企業實體 / 564 有向邊 / 1,000 筆 `vector(128)` 切塊）**：
  - **單跳語意查詢（10 題）**：純 `pgvector` HNSW Top-5 已拿到 **`10/10`（100%）**、Execution 僅 **`0.356 ms`**——證明單跳 FAQ 不必為用圖而用圖。
  - **4 跳因果關聯查詢（10 題：上游原料廠 → 晶圓廠 → 封測樞紐 → 終端晶片 → 合規條款）**：純向量 RAG 掉到 **`0/10`（0%）**，而單交易 Hybrid GraphRAG（HNSW Top-1 種子 → `pggql` 1..4 跳展開）衝上 **`9/10`（90%）**；課程並誠實解剖那漏掉的 `1/10`，帶出 **Multi-Seed Top-3 ＋ RRF 融合** 的實戰解法。
- **單交易低延遲架構（`EXPLAIN (ANALYZE, BUFFERS)` 實機量測）**：
  - 純 `pgvector 1.0` HNSW Top-5：**`0.356 ms`**（Planning `0.257 ms`、`shared hit=119`）；HNSW 索引建置僅 `0.114 s`（`824.0 KiB`）。
  - 單句 `CROSS JOIN LATERAL gql.query(..., 1..4 hops)` Hybrid GraphRAG：**`1.664 ms`**（Planning `0.551 ms`、`shared hit=121`）——僅多花 **1.31 ms** 與 **2 個緩衝頁**，端到端中位數 `8.38 ms`。
  - `gql.compact('kg_main', 65536)`＋`VACUUM FULL` 後圖譜空間由 **`688.0 KiB → 632.0 KiB`（-8.1%）**。
- **雙層原生 RLS 零洩漏與單一快照 DR**：
  - 同時在 `doc_chunks`（向量切塊表）與 `kg_main.nodes`（知識圖譜節點表）啟用 PostgreSQL 原生 RLS 隱藏機密晶圓廠 `ClassifiedFab` 後，分析師 `rag_analyst` 執行**一字未改**的查詢：機密切塊數 **`4 → 0`**，且 `ANY SHORTEST` 最短路徑自動從 **`2 跳 → 3 跳`**（改走公開供應鏈）。
  - 一條 **`pg_dump -Fc` → `pg_restore`（`exit 0`）** 即可把 1,000 筆向量切塊、HNSW 索引、`kg_main` 知識圖譜與雙層 RLS 完整異庫還原並即刻跑通 `ANY SHORTEST`（`2` 跳）。

![單交易 Hybrid GraphRAG EXPLAIN (ANALYZE, BUFFERS) 實機效能對照](/images/posts/pg19-graphrag/02-single-txn-latency.png)

![雙層原生 RLS 實機實證：doc_chunks 4→0 切塊且 kg_main.nodes 自動由 2 跳繞 3 跳](/images/posts/pg19-graphrag/03-dual-rls-isolation.png)

## 適合誰

- 已完成 **系列八（ISO GQL × SQL/PGQ）** 與 **系列九（PG 一庫多模企業實戰）**，準備落地企業級 GraphRAG 的 AI 工程師、資料架構師與 DBA。
- 正在評估以單一 PostgreSQL 19 取代「獨立向量庫＋獨立圖庫」多系統拼裝架構的研發主管。
- 對 **AI 回答可稽核性（Provenance）**、**跨部門機密隔離（Dual RLS）** 與 **單一備份災難復原（DR）** 有硬性要求的金融、製造與企業平台團隊。

## 完整課綱（5 模組 15 章）

### 模組一｜不神話 GraphRAG：何時純向量就夠，何時非用圖譜不可？（Ch01–Ch03）
- **Ch01**：為什麼純向量 RAG 在多跳企業問答會斷鏈？（`10/10` vs `0/10` 實證）
- **Ch02**：單一 PostgreSQL 19 三引擎合體架構：`pgvector 1.0` × `pg_trgm` × `pggql`
- **Ch03**：企業知識圖譜 Schema 設計：文件切塊、實體主檔與有向邊映射

### 模組二｜混合檢索核心：向量種子 × 詞法檢索 × 圖譜多跳展開（Ch04–Ch06）
- **Ch04**：`pgvector 1.0.0` HNSW 索引建置、維度空間與 `0.356 ms` 效能解剖
- **Ch05**：單交易 Hybrid GraphRAG：`CROSS JOIN LATERAL gql.query()`（`1.664 ms`）
- **Ch06**：為什麼單種子只拿 `9/10`？Multi-Seed 展開與 RRF 融合

### 模組三｜可解釋性與防幻覺：把圖路徑變成 LLM 的硬證據（Ch07–Ch09）
- **Ch07**：從黑箱 Top-k 到可稽核證據子圖（Evidence Subgraph & Provenance）
- **Ch08**：跳數限制、權重路徑與 `OPTIONAL MATCH` 防止無界展開暴衝
- **Ch09**：Prompt 組裝與引用校驗：讓 LLM 回答每一句都綁定真實實體與路徑

### 模組四｜企業資安零洩漏：向量表 × 圖譜每跳雙層 RLS（Ch10–Ch12）
- **Ch10**：企業 GraphRAG 最大的資安地雷：Chunk 洩漏與中繼節點洩漏
- **Ch11**：雙層 RLS 實機實證：`doc_chunks`（`4 → 0`）＋ `kg_main.nodes`（`2 跳 → 3 跳`）
- **Ch12**：多租戶隔離、唯讀 Agent 角色與 `p_max_rows`/`p_max_states` 查詢護欄

### 模組五｜壓縮、備份還原與 GraphRAG 上線評估指南（Ch13–Ch15）
- **Ch13**：知識圖譜增量更新、`gql.compact(65536)`（`-8.1%`）與 HNSW 索引維運
- **Ch14**：單一快照備份還原：`pg_dump -Fc` → `pg_restore` 一次還原向量、圖與 RLS
- **Ch15**：GraphRAG 導入評估計分卡與圖查詢三部曲總結

## 預約 15 分鐘免費課前確認
{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
