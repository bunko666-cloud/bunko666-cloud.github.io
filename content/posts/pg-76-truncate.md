---
title: "用 TRUNCATE 清空資料表"
date: 2026-12-29T03:06:35+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "TRUNCATE", "資料表"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 UNLOGGED 資料表略過預寫日誌，這一篇用 TRUNCATE 清空資料表。阿哲在交易裡建立示範資料表 import_batch，寫入三筆後用 TRUNCATE 清空，顯示 TRUNCATE TABLE，不回報筆數；另一張示範資料表 import_check 用 DELETE FROM 清空，顯示 DELETE 3。import_batch 的批次列號是 IDENTITY，預設的 CONTINUE IDENTITY 在清空後接著編到 4，TRUNCATE 加上 RESTART IDENTITY 之後重新從 1 開始。有外鍵參照的 import_file 不能單獨 TRUNCATE，錯誤之後回到儲存點，改用 CASCADE 把 import_file_row 一起清空。交易裡的 TRUNCATE 回到儲存點後資料回來，最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 UNLOGGED 資料表略過預寫日誌](/posts/pg-75-unlogged/)

# 用 TRUNCATE 清空資料表

淑芬說：「上一篇用 UNLOGGED 資料表略過預寫日誌。匯入前先放資料的那張表，整理完之後要整張清空，一筆一筆刪很慢吧。」

阿哲說：「整張清空可以用 TRUNCATE。第三十篇用 DELETE 刪資料，DELETE 是一筆一筆處理符合條件的資料。TRUNCATE 不逐筆刪，而是直接把整張表的資料拿掉，資料很多的時候通常比較快。」

老周說：「那 TRUNCATE 和 DELETE 還有什麼不同。」

阿哲說：「今天在交易裡用示範資料表看幾件事。TRUNCATE 回報什麼，和 DELETE 回報什麼。有自動編號的欄位，清空之後編號怎麼接。有外鍵參照的資料表，能不能直接清空。還有交易裡的 TRUNCATE 能不能撤回。」

淑芬說：「今天會清空 purchase 和 vendor 嗎。」

阿哲說：「不會。只清空交易裡建立的示範資料表，看完之後 ROLLBACK。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「提示是 island_light=>，最後是大於號。」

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

淑芬說：「五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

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

```
BEGIN;
```

```
BEGIN
```

阿哲說：「開始交易，提示變成 island_light=*>，多了一顆星號。」

```
CREATE TABLE import_batch (batch_no integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY, item text, qty integer, supplier text);
```

```
CREATE TABLE
```

阿哲說：「示範資料表 import_batch 用來放一批匯入的進貨，有批次列號、品項、數量和供應商。批次列號寫成 GENERATED ALWAYS AS IDENTITY，由資料庫自己編號，並且設成主鍵。顯示 CREATE TABLE。」

```
INSERT INTO import_batch (item, qty, supplier) VALUES ('咖啡豆', 12, '山嵐茶行'), ('糖包', 30, '青山紙品'), ('紙杯', 40, '青山紙品');
```

```
INSERT 0 3
```

淑芬說：「寫入三筆，顯示 INSERT 0 3。」

```
SELECT batch_no, item, qty, supplier FROM import_batch ORDER BY batch_no;
```

```
 batch_no |  item  | qty | supplier 
----------+--------+-----+----------
        1 | 咖啡豆 |  12 | 山嵐茶行
        2 | 糖包   |  30 | 青山紙品
        3 | 紙杯   |  40 | 青山紙品
(3 rows)
```

老周說：「三筆都在。批次列號依序是 1、2、3。咖啡豆 12 是山嵐茶行，糖包 30 和紙杯 40 是青山紙品。」

```
TRUNCATE import_batch;
```

```
TRUNCATE TABLE
```

阿哲說：「TRUNCATE import_batch，顯示 TRUNCATE TABLE。後面沒有筆數。」

```
SELECT batch_no, item, qty, supplier FROM import_batch ORDER BY batch_no;
```

```
 batch_no | item | qty | supplier 
----------+------+-----+----------
(0 rows)
```

淑芬說：「0 rows，整張表都清空了。」

老周說：「資料表本身還在，只是裡面沒有資料了。」

```
CREATE TABLE import_check (check_no integer, item text, qty integer);
```

```
CREATE TABLE
```

阿哲說：「再建立一張示範資料表 import_check，用來和 DELETE 對照。」

```
INSERT INTO import_check VALUES (1, '咖啡豆', 12), (2, '糖包', 30), (3, '紙杯', 40);
```

```
INSERT 0 3
```

淑芬說：「寫入三筆，顯示 INSERT 0 3。」

```
DELETE FROM import_check;
```

```
DELETE 3
```

老周說：「DELETE FROM import_check 沒有加 WHERE，三筆都刪掉，顯示 DELETE 3。第三十篇看過，DELETE 後面的數字是刪掉的筆數。」

阿哲說：「這就是差別之一。DELETE 會回報刪掉幾筆，TRUNCATE 只顯示 TRUNCATE TABLE，不回報筆數。DELETE 可以加 WHERE 只刪一部分，TRUNCATE 不能加 WHERE，一次清空整張表。」

```
SELECT check_no, item, qty FROM import_check ORDER BY check_no;
```

```
 check_no | item | qty 
----------+------+-----
(0 rows)
```

淑芬說：「import_check 也是 0 rows。結果一樣是空的，只是回報的方式不同。」

```
INSERT INTO import_batch (item, qty, supplier) VALUES ('茶包', 28, '山嵐茶行');
```

```
INSERT 0 1
```

阿哲說：「回到 import_batch。剛才 TRUNCATE 之後，再寫入一筆茶包 28。」

```
SELECT batch_no, item, qty, supplier FROM import_batch ORDER BY batch_no;
```

```
 batch_no | item | qty | supplier 
----------+------+-----+----------
        4 | 茶包 |  28 | 山嵐茶行
(1 row)
```

老周說：「茶包這一筆的批次列號是 4，不是 1。清空之前已經用掉 1、2、3，預設不會從頭編號。」

阿哲說：「這是預設的 CONTINUE IDENTITY。TRUNCATE 清空資料，但編號接著往下。」

```
INSERT INTO import_batch (item, qty, supplier) VALUES ('攪拌棒', 80, '青山紙品'), ('糖包', 30, '青山紙品');
```

```
INSERT 0 2
```

淑芬說：「再寫入攪拌棒 80 和糖包 30，顯示 INSERT 0 2。」

```
TRUNCATE import_batch RESTART IDENTITY;
```

```
TRUNCATE TABLE
```

阿哲說：「這一次 TRUNCATE 後面加上 RESTART IDENTITY，顯示 TRUNCATE TABLE。」

```
INSERT INTO import_batch (item, qty, supplier) VALUES ('紙杯', 40, '青山紙品');
```

```
INSERT 0 1
```

阿哲說：「再寫入一筆紙杯 40。」

```
SELECT batch_no, item, qty, supplier FROM import_batch ORDER BY batch_no;
```

```
 batch_no | item | qty | supplier 
----------+------+-----+----------
        1 | 紙杯 |  40 | 青山紙品
(1 row)
```

老周說：「紙杯這一筆的批次列號是 1。RESTART IDENTITY 讓編號重新從 1 開始。」

```
CREATE TABLE import_file (file_no integer PRIMARY KEY, file_name text);
```

```
CREATE TABLE
```

阿哲說：「接著看外鍵。先建立示範資料表 import_file，放匯入的檔案，file_no 是主鍵。」

```
CREATE TABLE import_file_row (file_no integer REFERENCES import_file (file_no), row_no integer, item text);
```

```
CREATE TABLE
```

阿哲說：「再建立 import_file_row，放檔案裡的每一列，file_no 用外鍵指向 import_file。」

```
INSERT INTO import_file VALUES (1, '本週進貨.txt');
```

```
INSERT 0 1
```

淑芬說：「import_file 寫入一筆，檔名是本週進貨.txt。」

```
INSERT INTO import_file_row VALUES (1, 1, '咖啡豆'), (1, 2, '糖包');
```

```
INSERT 0 2
```

老周說：「import_file_row 寫入兩筆，都屬於 file_no 1，咖啡豆和糖包。」

```
SAVEPOINT before_truncate;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點 before_truncate。」

```
TRUNCATE import_file;
```

```
ERROR:  cannot truncate a table referenced in a foreign key constraint
DETAIL:  Table "import_file_row" references "import_file".
HINT:  Truncate table "import_file_row" at the same time, or use TRUNCATE ... CASCADE.
```

淑芬說：「TRUNCATE import_file 失敗了。錯誤寫著 cannot truncate a table referenced in a foreign key constraint。DETAIL 寫著 import_file_row 參照 import_file。提示變成 island_light=!>，表示交易裡有錯誤。」

阿哲說：「HINT 寫著可以把 import_file_row 一起清空，或是用 TRUNCATE 加上 CASCADE。如果只清空 import_file，import_file_row 裡的兩筆就會指向不存在的檔案，所以 PostgreSQL 不讓它單獨清空。」

```
ROLLBACK TO SAVEPOINT before_truncate;
```

```
ROLLBACK
```

阿哲說：「回到儲存點，提示回到 island_light=*>，交易可以繼續。」

```
TRUNCATE import_file CASCADE;
```

```
NOTICE:  truncate cascades to table "import_file_row"
TRUNCATE TABLE
```

阿哲說：「改用 TRUNCATE import_file CASCADE。先出現 NOTICE，寫著 truncate cascades to table，後面是 import_file_row，然後顯示 TRUNCATE TABLE。」

```
SELECT file_no, file_name FROM import_file;
```

```
 file_no | file_name 
---------+-----------
(0 rows)
```

老周說：「import_file 是 0 rows。」

```
SELECT file_no, row_no, item FROM import_file_row ORDER BY row_no;
```

```
 file_no | row_no | item 
---------+--------+------
(0 rows)
```

淑芬說：「import_file_row 也是 0 rows。CASCADE 把參照它的資料表一起清空了。」

```
SAVEPOINT before_clear;
```

```
SAVEPOINT
```

阿哲說：「再看 TRUNCATE 能不能撤回。設一個儲存點 before_clear。」

```
TRUNCATE import_batch;
```

```
TRUNCATE TABLE
```

阿哲說：「TRUNCATE import_batch，顯示 TRUNCATE TABLE。」

```
SELECT batch_no, item, qty, supplier FROM import_batch ORDER BY batch_no;
```

```
 batch_no | item | qty | supplier 
----------+------+-----+----------
(0 rows)
```

老周說：「import_batch 是 0 rows。」

```
ROLLBACK TO SAVEPOINT before_clear;
```

```
ROLLBACK
```

阿哲說：「回到儲存點 before_clear。」

```
SELECT batch_no, item, qty, supplier FROM import_batch ORDER BY batch_no;
```

```
 batch_no | item | qty | supplier 
----------+------+-----+----------
        1 | 紙杯 |  40 | 青山紙品
(1 row)
```

淑芬說：「紙杯 40 回來了，批次列號仍是 1。在交易裡做的 TRUNCATE 可以撤回。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「示範資料表 import_batch、import_check、import_file 和 import_file_row 都用 ROLLBACK 退回。」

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

老周說：「只剩 purchase 和 vendor。」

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

淑芬說：「進貨仍是五筆。」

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

老周說：「供應商仍是三家。」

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

阿哲說：「purchase 的欄位沒有變，索引仍是 purchase_qty_idx 和 purchase_supplier_idx，外鍵仍指向 vendor。」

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

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「沒有實體化檢視。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「沒有序號。import_batch 的 IDENTITY 欄位用的序號，也跟著 ROLLBACK 退回了。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「沒有函式和程序。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

阿哲說：「沒有觸發器。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

老周說：「沒有 domain。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「沒有自己建立的資料型別。」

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

阿哲說：「schema 只有 public。」

```
\dx
```

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「擴充仍只有 plpgsql。」

```
\du
```

```
                             List of roles
 Role name |                         Attributes                         
-----------+------------------------------------------------------------
 box       | 
 bunko     | 
 postgres  | Superuser, Create role, Create DB, Replication, Bypass RLS
 yuan      | 
```

阿哲說：「好。今天看到用 TRUNCATE 清空資料表。TRUNCATE import_batch 顯示 TRUNCATE TABLE，不回報筆數；DELETE FROM import_check 顯示 DELETE 3，回報刪掉的筆數。import_batch 的批次列號是 IDENTITY，預設 CONTINUE IDENTITY 在清空後接著編到 4，TRUNCATE 加上 RESTART IDENTITY 之後重新從 1 開始。import_file 被 import_file_row 用外鍵參照，單獨 TRUNCATE 會失敗，錯誤寫著 cannot truncate a table referenced in a foreign key constraint，回到儲存點後改用 CASCADE，兩張表一起清空。交易裡的 TRUNCATE 回到儲存點之後，紙杯 40 回來了。最後 ROLLBACK，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十二篇終端機畫面：用 TRUNCATE 清空資料表](/images/posts/pg-76-truncate/terminal.png)
