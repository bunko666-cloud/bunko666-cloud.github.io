---
title: "用 UNLOGGED 資料表略過預寫日誌"
date: 2026-12-29T03:02:02+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "UNLOGGED", "資料表"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 REINDEX 重建索引，這一篇用 UNLOGGED 資料表略過預寫日誌。阿哲在交易裡用 CREATE UNLOGGED TABLE 建立示範資料表 import_stage，寫入三筆並查詢，再用 d 看到第一行寫著 Unlogged table。接著建立普通的示範資料表 import_log 和暫存表 import_check，用 dt 加號看到 Persistence 分別是 unlogged、permanent 和 temporary，pg_class 的 relpersistence 分別是 u、p 和 t，主鍵索引也是 u。ALTER TABLE SET LOGGED 把 import_stage 和它的索引改成 p，SET UNLOGGED 再改回 u，資料都還在。普通資料表用外鍵指向 UNLOGGED 資料表會失敗，暫存表不能改持續性，兩次都先設儲存點再回到儲存點。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 REINDEX 重建索引](/posts/pg-74-reindex/)

# 用 UNLOGGED 資料表略過預寫日誌

淑芬說：「上一篇用 REINDEX 重建索引。有些資料只是先放著整理，整理完就會轉到別的地方或丟掉，寫進去的時候還要每次都寫預寫日誌嗎。」

阿哲說：「可以不用。CREATE UNLOGGED TABLE 建立的資料表，寫入時略過預寫日誌，也就是 WAL。少寫一份日誌，大量寫入會比較快。」

老周說：「略過預寫日誌，代價是什麼。」

阿哲說：「資料庫如果當掉，或是沒有正常關機，重新啟動之後，UNLOGGED 資料表會被清空。預寫日誌是當掉之後用來把資料救回來的紀錄，沒有寫進去，就沒有辦法救回來。所以 UNLOGGED 資料表適合放可以重新產生的資料，例如匯入前先放的資料，或是可以重算的中間結果。」

淑芬說：「第五十七篇用暫存表先放中間結果。UNLOGGED 資料表和暫存表一樣嗎。」

阿哲說：「不一樣。暫存表只屬於建立它的那個連線，離開連線就不見了。UNLOGGED 資料表正常使用時會一直留著，關掉連線、正常關機再開，資料都還在。它和普通資料表的差別，是內容不寫進預寫日誌，所以當掉之後會被清空。另外，UNLOGGED 資料表不會複製到備援資料庫。」

老周說：「今天會重新啟動資料庫，看看當掉之後的樣子嗎。」

阿哲說：「不會。今天不重新啟動資料庫，當掉之後被清空這件事只用文字說明，沒有實際示範。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表都在交易裡建立，看完之後 ROLLBACK。」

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
CREATE UNLOGGED TABLE import_stage (row_no integer PRIMARY KEY, item text, qty integer, supplier text);
```

```
CREATE TABLE
```

阿哲說：「示範資料表 import_stage 用來先放匯入的進貨，有列號、品項、數量和供應商。列號設成主鍵。CREATE TABLE 中間加上 UNLOGGED，顯示 CREATE TABLE。」

```
INSERT INTO import_stage VALUES (1, '咖啡豆', 12, '山嵐茶行'), (2, '糖包', 30, '青山紙品'), (3, '紙杯', 40, '青山紙品');
```

```
INSERT 0 3
```

淑芬說：「寫入三筆，顯示 INSERT 0 3。」

```
SELECT row_no, item, qty, supplier FROM import_stage ORDER BY row_no;
```

```
 row_no |  item  | qty | supplier 
--------+--------+-----+----------
      1 | 咖啡豆 |  12 | 山嵐茶行
      2 | 糖包   |  30 | 青山紙品
      3 | 紙杯   |  40 | 青山紙品
(3 rows)
```

老周說：「三筆都在。咖啡豆 12 是山嵐茶行，糖包 30 和紙杯 40 是青山紙品。查詢的方式和普通資料表一樣。」

```
\d import_stage
```

```
        Unlogged table "public.import_stage"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 row_no   | integer |           | not null | 
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "import_stage_pkey" PRIMARY KEY, btree (row_no)
```

阿哲說：「第一行寫著 Unlogged table，表示這是 UNLOGGED 資料表。普通資料表的第一行只寫 Table。主鍵自動建立了索引 import_stage_pkey。」

```
CREATE TABLE import_log (row_no integer, item text, qty integer, supplier text);
```

```
CREATE TABLE
```

阿哲說：「再建立一張普通的示範資料表 import_log，欄位相同，沒有加上 UNLOGGED。」

```
INSERT INTO import_log SELECT * FROM import_stage;
```

```
INSERT 0 3
```

淑芬說：「把 import_stage 的三筆放進 import_log，顯示 INSERT 0 3。」

```
CREATE TEMP TABLE import_check (row_no integer, item text);
```

```
CREATE TABLE
```

阿哲說：「再建立一張暫存表 import_check，方便三種放在一起比較。暫存表本身第五十七篇已經講過，這裡只拿它的持續性來對照。」

```
\dt+
```

```
                                           List of tables
   Schema   |     Name     | Type  | Owner | Persistence | Access method |    Size    | Description 
------------+--------------+-------+-------+-------------+---------------+------------+-------------
 pg_temp_47 | import_check | table | box   | temporary   | heap          | 8192 bytes | 
 public     | import_log   | table | box   | permanent   | heap          | 16 kB      | 
 public     | import_stage | table | box   | unlogged    | heap          | 24 kB      | 
 public     | purchase     | table | box   | permanent   | heap          | 48 kB      | 
 public     | vendor       | table | box   | permanent   | heap          | 16 kB      | 
(5 rows)
```

老周說：「\dt 後面加一個加號，會多列出 Persistence 這一欄。import_check 在 pg_temp_47 這個 schema，Persistence 是 temporary。import_log、purchase 和 vendor 是 permanent。import_stage 是 unlogged。」

阿哲說：「暫存表放在自己的暫存 schema，只有建立它的連線看得到。UNLOGGED 資料表和普通資料表一樣放在 public，其他連線也看得到。」

```
SELECT relname, relpersistence, relkind FROM pg_class WHERE relname LIKE 'import%' ORDER BY relname;
```

```
      relname      | relpersistence | relkind 
-------------------+----------------+---------
 import_check      | t              | r
 import_log        | p              | r
 import_stage      | u              | r
 import_stage_pkey | u              | i
(4 rows)
```

阿哲說：「pg_class 的 relpersistence 用一個字母記錄持續性。import_check 是 t，代表 temporary。import_log 是 p，代表 permanent。import_stage 是 u，代表 unlogged。import_stage_pkey 的 relpersistence 也是 u，relkind 是 i，表示它是索引。」

```
\di+ import*
```

```
                                                List of indexes
 Schema |       Name        | Type  | Owner |    Table     | Persistence | Access method | Size  | Description 
--------+-------------------+-------+-------+--------------+-------------+---------------+-------+-------------
 public | import_stage_pkey | index | box   | import_stage | unlogged    | btree         | 24 kB | 
(1 row)
```

淑芬說：「\di 後面加一個加號，也有 Persistence 這一欄。import_stage_pkey 是 unlogged。資料表是 UNLOGGED 時，它的索引也跟著是 unlogged。」

```
ALTER TABLE import_stage SET LOGGED;
```

```
ALTER TABLE
```

阿哲說：「把這張 UNLOGGED 資料表改成普通資料表。這個指令在交易裡可以執行，顯示 ALTER TABLE。」

```
SELECT relname, relpersistence, relkind FROM pg_class WHERE relname LIKE 'import%' ORDER BY relname;
```

```
      relname      | relpersistence | relkind 
-------------------+----------------+---------
 import_check      | t              | r
 import_log        | p              | r
 import_stage      | p              | r
 import_stage_pkey | p              | i
(4 rows)
```

老周說：「import_stage 從 u 變成 p，import_stage_pkey 也從 u 變成 p。」

```
\dt+ import*
```

```
                                           List of tables
   Schema   |     Name     | Type  | Owner | Persistence | Access method |    Size    | Description 
------------+--------------+-------+-------+-------------+---------------+------------+-------------
 pg_temp_47 | import_check | table | box   | temporary   | heap          | 8192 bytes | 
 public     | import_log   | table | box   | permanent   | heap          | 16 kB      | 
 public     | import_stage | table | box   | permanent   | heap          | 16 kB      | 
(3 rows)
```

淑芬說：「import_stage 的 Persistence 變成 permanent。大小從剛才的 24 kB 變成 16 kB。」

阿哲說：「改成 LOGGED 時，PostgreSQL 會把整張表重新寫一份，並且寫進預寫日誌，所以大小也可能跟著改變。」

```
ALTER TABLE import_stage SET UNLOGGED;
```

```
ALTER TABLE
```

阿哲說：「再改回 UNLOGGED 資料表，顯示 ALTER TABLE。」

```
SELECT relname, relpersistence, relkind FROM pg_class WHERE relname LIKE 'import%' ORDER BY relname;
```

```
      relname      | relpersistence | relkind 
-------------------+----------------+---------
 import_check      | t              | r
 import_log        | p              | r
 import_stage      | u              | r
 import_stage_pkey | u              | i
(4 rows)
```

老周說：「import_stage 和 import_stage_pkey 又都變回 u。」

```
SELECT row_no, item, qty, supplier FROM import_stage ORDER BY row_no;
```

```
 row_no |  item  | qty | supplier 
--------+--------+-----+----------
      1 | 咖啡豆 |  12 | 山嵐茶行
      2 | 糖包   |  30 | 青山紙品
      3 | 紙杯   |  40 | 青山紙品
(3 rows)
```

淑芬說：「改來改去之後，三筆資料都還在。」

```
SAVEPOINT before_fkey;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點 before_fkey。」

```
ALTER TABLE import_log ADD CONSTRAINT import_log_row_fkey FOREIGN KEY (row_no) REFERENCES import_stage (row_no);
```

```
ERROR:  constraints on permanent tables may reference only permanent tables
```

老周說：「想讓普通資料表 import_log 用外鍵指向 UNLOGGED 資料表 import_stage，失敗了。錯誤寫著 constraints on permanent tables may reference only permanent tables。提示變成 island_light=!>，表示交易裡有錯誤。」

```
ROLLBACK TO SAVEPOINT before_fkey;
```

```
ROLLBACK
```

阿哲說：「回到儲存點，提示回到 island_light=*>，交易可以繼續。」

```
SAVEPOINT before_temp;
```

```
SAVEPOINT
```

阿哲說：「再設一個儲存點 before_temp。」

```
ALTER TABLE import_check SET LOGGED;
```

```
ERROR:  cannot change logged status of table "import_check" because it is temporary
```

淑芬說：「暫存表不能改持續性。錯誤寫著 cannot change logged status of table，後面寫著 because it is temporary。」

```
ROLLBACK TO SAVEPOINT before_temp;
```

```
ROLLBACK
```

阿哲說：「再回到儲存點。」

```
SELECT relname, relpersistence FROM pg_class WHERE relname IN ('purchase', 'vendor') ORDER BY relname;
```

```
 relname  | relpersistence 
----------+----------------
 purchase | p
 vendor   | p
(2 rows)
```

老周說：「purchase 和 vendor 的 relpersistence 都是 p，仍是普通資料表。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「示範資料表 import_stage、import_log 和 import_check 都退回。」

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

阿哲說：「沒有序號。」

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

阿哲說：「好。今天看到用 UNLOGGED 資料表略過預寫日誌。CREATE UNLOGGED TABLE 建立的 import_stage，第一行寫著 Unlogged table。三種資料表放在一起比較，Persistence 分別是 unlogged、permanent 和 temporary，relpersistence 分別是 u、p 和 t，import_stage 的主鍵索引也是 u。ALTER TABLE SET LOGGED 在交易裡可以把 import_stage 和它的索引改成 p，SET UNLOGGED 再改回 u，三筆資料都還在。普通資料表用外鍵指向 UNLOGGED 資料表會失敗，錯誤寫著 may reference only permanent tables。暫存表不能改持續性，錯誤寫著 because it is temporary。資料庫當掉之後 UNLOGGED 資料表會被清空，這一次沒有重新啟動資料庫，所以沒有示範。」

下面是實際在終端機跑過的畫面。

![第九十一篇終端機畫面：用 UNLOGGED 資料表略過預寫日誌](/images/posts/pg-75-unlogged/terminal.png)
