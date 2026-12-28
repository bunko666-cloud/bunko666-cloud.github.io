---
title: "用複合型別把幾個欄位組成一個型別"
date: 2026-12-29T01:31:12+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "複合型別", "CREATE TYPE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用預存程序把一段操作收起來，這一篇用複合型別把幾個欄位組成一個型別。阿哲在交易裡用 CREATE TYPE 加上 AS，建立 purchase_pair，裡面有 item text 和 qty integer，用 dT 列出這個型別，用 d 看到它的兩個欄位。用 ROW 組成一個 purchase_pair 的值，顯示成括號包起來的一組，再用括號加上點號取出裡面的 item 和 qty。接著建立包含 supplier 的 purchase_line，建立新資料表 purchase_line_demo，line 這一欄用 purchase_line，從 purchase 放入五筆。查 line 時整組顯示在一起，用括號 line 加上點號取出欄位後，就像一般的欄位一樣分開顯示，也可以放在 WHERE 裡篩選。UPDATE 可以只改複合型別裡的 qty，INSERT 可以用括號包起來的文字放入一組值。取出不存在的欄位，或是把文字放進 qty，都會出現錯誤，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，兩個型別和新資料表都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用預存程序把一段操作收起來](/posts/pg-55-procedure/)

# 用複合型別把幾個欄位組成一個型別

淑芬說：「第六十五篇用 domain 自訂欄位型別，第六十六篇用 enum 限定欄位只能是列出的值。這兩種都是替一個欄位決定型別。如果想把幾個欄位合在一起，當成一個型別來用，可以嗎。」

老周說：「一筆進貨有品項和數量，有時候還會加上供應商。這幾個欄位常常一起出現，如果能收成一組，看起來會比較像一筆完整的紀錄。」

阿哲說：「可以。PostgreSQL 有複合型別，用 CREATE TYPE 加上 AS，括號裡列出幾個欄位和各自的型別。這樣幾個欄位就組成一個型別。之後可以把這個型別當成資料表的一欄，也可以用 ROW 組成一個值。」

淑芬說：「domain 和 enum 都是用 CREATE 建立的，複合型別也是嗎。」

阿哲說：「複合型別也是用 CREATE TYPE 建立，和 enum 一樣。差別在 enum 列出的是允許的值，複合型別列出的是裡面有哪些欄位。」

老周說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立型別和新資料表，看完之後 ROLLBACK，型別和新資料表都會退回。」

阿哲說：「先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

阿哲說：「先看一次 purchase，確認現在的資料。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

淑芬說：「五筆。咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

老周說：「也看一次 vendor。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「看看目前有哪些資料表。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

淑芬說：「只有 purchase 和 vendor。」

阿哲說：「再用 \dT 看看目前有沒有自己建立的資料型別。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

老周說：「0 rows，目前沒有。」

阿哲說：「好。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「建立第一個複合型別。CREATE TYPE 後面寫型別名稱 purchase_pair，AS 後面用括號列出兩個欄位：item text 是品項，qty integer 是數量。」

```
CREATE TYPE purchase_pair AS (item text, qty integer);
```

```
CREATE TYPE
```

老周說：「回應是 CREATE TYPE，這個型別建立好了。」

阿哲說：「用 \dT 看看。」

```
\dT
```

```
          List of data types
 Schema |     Name      | Description 
--------+---------------+-------------
 public | purchase_pair | 
(1 row)
```

淑芬說：「列出一列，public 裡有 purchase_pair。」

阿哲說：「用 \d 加上型別名稱，可以看複合型別裡面有哪些欄位。」

```
\d purchase_pair
```

```
       Composite type "public.purchase_pair"
 Column |  Type   | Collation | Nullable | Default 
--------+---------+-----------+----------+---------
 item   | text    |           |          | 
 qty    | integer |           |          | 
```

老周說：「標題寫著 Composite type，複合型別。下面列出 item 是 text，qty 是 integer，看起來就像一張資料表的欄位清單。」

阿哲說：「對，複合型別的定義就是一組欄位。接著做一個這個型別的值。ROW 後面用括號放入糖包和 30，再用兩個冒號轉成 purchase_pair。」

```
SELECT ROW('糖包', 30)::purchase_pair AS pair;
```

```
   pair    
-----------
 (糖包,30)
(1 row)
```

淑芬說：「結果是括號包起來的糖包和 30，中間用逗號分開。一整組放在 pair 這一欄裡。」

阿哲說：「要取出裡面的欄位，就把整個值用括號包起來，後面加上點號和欄位名稱。這裡把 ROW 轉成的值包起來，分別取出 item 和 qty。」

```
SELECT (ROW('糖包', 30)::purchase_pair).item AS item, (ROW('糖包', 30)::purchase_pair).qty AS qty;
```

```
 item | qty 
------+-----
 糖包 |  30
(1 row)
```

老周說：「item 是糖包，qty 是 30，兩個欄位分開顯示了。」

淑芬說：「也可以從資料表的欄位組成複合型別的值嗎。」

阿哲說：「可以。ROW 裡放入 purchase 的 item 和 qty，再轉成 purchase_pair，每一筆都會組成一組。」

```
SELECT item, qty, ROW(item, qty)::purchase_pair AS pair FROM purchase ORDER BY item;
```

```
  item  | qty |    pair     
--------+-----+-------------
 咖啡豆 |  12 | (咖啡豆,12)
 攪拌棒 |  80 | (攪拌棒,80)
 糖包   |  30 | (糖包,30)
 紙杯   |  40 | (紙杯,40)
 茶包   |  28 | (茶包,28)
(5 rows)
```

淑芬說：「五筆都多了一欄 pair，每一欄是該筆的品項和數量組成的一組。」

阿哲說：「再建立一個複合型別 purchase_line，這次多放一個 supplier，裡面有 item、qty 和 supplier 三個欄位。」

```
CREATE TYPE purchase_line AS (item text, qty integer, supplier text);
```

```
CREATE TYPE
```

老周說：「也是 CREATE TYPE。」

阿哲說：「用 \d 看看 purchase_line。」

```
\d purchase_line
```

```
        Composite type "public.purchase_line"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
```

淑芬說：「三個欄位，item 是 text，qty 是 integer，supplier 是 text。」

阿哲說：「建立一張新資料表 purchase_line_demo。line_no 是 integer，當作這一筆的編號；line 這一欄的型別用 purchase_line，所以這一欄裡放的是一整組。」

```
CREATE TABLE purchase_line_demo (line_no integer, line purchase_line);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「看看這張新資料表的結構。」

```
\d purchase_line_demo
```

```
            Table "public.purchase_line_demo"
 Column  |     Type      | Collation | Nullable | Default 
---------+---------------+-----------+----------+---------
 line_no | integer       |           |          | 
 line    | purchase_line |           |          | 
```

淑芬說：「line 的 Type 寫著 purchase_line，就是剛剛建立的複合型別。」

阿哲說：「從 purchase 把五筆放進去。row_number 依 item 順序給每一筆一個編號，ROW 把 item、qty、supplier 組成一組，轉成 purchase_line 放進 line。」

```
INSERT INTO purchase_line_demo SELECT row_number() OVER (ORDER BY item), ROW(item, qty, supplier)::purchase_line FROM purchase;
```

```
INSERT 0 5
```

老周說：「INSERT 0 5，寫入五筆。」

阿哲說：「查一下 purchase_line_demo。」

```
SELECT line_no, line FROM purchase_line_demo ORDER BY line_no;
```

```
 line_no |         line         
---------+----------------------
       1 | (咖啡豆,12,山嵐茶行)
       2 | (攪拌棒,80,青山紙品)
       3 | (糖包,30,青山紙品)
       4 | (紙杯,40,青山紙品)
       5 | (茶包,28,山嵐茶行)
(5 rows)
```

淑芬說：「五筆。line 這一欄每一列都是括號包起來的一組，例如第一筆是咖啡豆、12、山嵐茶行。」

阿哲說：「用括號把 line 包起來，後面加上點號，就能把裡面的欄位分開取出。」

```
SELECT line_no, (line).item, (line).qty, (line).supplier FROM purchase_line_demo ORDER BY line_no;
```

```
 line_no |  item  | qty | supplier 
---------+--------+-----+----------
       1 | 咖啡豆 |  12 | 山嵐茶行
       2 | 攪拌棒 |  80 | 青山紙品
       3 | 糖包   |  30 | 青山紙品
       4 | 紙杯   |  40 | 青山紙品
       5 | 茶包   |  28 | 山嵐茶行
(5 rows)
```

老周說：「line_no 後面，item、qty、supplier 分成三欄顯示，和 purchase 的內容一樣。」

淑芬說：「括號不能省略嗎。」

阿哲說：「在這裡要加上括號。如果不加括號，點號前面的名稱會被當成資料表的名稱，所以取出複合型別裡的欄位時，要把複合型別的值用括號包起來。」

阿哲說：「取出來的欄位也可以放在 WHERE 裡。找出 supplier 是山嵐茶行的，只顯示 item 和 qty。」

```
SELECT (line).item AS item, (line).qty AS qty FROM purchase_line_demo WHERE (line).supplier = '山嵐茶行' ORDER BY line_no;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 茶包   |  28
(2 rows)
```

淑芬說：「兩筆，咖啡豆 12 和茶包 28，都是山嵐茶行的。」

阿哲說：「也可以只改複合型別裡的一個欄位。把 item 是糖包的那一筆，qty 加上 5。SET 後面寫 line.qty，這裡是要被修改的欄位，不用加括號；等號右邊讀出原本的 qty，寫成括號 line 加上點號 qty。」

```
UPDATE purchase_line_demo SET line.qty = (line).qty + 5 WHERE (line).item = '糖包';
```

```
UPDATE 1
```

老周說：「UPDATE 1，改了一筆。」

阿哲說：「再查一次。」

```
SELECT line_no, line FROM purchase_line_demo ORDER BY line_no;
```

```
 line_no |         line         
---------+----------------------
       1 | (咖啡豆,12,山嵐茶行)
       2 | (攪拌棒,80,青山紙品)
       3 | (糖包,35,青山紙品)
       4 | (紙杯,40,青山紙品)
       5 | (茶包,28,山嵐茶行)
(5 rows)
```

淑芬說：「第三筆糖包的 qty 從 30 變成 35，同一組裡的糖包和青山紙品沒有變。」

阿哲說：「新增一筆時，也可以直接用括號包起來的文字寫出一組值。新增編號 6，內容是奶精、6、青山紙品。」

```
INSERT INTO purchase_line_demo VALUES (6, ('奶精', 6, '青山紙品'));
```

```
INSERT 0 1
```

老周說：「INSERT 0 1，新增了一筆。」

阿哲說：「再查一次。」

```
SELECT line_no, line FROM purchase_line_demo ORDER BY line_no;
```

```
 line_no |         line         
---------+----------------------
       1 | (咖啡豆,12,山嵐茶行)
       2 | (攪拌棒,80,青山紙品)
       3 | (糖包,35,青山紙品)
       4 | (紙杯,40,青山紙品)
       5 | (茶包,28,山嵐茶行)
       6 | (奶精,6,青山紙品)
(6 rows)
```

淑芬說：「變成六筆，最後一筆是奶精、6、青山紙品。」

阿哲說：「用 \dT 看看現在有哪些自己建立的型別。」

```
\dT
```

```
          List of data types
 Schema |     Name      | Description 
--------+---------------+-------------
 public | purchase_line | 
 public | purchase_pair | 
(2 rows)
```

老周說：「兩列，purchase_line 和 purchase_pair。」

淑芬說：「如果取出一個不存在的欄位，會怎樣。」

阿哲說：「先設一個儲存點 before_missing_field，出錯之後可以回到這裡。然後試著取出 line 裡的 price。」

```
SAVEPOINT before_missing_field;
```

```
SAVEPOINT
```

```
SELECT (line).price FROM purchase_line_demo;
```

```
ERROR:  column "price" not found in data type purchase_line
LINE 1: SELECT (line).price FROM purchase_line_demo;
                ^
```

老周說：「出現錯誤，說在資料型別 purchase_line 裡找不到 price 這個欄位。提示從 island_light=*> 變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_missing_field;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*>。」

阿哲說：「再試一次值的型別不對的情況。先設儲存點 before_bad_qty，然後新增一筆，qty 的位置放入文字多。」

```
SAVEPOINT before_bad_qty;
```

```
SAVEPOINT
```

```
INSERT INTO purchase_line_demo VALUES (7, ROW('茶包', '多', '山嵐茶行')::purchase_line);
```

```
ERROR:  invalid input syntax for type integer: "多"
LINE 1: ...ERT INTO purchase_line_demo VALUES (7, ROW('茶包', '多', '山...
                                                              ^
```

老周說：「出現錯誤，說文字多不能轉成 integer。qty 在 purchase_line 裡是 integer，所以放不進去。提示又變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_bad_qty;
```

```
ROLLBACK
```

淑芬說：「又回到 island_light=*>。」

阿哲說：「看完了，退回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，已經不在交易裡了。」

阿哲說：「看看自己建立的型別還在不在。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

老周說：「0 rows，purchase_pair 和 purchase_line 都退回了。」

阿哲說：「看看資料表。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

淑芬說：「只有 purchase 和 vendor，purchase_line_demo 也退回了。」

阿哲說：「再看一次 purchase。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

老周說：「還是五筆，糖包還是 30，剛剛在新資料表裡改成 35 的那一筆沒有影響到 purchase。」

阿哲說：「再看一次 vendor。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「還是三家。」

阿哲說：「看看 purchase 的結構。」

```
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「欄位和索引都和開始時一樣。」

阿哲說：「看看索引。」

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

阿哲說：「看看檢視。」

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

阿哲說：「看看實體化檢視。」

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「看看序號。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「看看函式和程序。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「看看觸發器。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

老周說：「看看 domain。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

阿哲說：「最後看看 schema。」

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
(1 row)
```

老周說：「沒有實體化檢視，沒有序號，沒有函式和程序，沒有觸發器，沒有 domain，schema 只有 public。前面 \dT 也看到沒有自己建立的型別。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 CREATE TYPE 加上 AS，可以把幾個欄位組成一個複合型別。purchase_pair 有 item 和 qty，purchase_line 多了 supplier。用 \d 加上型別名稱，可以看到裡面的欄位。用 ROW 可以組成一個複合型別的值，顯示時是括號包起來、用逗號分開的一組。複合型別可以當成資料表的一欄，取出裡面的欄位時，要把複合型別的值用括號包起來，後面加上點號和欄位名稱。取出來的欄位可以放在 WHERE 裡，UPDATE 也可以只改其中一個欄位。取出不存在的欄位，或是放入型別不對的值，都會出現錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十二篇終端機畫面：用複合型別把幾個欄位組成一個型別](/images/posts/pg-56-composite/terminal.png)

