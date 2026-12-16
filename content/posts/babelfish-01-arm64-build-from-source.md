---
title: "不改程式，資料庫換得成嗎？（一）：在 ARM64 上從原始碼裝起 Babelfish"
slug: "babelfish-01-arm64-build-from-source"
date: 2026-12-16T11:00:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "Rocky Linux", "從原始碼編譯", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "SQL Server 應用能不能「程式不動，只把資料庫換成 PostgreSQL」？這個系列從 Babelfish for PostgreSQL 6.1.0 開始實測。第 1 篇先回答「裝不裝得起來」：在 Rocky Linux 10.3（aarch64／ARM64）上從原始碼編譯，原始碼一行未改，處理了 8 個問題，最後用 sqlcmd 經 TDS 1433 跑通冒煙測試。只做功能驗證，沒有做效能或空間量測。"
---

> **《Babelfish × SQL Server 搬遷》系列第 1 篇（共 6 篇）。** 系列首頁：[《Babelfish × SQL Server 搬遷》系列導覽](/posts/babelfish-series/)。
> 這個系列接著已發布的 [《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)，補上課程頁沒有展開的部分：ARM64 建置、T-SQL 功能清單、不會報錯的差異、中文排序、PG 那一側的視角與搬遷檢查表。

## 一個很常見的老闆問題

阿哲在一家中型公司負責一套跑了十年的系統。系統是 SQL Server 寫的：幾百支預存程序、一堆報表 SQL，還有應用程式裡的查詢。每年授權續約時，財務都會問一次「能不能省下來」。

今年老闆直接問：「聽說 PostgreSQL 不用授權費，又有個叫 Babelfish 的東西，可以讓 SQL Server 的程式直接連過去。**程式不動，只把資料庫換掉，行不行？**」

阿哲不敢直接回答。他知道「相容」這兩個字很滑：大部分查詢能跑，不代表報表數字一定一樣；今天跑得動，不代表月底結帳那支程序也跑得動。

這個系列就是來回答這個問題的。做法很單純：**先把 Babelfish 裝起來，再把 T-SQL 一項一項拿去問它**，把「能直接用」「要改」「會悄悄不同」分開列出來。第 1 篇先處理最前面的一步：Babelfish 是什麼，在 ARM64 的 Linux 上裝不裝得起來。

## 先看結論（白話版）

1. **Babelfish 是 PostgreSQL 的一層「翻譯」**：它讓應用程式用 SQL Server 的連線方式（TDS）和 SQL 方言（T-SQL）連進 PostgreSQL。裝好之後，同一台伺服器有兩個入口：PostgreSQL 的 5433 埠，和 SQL Server 用戶端用的 1433 埠。
2. **它不是一般的擴充套件**：Babelfish 改過 PostgreSQL 引擎本身，所以不能拿官方 PostgreSQL 直接裝，必須從 Babelfish 的原始碼編譯引擎。
3. **在 ARM64 上裝得起來**：在 Rocky Linux 10.3（**aarch64／ARM64**）上從原始碼編譯 Babelfish 6.1.0（PostgreSQL 18.4），**原始碼一行未改**。過程中處理了 8 個問題，全部靠環境變數、編譯旗標或系統層的連結解決。
4. **SQL Server 的用戶端連得上**：用 sqlcmd 經 1433 埠連線，建表、寫入中文、執行預存程序、TRY/CATCH 都正常。
5. **「裝得起來」不等於「換得成」**：T-SQL 相容到什麼程度，從第 2 篇開始談。

## Babelfish 是什麼？用白話說

平常的 PostgreSQL 只聽得懂 PostgreSQL 的話。Babelfish 在它旁邊多開一個門：

- **TDS** 是 SQL Server 用戶端和伺服器之間的溝通協定。Babelfish 在 **1433 埠**（SQL Server 的標準埠）聽這個協定，所以 sqlcmd 這類 SQL Server 用戶端會以為自己連到了 SQL Server。
- **T-SQL** 是 SQL Server 的 SQL 方言，例如 `TOP`、`IDENTITY`、`TRY/CATCH`、預存程序。Babelfish 把 T-SQL 翻成 PostgreSQL 能執行的動作。
- 原本的 PostgreSQL 入口還在（這次設在 **5433** 埠），可以用 psql 直接看底層的 PostgreSQL。

它由兩部分組成：

1. **修改過的 PostgreSQL 引擎**：因為引擎本身有改，必須從 Babelfish 的引擎原始碼編譯。
2. **四個擴充**：
   - `babelfishpg_common`：T-SQL 的資料型別、定序、編碼轉換。
   - `babelfishpg_money`：MONEY／SMALLMONEY。
   - `babelfishpg_tds`：TDS 協定，負責 1433 埠。
   - `babelfishpg_tsql`：T-SQL 解析器（由 ANTLR 產生）和 pltsql 程序語言。

所以 Babelfish 的價值是「少改一點程式」，不是保證「一行都不用改」。到底要改多少，後面幾篇會用量出來的結果說話。

---

## 以下是實測細節

### 1. 測試環境

| 項目 | 版本／內容 |
|---|---|
| 作業系統 | Rocky Linux release 10.3 (Red Quartz) |
| 架構 | **aarch64（ARM64）**，Apple Silicon 上的虛擬機，8 CPU |
| 核心 | 建置當天 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64） |
| Babelfish 引擎 | tag `BABEL_6_1_0__PG_18_4` |
| Babelfish 擴充 | tag `BABEL_6_1_0` |
| PostgreSQL | 18.4（`postgres --version`：`postgres (PostgreSQL) 18.4`） |
| 編譯器 | gcc (GCC) 14.4.1 |
| Java | OpenJDK 21.0.13.1 |
| CMake | 3.31.8 |
| OpenSSL | 3.5.10 |
| ICU | 74.2（libicu-74.2-5.el10_0.aarch64） |
| ANTLR | 4.13.2 |
| T-SQL 用戶端 | go-sqlcmd v1.11.0（linux-arm64） |
| 埠 | PostgreSQL 5433、TDS 1433，只聽 localhost |

> 本系列**只做功能驗證**，沒有做任何效能或空間量測。下面出現的建置時間，只是這台機器上的一次紀錄，不能當成效能比較。

### 2. 建置順序

1. 取得 Babelfish 引擎與擴充的原始碼（上面兩個 tag）。
2. 安裝相依套件。
3. 從原始碼編譯 ANTLR 4.13.2 的 C++ runtime。
4. 編譯並安裝引擎（含 contrib）。**引擎一次就編過**，沒有遇到需要處理的編譯錯誤。
5. 編譯四個擴充。**問題都出在這一步**：擴充一共編了 6 輪，第 6 輪才成功。
6. 初始化資料庫、安裝擴充、設定 Babelfish。
7. 用 sqlcmd 經 TDS 做冒煙測試。

### 3. 八個問題：錯誤 → 原因 → 修法

**全程沒有修改原始碼。** 修法都是環境變數、編譯旗標或系統層的連結。

| # | 階段 | 問題 | 修法 |
|---|---|---|---|
| 1 | 擴充 | ANTLR 的 cmake 找不到 Java | 設定 `ANTLR4_JAVA_BIN` 與 `ANTLR4_VERSION` |
| 2 | 擴充 | ANTLR runtime 裝在 `/usr/local/lib64`，Makefile 卻寫死 `/usr/local/lib` | 在 `/usr/local/lib` 建立指向 lib64 的連結 |
| 3 | 擴充 | gcc 14 的 `-Wmissing-variable-declarations` 被 `-Werror` 當成錯誤 | 加上 `-Wno-missing-variable-declarations` 相關旗標 |
| 4 | 擴充 | 找不到引擎原始碼裡的 Unicode 對照表 | 設定 `PG_SRC` 指向引擎原始碼 |
| 5 | 擴充 | babelfishpg_tds 用到 OpenSSL 3 已移除的舊寫法 | 編 tds 時定義兩個巨集 |
| 6 | 擴充 | ANTLR 4.13.2 標頭加上 gcc 14 觸發 `overloaded-virtual` | 加上 `-Wno-overloaded-virtual` 相關旗標 |
| 7 | 初始化 | 超級使用者不是 `postgres` | 初始化改用實際的超級使用者 |
| 8 | 初始化 | `CREATE EXTENSION` 出現語系名稱警告 | 不需處理 |

#### 問題 1：ANTLR 的 cmake 找不到 Java

~~~
-- java executable=
CMake Error at /usr/share/cmake/Modules/FindPackageHandleStandardArgs.cmake:233 (message):
  Could NOT find ANTLR (missing: Java_JAVA_EXECUTABLE)
~~~

log 裡 `-- java executable=` 後面是空的，表示沒有設定 Java 路徑。修法是設定：

~~~bash
export ANTLR4_JAVA_BIN=/usr/bin/java
export ANTLR4_VERSION=4.13.2
~~~

之後的 log 變成 `-- java executable=/usr/bin/java`，並找到 antlr-4.13.2-complete.jar。

#### 問題 2：函式庫裝在 lib64

ANTLR C++ runtime 安裝時放在 lib64：

~~~
-- Installing: /usr/local/lib64/libantlr4-runtime.so.4.13.2
~~~

但 babelfishpg_tsql 的 Makefile 寫的是 `ANTLR4_RUNTIME_LIB_DIR=/usr/local/lib`。Rocky Linux（RHEL 系）的 64 位元函式庫預設放在 lib64，兩邊對不上。修法是在 `/usr/local/lib` 建立指向 lib64 的連結，並把 .so 放進安裝目錄的 lib。

> 這個問題發生時的錯誤訊息原文沒有保留下來，這裡只記錄原因與修法。

#### 問題 3：gcc 14 的警告被當成錯誤

~~~
src/babelfishpg_common.c:25:23: 錯誤：no previous declaration for 「common_utility_plugin_var」 [-Werror=missing-variable-declarations]
cc1：視所有警告為錯誤
~~~

引擎的編譯旗標裡有 `-Wmissing-variable-declarations`，而 babelfishpg_common 以 `-Werror` 編譯，警告就變成錯誤。修法：

~~~bash
export PG_CFLAGS="-Wno-missing-variable-declarations -Wno-error=missing-variable-declarations"
~~~

#### 問題 4：找不到引擎原始碼裡的對照表

~~~
src/encoding/mb/conversion_procs/utf8_and_big5/utf8_and_big5.c:4:10: 嚴重錯誤：src/backend/utils/mb/Unicode/big5_to_utf8.map：沒有此一檔案或目錄
~~~

babelfishpg_common 會用 `-I$(PG_SRC)` 去引擎原始碼裡找這些對照表；沒設 `PG_SRC` 就找不到。修法是把 `PG_SRC` 指向引擎原始碼目錄。這一步和中文編碼（Big5、GBK）的轉換直接相關。

#### 問題 5：OpenSSL 3 的舊寫法

~~~
src/backend/tds/tds-secure-openssl.c:100:17: 錯誤：「OPENSSL_config」 is deprecated: Since OpenSSL 1.1.0 [-Werror=deprecated-declarations]
src/backend/tds/tds-secure-openssl.c:608:23: 錯誤：invalid use of incomplete typedef 「BIO_METHOD」
~~~

tds 的原始碼用 `#ifdef HAVE_OPENSSL_INIT_SSL` 和 `#ifdef HAVE_BIO_METH_NEW` 選擇新舊寫法。檢查這次編出的 PostgreSQL 標頭，有 `USE_OPENSSL`，但沒有這兩個巨集，所以 tds 走了舊寫法。修法是**只在編 babelfishpg_tds 時**加上：

~~~bash
export PG_CPPFLAGS='-DHAVE_OPENSSL_INIT_SSL -DHAVE_BIO_METH_NEW'
~~~

#### 問題 6：overloaded-virtual

~~~
/usr/local/include/antlr4-runtime/tree/ParseTree.h:50:18: 錯誤：「virtual bool antlr4::tree::ParseTree::operator==(const antlr4::tree::ParseTree&) const」 was hidden [-Werror=overloaded-virtual=]
~~~

修法：

~~~bash
export PG_CXXFLAGS="-Wno-overloaded-virtual -Wno-error=overloaded-virtual"
~~~

第 6 輪，四個擴充都編過。

#### 問題 7：超級使用者不是 postgres

~~~
FATAL:  role "postgres" does not exist
~~~

initdb 以哪個作業系統使用者執行，超級使用者就是那個名稱；這台機器不是 `postgres`。官方安裝指南的範例用 `-U postgres`，照抄就會失敗。修法是初始化全部改用實際的超級使用者。

#### 問題 8：CREATE EXTENSION 的警告

~~~
WARNING:  could not convert locale name "es_TRADITIONAL" to language tag: U_ILLEGAL_ARGUMENT_ERROR
WARNING:  cast will be ignored because the source data type is a domain
~~~

`CREATE EXTENSION` 本身成功。這些警告和 ICU 的語系名稱有關，沒有另外處理；之後的功能測試沒有看到相關失敗，但這不等於證明完全沒有影響。

### 4. 初始化

1. `initdb`：locale C.UTF-8，時區 Asia/Taipei。
2. 設定埠與預先載入 TDS：

~~~
port = 5433
listen_addresses = 'localhost'
shared_preload_libraries = 'babelfishpg_tds'
babelfishpg_tds.listen_addresses = 'localhost'
~~~

3. 建立登入角色與資料庫（密碼略）：

~~~sql
CREATE USER babelfish_user WITH SUPERUSER CREATEDB CREATEROLE PASSWORD '<密碼>' INHERIT;
CREATE DATABASE babelfish_db OWNER babelfish_user;
~~~

4. 安裝擴充：

~~~sql
BEGIN;
SET LOCAL statement_timeout = '10min';
SET LOCAL temp_file_limit = '1GB';
CREATE EXTENSION IF NOT EXISTS "babelfishpg_tds" CASCADE;
GRANT ALL ON SCHEMA sys TO babelfish_user;
COMMIT;
~~~

5. 設定 Babelfish 資料庫與 multi-db 模式：

~~~sql
ALTER SYSTEM SET babelfishpg_tsql.database_name = 'babelfish_db';
ALTER SYSTEM SET babelfishpg_tsql.migration_mode = 'multi-db';
SELECT pg_reload_conf();
~~~

6. 初始化 Babelfish：

~~~sql
BEGIN;
SET LOCAL statement_timeout = '10min';
SET LOCAL temp_file_limit = '1GB';
CALL sys.initialize_babelfish('babelfish_user');
COMMIT;
~~~

> 這個測試環境的本機連線採用 trust 驗證，只適合測試，不適合正式環境。

安裝後，從 PostgreSQL 端查 `pg_extension`：

~~~
 babelfishpg_common | 6.1.0
 babelfishpg_tds    | 1.0.0
 babelfishpg_tsql   | 6.1.0
 plpgsql            | 1.0
 uuid-ossp          | 1.1
~~~

babelfishpg_money 有編譯、有安裝，卻沒有出現在 `pg_extension` 裡；原因沒有追查。

### 5. 冒煙測試：sqlcmd 經 TDS 1433

~~~sql
SELECT @@VERSION;
GO
CREATE TABLE dbo.smoke_t (id INT IDENTITY(1,1) PRIMARY KEY, name NVARCHAR(50) NOT NULL, amt DECIMAL(10,2), created DATETIME2 DEFAULT SYSDATETIME());
GO
INSERT INTO dbo.smoke_t (name, amt) VALUES (N'蘋果', 12.50), (N'Banana', 3.25), (N'Cherry', 99.99);
GO
SELECT TOP 2 id, name, amt FROM dbo.smoke_t ORDER BY amt DESC;
GO
CREATE PROCEDURE dbo.sp_smoke @minamt DECIMAL(10,2) AS
BEGIN
  SELECT COUNT(*) AS n, SUM(amt) AS total FROM dbo.smoke_t WHERE amt >= @minamt;
END;
GO
EXEC dbo.sp_smoke @minamt = 10;
GO
BEGIN TRY
  SELECT 1/0;
END TRY
BEGIN CATCH
  SELECT ERROR_NUMBER() AS errnum, ERROR_MESSAGE() AS msg;
END CATCH
GO
~~~

輸出（節錄）：

~~~
Babelfish for PostgreSQL with SQL Server Compatibility - 12.0.2000.8
Dec 15 2026 10:44:59
Copyright (c) Amazon Web Services
PostgreSQL 18.4 on aarch64-unknown-linux-gnu (Babelfish 6.1.0)

id  name    amt
 3  Cherry  99.99
 1  蘋果    12.50

n  total
2  112.49

errnum  msg
  8134  division by zero
~~~

這幾項證明：

- TDS 連線可用。
- `IDENTITY` 可用，中文 NVARCHAR 正常存取。
- `DECIMAL(10,2)` 在這裡保留兩位小數。
- T-SQL 預存程序可以建立並執行。
- TRY/CATCH 抓到除以零，並回 SQL Server 的錯誤號 8134。

另外兩點要注意：

- `@@VERSION` 第一行寫的是 **12.0.2000.8**，這是 SQL Server 2014 的版本字串，**不代表 Babelfish 的語法能力**。第 5 篇會再談。
- 最後一行 `PostgreSQL 18.4 on aarch64-unknown-linux-gnu` 直接顯示架構是 **aarch64**。

### 6. 乾淨重編

把擴充的原始碼重新取得一份，用最後整理好的旗標組合重編四個擴充，結果一次成功（`BUILD_EXIT=0`）。這表示最終的旗標組合可以一次編過，不必再逐輪修。

這次重編花了 91 秒，但**只包含四個擴充和 ANTLR 解析器產生，不含引擎**，不能寫成「整個 Babelfish 91 秒編好」。也沒有比對重編出來的檔案和第一次安裝的是否相同。

### 7. 本篇結論

1. Babelfish 6.1.0（PostgreSQL 18.4）能在 **ARM64** 的 Rocky Linux 10.3 上從原始碼編成並跑起來，原始碼一行未改。
2. 引擎一次就編過；擴充處理了 6 個編譯問題，初始化再遇到 2 個，共 8 個。大多和新版工具鏈（gcc 14、OpenSSL 3、ANTLR 4.13.2）以及 RHEL 系的目錄慣例（lib64）有關。
3. 裝好後有兩個入口：PostgreSQL 5433 和 TDS 1433。sqlcmd 經 TDS 的冒煙測試通過。
4. 「能不能換」的另一半——T-SQL 相容到什麼程度——留給第 2 篇以後。

## 下一篇

第 2 篇會把常用的 T-SQL 一項一項拿去問 Babelfish：哪些能直接用，哪些要改，哪些完全不支援。

想先看 100 道真實題目的結果，可以讀 [《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。

## 系列導覽

- **第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish**（本篇）
- [第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改](/posts/babelfish-02-tsql-230-checkup/)
- [第 3 篇：不報錯才可怕：五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)
- [第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)
- [第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）](/posts/babelfish-05-classic-sql-100-three-way/)
- [第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表](/posts/babelfish-06-pg-side-migration-checklist/)（系列完）
