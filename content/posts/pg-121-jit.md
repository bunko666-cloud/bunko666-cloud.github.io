---
title: "用 JIT 在執行查詢時編譯運算式"
date: 2026-12-29T06:48:08+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JIT", "EXPLAIN ANALYZE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 ON COMMIT 決定暫存表在提交後留下什麼，這一篇在交易裡開啟 JIT，從 EXPLAIN ANALYZE 看查詢有沒有使用 JIT。查詢的估計成本低於 jit_above_cost 時不會使用 JIT；降低門檻後出現 JIT，再降低另外兩個門檻，Inlining 和 Optimization 變成 true。開啟和關閉 JIT 的計算結果相同。最後 ROLLBACK，設定恢復原狀，purchase 和 vendor 沒有改變。"
---

上一篇：[用 ON COMMIT 決定暫存表在提交後留下什麼](/posts/pg-120-temp-on-commit/)

# 用 JIT 在執行查詢時編譯運算式

淑芬說：「資料庫計算很多筆資料時，可以把計算式先編譯成機器看得懂的指令嗎。」

阿哲說：「可以，PostgreSQL 的 JIT 會在執行查詢時編譯運算式。編譯本身也需要時間，所以通常只在估計成本比較高的查詢使用。」

老周說：「我們從執行計畫看看它什麼時候會出現。」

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
SHOW jit;
```

阿哲說：「先看目前有沒有開啟 JIT。」

```
 jit 
-----
 off
(1 row)
```

老周說：「jit 是 off，目前沒有開啟。」

```
BEGIN;
```

淑芬說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE jit_demo (id integer, qty integer, price integer);
```

阿哲說：「建立示範資料表 jit_demo，記錄編號、數量和單價。」

```
CREATE TABLE
```

```
INSERT INTO jit_demo
SELECT n, n % 100, 10 + n % 20 FROM generate_series(1, 1000) AS n;
```

老周說：「放入一千筆資料。」

```
INSERT 0 1000
```

淑芬說：「回覆 INSERT 0 1000。」

```
ANALYZE jit_demo;
```

阿哲說：「用 ANALYZE 收集統計資料。」

```
ANALYZE
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, BUFFERS OFF)
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

老周說：「看一個計算式的執行計畫，只計算數量大於 10 的資料。」

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Aggregate  (cost=27.40..27.41 rows=1 width=8) (actual rows=1.00 loops=1)
   ->  Seq Scan on jit_demo  (cost=0.00..18.50 rows=890 width=8) (actual rows=890.00 loops=1)
         Filter: (qty > 10)
         Rows Removed by Filter: 110
(4 rows)
```

淑芬說：「計畫裡沒有 JIT。最上面的估計成本是 27.41。」

```
SET LOCAL jit = on;
```

阿哲說：「用 SET LOCAL 在這個交易裡開啟 JIT。」

```
SET
```

```
SHOW jit_above_cost;
```

老周說：「看看 jit_above_cost。」

```
 jit_above_cost 
----------------
 100000
(1 row)
```

淑芬說：「jit_above_cost 是 100000。查詢的估計成本要超過這個門檻，才會使用 JIT。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, BUFFERS OFF)
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

阿哲說：「再執行同一個查詢。」

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Aggregate  (cost=27.40..27.41 rows=1 width=8) (actual rows=1.00 loops=1)
   ->  Seq Scan on jit_demo  (cost=0.00..18.50 rows=890 width=8) (actual rows=890.00 loops=1)
         Filter: (qty > 10)
         Rows Removed by Filter: 110
(4 rows)
```

老周說：「還是沒有 JIT，因為 27.41 遠低於 100000。只開啟 JIT，不代表每個查詢都會用到。」

```
SET LOCAL jit_above_cost = 0;
```

淑芬說：「為了示範，把這個交易裡的門檻降到 0。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, BUFFERS OFF)
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

阿哲說：「再看一次計畫。」

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Aggregate  (cost=27.40..27.41 rows=1 width=8) (actual rows=1.00 loops=1)
   ->  Seq Scan on jit_demo  (cost=0.00..18.50 rows=890 width=8) (actual rows=890.00 loops=1)
         Filter: (qty > 10)
         Rows Removed by Filter: 110
 JIT:
   Functions: 5
   Options: Inlining false, Optimization false, Expressions true, Deforming true
(7 rows)
```

老周說：「多了 JIT 這一段，Functions 是 5。Expressions 和 Deforming 是 true，分別表示編譯了運算式和讀取資料列的步驟。Inlining 和 Optimization 還是 false。」

```
SET LOCAL jit_inline_above_cost = 0;
```

淑芬說：「把內嵌函式的門檻也降到 0。」

```
SET
```

```
SET LOCAL jit_optimize_above_cost = 0;
```

阿哲說：「再把最佳化的門檻降到 0。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, BUFFERS OFF)
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

老周說：「再看一次。」

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Aggregate  (cost=27.40..27.41 rows=1 width=8) (actual rows=1.00 loops=1)
   ->  Seq Scan on jit_demo  (cost=0.00..18.50 rows=890 width=8) (actual rows=890.00 loops=1)
         Filter: (qty > 10)
         Rows Removed by Filter: 110
 JIT:
   Functions: 5
   Options: Inlining true, Optimization true, Expressions true, Deforming true
(7 rows)
```

淑芬說：「這次 Inlining 和 Optimization 都變成 true。」

```
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

阿哲說：「實際算出結果。」

```
   sum   
---------
 1020250
(1 row)
```

老周說：「結果是 1020250。」

```
SET LOCAL jit = off;
```

淑芬說：「關閉 JIT，其他門檻先不動。」

```
SET
```

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, BUFFERS OFF)
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

阿哲說：「再看執行計畫。」

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Aggregate  (cost=27.40..27.41 rows=1 width=8) (actual rows=1.00 loops=1)
   ->  Seq Scan on jit_demo  (cost=0.00..18.50 rows=890 width=8) (actual rows=890.00 loops=1)
         Filter: (qty > 10)
         Rows Removed by Filter: 110
(4 rows)
```

老周說：「JIT 這一段不見了。jit 是總開關，關閉後就不會使用 JIT。」

```
SELECT sum(qty * price + qty - price) FROM jit_demo WHERE qty > 10;
```

淑芬說：「再算一次結果。」

```
   sum   
---------
 1020250
(1 row)
```

阿哲說：「還是 1020250，開啟或關閉 JIT，結果都一樣。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SHOW jit;
```

阿哲說：「確認 JIT 設定。」

```
 jit 
-----
 off
(1 row)
```

老周說：「回到原本的 off。」

```
SHOW jit_above_cost;
```

淑芬說：「門檻呢。」

```
 jit_above_cost 
----------------
 100000
(1 row)
```

阿哲說：「也回到原本的 100000。」

```
SELECT to_regclass('public.jit_demo') IS NULL AS demo_removed;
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

阿哲說：「JIT 要先開啟，而且查詢的估計成本要超過 jit_above_cost，才會出現在執行計畫裡。」

老周說：「Inlining 和 Optimization 還有各自的門檻。這次開啟和關閉 JIT，算出來都是 1020250。」

淑芬說：「今天降低門檻只是為了在小表上示範，平常不用為了小查詢開啟這些設定。示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十七篇終端機畫面：用 JIT 在執行查詢時編譯運算式](/images/posts/pg-121-jit/terminal.png)
