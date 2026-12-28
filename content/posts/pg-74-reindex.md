---
title: "用 REINDEX 重建索引"
date: 2026-12-29T02:56:35+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "REINDEX", "索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用唯一索引避免重複的值，這一篇用 REINDEX 重建索引。阿哲在交易裡建立示範資料表 stock_move，寫入 20000 筆，建立兩個索引，大小是 160 kB 和 152 kB。把每一筆都更新一次之後，兩個索引變成 312 kB 和 296 kB。刪到剩 2000 筆之後，索引的大小沒有變。REINDEX INDEX 重建其中一個索引，它變成 288 kB，檔案編號也換了。REINDEX TABLE 重建整張表的索引，另一個索引也變成 288 kB。這一次重建後沒有回到一開始的大小。REINDEX CONCURRENTLY 在交易裡執行會失敗，錯誤寫著 cannot run inside a transaction block。重建不存在的索引，錯誤寫著 does not exist。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用唯一索引避免重複的值](/posts/pg-73-unique-index/)

# 用 REINDEX 重建索引

淑芬說：「上一篇用唯一索引避免重複的值。索引建好之後，資料一直更新、刪除，索引會不會愈來愈佔空間。」

阿哲說：「會。更新和刪除留下的舊項目，不會讓索引檔案自己縮小。REINDEX 可以重建索引，用資料表裡目前的內容重新整理一份。」

老周說：「重建之後，索引的名字會變嗎。」

阿哲說：「不會。名字、定義和它服務的查詢都不變，換掉的是裡面的內容和存放的檔案。今天會看 REINDEX INDEX 重建一個索引，REINDEX TABLE 重建一張表上的所有索引，並用 \di+ 看重建前後的大小。」

淑芬說：「今天會重建 purchase 和 vendor 的索引嗎。」

阿哲說：「不會。示範資料表和示範索引都在交易裡建立，只重建示範索引，看完之後 ROLLBACK。」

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
CREATE TABLE stock_move (move_id integer, item text, qty integer, moved_on date);
```

```
CREATE TABLE
```

阿哲說：「示範資料表 stock_move 記庫存異動，有異動編號、品項、數量和異動日期。」

```
INSERT INTO stock_move SELECT g, (ARRAY['咖啡豆','茶包','糖包','紙杯','攪拌棒'])[1 + g % 5],
  1 + g % 50, date '2026-01-01' + (g % 300) FROM generate_series(1, 20000) g;
```

```
INSERT 0 20000
```

淑芬說：「寫入 20000 筆，顯示 INSERT 0 20000。」

```
SELECT count(*) FROM stock_move;
```

```
 count 
-------
 20000
(1 row)
```

老周說：「數一下，20000 筆。」

```
CREATE INDEX stock_move_item_idx ON stock_move (item);
```

```
CREATE INDEX
```

阿哲說：「在 item 上建立索引 stock_move_item_idx。」

```
CREATE INDEX stock_move_moved_on_idx ON stock_move (moved_on);
```

```
CREATE INDEX
```

阿哲說：「再在 moved_on 上建立索引 stock_move_moved_on_idx。」

```
\di+ stock_move*
```

```
                                                  List of indexes
 Schema |          Name           | Type  | Owner |   Table    | Persistence | Access method |  Size  | Description 
--------+-------------------------+-------+-------+------------+-------------+---------------+--------+-------------
 public | stock_move_item_idx     | index | box   | stock_move | permanent   | btree         | 160 kB | 
 public | stock_move_moved_on_idx | index | box   | stock_move | permanent   | btree         | 152 kB | 
(2 rows)
```

淑芬說：「兩個示範索引都在。stock_move_item_idx 是 160 kB，stock_move_moved_on_idx 是 152 kB。\di 後面加一個加號，會多列出大小。」

```
SELECT relname, pg_relation_filenode(oid) AS filenode FROM pg_class WHERE relname LIKE 'stock_move%idx' ORDER BY relname;
```

```
         relname         | filenode 
-------------------------+----------
 stock_move_item_idx     |    21983
 stock_move_moved_on_idx |    21984
(2 rows)
```

老周說：「pg_relation_filenode 查出索引實際存放的檔案編號。stock_move_item_idx 是 21983，stock_move_moved_on_idx 是 21984。」

```
UPDATE stock_move SET item = item;
```

```
UPDATE 20000
```

阿哲說：「把 20000 筆都更新一次，SET item = item，品項的值沒有改變，顯示 UPDATE 20000。」

```
\di+ stock_move*
```

```
                                                  List of indexes
 Schema |          Name           | Type  | Owner |   Table    | Persistence | Access method |  Size  | Description 
--------+-------------------------+-------+-------+------------+-------------+---------------+--------+-------------
 public | stock_move_item_idx     | index | box   | stock_move | permanent   | btree         | 312 kB | 
 public | stock_move_moved_on_idx | index | box   | stock_move | permanent   | btree         | 296 kB | 
(2 rows)
```

淑芬說：「品項的值雖然沒變，兩個索引都變大了。stock_move_item_idx 從 160 kB 變成 312 kB，stock_move_moved_on_idx 從 152 kB 變成 296 kB。」

阿哲說：「PostgreSQL 更新一列時，會留下新的版本。因為改到的是 item，而 item 上有索引，這次更新不能只改資料表本身，兩個索引都會替新版本加上項目。舊版本的項目暫時還留在索引裡，所以索引變大了。」

```
DELETE FROM stock_move WHERE move_id > 2000;
```

```
DELETE 18000
```

阿哲說：「再刪掉 move_id 大於 2000 的資料，顯示 DELETE 18000。」

```
SELECT count(*) FROM stock_move;
```

```
 count 
-------
  2000
(1 row)
```

老周說：「剩下 2000 筆。」

```
\di+ stock_move*
```

```
                                                  List of indexes
 Schema |          Name           | Type  | Owner |   Table    | Persistence | Access method |  Size  | Description 
--------+-------------------------+-------+-------+------------+-------------+---------------+--------+-------------
 public | stock_move_item_idx     | index | box   | stock_move | permanent   | btree         | 312 kB | 
 public | stock_move_moved_on_idx | index | box   | stock_move | permanent   | btree         | 296 kB | 
(2 rows)
```

淑芬說：「只剩 2000 筆，兩個索引的大小卻沒有變，還是 312 kB 和 296 kB。」

阿哲說：「刪除之後，索引佔用的空間不會自己還回去。刪掉的列和更新留下的舊版本，要等之後清理時才會處理，索引檔案也不會因此自動縮小。」

```
SELECT relname, pg_relation_filenode(oid) AS filenode FROM pg_class WHERE relname LIKE 'stock_move%idx' ORDER BY relname;
```

```
         relname         | filenode 
-------------------------+----------
 stock_move_item_idx     |    21983
 stock_move_moved_on_idx |    21984
(2 rows)
```

老周說：「檔案編號也沒有變，還是 21983 和 21984。更新和刪除都沒有換掉索引的檔案。」

```
REINDEX (VERBOSE) INDEX stock_move_item_idx;
```

```
INFO:  index "stock_move_item_idx" was reindexed
DETAIL:  CPU: user: 0.01 s, system: 0.00 s, elapsed: 0.02 s
REINDEX
```

阿哲說：「用 REINDEX INDEX 重建 stock_move_item_idx，加上 VERBOSE，會多顯示一行 INFO，寫著 index stock_move_item_idx was reindexed。下面的 DETAIL 是這次花的時間。」

```
\di+ stock_move*
```

```
                                                  List of indexes
 Schema |          Name           | Type  | Owner |   Table    | Persistence | Access method |  Size  | Description 
--------+-------------------------+-------+-------+------------+-------------+---------------+--------+-------------
 public | stock_move_item_idx     | index | box   | stock_move | permanent   | btree         | 288 kB | 
 public | stock_move_moved_on_idx | index | box   | stock_move | permanent   | btree         | 296 kB | 
(2 rows)
```

淑芬說：「stock_move_item_idx 從 312 kB 變成 288 kB，小了一點。stock_move_moved_on_idx 沒有重建，還是 296 kB。」

阿哲說：「重建之後變小了，但沒有回到一開始的 160 kB。這次示範還在同一個交易裡，更新和刪除留下的舊版本還沒有清掉，重建時仍會替還需要保留的版本建立項目。所以這一次看到的是小了一點，不是回到最小。」

```
SELECT relname, pg_relation_filenode(oid) AS filenode FROM pg_class WHERE relname LIKE 'stock_move%idx' ORDER BY relname;
```

```
         relname         | filenode 
-------------------------+----------
 stock_move_item_idx     |    21985
 stock_move_moved_on_idx |    21984
(2 rows)
```

老周說：「stock_move_item_idx 的檔案編號從 21983 變成 21985，stock_move_moved_on_idx 仍是 21984。」

阿哲說：「REINDEX 會另外建一個新的索引，再換掉舊的，所以檔案編號會變。名字和定義不變，查詢照樣可以用它。」

```
REINDEX TABLE stock_move;
```

```
REINDEX
```

阿哲說：「REINDEX TABLE stock_move 會重建這張表上的所有索引，顯示 REINDEX。」

```
\di+ stock_move*
```

```
                                                  List of indexes
 Schema |          Name           | Type  | Owner |   Table    | Persistence | Access method |  Size  | Description 
--------+-------------------------+-------+-------+------------+-------------+---------------+--------+-------------
 public | stock_move_item_idx     | index | box   | stock_move | permanent   | btree         | 288 kB | 
 public | stock_move_moved_on_idx | index | box   | stock_move | permanent   | btree         | 288 kB | 
(2 rows)
```

淑芬說：「stock_move_moved_on_idx 從 296 kB 變成 288 kB。stock_move_item_idx 還是 288 kB，大小沒有再變。」

```
SELECT relname, pg_relation_filenode(oid) AS filenode FROM pg_class WHERE relname LIKE 'stock_move%idx' ORDER BY relname;
```

```
         relname         | filenode 
-------------------------+----------
 stock_move_item_idx     |    21987
 stock_move_moved_on_idx |    21988
(2 rows)
```

老周說：「兩個檔案編號都變了。stock_move_item_idx 從 21985 變成 21987，stock_move_moved_on_idx 從 21984 變成 21988。」

阿哲說：「stock_move_item_idx 的大小雖然沒有再變，檔案編號變了，表示 REINDEX TABLE 也把它重新建了一次。REINDEX INDEX 只重建指定的一個索引，REINDEX TABLE 重建這張表上的每一個索引。」

```
SELECT item, count(*) FROM stock_move GROUP BY item ORDER BY item;
```

```
  item  | count 
--------+-------
 咖啡豆 |   400
 攪拌棒 |   400
 糖包   |   400
 紙杯   |   400
 茶包   |   400
(5 rows)
```

淑芬說：「剩下的 2000 筆，五個品項各 400 筆。重建索引沒有改變資料。」

```
SAVEPOINT before_concurrent;
```

```
SAVEPOINT
```

阿哲說：「REINDEX 平常會擋住別人寫入這張表。加上 CONCURRENTLY，重建期間別人還能讀寫，但這個寫法不能在交易裡執行。先設一個儲存點 before_concurrent，再試一次。」

```
REINDEX INDEX CONCURRENTLY stock_move_item_idx;
```

```
ERROR:  REINDEX CONCURRENTLY cannot run inside a transaction block
```

老周說：「出現錯誤，REINDEX CONCURRENTLY cannot run inside a transaction block。我們現在在交易裡，所以不能這樣重建。」

```
ROLLBACK TO SAVEPOINT before_concurrent;
```

```
ROLLBACK
```

淑芬說：「回到儲存點，提示從 island_light=!> 變回 island_light=*>。」

```
SAVEPOINT before_missing;
```

```
SAVEPOINT
```

阿哲說：「再設一個儲存點 before_missing，故意重建一個不存在的索引。」

```
REINDEX INDEX stock_move_missing_idx;
```

```
ERROR:  relation "stock_move_missing_idx" does not exist
```

老周說：「出現錯誤，relation stock_move_missing_idx does not exist。沒有這個索引，就不能重建它。」

```
ROLLBACK TO SAVEPOINT before_missing;
```

```
ROLLBACK
```

淑芬說：「回到儲存點。」

```
SELECT count(*) FROM stock_move;
```

```
 count 
-------
  2000
(1 row)
```

老周說：「示範資料表仍是 2000 筆，兩次錯誤都沒有影響資料。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，stock_move 和上面的兩個索引都退回。」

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

老周說：「角色仍是 box、bunko、postgres 和 yuan。」

阿哲說：「好。今天看到用 REINDEX 重建索引。更新之後，索引從 160 kB 和 152 kB 變成 312 kB 和 296 kB。刪掉大部分資料之後，索引的大小沒有變。REINDEX INDEX 重建一個索引，stock_move_item_idx 變成 288 kB，檔案編號也換了。REINDEX TABLE 重建整張表的索引，stock_move_moved_on_idx 也變成 288 kB。這一次重建後沒有回到一開始的大小，因為同一個交易裡的舊版本還沒有清掉。REINDEX CONCURRENTLY 不能在交易裡執行，錯誤寫著 cannot run inside a transaction block。重建不存在的索引，錯誤寫著 does not exist。」

下面是實際在終端機跑過的畫面。

![第九十篇終端機畫面：用 REINDEX 重建索引](/images/posts/pg-74-reindex/terminal.png)
