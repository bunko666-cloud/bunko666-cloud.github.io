---
title: "用 BRIN 索引記錄資料區塊的範圍"
date: 2026-12-29T02:29:07+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "BRIN", "索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用三連字找出相近的文字，這一篇用 BRIN 索引記錄資料區塊的範圍。阿哲在交易裡建立示範資料表 stock_log，寫入 2000 筆日期和數量都照順序增加的資料，再分別在 qty 和 log_date 上建立 BRIN 索引，其中 log_date 的索引指定 pages_per_range = 4。用範圍條件查出 21 筆和 5 筆。預設的 EXPLAIN 計畫是 Seq Scan，把 enable_seqscan 設成 off 之後才看到 Bitmap Index Scan 使用 BRIN 索引，這不是預設的計畫，之後設回 on。資料表再寫入 4000 筆後，brin_summarize_new_values 對 log_date 的索引回傳 6，對 qty 的索引回傳 0。pages_per_range 設成 0 會出錯，回到儲存點後繼續。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用三連字找出相近的文字](/posts/pg-68-trigram/)

# 用 BRIN 索引記錄資料區塊的範圍

淑芬說：「上一篇用三連字找出拼法相近的文字。如果資料是照日期或數量一路增加寫進去的，要查其中一段範圍，有沒有比較省的索引。」

阿哲說：「有。BRIN 是 Block Range Index，區塊範圍索引。它不替每一列記一個位置，而是把連續的幾個資料區塊當成一段，只記下這一段裡的範圍，例如最小值和最大值。」

老周說：「只記每一段的範圍，查詢時怎麼用。」

阿哲說：「查一段範圍時，BRIN 先看每一段記下的範圍。如果某一段不可能包含要找的值，就跳過那一段；如果可能包含，才去讀那一段的資料區塊。所以資料在資料區塊裡的排列順序，要和欄位的值大致一致，BRIN 才有意義。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表和 BRIN 索引都在交易裡建立，看完之後 ROLLBACK。」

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
CREATE TABLE stock_log (log_id integer, log_date date, qty integer);
```

```
CREATE TABLE
```

阿哲說：「建立示範資料表 stock_log，有流水號 log_id、日期 log_date 和數量 qty。」

```
INSERT INTO stock_log SELECT g, date '2026-01-01' + g, g FROM generate_series(1, 2000) g;
```

```
INSERT 0 2000
```

阿哲說：「用 generate_series 寫入 2000 筆。g 從 1 到 2000，日期是 2026-01-01 加上 g 天，qty 就是 g，所以日期和數量都是照寫入的順序一路增加。」

```
SELECT count(*) AS rows, min(log_date) AS first_date, max(log_date) AS last_date, min(qty) AS min_qty, max(qty) AS max_qty FROM stock_log;
```

```
 rows | first_date | last_date  | min_qty | max_qty 
------+------------+------------+---------+---------
 2000 | 2026-01-02 | 2031-06-24 |       1 |    2000
(1 row)
```

老周說：「2000 筆。日期從 2026-01-02 到 2031-06-24，qty 從 1 到 2000。」

淑芬說：「每一天一筆，數量每天多一。」

```
SELECT pg_relation_size('stock_log') / 8192 AS pages;
```

```
 pages 
-------
    11
(1 row)
```

阿哲說：「stock_log 目前佔 11 個資料區塊。PostgreSQL 的資料區塊預設是 8 KB，所以把資料表的大小除以 8192。」

```
CREATE INDEX stock_log_qty_brin ON stock_log USING brin (qty);
```

```
CREATE INDEX
```

阿哲說：「在 qty 上建立 BRIN 索引 stock_log_qty_brin。沒有指定 pages_per_range，就用預設值 128，也就是每 128 個資料區塊記成一段範圍。」

```
CREATE INDEX stock_log_date_brin ON stock_log USING brin (log_date) WITH (pages_per_range = 4);
```

```
CREATE INDEX
```

阿哲說：「再在 log_date 上建立 BRIN 索引 stock_log_date_brin，這一次用 WITH 指定 pages_per_range = 4，每 4 個資料區塊記成一段範圍。」

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |   Table   
--------+-----------------------+-------+-------+-----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | stock_log_date_brin   | index | box   | stock_log
 public | stock_log_qty_brin    | index | box   | stock_log
 public | vendor_pkey           | index | box   | vendor
(5 rows)
```

淑芬說：「五個索引。除了原本的三個，多了 stock_log 的 stock_log_date_brin 和 stock_log_qty_brin。」

老周說：「\di 只列出索引名稱和所屬的資料表，沒有列出索引的種類。」

```
\di+
```

```
                                                List of indexes
 Schema |         Name          | Type  | Owner |   Table   | Persistence | Access method | Size  | Description 
--------+-----------------------+-------+-------+-----------+-------------+---------------+-------+-------------
 public | purchase_qty_idx      | index | box   | purchase  | permanent   | btree         | 16 kB | 
 public | purchase_supplier_idx | index | box   | purchase  | permanent   | btree         | 16 kB | 
 public | stock_log_date_brin   | index | box   | stock_log | permanent   | brin          | 48 kB | 
 public | stock_log_qty_brin    | index | box   | stock_log | permanent   | brin          | 48 kB | 
 public | vendor_pkey           | index | box   | vendor    | permanent   | btree         | 16 kB | 
(5 rows)
```

阿哲說：「\di+ 多列出 Access method 和 Size。兩個新索引的 Access method 都是 brin，大小都是 48 kB。原本三個索引的 Access method 是 btree，大小都是 16 kB。」

```
\d stock_log
```

```
              Table "public.stock_log"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 log_id   | integer |           |          | 
 log_date | date    |           |          | 
 qty      | integer |           |          | 
Indexes:
    "stock_log_date_brin" brin (log_date) WITH (pages_per_range='4')
    "stock_log_qty_brin" brin (qty)
```

老周說：「\d stock_log 列出三個欄位，底下的 Indexes 寫著 stock_log_date_brin 是 brin (log_date)，並註明 WITH (pages_per_range='4')。stock_log_qty_brin 是 brin (qty)，沒有註明 pages_per_range，因為它用的是預設值。」

```
SELECT log_id, log_date, qty FROM stock_log WHERE qty BETWEEN 500 AND 520 ORDER BY log_id;
```

```
 log_id |  log_date  | qty 
--------+------------+-----
    500 | 2027-05-16 | 500
    501 | 2027-05-17 | 501
    502 | 2027-05-18 | 502
    503 | 2027-05-19 | 503
    504 | 2027-05-20 | 504
    505 | 2027-05-21 | 505
    506 | 2027-05-22 | 506
    507 | 2027-05-23 | 507
    508 | 2027-05-24 | 508
    509 | 2027-05-25 | 509
    510 | 2027-05-26 | 510
    511 | 2027-05-27 | 511
    512 | 2027-05-28 | 512
    513 | 2027-05-29 | 513
    514 | 2027-05-30 | 514
    515 | 2027-05-31 | 515
    516 | 2027-06-01 | 516
    517 | 2027-06-02 | 517
    518 | 2027-06-03 | 518
    519 | 2027-06-04 | 519
    520 | 2027-06-05 | 520
(21 rows)
```

淑芬說：「查 qty 在 500 到 520 之間的資料，找到 21 筆，從 log_id 500 到 520。」

```
SELECT log_id, log_date, qty FROM stock_log WHERE log_date >= '2027-06-01' AND log_date < '2027-06-06' ORDER BY log_id;
```

```
 log_id |  log_date  | qty 
--------+------------+-----
    516 | 2027-06-01 | 516
    517 | 2027-06-02 | 517
    518 | 2027-06-03 | 518
    519 | 2027-06-04 | 519
    520 | 2027-06-05 | 520
(5 rows)
```

老周說：「再查 log_date 從 2027-06-01 到 2027-06-06 之前的資料，找到 5 筆，log_id 516 到 520，qty 也是 516 到 520。」

```
EXPLAIN SELECT log_id, log_date, qty FROM stock_log WHERE qty BETWEEN 500 AND 520;
```

```
                         QUERY PLAN                         
------------------------------------------------------------
 Seq Scan on stock_log  (cost=0.00..41.00 rows=10 width=12)
   Filter: ((qty >= 500) AND (qty <= 520))
(2 rows)
```

淑芬說：「計畫是 Seq Scan on stock_log，條件放在 Filter，沒有用到 stock_log_qty_brin。」

阿哲說：「示範資料表只有 11 個資料區塊，全部讀一遍很省，所以規劃器選擇循序掃描。這是預設的計畫。」

```
SET enable_seqscan = off;
```

```
SET
```

阿哲說：「在交易裡把 enable_seqscan 設成 off，讓規劃器把循序掃描算得非常貴，看看 BRIN 索引能不能被使用。」

```
EXPLAIN SELECT log_id, log_date, qty FROM stock_log WHERE qty BETWEEN 500 AND 520;
```

```
                                     QUERY PLAN                                      
-------------------------------------------------------------------------------------
 Bitmap Heap Scan on stock_log  (cost=12.03..53.03 rows=10 width=12)
   Recheck Cond: ((qty >= 500) AND (qty <= 520))
   ->  Bitmap Index Scan on stock_log_qty_brin  (cost=0.00..12.03 rows=2000 width=0)
         Index Cond: ((qty >= 500) AND (qty <= 520))
(4 rows)
```

淑芬說：「計畫換成 Bitmap Heap Scan，底下是 Bitmap Index Scan on stock_log_qty_brin，條件放在 Index Cond。表示這個 BRIN 索引可以用在範圍查詢上。」

老周說：「不過這是把循序掃描調貴之後的計畫，不是預設的計畫。」

```
EXPLAIN SELECT log_id, log_date, qty FROM stock_log WHERE log_date >= '2027-06-01' AND log_date < '2027-06-06';
```

```
                                         QUERY PLAN                                         
--------------------------------------------------------------------------------------------
 Bitmap Heap Scan on stock_log  (cost=12.01..53.01 rows=10 width=12)
   Recheck Cond: ((log_date >= '2027-06-01'::date) AND (log_date < '2027-06-06'::date))
   ->  Bitmap Index Scan on stock_log_date_brin  (cost=0.00..12.00 rows=2000 width=0)
         Index Cond: ((log_date >= '2027-06-01'::date) AND (log_date < '2027-06-06'::date))
(4 rows)
```

老周說：「日期的範圍查詢也一樣，計畫是 Bitmap Heap Scan，底下是 Bitmap Index Scan on stock_log_date_brin。這也是 enable_seqscan 為 off 時的計畫，不是預設的計畫。」

```
SET enable_seqscan = on;
```

```
SET
```

阿哲說：「把 enable_seqscan 設回 on。」

```
EXPLAIN SELECT log_id, log_date, qty FROM stock_log WHERE qty BETWEEN 500 AND 520;
```

```
                         QUERY PLAN                         
------------------------------------------------------------
 Seq Scan on stock_log  (cost=0.00..41.00 rows=10 width=12)
   Filter: ((qty >= 500) AND (qty <= 520))
(2 rows)
```

淑芬說：「計畫又回到 Seq Scan on stock_log，和剛才的預設計畫一樣。」

```
SELECT brin_summarize_new_values('stock_log_date_brin');
```

```
 brin_summarize_new_values 
---------------------------
                         0
(1 row)
```

阿哲說：「brin_summarize_new_values 會把還沒有整理的新資料區塊範圍整理進 BRIN 索引，並回傳整理了幾段。現在回傳 0，表示沒有新的範圍要整理。」

```
INSERT INTO stock_log SELECT g, date '2026-01-01' + g, g FROM generate_series(2001, 6000) g;
```

```
INSERT 0 4000
```

阿哲說：「再寫入 4000 筆，g 從 2001 到 6000，日期和數量繼續照順序增加。」

```
SELECT pg_relation_size('stock_log') / 8192 AS pages;
```

```
 pages 
-------
    33
(1 row)
```

老周說：「stock_log 從 11 個資料區塊增加到 33 個。」

```
SELECT brin_summarize_new_values('stock_log_date_brin');
```

```
 brin_summarize_new_values 
---------------------------
                         6
(1 row)
```

淑芬說：「這一次 brin_summarize_new_values 回傳 6，表示 stock_log_date_brin 整理了 6 段新的範圍。」

阿哲說：「這個索引每 4 個資料區塊一段，資料表變大之後，後面多出來的資料區塊形成新的範圍，所以要整理。」

```
SELECT brin_summarize_new_values('stock_log_date_brin');
```

```
 brin_summarize_new_values 
---------------------------
                         0
(1 row)
```

老周說：「再呼叫一次，回傳 0。剛才的 6 段已經整理過了，沒有新的範圍。」

```
SELECT brin_summarize_new_values('stock_log_qty_brin');
```

```
 brin_summarize_new_values 
---------------------------
                         0
(1 row)
```

阿哲說：「對 stock_log_qty_brin 呼叫，也回傳 0。它每 128 個資料區塊才一段，資料表現在只有 33 個資料區塊，還在第一段裡面，所以沒有新的範圍要整理。」

```
SAVEPOINT before_bad_range;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點，再試著用 pages_per_range = 0 建立 BRIN 索引。」

```
CREATE INDEX bad_brin ON stock_log USING brin (qty) WITH (pages_per_range = 0);
```

```
ERROR:  value 0 out of bounds for option "pages_per_range"
DETAIL:  Valid values are between "1" and "131072".
```

淑芬說：「錯誤是 value 0 out of bounds for option pages_per_range。DETAIL 說明有效的值在 1 和 131072 之間。」

老周說：「交易進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_bad_range;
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

阿哲說：「ROLLBACK，stock_log 和兩個 BRIN 索引都退回。」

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

阿哲說：「好。今天看到用 BRIN 索引記錄資料區塊的範圍。BRIN 不替每一列記位置，而是把連續幾個資料區塊當成一段，記下這一段的範圍，所以適合資料照順序寫入、常常查一段範圍的資料表。pages_per_range 決定一段包含幾個資料區塊，預設是 128，這次也指定過 4。資料表後來又寫入新的資料區塊時，可以用 brin_summarize_new_values 整理新的範圍，這次 stock_log_date_brin 整理了 6 段。pages_per_range 設成 0 會出錯，回到儲存點就能繼續。示範資料表不大，預設的計畫是 Seq Scan，把 enable_seqscan 設成 off 之後才看到 BRIN 索引被使用。」

下面是實際在終端機跑過的畫面。

![第八十五篇終端機畫面：用 BRIN 索引記錄資料區塊的範圍](/images/posts/pg-69-brin/terminal.png)
