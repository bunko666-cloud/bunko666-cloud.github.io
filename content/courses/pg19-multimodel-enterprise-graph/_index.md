---
title: "系列九｜PostgreSQL 一庫多模企業實戰：金融反洗錢、台灣供應鏈斷鏈分析與 RLS 權限治理"
description: "圖查詢三部曲・系列 B！不靠獨立圖資料庫，一顆 PostgreSQL 19.0（pggql 1.0.0）貫穿金融反洗錢（AML 8–9× 加速且 0 B 溢寫）、台灣供應鏈斷鏈分析（TW_SUPPLY_DW 5/5 跨庫 0-diff、1.37 ms 不可達判定）、PG 原生每跳 RLS（隱藏 SecretHub 自動由 2 跳繞 3 跳）、SERIALIZABLE SSI（40001）與 pg_dump -Fc 零誤差還原。"
hideMeta: true
---

當團隊驗證過圖查詢的價值後，真正卡住企業導入的往往不是語法，而是**架構與治理**：要不要再多養一套獨立圖資料庫、忍受 ETL 同步延遲與雙庫備份對不齊？如果圖裡有敏感中繼節點，怎麼防止分析師從「最短跳數」反推機密？

本系列是「圖查詢三部曲」的 **系列 B**，延續「先做、實測、對帳、不猜」的實證派風格：全課 **5 大模組、15 章節（24,664 字）**，所有數據、RLS 繞路、SSI `40001` 與 `pg_dump`/`pg_restore` 演練全數在 rocky2（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）的 **PostgreSQL 19.0（Port `55701` + `pggql 1.0.0-rc1`）× Oracle AI Database 26ai Free（`23.26.4.0.0`）** 實機驗證。pggql 已於 2026-12-16 發布正式版 `1.0.0`（tag `pggql-1.0.0`）；本頁數據仍是 `1.0.0-rc1` 時期的實測結果，未在 1.0.0 重新量測。

{{< youtube id="x2tUnNRyGF4" title="系列九｜PostgreSQL 一庫多模企業實戰：金融反洗錢、台灣供應鏈斷鏈分析與每跳 RLS（60 秒實機數據精華）" >}}

![系列九 PostgreSQL 一庫多模企業實戰總覽](/images/posts/pg19-multimodel-enterprise-graph/series9-overview-cards.png)

## 實機驗證亮點

- **金融反洗錢（AML）多跳追蹤與同快照 KYC `JOIN`（`aml_5k`：5,000 帳戶 / 25,000 轉帳邊）**：
  - `ANY SHORTEST 1 → 4994`（4 跳）：**`pggql` `4.30 ms`（`shared hit=1,570`、`0 B` 溢寫）** vs **PG `Recursive CTE + CYCLE` `33.70–38.45 ms`（`shared hit=13,680`、溢寫 `8.8 MiB`）** → **快 8–9 倍、零溢寫**。
  - `gql.compact('aml_5k', 65536)`＋`VACUUM FULL` 後空間由 **`15,528 KiB → 11,112 KiB`（-28.4%）**，並在同一交易快照內直接與關聯 `kyc_accounts` 主檔 `JOIN`，徹底消除雙庫 ETL 延遲。
  - 清楚劃分分工邊界：1–2 跳點查（`0.26 ms`）與全圖 3 跳閉環（`11.09 ms`）留給關聯表與 3-way JOIN，多跳最短路徑與無界防環交給 `pggql`。
- **台灣供應鏈斷鏈衝擊分析與備援繞路（`TW_SUPPLY_DW`：346 據點 / 690 `LANE` 邊）**：
  - Oracle 26ai `SUPPLY_NETWORK_PG` × PG 19 `supply_pg` 5 道跨庫驗收查詢 **5/5 完全 0-diff**。
  - 秒算據點 `1001` 往下 1–3 跳（`1,149` 條、`8.97 ms`）與 1–5 跳（`5,041` 條、`38.01 ms`）斷鏈衝擊半徑，以及不可達斷點判定 `1001 → 3040`（`1.37 ms`）。
  - 實證備援路徑語意差異：`ACYCLIC ->+`（**3 條**、`2.36 ms`）vs `TRAIL ->+`（**24 條**、`14.76 ms`），並用 `SHORTEST 2 GROUPS` 一次算出主路徑與次優備援方案。
- **PG 原生每跳 RLS 權限隔離與企業級 ACID / DR**：
  - 對 `rls_demo.nodes` 啟用 PostgreSQL 原生 RLS 隱藏機密樞紐 `SecretHub` 後，一般分析師 `gql_analyst` 執行**一字未改**的 `ANY SHORTEST` 即自動從 **2 跳繞路為 3 跳**，徹底杜絕中繼節點洩漏。
  - 實機驗證 **Closed Graph Type（`23514` 約束）**、**雙連線 MVCC（`0 → 1`）**、**`SERIALIZABLE` SSI（`40001` 重試模式）**，以及 **`pg_dump -Fc` → `pg_restore`（`exit 0`、0 誤差直接跑通圖查詢）**。

![每跳 RLS 實機實證：SecretHub 隱藏後 ANY SHORTEST 自動由 2 跳繞 3 跳](/images/posts/pg19-multimodel-enterprise-graph/series9-per-hop-rls-detour.png)

![台灣供應鏈 TW_SUPPLY_DW 雙庫 5/5 0-diff 與 ACYCLIC vs TRAIL 備援繞路對照](/images/posts/pg19-multimodel-enterprise-graph/series9-supply-chain-matrix.png)

## 適合誰

- 已經完成 **系列八（ISO GQL × SQL/PGQ 雙引擎實戰）**、準備把 PG 19 圖查詢推進正式生產環境的架構師與 DBA。
- 正在評估以單一 PostgreSQL 取代「關聯庫＋獨立圖庫」雙架構的金融風控（AML）、供應鏈與多租戶平台團隊。
- 需要落實 **列級資安隔離（RLS）**、嚴格交易一致性（SSI）與單一備份災難復原（DR）的企業工程團隊。

## 完整課綱（5 模組 15 章）

### 模組一｜企業一庫多模架構與治理基礎（Ch01–Ch03）
- **Ch01**：為什麼企業放棄「關聯庫＋獨立圖庫」雙架構？
- **Ch02**：生產級圖 Schema 治理：Closed Graph Type 與 `23514` 約束
- **Ch03**：`SECURITY INVOKER`、角色隔離與 `gql.query` 唯讀邊界

### 模組二｜實戰場景一：金融反洗錢（AML）多跳追蹤（Ch04–Ch06）
- **Ch04**：金融反洗錢（AML）雙模建模、批次載入與 `gql.compact()` 壓縮管線
- **Ch05**：資金分層（Layering）追蹤：`ANY SHORTEST` 8–9× 加速與零溢寫實證
- **Ch06**：洗錢閉環偵測的分工邊界與同快照 KYC 主檔 `JOIN`

### 模組三｜實戰場景二：台灣供應鏈斷鏈衝擊分析（Ch07–Ch09）
- **Ch07**：台灣供應鏈 `TW_SUPPLY_DW` 跨引擎同步與 5/5 零誤差對帳
- **Ch08**：斷鏈衝擊半徑、不可達斷點判定與孤立據點保留
- **Ch09**：備援繞路與路徑語意治理：`ACYCLIC` vs `TRAIL` 與 `SHORTEST 2 GROUPS`

### 模組四｜企業級安全與並發：每跳 RLS 與 `SERIALIZABLE` SSI（Ch10–Ch12）
- **Ch10**：獨立圖庫的權限盲區與 PG 原生「每跳 RLS」架構
- **Ch11**：實機實證：`SecretHub` 隱藏後，`ANY SHORTEST` 自動由 2 跳繞 3 跳！
- **Ch12**：雙連線並發實證：MVCC 可見性與 `SERIALIZABLE` SSI（`40001`）重試模式

### 模組五｜DBA 生產維運、備份還原與上線檢查清單（Ch13–Ch15）
- **Ch13**：生產空間治理：`_adj_delta` 監控、`gql.compact()` 與查詢防呆護欄
- **Ch14**：單一備份的威力：`pg_dump -Fc` → `pg_restore` 零錯誤還原演練
- **Ch15**：企業上線檢查清單與銜接系列 10（PostgreSQL × GraphRAG）

## 預約 15 分鐘免費課前確認
{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
