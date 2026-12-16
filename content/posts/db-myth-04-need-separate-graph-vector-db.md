---
title: "資料庫迷思破解 04｜做圖查詢或 GraphRAG，一定要另外架圖庫與向量庫？一庫多模的守備範圍"
date: 2026-12-13T17:24:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "一庫多模", "pggql", "pgvector", "GraphRAG", "Recursive CTE", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "同一顆 PostgreSQL 19 裡：1–2 跳點查留給關聯表（0.26 ms），單跳語意 FAQ 用 pgvector（10/10、0.356 ms），多跳最短路徑交給 pggql（4.30 ms，CTE 33.70–38.45 ms），2–4 跳因果問答用 Hybrid GraphRAG（召回 0/10 → 9/10、1.664 ms、只多 2 個 buffer）。也誠實列出 pggql 的邊界。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
> - **迷思四：做圖查詢或 GraphRAG，一定要另外架圖庫與向量庫？**（本篇）
> - [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
> - [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
> - [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

「要做圖分析，先買一套圖資料庫；要做 RAG，再架一套向量資料庫。」這幾年很多團隊就這樣，從一套資料庫變成三套，外加雙寫同步、三份權限、三套備份。這篇用我們在同一顆 PostgreSQL 19 上的實測，回答一個實際問題：**什麼題型一庫就夠，什麼時候才值得分家？**

## 1. 迷思說法：為什麼大家覺得一定要分開

- 廠商簡報把「圖」「向量」各自包裝成新類別，彷彿關聯資料庫做不到。
- 早期 PostgreSQL 只有 Recursive CTE，多跳查詢確實又慢又會溢寫磁碟。
- PG 19.0 正式版移除了原生 SQL/PGQ，讓人以為「還得再等一年」。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）PostgreSQL 19.0，擴充 `pg_gql 1.0.0`（pggql 1.0.0-rc1；pggql 現行正式版為 1.0.0，本文數據未在 1.0.0 重測）、`vector 1.0.0`、`pg_trgm 1.6`。圖資料 `aml_5k`：5,000 節點／25,000 邊；GraphRAG 資料 `graphrag_lab`：305 實體、564 邊、1,000 筆 `vector(128)` 切塊。同機熱快取相對量測。

### 四種題型，四個答案

| 題型 | 最適合的做法（都在同一顆 PG 19） | 實測 |
|---|---|---|
| 1–2 跳點查、固定 3-way JOIN | **原生關聯表 + B-tree** | Q1 單點 `1 -> {1,2}`（53 筆）**0.26 ms**，pggql 5.07 ms；3 跳洗錢三角 **11.09 ms**，pggql 24.49 ms |
| 單跳語意 FAQ | **純 pgvector HNSW** | 10 題召回 **10/10**，Execution **0.356 ms**（shared hit 119） |
| 多跳最短路徑、無界去環追蹤 | **pggql（ISO GQL）** | `ANY SHORTEST 1 -> 4994`（4 跳）**4.30 ms**；Recursive CTE **33.70–38.45 ms** |
| 2–4 跳因果問答 | **Hybrid GraphRAG**（HNSW 種子 + pggql 1..4 跳） | 4 跳題召回 **0/10 → 9/10**，Execution **1.664 ms**（shared hit 121，只比純向量多 2） |

把 Q3 展開 `EXPLAIN (ANALYZE, BUFFERS)`：pggql `Execution Time: 4.312 ms`、shared hit 1,570、**temp 0**；Recursive CTE 即使走到 Index Only Scan，仍展開 34,137 條中繼路徑、**38.450 ms**、shared hit 13,680，還有 **`temp read=914 written=2,022`（WorkTable 溢寫 8.8 MiB）**。

一庫的另一個好處在治理：向量切塊表與圖節點表同時開 RLS 後，一般分析師**查詢一字未改**，機密切塊從 4 筆變 0 筆，`ANY SHORTEST` 自動從 2 跳繞成 3 跳；`pg_dump -Fc` → `pg_restore` 一次還原向量、HNSW、圖譜與 RLS（exit code 0）。

### 誠實的邊界

- pggql（1.0.0-rc1 時期實測，1.0.0 仍相同）的屬性條件**尚未下推到自建 jsonb 索引**：加了 B-tree 與 GIN 後 Q1 只從 5.07 ms 到 4.96 ms，所以淺層點查留給關聯表快約 20 倍。
- 空間：壓縮後圖儲存 **11,112 KiB**，約為原生關聯表 **2,936 KiB** 的 3.8 倍。
- 單句 `INSERT` 上限 4 個 pattern，大量匯入要走 `gql.create_node()`／`gql.create_edge()`。
- 純向量在多跳題召回 0/10 不代表向量沒用，而是題型不對；Hybrid 的 1/10 漏網，源自只取 Top-1 單種子。

## 3. 視覺化對照圖

![迷思四：一庫多模的四種守備範圍](/images/posts/db-myths/myth-04-multimodel-boundaries.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **先分類題型，再選引擎**：點查與固定 JOIN → 關聯表；單跳語意 → 向量；多跳路徑 → 圖；跨文件因果 → Hybrid。
2. **資料規模在單機可承載、又需要交易一致與權限一致時，一庫多模優先**：少一套同步管線，就少一個資料不一致與權限漏洞的來源。
3. **多跳查詢先量 CTE 的 `temp` 與中繼路徑數**；出現大量溢寫或路徑爆炸，再考慮圖引擎。
4. **權限要在資料庫層做（RLS），不要只靠 Prompt 或應用層過濾。**
5. **何時才值得分家**：圖規模或流量超過單機、需要專用圖演算法生態、或團隊已有成熟圖庫維運能力時；並把同步延遲、雙份備份與權限對帳都算進成本。
6. **rc 版擴充先放在分析與 PoC**，核心交易路徑等正式版與自己的回歸測試。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

延伸深度文：[PostgreSQL 19 一庫三模深度實測：pggql 1.0.0-rc1 × Oracle 26ai SQL/PGQ × Recursive CTE × pgvector GraphRAG](/posts/pg19-pggql-rc1-oracle26ai-cte-benchmark/)、[系列十：PostgreSQL × GraphRAG 實戰](/courses/pg19-graphrag/)。

*資料來源：`blog/content/posts/pg19-pggql-rc1-oracle26ai-cte-benchmark.md`（第 1、2、4、5、6 節，rocky2 實測）。Verified 2026-12-13。*
