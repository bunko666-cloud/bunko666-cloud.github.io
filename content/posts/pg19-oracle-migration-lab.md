---
title: "搬得過去 ≠ 搬得正確：用 1,200,756 列實機對帳拆解 Oracle 26ai → PostgreSQL 19 遷移的 8 個地雷"
date: 2026-12-13T09:55:00+08:00
draft: false
tags: ["Oracle 26ai", "PostgreSQL 19", "資料庫遷移", "oracle_fdw", "orafce", "對帳", "Cutover", "實機實測"]
categories: ["資料庫實戰"]
summary: "把 Oracle → PostgreSQL 遷移最常見的靜默誤差全部搬上 rocky2 實機：double 吃掉 2.79、DATE 轉 date 丟失 21/40 列時分秒、交易中一句失敗 25P02 整筆中止、1,200,756 列 oracle_fdw 3.913 s 全量搬遷四層 0.00 誤差對帳，以及 0.807 s 凍結窗 Cutover 與刻意失敗零損回退。"
---

Oracle 遷移專案最常見的結局不是「轉不過去」，而是**轉過去了、上線了，三週後財務對帳差幾分錢、報表少了時間、某支批次在錯誤後默默什麼都沒寫進去**。這些問題沒有一個會在轉換工具的報告裡出現。

為了讓 [系列七｜Oracle 26ai → PostgreSQL 19 實證派遷移實戰](/courses/pg19-oracle-migration/) 的每一個結論都有憑有據，我們在 rocky2（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）上以 **Oracle AI Database 26ai Free 23.26.4.0.0** 為來源、獨立 **PostgreSQL 19.0（Port `55701`）** 為目標，跑完 4 組 Lab，整理出最值得記在手邊的 8 個實機發現。所有耗時都是單次執行的相對值，不是基準測試。

{{< youtube id="z2PjLeKZJbc" title="系列七｜Oracle 26ai → PostgreSQL 19 實證派遷移實戰（60 秒實機數據精華）" >}}

![Oracle 26ai → PostgreSQL 19 實證派遷移實戰總覽](/images/posts/pg19-oracle-migration/series7-overview-cards.png)

## 1. 空字串在 Oracle 就是 NULL

Oracle 把 `''` 寫入後存成 NULL：`WHERE col = ''` 回 **0 列**、`IS NULL` 回 **23 列**；`'a' || NULL || 'b'` 得到 `ab`。PG 19 裡 `''` 與 NULL 是兩回事，`'a' || NULL || 'b'` 是 NULL（要用 `concat()` 才得 `ab`）。依賴「空字串等於 NULL」的查詢與約束，搬遷前一定要先盤點。

## 2. 金額欄位被 double 吃掉 2.79

`python-oracledb` 預設把 `NUMBER` 取成 float：`1/3` 變 `0.3333333333333333`，`12345678901234567.89` 變 `1.2345678901234568e+16`。`NUMBER(18,2)` 的 SUM 在 Oracle 是 `1234567910123692.79`，落在 `double` 欄位的 PG 差了 **`2.79`**；打開 `fetch_decimals=True` 並用 `numeric` 欄位後完全相同。另外 `-2.5` 轉整數：Oracle `NUMBER(10)` 得 `-3`，`float8 → bigint` 卻得 **`-2`**。

## 3. DATE 轉 date，21/40 列時分秒消失；NUMBER(10) 轉 integer 整批回滾

| 案例 | Oracle 26ai | PostgreSQL 19 | 對策 |
|---|---|---|---|
| `DATE`（含時分秒）→ `date` | 保留時分秒 | 40 列中 **21 列時分秒遺失**，distinct `24 → 6` | 用 `timestamp(0)` 全保留 |
| `NUMBER(10)` → `integer` | — | `9999999999` 超出 int4 → **`22003`**，整批 `COPY` 回滾 | `oracle_fdw` IMPORT 對應 `bigint` |
| `VARCHAR2(10 BYTE)` ← 臺北實戰 | 12 bytes → `ORA-12899` | `varchar(10)` 以字元計，10 字 OK、11 字 `22001` | 依字元重新定義長度 |
| 未加引號識別字 | 折大寫（`ORDERCODE` → `ORA-00904`） | 折小寫（`ordercode` → `42703`） | `"OrderCode"` 兩邊都要引號 |
| Sequence／IDENTITY | 3 筆失敗 INSERT 吃掉序號（40 列、CURRVAL 43） | `OVERRIDING SYSTEM VALUE` 後未 `setval` → `23505` | 搬完資料一定要 `setval` |

`oracle_fdw` `IMPORT FOREIGN SCHEMA` 會把 `DATE` 對應成 `timestamp(0)`、`NUMBER(10)` 對應 `bigint`；用 FDW 讀出的 MD5 與搬遷表 MD5 完全一致：`af59fffa19963cdba1728783896cef89`。

## 4. 交易中一句失敗：Oracle 留 2 列，PG 留 0 列

同一段「寫三列、中間一句出錯、最後 COMMIT」的流程：Oracle 只撤銷出錯的那一句，COMMIT 後留 **2 列**；PG 19 進入 **`25P02`**（交易已中止），COMMIT 實際變成 ROLLBACK，留 **0 列**。改用 `SAVEPOINT` 得 2 列；psql `ON_ERROR_ROLLBACK on` 得 4 列；PL/pgSQL `EXCEPTION` 子區塊則會撤銷區塊內先前的寫入。批次程式搬過來時，錯誤處理一定要重寫，不能照抄。

## 5. 自治交易與併發 MERGE

- **自治交易**：Oracle `PRAGMA AUTONOMOUS_TRANSACTION` 的稽核在外層 `ROLLBACK` 後仍保留（`200 → 201`）；PG 以 `dblink` 替代得到同樣結果（`200 → 201`），普通 `INSERT` 則跟著回滾（0 列）。
- **套件結算**：`PKG_ORDER_SETTLEMENT` 結算訂單 1..200 總額 **`248135.00`** 兩邊相同；但 Oracle 套件變數跨交易保留，PG 用 GUC 模擬時 `ROLLBACK` 也會回滾（`201 → 200`）。
- **併發 `MERGE` 同一新鍵**：後到的 Session 等約 2.0 s 後 Oracle 報 `ORA-00001`、PG 報 `23505`；改寫 `INSERT … ON CONFLICT DO UPDATE` 兩邊都成功（`qty=2`）。
- **orafce**：函式在 `oracle` schema，需要 `search_path=oracle,pg_catalog,public`（否則 `42883`）；`''::varchar2` **不是** NULL。

## 6. 1,200,756 列全量搬遷：兩條主力路線

| 情境 | Route A `oracledb` → `COPY` | Route B `oracle_fdw` `INSERT…SELECT` |
|---|---|---|
| 200,000 列切片 | `2.369 s`，`84,420` rows/s | `0.679 s`，`294,500` rows/s |
| 全量 1,200,756 列 | **`13.057 s`**，`91,962` rows/s | **`3.913 s`**，`306,897` rows/s |
| 對帳 | PASS（0 mismatches） | PASS（0 mismatches） |

Route B 是在 Route A 之後跑的（Oracle 快取已暖），所以「約 3 倍」只能當方向。載入後再補建 PK＋4 個索引合計 **`1.072 s`**、`ANALYZE` `0.134 s`。

## 7. 四層零誤差對帳閘門

![系列七 Oracle 26ai vs PostgreSQL 19 遷移對照矩陣](/images/posts/pg19-oracle-migration/series7-migration-matrix.png)

1. **COUNT**：`1,200,756` = `1,200,756`。
2. **SUM**：`net_amount` `1147500009.26`、`gross_amount` `1171588623.00`、`tax_amount` `57375305.73` 等 8 欄，**所有 diff = 0.00**。
3. **列層級 MD5**（每列 18 欄串接 → md5 前 32 bit 加總）：`2578129344209018` 兩邊相同。
4. **月份 × 通路分組**：Oracle 120 組 = PG 120 組，0 組不符。

增量同步（浮水印 + 5 秒重疊窗 + `ON CONFLICT` 冪等）：Oracle 新增 30＋更新 20 後，同步前閘門 FAIL，同步 50 列 `0.041 s` 後 PASS，重跑一次仍 PASS。注意：浮水印偵測不到 DELETE。

## 8. 計畫回歸、plan_cache_mode 與 0.807 秒 Cutover

- **12 條代表查詢結果 12/12 MATCH**。Q03 在 PG 19 走 B-tree skip scan（`Index Searches: 27`）；Q10 `lower(customer_code)` 在 Oracle 原庫沒有函式索引，遷移時補上表達式索引，PG 從 `10.129 ms` 變 **`0.042 ms`**（單次）。
- **`plan_cache_mode`**：一直用選擇性高的 store 13，7 次全 custom、沒有翻轉；一直用 store 25，第 6 次翻成 generic，buffers `23,148` vs custom `22,456`（多約 3%）——不是災難，傾斜更嚴重時才會放大。
- **Cutover 演練 A**：`ALTER TABLE … READ ONLY` 凍結（凍結中寫入 → `ORA-12081`）→ 最終增量 65 列 → `setval` → 閘門 PASS → 冒煙 PASS，凍結窗 **`0.807 s`**、總計 `1.025 s`。
- **演練 B（刻意失敗）**：在 PG 注入 `+100.00` → 閘門 **FAIL（`rc=2`）** → 中止切換、解凍；Oracle 回退前後快照完全相同（count `1045`、sum `1671688.33`），凍結窗 `0.821 s`。
- **反向回退的坑**：演練 A 的 PG 冒煙新單拿到 `order_id 1041`，而 Oracle 序列下一號也是 `1041`，要反向回 Oracle 前必須先處理序列。

---

想完整帶走這套 5 大模組、15 章節的實證派遷移工具箱（Lab 1–4 腳本、四層對帳閘門與可回退的 Cutover 腳本）？歡迎檢視 [系列七完整課綱](/courses/pg19-oracle-migration/)，或預約 15 分鐘免費課前確認，直接拿您手上的 Oracle 物件與 SQL 來評估。
