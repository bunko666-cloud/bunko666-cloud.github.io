---
title: "備援表看起來都在，為什麼主倉一倒 100 家門市還是斷了 94 家？SQL/PGQ＋Vector GraphRAG 實戰"
date: 2026-12-12T14:38:00+08:00
draft: false
description: "帳面上 100 家門市都有備援倉，WH-N01 一停擺，從源頭算只有 6 家撐得住、94 家斷鏈，日均營收風險 229,694.61 元（31.09%）。用 Oracle 26ai SQL/PGQ 屬性圖加向量檢索做 GraphRAG，PG 19 遞迴 CTE 結果一致，pgvector 與 Oracle VECTOR 40/40 名次相同。虛構示範資料，單次實測。"
tags: ["SQL/PGQ", "屬性圖", "GraphRAG", "pgvector", "Oracle 26ai", "PostgreSQL 19", "供應鏈", "向量檢索", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：**備援表只回答「最後一哩有沒有別條路」，不回答「備援倉自己的貨從哪來」**。我們的示範供應鏈有 100 家門市以 WH-N01 為主配倉，帳面上每家都有備援 lane，結果 WH-N01 停擺時，從供應商源頭算起只有 **6 家**還能補到貨，**94 家斷鏈**；這 94 家的日均營收是 **229,694.61 元，佔全公司 31.09%**。

> 資料說明：`tw_supply_dw` 是**虛構的示範資料**（346 個節點：6 倉、300 店、40 供應商；690 條運輸 lane），不是任何真實公司的供應鏈。數字來自 2026-12-12 在我們自己的測試 VM `rocky2`（PG 19.0＋pgvector、Oracle AI Database 26ai Free 23.26.4）的**單次實測**，不是正式 benchmark。

## 1 跳看起來很安全，3 跳才露餡

用 `CREATE PROPERTY GRAPH` 把節點表與 lane 表宣告成屬性圖，就能用 SQL/PGQ 查：

```sql
CREATE PROPERTY GRAPH supply_network_pg
  VERTEX TABLES (mod3_node KEY (node_id) LABEL node
    PROPERTIES (node_id, node_class, code, name, region, sub_class))
  EDGE TABLES (mod3_lane KEY (lane_id)
    SOURCE KEY (src_id) REFERENCES mod3_node (node_id)
    DESTINATION KEY (dst_id) REFERENCES mod3_node (node_id)
    LABEL lane PROPERTIES (lane_id, lane_class, distance_km, lead_hours));
```

先看最後一哩：WH-N01 停擺後，備援 lane 來自 WH-N02 的門市有 **94 家**，來自 WH-C01 的有 **6 家**。看到這裡，每家店都「有備援」。但接著問：**WH-N02 自己的進貨呢？** 查出來只有一條入邊：`WH-N01 → WH-N02`（lane 87，38.78 km）。主倉倒了，備援倉的貨也一起斷。把「從供應商出發、2～3 跳、路徑不經過 WH-N01」寫成圖查詢：

| N01 主配門市 | 仍可從供應商到達 | 斷鏈 |
|---:|---:|---:|
| 100 | 6 | **94** |

還能補到貨的 6 家（ST0026、ST0079、ST0132、ST0185、ST0238、ST0291）全部改走 WH-C01，最後一哩多跑約 25～28 km。處方也很直接：替 WH-N02 開一條不經 WH-N01 的進貨 lane，再重跑同一支查詢驗證。

### 為什麼用圖查詢，而不是再多寫幾層 JOIN？

量化路徑 `-[e IS lane]->{1,3}` 一行就列出所有 1～3 跳路徑，並且能對路徑上的邊做 `LISTAGG`、`COUNT`、`SUM`。例如供應商 S004 到門市 ST0052，列出的路徑第一條是 2 跳、139.75 km，與 pgRouting 的 `pgr_dijkstra` 最短路徑一致；差別是 SQL/PGQ 一次列出**所有**路徑，dijkstra 只給最短一條。

| 問題 | Oracle SQL/PGQ | PG pgRouting | PG 遞迴 CTE |
|---|---|---|---|
| 1～3 跳所有路徑 | `->{1,3}` 一行 | 不適合 | 自己維護 path 與防環 |
| 最短路徑 | 需自己 `ORDER BY km` | `pgr_dijkstra` 一行 | 可做但慢 |
| 排除故障節點 | `WHERE w.code <> 'WH-N01'` | 邊 SQL 加條件 | `WHERE e.target <> 1001` |
| 本題答案 | 100／6／94 | — | 100／6／94 |

街頭判斷：**問「有哪些路、經過誰」用 SQL/PGQ，問「最短最佳順序」用 pgRouting**；遞迴 CTE 是沒有圖功能時的保底，兩邊答案一樣。

## 向量檢索：把事故文件變成圖的入口

圖能告訴你「WH-N01 倒了會怎樣」，但 AI 怎麼知道該查 WH-N01？答案是讓它從事故文件找證據。我們把 2,000 篇事故報告做成 128 維向量（字元 1～3-gram TF-IDF 加 SVD，詞彙 5,903、解釋變異 0.7312，繁中不需要斷詞器），同一份向量寫進兩個資料庫：

- PG：`vector(128)`＋HNSW（`m = 16, ef_construction = 64`，索引 1640 kB）＋`pg_trgm` GIN（752 kB）。
- Oracle：`VECTOR(128, FLOAT32)`，IVF 與 HNSW 向量索引在 Free 版都建得起來。

**跨庫一致性**是重點：4 個查詢×Top-10 的精確餘弦名次 **40/40 相同**，最大距離差 1.270e-07（float32 累加順序的尾數差）；Hybrid RRF（向量名次與關鍵字名次的倒數和）Top-10 同樣 **40/40**；向量讀回 **2,000 筆逐位元相同**。兩庫結果不一樣時，先查三件事：向量是不是同一份、同分規則是否一致、有沒有不小心走到近似索引。

### Hybrid 不是萬靈丹：Q3 的教訓

四題的命中數裡，Q1「WH-N01 壓縮機故障 超溫 雙 11 爆單」Hybrid 明顯勝出（Top-10 命中從 2 篇變 6 篇）；Q2、Q4 單一方法已經滿分，Hybrid 沒退步。**但 Q3 的 Top-5 反而少了 1 篇**：因為「故障、雙 11、爆單」也出現在大量「準點率下滑」日報裡，RRF 把它們推上來。這不是 bug，而是 RRF 獎勵「兩邊都還不錯」的文件。

解法是**結構化前置過濾**，用 SQL 條件而不是改提示詞：只看 2026-11-01 之後、嚴重度 ≥ 4。過濾後 Top-5 變成 1904、1924、1923、1906、1887，連「冷藏廂連續超溫 14 筆」的 1906 也進來了，兩個資料庫相同。索引也量過：PG 的 HNSW 近似 Top-10 與精確 Top-10 重疊 10/10（2,000 筆規模下 planner 平常會選循序掃描，這很正常，索引是為更大的資料量準備的）。

### 向量索引的兩種選擇與容量

Oracle 的向量索引在 Free 版 IVF 與 HNSW 都建得起來：IVF 的計畫是先掃質心表，再只讀對應的分區；HNSW 放在 SGA 的 Vector Pool，查詢要寫 `FETCH APPROX FIRST 10 ROWS ONLY` 才會走近似索引，近似 Top-10 與精確 Top-10 重疊 10 筆。這台 rocky2 的 `vector_memory_size` 原本就是 256M，沒有改任何參數。2,000 筆 128 維對 Free 版毫無壓力，但如果資料量到百萬筆以上，要先算 Vector Pool 的容量，或改用不吃 Vector Pool 的 IVF，不要等線上掛了才發現記憶體不夠。

## GraphRAG：檢索、抽實體、走圖、算錢，一條 SQL

1. **檢索**：問題「北部冷鏈倉突發故障與雙 11 爆單超溫」，Hybrid RRF＋前置過濾，**不鎖倉別**。
2. **抽實體**：前 5 篇證據全部指向 `WH-N01／N01-A1-CH`（5/5 票）。實體是**證據算出來的**，不是我們告訴它的。
3. **走圖**：該倉的 100 家主配門市，從供應商出發不經故障倉還能到的才算可繞道。
4. **算錢**：近 30 日（2026-11-12～12-11）每店日均營收加總。

```json
{ "primary_stores": 100, "cut_off_stores": 94,
  "daily_revenue_at_risk": 229694.61, "daily_revenue_reroutable": 14289.10,
  "company_daily_revenue": 738747.33, "at_risk_share_pct": 31.09 }
```

**對帳**：229,694.61 加 14,289.10 等於 **243,983.71**，正好是語意層 `v_store_supply_impact` 裡 WH-N01 的日均營收，兩條獨立路徑對得上。這個證據包就是 AI Agent 的輸入，Agent 不必懂 SQL 也不必懂圖，只要引用文件編號、給出調度建議；每個數字都能回資料庫重算。在 AI Agent 工具那一層，同一個結果由 `trace_warehouse_outage_impact` 工具輸出，PG 與 Oracle 的結果 SHA-256 完全相同。

## 實測踩到的坑

以下三個坑記錄在課程章節裡，是開發過程遇到的實際錯誤；原始報錯文字不在最終版的驗證日誌中，所以這裡只轉述，不附輸出。

- PG 遞迴 CTE 的遞迴項型別要一致，`distance_km::numeric` 沒轉會回 `42804`。
- Oracle `FROM_VECTOR(... RETURNING VARCHAR2(8000))` 回 `ORA-00910`，本機 `MAX_STRING_SIZE` 是標準 4000，改 4000 即可。
- Oracle 不允許同一個 SELECT 混用彙總與非相關純量子查詢（`ORA-00937`），改成兩個衍生表相乘。

## 這個發現對營運意味著什麼

這個案例最值錢的不是 94 這個數字，而是**驗證方式**：帳面上的備援 lane 檢查（1 跳）全部通過，只有從供應商源頭往下算多跳、並把故障節點排除，才會發現備援倉自己是單點。建議落地時做三件事：第一，把「主倉停擺」寫成固定的圖查詢，每次調整供應鏈 lane 後都重跑；第二，把結果換算成日均營收風險，讓非技術的主管看得懂「31.09% 的營收掛在同一個單點」；第三，處方做完後用同一支查詢驗證，答案要從 94 降下來。有這三步，備援才從「文件上有」變成「查得出來」。

## 限制與誠實說明

我們用的是本機可重現的 TF-IDF＋SVD 基準線，不是正式的語意嵌入模型，語意能力會比正式模型弱；換成 BGE-M3 之類只需要改向量維度，流程不變。評估只有 4 個查詢，每題的標準答案由結構化欄位定義，不是統計上的檢索品質定論。Oracle Text 的 `CONTAINS` 需另建索引與中文 lexer，這次關鍵字比對用 `INSTR`，和 PG 的 `strpos` 對齊。

相關文章：[為什麼 AI 不該直接寫 SQL（語意層護欄）](/posts/dw-semantic-layer-ai-agent-guardrails/)、[進階分析 SQL 與 DuckDB ASOF JOIN](/posts/oracle26ai-pg19-analytical-sql-duckdb-asof/)。

{{< cta href="/courses/" label="看一對一實戰課：旗艦系列二（Oracle 26ai × PostgreSQL 19 × R × DW × AI Agent）" note="5 模組 21 章、19 支終端機示範影片，全部實測、逐字留 log。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
