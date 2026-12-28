---
title: "比較 Hash Join、Merge Join 和 Nested Loop"
date: 2026-12-29T06:40:26+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JOIN", "EXPLAIN ANALYZE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用平行查詢讓幾個工作者一起讀取資料，這一篇比較三種連接資料表的方式。一千個品項和三千筆訂單，預設使用 Hash Join。在交易裡依序關閉 enable_hashjoin 和 enable_mergejoin，同一個查詢改用 Merge Join 和 Nested Loop，三次都得到 3000 筆。恢復設定後，只查一筆訂單時預設使用 Nested Loop。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用平行查詢讓幾個工作者一起讀取資料](/posts/pg-117-parallel-query/)

# 比較 Hash Join、Merge Join 和 Nested Loop

淑芬說：「同樣是用 JOIN 把兩張表接起來，資料庫每次做的方式都一樣嗎。」

阿哲說：「不一定。常見的有 Hash Join、Merge Join 和 Nested Loop。今天用同一組示範資料，看看這三種執行計畫。」

老周說：「方式不同，查出來的資料應該還是一樣吧。」

阿哲說：「對，我們也會一起看結果的筆數。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
BEGIN;
```

淑芬說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE join_item_demo (id integer PRIMARY KEY, item text);
```

阿哲說：「建立品項示範表 join_item_demo，id 是主鍵。」

```
CREATE TABLE
```

```
CREATE TABLE join_order_demo (id integer PRIMARY KEY, item_id integer, qty integer);
```

老周說：「再建訂單示範表 join_order_demo，用 item_id 對應品項。」

```
CREATE TABLE
```

```
INSERT INTO join_item_demo
SELECT n, '品項' || n FROM generate_series(1, 1000) AS n;
```

淑芬說：「放入一千個品項。」

```
INSERT 0 1000
```

阿哲說：「回覆 INSERT 0 1000。」

```
INSERT INTO join_order_demo
SELECT n, 1 + n % 1000, n % 10 FROM generate_series(1, 3000) AS n;
```

老周說：「再放入三千筆訂單。」

```
INSERT 0 3000
```

淑芬說：「回覆 INSERT 0 3000。」

```
ANALYZE join_item_demo;
```

阿哲說：「收集品項表的統計資料。」

```
ANALYZE
```

```
ANALYZE join_order_demo;
```

老周說：「也收集訂單表的統計資料。」

```
ANALYZE
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT o.id, i.item, o.qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id;
```

淑芬說：「先看預設情況下，PostgreSQL 怎麼連接這兩張表。」

```
                               QUERY PLAN                               
------------------------------------------------------------------------
 Hash Join (actual rows=3000.00 loops=1)
   Hash Cond: (o.item_id = i.id)
   ->  Seq Scan on join_order_demo o (actual rows=3000.00 loops=1)
   ->  Hash (actual rows=1000.00 loops=1)
         Buckets: 1024  Batches: 1  Memory Usage: 55kB
         ->  Seq Scan on join_item_demo i (actual rows=1000.00 loops=1)
(6 rows)
```

阿哲說：「預設是 Hash Join。它先把一千個品項做成雜湊表，再讀取三千筆訂單，找出相同的品項編號。結果是 3000 筆。」

```
SET LOCAL enable_hashjoin = off;
```

老周說：「在這個交易裡關閉 enable_hashjoin，讓規劃器盡量不要用 Hash Join。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT o.id, i.item, o.qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id;
```

淑芬說：「執行同一個查詢。」

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Merge Join (actual rows=3000.00 loops=1)
   Merge Cond: (i.id = o.item_id)
   ->  Index Scan using join_item_demo_pkey on join_item_demo i (actual rows=1000.00 loops=1)
         Index Searches: 1
   ->  Sort (actual rows=3000.00 loops=1)
         Sort Key: o.item_id
         Sort Method: quicksort  Memory: 190kB
         ->  Seq Scan on join_order_demo o (actual rows=3000.00 loops=1)
(8 rows)
```

阿哲說：「這次是 Merge Join。品項表透過主鍵索引依序讀取，訂單表先依 item_id 排序，兩邊都排好順序後再配對。結果仍是 3000 筆。」

```
SET LOCAL enable_mergejoin = off;
```

老周說：「再關閉 enable_mergejoin。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT o.id, i.item, o.qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id;
```

淑芬說：「再看一次同一個查詢。」

```
                                             QUERY PLAN                                             
----------------------------------------------------------------------------------------------------
 Nested Loop (actual rows=3000.00 loops=1)
   ->  Seq Scan on join_order_demo o (actual rows=3000.00 loops=1)
   ->  Memoize (actual rows=1.00 loops=3000)
         Cache Key: o.item_id
         Cache Mode: logical
         Hits: 2000  Misses: 1000  Evictions: 0  Overflows: 0  Memory Usage: 114kB
         ->  Index Scan using join_item_demo_pkey on join_item_demo i (actual rows=1.00 loops=1000)
               Index Cond: (id = o.item_id)
               Index Searches: 1000
(9 rows)
```

阿哲說：「這次是 Nested Loop，逐筆讀取訂單，再到品項表找對應的品項。中間的 Memoize 記住查過的結果，Hits 是 2000，Misses 是 1000，所以底下的索引掃描只執行了 1000 次。」

```
SELECT count(*) AS joined_rows, sum(o.qty) AS total_qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id;
```

老周說：「數一下連接後的筆數和數量總和。」

```
 joined_rows | total_qty 
-------------+-----------
        3000 |     13500
(1 row)
```

淑芬說：「連接後有 3000 筆，數量總和是 13500。」

```
SET LOCAL enable_hashjoin = on;
```

阿哲說：「重新開啟 enable_hashjoin。」

```
SET
```

```
SET LOCAL enable_mergejoin = on;
```

老周說：「也重新開啟 enable_mergejoin。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT o.id, i.item, o.qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id
WHERE o.id = 3;
```

淑芬說：「現在三種方式都可以用，只查編號 3 的訂單。」

```
                                         QUERY PLAN                                          
---------------------------------------------------------------------------------------------
 Nested Loop (actual rows=1.00 loops=1)
   ->  Index Scan using join_order_demo_pkey on join_order_demo o (actual rows=1.00 loops=1)
         Index Cond: (id = 3)
         Index Searches: 1
   ->  Index Scan using join_item_demo_pkey on join_item_demo i (actual rows=1.00 loops=1)
         Index Cond: (id = o.item_id)
         Index Searches: 1
(7 rows)
```

阿哲說：「這次 PostgreSQL 自己選了 Nested Loop。先用索引找到一筆訂單，再用索引找到對應的品項。」

```
SELECT o.id, i.item, o.qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id
WHERE o.id = 3;
```

老周說：「看一下這一筆的內容。」

```
 id | item  | qty 
----+-------+-----
  3 | 品項4 |   3
(1 row)
```

淑芬說：「訂單 3 對應品項4，數量是 3。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT o.id, i.item, o.qty
FROM join_order_demo o JOIN join_item_demo i ON i.id = o.item_id;
```

阿哲說：「最後再看一次沒有篩選條件的查詢。」

```
                               QUERY PLAN                               
------------------------------------------------------------------------
 Hash Join (actual rows=3000.00 loops=1)
   Hash Cond: (o.item_id = i.id)
   ->  Seq Scan on join_order_demo o (actual rows=3000.00 loops=1)
   ->  Hash (actual rows=1000.00 loops=1)
         Buckets: 1024  Batches: 1  Memory Usage: 55kB
         ->  Seq Scan on join_item_demo i (actual rows=1000.00 loops=1)
(6 rows)
```

老周說：「又回到預設的 Hash Join。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SHOW enable_hashjoin;
```

老周說：「確認 enable_hashjoin。」

```
 enable_hashjoin 
-----------------
 on
(1 row)
```

淑芬說：「是 on。」

```
SHOW enable_mergejoin;
```

阿哲說：「enable_mergejoin 呢。」

```
 enable_mergejoin 
------------------
 on
(1 row)
```

老周說：「也是 on。」

```
SELECT to_regclass('public.join_item_demo') IS NULL AS item_removed,
       to_regclass('public.join_order_demo') IS NULL AS order_removed;
```

淑芬說：「確認兩張示範資料表。」

```
 item_removed | order_removed 
--------------+---------------
 t            | t
(1 row)
```

阿哲說：「item_removed 和 order_removed 都是 t，兩張示範表已經不在了。」

```
\dt
```

老周說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

淑芬說：「只有 purchase 和 vendor。」

```
\di
```

阿哲說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

老周說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

淑芬說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

阿哲說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

老周說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

阿哲說：「看一下進貨。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

淑芬說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

阿哲說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

老周說：「Hash Join 先建立雜湊表，Merge Join 配對兩邊排好順序的資料，Nested Loop 則逐筆尋找另一邊的資料。」

淑芬說：「這些 enable_ 開關適合在交易裡暫時比較計畫。關掉之後，規劃器會盡量避免使用那種方式，但不保證完全不用。」

阿哲說：「平常還是讓 PostgreSQL 自己選比較好。今天只查一筆訂單時，它就自己選了 Nested Loop。示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十四篇終端機畫面：比較 Hash Join、Merge Join 和 Nested Loop](/images/posts/pg-118-join-methods/terminal.png)
