---
title: "不改程式，資料庫換得成嗎？（六）：搬完之後——從 PG 那一側看 Babelfish"
slug: "babelfish-06-pg-side-migration-checklist"
date: 2026-12-16T14:30:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "Rocky Linux", "usql", "搬遷檢查表", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "系列最後一篇，換到 PostgreSQL 那一側看 Babelfish：T-SQL 的資料庫在 PostgreSQL 裡是 schema（例如 master_dbo），T-SQL 的程序、函式、觸發器都是 pltsql 函式，T-SQL 的 decimal 顯示為 sys.\"decimal\"。PostgreSQL 端可以讀 T-SQL 建的表；PostgreSQL 端建的表可以被 T-SQL 讀，但不會出現在 sys.tables；PostgreSQL 端寫入 T-SQL 建的表則未驗證。另整理 usql 同時連 PostgreSQL 與 TDS 的用法，以及一份搬遷決策檢查表：先盤點、找靜默差異、環境與工具、驗收流程。只做功能驗證，沒有做效能或空間量測。"
---

> **《Babelfish × SQL Server 搬遷》系列第 6 篇（共 6 篇，最後一篇）。** 系列首頁：[《Babelfish × SQL Server 搬遷》系列導覽](/posts/babelfish-series/)。
> 前一篇：[第 5 篇：一百題搬到 T-SQL——三方對照](/posts/babelfish-05-classic-sql-100-three-way/)。
> 相關課程：[《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。

## 搬過去之後，另一扇門後面是什麼？

前面五篇，阿哲一直站在 SQL Server 那一扇門前：用 sqlcmd 連 1433 埠，看 T-SQL 能不能跑、結果一不一樣。系統大致搬過去之後，做資料分析的同事來問他：「我們平常是用 PostgreSQL 的工具寫報表。這台資料庫，我們能不能直接從 PostgreSQL 那一側進去看？」

第 1 篇提過，Babelfish 裝好之後有兩個入口：TDS 的 1433 埠，和 PostgreSQL 的 5433 埠。阿哲這次從 5433 埠用 psql 連進去，想看看 T-SQL 建的資料庫、資料表、預存程序，在 PostgreSQL 眼中長什麼樣子。

這一篇是系列的最後一篇，會回答三件事：

- T-SQL 的物件在 PostgreSQL 裡長什麼樣？
- 同一份資料，能不能讓 T-SQL 應用和 PostgreSQL 原生應用一起用？
- 如果要決定搬不搬，應該逐項檢查哪些地方？

## 先看結論（白話版）

1. **T-SQL 的資料庫，在 PostgreSQL 裡是 schema。** 在 multi-db 模式下，master、msdb、tempdb 各自對應「資料庫_schema」形式的 schema，例如 `master_dbo`。
2. **T-SQL 的程序、函式、觸發器，在 PostgreSQL 裡都是 pltsql 函式**；T-SQL 的視圖存成一般的 PostgreSQL 視圖。T-SQL 的 decimal(10,2) 欄位，在 PostgreSQL 顯示為 `sys."decimal"(10,2)`。
3. **PostgreSQL 端可以讀 T-SQL 建的表**；反方向也有一部分證據：PostgreSQL 端建的表可以被 T-SQL 讀，但不會出現在 `sys.tables`。**PostgreSQL 端寫入 T-SQL 建的表，沒有測過**，所以不能說兩邊都能自由讀寫。
4. **usql 一個工具就能連 PostgreSQL 和 TDS 兩種入口**，也能把一邊查詢的結果複製到另一邊的資料表。
5. **要不要搬，應該用檢查表逐項確認**：先盤點不支援的寫法，再用資料找出不報錯的差異，接著確認環境與工具，最後照驗收流程比對。

---

## 以下是實測細節

### 1. 測試環境

| 項目 | 版本／內容 |
|---|---|
| 作業系統 | Rocky Linux release 10.3 (Red Quartz) |
| 架構 | **aarch64（ARM64）**，Apple Silicon 上的虛擬機 |
| 核心 | 建置當天 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64） |
| Babelfish | Babelfish for PostgreSQL **6.1.0**（PostgreSQL **18.4**），從原始碼編譯；migration_mode = multi-db |
| PostgreSQL 端 | psql 經 5433 連線 |
| T-SQL 端 | TDS 1433；go-sqlcmd v1.11.0、usql 0.21.6 |
| 對照組 | Microsoft SQL Server 2025 **17.0.5075.4**，Developer Edition，Linux 容器，**x86_64**（見系列首頁） |

- 本篇**只做功能驗證，沒有做任何效能或空間量測**。

### 2. T-SQL 的物件在 PostgreSQL 裡長什麼樣

#### 2.1 資料庫＝schema

從 PostgreSQL 端列出 schema（排除 pg_* 與 information_schema）：

~~~
 master_dbo
 master_guest
 master_s2sch
 msdb_dbo
 msdb_guest
 public
 sys
 tempdb_dbo
 tempdb_guest
~~~

在 multi-db 模式下，T-SQL 的資料庫 master、msdb、tempdb 各自對應 PostgreSQL 的 schema，名稱是「資料庫_schema」，例如 `master_dbo`。第 4 篇的台灣排序測試庫也一樣，出現了以測試庫名稱加上 `_dbo`、`_guest` 的 schema。

Babelfish 的資料庫清單可以從 `sys.babelfish_sysdatabases` 查到 master、msdb、tempdb。

#### 2.2 表、欄位型別

master_dbo 底下測試建立的 s2_ 物件共 54 個：序列 8、索引 14、表 29、視圖 3。

`master_dbo.s2_ordl` 的欄位，在 PostgreSQL 看到的型別：

~~~
 attname |         typ         | attnotnull 
---------+---------------------+------------
 id      | integer             | t
 hid     | integer             | t
 qty     | integer             | t
 price   | sys."decimal"(10,2) | t
 total   | numeric             | f
~~~

price 是 T-SQL 的 decimal(10,2)，在 PostgreSQL 顯示為 `sys."decimal"(10,2)`；計算欄位 total 是 numeric。T-SQL 的 VARCHAR(20) 欄位在 PostgreSQL 顯示為 `sys."varchar"(20)`。

#### 2.3 視圖、程序、函式、觸發器

T-SQL 視圖在 PostgreSQL 存成一般的 PostgreSQL 視圖：

~~~
  SELECT h.id,
     h.cust,
     sum(l.total) AS tot,
     sys.count(*) AS n
    FROM master_dbo.s2_ordh h
      JOIN master_dbo.s2_ordl l ON l.hid = h.id
   GROUP BY h.id, h.cust;
~~~

T-SQL 的程序、函式、觸發器在 pg_proc 裡都是 pltsql 函式，共 16 個。例如：

~~~
 s2_fn_scalar | pltsql | "@a" integer, "@b" integer                                       | integer
 s2_p_out     | pltsql | IN "@a" integer, IN "@b" integer DEFAULT 5, INOUT "@res" integer |
 s2_p_tvp     | pltsql | IN "@p" master_dbo.s2_tt                                         |
 s2_trg_ai    | pltsql |                                                                  | trigger
~~~

s2_fn_scalar 存的原始碼是 `BEGIN RETURN @a * 10 + @b; END;`，也就是原本的 T-SQL。

#### 2.4 序列、條件約束、索引

- master_dbo 的序列，例如 s2_id_id_seq 起始 100、增量 5；s2_seq 起始 10、增量 2、最大值 100。
- s2_ordl 的條件約束有外鍵、主鍵、CHECK、NOT NULL；索引有 s2_ordl_pkey 和一個名稱帶雜湊的索引。

#### 2.5 從 PostgreSQL 讀 T-SQL 建的資料

用一般的 PostgreSQL 查詢讀 T-SQL 經 TDS 建立的資料表：

~~~sql
SELECT * FROM master_dbo.s2_ordh ORDER BY id;
~~~

~~~
  id  |  cust   
------+---------
    2 | bob
 1005 | viaview
~~~

#### 2.6 擴充與設定

pg_extension：

~~~
 babelfishpg_common | 6.1.0
 babelfishpg_tds    | 1.0.0
 babelfishpg_tsql   | 6.1.0
 plpgsql            | 1.0
 uuid-ossp          | 1.1
~~~

設定：`babelfishpg_tsql.migration_mode = multi-db`；`server_collation_name = sql_latin1_general_cp1_ci_as`；`isolation_level_repeatable_read = off`；`isolation_level_serializable = off`；`recursive_triggers = off`。babelfishpg_* 設定共 111 個，其中 escape hatch 33 個。

### 3. 暫存表從 PostgreSQL 端看不到？

~~~sql
SELECT nspname, relname FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE relpersistence='t' LIMIT 10;
~~~

~~~
 nspname | relname 
---------+---------
(0 筆資料)
~~~

這個查詢回 0 筆。但紀錄沒有寫明查詢當下是否有 T-SQL 連線開著暫存表，所以這個查詢本身不能完全證明「暫存表從 PostgreSQL 端看不到」。

### 4. 漸進式搬遷：同一份資料，T-SQL 應用和 PostgreSQL 原生應用並存

- **T-SQL 建、PostgreSQL 讀**：已證實（§2.5）。
- **PostgreSQL 建、T-SQL 讀**：第 4 篇的測試中，PostgreSQL 端建了一張表，從 T-SQL 可以查詢並排序。但它沒有登記在 sys.tables／sys.objects；text 欄直接輸出時 sqlcmd 顯示 `??`，CAST 成 NVARCHAR 後正常。PostgreSQL 端也對這張自己建的表做過 INSERT 和 UPDATE，資料來自 T-SQL 建的表。
- **PostgreSQL 端寫入 T-SQL 建的表**：沒有測。型別（例如 `sys."decimal"`）、定序、條件約束、觸發器在 PostgreSQL 端寫入時的行為都沒有證據。

所以可以說「PostgreSQL 端可以讀 T-SQL 建的表」；不能說「兩邊都能自由讀寫」。

### 5. usql：一個工具連 PostgreSQL 和 TDS

- usql 0.21.6 是 linux-arm64 單一執行檔，內建多個資料庫驅動，包含 postgres、sqlserver、oracle。
- 連 PostgreSQL 端（5433）回報 PostgreSQL 18.4；連 TDS 端（1433）回報 Babelfish 6.1.0。
- 同一題在兩邊跑，結果相同；TDS 連線上 `\dt` 可列出 dbo 底下的測試表；中文字串 `N'臺北'` 正常。
- 一百題驗證就是用 usql 跑的：PostgreSQL 與 Babelfish 各跑一次。
- 跨庫複製：usql 的 `\copy` 可以把來源資料庫查詢的結果，複製到另一個資料庫的資料表。紀錄顯示把 Babelfish（T-SQL 側）的查詢結果灌進 PostgreSQL，結果 `COPY 3`，目標表之後重查有 3 列。當時實際使用的 `\copy` 指令沒有留下，所以這裡不附指令。
- 工具上的坑：usql 對 EXECUTE、UPDATE ... RETURNING 不顯示結果列；T-SQL 批次以 BEGIN TRAN 開頭會被 usql 攔截，測試時改用 `select 1 as _m where 1=0` 開頭。
- FORMAT 樣式含中文時，usql 立即回 PLP length 錯誤（sqlcmd 會卡住），見第 3 篇。
- Oracle 側沒有測；同一個 usql 連不同資料庫，目前只驗證了 PostgreSQL 與 TDS。

### 6. 搬遷決策檢查表

**A. 先盤點（在原本的 SQL Server 上查）**

1. MERGE：有的話每一支都要重寫。六種寫法都不行；改寫見一百題 Q71、Q77。
2. CREATE OR ALTER：只有 CREATE OR ALTER VIEW 確認可用；PROCEDURE／FUNCTION／TRIGGER 失敗。
3. 可寫入 CTE（WITH … UPDATE／DELETE）：`relation "d" does not exist`。
4. WAITFOR、TOP WITH TIES、FOR XML AUTO／EXPLICIT、xml .query()／.nodes()、sp_addmessage。
5. 企業功能：temporal table、columnstore、全文檢索、CLR、Service Broker、連結伺服器、BULK INSERT 選項。
6. JSON_OBJECT、GROUPING_ID、IS DISTINCT FROM。

**B. 找靜默差異（必須用資料測）**

7. 遞迴 CTE 依賴 MAXRECURSION：被忽略（第 3 篇）。
8. 程式依賴 ERROR_NUMBER()：沒有對應的錯誤回 33557097，不是 245 等（第 3 篇；Q85 真 SQL Server 回 245）。
9. DECIMAL 經 TDS 回傳的小數位數不同，後續除法可能溢位（第 3、5 篇）。
10. 定序：用到 Chinese_Taiwan_*／Stroke／Bopomofo。可以在 sys schema 自建 ICU 定序補上，但不能當資料庫預設，而且名稱寫 CI 的版本實際分大小寫，要用 _lvl2（第 4 篇）。和真 SQL Server 2025 比對後，筆畫序的中文字相同；注音序的「乾」「干」先後相反；拉丁字母在 SQL Server 排在中文前面，在 Babelfish 排在中文後面（第 4 篇 §8）。
11. 預設不分大小寫，對上 PostgreSQL 原生應用的 C 定序（第 5 篇 Q05：真 SQL Server 與 Babelfish 相同）。
12. JSON：FOR JSON 排版、JSON_MODIFY 數字與 bit 型別（第 3、5 篇）。
13. 日期：未型別化字串的 YEAR()、datetime2(7)、SET DATEFORMAT、date 轉 datetimeoffset 的時區。
14. FORMAT 樣式含中文：TDS 回應壞掉（第 3 篇）。
15. 遞迴成員內的聚合子查詢：Babelfish 接受，真 SQL Server 回 467（第 5 篇 Q33）。
16. 隔離層級 SERIALIZABLE／REPEATABLE READ 預設關閉；打開後的行為未測。
17. 目錄檢視：sys.sequences、sys.objects 型別、sys.indexes 的 CLUSTERED、sys.partitions.rows（第 5 篇 Q89）。

**C. 環境與工具**

18. 應用驅動：只測了 go-sqlcmd 與 usql。ODBC、JDBC、.NET、SSMS、SSIS、Entity Framework 未測。
19. 登入與權限：只用超級使用者測。Windows 驗證、AD、角色權限、行層安全、TDE、稽核未測。
20. 備份還原與 HA：未測。
21. SQL Agent 排程：未測。
22. 效能：完全沒測。
23. 上游測試：Babelfish 官方 JDBC 測試與 pg_regress 沒跑。

**D. 驗收流程**

24. 準備 PostgreSQL 與 Babelfish 兩套相同資料，逐項比對，結果分成四類（相同／改寫後相同／有差異／不支援）。若可能回到 SQL Server，再加上真 SQL Server 對照（第 5 篇）。
25. DML 測試用交易包住並回滾，跑完核對列數。一百題驗證後，25 張表、371 列不變。
26. 另外檢查反向陷阱：在 Babelfish 能跑、在真 SQL Server 不能跑的寫法（Q33）。

### 7. 缺口數的口徑

本系列沿用[課程頁](/courses/classic-sql-100/tsql-babelfish/)的口徑：**9 個新發現的相容缺口**，另有 3 列「既有＋新」的混合項（第 5 篇 §7.1）。

### 8. 本篇結論

1. 從 PostgreSQL 那一側看，T-SQL 的資料庫是 schema，程序、函式、觸發器是 pltsql 函式，T-SQL 型別以 sys schema 的型別呈現。
2. PostgreSQL 端可以讀 T-SQL 建的表；PostgreSQL 端建的表可以被 T-SQL 讀，但不在 sys.tables 裡；PostgreSQL 端寫入 T-SQL 建的表未驗證。
3. usql 可以同時連 PostgreSQL 與 TDS，並在兩者之間複製查詢結果。
4. 搬遷決策要用檢查表逐項確認，未測的項目要如實列為未驗證。

## 系列回顧

- [第 1 篇](/posts/babelfish-01-arm64-build-from-source/)：在 ARM64 上從原始碼裝起 Babelfish。
- [第 2 篇](/posts/babelfish-02-tsql-230-checkup/)：230 項 T-SQL 體檢。
- [第 3 篇](/posts/babelfish-03-silent-differences/)：五個不報錯、卻會悄悄不同的地方。
- [第 4 篇](/posts/babelfish-04-chinese-taiwan-collation/)：中文排序，Babelfish 沒有 Chinese_Taiwan。
- [第 5 篇](/posts/babelfish-05-classic-sql-100-three-way/)：一百題搬到 T-SQL 的三方對照。
- 第 6 篇（本篇）：從 PostgreSQL 那一側看 Babelfish，加上搬遷檢查表。

回到開頭的問題：「程式不動，只把資料庫換掉，行不行？」這個系列的答案是：大部分做得到，但要逐項檢查，尤其是不會報錯的差異。

## 系列導覽

- [第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)
- [第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改](/posts/babelfish-02-tsql-230-checkup/)
- [第 3 篇：不報錯才可怕：五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)
- [第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)
- [第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）](/posts/babelfish-05-classic-sql-100-three-way/)
- **第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表**（本篇，系列完）
