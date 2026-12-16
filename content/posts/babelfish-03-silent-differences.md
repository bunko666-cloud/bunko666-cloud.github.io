---
title: "不改程式，資料庫換得成嗎？（三）：不報錯才可怕——五個會悄悄不同的地方"
slug: "babelfish-03-silent-differences"
date: 2026-12-16T11:22:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "Rocky Linux", "相容性", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "第 2 篇看的是哪些 T-SQL 會報錯；這一篇看不會報錯、但結果或行為和 SQL Server 不同的地方。五個主題：MAXRECURSION 被忽略、TRY/CATCH 抓不到沒有對應錯誤號的錯誤、DECIMAL 經 TDS 回傳 8 位小數、FORMAT 樣式含中文時回應壞掉、JSON_MODIFY 把數字寫成字串。每個主題附重現 SQL、Babelfish 輸出、SQL Server 行為（標明是真 SQL Server 2025 實測或預期值）、怎麼找出來與安全寫法。只做功能驗證，沒有做效能或空間量測。"
---

> **《Babelfish × SQL Server 搬遷》系列第 3 篇（共 6 篇）。** 系列首頁：[《Babelfish × SQL Server 搬遷》系列導覽](/posts/babelfish-series/)。
> 前一篇：[第 2 篇：230 項 T-SQL 體檢](/posts/babelfish-02-tsql-230-checkup/)。
> 相關課程：[《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。

## 報錯的問題，當天就會發現

第 2 篇的體檢做完，阿哲整理出一張清單：230 項 T-SQL 裡，37 項不支援。他把不支援的寫法逐一改掉，測試也全部通過，沒有任何錯誤訊息。

隔天，財務拿著一份月報表來找他：「數字是對的，可是怎麼每一格都多了好幾位小數？」接著是系統組：「排程卡住了，查詢一直沒有回來。」最後是介接的同事：「對方系統說我們送過去的 JSON 型別不對。」

三件事有一個共同點：**查詢都沒有報錯。** 報錯的問題，測試當天就會被看見；真正難纏的，是查詢照跑、結果卻和 SQL Server 不一樣，或行為悄悄變了。

這一篇挑出五個這樣的地方，說明它們長什麼樣子、怎麼找出來、怎麼避開。

## 先看結論（白話版）

1. **遞迴查詢的「保險」失效了**：SQL Server 可以用 `OPTION (MAXRECURSION n)` 限制遞迴次數，Babelfish 會接受這個選項，但不照它限制。查詢不報錯，照樣回結果。
2. **有些錯誤進不了 TRY/CATCH**：像把 `'z'` 轉成整數這種轉換錯誤，在 Babelfish 上不會被 CATCH 接住，而是直接往外丟。依賴特定錯誤號（例如 245）判斷的程式，也可能失效。
3. **小數位數變多了**：DECIMAL 欄位的視窗加總等結果，經 TDS 連線回傳時變成 8 位小數。數值本身是對的，但報表顯示和後續運算可能受影響，再做除法時甚至會溢位報錯。
4. **FORMAT 的樣式裡有中文時，回應壞掉**：用戶端收到錯誤的長度資訊，sqlcmd 會卡住，要手動中斷。
5. **JSON_MODIFY 把數字寫成了字串**：JSON 看起來正常，但數字 `6` 變成了 `"6"`。下游如果嚴格檢查型別，就會出問題。

一句話：**搬遷測試不能只看「有沒有報錯」，還要比對結果的內容、位數和型別。**

## 為什麼「不報錯」比較危險？

可以把它想成三種情況：

- **報錯**：門打不開，你當場就知道。
- **結果不同**：門打開了，但裡面的東西和原本不一樣。如果沒有逐項比對，就不會發現。
- **行為不同**：門打開了，但鎖的規則變了。平常沒事，遇到特定情況才出事。

第 2 篇處理的是第一種；這一篇處理的是後兩種。

---

## 以下是實測細節

### 1. 測試環境與對照來源

| 項目 | 版本／內容 |
|---|---|
| 作業系統 | Rocky Linux release 10.3 (Red Quartz) |
| 架構 | **aarch64（ARM64）**，Apple Silicon 上的虛擬機 |
| 核心 | 建置當天 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64） |
| Babelfish | Babelfish for PostgreSQL **6.1.0**（引擎 tag `BABEL_6_1_0__PG_18_4`），從原始碼編譯 |
| PostgreSQL | **18.4** |
| 用戶端 | go-sqlcmd v1.11.0（第 2 篇的 230 項體檢）、usql 0.21.6（一百題），都經 TDS 1433 連線 |
| 對照組 | Microsoft SQL Server 2025 (RTM-CU11-GDR) **17.0.5075.4**，Developer Edition，Linux 容器，Ubuntu 24.04.5 LTS，**x86_64**；相容性層級 170 |

- 本篇**只做功能驗證，沒有做任何效能或空間量測**。
- **對照範圍**：真 SQL Server 2025 只跑了《經典 SQL 一百題》的 T-SQL 版。第 2 篇的 230 項體檢（連同追查探針共 298 項）**沒有在 SQL Server 上跑過**。
- 因此下文把 SQL Server 的行為分成兩種：
  - **【實測】**：真 SQL Server 2025 的輸出裡看得到。
  - **【預期】**：依文件或既有知識，沒有在 SQL Server 上跑過。
- 五個主題中，只有主題三的小數位數和主題五的 JSON_MODIFY 有真 SQL Server 的實測輸出。

### 2. 主題一：OPTION (MAXRECURSION n) 被忽略

**重現 SQL**：

~~~sql
WITH n AS (SELECT 1 AS i UNION ALL SELECT i+1 FROM n WHERE i < 500) SELECT COUNT(*) FROM n OPTION (MAXRECURSION 5);
~~~

**Babelfish 輸出**：

~~~
500
~~~

追查：把遞迴深度上限改成 50，一樣加上 `MAXRECURSION 5`，仍然回 `50`。`MAXRECURSION 0` 也被接受。

- **SQL Server**：【預期】超過 MAXRECURSION 會報 530 錯誤並中止。一百題的 SQL Server 對照沒有包含這項，未實測。
- **為什麼危險**：查詢不報錯、照樣回結果。原本靠 MAXRECURSION 當保險的遞迴查詢（例如資料有循環參照時），在 Babelfish 上沒有這道保險。
- **怎麼找出來**：在程式和預存程序中搜 `MAXRECURSION`；檢查每個遞迴 CTE 的遞迴部分有沒有自己的深度或範圍條件。
- **安全寫法**：遞迴部分自己加深度欄位並限制，例如 `WHERE i < 50`。通則是：遞迴 CTE 一定要有自己的深度防護，不依賴 MAXRECURSION。

### 3. 主題二：TRY/CATCH 抓不到沒有對應錯誤號的錯誤

**重現 SQL**：

~~~sql
BEGIN TRY SELECT CAST('z' AS INT); END TRY BEGIN CATCH SELECT ERROR_NUMBER() n, ERROR_MESSAGE() m; END CATCH
~~~

**Babelfish 輸出**：

~~~
Msg 33557097, Level 16, State 1, Server BABELFISH, Line 1
invalid input syntax for type integer: "z"
~~~

CATCH 沒有執行，錯誤直接往外丟。

**同樣抓不到的情況**：sp_executesql 內的轉換錯誤、資料表欄位轉 INT、動態 SQL 內的轉換錯誤，訊息都是 `invalid input syntax for type integer`。

**副作用**：

~~~sql
SELECT CAST('z' AS INT);
SELECT 'second statement ran' AS r;
~~~

輸出只有錯誤，`second statement ran` 沒有出現；這個錯誤讓同一批次後面的語句沒有執行。

**抓得到的錯誤**：sp_executesql 內除以零（CATCH 回 `8134|division by zero`）、溢位（`8115`）、NOT NULL 違反（`515`）、外鍵違反（`547`）。錯誤號 515、2627、547、8152、8134、8115 在 Babelfish 有對應；找不到物件或欄位則沒有對應成 208／207：

~~~
Msg 33557097, Level 16, State 1, Server BABELFISH, Line 1
relation "dbo.nonexistent_tbl" does not exist
Msg 33557097, Level 16, State 1, Server BABELFISH, Line 1
column "nosuchcol" does not exist
~~~

- **SQL Server**：
  - 【實測】一百題 Q85：文字欄位和數字比較時，真 SQL Server 2025 回 `245: Conversion failed when converting the nvarchar value 'SKU-3C-001' to data type int.`，Babelfish 回 `33557097: invalid input syntax for type integer`。這證明轉換錯誤在 SQL Server 的錯誤號是 245，Babelfish 不是。
  - 【預期】SQL Server 的轉換錯誤可以被 TRY/CATCH 捕捉；沒有 XACT_ABORT 時，批次後面的語句會繼續。這兩點沒有在 SQL Server 上實測。
- **為什麼危險**：錯誤處理邏輯看起來正常，但某些錯誤根本進不了 CATCH；依賴 `ERROR_NUMBER() = 245` 之類判斷的分支也不會成立。
- **怎麼找出來**：搜 `BEGIN CATCH`，列出 CATCH 內判斷的 ERROR_NUMBER()。在 Babelfish 上實際丟一次轉換錯誤，看 CATCH 有沒有執行。
- **安全寫法**：轉換前先用 TRY_CAST／TRY_CONVERT 檢查（實測可用）。但要注意：`TRY_CONVERT(INT,'0x10')` 在 Babelfish 回 16，和 SQL Server 預期的 NULL 不同【預期】。

### 4. 主題三：DECIMAL 經 TDS 回傳 8 位小數，後續除法可能溢位

**重現 SQL**（amt 是 DECIMAL(10,2)）：

~~~sql
SELECT region,d,amt, SUM(amt) OVER (PARTITION BY region ORDER BY d) AS run FROM dbo.s2_sales ORDER BY region,d;
~~~

**Babelfish 輸出**：

~~~
N|2026-01-01|10.00|10.00000000
N|2026-01-02|20.00|30.00000000
N|2026-01-03|20.00|50.00000000
N|2026-01-04|5.00|55.00000000
~~~

視窗的 LAG／LEAD、AVG、FIRST_VALUE／LAST_VALUE 也一樣；AVG 另出現 `16.66666666`。

**型別追查**：用 SQL_VARIANT_PROPERTY 查視窗 SUM 的 Scale，得到 2；一般 `SUM(amt)` 得到 scale 2、precision 4。我們的判讀是：目錄層記錄的 scale 是 2，TDS 結果集中繼資料的 scale 是 8。

**一百題中的實測對照**，Q21：

Babelfish（節錄）：

~~~
sale_day,revenue,rows_7,range_7d,avg_7d,running_total
2026-06-01,3680.00,3680.00000000,3680.00,525.710000,3680.00000000
2026-06-02,11480.00,15160.00000000,15160.00,2165.710000,15160.00000000
~~~

真 SQL Server 2025（節錄）：

~~~
sale_day,revenue,rows_7,range_7d,avg_7d,running_total
2026-06-01,3680.00,3680.00,3680.00,525.710000,3680.00
2026-06-02,11480.00,15160.00,15160.00,2165.710000,15160.00
~~~

小數位數也不只和 8 位有關：Q12 的 PIVOT 寫法在 Babelfish 出現 8 位 `7330.00000000`，同一題的條件聚合寫法卻是 4 位 `7330.0000`；真 SQL Server 兩種寫法都是 `7330.00`。

- **SQL Server**：【實測】保留原本的 scale。一百題中 Q12、Q16、Q20、Q21、Q22、Q23、Q25、Q36、Q59、Q99 都是「數值相同、只有小數位數不同」。
- **溢位**：一百題的紀錄寫明：SUM()／LAG() 對 decimal(10,2) 回 numeric(38,8)，後續的 `/` 會溢位，錯誤為 `Arithmetic overflow error for data type numeric`，影響 Q21、Q39、Q70。伺服器紀錄在一百題第 3、4 章執行期間各記了一次這個錯誤。用戶端看到的溢位錯誤原文沒有另外保存，伺服器紀錄也沒有記下造成溢位的 SQL，所以「溢位由 8 位小數造成」的依據是測試紀錄，不是從伺服器紀錄直接看到的因果。
- **為什麼危險**：數值本身正確，但顯示位數、前端依 scale 格式化、字串比對或對帳都可能不同；再做除法時甚至直接報錯。
- **怎麼找出來**：把同一份報表在兩邊各跑一次，比對小數位數；搜尋對 SUM／LAG／AVG 結果再做除法的地方。
- **安全寫法**：一百題的做法是把聚合結果先轉回原本的 scale 再運算。Q21 用 `ROUND(CAST(range_7d AS decimal(18,2)) / 7, 2)`；Q39 用 `CAST(... AS decimal(10,2))`。

### 5. 主題四：FORMAT 的樣式含中文，TDS 回應壞掉

**重現 SQL**：

~~~sql
SELECT FORMAT(CAST('2026-12-15' AS DATE), N'yyyy年M月d日') AS c;
~~~

**Babelfish 輸出**（sqlcmd）：

~~~
PLP length 72620588702661290 exceeds the maximum LOB size of 2147483647 bytes

Sqlcmd: Warning: The last operation was terminated because the user pressed CTRL+C
~~~

sqlcmd 卡住，要手動中斷。伺服器紀錄在同一時間寫下：

~~~
ERROR:  invalid UTF8 byte sequence starting with 0xe5
~~~

usql 的測試紀錄寫著：usql 遇到同樣的查詢會立即回 PLP length 錯誤，因此判斷是伺服器端的問題，不是用戶端。不過 usql 這次的輸出沒有另外保存。

- 不含中文的 FORMAT 樣式正常，例如回 `2026-12-15 13:45:30|Tuesday, December 15`。
- 相關：非 N 字串字面值含中文會變成問號，`SELECT 'abc中文' AS v;` 回 `abc??`，連線仍存活。
- **SQL Server**：【預期】會正常回傳「2026年12月15日」這類結果。一百題沒有這項，未實測。
- **為什麼危險**：不是回一個清楚的錯誤就結束，而是用戶端卡住或收到壞掉的回應；報表或排程可能整個停住。
- **怎麼找出來**：搜 `FORMAT(`，檢查樣式字串裡有沒有中文字；也搜非 N 的中文字面值。
- **安全寫法**：曾試過用雙引號包住中文的寫法 `'yyyy"年"M"月"d"日"'`，但測試在前一步就中斷，沒有取得結果。改在應用層格式化，或用 CONVERT 加字串串接，也都沒有實測。

### 6. 主題五：JSON_MODIFY 把數字寫成字串

**重現 SQL**：

~~~sql
SELECT JSON_MODIFY(N'{"a":1}', '$.b', 2) ins, JSON_MODIFY(N'{"a":1}', '$.a', 5) upd, JSON_MODIFY(N'{"a":1,"b":2}', '$.b', NULL) del;
~~~

**Babelfish 輸出**：

~~~
{"a": 1, "b": "2"}|{"a": "5"}|{"a": 1}
~~~

新增和修改的數字都變成字串；刪除鍵（第三個）正常。

**一百題 Q65 的實測對照**：

Babelfish：

~~~
### Q65-doc-pg
"{""pay"": {""bank"": ""CTBC"", ""method"": ""credit_card"", ""installments"": 6}, ...}"
### Q65-doc-literal
"{""pay"": {""bank"": ""CTBC"", ""method"": ""credit_card"", ""installments"": ""6""}, ...}"
~~~

真 SQL Server 2025：

~~~
### Q65-doc-literal
"{""txn"":""T-0001"",""amount"":3980,""pay"":{""method"":""credit_card"",""installments"":6,""bank"":""CTBC""}}"
~~~

- Q65-doc-pg 用 `CAST(6 AS int)`，Babelfish 寫成數字 6；Q65-doc-literal 直接寫數字 6，Babelfish 寫成字串 "6"。
- bit 值：Babelfish 寫成 `1`，真 SQL Server 寫成 `true`。
- JSON 文字排版：Babelfish 會重排鍵的順序，並在冒號、逗號後加空白；真 SQL Server 保留原順序、不加空白。這只是排版差異。

- **SQL Server**：【實測】直接寫的數字保持數字 6；bit 寫成 true。
- **為什麼危險**：JSON 看起來正常，但型別錯了。下游若用嚴格型別解析（期待數字或布林），會失敗或判斷錯誤；若比對 JSON 字串，排版差異也會造成不同。
- **怎麼找出來**：搜 `JSON_MODIFY`，檢查第三個引數是不是數字或 bit；把寫入後的 JSON 取出，檢查值有沒有被加上引號。
- **安全寫法**：數字用 `CAST(6 AS int)`（Q65 實測有效）。bit 沒有找到能寫成 true 的方法。

### 7. 其他不報錯的差異

| 項目 | Babelfish 實際 | SQL Server |
|---|---|---|
| 非 N 字串字面值含中文 | `'abc中文'` 回 `abc??` | 【預期】依資料庫定序處理 |
| JSON_VALUE 對 JSON null | 回字串 `null` | 【預期】NULL |
| FOR JSON 排版 | 冒號、逗號後有空白，鍵順序可能重排 | 【實測】緊湊、保留原順序 |
| TRY_CONVERT(INT,'0x10') | 回 16 | 【預期】NULL |
| ISNULL 型別 | `ISNULL(CAST(NULL AS VARCHAR(3)),'abcdef')` 回 `abcdef`，不截斷 | 【預期】截成 abc |
| SET DATEFORMAT dmy | 無效，`'15/12/2026'` 被拒（這項會報錯） | 【預期】有效 |
| datetime2(7)／time(7) | 只有 6 位小數；`23:59:59.9999999` 進位成 00:00:00 | 【預期】7 位 |
| sp_executesql 字串內的 GO | 被接受，兩個批次都執行 | 【預期】語法錯誤 |
| 格式錯誤的 XML | `'<a>1<a>'` 被 CAST 成 XML 接受 | 【預期】拒絕 |
| sys.sequences | 回 0 列，但序列存在 | 【預期】列出序列 |
| sys.partitions.rows | 未 ANALYZE 的表回 0 | 【實測】實際列數 31 |
| LEN 對 emoji | `LEN(N'😀')` = 1 | 【預期】2 |
| UPPER('straße') | `STRASSE` | 【預期】保留 ß |

另外兩點要注意：

- 預設不分大小寫（`'A' = 'a'` 成立）是 T-SQL 本身的行為，真 SQL Server 也一樣【實測】，不是 Babelfish 的差異；它只在和 PostgreSQL 原生應用比較時才會出現。
- 一百題 Q33 的方向相反：Babelfish 接受遞迴部分裡的聚合子查詢，真 SQL Server 報 467【實測】。Babelfish 在這裡比 SQL Server 寬鬆，在 Babelfish 測過不代表能在 SQL Server 上跑。

### 8. 偵測清單

1. 搜 `MAXRECURSION`：確認遞迴 CTE 有自己的深度條件。
2. 搜 `BEGIN CATCH` 與 `ERROR_NUMBER()`：確認 CATCH 要處理的錯誤在 Babelfish 有對應的錯誤號，並實際丟一次轉換錯誤測試。
3. 比對報表的小數位數；搜尋對 SUM／LAG／AVG 結果再做除法的地方。
4. 搜 `FORMAT(`：樣式含中文的要逐一檢查。
5. 搜 `JSON_MODIFY`：數字或 bit 引數要檢查寫入後的型別。
6. 搜非 N 的中文字面值、`JSON_VALUE`、`SET DATEFORMAT`、`sys.sequences`。

### 9. 和「9 個新發現的相容缺口」的關係

[《經典 SQL 一百題》第三版](/courses/classic-sql-100/tsql-babelfish/)整理了 **9 個新發現的相容缺口**，是從 100 道真實題目中遇到、事前功能檢核表沒有列出的缺口。本篇的五個主題是依「不報錯但不同」挑出來的，其中有些也出現在那張缺口表裡（例如小數位數與溢位、JSON_MODIFY）。兩種分法的目的不同，本篇不重新計算缺口數。

### 10. 本篇結論

1. 不報錯不代表結果相同：MAXRECURSION 被忽略、小數位數改變、JSON 型別改變，都不會出現錯誤訊息。
2. TRY/CATCH 在 Babelfish 上接不住沒有對應錯誤號的錯誤，錯誤處理要實際測試。
3. FORMAT 樣式含中文會讓回應壞掉，屬於會讓用戶端停住的差異。
4. 搬遷測試要同時比對「有沒有報錯」和「結果的內容、位數、型別」。

## 下一篇

第 4 篇談中文排序：Babelfish 沒有 Chinese_Taiwan 定序。

## 系列導覽

- [第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)
- [第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改](/posts/babelfish-02-tsql-230-checkup/)
- **第 3 篇：不報錯才可怕：五個會悄悄不同的地方**（本篇）
- [第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)
- [第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）](/posts/babelfish-05-classic-sql-100-three-way/)
- [第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表](/posts/babelfish-06-pg-side-migration-checklist/)（系列完）
