---
title: "用雜湊索引做相等比對"
date: 2026-12-29T02:34:55+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "雜湊索引", "索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 BRIN 索引記錄資料區塊的範圍，這一篇用雜湊索引做相等比對。阿哲在交易裡建立示範資料表 delivery_log，寫入 3000 筆，在 supplier 上建立 USING hash 的索引，在 item 上建立 B-tree 索引。列出索引詳細資訊時，雜湊索引的 Access method 是 hash，查看資料表時顯示 hash (supplier)。查 supplier 等於港口杯行時，預設的 EXPLAIN 計畫就用了 Bitmap Index Scan on delivery_log_supplier_hash。查 supplier 大於山嵐茶行時，計畫是 Seq Scan，把 enable_seqscan 設成 off 之後仍然是 Seq Scan 並註明 Disabled: true，雜湊索引沒有被用在範圍條件上，而 item 上的 B-tree 索引可以用在範圍條件上。用 USING hash 建立唯一索引會出錯，回到儲存點後繼續。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 BRIN 索引記錄資料區塊的範圍](/posts/pg-69-brin/)

# 用雜湊索引做相等比對

淑芬說：「上一篇用 BRIN 索引記錄資料區塊的範圍，適合查一段範圍。如果只是要找某一家供應商，也就是做相等比對，有沒有專門的索引。」

阿哲說：「有。雜湊索引會把欄位的值算出一個雜湊值，再用雜湊值去找資料列的位置。建立時在 CREATE INDEX 裡寫 USING hash。」

老周說：「那大於、小於這種範圍條件呢。」

阿哲說：「雜湊索引只支援相等比對，不支援範圍條件。今天除了雜湊索引，也在另一個欄位建立 B-tree 索引，比較兩者在相等比對和範圍條件下的計畫。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表和索引都在交易裡建立，看完之後 ROLLBACK。」

```
pwd
```

阿哲說：「先看一下目前所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「目錄是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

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

淑芬說：「開始交易了，提示變成 island_light=*>。」

```
CREATE TABLE delivery_log (log_id integer, supplier text, item text, qty integer);
```

```
CREATE TABLE
```

阿哲說：「建立示範資料表 delivery_log，有流水號 log_id、供應商 supplier、品項 item 和數量 qty。」

```
INSERT INTO delivery_log SELECT g, CASE WHEN g % 5 = 2 THEN '港口杯行' WHEN g % 5 IN (0, 3) THEN '山嵐茶行' ELSE '青山紙品' END,
  CASE g % 7 WHEN 0 THEN '咖啡豆' WHEN 1 THEN '攪拌棒' WHEN 2 THEN '糖包' WHEN 3 THEN '紙杯' WHEN 4 THEN '茶包' WHEN 5 THEN '濾紙' ELSE '奶精' END,
  1 + g % 90 FROM generate_series(1, 3000) g;
```

```
INSERT 0 3000
```

阿哲說：「寫入 3000 筆。這一句比較長，所以分成三行輸入，後面兩行前面的提示是 island_light-*>，表示這一句還沒結束。供應商用 CASE 依 g 除以 5 的餘數決定，品項依 g 除以 7 的餘數決定，qty 是 1 加上 g 除以 90 的餘數。」

```
SELECT count(*) AS rows, count(DISTINCT supplier) AS suppliers, count(DISTINCT item) AS items FROM delivery_log;
```

```
 rows | suppliers | items 
------+-----------+-------
 3000 |         3 |     7
(1 row)
```

老周說：「3000 筆，3 家供應商，7 種品項。」

```
SELECT supplier, count(*) AS rows, sum(qty) AS total_qty FROM delivery_log GROUP BY supplier ORDER BY supplier;
```

```
 supplier | rows | total_qty 
----------+------+-----------
 山嵐茶行 | 1200 |     53670
 港口杯行 |  600 |     27120
 青山紙品 | 1200 |     54840
(3 rows)
```

淑芬說：「山嵐茶行 1200 筆，港口杯行 600 筆，青山紙品 1200 筆。」

阿哲說：「港口杯行比較少，因為每五筆裡只有一筆是港口杯行。」

```
CREATE INDEX delivery_log_supplier_hash ON delivery_log USING hash (supplier);
```

```
CREATE INDEX
```

阿哲說：「在 supplier 上建立雜湊索引 delivery_log_supplier_hash，用 USING hash 指定索引的種類。」

```
CREATE INDEX delivery_log_item_btree ON delivery_log USING btree (item);
```

```
CREATE INDEX
```

阿哲說：「再在 item 上建立 B-tree 索引 delivery_log_item_btree，等等拿來和雜湊索引比較。」

```
\di
```

```
                          List of indexes
 Schema |            Name            | Type  | Owner |    Table     
--------+----------------------------+-------+-------+--------------
 public | delivery_log_item_btree    | index | box   | delivery_log
 public | delivery_log_supplier_hash | index | box   | delivery_log
 public | purchase_qty_idx           | index | box   | purchase
 public | purchase_supplier_idx      | index | box   | purchase
 public | vendor_pkey                | index | box   | vendor
(5 rows)
```

淑芬說：「五個索引。除了原本的三個，多了 delivery_log 的 delivery_log_item_btree 和 delivery_log_supplier_hash。」

老周說：「\di 只列出索引名稱和所屬的資料表，沒有列出索引的種類。」

```
\di+
```

```
                                                     List of indexes
 Schema |            Name            | Type  | Owner |    Table     | Persistence | Access method |  Size  | Description 
--------+----------------------------+-------+-------+--------------+-------------+---------------+--------+-------------
 public | delivery_log_item_btree    | index | box   | delivery_log | permanent   | btree         | 40 kB  | 
 public | delivery_log_supplier_hash | index | box   | delivery_log | permanent   | hash          | 192 kB | 
 public | purchase_qty_idx           | index | box   | purchase     | permanent   | btree         | 16 kB  | 
 public | purchase_supplier_idx      | index | box   | purchase     | permanent   | btree         | 16 kB  | 
 public | vendor_pkey                | index | box   | vendor       | permanent   | btree         | 16 kB  | 
(5 rows)
```

阿哲說：「\di+ 多列出 Access method 和 Size。delivery_log_supplier_hash 的 Access method 是 hash，大小 192 kB。delivery_log_item_btree 的 Access method 是 btree，大小 40 kB。原本三個索引的 Access method 也是 btree。」

```
\d delivery_log
```

```
             Table "public.delivery_log"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 log_id   | integer |           |          | 
 supplier | text    |           |          | 
 item     | text    |           |          | 
 qty      | integer |           |          | 
Indexes:
    "delivery_log_item_btree" btree (item)
    "delivery_log_supplier_hash" hash (supplier)
```

老周說：「\d delivery_log 列出四個欄位，底下的 Indexes 寫著 delivery_log_item_btree 是 btree (item)，delivery_log_supplier_hash 是 hash (supplier)。」

```
SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier = '港口杯行' ORDER BY log_id LIMIT 5;
```

```
 log_id | supplier |  item  | qty 
--------+----------+--------+-----
      2 | 港口杯行 | 糖包   |   3
      7 | 港口杯行 | 咖啡豆 |   8
     12 | 港口杯行 | 濾紙   |  13
     17 | 港口杯行 | 紙杯   |  18
     22 | 港口杯行 | 攪拌棒 |  23
(5 rows)
```

淑芬說：「查 supplier 等於港口杯行的資料，這是相等比對。先看前 5 筆，log_id 是 2、7、12、17、22，每隔五筆一筆。」

```
SELECT count(*) FROM delivery_log WHERE supplier = '港口杯行';
```

```
 count 
-------
   600
(1 row)
```

老周說：「港口杯行一共 600 筆。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier = '港口杯行';
```

```
                                        QUERY PLAN                                        
------------------------------------------------------------------------------------------
 Bitmap Heap Scan on delivery_log  (cost=4.12..26.30 rows=15 width=72)
   Recheck Cond: (supplier = '港口杯行'::text)
   ->  Bitmap Index Scan on delivery_log_supplier_hash  (cost=0.00..4.11 rows=15 width=0)
         Index Cond: (supplier = '港口杯行'::text)
(4 rows)
```

淑芬說：「預設的計畫是 Bitmap Heap Scan on delivery_log，底下是 Bitmap Index Scan on delivery_log_supplier_hash，條件放在 Index Cond。」

阿哲說：「這一次沒有調整任何設定，預設的計畫就用了雜湊索引。計畫裡的 rows=15 是規劃器的估計值，實際查到的是 600 筆。」

```
SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier > '山嵐茶行' ORDER BY log_id LIMIT 5;
```

```
 log_id | supplier |  item  | qty 
--------+----------+--------+-----
      1 | 青山紙品 | 攪拌棒 |   2
      2 | 港口杯行 | 糖包   |   3
      4 | 青山紙品 | 茶包   |   5
      6 | 青山紙品 | 奶精   |   7
      7 | 港口杯行 | 咖啡豆 |   8
(5 rows)
```

淑芬說：「再查 supplier 大於山嵐茶行的資料，這是範圍條件。前 5 筆是青山紙品和港口杯行。」

```
SELECT count(*) FROM delivery_log WHERE supplier > '山嵐茶行';
```

```
 count 
-------
  1800
(1 row)
```

老周說：「一共 1800 筆，就是青山紙品的 1200 筆加上港口杯行的 600 筆。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier > '山嵐茶行';
```

```
                           QUERY PLAN                            
-----------------------------------------------------------------
 Seq Scan on delivery_log  (cost=0.00..60.50 rows=1000 width=72)
   Filter: (supplier > '山嵐茶行'::text)
(2 rows)
```

淑芬說：「計畫是 Seq Scan on delivery_log，條件放在 Filter，沒有用到 delivery_log_supplier_hash。」

```
SET enable_seqscan = off;
```

```
SET
```

阿哲說：「在交易裡把 enable_seqscan 設成 off，讓規劃器把循序掃描算得非常貴，看看雜湊索引能不能用在範圍條件上。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier = '港口杯行';
```

```
                                        QUERY PLAN                                        
------------------------------------------------------------------------------------------
 Bitmap Heap Scan on delivery_log  (cost=4.12..26.30 rows=15 width=72)
   Recheck Cond: (supplier = '港口杯行'::text)
   ->  Bitmap Index Scan on delivery_log_supplier_hash  (cost=0.00..4.11 rows=15 width=0)
         Index Cond: (supplier = '港口杯行'::text)
(4 rows)
```

淑芬說：「相等比對的計畫還是 Bitmap Heap Scan，底下是 Bitmap Index Scan on delivery_log_supplier_hash，和預設的計畫一樣。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier > '山嵐茶行';
```

```
                           QUERY PLAN                            
-----------------------------------------------------------------
 Seq Scan on delivery_log  (cost=0.00..60.50 rows=1000 width=72)
   Disabled: true
   Filter: (supplier > '山嵐茶行'::text)
(3 rows)
```

老周說：「範圍條件的計畫仍然是 Seq Scan on delivery_log，而且多了一行 Disabled: true，表示循序掃描已經被停用，規劃器還是只能選它。」

阿哲說：「就算把循序掃描停用，雜湊索引也沒有被用在範圍條件上。這和雜湊索引只支援相等比對、不支援範圍是一致的。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier >= '山嵐茶行';
```

```
                           QUERY PLAN                            
-----------------------------------------------------------------
 Seq Scan on delivery_log  (cost=0.00..60.50 rows=1000 width=72)
   Disabled: true
   Filter: (supplier >= '山嵐茶行'::text)
(3 rows)
```

淑芬說：「換成大於等於，計畫也一樣是 Seq Scan，並註明 Disabled: true。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE item = '濾紙';
```

```
                                      QUERY PLAN                                       
---------------------------------------------------------------------------------------
 Bitmap Heap Scan on delivery_log  (cost=4.40..26.58 rows=15 width=72)
   Recheck Cond: (item = '濾紙'::text)
   ->  Bitmap Index Scan on delivery_log_item_btree  (cost=0.00..4.39 rows=15 width=0)
         Index Cond: (item = '濾紙'::text)
(4 rows)
```

阿哲說：「看看 item 上的 B-tree 索引。查 item 等於濾紙，計畫是 Bitmap Heap Scan，底下是 Bitmap Index Scan on delivery_log_item_btree。B-tree 也可以用在相等比對。」

```
SELECT log_id, supplier, item, qty FROM delivery_log WHERE item > '糖包' ORDER BY log_id LIMIT 5;
```

```
 log_id | supplier | item | qty 
--------+----------+------+-----
      3 | 山嵐茶行 | 紙杯 |   4
      4 | 青山紙品 | 茶包 |   5
     10 | 山嵐茶行 | 紙杯 |  11
     11 | 青山紙品 | 茶包 |  12
     17 | 港口杯行 | 紙杯 |  18
(5 rows)
```

淑芬說：「查 item 大於糖包，前 5 筆是紙杯和茶包。」

```
SELECT count(*) FROM delivery_log WHERE item > '糖包';
```

```
 count 
-------
   858
(1 row)
```

老周說：「一共 858 筆。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE item > '糖包';
```

```
                                        QUERY PLAN                                        
------------------------------------------------------------------------------------------
 Bitmap Heap Scan on delivery_log  (cost=16.03..51.53 rows=1000 width=72)
   Recheck Cond: (item > '糖包'::text)
   ->  Bitmap Index Scan on delivery_log_item_btree  (cost=0.00..15.78 rows=1000 width=0)
         Index Cond: (item > '糖包'::text)
(4 rows)
```

淑芬說：「計畫是 Bitmap Heap Scan，底下是 Bitmap Index Scan on delivery_log_item_btree，條件 item > '糖包' 放在 Index Cond。」

阿哲說：「這是 enable_seqscan 為 off 時的計畫，不是預設的計畫。B-tree 索引可以用在範圍條件上，雜湊索引則沒有出現在範圍條件的計畫裡。」

```
SET enable_seqscan = on;
```

```
SET
```

阿哲說：「把 enable_seqscan 設回 on。」

```
EXPLAIN SELECT log_id, supplier, item, qty FROM delivery_log WHERE supplier = '港口杯行';
```

```
                                        QUERY PLAN                                        
------------------------------------------------------------------------------------------
 Bitmap Heap Scan on delivery_log  (cost=4.12..26.30 rows=15 width=72)
   Recheck Cond: (supplier = '港口杯行'::text)
   ->  Bitmap Index Scan on delivery_log_supplier_hash  (cost=0.00..4.11 rows=15 width=0)
         Index Cond: (supplier = '港口杯行'::text)
(4 rows)
```

淑芬說：「相等比對的計畫仍然是 Bitmap Heap Scan，底下是 Bitmap Index Scan on delivery_log_supplier_hash。」

```
SAVEPOINT before_unique_hash;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點，再試著用 USING hash 建立唯一索引。」

```
CREATE UNIQUE INDEX bad_hash ON delivery_log USING hash (supplier);
```

```
ERROR:  access method "hash" does not support unique indexes
```

淑芬說：「錯誤是 access method hash does not support unique indexes，雜湊索引不支援唯一索引。」

老周說：「交易進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_unique_hash;
```

```
ROLLBACK
```

老周說：「回到儲存點之後，提示又變回 island_light=*>，可以繼續。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，delivery_log 和兩個索引都退回。」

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

阿哲說：「好。今天看到用雜湊索引做相等比對。在 supplier 上建立 USING hash 的索引後，\di+ 顯示 Access method 是 hash，\d delivery_log 顯示 hash (supplier)。查 supplier 等於港口杯行時，預設的計畫就用了 Bitmap Index Scan on delivery_log_supplier_hash。查 supplier 大於山嵐茶行時，計畫是 Seq Scan，把 enable_seqscan 設成 off 之後仍然是 Seq Scan，並註明 Disabled: true，雜湊索引沒有被用在範圍條件上。item 上的 B-tree 索引則可以用在範圍條件上。雜湊索引不支援唯一索引，出錯後回到儲存點就能繼續。」

下面是實際在終端機跑過的畫面。

![第八十六篇終端機畫面：用雜湊索引做相等比對](/images/posts/pg-70-hash-index/terminal.png)
