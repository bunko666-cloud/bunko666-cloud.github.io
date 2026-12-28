---
title: "用多欄索引配合多個條件"
date: 2026-12-29T02:40:49+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "多欄索引", "索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用雜湊索引做相等比對，這一篇用多欄索引配合多個條件。阿哲在交易裡建立示範資料表 receipt_line，寫入 3000 筆，在 (supplier, item) 上建立 B-tree 索引。查看資料表時顯示 btree (supplier, item)。兩個欄位一起查、只查左邊的 supplier、只查右邊的 item，三種查詢的預設 EXPLAIN 計畫都用了 Bitmap Index Scan on receipt_line_supplier_item_idx。用 EXPLAIN ANALYZE 看，前兩種的 Index Searches 是 1，只查右邊欄位的是 3，和 3 家供應商的數目一樣。用 USING hash 建立多欄索引會出錯，回到儲存點後繼續。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用雜湊索引做相等比對](/posts/pg-70-hash-index/)

# 用多欄索引配合多個條件

淑芬說：「上一篇用雜湊索引做相等比對。我們查進貨時，常常同時指定供應商和品項，例如港口杯行的濾紙。這種查詢可以建一個索引嗎。」

阿哲說：「可以。一個索引可以包含好幾個欄位，叫做多欄索引。建立時在括號裡依序寫出欄位，例如 (supplier, item)。」

老周說：「如果只查其中一個欄位，這個索引還用得上嗎。」

阿哲說：「今天就分別試三種查法：兩個欄位一起查、只查左邊的 supplier、只查右邊的 item，再看每一種的計畫。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表和索引都在交易裡建立，看完之後 ROLLBACK。」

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

淑芬說：「開始交易了，提示變成 island_light=*>。」

```
CREATE TABLE receipt_line (line_id integer, supplier text, item text, qty integer);
```

```
CREATE TABLE
```

阿哲說：「建立示範資料表 receipt_line，有流水號 line_id、供應商 supplier、品項 item 和數量 qty。supplier 和 item 就是等等要一起建索引的兩個欄位。」

```
INSERT INTO receipt_line SELECT g, CASE WHEN g % 5 = 2 THEN '港口杯行' WHEN g % 5 IN (0, 3) THEN '山嵐茶行' ELSE '青山紙品' END,
  CASE g % 7 WHEN 0 THEN '咖啡豆' WHEN 1 THEN '攪拌棒' WHEN 2 THEN '糖包' WHEN 3 THEN '紙杯' WHEN 4 THEN '茶包' WHEN 5 THEN '濾紙' ELSE '奶精' END,
  1 + g % 90 FROM generate_series(1, 3000) g;
```

```
INSERT 0 3000
```

阿哲說：「寫入 3000 筆。這一句比較長，所以分成三行輸入，後面兩行前面的提示是 island_light-*>，表示這一句還沒結束。供應商用 CASE 依 g 除以 5 的餘數決定，品項依 g 除以 7 的餘數決定，qty 是 1 加上 g 除以 90 的餘數。」

```
SELECT count(*) AS rows, count(DISTINCT supplier) AS suppliers, count(DISTINCT item) AS items FROM receipt_line;
```

```
 rows | suppliers | items 
------+-----------+-------
 3000 |         3 |     7
(1 row)
```

老周說：「3000 筆，3 家供應商，7 種品項。」

```
SELECT supplier, count(*) AS rows FROM receipt_line GROUP BY supplier ORDER BY supplier;
```

```
 supplier | rows 
----------+------
 山嵐茶行 | 1200
 港口杯行 |  600
 青山紙品 | 1200
(3 rows)
```

淑芬說：「山嵐茶行 1200 筆，港口杯行 600 筆，青山紙品 1200 筆。」

```
CREATE INDEX receipt_line_supplier_item_idx ON receipt_line (supplier, item);
```

```
CREATE INDEX
```

阿哲說：「在 receipt_line 上建立索引 receipt_line_supplier_item_idx，括號裡先寫 supplier，再寫 item。沒有寫 USING，所以用的是預設的 B-tree。」

```
ANALYZE receipt_line;
```

```
ANALYZE
```

阿哲說：「接著對 receipt_line 執行 ANALYZE，更新統計資訊，讓規劃器的估計比較準。」

```
\di
```

```
                            List of indexes
 Schema |              Name              | Type  | Owner |    Table     
--------+--------------------------------+-------+-------+--------------
 public | purchase_qty_idx               | index | box   | purchase
 public | purchase_supplier_idx          | index | box   | purchase
 public | receipt_line_supplier_item_idx | index | box   | receipt_line
 public | vendor_pkey                    | index | box   | vendor
(4 rows)
```

淑芬說：「四個索引。除了原本的三個，多了 receipt_line 的 receipt_line_supplier_item_idx。」

老周說：「\di 只列出索引名稱和所屬的資料表，沒有列出索引包含哪些欄位。」

```
\di+
```

```
                                                      List of indexes
 Schema |              Name              | Type  | Owner |    Table     | Persistence | Access method | Size  | Description 
--------+--------------------------------+-------+-------+--------------+-------------+---------------+-------+-------------
 public | purchase_qty_idx               | index | box   | purchase     | permanent   | btree         | 16 kB | 
 public | purchase_supplier_idx          | index | box   | purchase     | permanent   | btree         | 16 kB | 
 public | receipt_line_supplier_item_idx | index | box   | receipt_line | permanent   | btree         | 40 kB | 
 public | vendor_pkey                    | index | box   | vendor       | permanent   | btree         | 16 kB | 
(4 rows)
```

阿哲說：「\di+ 多列出 Access method 和 Size。receipt_line_supplier_item_idx 的 Access method 是 btree，大小 40 kB。原本三個索引的 Access method 也是 btree。」

```
\d receipt_line
```

```
             Table "public.receipt_line"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 line_id  | integer |           |          | 
 supplier | text    |           |          | 
 item     | text    |           |          | 
 qty      | integer |           |          | 
Indexes:
    "receipt_line_supplier_item_idx" btree (supplier, item)
```

老周說：「\d receipt_line 列出四個欄位，底下的 Indexes 寫著 receipt_line_supplier_item_idx 是 btree (supplier, item)。括號裡的順序就是建立索引時寫的順序，supplier 在左，item 在右。」

```
SELECT line_id, supplier, item, qty FROM receipt_line WHERE supplier = '港口杯行' AND item = '濾紙' ORDER BY line_id LIMIT 5;
```

```
 line_id | supplier | item | qty 
---------+----------+------+-----
      12 | 港口杯行 | 濾紙 |  13
      47 | 港口杯行 | 濾紙 |  48
      82 | 港口杯行 | 濾紙 |  83
     117 | 港口杯行 | 濾紙 |  28
     152 | 港口杯行 | 濾紙 |  63
(5 rows)
```

淑芬說：「先查兩個欄位一起的條件，supplier 等於港口杯行，而且 item 等於濾紙。前 5 筆的 line_id 是 12、47、82、117、152。」

```
SELECT count(*) FROM receipt_line WHERE supplier = '港口杯行' AND item = '濾紙';
```

```
 count 
-------
    86
(1 row)
```

老周說：「港口杯行的濾紙一共 86 筆。」

```
EXPLAIN SELECT line_id, supplier, item, qty FROM receipt_line WHERE supplier = '港口杯行' AND item = '濾紙';
```

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Bitmap Heap Scan on receipt_line  (cost=5.16..29.45 rows=86 width=28)
   Recheck Cond: ((supplier = '港口杯行'::text) AND (item = '濾紙'::text))
   ->  Bitmap Index Scan on receipt_line_supplier_item_idx  (cost=0.00..5.14 rows=86 width=0)
         Index Cond: ((supplier = '港口杯行'::text) AND (item = '濾紙'::text))
(4 rows)
```

淑芬說：「預設的計畫是 Bitmap Heap Scan on receipt_line，底下是 Bitmap Index Scan on receipt_line_supplier_item_idx。Index Cond 裡兩個條件都在，supplier 和 item 一起用來找索引。」

阿哲說：「這一次沒有調整任何設定，這是預設的計畫。估計的 rows=86，和實際查到的 86 筆一樣。」

```
SELECT line_id, supplier, item, qty FROM receipt_line WHERE supplier = '港口杯行' ORDER BY line_id LIMIT 5;
```

```
 line_id | supplier |  item  | qty 
---------+----------+--------+-----
       2 | 港口杯行 | 糖包   |   3
       7 | 港口杯行 | 咖啡豆 |   8
      12 | 港口杯行 | 濾紙   |  13
      17 | 港口杯行 | 紙杯   |  18
      22 | 港口杯行 | 攪拌棒 |  23
(5 rows)
```

淑芬說：「再只查左邊的欄位，supplier 等於港口杯行，不管品項。前 5 筆的 line_id 是 2、7、12、17、22，品項各不相同。」

```
SELECT count(*) FROM receipt_line WHERE supplier = '港口杯行';
```

```
 count 
-------
   600
(1 row)
```

老周說：「港口杯行一共 600 筆。」

```
EXPLAIN SELECT line_id, supplier, item, qty FROM receipt_line WHERE supplier = '港口杯行';
```

```
                                          QUERY PLAN                                           
-----------------------------------------------------------------------------------------------
 Bitmap Heap Scan on receipt_line  (cost=8.93..39.43 rows=600 width=28)
   Recheck Cond: (supplier = '港口杯行'::text)
   ->  Bitmap Index Scan on receipt_line_supplier_item_idx  (cost=0.00..8.78 rows=600 width=0)
         Index Cond: (supplier = '港口杯行'::text)
(4 rows)
```

淑芬說：「計畫還是 Bitmap Heap Scan on receipt_line，底下是 Bitmap Index Scan on receipt_line_supplier_item_idx，Index Cond 是 supplier = '港口杯行'。」

阿哲說：「只查左邊的欄位，這個多欄索引也能用。索引先依 supplier 排好，同一家供應商的資料在索引裡是連在一起的。」

```
SELECT line_id, supplier, item, qty FROM receipt_line WHERE item = '濾紙' ORDER BY line_id LIMIT 5;
```

```
 line_id | supplier | item | qty 
---------+----------+------+-----
       5 | 山嵐茶行 | 濾紙 |   6
      12 | 港口杯行 | 濾紙 |  13
      19 | 青山紙品 | 濾紙 |  20
      26 | 青山紙品 | 濾紙 |  27
      33 | 山嵐茶行 | 濾紙 |  34
(5 rows)
```

淑芬說：「最後只查右邊的欄位，item 等於濾紙，不管供應商。前 5 筆有山嵐茶行、港口杯行和青山紙品。」

```
SELECT count(*) FROM receipt_line WHERE item = '濾紙';
```

```
 count 
-------
   428
(1 row)
```

老周說：「濾紙一共 428 筆。」

```
EXPLAIN SELECT line_id, supplier, item, qty FROM receipt_line WHERE item = '濾紙';
```

```
                                           QUERY PLAN                                           
------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on receipt_line  (cost=11.88..40.23 rows=428 width=28)
   Recheck Cond: (item = '濾紙'::text)
   ->  Bitmap Index Scan on receipt_line_supplier_item_idx  (cost=0.00..11.77 rows=428 width=0)
         Index Cond: (item = '濾紙'::text)
(4 rows)
```

淑芬說：「只查右邊的欄位，預設的計畫也是 Bitmap Heap Scan on receipt_line，底下是 Bitmap Index Scan on receipt_line_supplier_item_idx，Index Cond 是 item = '濾紙'。」

阿哲說：「這也是預設的計畫。以前常說多欄索引要有左邊欄位的條件才用得上，在這個版本裡，只查右邊的欄位也用了這個索引。不過索引掃描的估計成本是 11.77，比兩個欄位一起查的 5.14 和只查左邊欄位的 8.78 都高一些。」

```
EXPLAIN (ANALYZE, BUFFERS) SELECT line_id, supplier, item, qty FROM receipt_line WHERE supplier = '港口杯行' AND item = '濾紙';
```

```
                                                                 QUERY PLAN                                                                 
--------------------------------------------------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on receipt_line  (cost=5.16..29.45 rows=86 width=28) (actual time=0.047..0.087 rows=86.00 loops=1)
   Recheck Cond: ((supplier = '港口杯行'::text) AND (item = '濾紙'::text))
   Heap Blocks: exact=22
   Buffers: shared hit=24
   ->  Bitmap Index Scan on receipt_line_supplier_item_idx  (cost=0.00..5.14 rows=86 width=0) (actual time=0.031..0.031 rows=86.00 loops=1)
         Index Cond: ((supplier = '港口杯行'::text) AND (item = '濾紙'::text))
         Index Searches: 1
         Buffers: shared hit=2
 Planning Time: 0.120 ms
 Execution Time: 0.113 ms
(10 rows)
```

阿哲說：「這是用 EXPLAIN (ANALYZE, BUFFERS) 實際執行兩個欄位一起查的查詢。實際查到 86 筆，Bitmap Index Scan 底下有一行 Index Searches: 1，索引被搜尋了一次。」

```
EXPLAIN (ANALYZE, BUFFERS) SELECT line_id, supplier, item, qty FROM receipt_line WHERE supplier = '港口杯行';
```

```
                                                                  QUERY PLAN                                                                  
----------------------------------------------------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on receipt_line  (cost=8.93..39.43 rows=600 width=28) (actual time=0.052..0.134 rows=600.00 loops=1)
   Recheck Cond: (supplier = '港口杯行'::text)
   Heap Blocks: exact=23
   Buffers: shared hit=25
   ->  Bitmap Index Scan on receipt_line_supplier_item_idx  (cost=0.00..8.78 rows=600 width=0) (actual time=0.035..0.035 rows=600.00 loops=1)
         Index Cond: (supplier = '港口杯行'::text)
         Index Searches: 1
         Buffers: shared hit=2
 Planning Time: 0.113 ms
 Execution Time: 0.174 ms
(10 rows)
```

淑芬說：「只查左邊欄位的查詢，實際查到 600 筆，Index Searches 也是 1。」

```
EXPLAIN (ANALYZE, BUFFERS) SELECT line_id, supplier, item, qty FROM receipt_line WHERE item = '濾紙';
```

```
                                                                  QUERY PLAN                                                                   
-----------------------------------------------------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on receipt_line  (cost=11.88..40.23 rows=428 width=28) (actual time=0.068..0.138 rows=428.00 loops=1)
   Recheck Cond: (item = '濾紙'::text)
   Heap Blocks: exact=23
   Buffers: shared hit=29
   ->  Bitmap Index Scan on receipt_line_supplier_item_idx  (cost=0.00..11.77 rows=428 width=0) (actual time=0.051..0.051 rows=428.00 loops=1)
         Index Cond: (item = '濾紙'::text)
         Index Searches: 3
         Buffers: shared hit=6
 Planning Time: 0.119 ms
 Execution Time: 0.174 ms
(10 rows)
```

老周說：「只查右邊欄位的查詢，實際查到 428 筆，Index Searches 是 3。」

阿哲說：「receipt_line 有 3 家供應商。只查 item 時，索引會依左邊 supplier 的值分別搜尋，所以是 3 次。這就是 PostgreSQL 18 開始有的 B-tree skip scan，左邊欄位沒有條件時，也能用後面欄位的條件在索引裡找資料。計畫裡沒有另外寫出 skip scan 這幾個字，要從 Index Searches 看出來。」

```
SAVEPOINT before_hash_multi;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點，再試著用 USING hash 在 supplier 和 item 兩個欄位上建立索引。」

```
CREATE INDEX receipt_line_hash ON receipt_line USING hash (supplier, item);
```

```
ERROR:  access method "hash" does not support multicolumn indexes
```

淑芬說：「錯誤是 access method hash does not support multicolumn indexes，雜湊索引不支援多欄索引。」

老周說：「交易進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_hash_multi;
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

阿哲說：「ROLLBACK，receipt_line 和索引都退回。」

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

阿哲說：「好。今天看到用多欄索引配合多個條件。在 (supplier, item) 上建立 B-tree 索引後，\d receipt_line 顯示 btree (supplier, item)。兩個欄位一起查、只查左邊的 supplier、只查右邊的 item，三種查詢的預設計畫都用了 Bitmap Index Scan on receipt_line_supplier_item_idx。用 EXPLAIN ANALYZE 看，前兩種的 Index Searches 是 1，只查右邊欄位的是 3，和 3 家供應商的數目一樣。雜湊索引不支援多欄索引，出錯後回到儲存點就能繼續。」

下面是實際在終端機跑過的畫面。

![第八十七篇終端機畫面：用多欄索引配合多個條件](/images/posts/pg-71-multicolumn-index/terminal.png)
