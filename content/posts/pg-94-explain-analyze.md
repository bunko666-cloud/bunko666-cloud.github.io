---
title: "用 EXPLAIN ANALYZE 看查詢實際執行的時間"
date: 2026-12-29T04:52:14+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "EXPLAIN ANALYZE", "查詢計畫", "BUFFERS"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 fillfactor 保留資料頁的空間，這一篇用 EXPLAIN ANALYZE 看查詢實際執行的時間。第五十六篇看過的 EXPLAIN 只列出計畫和估計的 cost、rows，沒有實際時間。加上 ANALYZE 之後，PostgreSQL 會真的執行查詢，在計畫旁邊寫出 actual time、實際列數 rows 和 loops，最後列出 Planning Time 和 Execution Time。PostgreSQL 19 的 EXPLAIN ANALYZE 預設就會列出 Buffers。purchase 的查詢估計 5 列，實際也是 5 列。接著在交易裡建立示範資料表 ea_demo，放進 1000 筆，對 UPDATE 和 DELETE 做 EXPLAIN ANALYZE，Seq Scan 估計 400 筆，實際是 100 筆。看完之後 ROLLBACK，示範資料表一起消失，purchase 和 vendor 沒有改變。"
---

上一篇：[用 fillfactor 保留資料頁的空間](/posts/pg-93-fillfactor/)

# 用 EXPLAIN ANALYZE 看查詢實際執行的時間

淑芬說：「上一篇用 fillfactor 保留資料頁的空間。第五十六篇用 EXPLAIN 看查詢怎麼執行，計畫裡的 rows 是估計的。實際執行花了多少時間、得到幾列，要怎麼看。」

阿哲說：「在 EXPLAIN 後面加上 ANALYZE。EXPLAIN 只做計畫，EXPLAIN ANALYZE 會真的把句子執行一次，再把實際的時間和列數寫在計畫旁邊。第五十六篇最後有看過一次，今天把幾個相關的步驟一起看。」

老周說：「時間每次跑都不一樣嗎。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「時間每次執行都可能不同，今天照畫面上這一次的數字來看。purchase 和 vendor 只讀不改。要看 UPDATE 和 DELETE 的時候，另外在交易裡建立示範資料表，看完再 ROLLBACK。」

```
pwd
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，已經連進 island_light。」

阿哲說：「先用第五十六篇看過的 EXPLAIN，看一句簡單的 SELECT。讀出 purchase 的 item、qty、supplier，照 item 排序。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
                          QUERY PLAN                           
---------------------------------------------------------------
 Sort  (cost=1.11..1.12 rows=5 width=68)
   Sort Key: item
   ->  Seq Scan on purchase  (cost=0.00..1.05 rows=5 width=68)
(3 rows)
```

老周說：「計畫有三行。最上面是 Sort，後面括號裡是 cost=1.11..1.12 rows=5 width=68。下面是 Sort Key: item，再下面是 Seq Scan on purchase，括號裡是 cost=0.00..1.05 rows=5 width=68。」

阿哲說：「這些都是規劃器的估計。cost 是估計的成本，rows 是估計會得到的列數，width 是估計每一列的位元組數。計畫裡沒有 actual time，也沒有實際的列數，因為 EXPLAIN 只做計畫，沒有真的執行這句 SELECT。」

```
EXPLAIN ANALYZE SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
                                                 QUERY PLAN                                                 
------------------------------------------------------------------------------------------------------------
 Sort  (cost=1.11..1.12 rows=5 width=68) (actual time=0.116..0.117 rows=5.00 loops=1)
   Sort Key: item
   Sort Method: quicksort  Memory: 25kB
   Buffers: shared hit=4
   ->  Seq Scan on purchase  (cost=0.00..1.05 rows=5 width=68) (actual time=0.028..0.029 rows=5.00 loops=1)
         Buffers: shared hit=1
 Planning Time: 0.091 ms
 Execution Time: 0.138 ms
(8 rows)
```

淑芬說：「計畫變長了。第一行 Sort 後面多了一個括號，寫著 actual time=0.116..0.117 rows=5.00 loops=1。下面多了 Sort Method: quicksort  Memory: 25kB 和 Buffers: shared hit=4。Seq Scan 那一行後面也多了 actual time=0.028..0.029 rows=5.00 loops=1，再下面是 Buffers: shared hit=1。最後兩行是 Planning Time: 0.091 ms 和 Execution Time: 0.138 ms。」

阿哲說：「加上 ANALYZE 之後，PostgreSQL 會真的執行這句 SELECT，再把實際的數字寫在計畫旁邊。actual time 的單位是毫秒，前面是這一步拿到第一列的時間，後面是這一步做完的時間。rows=5.00 是實際得到的列數，loops=1 是這一步執行了 1 次。Planning Time 是做出計畫花的時間，Execution Time 是實際執行花的時間。」

老周說：「估計的 rows 和實際的 rows 要怎麼比。」

阿哲說：「看同一行的兩個括號。Sort 估計 rows=5，實際 rows=5.00。Seq Scan 估計 rows=5，實際也是 rows=5.00。這一句估計和實際一樣，都是 5 列。不過估計不一定每次都準，後面會看到不一樣的例子。」

淑芬說：「剛才沒有寫 BUFFERS，畫面上卻已經有 Buffers: shared hit=4。再加上 BUFFERS，會不會多出東西。」

阿哲說：「這台是 PostgreSQL 19。從 PostgreSQL 18 開始，EXPLAIN ANALYZE 預設就會列出 Buffers，所以剛才已經看得到。我們還是明確寫一次 EXPLAIN (ANALYZE, BUFFERS)，確認結果。」

```
EXPLAIN (ANALYZE, BUFFERS) SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
                                                 QUERY PLAN                                                 
------------------------------------------------------------------------------------------------------------
 Sort  (cost=1.11..1.12 rows=5 width=68) (actual time=0.044..0.045 rows=5.00 loops=1)
   Sort Key: item
   Sort Method: quicksort  Memory: 25kB
   Buffers: shared hit=1
   ->  Seq Scan on purchase  (cost=0.00..1.05 rows=5 width=68) (actual time=0.025..0.026 rows=5.00 loops=1)
         Buffers: shared hit=1
 Planning Time: 0.092 ms
 Execution Time: 0.069 ms
(8 rows)
```

老周說：「計畫的內容和剛才差不多。Sort 下面是 Buffers: shared hit=1，Seq Scan 下面是 Buffers: shared hit=1。時間變成 actual time=0.044..0.045，Execution Time: 0.069 ms。」

阿哲說：「Buffers 是這一步用到的資料頁。shared hit 表示資料頁已經在共用的記憶體裡，直接從記憶體讀到。剛才 Sort 那一行是 shared hit=4，這一次是 shared hit=1，同一句查詢，用到的頁數也可能因為前面有沒有讀過而不一樣。時間也和剛才不同，這些時間每次執行都可能改變，不能當成固定的數字。」

淑芬說：「再看一個有 JOIN 的查詢，把 purchase 和 vendor 用供應商名稱接起來，照 item 排序。」

```
EXPLAIN ANALYZE SELECT p.item, p.qty, v.city FROM purchase p JOIN vendor v ON p.supplier = v.name ORDER BY p.item;
```

```
                                                       QUERY PLAN                                                       
------------------------------------------------------------------------------------------------------------------------
 Sort  (cost=2.20..2.21 rows=5 width=68) (actual time=0.107..0.109 rows=5.00 loops=1)
   Sort Key: p.item
   Sort Method: quicksort  Memory: 25kB
   Buffers: shared hit=2
   ->  Hash Join  (cost=1.07..2.14 rows=5 width=68) (actual time=0.085..0.088 rows=5.00 loops=1)
         Hash Cond: (p.supplier = v.name)
         Buffers: shared hit=2
         ->  Seq Scan on purchase p  (cost=0.00..1.05 rows=5 width=68) (actual time=0.016..0.017 rows=5.00 loops=1)
               Buffers: shared hit=1
         ->  Hash  (cost=1.03..1.03 rows=3 width=64) (actual time=0.029..0.029 rows=3.00 loops=1)
               Buckets: 1024  Batches: 1  Memory Usage: 9kB
               Buffers: shared hit=1
               ->  Seq Scan on vendor v  (cost=0.00..1.03 rows=3 width=64) (actual time=0.013..0.013 rows=3.00 loops=1)
                     Buffers: shared hit=1
 Planning:
   Buffers: shared hit=29
 Planning Time: 0.278 ms
 Execution Time: 0.147 ms
(18 rows)
```

老周說：「最上面是 Sort，actual time=0.107..0.109 rows=5.00 loops=1。下面是 Hash Join，actual time=0.085..0.088 rows=5.00 loops=1，Hash Cond: (p.supplier = v.name)。Hash Join 下面一邊是 Seq Scan on purchase p，實際 rows=5.00，另一邊是 Hash，實際 rows=3.00，Hash 下面是 Seq Scan on vendor v，實際 rows=3.00。」

阿哲說：「計畫是一層一層的，每一層都有自己的 actual time、實際列數和 loops。purchase 實際讀出 5 列，vendor 實際讀出 3 列，接起來之後是 5 列。Hash 那一行還有 Buckets: 1024  Batches: 1  Memory Usage: 9kB，是建立雜湊表時的資訊。」

淑芬說：「最後有一段 Planning:，下面是 Buffers: shared hit=29，然後是 Planning Time: 0.278 ms 和 Execution Time: 0.147 ms。」

阿哲說：「Planning: 底下的 Buffers 是規劃器在做計畫時讀到的資料頁，和執行時讀到的資料頁分開列。這一句的 Planning Time 比前面幾句長一些，也是這一次畫面上的數字。」

老周說：「SELECT 只讀資料，實際執行一次沒有關係。如果是 UPDATE 或 DELETE，EXPLAIN ANALYZE 也會真的執行嗎。」

阿哲說：「會。所以要看 UPDATE 或 DELETE 的實際執行，就放在交易裡做，看完再 ROLLBACK，資料就回到交易開始前的樣子。先開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「在交易裡建立示範資料表 ea_demo，欄位是 id、item、qty。」

```
CREATE TABLE ea_demo (id integer, item text, qty integer);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

阿哲說：「用 generate_series 從 1 到 1000，放進 1000 筆，item 都是咖啡豆，qty 等於 id。」

```
INSERT INTO ea_demo SELECT g, '咖啡豆', g FROM generate_series(1, 1000) g;
```

```
INSERT 0 1000
```

淑芬說：「回覆 INSERT 0 1000。」

阿哲說：「對 ea_demo 做 EXPLAIN ANALYZE UPDATE，把 id 小於等於 100 的 qty 加 1。」

```
EXPLAIN ANALYZE UPDATE ea_demo SET qty = qty + 1 WHERE id <= 100;
```

```
                                                   QUERY PLAN                                                   
----------------------------------------------------------------------------------------------------------------
 Update on ea_demo  (cost=0.00..26.00 rows=0 width=0) (actual time=0.277..0.278 rows=0.00 loops=1)
   Buffers: shared hit=309 dirtied=1 written=1
   ->  Seq Scan on ea_demo  (cost=0.00..26.00 rows=400 width=10) (actual time=0.015..0.071 rows=100.00 loops=1)
         Filter: (id <= 100)
         Rows Removed by Filter: 900
         Buffers: shared hit=7
 Planning:
   Buffers: shared hit=11
 Planning Time: 0.123 ms
 Execution Time: 0.379 ms
(10 rows)
```

老周說：「最上面是 Update on ea_demo，括號裡是 cost=0.00..26.00 rows=0 width=0，後面 actual time=0.277..0.278 rows=0.00 loops=1。下面是 Seq Scan on ea_demo，估計 rows=400，實際 actual time=0.015..0.071 rows=100.00 loops=1。再下面是 Filter: (id <= 100) 和 Rows Removed by Filter: 900。」

阿哲說：「Update 這一行實際 rows=0.00，是因為 UPDATE 本身不回傳資料列，不是沒有更新。真正更新的筆數要看下面的 Seq Scan，實際 rows=100.00，就是符合條件的 100 筆。這裡估計 rows=400，實際是 100，估計和實際不一樣。」

淑芬說：「Seq Scan 估計 400 筆，是怎麼來的。」

阿哲說：「ea_demo 是剛建立的，還沒有統計資訊，規劃器對 id <= 100 這種條件只能用預設的比例去估，所以估成 400。實際執行後才知道是 100 筆。Rows Removed by Filter: 900 表示有 900 筆不符合條件，被 Filter 丟掉。再數一下，確認真的更新了 100 筆。」

```
SELECT count(*) AS updated_rows FROM ea_demo WHERE qty = id + 1;
```

```
 updated_rows 
--------------
          100
(1 row)
```

老周說：「updated_rows 是 100，和 Seq Scan 實際的 rows=100.00 一樣。」

阿哲說：「再看 DELETE。對 ea_demo 做 EXPLAIN ANALYZE DELETE，刪除 id 大於 900 的資料。」

```
EXPLAIN ANALYZE DELETE FROM ea_demo WHERE id > 900;
```

```
                                                  QUERY PLAN                                                   
---------------------------------------------------------------------------------------------------------------
 Delete on ea_demo  (cost=0.00..25.00 rows=0 width=0) (actual time=0.112..0.113 rows=0.00 loops=1)
   Buffers: shared hit=108
   ->  Seq Scan on ea_demo  (cost=0.00..25.00 rows=400 width=6) (actual time=0.057..0.069 rows=100.00 loops=1)
         Filter: (id > 900)
         Rows Removed by Filter: 900
         Buffers: shared hit=8
 Planning Time: 0.079 ms
 Execution Time: 0.138 ms
(8 rows)
```

淑芬說：「最上面是 Delete on ea_demo，actual time=0.112..0.113 rows=0.00 loops=1。下面是 Seq Scan on ea_demo，估計 rows=400，實際 actual time=0.057..0.069 rows=100.00 loops=1，Filter: (id > 900)，Rows Removed by Filter: 900。」

阿哲說：「和 UPDATE 一樣，Delete 這一行實際 rows=0.00，下面的 Seq Scan 實際 rows=100.00，就是刪掉的 100 筆。估計也是 400，實際是 100。看一下剩下幾筆。」

```
SELECT count(*) AS remaining_rows FROM ea_demo;
```

```
 remaining_rows 
----------------
            900
(1 row)
```

老周說：「remaining_rows 是 900，1000 筆刪掉 100 筆，剩 900 筆。」

阿哲說：「看完了，用 ROLLBACK 取消整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「示範資料表是在交易裡建立的，ROLLBACK 之後也會一起消失。看一下資料表。」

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

老周說：「只有 purchase 和 vendor，ea_demo 已經不在了。」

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

淑芬說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

老周說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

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

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「離開 psql，回到 shell。」

老周說：「今天用 EXPLAIN ANALYZE 看查詢實際執行的時間。EXPLAIN 的計畫只有估計的 cost 和 rows，沒有 actual time。加上 ANALYZE 之後，計畫旁邊多了 actual time、實際的 rows 和 loops，最後有 Planning Time 和 Execution Time。purchase 的查詢估計 5 列，實際也是 5 列。PostgreSQL 19 的 EXPLAIN ANALYZE 預設就列出 Buffers，shared hit 表示資料頁從共用的記憶體讀到。JOIN 的計畫每一層都有自己的實際數字，Planning: 底下另外列出規劃時讀到的資料頁。在交易裡建立 ea_demo 放進 1000 筆，UPDATE 和 DELETE 的 Seq Scan 估計 400 筆，實際都是 100 筆，Update 和 Delete 那一行的實際 rows 是 0.00，因為它們不回傳資料列。ROLLBACK 之後 ea_demo 消失，purchase 和 vendor 沒有改變。畫面上的時間是這一次執行的數字，再跑一次可能不一樣。」

下面是實際在終端機跑過的畫面。

![第一百一十篇終端機畫面：用 EXPLAIN ANALYZE 看查詢實際執行的時間](/images/posts/pg-94-explain-analyze/terminal.png)
