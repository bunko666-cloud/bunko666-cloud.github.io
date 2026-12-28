---
title: "用平行查詢讓幾個工作者一起讀取資料"
date: 2026-12-29T06:37:34+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "平行查詢", "EXPLAIN ANALYZE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 work_mem 比較記憶體和磁碟上的排序，這一篇用二十萬筆示範資料看平行查詢。max_parallel_workers_per_gather 設成 0 時只有 Seq Scan，設成 2 時出現 Gather。再替示範資料表設定 parallel_workers，比較 Workers Planned 和 Workers Launched，看到資料表的設定仍受上限限制。最後 ROLLBACK，設定回到 2，purchase 和 vendor 沒有改變。"
---

上一篇：[用 work_mem 比較記憶體和磁碟上的排序](/posts/pg-116-work-mem/)

# 用平行查詢讓幾個工作者一起讀取資料

淑芬說：「資料很多的時候，一個查詢可以分給幾個工作者一起做嗎。」

阿哲說：「可以，這叫平行查詢。PostgreSQL 會依資料表大小和設定，決定要不要使用平行工作者。」

老周說：「那我們從執行計畫看看，它到底用了幾個。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「還是示範用的採購目錄。」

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
SHOW max_parallel_workers_per_gather;
```

阿哲說：「先看目前的 max_parallel_workers_per_gather。」

```
 max_parallel_workers_per_gather 
---------------------------------
 2
(1 row)
```

老周說：「現在是 2。這是一個 Gather 節點最多可以規劃幾個平行工作者。」

```
BEGIN;
```

淑芬說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE parallel_demo (id integer, supplier text, qty integer);
```

阿哲說：「建立示範資料表 parallel_demo。」

```
CREATE TABLE
```

```
INSERT INTO parallel_demo
SELECT n, CASE WHEN n % 2 = 0 THEN '山嵐茶行' ELSE '青山紙品' END, n % 100
FROM generate_series(1, 200000) AS n;
```

老周說：「放入二十萬筆資料。」

```
INSERT 0 200000
```

淑芬說：「回覆 INSERT 0 200000。」

```
ANALYZE parallel_demo;
```

阿哲說：「用 ANALYZE 收集統計資料。」

```
ANALYZE
```

```
SELECT pg_size_pretty(pg_relation_size('parallel_demo')) AS table_size;
```

老周說：「看看這張表有多大。」

```
 table_size 
------------
 10192 kB
(1 row)
```

淑芬說：「大小是 10192 kB。」

```
SHOW min_parallel_table_scan_size;
```

阿哲說：「再看 min_parallel_table_scan_size。」

```
 min_parallel_table_scan_size 
------------------------------
 8MB
(1 row)
```

老周說：「是 8MB。資料表小於這個大小時，PostgreSQL 通常不會考慮平行掃描。這張示範表已經超過了。」

```
SET LOCAL max_parallel_workers_per_gather = 0;
```

淑芬說：「先把這個交易裡的 max_parallel_workers_per_gather 設成 0，不用平行工作者。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT count(*), sum(qty) FROM parallel_demo;
```

阿哲說：「計算整張表的筆數和數量總和。關掉時間、摘要、成本和緩衝區的顯示，專心看計畫。」

```
                           QUERY PLAN                            
-----------------------------------------------------------------
 Aggregate (actual rows=1.00 loops=1)
   ->  Seq Scan on parallel_demo (actual rows=200000.00 loops=1)
(2 rows)
```

老周說：「只有一個 Seq Scan，讀了二十萬筆，再由 Aggregate 計算。」

```
SET LOCAL max_parallel_workers_per_gather = 2;
```

淑芬說：「改成 2。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT count(*), sum(qty) FROM parallel_demo;
```

阿哲說：「執行同一個查詢。」

```
                                      QUERY PLAN                                      
--------------------------------------------------------------------------------------
 Finalize Aggregate (actual rows=1.00 loops=1)
   ->  Gather (actual rows=2.00 loops=1)
         Workers Planned: 1
         Workers Launched: 1
         ->  Partial Aggregate (actual rows=1.00 loops=2)
               ->  Parallel Seq Scan on parallel_demo (actual rows=100000.00 loops=2)
(6 rows)
```

老周說：「出現了 Gather。Workers Planned 是 1，Workers Launched 是 1，表示計畫用一個平行工作者，實際也啟動了一個。設成 2 只是上限，不會一定用到兩個。」

```
ALTER TABLE parallel_demo SET (parallel_workers = 2);
```

淑芬說：「替這張示範表指定 parallel_workers 為 2。」

```
ALTER TABLE
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT count(*), sum(qty) FROM parallel_demo;
```

阿哲說：「再看一次計畫。」

```
                                     QUERY PLAN                                      
-------------------------------------------------------------------------------------
 Finalize Aggregate (actual rows=1.00 loops=1)
   ->  Gather (actual rows=3.00 loops=1)
         Workers Planned: 2
         Workers Launched: 2
         ->  Partial Aggregate (actual rows=1.00 loops=3)
               ->  Parallel Seq Scan on parallel_demo (actual rows=66666.67 loops=3)
(6 rows)
```

老周說：「這次 Workers Planned 和 Workers Launched 都是 2。Parallel Seq Scan 的 loops 是 3，因為兩個平行工作者之外，原本的連線也一起讀取。每次平均讀取 66666.67 筆。」

```
ALTER TABLE parallel_demo SET (parallel_workers = 4);
```

淑芬說：「把這張表的 parallel_workers 改成 4。」

```
ALTER TABLE
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT count(*), sum(qty) FROM parallel_demo;
```

阿哲說：「再執行同一個查詢。」

```
                                     QUERY PLAN                                      
-------------------------------------------------------------------------------------
 Finalize Aggregate (actual rows=1.00 loops=1)
   ->  Gather (actual rows=3.00 loops=1)
         Workers Planned: 2
         Workers Launched: 2
         ->  Partial Aggregate (actual rows=1.00 loops=3)
               ->  Parallel Seq Scan on parallel_demo (actual rows=66666.67 loops=3)
(6 rows)
```

老周說：「還是 2 個，因為 max_parallel_workers_per_gather 目前限制為 2。」

```
SET LOCAL max_parallel_workers_per_gather = 4;
```

淑芬說：「把這個交易的上限改成 4。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT count(*), sum(qty) FROM parallel_demo;
```

阿哲說：「再看一次。」

```
                                     QUERY PLAN                                      
-------------------------------------------------------------------------------------
 Finalize Aggregate (actual rows=1.00 loops=1)
   ->  Gather (actual rows=5.00 loops=1)
         Workers Planned: 4
         Workers Launched: 4
         ->  Partial Aggregate (actual rows=1.00 loops=5)
               ->  Parallel Seq Scan on parallel_demo (actual rows=40000.00 loops=5)
(6 rows)
```

老周說：「現在計畫和啟動的都是 4 個。loops 是 5，每次平均讀取 40000 筆。下面的 Partial Aggregate 先各自計算，Gather 收集起來，最上面的 Finalize Aggregate 再合成最後結果。」

```
SELECT count(*), sum(qty) FROM parallel_demo;
```

淑芬說：「看一下實際的查詢結果。」

```
 count  |   sum   
--------+---------
 200000 | 9900000
(1 row)
```

阿哲說：「共有 200000 筆，數量總和是 9900000。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SHOW max_parallel_workers_per_gather;
```

阿哲說：「看看設定。」

```
 max_parallel_workers_per_gather 
---------------------------------
 2
(1 row)
```

老周說：「回到原本的 2。」

```
SELECT to_regclass('public.parallel_demo') IS NULL AS demo_removed;
```

淑芬說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「demo_removed 是 t，示範資料表已經不在了。」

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

老周說：「平行查詢的計畫裡可以看到 Parallel Seq Scan 和 Gather。Workers Planned 是計畫的工作者數量，Workers Launched 是實際啟動的數量。」

淑芬說：「這次示範表預設只用了 1 個平行工作者。指定資料表的 parallel_workers 後變成 2 個和 4 個，而且不會超過 max_parallel_workers_per_gather。」

阿哲說：「平行工作者是整個資料庫共用的，不是每個查詢都越多越好。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十三篇終端機畫面：用平行查詢讓幾個工作者一起讀取資料](/images/posts/pg-117-parallel-query/terminal.png)
