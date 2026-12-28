---
title: "用 MATERIALIZED 決定 WITH 查詢要不要先存結果"
date: 2026-12-29T06:42:50+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "WITH", "CTE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇比較 Hash Join、Merge Join 和 Nested Loop，這一篇用 EXPLAIN 看 WITH 查詢的 MATERIALIZED 和 NOT MATERIALIZED。只使用一次的 WITH 查詢，預設直接用索引；加上 MATERIALIZED 後，先讀取一萬筆存起來。使用兩次的 WITH 查詢，預設只讀一次資料表；改成 NOT MATERIALIZED 後，資料表讀了兩次。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[比較 Hash Join、Merge Join 和 Nested Loop](/posts/pg-118-join-methods/)

# 用 MATERIALIZED 決定 WITH 查詢要不要先存結果

淑芬說：「用 WITH 寫的查詢，資料庫會先把裡面的結果算出來存好嗎。」

阿哲說：「不一定。一般沒有副作用的 WITH 查詢，如果只使用一次，PostgreSQL 通常會把它和外面的查詢合在一起；如果使用多次，通常會先存起結果。也可以自己寫 MATERIALIZED 或 NOT MATERIALIZED 來指定。」

老周說：「那我們用執行計畫比較看看。」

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
BEGIN;
```

阿哲說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE cte_demo (id integer PRIMARY KEY, item text, qty integer);
```

老周說：「建立示範資料表 cte_demo，id 是主鍵。」

```
CREATE TABLE
```

```
INSERT INTO cte_demo
SELECT n, '品項' || n, n % 100 FROM generate_series(1, 10000) AS n;
```

淑芬說：「放入一萬筆資料。」

```
INSERT 0 10000
```

阿哲說：「回覆 INSERT 0 10000。」

```
ANALYZE cte_demo;
```

老周說：「用 ANALYZE 收集統計資料。」

```
ANALYZE
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
WITH c AS (SELECT id, item, qty FROM cte_demo)
SELECT id, item, qty FROM c WHERE id = 500;
```

淑芬說：「先用預設的 WITH，定義一個叫 c 的查詢，再從 c 找 id 500。」

```
                              QUERY PLAN                               
-----------------------------------------------------------------------
 Index Scan using cte_demo_pkey on cte_demo (actual rows=1.00 loops=1)
   Index Cond: (id = 500)
   Index Searches: 1
(3 rows)
```

阿哲說：「計畫只有 Index Scan，直接用主鍵找到 id 500。c 只用了一次，所以預設會把 c 和外面的查詢合在一起。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
WITH c AS MATERIALIZED (SELECT id, item, qty FROM cte_demo)
SELECT id, item, qty FROM c WHERE id = 500;
```

老周說：「改成 AS MATERIALIZED，要求先把 c 的結果存起來。」

```
                         QUERY PLAN                          
-------------------------------------------------------------
 CTE Scan on c (actual rows=1.00 loops=1)
   Filter: (id = 500)
   Rows Removed by Filter: 9999
   Storage: Memory  Maximum Storage: 597kB
   CTE c
     ->  Seq Scan on cte_demo (actual rows=10000.00 loops=1)
(6 rows)
```

淑芬說：「這次先用 Seq Scan 讀取一萬筆，存成 CTE c，最多用了 597kB 記憶體。再由 CTE Scan 篩選，濾掉 9999 筆，留下 1 筆。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
WITH c AS NOT MATERIALIZED (SELECT id, item, qty FROM cte_demo)
SELECT id, item, qty FROM c WHERE id = 500;
```

阿哲說：「再改成 AS NOT MATERIALIZED。」

```
                              QUERY PLAN                               
-----------------------------------------------------------------------
 Index Scan using cte_demo_pkey on cte_demo (actual rows=1.00 loops=1)
   Index Cond: (id = 500)
   Index Searches: 1
(3 rows)
```

老周說：「又回到 Index Scan，和預設的計畫一樣。」

```
WITH c AS MATERIALIZED (SELECT id, item, qty FROM cte_demo)
SELECT id, item, qty FROM c WHERE id = 500;
```

淑芬說：「實際查一下 MATERIALIZED 的結果。」

```
 id  |  item   | qty 
-----+---------+-----
 500 | 品項500 |   0
(1 row)
```

阿哲說：「找到 id 500，品項500，數量是 0。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
WITH c AS (SELECT id, item, qty FROM cte_demo WHERE qty >= 90)
SELECT (SELECT count(*) FROM c) AS big_rows,
       (SELECT sum(qty) FROM c) AS big_qty;
```

老周說：「接著讓同一個查詢使用 c 兩次。c 先取出數量大於等於 90 的資料，外面分別計算筆數和總和。」

```
                          QUERY PLAN                           
---------------------------------------------------------------
 Result (actual rows=1.00 loops=1)
   CTE c
     ->  Seq Scan on cte_demo (actual rows=1000.00 loops=1)
           Filter: (qty >= 90)
           Rows Removed by Filter: 9000
   InitPlan expr_1
     ->  Aggregate (actual rows=1.00 loops=1)
           ->  CTE Scan on c (actual rows=1000.00 loops=1)
                 Storage: Memory  Maximum Storage: 63kB
   InitPlan expr_2
     ->  Aggregate (actual rows=1.00 loops=1)
           ->  CTE Scan on c c_1 (actual rows=1000.00 loops=1)
                 Storage: Memory  Maximum Storage: 63kB
(13 rows)
```

淑芬說：「這次沒有寫 MATERIALIZED，也出現了 CTE c。cte_demo 只讀了一次，得到 1000 筆，兩個 CTE Scan 再讀取存起來的結果。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
WITH c AS NOT MATERIALIZED (SELECT id, item, qty FROM cte_demo WHERE qty >= 90)
SELECT (SELECT count(*) FROM c) AS big_rows,
       (SELECT sum(qty) FROM c) AS big_qty;
```

阿哲說：「把這個用了兩次的 c 改成 NOT MATERIALIZED。」

```
                                 QUERY PLAN                                  
-----------------------------------------------------------------------------
 Result (actual rows=1.00 loops=1)
   InitPlan expr_1
     ->  Aggregate (actual rows=1.00 loops=1)
           ->  Seq Scan on cte_demo (actual rows=1000.00 loops=1)
                 Filter: (qty >= 90)
                 Rows Removed by Filter: 9000
   InitPlan expr_2
     ->  Aggregate (actual rows=1.00 loops=1)
           ->  Seq Scan on cte_demo cte_demo_1 (actual rows=1000.00 loops=1)
                 Filter: (qty >= 90)
                 Rows Removed by Filter: 9000
(11 rows)
```

老周說：「沒有 CTE c 了，cte_demo 被循序掃描了兩次，每次都篩選 qty >= 90。」

```
WITH c AS (SELECT id, item, qty FROM cte_demo WHERE qty >= 90)
SELECT (SELECT count(*) FROM c) AS big_rows,
       (SELECT sum(qty) FROM c) AS big_qty;
```

淑芬說：「看一下實際結果。」

```
 big_rows | big_qty 
----------+---------
     1000 |   94500
(1 row)
```

阿哲說：「數量大於等於 90 的有 1000 筆，總和是 94500。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.cte_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「demo_removed 是 t，示範資料表已經不在了。」

```
\dt
```

淑芬說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只有 purchase 和 vendor。」

```
\di
```

老周說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

阿哲說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

淑芬說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

老周說：「看一下進貨。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

阿哲說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「只使用一次時，預設和 NOT MATERIALIZED 都用了 Index Scan，MATERIALIZED 則先存起一萬筆。」

阿哲說：「使用兩次時，預設會存起結果，只讀一次資料表；NOT MATERIALIZED 讓資料表讀了兩次。」

老周說：「平常可以先用預設方式，看到執行計畫和預期不同時，再決定要不要指定。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十五篇終端機畫面：用 MATERIALIZED 決定 WITH 查詢要不要先存結果](/images/posts/pg-119-cte-materialized/terminal.png)
