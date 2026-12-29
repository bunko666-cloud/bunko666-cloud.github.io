---
title: "用 quote_ident 和 parse_ident 處理含空白與大寫的資料表名稱"
date: 2026-12-29T08:48:19+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "識別字", "quote_ident", "parse_ident"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 starts_with 找出舊商品編碼並以 overlay 更換，這一篇用 quote_ident 為需要保留的資料表或欄位名稱加上雙引號，再用 parse_ident 把完整名稱拆成各個部分。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 starts_with 找出舊商品編碼並以 overlay 更換](/posts/pg-161-starts-with-overlay/)

# 用 quote_ident 和 parse_ident 處理含空白與大寫的資料表名稱

淑芬說：「有些匯入資料的名稱有大寫字母或空白，寫查詢時要怎麼稱呼這些資料表。」

阿哲說：「quote_ident 會在需要時替名稱加上雙引號，parse_ident 則可以把包含結構描述的完整名稱拆開。」

老周說：「我們用幾種示範名稱試試看。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

```
psql -d island_light
```

老周說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。」

```
BEGIN;
```

阿哲說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE ident_demo (
 id integer PRIMARY KEY,
 label text
);
```

老周說：「建立示範表，存放幾種名稱。」

```
CREATE TABLE
```

```
INSERT INTO ident_demo VALUES
 (1,'stock'),
 (2,'Stock'),
 (3,'Monthly Stock'),
 (4,'select'),
 (5,'庫存');
```

淑芬說：「放入小寫、大寫、含空白、保留字和中文名稱。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT id, label, quote_ident(label) AS quoted
FROM ident_demo ORDER BY id;
```

老周說：「看看 quote_ident 如何處理這些名稱。」

```
 id |     label     |     quoted      
----+---------------+-----------------
  1 | stock         | stock
  2 | Stock         | "Stock"
  3 | Monthly Stock | "Monthly Stock"
  4 | select        | "select"
  5 | 庫存          | "庫存"
(5 rows)
```

淑芬說：「小寫的 stock 不需要加引號，其他四個名稱都被加上雙引號。」

```
SELECT parse_ident('public.Stock') AS unquoted,
 parse_ident('public."Stock"') AS quoted,
 parse_ident('public."Monthly.Stock"') AS dotted;
```

阿哲說：「用 parse_ident 拆開三種完整名稱。」

```
    unquoted    |     quoted     |         dotted         
----------------+----------------+------------------------
 {public,stock} | {public,Stock} | {public,Monthly.Stock}
(1 row)
```

老周說：「沒有加引號的 Stock 變成小寫 stock，加了引號則保留大寫。引號內的 Monthly.Stock 雖然有句點，仍是一個完整的名稱。」

```
CREATE TABLE "Monthly Stock" (
 id integer PRIMARY KEY,
 item text
);
```

淑芬說：「實際建立一個保留大寫和空白的資料表。」

```
CREATE TABLE
```

```
INSERT INTO "Monthly Stock" VALUES (1,'咖啡豆'),(2,'茶包');
```

阿哲說：「放入咖啡豆和茶包兩筆示範資料。」

```
INSERT 0 2
```

老周說：「回覆 INSERT 0 2。」

```
SELECT parse_ident(table_schema || '.' || quote_ident(table_name)) AS name_parts
FROM information_schema.tables
WHERE table_schema = 'public' AND table_name = 'Monthly Stock';
```

淑芬說：「從資料庫的資料表資訊取出名稱，組合成完整名稱後再拆開。」

```
        name_parts        
--------------------------
 {public,"Monthly Stock"}
(1 row)
```

阿哲說：「拆開後是 public 和 Monthly Stock 兩部分。」

```
SELECT parse_ident('public."Monthly Stock"', true) AS strict_parse,
 parse_ident('public."Monthly Stock" WHERE id = 1', false) AS loose_parse;
```

老周說：「比較名稱後面還有其他文字時，非嚴格模式的解析結果。」

```
       strict_parse       |       loose_parse        
--------------------------+--------------------------
 {public,"Monthly Stock"} | {public,"Monthly Stock"}
(1 row)
```

淑芬說：「第二個參數設為 false 時，parse_ident 會忽略完整名稱後面的 WHERE 條件，只取出前面的兩個名稱。預設是 true，要求整個字串只有名稱。」

```
SELECT format('SELECT %I FROM %s', 'Stock Qty', 'public.' || quote_ident('Monthly Stock')) AS generated_sql,
 quote_ident('Shop"A') AS embedded_quote;
```

阿哲說：「用 format 組合一段查詢，再看看名稱本身含有雙引號的情況。」

```
                 generated_sql                  | embedded_quote 
------------------------------------------------+----------------
 SELECT "Stock Qty" FROM public."Monthly Stock" | "Shop""A"
(1 row)
```

老周說：「組合出的查詢替欄位和資料表名稱加上了雙引號，目前只是顯示這段文字。名稱裡原有的雙引號會寫成兩個雙引號。」

```
SELECT id, item FROM "Monthly Stock" ORDER BY id;
```

淑芬說：「直接用加上雙引號的名稱查詢這張示範表。」

```
 id |  item  
----+--------
  1 | 咖啡豆
  2 | 茶包
(2 rows)
```

阿哲說：「查到咖啡豆和茶包兩筆資料。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.ident_demo') IS NULL AS demo_removed,
 to_regclass('public."Monthly Stock"') IS NULL AS quoted_table_removed;
```

阿哲說：「確認兩張示範資料表。」

```
 demo_removed | quoted_table_removed 
--------------+----------------------
 t            | t
(1 row)
```

老周說：「兩項結果都是 t，兩張示範資料表已經不在了。」

```
\dt
```

淑芬說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只有 purchase 和 vendor。」

```
\di
```

老周說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

阿哲說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

淑芬說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

老周說：「看一下進貨。」

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(5 rows)
```

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

阿哲說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「以後遇到含有空白或大寫的名稱，就知道要保留雙引號，才不會找錯資料表。」

阿哲說：「新資料表如果都用簡單的小寫英文名稱，平常寫查詢會比較方便。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十八篇終端機畫面：用 quote_ident 和 parse_ident 處理含空白與大寫的資料表名稱](/images/posts/pg-162-quote-ident-parse-ident/terminal.png)
