---
title: "不改程式，資料庫換得成嗎？（二）：230 項 T-SQL 體檢"
slug: "babelfish-02-tsql-230-checkup"
date: 2026-12-16T11:16:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "Rocky Linux", "相容性", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "Babelfish 裝起來之後，SQL Server 的 T-SQL 到底有多少能直接用？這一篇把 20 個領域、230 項 T-SQL 功能一項一項拿去問 Babelfish 6.1.0：支援 153 項、部分支援 40 項、不支援 37 項。大部分查詢核心能直接用，真正要小心的是「能跑但結果有差」的部分支援。附逐領域結果、錯誤原文、已實測的改寫，以及 68 項追查探針。只做功能驗證，沒有做效能或空間量測。"
---

> **《Babelfish × SQL Server 搬遷》系列第 2 篇（共 6 篇）。** 系列首頁：[《Babelfish × SQL Server 搬遷》系列導覽](/posts/babelfish-series/)。
> 前一篇：[第 1 篇：在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)。
> 相關課程：[《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。

## 搬家之前，先做一次健康檢查

第 1 篇結束時，阿哲已經把 Babelfish 裝起來了。用 sqlcmd 連進去，建表、寫中文、跑預存程序都正常。他興沖沖地跟老闆報告：「裝好了，連得上！」

老闆回了一句：「連得上，不代表我們的程式跑得動。你怎麼知道哪些寫法能用？」

阿哲想了想，覺得這跟搬家前的健康檢查很像：不是看房子外觀，而是把水電、門窗一項一項打開、關上，記下哪裡沒問題、哪裡要修。於是他把系統裡常用的 T-SQL 整理成一張清單：暫存表、MERGE、視窗函式、交易、JSON、中文排序……一共 **20 個領域、230 項**，每一項都實際送到 Babelfish 跑一次，再看結果。

這一篇就是這次健康檢查的結果。

## 先看結論（白話版）

1. **230 項裡，153 項支援（66.5%）、40 項部分支援（17.4%）、37 項不支援（16.1%）。** 「支援」表示結果和 SQL Server 應有的結果一致；「部分支援」表示能跑，但有看得到的差異；「不支援」表示報錯或功能不存在。這是我們依實測結果做的分類，不是 SQL Server 官方的一致性測試。
2. **查詢的核心大多能直接用**：JOIN、APPLY、PIVOT／UNPIVOT、ROLLUP／CUBE、視窗排名、CTE、暫存表、預存程序、函式、觸發器、交易都過關。
3. **不支援的項目會直接報錯**，上線前測試就找得到。最痛的是 MERGE（6 種寫法全部不行）、CREATE OR ALTER PROCEDURE／FUNCTION／TRIGGER、可寫入 CTE、WAITFOR、TOP WITH TIES、部分 XML 功能、## 全域暫存表，以及 temporal table、columnstore、全文檢索等功能。
4. **真正容易漏掉的是「部分支援」**：查詢不會報錯，但結果的小數位數、錯誤號或行為和 SQL Server 不同。例如 DECIMAL 在 TDS 連線上回傳 8 位小數、MAXRECURSION 被忽略。
5. **很多不支援的寫法有改寫方式**，後半整理了實測過的替代寫法；沒有實測的，會明白標出來。

## 「支援」「部分支援」「不支援」怎麼分？

用一個生活化的比喻：

- **支援**：藥單上寫什麼，拿到的就是什麼。
- **部分支援**：藥拿到了，但包裝或劑量標示不一樣。不一定會出事，但要先知道。
- **不支援**：藥局直接說「沒有這種藥」。麻煩，但至少當場就知道。

對搬遷來說，第二種最危險。程式不會中斷，測試如果只看「有沒有報錯」，就會以為一切正常。這一類差異，第 3 篇會挑幾個深入談。

---

## 以下是實測細節

### 1. 測試環境與方法

| 項目 | 版本／內容 |
|---|---|
| 作業系統 | Rocky Linux release 10.3 (Red Quartz) |
| 架構 | **aarch64（ARM64）**，Apple Silicon 上的虛擬機 |
| 核心 | 建置當天 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64） |
| Babelfish | Babelfish for PostgreSQL **6.1.0**（引擎 tag `BABEL_6_1_0__PG_18_4`），從原始碼編譯 |
| PostgreSQL | **18.4** |
| 用戶端 | go-sqlcmd v1.11.0，經 TDS 1433 連線到 master；migration_mode = multi-db |
| 對照組 | Microsoft SQL Server 2025 **17.0.5075.4**，Developer Edition，Linux 容器，**x86_64**（見下方說明） |

- 每項功能送一次查詢，依回傳結果或錯誤訊息判定。每支測試只跑一次。
- 本篇**只做功能驗證，沒有做任何效能或空間量測**。
- **關於對照組**：做這份清單時，還沒有真 SQL Server 可以對照，所以下文寫「SQL Server 會……」時，指的是依文件或既有知識的**預期值**，這 230 項本身**沒有在真 SQL Server 2025 上重跑**。真 SQL Server 2025 的逐題對照是針對《經典 SQL 一百題》做的，見[課程頁](/courses/classic-sql-100/tsql-babelfish/)，第 5 篇會整理。
- 錯誤訊息裡的「Msg 33557097」是 Babelfish 對「沒有對應 SQL Server 錯誤號」的錯誤所用的代碼。

### 2. 總表：20 個領域、230 項

| 領域 | 項數 | 支援 | 部分支援 | 不支援 |
|---|---|---|---|---|
| 暫存表、表變數 | 14 | 11 | 0 | 3 |
| MERGE | 6 | 0 | 0 | 6 |
| 視窗函式 | 12 | 4 | 6 | 2 |
| CTE、遞迴 | 9 | 6 | 0 | 3 |
| PIVOT、UNPIVOT、ROLLUP | 6 | 6 | 0 | 0 |
| APPLY | 6 | 6 | 0 | 0 |
| 字串 | 16 | 11 | 2 | 3 |
| 日期 | 13 | 9 | 4 | 0 |
| 轉換、NULL 處理 | 13 | 9 | 3 | 1 |
| 交易 | 13 | 12 | 1 | 0 |
| 錯誤處理 | 12 | 8 | 2 | 2 |
| OUTPUT 子句 | 8 | 6 | 0 | 2 |
| 序列、IDENTITY | 11 | 7 | 3 | 1 |
| 物件（表、視圖、函式、觸發器、程序） | 14 | 12 | 2 | 0 |
| JSON | 13 | 9 | 2 | 2 |
| XML | 10 | 5 | 1 | 4 |
| 動態 SQL、流程控制 | 13 | 9 | 4 | 0 |
| 目錄檢視 | 13 | 10 | 3 | 0 |
| 定序、中文 | 15 | 5 | 5 | 5 |
| 其他 | 13 | 8 | 2 | 3 |
| **合計** | **230** | **153** | **40** | **37** |

另外有 68 項追查探針，是為了釐清上面的失敗而補做的，和前面的測試有重疊，所以不算進 230 項，列在文末附錄。兩者合計 298 項（支援 187、部分 46、不支援 65）。

### 3. 逐領域結果

#### 3.1 暫存表、表變數（11／0／3）

- **能直接用**：#temp 建立、插入、查詢，SELECT INTO #temp，表變數基本用法，表變數違反唯一鍵報 2627，OBJECT_ID(tempdb..#t1)，DROP TABLE IF EXISTS，暫存表在 EXEC／sp_executesql 內可見，程序內建立的暫存表在程序結束後消失，使用者自訂資料表型別與 TVP，暫存表的 ALTER、索引、UPDATE、DELETE、TRUNCATE。
- **不支援**：
  - ## 全域暫存表：`'GLOBAL TEMPORARY TABLE' is not currently supported in Babelfish`
  - 表變數內嵌索引：`'INLINE INDEX' is not currently supported in Babelfish`
  - CREATE OR ALTER PROCEDURE：`syntax error at or near "PROCEDURE"`
- **改寫**：傳統的 ALTER PROCEDURE 可用（實測）。## 全域暫存表的替代寫法沒有實測。

#### 3.2 MERGE（0／0／6）

六種寫法全部不支援：基本 MERGE、NOT MATCHED BY SOURCE 加 OUTPUT $action、條件式 WHEN MATCHED AND、CTE 來源、OUTPUT INTO 表變數、來源有重複列。

~~~sql
MERGE dbo.s2_tgt AS t USING dbo.s2_src AS s ON t.id = s.id
WHEN MATCHED THEN UPDATE SET t.name = s.name, t.qty = s.qty
WHEN NOT MATCHED BY TARGET THEN INSERT (id,name,qty) VALUES (s.id,s.name,s.qty);
~~~

~~~
Msg 33557097, Level 16, State 1, Server BABELFISH, Line 1
'MERGE' is not currently supported in Babelfish
~~~

- **改寫**：《經典 SQL 一百題》Q71 在 Babelfish 上實際用過的寫法：同一個交易內先 `UPDATE ... FROM ... JOIN`（只改有變的列），再 `INSERT ... SELECT ... WHERE NOT EXISTS`，用 @@ROWCOUNT 記錄筆數。Q77 的 NOT MATCHED BY SOURCE 也改成多步寫法。
- 兩個連線同時做同樣 upsert 的並發行為沒有測。

#### 3.3 視窗函式（4／6／2）

- **能直接用**：ROW_NUMBER／RANK／DENSE_RANK、NTILE、PERCENT_RANK／CUME_DIST、ORDER BY 內用視窗函式、用 ROW_NUMBER 取每組第一筆。
- **部分支援**：LAG／LEAD、累計 SUM、移動平均、ROWS／RANGE 框架、FIRST_VALUE／LAST_VALUE，**數值正確，但 DECIMAL(10,2) 經 TDS 回傳時變成 8 位小數**：

~~~
N|2026-01-01|10.00|10.00000000
N|2026-01-02|20.00|30.00000000
N|2026-01-03|20.00|50.00000000
N|2026-01-04|5.00|55.00000000
~~~

  移動平均出現 `16.66666666`。追查發現目錄層記錄的 scale 是 2，TDS 結果的中繼資料 scale 是 8。
- **不支援**：
  - 視窗內的 PERCENTILE_CONT：`OVER is not supported for ordered-set aggregate percentile_cont`
  - 具名 WINDOW 子句：`syntax error near ',' at line 1 and character position 9`
- **改寫**：一百題 Q17 用 `SELECT DISTINCT PERCENTILE_CONT(...) OVER (PARTITION BY ...)` 或手算；Q21、Q37 在每個視窗內重複寫完整定義。小數位數可以先 `CAST(... AS decimal(18,2))` 再運算（第 3 篇詳談）。

#### 3.4 CTE、遞迴（6／0／3）

- **能直接用**：簡單 CTE、互相參照的多個 CTE、遞迴 CTE 階層（含層級與路徑）、遞迴產生數字、前面有分號的 CTE、有 WHERE 限制的遞迴。
- **不支援**：
  - MAXRECURSION 不生效，而且**不會報錯**：

~~~sql
WITH n AS (SELECT 1 AS i UNION ALL SELECT i+1 FROM n WHERE i < 500) SELECT COUNT(*) FROM n OPTION (MAXRECURSION 5);
~~~

~~~
500
~~~

    另一次追查用深度 50、MAXRECURSION 5，仍然回 50。SQL Server 在超過上限時會報錯 530，這是預期值，沒有在真 SQL Server 上重跑。
  - 可寫入 CTE 當 UPDATE／DELETE 目標：`relation "c" does not exist`
- **改寫**：
  - MAXRECURSION：在遞迴部分自己加深度條件。
  - 可寫入 CTE：改成 `UPDATE ... FROM` 並 JOIN CTE（實測成功）：

~~~sql
WITH c AS (SELECT id FROM dbo.s2_emp WHERE id = 5) UPDATE e SET name = N'Dev2-upd' FROM dbo.s2_emp e JOIN c ON c.id = e.id;
~~~

#### 3.5 PIVOT、UNPIVOT、ROLLUP（6／0／0）

靜態 PIVOT、PIVOT 搭配 COUNT、UNPIVOT、用 sp_executesql＋QUOTENAME＋STRING_AGG 做動態 PIVOT、條件聚合、GROUPING SETS／ROLLUP／CUBE，全部通過。

#### 3.6 APPLY（6／0／0）

CROSS APPLY 相關子查詢 TOP 2、OUTER APPLY 保留沒有訂單的客戶、CROSS APPLY 內嵌 TVF、CROSS APPLY (VALUES ...)、CROSS APPLY STRING_SPLIT、OUTER APPLY 多陳述式 TVF，全部通過。

#### 3.7 字串（11／2／3）

- **能直接用**：STRING_AGG ... WITHIN GROUP、STRING_AGG 略過 NULL、STRING_SPLIT、CONCAT_WS／CONCAT、不含中文的 FORMAT 日期、傳統字串函式、TRIM／TRANSLATE／QUOTENAME、中文的 LEN 與 DATALENGTH、ASCII／UNICODE／NCHAR、LIKE、NVARCHAR(MAX) 串接。
- **部分支援**：
  - FORMAT 百分比格式多一個空白：`1,234,567.89|25.6 %|00042|$1,234.50|FF`（SQL Server 預期 `25.6%`，未對照）。
  - 非 N 字串字面值含中文：`SELECT 'abc中文' AS v;` 回 `abc??`。
- **不支援**：
  - STRING_SPLIT 第 3 個參數 enable_ordinal：`function string_split has too many arguments specified.`
  - SOUNDEX／DIFFERENCE／COMPRESS：`function soundex(unknown) does not exist`
  - FORMAT 樣式含中文：

~~~sql
SELECT FORMAT(CAST('2026-12-15' AS DATE), N'yyyy年M月d日') AS c;
~~~

~~~
PLP length 72620588702661290 exceeds the maximum LOB size of 2147483647 bytes
~~~

- **改寫**：中文字面值一律寫 `N'...'`。FORMAT 含中文的替代寫法沒有取得結果。

#### 3.8 日期（9／4／0）

- **能直接用**：DATEADD／DATEDIFF、DATEDIFF_BIG、EOMONTH、DATEFROMPARTS 系列、CONVERT 各種 style、SYSDATETIME 等、AT TIME ZONE／SWITCHOFFSET／TODATETIMEOFFSET、日期加減。
- **部分支援**：
  - YEAR()／MONTH()／DAY() 遇到沒有型別的字串字面值：`could not determine polymorphic type because input has type unknown`。DATEPART／DATENAME 對同樣的字面值可以。
  - GENERATE_SERIES 取 `value` 欄：`column "value" does not exist`；DATETRUNC、DATE_BUCKET 可以。
  - SET DATEFORMAT dmy 無效：`date/time field value out of range: "15/12/2026"`
  - datetime2(7)／time(7) 只有 6 位小數；TIME '23:59:59.9999999' 進位成 00:00:00。
- **改寫**：YEAR() 先轉型，例如 `YEAR(CAST('2026-12-15' AS DATE))`；GENERATE_SERIES 改用 `SELECT * FROM GENERATE_SERIES(1,3)`（實測可用）。

#### 3.9 轉換、NULL 處理（9／3／1）

- **能直接用**：TRY_CAST、ISNULL／COALESCE／NULLIF／IIF／CHOOSE、型別優先序與隱性轉換、ISNUMERIC／ISDATE、CASE、MONEY／DECIMAL／FLOAT、BIGINT 溢位報 8115、UNIQUEIDENTIFIER／VARBINARY、SQL_VARIANT、GREATEST／LEAST。
- **部分支援**：
  - `TRY_CONVERT(INT,'0x10')` 回 16（SQL Server 預期 NULL，未對照）。
  - 轉換錯誤會報，但訊息是 PostgreSQL 的文字、代碼 33557097，不是 245／241：`invalid input syntax for type integer: "abc"`。TINYINT 溢位對應成 220。
  - ISNULL 不會截成第一個引數的型別：`abcdef|abcdef`（SQL Server 預期 'abc'，未對照）。
- **不支援**：PARSE ... USING：`syntax error near 'USING'`。替代寫法沒有實測。

#### 3.10 交易（12／1／0）

- **能直接用**：BEGIN TRAN／ROLLBACK／COMMIT、巢狀 @@TRANCOUNT、具名交易、SAVE TRAN、XACT_ABORT ON／OFF、TRY/CATCH 搭配 XACT_STATE、程序內交易計數不符報 266、沒有 BEGIN 就 COMMIT 報 3902、NOLOCK／UPDLOCK／ROWLOCK／HOLDLOCK、IMPLICIT_TRANSACTIONS、交易內 DDL 可回滾。
- **部分支援**：SERIALIZABLE 預設被拒：

~~~
Isolation level 'SERIALIZABLE' is not currently supported in Babelfish. Set 'babelfishpg_tsql.isolation_level_serializable' config option to 'pg_isolation' to get PG serializable isolation level.
~~~

  REPEATABLE READ 同樣被拒；READ UNCOMMITTED、SNAPSHOT 可用。改成 pg_isolation 之後的行為沒有測。

#### 3.11 錯誤處理（8／2／2）

- **能直接用**：TRY/CATCH 內的 THROW 搭配 ERROR_*、未捕捉的 THROW 回 50002、RAISERROR、CATCH 內重拋、ERROR_PROCEDURE／ERROR_LINE、@@ERROR、THROW 變數參數與 FORMATMESSAGE。
- **部分支援**：
  - 常見錯誤號 515、2627、547、8152 有對應；找不到物件或欄位沒有對應成 208／207，而是 33557097：`relation "dbo.nonexistent_tbl" does not exist`。
  - CATCH 能抓到 515、547。
- **不支援**：
  - sp_addmessage：`'sp_addmessage' is not currently supported in Babelfish`
  - sp_executesql 內的轉換錯誤沒有被 TRY/CATCH 抓到：`invalid input syntax for type integer: "z"`
- **改寫**：轉換錯誤先用 TRY_CAST／TRY_CONVERT 檢查。依賴 ERROR_NUMBER() = 245／208／207 的分支要改判斷方式（第 3 篇詳談）。

#### 3.12 OUTPUT 子句（6／0／2）

- **能直接用**：INSERT ... OUTPUT、DELETE ... OUTPUT、OUTPUT INTO 表變數、OUTPUT 搭配運算式、INSERT ... SELECT 搭配 OUTPUT 與 SCOPE_IDENTITY、DELETE TOP (n) 搭配 OUTPUT。
- **不支援**：UPDATE 的 SET 引用自己的欄位，同時用 OUTPUT 取 deleted／inserted 時：`column reference "n" is ambiguous`；OUTPUT INTO 永久表也有同樣情況。
- **改寫**：只改一個欄位、不自引用時可用；帶表別名可用（實測）：

~~~sql
UPDATE o SET o.n = o.n + 1 OUTPUT inserted.id, deleted.n AS old_n, inserted.n AS new_n FROM dbo.s2_o o WHERE o.id = 3;
~~~

  回 `3|4|31`。別名寫法是否對所有自引用 SET 都有效，只測了這一種。

#### 3.13 序列、IDENTITY（7／3／1）

- **能直接用**：IDENTITY 與 SCOPE_IDENTITY／@@IDENTITY／IDENT_CURRENT、SET IDENTITY_INSERT、DBCC CHECKIDENT、回滾後序號有間隙、CREATE SEQUENCE＋NEXT VALUE FOR、序列當欄位預設值、NEWSEQUENTIALID／NEWID。
- **部分支援**：
  - 序列用完：`nextval: reached maximum value of sequence "s2_seq2" (2)`，代碼 33557097，不是 11728。
  - ALTER SEQUENCE RESTART 可用，但 sys.sequences 回 0 列。序列其實存在，sys.objects 以 SO 列出。
  - SELECT INTO 內的 IDENTITY() 函式：`To use IDENTITY(), set 'babelfishpg_tsql.escape_hatch_identity_function' to 'ignore'`
- **不支援**：NEXT VALUE FOR ... OVER (ORDER BY)：`syntax error near 'OVER'`
- **改寫**：盤點序列改查 `sys.objects WHERE type = 'SO'`（實測）。

#### 3.14 物件：表、視圖、函式、觸發器、程序（12／2／0）

- **能直接用**：CHECK 違反報 547、SCHEMABINDING／CHECK OPTION 視圖、純量 UDF、內嵌與多陳述式 TVF、AFTER 觸發器使用 inserted／deleted、觸發器內 UPDATE()／ROLLBACK、視圖上的 INSTEAD OF 觸發器、程序的 OUTPUT 參數、RETURN、預設參數、具名參數、串聯刪除、filtered／INCLUDE／unique 索引、計算欄位 PERSISTED、ALTER TABLE、sp_rename、同義詞、schema、自訂型別。
- **部分支援**：計算欄位、聚合視圖的值正確，但小數經 TDS 回傳時是 8 位：`1|1|2|5.50|11.00000000`。
- 追查：只有 **CREATE OR ALTER VIEW** 確認可用；CREATE OR ALTER PROCEDURE／FUNCTION／TRIGGER 都失敗。

#### 3.15 JSON（9／2／2）

- **能直接用**：FOR JSON PATH／AUTO、ROOT、INCLUDE_NULL_VALUES、巢狀、OPENJSON 與 OPENJSON WITH、中文 JSON 來回轉換、INSERT ... SELECT FROM OPENJSON。
- 注意：FOR JSON 的輸出在分隔符後有空白：`[{"id": 1, "name": "ann", "n": 1.5}, {"id": 2, "name": "bob"}]`。若程式直接比對 JSON 字串會受影響。
- **部分支援**：
  - JSON_VALUE 對 JSON null 回字串 `null`（SQL Server 預期 NULL，未對照）。
  - JSON_MODIFY 把數字寫成字串：`{"a": 1, "b": "2"}|{"a": "5"}|{"a": 1}`
- **不支援**：JSON_OBJECT／JSON_ARRAY：`syntax error near ''k'''`；JSON_PATH_EXISTS：`function json_path_exists(nvarchar, unknown) does not exist`
- **改寫**：一百題 Q64、Q100 改用 FOR JSON PATH；Q65 用 `CAST(6 AS int)` 可把數字寫成數字。

#### 3.16 XML（5／1／4）

- **能直接用**：FOR XML PATH 串字串、FOR XML PATH 加元素名與 ROOT、FOR XML RAW、FOR XML PATH, TYPE 與 .value()、OPENXML／sp_xml_preparedocument。
- **部分支援**：格式錯誤的 XML `'<a>1<a>'` 被 CAST 成 XML 接受（SQL Server 預期會拒絕，未對照）。
- **不支援**：FOR XML AUTO、FOR XML EXPLICIT、xml .query()、xml .nodes()，訊息都是 `'…' is not currently supported in Babelfish`。替代寫法沒有實測。

#### 3.17 動態 SQL、流程控制（9／4／0）

- **能直接用**：sp_executesql 參數與 OUTPUT 參數、EXEC(字串)、QUOTENAME、INSERT ... EXEC、動態 DDL、游標迴圈、多結果集與 RETURN 狀態。
- **部分支援**：
  - 動態 SQL 看不到外層變數，會報錯，但訊息是 `column "@outer" does not exist`，不是 137。
  - sp_executesql 字串內的 GO 被接受，兩個批次都執行（SQL Server 預期是語法錯誤，未對照）。
  - WAITFOR 不支援，而且會讓整個批次在編譯期失敗：`'WAITFOR' is not currently supported in Babelfish`
  - sp_tables、sp_columns 可用，sp_help 不支援：`'sp_help' is not currently supported in Babelfish`
- **改寫**：sp_help 可改查 sys.columns／INFORMATION_SCHEMA（建議，未逐欄比對）。WAITFOR 的替代寫法沒有實測。

#### 3.18 目錄檢視（10／3／0）

- **能直接用**：sys.tables／sys.schemas、INFORMATION_SCHEMA、OBJECT_ID／OBJECT_DEFINITION、COLUMNPROPERTY、sys.databases／SERVERPROPERTY、sys.dm_exec_sessions、舊式 sys.sysobjects、權限函式、sys.partitions 列數、CREATE DATABASE／USE／跨資料庫查詢。
- **部分支援**：
  - 計算欄位在 sys.columns 報成 numeric precision 38、scale 38。
  - TVF 在 sys.objects 被標成 FN／SQL_SCALAR_FUNCTION。
  - 主鍵在 sys.indexes 顯示 NONCLUSTERED，另有一列 HEAP：

~~~
NULL|HEAP|0|0
ix_s2_u|NONCLUSTERED|1|0
s2_ordl_pkey|NONCLUSTERED|1|1
~~~

#### 3.19 定序、中文（5／5／5）

- **能直接用**：NVARCHAR 中文來回、預設定序排序（依碼位）、不分大小寫比較、中文 LIKE／CHARINDEX、中文 GROUP BY／DISTINCT。
- **部分支援**：伺服器定序回 `sql_latin1_general_cp1_ci_as`，資料庫定序 `bbf_unicode_cp1_ci_as`；Chinese_PRC_CI_AS 是拼音序，但拉丁字母排在中文之後；`UPPER('straße')` 回 `STRASSE`；`LEN(N'😀')` 回 1；fn_helpcollations 回報的中文定序數是 0（和實際可用的 chinese_prc 定序不一致，沒有追查）。
- **不支援**：Stroke、Bopomofo、Chinese_Taiwan 定序：`collation "chinese_taiwan_stroke_ci_as" for encoding "UTF8" does not exist`；CREATE DATABASE 指定該定序也失敗。
- 中文排序的細節與替代方案留給第 4 篇。

#### 3.20 其他（8／2／3）

- **能直接用**：EXCEPT／INTERSECT／UNION、UPDATE／DELETE ... FROM JOIN、VALUES 建構子、SELECT INTO、SET 選項、@@ROWCOUNT、各種 JOIN、查詢提示 RECOMPILE／MAXDOP／FAST、TRUNCATE、DROP IF EXISTS、NOCHECK、DISABLE TRIGGER。
- **部分支援**：TOP WITH TIES 不支援（`Target list missing from TOP clause`），但 TOP PERCENT、OFFSET／FETCH 可以；BINARY_CHECKSUM 不存在（`function binary_checksum(unknown) does not exist`），CHECKSUM、HASHBYTES 可以。這兩項雖然本身會失敗，但同一類的其他寫法可以用，所以歸在「部分支援」。
- **不支援**：
  - BULK INSERT 的 FIELDTERMINATOR：`invalid insert bulk option FIELDTERMINATOR`
  - temporal table：`'PERIOD FOR SYSTEM_TIME' is not currently supported in Babelfish`；columnstore：`'COLUMNSTORE' is not currently supported in Babelfish`
  - 全文檢索 CONTAINS：`syntax error near 'CONTAINS'`；連結伺服器：`foreign-data wrapper "tds_fdw" does not exist`
  - CLR、Service Broker 只做了存在性檢查，沒有各自的錯誤原文。
- **改寫**：TOP WITH TIES 用 RANK() OVER 取代（實測，輸出 `4|9`、`5|9`）。

### 4. 常見不支援項目與改寫

| 項目 | 錯誤原文（節錄） | 實測過的改寫 |
|---|---|---|
| MERGE | 'MERGE' is not currently supported | 一百題 Q71：同交易 UPDATE ... FROM JOIN ＋ INSERT ... WHERE NOT EXISTS |
| 可寫入 CTE | relation "c" does not exist | UPDATE ... FROM t JOIN c |
| CREATE OR ALTER PROCEDURE | syntax error at or near "PROCEDURE" | ALTER PROCEDURE；只有 CREATE OR ALTER VIEW 可用 |
| TOP WITH TIES | Target list missing from TOP clause | RANK() OVER |
| 視窗 PERCENTILE_CONT | OVER is not supported for ordered-set aggregate | 一百題 Q17：SELECT DISTINCT ... OVER (PARTITION BY) 或手算 |
| 具名 WINDOW | syntax error near ',' | 一百題 Q21：視窗內重複寫完整定義 |
| GENERATE_SERIES 的 value 欄 | column "value" does not exist | SELECT * |
| JSON_OBJECT／JSON_ARRAY | syntax error near ''k'' | 一百題 Q64：FOR JSON PATH |
| UPDATE ... OUTPUT 欄名模糊 | column reference "n" is ambiguous | 表別名 |
| sys.sequences 回 0 列 | （無錯誤） | sys.objects WHERE type = 'SO' |
| YEAR(字串字面值) | could not determine polymorphic type | 先 CAST 成 date |
| ## 全域暫存表 | 'GLOBAL TEMPORARY TABLE' is not currently supported | 沒有實測替代寫法 |
| WAITFOR | 'WAITFOR' is not currently supported | 沒有實測替代寫法 |
| FOR XML AUTO／EXPLICIT、.query()、.nodes() | '…' is not currently supported | 沒有實測替代寫法 |
| FORMAT 樣式含中文 | PLP length … exceeds the maximum LOB size | 沒有取得替代寫法的結果 |
| Chinese_Taiwan 定序 | collation … does not exist | 見第 4 篇 |

### 5. 和「9 個新發現的相容缺口」的關係

[《經典 SQL 一百題》第三版](/courses/classic-sql-100/tsql-babelfish/)整理了 **9 個新發現的相容缺口**。那是從 100 道真實題目裡遇到的缺口，依「事前功能檢核表沒有列出」來算。本篇的 230 項是另一種算法：把 T-SQL 功能逐項分類成支援、部分支援、不支援。兩者回答的問題不同，數字不能直接相比。

### 6. 本篇結論

1. 230 項 T-SQL 功能中，153 項支援、40 項部分支援、37 項不支援。
2. 查詢核心大多能直接用；不支援的項目會報錯，容易在測試時發現。
3. 「部分支援」不會報錯，是搬遷時最需要逐項確認的一類。
4. 這份清單的「SQL Server 會如何」是預期值；真 SQL Server 2025 的對照在一百題的範圍內做過。

## 下一篇

第 3 篇談「不報錯才可怕」：幾個查詢照跑、結果卻和 SQL Server 不同的地方。

## 附錄　追查探針 68 項

這些是為了釐清 230 項中的失敗而補做的探針，和前面有重疊。合計 68 項：支援 34、部分支援 6、不支援 28。

| 判定 | 探針 |
|---|---|
| 支援 | DATEPART／DATENAME 對有型別的日期與字串字面值；READ UNCOMMITTED、SNAPSHOT 隔離；TRY/CATCH 抓 sp_executesql 內除以零；UPDATE OUTPUT 無自引用、自引用但只取 inserted、帶表別名；GENERATE_SERIES 的 SELECT *；WHILE／BREAK／CONTINUE／IF；GOTO；TOP 40 PERCENT；OFFSET FETCH；CHECKSUM＋HASHBYTES；MAXRECURSION 0（有 WHERE 限制）；CREATE OR ALTER VIEW；STRING_SPLIT 保留空元素；CONCAT／＋ 遇到 NULL；DROP DATABASE；COLLATE SQL_Latin1_General_CP1_CI_AS；TRY/CATCH 抓溢位、515、547；UPDATE OUTPUT 只改 v；OUTPUT INTO 永久表且 SET n = n + 1；ALTER PROCEDURE；以 RANK() 取代 TOP WITH TIES；巢狀程序 TRY/CATCH＋THROW 重拋保留錯誤號；sys.objects 以 SO 列出序列；DATEPART(iso_week／dayofyear, 字串字面值)；YEAR(有型別的 date)；UPDATE ... FROM 並 JOIN CTE |
| 部分支援 | 找不到表的錯誤訊息不同；抓不到的錯誤之後同批次下一句沒有執行；Chinese_PRC_CS_AS 可用但拉丁字母排在中文之後；TVF 在 sys.objects 的型別；視窗 SUM／LAG 的 TDS scale 8；一般 SUM(DECIMAL(10,2)) |
| 不支援 | REPEATABLE READ、SERIALIZABLE 隔離；TRY/CATCH 抓轉換錯誤（直接、sp_executesql 內、資料表欄位）；sys.sequences；GENERATE_SERIES 取 g.value；WAITFOR DELAY、程序內 WAITFOR；TOP WITH TIES；BINARY_CHECKSUM；SOUNDEX、DIFFERENCE、COMPRESS；Chinese_PRC_90_CI_AS、Chinese_Taiwan_Stroke_90_CI_AS、Latin1_General_100_CI_AS、Chinese_Traditional_Stroke_Order_100_CI_AS；MAXRECURSION 被忽略；UPDATE OUTPUT 自引用 SET、OUTPUT INTO 永久表 SET v = UPPER(v)；CREATE OR ALTER PROC／FUNCTION／TRIGGER；CTE 直接當 UPDATE 目標；YEAR／MONTH／DAY(字串字面值) |

## 系列導覽

- [第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)
- **第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改**（本篇）
- [第 3 篇：不報錯才可怕：五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)
- [第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)
- [第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）](/posts/babelfish-05-classic-sql-100-three-way/)
- [第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表](/posts/babelfish-06-pg-side-migration-checklist/)（系列完）
