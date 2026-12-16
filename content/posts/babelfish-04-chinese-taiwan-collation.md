---
title: "不改程式，資料庫換得成嗎？（四）：中文排序——Babelfish 沒有 Chinese_Taiwan"
slug: "babelfish-04-chinese-taiwan-collation"
date: 2026-12-16T14:10:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "Rocky Linux", "中文排序", "定序", "ICU", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "台灣的報表常要照筆畫或注音排姓名，但 Babelfish 6.1.0 的 T-SQL 只有三種中文定序，都是拼音序，沒有 Chinese_Taiwan。這一篇實測：原本會報錯的狀態、PostgreSQL 其實有的 zh-Hant-TW ICU 定序為什麼從 T-SQL 用不到、在 sys schema 自建台灣定序之後筆畫序與注音序怎麼用，以及四個限制：不能當資料庫預設定序、fn_helpcollations 不列出、名稱寫 CI 但實際分大小寫、屬於需要留意的自訂物件。和真 SQL Server 2025（17.0.5075.4，x86_64）比對後：筆畫序的中文字順序相同；注音序的中文字只有「乾」和「干」的先後相反；三種中文排序裡，SQL Server 把拉丁字母排在中文前面，Babelfish 自建定序把拉丁字母排在中文後面；SQL Server 的 CI 不分大小寫，自建的非 _lvl2 版本分大小寫；SQL Server 可以把 Chinese_Taiwan_Stroke_CI_AS 當資料庫預設定序，Babelfish 不行。只做功能驗證，沒有做效能或空間量測。"
---

> **《Babelfish × SQL Server 搬遷》系列第 4 篇（共 6 篇）。** 系列首頁：[《Babelfish × SQL Server 搬遷》系列導覽](/posts/babelfish-series/)。
> 前一篇：[第 3 篇：不報錯才可怕——五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)。
> 相關課程：[《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。

## 名單印出來，順序全變了

阿哲的系統搬到 Babelfish 之後，大部分報表都對得上。直到人資拿著一份員工名單來找他：「以前這份名單是照筆畫排的，現在怎麼變成這樣？」

在台灣，很多名單習慣照筆畫或注音排序：姓「王」的排在前面還是後面，看的是用哪一種排法。原本的 SQL Server 可以用 `Chinese_Taiwan_Stroke_CI_AS`（筆畫）或 `Chinese_Taiwan_Bopomofo_CI_AS`（注音）指定。阿哲在 Babelfish 上照原樣執行，卻得到一個錯誤：這個定序不存在。

第 2 篇的體檢已經把 Chinese_Taiwan 定序列為「不支援」。這一篇接著往下查：Babelfish 到底有哪些中文排序？能不能補上台灣的筆畫序和注音序？補上之後有什麼限制？

> **先說明對照範圍：** 本篇 Babelfish 端的結果來自 Babelfish 6.1.0。台灣中文排序後來在真 SQL Server 2025 上用同樣的 24 筆樣本比對，結果在 §8。SQL Server 是 17.0.5075.4，Enterprise Developer Edition，x86_64。

## 先看結論（白話版）

1. **Babelfish 的 T-SQL 只有三種中文定序**，都是簡體中文的拼音序（`chinese_prc_ci_ai`、`chinese_prc_ci_as`、`chinese_prc_cs_as`）。沒有任何 Chinese_Taiwan 定序，也沒有筆畫序或注音序。
2. **預設排序不是台灣人習慣的順序**：不指定定序時，中文依 Unicode 碼位排列。用 Chinese_PRC_CI_AS 則是拼音序，而且拉丁字母排在中文後面。
3. **PostgreSQL 其實有台灣中文的排序規則**：ICU 的 `zh-Hant-TW` 預設就是筆畫序，注音序要用 `zh-Hant-TW-u-co-zhuyin`。但原本從 T-SQL 的 `COLLATE` 用不到它。
4. **可以補上**：由 PostgreSQL 端在 `sys` schema 建立同名的 ICU 定序之後，原本的 SQL Server 寫法 `ORDER BY … COLLATE Chinese_Taiwan_Stroke_CI_AS` 和欄位層級的 COLLATE 不用改寫就能用。排出來的順序和 PostgreSQL 的 zh-Hant-TW ICU 定序相同。
5. **但有限制**：不能當資料庫預設定序；`sys.fn_helpcollations()` 不會列出這些自建定序；名稱裡寫 CI（不分大小寫），實際卻分大小寫；而且它們是 PostgreSQL 目錄層級的自訂物件。

---

## 以下是實測細節

### 1. 測試環境

| 項目 | 版本／內容 |
|---|---|
| 作業系統 | Rocky Linux release 10.3 (Red Quartz) |
| 架構 | **aarch64（ARM64）**，Apple Silicon 上的虛擬機 |
| 核心 | 建置當天 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64） |
| Babelfish | Babelfish for PostgreSQL **6.1.0**（引擎 tag `BABEL_6_1_0__PG_18_4`），從原始碼編譯 |
| PostgreSQL | **18.4** |
| ICU | 74.2 |
| 定序設定 | 伺服器定序 `sql_latin1_general_cp1_ci_as`；測試資料庫定序 `bbf_unicode_cp1_ci_as`；migration_mode = multi-db |
| 用戶端 | PostgreSQL 端用 psql 經 5433；T-SQL 端用 go-sqlcmd v1.11.0 經 TDS 1433 |
| 對照組 | Microsoft SQL Server 2025 (RTM-CU11-GDR) **17.0.5075.4**，Developer Edition，Linux 容器，Ubuntu 24.04.5 LTS，**x86_64**；相容性層級 170 |

- 本篇**只做功能驗證，沒有做任何效能或空間量測**。
- 真 SQL Server 2025 只跑過《經典 SQL 一百題》，其中和定序有關的只有 Q05（大小寫），**沒有任何一題測中文排序**。本篇的台灣中文排序測試也沒有在 SQL Server 上跑過。
- **樣本**：24 筆 NVARCHAR(20)：筆畫少的字（一 乙 丁 七 人 八 九 十）、六個姓氏（張 陳 林 王 李 黃）、大小寫不同的拉丁字（apple Apple Zebra）、數字字串（123 9）、異體字（臺北 台北）、多字詞（阿里山）、同音不同形的字（乾 干）。

### 2. 原本的狀態：只有三種中文定序，都是拼音序

`sys.fn_helpcollations()` 共列出 141 個定序，名稱含 chinese 的只有 3 個：

~~~
chinese_prc_ci_ai|Chinese-PRC, case-insensitive, accent-insensitive, kanatype-insensitive, width-insensitive
chinese_prc_ci_as|Chinese-PRC, case-insensitive, accent-sensitive, kanatype-insensitive, width-insensitive
chinese_prc_cs_as|Chinese-PRC, case-sensitive, accent-sensitive, kanatype-insensitive, width-insensitive
~~~

> **一個容易誤判的地方：** fn_helpcollations 回傳的名稱是**小寫**。用 `WHERE name LIKE 'Chinese%'` 查會得到 0 列，看起來像「沒有中文定序」；改成 `LIKE 'chinese%'` 才看到這 3 列。第 2 篇提到 fn_helpcollations 回報中文定序數是 0，原因就在這裡，不是真的沒有中文定序。

在 PostgreSQL 目錄裡，這三個定序對應的 ICU locale：

| sys 定序 | ICU locale | deterministic |
|---|---|---|
| chinese_prc_ci_ai | zh-CN-u-ks-level1 | f |
| chinese_prc_ci_as | zh-CN-u-ks-level2 | f |
| chinese_prc_cs_as | zh-CN | t |

**沒有 Chinese_Taiwan 時的錯誤**（建立自訂定序之前）：

~~~sql
SELECT s FROM dbo.s2_zh ORDER BY s COLLATE Chinese_Taiwan_Stroke_CI_AS;
~~~

~~~
Msg 33557097, Level 16, State 1, Server BABELFISH, Line 1
collation "chinese_taiwan_stroke_ci_as" for encoding "UTF8" does not exist
~~~

Chinese_Taiwan_Bopomofo_CI_AS、Chinese_PRC_Stroke_CI_AS、欄位層級的 COLLATE，以及 Chinese_Taiwan_Stroke_90_CI_AS，都是同樣的錯誤。

~~~sql
CREATE DATABASE s2_zhdb COLLATE Chinese_Taiwan_Stroke_CI_AS;
~~~

~~~
Msg 33557097, Level 16, State 1, Server BABELFISH, Line 1
"chinese_taiwan_stroke_ci_as" is not currently supported for database collation
~~~

**原本的排序**，T-SQL 預設（bbf_unicode_cp1_ci_as）：

~~~
123 9 apple Apple Zebra 一 丁 七 乙 九 乾 人 八 十 台北 干 張 李 林 王 臺北 阿里山 陳 黃
~~~

中文部分依 Unicode 碼位排列。

T-SQL `COLLATE Chinese_PRC_CI_AS`：

~~~
123 9 阿里山 八 陳 丁 干 黃 九 李 林 七 乾 人 十 台北 臺北 王 一 乙 張 apple Apple Zebra
~~~

這是拼音序，而且拉丁字母排在中文之後。

### 3. PostgreSQL 的 zh-Hant-TW-x-icu 存在，但原本從 T-SQL 用不到

PostgreSQL 自己的 pg_catalog 有 `"zh-Hant-TW-x-icu"`（ICU zh-Hant-TW）。在建立自訂定序之前，從 T-SQL 試用：

| T-SQL 寫法 | 結果 |
|---|---|
| `ORDER BY s COLLATE "zh-Hant-TW-x-icu"` | collation "zh-hant-tw-x-icu" for encoding "UTF8" does not exist |
| `COLLATE [zh-Hant-TW-x-icu]` | 同上 |
| `COLLATE zh-Hant-TW-x-icu`（不加引號） | collation "zh" for encoding "UTF8" does not exist |
| `COLLATE [zh-Hant-TW]` | collation "zh-hant-tw" for encoding "UTF8" does not exist |
| `COLLATE [zh_TW.utf8]` | collation "zh_tw.utf8" for encoding "UTF8" does not exist |
| CREATE TABLE 欄位 COLLATE，雙引號或方括號 | 同第一列 |
| `CREATE DATABASE … COLLATE [zh-Hant-TW-x-icu]` | "zh-hant-tw-x-icu" is not currently supported for database collation |
| CAST 後 COLLATE、比較時 COLLATE | 同第一列 |

從錯誤訊息看，Babelfish 會把定序名稱轉成小寫，而且只在它認得的定序裡找（T-SQL 定序放在 sys schema），所以 pg_catalog 裡大小寫混合的 `"zh-Hant-TW-x-icu"` 找不到。這是依錯誤訊息做的解釋，沒有查原始碼。不加引號時，錯誤訊息裡的名稱只剩 "zh"，看起來在第一個連字號被截斷。

### 4. PostgreSQL 端的參考排序

在 PostgreSQL 端用同樣的 24 筆樣本排出參考順序：

| 定序 | 順序 |
|---|---|
| "C"（碼位） | 123 9 Apple Zebra apple 一 丁 七 乙 九 乾 人 八 十 台北 干 張 李 林 王 臺北 阿里山 陳 黃 |
| zh-Hant-TW-x-icu | 123 9 一 乙 丁 七 九 人 八 十 干 王 台北 李 林 阿里山 乾 張 陳 黃 臺北 apple Apple Zebra |
| zh-Hant-x-icu | 同 zh-Hant-TW-x-icu |
| zh-Hant-TW-u-co-stroke、zh-Hant-u-co-stroke、zh-u-co-stroke | 同 zh-Hant-TW-x-icu（筆畫） |
| zh-Hant-TW-u-co-zhuyin、zh-u-co-zhuyin | 123 9 八 丁 台北 臺北 李 林 乾 干 黃 九 七 張 陳 十 人 阿里山 一 乙 王 apple Apple Zebra（注音） |
| zh-Hant-TW-u-co-bopomofo | 同 zh-Hant-TW-x-icu（筆畫） |
| zh-Hant-TW-u-co-pinyin、zh-Hans-CN-x-icu、zh-x-icu、sys.chinese_prc_ci_as、cs_as | 123 9 阿里山 八 陳 丁 干 黃 九 李 林 七 乾 人 十 台北 臺北 王 一 乙 張 apple Apple Zebra（拼音） |
| zh-Hant-TW-u-co-unihan | 123 9 一 丁 七 乙 九 乾 人 八 十 台北 干 張 李 林 王 臺北 阿里山 陳 黃 apple Apple Zebra（碼位序，拉丁字母在後） |
| libc zh_TW.utf8 | 同 T-SQL 預設 |
| sys.bbf_unicode_cp1_ci_as | 同 T-SQL 預設 |

結論：ICU 的 zh-Hant-TW 預設就是筆畫序；要注音序必須寫 `-u-co-zhuyin`。寫 `-u-co-bopomofo` 不會報錯，但排出來和筆畫序相同。這些變體都在交易內建立，最後 ROLLBACK。

### 5. 解法：在 sys schema 建立台灣 ICU 定序

在 PostgreSQL 端以超級使用者執行：

~~~sql
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '100MB';
CREATE COLLATION sys.chinese_taiwan_stroke_ci_as   (provider = icu, locale = 'zh-Hant-TW', deterministic = false);
CREATE COLLATION sys.chinese_taiwan_bopomofo_ci_as (provider = icu, locale = 'zh-Hant-TW-u-co-zhuyin', deterministic = false);
CREATE COLLATION sys."zh-hant-tw-x-icu"            (provider = icu, locale = 'zh-Hant-TW', deterministic = false);
-- 不分大小寫的版本
CREATE COLLATION sys.chinese_taiwan_stroke_ci_as_lvl2   (provider = icu, locale = 'zh-Hant-TW-u-ks-level2', deterministic = false);
CREATE COLLATION sys.chinese_taiwan_bopomofo_ci_as_lvl2 (provider = icu, locale = 'zh-Hant-TW-u-co-zhuyin-ks-level2', deterministic = false);
COMMIT;
~~~

建好後的 PostgreSQL 目錄：

~~~
 sys     | chinese_taiwan_bopomofo_ci_as      | zh-Hant-TW-u-co-zhuyin           | f
 sys     | chinese_taiwan_bopomofo_ci_as_lvl2 | zh-Hant-TW-u-co-zhuyin-ks-level2 | f
 sys     | chinese_taiwan_stroke_ci_as        | zh-Hant-TW                       | f
 sys     | chinese_taiwan_stroke_ci_as_lvl2   | zh-Hant-TW-u-ks-level2           | f
 sys     | zh-hant-tw-x-icu                   | zh-Hant-TW                       | f
~~~

名稱用全小寫，對應 Babelfish 把定序名稱轉成小寫的行為。

#### 5.1 建好之後的 T-SQL 結果

| 測試 | 結果 |
|---|---|
| `ORDER BY s COLLATE Chinese_Taiwan_Stroke_CI_AS` | 123 9 一 乙 丁 七 九 人 八 十 干 王 台北 李 林 阿里山 乾 張 陳 黃 臺北 apple Apple Zebra（和 PostgreSQL 的 zh-Hant-TW-x-icu 相同） |
| `ORDER BY s COLLATE Chinese_Taiwan_Bopomofo_CI_AS` | 123 9 八 丁 台北 臺北 李 林 乾 干 黃 九 七 張 陳 十 人 阿里山 一 乙 王 apple Apple Zebra（和 PostgreSQL 的 zhuyin 序相同） |
| `ORDER BY s COLLATE [zh-Hant-TW-x-icu]` | 同筆畫序 |
| 欄位 `s NVARCHAR(20) COLLATE Chinese_Taiwan_Stroke_CI_AS`，查詢不寫 COLLATE | 同筆畫序；sys.columns 顯示該欄的 collation_name = chinese_taiwan_stroke_ci_as |
| 欄位 COLLATE Chinese_Taiwan_Bopomofo_CI_AS，並在欄位上建索引 | 注音序，建索引成功 |
| WHERE `s COLLATE Chinese_Taiwan_Stroke_CI_AS > N'十'` | 14 列，依筆畫序 |
| GROUP BY 筆畫定序欄位 | 24 組，依筆畫序 |
| VARCHAR(20) 欄位 COLLATE Chinese_Taiwan_Stroke_CI_AS | 可用，筆畫序 |
| JOIN，兩邊分別是預設定序與筆畫定序欄位 | 24 列，依筆畫序輸出 |
| `N'apple' = N'APPLE'` 加上 COLLATE …_CI_AS_LVL2（筆畫、注音） | equal；排序和不加 _LVL2 相同 |

欄位層級 COLLATE 的例子：

~~~sql
CREATE TABLE dbo.w_tw (id INT, s NVARCHAR(20) COLLATE Chinese_Taiwan_Stroke_CI_AS);
INSERT dbo.w_tw SELECT id, s FROM dbo.w;
SELECT STRING_AGG(CAST(s AS NVARCHAR(MAX)), ' ') WITHIN GROUP (ORDER BY s, id) AS ord FROM dbo.w_tw;
~~~

~~~
ord
---
123 9 一 乙 丁 七 九 人 八 十 干 王 台北 李 林 阿里山 乾 張 陳 黃 臺北 apple Apple Zebra
~~~

所以原本的 SQL Server 寫法，在建好 sys 定序之後**不用改寫**就能用。但這只證明「和 PostgreSQL 的 ICU 排序相同」，**不證明「和 SQL Server 相同」**。

#### 5.2 另一種做法：PostgreSQL 端建表，從 T-SQL 查

在 PostgreSQL 端建一張表，欄位 s 用 pg_catalog 的 `"zh-Hant-TW-x-icu"`，從 T-SQL 查這張表並 `ORDER BY s`，可以得到筆畫序。但：

- 這張表**沒有登記**在 sys.tables／sys.objects：sys.tables 只列出 T-SQL 建的表，sys.objects 和 sys.columns 查這張表都是 0 列。
- text 欄直接輸出時，sqlcmd 顯示 `??`；`CAST(s AS NVARCHAR(20))` 之後才正常顯示台北、臺北。

這種做法可以用，但對 T-SQL 的目錄查詢不透明，不建議當主要做法。

### 6. 排序並排（24 筆）

| 位置 | 預設（bbf_unicode_cp1_ci_as） | Chinese_PRC_CI_AS | 台灣筆畫 Chinese_Taiwan_Stroke_CI_AS | 台灣注音 Chinese_Taiwan_Bopomofo_CI_AS |
|---|---|---|---|---|
| 1 | 123 | 123 | 123 | 123 |
| 2 | 9 | 9 | 9 | 9 |
| 3 | apple | 阿里山 | 一 | 八 |
| 4 | Apple | 八 | 乙 | 丁 |
| 5 | Zebra | 陳 | 丁 | 台北 |
| 6 | 一 | 丁 | 七 | 臺北 |
| 7 | 丁 | 干 | 九 | 李 |
| 8 | 七 | 黃 | 人 | 林 |
| 9 | 乙 | 九 | 八 | 乾 |
| 10 | 九 | 李 | 十 | 干 |
| 11 | 乾 | 林 | 干 | 黃 |
| 12 | 人 | 七 | 王 | 九 |
| 13 | 八 | 乾 | 台北 | 七 |
| 14 | 十 | 人 | 李 | 張 |
| 15 | 台北 | 十 | 林 | 陳 |
| 16 | 干 | 台北 | 阿里山 | 十 |
| 17 | 張 | 臺北 | 乾 | 人 |
| 18 | 李 | 王 | 張 | 阿里山 |
| 19 | 林 | 一 | 陳 | 一 |
| 20 | 王 | 乙 | 黃 | 乙 |
| 21 | 臺北 | 張 | 臺北 | 王 |
| 22 | 阿里山 | apple | apple | apple |
| 23 | 陳 | Apple | Apple | Apple |
| 24 | 黃 | Zebra | Zebra | Zebra |

T-SQL 端用 `[zh-Hant-TW-x-icu]` 排出的順序和筆畫欄逐列相同。

可以拿來當檢查點的差異：

- 筆畫序裡「台北」在第 13、「臺北」在第 21；注音序裡兩者相鄰，在第 5、6。
- 筆畫序裡「干」在「乾」前面；注音序裡「乾」在「干」前面。
- 三種中文排序都把拉丁字母排在中文後面；預設把拉丁字母排在中文前面。

### 7. 限制

| # | 限制 | 依據 |
|---|---|---|
| 1 | **不能當資料庫預設定序**：建好自訂定序之後，`CREATE DATABASE … COLLATE Chinese_Taiwan_Stroke_CI_AS` 仍然失敗，錯誤為 `"chinese_taiwan_stroke_ci_as" is not currently supported for database collation` | 實測 |
| 2 | **sys.fn_helpcollations() 不列出**自建的定序：名稱含 chinese 的仍然只有 3 個 | 實測 |
| 3 | fn_helpcollations 回傳的名稱是小寫，`LIKE 'Chinese%'` 會得到 0 列 | 實測 |
| 4 | **名稱寫 CI，實際分大小寫**：`N'apple' = N'APPLE' COLLATE Chinese_Taiwan_Stroke_CI_AS` 為 different；主鍵欄位同時接受 apple 和 APPLE（2 列） | 實測 |
| 5 | 要不分大小寫，用 _lvl2 版本（`-u-ks-level2`）：equal，排序不變 | 實測 |
| 6 | 升級或搬移後可能需要重建：這是 PostgreSQL 目錄層級的自訂物件 | 建議，沒有實際做過升級或還原測試 |
| 7 | 測試中由 PostgreSQL 端超級使用者建立 | 非超級使用者能不能在 sys 建定序，沒有測 |
| 8 | 和 SQL Server 的 Chinese_Taiwan_* 已用同樣 24 筆樣本比對，差異見 §8 | 實測 |

#### 7.1 大小寫：名稱和行為不一致

~~~sql
SELECT CASE WHEN N'apple' = N'APPLE' COLLATE Chinese_Taiwan_Stroke_CI_AS THEN 'equal' ELSE 'different' END AS case_cmp,
       CASE WHEN N'乾' = N'干' COLLATE Chinese_Taiwan_Stroke_CI_AS THEN 'equal' ELSE 'different' END AS gan_cmp;
~~~

~~~
case_cmp|gan_cmp
--------|-------
different|different
~~~

~~~sql
SELECT CASE WHEN N'apple' = N'APPLE' COLLATE Chinese_Taiwan_Stroke_CI_AS_LVL2 THEN 'equal' ELSE 'different' END AS stroke_lvl2_case,
       CASE WHEN N'apple' = N'APPLE' COLLATE Chinese_Taiwan_Bopomofo_CI_AS_LVL2 THEN 'equal' ELSE 'different' END AS bopo_lvl2_case,
       CASE WHEN N'apple' = N'APPLE' COLLATE Chinese_PRC_CI_AS THEN 'equal' ELSE 'different' END AS prc_ci_case;
~~~

~~~
stroke_lvl2_case|bopo_lvl2_case|prc_ci_case
----------------|--------------|-----------
equal|equal|equal
~~~

在注音定序下，乾和干在原版和 _LVL2 都是 different。

實測 SQL Server 2025：`Chinese_Taiwan_Stroke_CI_AS` 和 `Chinese_Taiwan_Bopomofo_CI_AS` 下，`N'apple' = N'APPLE'` 都是 equal。自建的非 _lvl2 版本是 different，_lvl2 才是 equal。主鍵方面，SQL Server 在兩種台灣定序下都拒絕 APPLE，錯誤 2627，表裡仍是 1 列；Babelfish 自建的非 _lvl2 筆畫定序主鍵會同時接受 apple 和 APPLE。

這是一個「悄悄不同」的例子：排序看起來對了，但唯一鍵和相等比較的行為可能不同。需要 SQL Server 的 CI 行為時，建議用 _lvl2；不過 _lvl2 用在主鍵或唯一鍵時，apple 和 APPLE 是否衝突，沒有測。

### 8. 和真 SQL Server 2025 比對

比對環境：Microsoft SQL Server 2025 (RTM-CU11-GDR)，17.0.5075.4，Enterprise Developer Edition，x86_64。伺服器與比對用資料庫的預設定序都是 `SQL_Latin1_General_CP1_CI_AS`。樣本與 §6 相同，共 24 筆。

| 定序 | SQL Server 2025 | Babelfish（§6） |
|---|---|---|
| 預設 | 123 9 apple Apple Zebra 一 丁 七 乙 九 乾 人 八 十 台北 干 張 李 林 王 臺北 阿里山 陳 黃 | 相同 |
| Chinese_PRC_CI_AS | 123 9 apple Apple Zebra 阿里山 八 陳 丁 干 黃 九 李 林 七 乾 人 十 台北 臺北 王 一 乙 張 | 中文字順序相同，但拉丁字母在中文後面：123 9 阿里山 … 張 apple Apple Zebra |
| Chinese_Taiwan_Stroke_CI_AS | 123 9 apple Apple Zebra 一 乙 丁 七 九 人 八 十 干 王 台北 李 林 阿里山 乾 張 陳 黃 臺北 | 中文字順序相同，但拉丁字母在中文後面：123 9 一 … 臺北 apple Apple Zebra |
| Chinese_Taiwan_Bopomofo_CI_AS | 123 9 apple Apple Zebra 八 丁 台北 臺北 李 林 干 乾 黃 九 七 張 陳 十 人 阿里山 一 乙 王 | 拉丁字母在中文後面，而且「乾」在「干」前面：… 李 林 乾 干 黃 … apple Apple Zebra |

逐項結果：

1. **預設排序相同。** 兩邊都是拉丁字母在中文前面，中文依碼位。
2. **筆畫序的中文字相同。** SQL Server 的 `Chinese_Taiwan_Stroke_CI_AS` 和 Babelfish 自建筆畫定序（ICU `zh-Hant-TW`）的中文字順序一致。「台北」在「臺北」前面，「干」在「乾」前面。
3. **注音序的中文字只差「乾」和「干」。** 台北／臺北兩邊都相鄰，而且台北在前。SQL Server 是「干」在「乾」前面，Babelfish 自建注音定序（ICU zhuyin）是「乾」在「干」前面。
4. **拉丁字母的位置不同。** 在 Chinese_PRC_CI_AS 和兩種 Chinese_Taiwan 定序下，SQL Server 都把 apple、Apple、Zebra 排在中文前面；Babelfish 這三種排序都把拉丁字母排在中文後面。
5. **大小寫。** SQL Server 兩種台灣定序下 apple = APPLE 為 equal，「乾」=「干」為 different。Babelfish 自建非 _lvl2 版本的 apple = APPLE 為 different；_lvl2 為 equal。SQL Server 兩種台灣定序的主鍵都拒絕 APPLE（錯誤 2627）。
6. **資料庫層級定序。** SQL Server 的 `CREATE DATABASE … COLLATE Chinese_Taiwan_Stroke_CI_AS` 成功，該資料庫不寫 COLLATE 的排序就是上面的筆畫序，拉丁字母在中文前面。Babelfish 這句仍然失敗。
7. **欄位層級 COLLATE 加索引。** SQL Server 上，欄位宣告 `COLLATE Chinese_Taiwan_Stroke_CI_AS` 或 `COLLATE Chinese_Taiwan_Bopomofo_CI_AS` 後建索引成功，`sys.columns` 看得到該欄的定序名稱，查詢不寫 COLLATE 時的順序與上表相同。Babelfish 欄位層級 COLLATE 與建索引也成功，但順序是拉丁字母在後的那一種。

### 9. 搬遷時的檢查

1. 從原始 SQL Server 盤點：資料庫、欄位、索引、ORDER BY、比較中有沒有 Chinese_Taiwan_*、*_Stroke_*、*_Bopomofo_*。
2. 在 Babelfish 上查 `SELECT name FROM sys.fn_helpcollations() WHERE name LIKE 'chinese%'`（注意小寫）。
3. 建好自建定序後，fn_helpcollations 看不到它們，要從 PostgreSQL 端查：

~~~sql
SELECT c.collname, c.colllocale, c.collisdeterministic
FROM pg_collation c JOIN pg_namespace n ON n.oid = c.collnamespace
WHERE n.nspname = 'sys' AND c.collname LIKE 'chinese%';
~~~

4. 用 §6 的 24 筆樣本排序，確認是筆畫序或注音序。
5. 用 apple 和 APPLE 檢查大小寫行為，決定用原版還是 _lvl2。
6. 升級或還原後，重跑第 2–5 步。

### 10. 本篇結論

1. Babelfish 6.1.0 的 T-SQL 原本只有三種中文定序，都是拼音序；沒有 Chinese_Taiwan。
2. 在 sys schema 建立台灣 ICU 定序後，原本的 Chinese_Taiwan_Stroke_CI_AS、Chinese_Taiwan_Bopomofo_CI_AS 寫法可以在 ORDER BY、欄位、WHERE、GROUP BY、JOIN 等地方使用，順序和 PostgreSQL 的 zh-Hant-TW ICU 定序相同。
3. 這不是「完全相容」：不能當資料庫預設定序、fn_helpcollations 不列出、名稱寫 CI 但分大小寫。和真 SQL Server 2025 比對後，筆畫序的中文字相同，注音序的「乾」「干」先後相反，拉丁字母在 SQL Server 排在中文前面、在 Babelfish 排在中文後面。

## 下一篇

第 5 篇把《經典 SQL 一百題》搬到 T-SQL，做 PostgreSQL、Babelfish、真 SQL Server 2025 的三方對照。

## 系列導覽

- [第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)
- [第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改](/posts/babelfish-02-tsql-230-checkup/)
- [第 3 篇：不報錯才可怕：五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)
- **第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan**（本篇）
- [第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）](/posts/babelfish-05-classic-sql-100-three-way/)
- [第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表](/posts/babelfish-06-pg-side-migration-checklist/)（系列完）
