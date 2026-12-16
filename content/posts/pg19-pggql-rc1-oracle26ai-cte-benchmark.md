---
title: "PostgreSQL 19 一庫三模深度實測：pggql 1.0.0-rc1 × Oracle 26ai SQL/PGQ × Recursive CTE × pgvector GraphRAG"
date: 2026-12-13T14:00:00+08:00
draft: false
tags: ["PostgreSQL 19", "ISO GQL", "pggql", "SQL/PGQ", "Oracle 26ai", "GraphRAG", "pgvector", "RLS", "實機實測"]
categories: ["資料庫實戰"]
summary: "PostgreSQL 19.0 在釋出前夕移除了原生 SQL/PGQ，日本開發者剛發布的 pggql 1.0.0-rc1（原生 Table AM + ISO GQL 擴充）究竟能不能打？我們把 AML 5,000 節點／25,000 邊、台灣供應鏈 TW_SUPPLY_DW 與 1,000 切塊 GraphRAG 知識圖譜搬上 rocky2，同場實測 pggql、PG 19 Recursive CTE、Oracle 26ai SQL/PGQ 與 pgvector 1.0：完整攤開 0-diff 效能分界點、每跳／雙層 RLS、SSI 40001、單交易 1.664 ms Hybrid GraphRAG 與 pg_dump 零誤差還原。"
---

PostgreSQL 19.0 在正式發布前移除了原生 SQL/PGQ（2026 年 3 月併入、9 月 7 日回退），讓許多期待在 PostgreSQL 裡直接做圖路徑查詢的團隊一度以為還得再等一年，或繼續額外維護一套 Neo4j 與雙寫同步管線。

2026 年 12 月 12 日，日本開發者 [rioriost](https://github.com/rioriost/pggql) 發布了 [**`pggql 1.0.0-rc1`**](https://rio.st/2026/12/12/pggql-1-0-0-rc1%e3%83%aa%e3%83%aa%e3%83%bc%e3%82%b9%e3%81%97%e3%81%be%e3%81%97%e3%81%9f/?rio_share=20261212114306)（MIT／PostgreSQL 授權、`CREATE EXTENSION pg_gql`），主打在 PostgreSQL 內部直接以原生 Table Access Method（`graph_node_am`／`graph_edge_am`）與壓縮鄰接表實作 **ISO/IEC 39075:2024 GQL**。

它到底是概念驗證玩具，還是已經能在一顆 PostgreSQL 19 裡同時扛起**關聯交易、企業圖查詢與 AI GraphRAG** 的引擎？

過去一整天，我們在 `rocky2`（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）上的獨立 **PostgreSQL 19.0（Port `55701`、`pg_gql 1.0.0` + `vector 1.0.0` + `pg_trgm 1.6`）** 與 **Oracle AI Database 26ai Free（`23.26.4.0.0`）** 跑完了橫跨三個真實業務場景（金融 AML、台灣供應鏈斷鏈分析、企業級 GraphRAG）的完整實機實驗。這篇文章把我們在實戰中踩出的**強項、數據、安全治理與現階段限制**一次攤開。以下所有耗時均為同機熱快取相對量測，非通用基準測試；所有 PostgreSQL SQL 範例皆採顯式 `BEGIN; ... COMMIT;`。

![pggql 1.0.0-rc1 內部儲存結構與企業級能力實證](/images/posts/pg19-pggql-rc1/pggql-architecture-storage.png)

---

## 1. 從原始碼編譯與內部六張表解剖

在 Rocky Linux 10.3 + PostgreSQL 19.0 上，頂層 `Makefile` 為容器專用，實機編譯改走 `Makefile.pgxs` 非常乾淨（`16.7 s`、0 錯誤，產出 `6.2 MB` 的 `/usr/pgsql-19/lib/pg_gql.so`）：

```bash
make -f Makefile.pgxs PG_CONFIG=/usr/pgsql-19/bin/pg_config -j6
sudo make -f Makefile.pgxs PG_CONFIG=/usr/pgsql-19/bin/pg_config install
```

執行 `CREATE EXTENSION pg_gql;`（`29 ms`）後，`pg_am` 會註冊兩個原生 Table AM：`graph_node_am` 與 `graph_edge_am`。建立一張屬性圖時（注意開放圖必須明確寫 `CREATE GRAPH <name> ANY`），`pggql` 會在該圖的專屬 schema 下建立 6 張表：

- `nodes`（`graph_node_am`）：存放 `id`、`properties`（`jsonb`）、`labels`（`text[]`）、`kind`。
- `edges`（`graph_edge_am`）：存放邊與兩條 B-tree 索引（`outgoing`、`incoming`）。
- `_adj_delta` 與 `_adj_base`（`heap`）：**雙層鄰接表設計**——寫入先進入 `_adj_delta`，執行 `gql.compact()` 後轉壓成 `chunk-v2` 寫入 `_adj_base`。
- `_ids` 與 `_graph`（`heap`）：管理 `gql.graphid` 註冊與圖中繼資料。

### 5,000 節點／25,000 邊（`aml_5k`）載入與壓縮實測

| 項目 | PG 19 原生關聯表（含 2 條複合 B-tree） | `pggql` 壓縮前 | `pggql` 壓縮後（`compact(65536)` + `VACUUM FULL _adj_delta`） |
| --- | ---: | ---: | ---: |
| 載入耗時 | `0.084 s`（`COPY`） | `5.827 s`（`create_node` + `create_edge`） | — |
| `_adj_delta` 空間 | — | `5,936 KiB` | **`8 KiB`（0 列）** |
| `_adj_base` 空間 | — | `16 KiB` | **`1,504 KiB`（9,933 chunks）** |
| 總磁碟空間 | **`2,936 KiB`** | `15,528 KiB` | **`11,112 KiB`（省 28.4%，約關聯表 3.8×）** |

> **維運提醒**：`gql.compact(p_graph, p_max_chunks)` 的預設上限只有 **`128` chunks**（合法範圍 `1..65536`）。大批寫入後若只呼叫 `gql.compact('aml_5k')` 不給第二參數，只會壓縮 128 個 chunk，大量 delta 仍會留在 `_adj_delta`。實務上應明確傳入 `65536` 並在交易外對 `_adj_delta` 執行 `VACUUM FULL`。

---

## 2. 三方同場實測：`pggql` × PG 19 Recursive CTE × Oracle 26ai SQL/PGQ

正如 [Qiita 關於圖資料庫演進與 GraphRAG 的整理文](https://qiita.com/Tadataka_Takahashi/items/bc57fa2f82f3a8e48650) 所強調的：「重點不是誰取代誰，而是看業務查詢如何走關係與路徑。」我們把**完全相同的資料**分別放進三套引擎驗證，拿到了非常明確的黃金分界點。

![pggql 1.0.0-rc1 × PG 19 Recursive CTE × Oracle 26ai SQL/PGQ 同場實測](/images/posts/pg19-pggql-rc1/pggql-three-way-benchmark.png)

### 2.1 `aml_5k`（5,000 節點 / 25,000 邊）：`pggql` vs PG 19 原生 CTE/JOIN（4 題全數 0-diff）

| 測試查詢 | 結果（0-diff） | `pggql`（壓縮後中位數） | PG 19 原生 CTE / JOIN | 勝出與原因 |
| --- | ---: | ---: | ---: | --- |
| Q1：單點 `1 -> {1,2}` | `53` 筆 | `5.07 ms` | **`0.26 ms`** | 淺層查詢關聯 B-tree 佔優 |
| Q2：單點 `1 -> {1,3}` | `270` 筆 | `7.24 ms` | **`0.35 ms`** | 淺層查詢關聯 B-tree 佔優 |
| Q3：**`ANY SHORTEST 1 -> 4994`**（4 跳） | `4` 跳 | **`4.30 ms`** | `33.70–38.45 ms` | **`pggql` 快 8–9 倍** |
| Q4：全圖 3 跳洗錢三角 | `192` 筆 | `24.49 ms` | **`11.09 ms`** | 固定 3-way JOIN 關聯最佳化器佔優 |

把 Q3 展開 `EXPLAIN (ANALYZE, BUFFERS)`，差距的根因一目了然：

- **`pggql`**：`Execution Time: 4.312 ms`、`Buffers: shared hit=1,570`、**`temp = 0`**。
- **PG 19 `Recursive CTE + CYCLE`**：即使已經走到 `Index Only Scan`（`Heap Fetches: 0`），仍展開了 `34,137` 條中繼路徑，耗時 `38.450 ms`、`Buffers: shared hit=13,680`，並且出現 **`temp read=914 written=2,022`（`WorkTable` 溢寫 `8.8 MiB` 磁碟）**。

至於 Q1／Q2 在 `pggql` 上為什麼有約 `~4 ms` 的起手成本？我們在 `aml_5k.nodes` 手動加建了 B-tree 表達式索引 `((properties->>'acct_id')::int)` 與 GIN 索引 `properties` 再測一次，Q1 耗時幾乎不變（`5.07 ms → 4.96 ms`）。這證實 `pggql`（`1.0.0-rc1` 時期實測）的 `WHERE a.acct_id = 1` 目前直接掃描 `graph_node_am`，**尚未下推至使用者自建的 `jsonb` 屬性索引**——因此在單純 1–2 跳點查上，留給原生關聯表＋複合 B-tree 反而快上 20 倍！

### 2.2 台灣供應鏈網路 `TW_SUPPLY_DW`（346 節點 / 690 邊）：`pggql` vs Oracle 26ai SQL/PGQ

把 Oracle 26ai 的 `TW_SUPPLY_DW.SUPPLY_NETWORK_PG` 完整搬進 `pggql`（346 節點 `0.081 s`、690 邊 `0.247 s`、`compact` `0.006 s`）：

- **5 題有界查詢（`{1,2}`、`1001 {1,3}`、`1001 {1,5}`、3 跳環、無向 1 跳）**：兩邊筆數 **5/5 完全 0-diff**（`10,117`、`1,149`、`5,041`、`6`、`1,380`）。
- **Oracle 26ai Free `23.26.4.0.0` 尚不支援的進階語法，`pggql` 全數接手**：
  - 無界路徑 `->+`／`->*`／`{1,}`：Oracle 回報 `ORA-40985`／`ORA-40984`；`pggql` 在 `supply_pg` 上跑 **`ACYCLIC ->+`（3 條路徑、`2.36 ms`）** 與 **`TRAIL ->+`（24 條路徑、`14.76 ms`）** 全通——同時也提醒團隊：同樣起終點，不重複點（`ACYCLIC`）與不重複邊（`TRAIL`）的路徑數可以差到 **8 倍**，業務上必須明確指定語意。
  - 最短路徑 `ANY SHORTEST`／`ALL SHORTEST`／`SHORTEST 5`：Oracle 回報 `ORA-40987`／`ORA-00927`；`pggql` 以 `0.90–1.39 ms` 完跑，並能在 `1.37 ms` 判定斷點（`1001 -> 3040` 不可達）。

---

## 3. 企業級治理實測：Closed Graph Type、每跳 RLS、SSI 與 `pg_dump`

獨立圖資料庫在企業落地時，最痛的往往不是查詢語法，而是**型別約束、列級權限、跨表交易一致性與備份還原**。`pggql` 直接繼承 PostgreSQL 底盤，我們在 `rocky2` 上把四項企業硬需求逐一打穿：

1. **封閉圖型別（Closed Graph Type DDL）**：建立 `CREATE GRAPH TYPE aml_type` 並 `TYPED aml_type` 後，缺漏 `NOT NULL` 屬性或寫入錯型別（`amt: 'NOT_A_NUMBER'`）會直接被原生 PG CHECK 約束 `gql_graph_type`（`SQLSTATE 23514`）擋下。
2. **每跳列級安全（Per-Hop RLS）**：對 `rls_graph.nodes` 開啟 `ENABLE ROW LEVEL SECURITY`，對分析師角色 `gql_analyst` 隱藏機密樞紐 `SecretHub`。原本管理員跑 `ANY SHORTEST` 走 **2 跳**捷徑，切換為 `gql_analyst` 後**查詢一字未改**，引擎自動避開隱藏中繼節點、改走 **3 跳**公開路徑——權限是在尋路過程每一跳即時生效，徹底杜絕「從最短跳數反推機密」的側信道洩漏。
3. **交易隔離（MVCC + `SERIALIZABLE` SSI）**：
   - `READ COMMITTED` 下，連線 1 `INSERT` 未提交前連線 2 查為 `0`，`COMMIT` 後立即可見 `1`。
   - 雙連線開啟 `SET TRANSACTION ISOLATION LEVEL SERIALIZABLE` 同時讀寫同一節點，第二條連線精準觸發原生 PG **`SerializationFailure (40001)`**。
4. **DBA 單一快照還原（`pg_dump -Fc` → `pg_restore`）**：將包含多張圖與繁體中文屬性的資料庫完整匯出並異庫還原，**`exit=0`、0 錯誤**，還原後無需重建索引即可直接跑通 `ANY SHORTEST`。

---

## 4. 實戰進階：當 `pggql` 遇上 `pgvector 1.0` —— 單一 PG 19 實測企業級 GraphRAG

這也是我們寫完三部曲後最有感的收穫：**不要為了導入 GraphRAG，又去拼裝「獨立向量庫＋獨立圖庫＋關聯庫」三套系統。**

我們在同一個 PostgreSQL 19 實例啟用 `pg_gql 1.0.0`、`vector 1.0.0`（`pgvector 1.0.0`）與 `pg_trgm 1.6`，建立 `graphrag_lab`（**305 個台灣半導體企業實體、564 條有向邊、1,000 筆 `vector(128)` 文件切塊**；HNSW 索引建置 `0.114 s` / `824.0 KiB`，`pg_trgm` GIN 建置 `0.014 s`，`pggql` 載入 `0.217 s`，`gql.compact(65536)` 後圖譜空間由 `688.0 KiB → 632.0 KiB` 省 `8.1%`），跑出三組極具說服力的實證數據：

### 4.1 誠實召回率對照：不要神話 GraphRAG，但多跳非它不可

![單跳語意 10/10 vs 4 跳關聯純向量 0/10 → Hybrid GraphRAG 9/10 實證對照](/images/posts/pg19-graphrag/01-recall-single-vs-multihop.png)

- **單跳語意問答（10 題）**：純 `pgvector` HNSW Top-5 就拿到 **`10/10`（100%）**，Execution 僅 **`0.356 ms`**（`shared hit=119`）——單跳 FAQ 留在純向量就好，根本不必多此一舉。
- **4 跳因果關聯問答（10 題：上游原料廠異常 → 晶圓廠 → 封測樞紐 → 終端晶片 → 合規條款）**：下游合規條款文件裡根本不會寫上游原料廠名稱，**純向量 RAG 直接掉到 `0/10`（0%）**；改用單句 SQL 把 `pgvector` HNSW Top-1 種子透過 `CROSS JOIN LATERAL gql.query(..., 1..4 hops)` 展開，召回率立刻衝上 **`9/10`（90%）**！
- **誠實檢討那漏掉的 `1/10`**：因為只取了 Top-1 單種子，有 1 題向量撈到鄰近節點導致下游展開偏掉；實務上只要改成 **Top-3 Multi-Seed 展開＋`pg_trgm` RRF 融合**即可補強。

### 4.2 單交易延遲鐵證：只多花 `1.31 ms` 與 `2` 個 Shared Buffer

![單交易 Hybrid GraphRAG EXPLAIN (ANALYZE, BUFFERS) 實機效能對照](/images/posts/pg19-graphrag/02-single-txn-latency.png)

| 檢索模式（`rocky2` PG 19.0 熱快取） | `EXPLAIN (ANALYZE, BUFFERS)` Execution | Shared Buffer Hits | 客戶端端到端中位數（10 題） |
| --- | ---: | ---: | ---: |
| 純向量 RAG（`pgvector 1.0` HNSW Top-5） | **`0.356 ms`** | `119` | `5.95 ms` |
| 詞法檢索（`pg_trgm 1.6` GIN） | — | — | `6.69 ms` |
| **單交易 Hybrid GraphRAG（HNSW + `pggql` 1..4 跳）** | **`1.664 ms`** | **`121`（僅 +2）** | `8.38 ms` |

### 4.3 雙層原生 RLS 與單快照 DR：封死 AI 知識庫兩大洩漏出口

![雙層原生 RLS 實機實證：doc_chunks 4→0 切塊且 kg_main.nodes 自動由 2 跳繞 3 跳](/images/posts/pg19-graphrag/03-dual-rls-isolation.png)

企業導入 GraphRAG 最怕「Prompt 提醒擋不住機密洩漏」。我們同時在 `doc_chunks`（向量切塊表）與 `kg_main.nodes`（圖譜節點表）啟用原生 RLS 隱藏機密晶圓廠 `ClassifiedFab (302)`：

- **管理員**：讀到 **`4` 筆**機密切塊，`ANY SHORTEST (301)→(305)` 走機密捷徑僅 **`2` 跳**。
- **一般分析師 `rag_analyst`（查詢零改碼）**：機密切塊自動歸零（**`4 → 0`**），且 `ANY SHORTEST` 自動繞走公開供應鏈（**`2 跳 → 3 跳`**）。
- **單一快照 DR**：執行 `pg_dump -Fc` → `pg_restore` 異庫還原至 `graphrag_restore_test`，**`exit code 0`**，1,000 筆向量切塊、HNSW 索引、`kg_main` 知識圖譜與雙層 RLS 一次同步到位，還原後立刻跑通 `ANY SHORTEST`（`2` 跳）。

---

## 5. 四路選型決策矩陣：不神話圖查詢，也不神話 GraphRAG

| 業務場景 | 首選引擎（全部都在同一顆 PG 19） | 實證理由 |
| --- | --- | --- |
| 1–2 跳點查、固定 3-way JOIN、高吞吐帳務 | **原生關聯表 + B-tree** | `0.26 ms`、`11.09 ms`，關聯最佳化器與索引下推無可取代 |
| 單份文件 FAQ、單跳語意相似度搜尋 | **純 `pgvector 1.0` HNSW（+ `pg_trgm`）** | `10/10` 召回僅 `0.356 ms`，不需徒增圖譜維護成本 |
| 多跳最短路徑、無界去環追蹤、AML／斷鏈繞路 | **`pggql`（ISO GQL）** | `ANY SHORTEST` 快 CTE 8–9 倍且 `0 B` 溢寫，支援 `ACYCLIC`/`TRAIL` 與每跳 RLS |
| 2–4 跳因果問答、可稽核 AI 證據鏈、跨部門機密隔離 | **Hybrid GraphRAG（`pgvector` + `pggql` + 雙層 RLS）** | 4 跳召回 `0/10 → 9/10` 僅 `1.664 ms`（`+2` buffers），單庫 ACID 與 `pg_dump` 一致還原 |

---

## 6. `pggql` 實測踩出的 5 個規格邊界（`1.0.0-rc1` 時期實測）

為了避免上線前踩坑，這五個在 `1.0.0-rc1` 實測到的限制值得先記在手邊（2026-12-16 在正式版 `1.0.0` 上逐項重做功能檢查，五項行為與錯誤碼皆相同）：

1. **讀寫嚴格分離且皆為 SRF**：`gql.query()` 唯讀；所有 `INSERT`／`SET`／`REMOVE`／`DETACH DELETE` 必須寫成 `SELECT * FROM gql.execute(...) AS t(...)`。
2. **`SHORTEST` 與寫入 `MATCH` 禁用行內屬性映射**：寫 `(p:Person {姓名: '三郎'})` 會報錯，需改寫為 `(p:Person WHERE p.姓名 = '三郎')`。
3. **開放圖（`ANY`）屬性皆為 `jsonb`**：建圖必須寫 `CREATE GRAPH <name> ANY`；對數值屬性做 `SUM(p.分數)` 需轉數值（如 `SUM(p.分數 + 0)`）或改用封閉圖型別；全表聚合需寫明 `GROUP BY ()`。
4. **單句 `INSERT` 上限 4 個 pattern**（超過報 `54000`）：大量匯入請走 SQL `gql.create_node()` / `gql.create_edge()` 批次介面。
5. **查詢上限不靠自訂 GUC**：擴充載入後有 11 個 `pg_gql.*` 設定，多半是規劃器或語法開關，其中 3 個標示 Deprecated。查詢防呆仍透過函式參數 `p_max_rows`、`p_max_states`、`p_max_mutations`（預設各 `100,000`）控制，搭配 `SET LOCAL statement_timeout`。

---

## 結語與完整三部曲實戰課綱

`pggql` 已於 2026 年 12 月 16 日發布正式版 `1.0.0`；屬性索引下推等效能優化仍有成長空間，但它已經證明了一件改變企業架構思維的事：**在 PostgreSQL 19 裡，我們不必為了圖路徑查詢或企業級 GraphRAG 就額外多養兩套獨立資料庫。**

如果你想把這篇文章裡的所有實驗腳本、SQL 範本、雙庫對帳方法與生產維運手冊一步步搬回團隊落地，歡迎接著看我們剛全數上線的「**圖查詢三部曲**」實戰課綱：

- **系列八（系列 A）**：[ISO GQL × SQL/PGQ 雙引擎實戰：從關聯思維到圖查詢](/courses/pg19-iso-gql-sql-pgq/)
- **系列九（系列 B）**：[PostgreSQL 一庫多模企業實戰：金融反洗錢、台灣供應鏈斷鏈分析與 RLS 權限治理](/courses/pg19-multimodel-enterprise-graph/)
- **系列十（系列 C）**：[PostgreSQL × GraphRAG 實戰：用 `pggql` + `pgvector` 打造可解釋企業知識圖譜](/courses/pg19-graphrag/)
