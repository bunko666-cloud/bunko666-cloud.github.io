---
title: "不改程式，資料庫換得成嗎？（五）：一百題搬到 T-SQL——三方對照"
slug: "babelfish-05-classic-sql-100-three-way"
date: 2026-12-16T14:20:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "Rocky Linux", "經典 SQL 一百題", "相容性", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "與其憑印象說「差不多相容」，不如拿 100 道真實題目逐題跑。《經典 SQL 一百題》改寫成 T-SQL 後，和同一個叢集的 PostgreSQL 18.4 比對：原樣相同 3 題、改寫後相同 94 題、仍有差異 3 題、無法移植 0 題；和真 SQL Server 2025 逐字比對：69 題相同、28 題有差異、3 題報錯。這一篇說明兩種比對口徑為什麼不同、28 題差異裡哪些只是格式、反向陷阱 Q33、錯誤號 245、@@VERSION 12.0 的誤讀，以及 8 項常見缺口與繞法。新的 Babelfish 缺口以 9 個計。只做功能驗證，沒有做效能或空間量測。"
---

> **《Babelfish × SQL Server 搬遷》系列第 5 篇（共 6 篇）。** 系列首頁：[《Babelfish × SQL Server 搬遷》系列導覽](/posts/babelfish-series/)。
> 前一篇：[第 4 篇：中文排序——Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)。
> 相關課程：[《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。

## 與其憑印象，不如拿 100 道題目逐題跑

前面幾篇，阿哲已經知道 Babelfish 裝得起來、哪些 T-SQL 會報錯、哪些不報錯卻悄悄不同，也處理了中文排序。主管問他：「所以，到底相容到什麼程度？」

阿哲差點回答「差不多」。但他想起前幾篇的教訓：差不多，往往就是出事的地方。與其憑印象，不如拿一套真實的題目逐題跑。

他選的是已經發布的 [《經典 SQL 一百題》](/courses/classic-sql-100/)：100 道有業務情境的 SQL 題。把每一題改寫成 T-SQL，在 Babelfish 上跑，再分別和 PostgreSQL、真 SQL Server 2025 的結果比對。

課程頁已經有 100 題的逐題結果。這一篇不重寫那 100 題，而是說明**三方對照怎麼讀**：兩種比對的算法為什麼不同、「28 題有差異」是不是代表 28 題結果都錯，以及幾個容易誤讀的地方。

## 先看結論（白話版）

1. **對 PostgreSQL 18.4**：100 題中，3 題原樣就能跑且結果相同，94 題改寫成 T-SQL 後結果相同，3 題改寫後仍有差異（Q65、Q84、Q85），0 題整題無法移植。
2. **對真 SQL Server 2025**：69 題輸出逐字相同，28 題有差異，3 題在真 SQL Server 報錯。
3. **「3 題差異」和「28 題差異」不能直接相比**：對 PostgreSQL 的比對會先把數字、日期、JSON 正規化，所以小數位數、JSON 排版不算差異；對 SQL Server 是逐字比對，這些就會算成差異。
4. **28 題差異大多不是結果錯了**：其中有只是小數位數、JSON 排版、列順序不同的格式差異，也有「題目本身結果相同，但腳本裡額外嘗試的原生寫法在 Babelfish 失敗」。真正的行為差異很少。
5. **也有反方向的陷阱**：Q33 在 Babelfish 能跑，真 SQL Server 卻拒絕。在 Babelfish 測過，不代表將來回到 SQL Server 也合法。

---

## 以下是實測細節

### 1. 測試環境與三方對照來源

| 一方 | 內容 |
|---|---|
| PostgreSQL 基準 | 和 Babelfish 同一個叢集的 PostgreSQL **18.4**（不是 PostgreSQL 19），port 5433 |
| Babelfish | Babelfish for PostgreSQL **6.1.0**（PostgreSQL 18.4），Rocky Linux release 10.3 (Red Quartz)，**aarch64（ARM64）**，Apple Silicon 上的虛擬機；建置當天核心 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64）；TDS 1433；用戶端 usql 0.21.6 |
| 真 SQL Server | Microsoft SQL Server 2025 (RTM-CU11-GDR) **17.0.5075.4** (X64)，Developer Edition，Linux 容器，Ubuntu 24.04.5 LTS，**x86_64**；相容性層級 170；定序 SQL_Latin1_General_CP1_CI_AS；用戶端 usql 0.21.6 |
| 資料 | 25 張表、371 列 Seed；整份驗證後列數不變 |

- Babelfish 在 **aarch64（ARM64）**，SQL Server 在 **x86_64**，兩邊架構不同，但只比功能與結果。
- 本篇**只做功能驗證，沒有做任何效能或空間量測**。
- 2026-12-16 另在 Babelfish 6.1.0 上做過複驗，下文標明「複驗」的地方就是這次的結果。

**兩種比對的口徑不同**：

- **對 PostgreSQL 18.4**：數字、日期、布林、JSON 先正規化再逐列比對。小數位數、JSON 排版這類差異，在這個比對裡不算差異。
- **對真 SQL Server 2025**：輸出逐字比對。小數位數、JSON 排版會被算成差異。

### 2. 對 PostgreSQL 18.4：3／94／3／0

| 判定 | 題數 | 題 |
|---|---|---|
| 相同（語句原樣可跑） | 3 | Q07、Q42、Q59 |
| 改寫成 T-SQL 後結果相同 | 94 | 其餘 |
| 改寫後仍有差異 | 3 | Q65、Q84、Q85 |
| 整題無法移植 | 0 | — |

附帶標記（不重複計入）：

- 含「Babelfish 不支援的原生寫法」的題有 14 題：Q3、Q8、Q14、Q17、Q19、Q23、Q42、Q64、Q72、Q75、Q77、Q78、Q89、Q98。
- 含「PostgreSQL 專屬子題」的題有 19 題（EXPLAIN、pg_trgm、tsvector、multirange、TABLESAMPLE、EXCLUDE 等）。

對 PostgreSQL 判定為有差異的 3 題：

- **Q65**：JSON_MODIFY 寫入 bit 會變成字串 "1"（PostgreSQL 是 true）；直接寫的數字 6 被寫成字串 "6"。另外 T-SQL 的 `JSON_MODIFY(..., NULL)` 是刪鍵，沒有 PostgreSQL `jsonb_set(..., NULL)` 讓整份文件變 NULL 的問題。
- **Q84**：PostgreSQL 拒絕對 timestamptz 建 EXTRACT 函式索引；Babelfish 接受「計算欄位＋索引」（YEAR(datetimeoffset)）。這是 Babelfish 比 PostgreSQL 寬鬆的差異。
- **Q85**：文字欄位比數字：PostgreSQL 回 42883（不做隱性轉型）；T-SQL 會把文字轉成 int，Babelfish 在執行期報轉型錯誤。錯誤碼與訊息不同。

這 3 題是「對 PostgreSQL」的差異。對真 SQL Server 時，Q84 的計算欄位索引和 SQL Server 相同。

### 3. 對真 SQL Server 2025：69／28／3

| 結果 | 題數 | 說明 |
|---|---|---|
| 相同 | 69 | 輸出逐字相同 |
| 有差異 | 28 | 見下表 |
| 在真 SQL Server 報錯 | 3 | Q33；Q84、Q87（只有 Babelfish 專屬的 showplan 指令） |

#### 3.1 28 題差異的分類

| 類型 | 題數 | 題 | 性質 |
|---|---|---|---|
| 數值相同，只有小數位數不同 | 10 | Q12、Q16、Q20、Q21、Q22、Q23、Q25、Q36、Q59、Q99 | 格式 |
| Babelfish 缺口：原生寫法在 SQL Server 可執行（額外嘗試的標籤） | 13 | Q3、Q8、Q14、Q17、Q19、Q23、Q64、Q72、Q75、Q77、Q78、Q89、Q98 | 缺口，但題目本身已用改寫版得到相同結果 |
| JSON 文字排版不同（鍵順序、空白），語意相同 | 4 | Q64、Q65、Q69、Q100 | 格式 |
| JSON 值的型別不同（JSON_MODIFY 數字、bit） | 1 | Q65 | 真正的行為差異 |
| IDENTITY 序號不同（本來就不比對 id） | 2 | Q72、Q80 | 不影響結果 |
| 沒有 ORDER BY，列順序不同，集合相同 | 1 | Q78 | 格式 |
| sys.partitions.rows：SQL Server 回 31，Babelfish 未 ANALYZE 時回 0 | 1 | Q89 | 目錄值 |
| 兩邊都報錯，錯誤號與訊息不同 | 3 | Q42、Q85、Q98 | 錯誤訊息 |

一題可能同時屬於幾類（Q23、Q64、Q65、Q72、Q78、Q89），所以各列相加大於 28。只算格式類（小數位數、JSON 排版、列順序，去掉重複）的題是 15 題；其餘多半是「題目本身結果相同，但腳本裡額外嘗試的原生寫法在 Babelfish 失敗」。

#### 3.2 格式差異的例子

Q12 條件聚合寫法：

~~~
Babelfish:   3C,7330.0000,2990.0000,...
SQL Server:  3C,7330.00,2990.00,...
~~~

Babelfish 這裡是 4 位小數，不是一律 8 位（第 3 篇已提）。

#### 3.3 兩邊都報錯，但錯誤號不同

| 題 | Babelfish | 真 SQL Server 2025 |
|---|---|---|
| Q85 | 33557097: invalid input syntax for type integer: "SKU-3C-001" | 245: Conversion failed when converting the nvarchar value 'SKU-3C-001' to data type int. |
| Q42 | EXCLUDE 語法錯誤 33557097 | 319 |
| Q84／Q87 showplan | 可執行 | 195: 'babelfish_showplan_all' is not a recognized SET option. |
| Q98 | 不支援 | 574：不能在使用者交易內 CREATE FULLTEXT CATALOG（交易外可建） |

#### 3.4 目錄值差異：Q89

~~~
Babelfish 已發布輸出：app_events,0 / order_items,51 / orders,30
SQL Server 2025：     app_events,31 / order_items,51 / orders,30
~~~

複驗時，新建的資料庫裡 Q89 得到 `order_items,0`，因為新建的庫還沒做過統計。所以 Babelfish 的 sys.partitions.rows 取決於表是否做過統計，不能當成 SQL Server 那樣的實際列數。

#### 3.5 真 SQL Server 證實和 Babelfish 一致的地方

- **Q05**（DISTINCT 計數 12 對 13）：真 SQL Server 和 Babelfish 完全相同。12 對 13 是不分大小寫定序對上 PostgreSQL 的 C 定序，不是 Babelfish 的缺陷。
- **Q24**（整數 AVG）：真 SQL Server 回 1，和 Babelfish 相同（PostgreSQL 回 1.5）。
- **Q84**：真 SQL Server 也接受對 YEAR(datetimeoffset) 建計算欄位索引。

### 4. 反向陷阱 Q33：Babelfish 接受，真 SQL Server 拒絕

原寫法（Babelfish 可執行）：

~~~sql
WITH r AS (SELECT MIN(event_id) AS n FROM events.app_events
           UNION ALL SELECT n + 1 FROM r WHERE n < (SELECT MAX(event_id) FROM events.app_events))
SELECT n AS missing_id FROM r
EXCEPT SELECT event_id FROM events.app_events
ORDER BY 1;
~~~

- Babelfish 輸出：missing_id = 17、24、29、30；複驗重跑仍相同。
- 真 SQL Server 2025：

~~~
### Q33-list-pg
error: sqlserver: 467: GROUP BY, HAVING, or aggregate functions are not allowed in the recursive part of a recursive common table expression 'r'.
~~~

改寫版：

~~~sql
WITH b AS (SELECT MIN(event_id) AS lo, MAX(event_id) AS hi FROM events.app_events),
r AS (SELECT lo AS n FROM b
      UNION ALL SELECT r.n + 1 FROM r CROSS JOIN b WHERE r.n < b.hi)
SELECT n AS missing_id FROM r
EXCEPT SELECT event_id FROM events.app_events
ORDER BY 1;
~~~

- 真 SQL Server 2025：17、24、29、30。
- Babelfish：2026-12-16 補驗通過，17、24、29、30，和 SQL Server 的輸出相同。課程頁的註記已更新為「Babelfish 6.1.0 已補驗，結果相同（2026-12-16）」。

意義：在 Babelfish 上測過能跑，不代表這段 SQL 在真 SQL Server 上合法。如果將來可能回到 SQL Server，就要在 SQL Server 上再驗一次。

### 5. Q65 與 Q85 的示範

#### 5.1 Q65 JSON_MODIFY

直接寫數字：

~~~sql
SELECT JSON_MODIFY(JSON_MODIFY(JSON_MODIFY(payload, '$.pay.installments', 6), '$.pay.bank', 'CTBC'), '$.tags', NULL) AS new_doc
FROM events.app_events WHERE event_id = 4;
~~~

~~~
Babelfish:   {"pay": {"bank": "CTBC", "method": "credit_card", "installments": "6"}, "txn": "T-0001", "amount": 3980}
SQL Server:  {"txn":"T-0001","amount":3980,"pay":{"method":"credit_card","installments":6,"bank":"CTBC"}}
~~~

- 改寫：用 `CAST(6 AS int)`，Babelfish 寫成數字 6。
- bit：`JSON_MODIFY(..., '$.reviewed', CAST(1 AS bit))` 之後取 JSON_VALUE，Babelfish 輸出 1，SQL Server 輸出 true。bit 沒有找到改寫。

#### 5.2 Q85 隱性轉換

~~~sql
select 1 as r from shop.products where sku = 1001
~~~

~~~
Babelfish:   error: sqlserver: 33557097: invalid input syntax for type integer: "SKU-3C-001"
SQL Server:  error: sqlserver: 245: Conversion failed when converting the nvarchar value 'SKU-3C-001' to data type int.
~~~

兩邊都報錯，行為一致；不同的是錯誤號。真 SQL Server 證實轉換錯誤的錯誤號是 245。應用程式如果依錯誤號 245 判斷，在 Babelfish 上會抓不到。

### 6. @@VERSION 寫 12.0，不代表語法能力

- Babelfish 的 @@VERSION：`Babelfish for PostgreSQL with SQL Server Compatibility - 12.0.2000.8`。複驗時仍是同樣的字串。
- SERVERPROPERTY 的 ProductVersion 也是 12.0.2000.8。
- 真 SQL Server 在相容性層級 120 重跑：OPENJSON（Q63、Q66、Q67、Q69、Q70、Q97）與 STRING_SPLIT（Q68、Q86）需要 130 以上；GENERATE_SERIES（Q19）需要 160 以上。
- Babelfish 雖然回報 12.0，卻接受 OPENJSON、STRING_SPLIT。

結論：不要用 @@VERSION 判斷 Babelfish 支援哪些語法，要用功能測試。

### 7. 缺口與繞法：常見的 8 項

以下 8 項是依「真 SQL Server 對照中，原生寫法失敗的額外嘗試」和「影響題數」挑出的，不是使用頻率的統計。繞法都是一百題實際用過的寫法。

| # | 缺口 | 受影響題 | 繞法 | SQL Server |
|---|---|---|---|---|
| 1 | MERGE 完全不支援 | Q71、Q77 | 同一交易內 UPDATE + INSERT ... WHERE NOT EXISTS + UPDATE | 可執行 |
| 2 | IS [NOT] DISTINCT FROM 語法錯誤 | Q08、Q88、Q91 | `(a <> b OR (a IS NULL AND b IS NOT NULL) OR (a IS NOT NULL AND b IS NULL))`；Q08 用 EXCEPT | 可用 |
| 3 | GROUPING_ID 不支援 | Q14 | `GROUPING(a)*2 + GROUPING(b)` | 可用 |
| 4 | decimal SUM／LAG 回 scale 8，後續除法可能溢位 | Q21、Q39、Q70 | 聚合結果 CAST 回 decimal(18,2) | 保持原 scale，不溢位 |
| 5 | JSON_MODIFY 把數字、bit 寫成字串 | Q65 | 數字用 CAST(6 AS int)；bit 無解 | 寫成數字、true |
| 6 | UPDATE ... FROM ... JOIN ... OUTPUT 失敗 | Q75 | 拿掉 OUTPUT，另用 SELECT 驗證 | 可用 |
| 7 | 可寫入 CTE 當 DELETE／UPDATE 目標 | Q73、Q78 | 暫存表 + DELETE ... OUTPUT ... INTO #t | 可用 |
| 8 | LAST_VALUE ... IGNORE NULLS 語法錯誤 | Q23 | MAX(CASE ...) OVER (ROWS UNBOUNDED PRECEDING) 的 fill-down | 可用（層級 170） |

#### 7.1 新缺口的數量：9 個

[課程頁](/courses/classic-sql-100/tsql-babelfish/)寫的是 **9 個新發現的相容缺口**。課程的缺口表共 21 列，其中 1 列是 usql 工具限制，不是 Babelfish 的缺口。重數後，標為「新」的純新項有 10 列；其中範圍型別與 EXCLUDE 是 T-SQL 本來就沒有的概念，扣掉之後是 **9 個**。另外有 3 列是「既有＋新」的混合項：原本已知的限制，這次又出現了新的情況。本系列沿用這個口徑。

### 8. 比對的限制

1. PostgreSQL 基準是 18.4，不是 19；Q23、Q65、Q86 在 PostgreSQL 側用了 18.4 的等價寫法。
2. 第 9 章的雙連線鎖定題只驗證到「語句可執行」，沒有驗證真正的雙連線鎖定行為。
3. 對 PostgreSQL 的「相同」經過正規化；對 SQL Server 是逐字比對。
4. 只做功能驗證，沒有做效能或空間量測。
5. 第 2 篇的 230 項體檢（連同追查探針共 298 項）沒有在真 SQL Server 上跑過。

### 9. 本篇結論

1. 對 PostgreSQL 18.4：3 題原樣相同、94 題改寫後相同、3 題仍有差異、0 題無法移植。
2. 對真 SQL Server 2025：69 題逐字相同、28 題有差異、3 題報錯；28 題裡多數是格式差異或額外嘗試的原生寫法失敗。
3. 讀三方對照時，要先確認比對口徑，再看差異的性質。
4. Q33 提醒我們：Babelfish 比 SQL Server 寬鬆的地方，要另外在 SQL Server 上驗證。

## 下一篇

第 6 篇談搬完之後：從 PostgreSQL 那一側看 Babelfish，加上搬遷檢查表。

## 系列導覽

- [第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)
- [第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改](/posts/babelfish-02-tsql-230-checkup/)
- [第 3 篇：不報錯才可怕：五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)
- [第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)
- **第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）**（本篇）
- [第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表](/posts/babelfish-06-pg-side-migration-checklist/)（系列完）
