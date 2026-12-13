---
title: "系列七｜Oracle 26ai → PostgreSQL 19 實證派遷移實戰"
description: "不背轉換口訣！在 Rocky Linux 10.3 上用 Oracle AI Database 26ai Free 23.26.4 與 PostgreSQL 19.0 實機跑完 4 組 Lab：型別／空字串／識別字邊界、PL/SQL 交易與自治交易、1,200,756 列全量搬遷（oracle_fdw 3.913 s、oracledb+COPY 13.057 s）四層 0.00 誤差對帳，以及 12 條 SQL 計畫對照、0.807 s 凍結窗 Cutover 與刻意失敗零損回退。"
hideMeta: true
---

把 Oracle 搬到 PostgreSQL，最危險的不是「轉換工具報錯」，而是**沒有報錯卻默默算錯**：空字串變成 NULL、金額被 `double` 吃掉幾分錢、`DATE` 的時分秒在轉型時消失、交易中一句失敗後整筆不見、Cutover 當下沒有一道會自動說「不」的閘門。

本系列延續「先做、實測、對帳、不猜」的實證派風格：全課 **5 大模組、15 章節**，4 組 Lab 全數在 rocky2（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）上以 **Oracle AI Database 26ai Free 23.26.4.0.0（FREEPDB1）** 為來源、獨立 **PostgreSQL 19.0（Port `55701`）** 為目標實機真跑，保留完整原始 Log。所有耗時都是單次執行的相對值，不是基準測試。

{{< youtube id="z2PjLeKZJbc" title="系列七｜Oracle 26ai → PostgreSQL 19 實證派遷移實戰（60 秒實機數據精華）" >}}

![Oracle 26ai → PostgreSQL 19 實證派遷移實戰總覽](/images/posts/pg19-oracle-migration/series7-overview-cards.png)

## 實機驗證亮點（4 組 Lab）

- **Lab 1｜型別、空字串與識別字邊界**：
  - Oracle 把 `''` 存成 NULL（`= ''` 0 列、`IS NULL` 23 列），PG 19 則把 `''` 與 NULL 分開。
  - `oracledb` 預設以 float 取數：`NUMBER(18,2)` 加總在 `double` 欄位差 **`2.79`**；`fetch_decimals=True` ＋ `numeric` 才完全相同。
  - `DATE`（含時分秒）→ `date`：40 列中 **21 列時分秒遺失**、distinct `24 → 6`；改 `timestamp(0)` 全保留。
  - `NUMBER(10)` 直接對應 `integer`：`9999999999` 超出 int4 → **`22003`**，整批 `COPY` 回滾。
  - `oracle_fdw` 讀取的 MD5 與搬遷表 MD5 完全一致：`af59fffa19963cdba1728783896cef89`。
- **Lab 2｜PL/SQL → PL/pgSQL、交易與自治交易**：
  - `PKG_ORDER_SETTLEMENT` 結算訂單 1..200，總額 **`248135.00`** 兩邊相同、稽核 200 筆。
  - 交易中一句失敗：Oracle 只撤銷該句（COMMIT 後 2 列），PG **`25P02`** 整筆中止（0 列）；`SAVEPOINT` 2 列、`ON_ERROR_ROLLBACK on` 4 列。
  - 自治交易：Oracle `PRAGMA AUTONOMOUS_TRANSACTION` 與 PG `dblink` 替代，外層 `ROLLBACK` 後稽核都保留（`200 → 201`）。
  - 併發 `MERGE` 同一新鍵：後到者等約 2.0 s 後 `ORA-00001`／`23505`；改 `INSERT … ON CONFLICT DO UPDATE` 兩邊成功（`qty=2`）。
- **Lab 3｜1,200,756 列全量搬遷與四層零誤差對帳**：
  - Route A `oracledb` → `COPY`：**`13.057 s`**（`91,962` rows/s）；Route B `oracle_fdw` `INSERT…SELECT`：**`3.913 s`**（`306,897` rows/s，在 A 之後跑、Oracle 快取已暖，只能當方向）。
  - 載入後補建 PK＋4 個索引合計 **`1.072 s`**、`ANALYZE` `0.134 s`。
  - 四層對帳：COUNT `1,200,756`、`net_amount` `1147500009.26` 等 8 欄 SUM 所有 diff = **`0.00`**、列層級 MD5 `2578129344209018` 兩邊相同、月份 × 通路 120 組 0 組不符。
- **Lab 4｜計畫回歸、plan_cache_mode 與 Cutover**：
  - 12 條代表查詢結果 **12/12 MATCH**；Q03 走 PG 19 B-tree skip scan（`Index Searches: 27`）；Q10 補 `lower(customer_code)` 表達式索引後 `10.129 ms → 0.042 ms`。
  - `plan_cache_mode`：一直用選擇性高的 store 13 不會翻轉；一直用 store 25 第 6 次才翻成 generic，多讀 692 buffers（約 3%）。
  - Cutover 演練 A：凍結 → 增量 65 列 → `setval` → 閘門 PASS → 冒煙 PASS，凍結窗 **`0.807 s`**；演練 B 刻意注入 `+100.00` → 閘門 FAIL（`rc=2`）→ 回退，Oracle 快照前後完全相同。

![系列七 Oracle 26ai vs PostgreSQL 19 遷移對照矩陣](/images/posts/pg19-oracle-migration/series7-migration-matrix.png)

## 適合誰

- 要把 Oracle 系統搬到 PostgreSQL 的 **DBA、開發者與架構師**。
- 已經會寫 SQL 與 PL/SQL，想知道「搬過去之後到底哪裡會不一樣」的工程團隊。
- 需要一套**能自動說「不」的對帳閘門**和**可回退 Cutover 腳本**的技術主管。

## 完整課綱（5 模組 15 章）

### 模組一｜評估與邊界（Ch01–Ch03）
- **Ch01**：遷移評估與實證派遷移心法
- **Ch02**：型別、空字串與識別字邊界陷阱實測
- **Ch03**：Sequence、IDENTITY 與系統視圖對照

### 模組二｜結構轉換（Ch04–Ch06）
- **Ch04**：數值精度、日期時間與字元集映射規範
- **Ch05**：分區表、約束與索引轉換實戰
- **Ch06**：自動轉換工具鏈與人工複核清單

### 模組三｜程式與交易語意（Ch07–Ch09）
- **Ch07**：Package 拆 Schema 與 Session 狀態陷阱
- **Ch08**：交易語意、SAVEPOINT 與自治交易替代
- **Ch09**：MERGE 併發行為與 orafce 相容層取捨

### 模組四｜搬遷、同步與對帳（Ch10–Ch12）
- **Ch10**：主力搬遷路線實測：`oracledb` + `COPY` vs `oracle_fdw`
- **Ch11**：增量同步：浮水印、重疊視窗與冪等設計
- **Ch12**：四層零誤差對帳閘門實戰

### 模組五｜效能與切換（Ch13–Ch15）
- **Ch13**：12 條代表 SQL 執行計畫跨引擎對照
- **Ch14**：Bind Peeking 與 `plan_cache_mode` 破除迷思
- **Ch15**：Cutover 成功演練與刻意失敗零損回退

## 誠實聲明

- 所有耗時都是**單次執行**的相對值；Oracle 與 PG 在同一台 VM。
- `ora2pg` v25.0 可執行，但 `DBD::Oracle 1.95` 連結失敗（缺 `libaio-devel`），轉換功能本次未測。
- 浮水印增量同步偵測不到 DELETE；LOB、PG 宣告式分區轉換尚未實測。

## 延伸閱讀
- [搬得過去 ≠ 搬得正確：用 1,200,756 列實機對帳拆解 Oracle 26ai → PostgreSQL 19 遷移的 8 個地雷](/posts/pg19-oracle-migration-lab/)

## 預約 15 分鐘免費課前確認
{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
