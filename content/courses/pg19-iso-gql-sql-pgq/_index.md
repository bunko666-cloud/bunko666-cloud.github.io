---
title: "系列八｜ISO GQL × SQL/PGQ 雙引擎實戰：從關聯思維到圖查詢"
description: "圖查詢三部曲・系列 A！不背語法手冊，在 Rocky Linux 10.3 上用 PostgreSQL 19.0（pggql 1.0.0）與 Oracle AI Database 26ai Free（23.26.4）雙引擎實機對照：ANY SHORTEST 4 跳最短路徑快 PG Recursive CTE 8–9 倍且 0 B 磁碟溢寫、TW_SUPPLY_DW 5/5 跨庫 0-diff 對帳、gql.compact(65536) 壓縮省 28.4% 空間，並附手建 jsonb 索引下推實證與四路選型決策樹。"
hideMeta: true
---

一提到「圖查詢」，很多團隊第一反應是「要不要再多買一套獨立圖資料庫？」但實務上真正該先問的是：**在什麼跳數與題型下，關聯表根本已經贏了？什麼題型會把 Recursive CTE 打到溢寫磁碟？國際標準 ISO/IEC 9075-16（SQL/PGQ）與 ISO/IEC 39075（ISO GQL）各自能做到哪裡？**

本系列是「圖查詢三部曲」的 **系列 A**，延續「先做、實測、對帳、不猜」的實證派風格：全課 **5 大模組、15 章節（58,572 字）**，全數在 rocky2（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）上以 **PostgreSQL 19.0（Port `55701` + `pggql 1.0.0-rc1`）** 與 **Oracle AI Database 26ai Free（`23.26.4.0.0`）** 雙引擎實機真跑，保留完整 `EXPLAIN (ANALYZE, BUFFERS)`、錯誤碼與 0-diff 對帳數據。pggql 已於 2026-12-16 發布正式版 `1.0.0`（tag `pggql-1.0.0`）；本頁數據仍是 `1.0.0-rc1` 時期的實測結果，未在 1.0.0 重新量測。

{{< youtube id="VHmT-CzZK2M" title="系列八｜ISO GQL × SQL/PGQ 雙引擎實戰：PG 19 pggql × Oracle 26ai Free（60 秒實機數據精華）" >}}

![系列八 ISO GQL × SQL/PGQ 雙引擎實戰總覽](/images/posts/pg19-iso-gql-sql-pgq/series8-overview-cards.png)

## 實機驗證亮點

- **同題三解與黃金分界（`aml_5k`：5,000 節點 / 25,000 邊，3 次熱快取中位數 0-diff）**：
  - Q1 `1 → {1,2}`（53 列）：PG 19 關聯表 **`0.26 ms`** vs `pggql` `5.07 ms`（淺層點查關聯表勝）。
  - Q2 `1 → {1,3}`（270 列）：PG 19 關聯表 **`0.35 ms`** vs `pggql` `7.24 ms`。
  - **Q3 `ANY SHORTEST 1 → 4994`（4 跳最短路徑）**：**`pggql` `4.30 ms`（`shared hit=1,570`、`0 B` 溢寫）** vs **PG `Recursive CTE + CYCLE` `33.70–38.45 ms`（`shared hit=13,680`、`temp read=914 written=2,022`，即使走 `Index Only Scan` 且 `Heap Fetches: 0` 仍溢寫 `8.8 MiB` 磁碟暫存檔）** → **`pggql` 快 8–9 倍、少讀 8.7 倍緩衝區、零溢寫**。
  - Q4 全圖 3 跳閉環（192 列）：PG 3-way JOIN **`11.09 ms`** vs `pggql` `24.49 ms`。
- **跨雙引擎 5/5 零誤差與標準邊界（`TW_SUPPLY_DW`：346 點 / 690 邊）**：
  - 有界查詢 `{1,2}`（10,117）、`{1,3}`（1,149）、`{1,5}`（5,041）、3 跳環（6）、無向 1 跳（1,380）雙庫 **5/5 結果完全 0-diff**。
  - 實機驗證 Oracle 26ai Free 錯誤碼邊界：`->+`/`->*`（`ORA-40985`）、`{1,}`（`ORA-40984`）、`ANY/ALL SHORTEST`（`ORA-40987`）、`ACYCLIC`/`TRAIL`/`SIMPLE`（`ORA-00927`）。
  - 同一份資料在 PG 19 `pggql` 全數通過：`ANY SHORTEST`（`1.22 ms`）、`ALL SHORTEST`（`0.90 ms`）、`SHORTEST 5`（`1.39 ms`）、`ACYCLIC ->+` 3 條（`2.36 ms`）vs `TRAIL ->+` 24 條（`14.76 ms`）。
- **底層儲存解剖、`gql.compact()` 與實機排雷**：
  - 拆解 `pggql` 6 張內部表（`nodes`、`edges`、`_adj_delta`、`_adj_base`、`_ids`、`_graph`）；執行 `gql.compact('aml_5k', 65536)`＋`VACUUM FULL` 後空間 **`15,528 KiB → 11,112 KiB`（-28.4%）**、Q3 延遲再降 `9.7%`。
  - 實證在 `aml_5k.nodes` 手建 `jsonb` B-tree 表達式與 GIN 索引對 Q1 幾乎無感（`5.07 → 4.96 ms`），證明當時的 `rc1` 尚未下推至使用者索引（2026-12-16 在 `1.0.0` 檢查內部計畫，仍未使用手建索引）。
  - 完整收錄 `gql.query` 唯讀 vs `FROM gql.execute` 寫入、`GROUP BY ()` 全表聚合、單一 `INSERT` 4 pattern 上限（`54000`）與 `p_max_rows`/`p_max_states` 防呆護欄。

![aml_5k 四題耗時對照與 Q3 EXPLAIN BUFFERS 鐵證](/images/posts/pg19-iso-gql-sql-pgq/series8-benchmark-buffers.png)

![Oracle 26ai SQL/PGQ vs PG 19 pggql 雙引擎能力矩陣](/images/posts/pg19-iso-gql-sql-pgq/series8-dual-engine-matrix.png)

## 適合誰

- 已經會寫 SQL、想系統化跨入 **ISO GQL 與 ISO SQL/PGQ** 的資料庫工程師、DBA 與後端開發者。
- 正在評估「該繼續寫 Recursive CTE、用 Oracle SQL/PGQ、導入 PG `pggql`，還是另建獨立圖資料庫」的架構師。
- 準備接著挑戰 **系列 B（企業一庫多模＋RLS 權限治理）** 與 **系列 C（PostgreSQL × GraphRAG）** 的技術團隊。

## 完整課綱（5 模組 15 章）

### 模組一｜從關聯思維到圖查詢（Ch01–Ch03）
- **Ch01**：圖資料庫從哪來？從 1960s 網路型 DB 到 ISO SQL/PGQ 與 ISO GQL
- **Ch02**：同題三解：Recursive CTE × SQL/PGQ × ISO GQL 並排拆解
- **Ch03**：實戰環境建置與三方能力探測（PG 19 + pggql × Oracle 26ai）

### 模組二｜兩種圖建模哲學（Ch04–Ch06）
- **Ch04**：Oracle 26ai SQL/PGQ 建模哲學：零複製視圖與字典解剖
- **Ch05**：pggql 內部儲存解剖：原生 Table AM、批次匯入與 `gql.compact()` 壓縮實戰
- **Ch06**：開放圖（`ANY`）vs 封閉圖型別（`CREATE GRAPH TYPE`）：彈性與嚴格約束的取捨

### 模組三｜核心路徑與圖模式匹配（Ch07–Ch09）
- **Ch07**：核心圖樣式比對：方向性、無向邊、繁體中文屬性與參數化查詢
- **Ch08**：變長路徑與四種路徑語意：`WALK`、`TRAIL`、`ACYCLIC`、`SIMPLE`
- **Ch09**：最短路徑全攻略：`ANY SHORTEST`、`ALL SHORTEST`、`SHORTEST k GROUPS` 與斷點判定

### 模組四｜進階管線、聚合與圖資料異動（Ch10–Ch12）
- **Ch10**：ISO GQL 線性查詢管線：`LET`、`FILTER`、`FOR`、`NEXT` 與 `OPTIONAL MATCH`
- **Ch11**：聚合分組、水平展開與 SQL 混合查詢（GQL × Relational JOIN）
- **Ch12**：圖資料異動與交易一致性：`SET`、`REMOVE`、`DETACH DELETE` 與 MVCC

### 模組五｜執行計畫、效能分界與架構選型（Ch13–Ch15）
- **Ch13**：執行計畫深度拆解：Oracle `DBMS_XPLAN` vs PG `EXPLAIN (ANALYZE, BUFFERS)`
- **Ch14**：索引、壓縮與防呆調校實證：為什麼淺層查詢關聯表還是比較快？
- **Ch15**：實證派架構選型決策樹與三部曲總銜接

## 預約 15 分鐘免費課前確認
{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
