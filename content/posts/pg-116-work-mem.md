---
title: "用 work_mem 比較記憶體和磁碟上的排序"
date: 2026-12-29T06:34:49+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "work_mem", "EXPLAIN ANALYZE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 CREATE STATISTICS 記錄欄位之間的關係，這一篇用 SET LOCAL work_mem 比較排序和分組的方式。一萬筆示範資料在 work_mem 為 64kB 時，排序是 external merge，使用磁碟 312kB；改成 8MB 後是 quicksort，使用記憶體 775kB。加上 LIMIT 3 則是 top-N heapsort。分組加總的 HashAggregate 也從 5 批變成 1 批。最後 ROLLBACK，work_mem 回到 4MB，purchase 和 vendor 沒有改變。"
---

上一篇：[用 CREATE STATISTICS 記錄欄位之間的關係](/posts/pg-115-extended-statistics/)

# 用 work_mem 比較記憶體和磁碟上的排序

淑芬說：「資料很多的時候，排序都是在記憶體裡做的嗎。」

阿哲說：「不一定。work_mem 會影響排序和雜湊運算能用多少記憶體。不夠用時，PostgreSQL 會把一部分資料寫到暫存檔。今天用同一張示範資料表比較兩種大小。」

老周說：「改這個設定會影響其他人嗎。」

阿哲說：「我們在交易裡用 SET LOCAL，交易結束就會恢復。」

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
SHOW work_mem;
```

淑芬說：「先看目前的 work_mem。」

```
 work_mem 
----------
 4MB
(1 row)
```

阿哲說：「現在是 4MB。」

```
BEGIN;
```

老周說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE sort_demo (id integer, item text, qty integer);
```

淑芬說：「建立示範資料表 sort_demo，記錄編號、品名和數量。」

```
CREATE TABLE
```

```
INSERT INTO sort_demo
SELECT n, '品項' || (n % 2000), (n * 37) % 10000
FROM generate_series(1, 10000) AS n;
```

阿哲說：「放入一萬筆，品名有兩千種。」

```
INSERT 0 10000
```

老周說：「回覆 INSERT 0 10000。」

```
ANALYZE sort_demo;
```

淑芬說：「用 ANALYZE 收集統計資料。」

```
ANALYZE
```

```
SET LOCAL work_mem = '64kB';
```

阿哲說：「用 SET LOCAL 把這個交易裡的 work_mem 設成 64kB。」

```
SET
```

```
SHOW work_mem;
```

老周說：「確認一下。」

```
 work_mem 
----------
 64kB
(1 row)
```

淑芬說：「現在是 64kB。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF)
SELECT id, item, qty FROM sort_demo ORDER BY qty, id;
```

阿哲說：「實際執行依數量和編號排序的查詢。關掉時間、摘要和成本的顯示，專心看排序方式。」

```
                         QUERY PLAN                         
------------------------------------------------------------
 Sort (actual rows=10000.00 loops=1)
   Sort Key: qty, id
   Sort Method: external merge  Disk: 312kB
   Buffers: shared hit=64, temp read=77 written=86
   ->  Seq Scan on sort_demo (actual rows=10000.00 loops=1)
         Buffers: shared hit=64
 Planning:
   Buffers: shared hit=18
(8 rows)
```

老周說：「Sort Method 是 external merge，Disk: 312kB。記憶體不夠，排序時用到了磁碟上的暫存空間。Buffers 裡也有 temp read=77 written=86。」

```
SET LOCAL work_mem = '8MB';
```

淑芬說：「改成 8MB。」

```
SET
```

```
SHOW work_mem;
```

阿哲說：「再確認一次。」

```
 work_mem 
----------
 8MB
(1 row)
```

老周說：「現在是 8MB。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF)
SELECT id, item, qty FROM sort_demo ORDER BY qty, id;
```

淑芬說：「執行同一個排序查詢。」

```
                         QUERY PLAN                         
------------------------------------------------------------
 Sort (actual rows=10000.00 loops=1)
   Sort Key: qty, id
   Sort Method: quicksort  Memory: 775kB
   Buffers: shared hit=64
   ->  Seq Scan on sort_demo (actual rows=10000.00 loops=1)
         Buffers: shared hit=64
(6 rows)
```

阿哲說：「這次是 quicksort，Memory: 775kB，整個排序在記憶體裡完成，也沒有 temp 的讀寫。兩次都排序了一萬筆。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF)
SELECT id, item, qty FROM sort_demo ORDER BY qty, id LIMIT 3;
```

老周說：「如果只要前三筆呢。」

```
                            QUERY PLAN                            
------------------------------------------------------------------
 Limit (actual rows=3.00 loops=1)
   Buffers: shared hit=64
   ->  Sort (actual rows=3.00 loops=1)
         Sort Key: qty, id
         Sort Method: top-N heapsort  Memory: 25kB
         Buffers: shared hit=64
         ->  Seq Scan on sort_demo (actual rows=10000.00 loops=1)
               Buffers: shared hit=64
(8 rows)
```

淑芬說：「這次是 top-N heapsort，Memory: 25kB。只保留最前面的三筆，用的記憶體少很多。」

```
SET LOCAL work_mem = '64kB';
```

阿哲說：「再改回 64kB，看看分組加總。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF)
SELECT count(*) FROM (SELECT item, sum(qty) FROM sort_demo GROUP BY item) t;
```

老周說：「裡面的查詢依品名分組加總，外面數有幾組。」

```
                            QUERY PLAN                            
------------------------------------------------------------------
 Aggregate (actual rows=1.00 loops=1)
   Buffers: shared hit=64, temp read=5 written=27
   ->  HashAggregate (actual rows=2000.00 loops=1)
         Group Key: sort_demo.item
         Batches: 5  Memory Usage: 185kB  Disk Usage: 200kB
         Buffers: shared hit=64, temp read=5 written=27
         ->  Seq Scan on sort_demo (actual rows=10000.00 loops=1)
               Buffers: shared hit=64
 Planning:
   Buffers: shared hit=38
(10 rows)
```

淑芬說：「HashAggregate 分成 2000 組，Batches: 5，Disk Usage: 200kB。分組時分成五批，也用到了磁碟。」

```
SET LOCAL work_mem = '8MB';
```

阿哲說：「再改成 8MB。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF)
SELECT count(*) FROM (SELECT item, sum(qty) FROM sort_demo GROUP BY item) t;
```

老周說：「執行同一個分組查詢。」

```
                            QUERY PLAN                            
------------------------------------------------------------------
 Aggregate (actual rows=1.00 loops=1)
   Buffers: shared hit=64
   ->  HashAggregate (actual rows=2000.00 loops=1)
         Group Key: sort_demo.item
         Batches: 1  Memory Usage: 153kB
         Buffers: shared hit=64
         ->  Seq Scan on sort_demo (actual rows=10000.00 loops=1)
               Buffers: shared hit=64
(8 rows)
```

淑芬說：「還是 2000 組，這次 Batches: 1，Memory Usage: 153kB，沒有顯示 Disk Usage。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SHOW work_mem;
```

淑芬說：「看看 work_mem。」

```
 work_mem 
----------
 4MB
(1 row)
```

阿哲說：「回到原本的 4MB。SET LOCAL 只在剛才的交易裡有效。」

```
SELECT to_regclass('public.sort_demo') IS NULL AS demo_removed;
```

老周說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「demo_removed 是 t，示範資料表已經不在了。」

```
\dt
```

阿哲說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor。」

```
\di
```

淑芬說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

阿哲說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

阿哲說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

老周說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

淑芬說：「看一下進貨。」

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

阿哲說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

老周說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「同一萬筆資料，work_mem 是 64kB 時排序用了磁碟，改成 8MB 後在記憶體裡完成。分組加總也有類似的差別。」

老周說：「看到 external merge 或 HashAggregate 的 Disk Usage，就知道這次運算用到了磁碟。」

淑芬說：「不過每個排序或雜湊運算都可能各用一份記憶體，同時執行的查詢多時，不能把 work_mem 隨意調得很大。需要時可以像今天這樣，只在一個交易裡調整。」

下面是實際在終端機跑過的畫面。

![第一百三十二篇終端機畫面：用 work_mem 比較記憶體和磁碟上的排序](/images/posts/pg-116-work-mem/terminal.png)
