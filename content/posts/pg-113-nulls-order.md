---
title: "用 NULLS FIRST 和 NULLS LAST 決定空值排在哪裡"
date: 2026-12-29T06:25:06+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "ORDER BY", "NULL"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 NOT VALID 先加上限制再驗證舊資料，這一篇看排序時空值放在哪裡。在交易裡建立示範資料表 null_sort_demo，六筆中有兩筆數量是空值。ASC 預設把空值放在最後，DESC 預設放在最前面。用 NULLS FIRST 和 NULLS LAST 改變位置，並比較 LIMIT 取前三筆的差別。接著加入示範資料，建立兩個索引，用 EXPLAIN 看空值位置相同的索引如何被使用。最後撤回交易，示範資料表和索引都不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用 NOT VALID 先加上限制，再驗證舊資料](/posts/pg-112-not-valid/)

# 用 NULLS FIRST 和 NULLS LAST 決定空值排在哪裡

淑芬說：「有些品項還沒填數量。照數量由大排到小，取前三筆時，沒填的會不會跑到前面。」

阿哲說：「會。第十九篇[用 ORDER BY 照數量排](/posts/pg-03-order-by/)談過 ASC 和 DESC，今天接著看空值排在哪裡，以及索引要怎麼配合。」

老周說：「空值的位置可以自己指定嗎。」

阿哲說：「可以，用 NULLS FIRST 放在最前面，用 NULLS LAST 放在最後。今天全部放在一個交易裡，最後撤回。」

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

淑芬說：「先開始一個交易。」

```
BEGIN
```

阿哲說：「回覆 BEGIN。提示從等號大於變成等號星號大於，表示現在在交易裡。」

```
CREATE TABLE null_sort_demo (id integer, item text, qty integer);
```

老周說：「建立示範資料表 null_sort_demo，記編號、品名和數量。」

```
CREATE TABLE
```

```
INSERT INTO null_sort_demo VALUES (1,'咖啡豆',12),(2,'杯蓋',NULL),(3,'茶包',28),
       (4,'紙杯',40),(5,'吸管',NULL),(6,'糖包',30);
```

淑芬說：「放入六筆。杯蓋和吸管的數量寫 NULL，表示還沒填。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6，寫入了六筆。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty ASC, id;
```

老周說：「先用 ASC 把數量由小排到大。數量相同時，再照 id 排。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  3 | 茶包   |  28
  6 | 糖包   |  30
  4 | 紙杯   |  40
  2 | 杯蓋   |    
  5 | 吸管   |    
(6 rows)
```

淑芬說：「咖啡豆 12、茶包 28、糖包 30、紙杯 40。最後兩列是杯蓋和吸管，數量是空白。ASC 預設把空值放在最後。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC, id;
```

阿哲說：「改成 DESC，由大排到小。」

```
 id |  item  | qty 
----+--------+-----
  2 | 杯蓋   |    
  5 | 吸管   |    
  4 | 紙杯   |  40
  6 | 糖包   |  30
  3 | 茶包   |  28
  1 | 咖啡豆 |  12
(6 rows)
```

老周說：「杯蓋和吸管跑到最前面，後面才是紙杯 40、糖包 30、茶包 28、咖啡豆 12。DESC 預設把空值放在最前面。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty ASC NULLS FIRST, id;
```

淑芬說：「如果由小排到大，但想先看到還沒填的呢。」

```
 id |  item  | qty 
----+--------+-----
  2 | 杯蓋   |    
  5 | 吸管   |    
  1 | 咖啡豆 |  12
  3 | 茶包   |  28
  6 | 糖包   |  30
  4 | 紙杯   |  40
(6 rows)
```

阿哲說：「這次寫了 ASC NULLS FIRST，杯蓋和吸管在最前面，後面是 12、28、30、40。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC NULLS LAST, id;
```

老周說：「由大排到小時，我想把還沒填的放在最後。」

```
 id |  item  | qty 
----+--------+-----
  4 | 紙杯   |  40
  6 | 糖包   |  30
  3 | 茶包   |  28
  1 | 咖啡豆 |  12
  2 | 杯蓋   |    
  5 | 吸管   |    
(6 rows)
```

淑芬說：「DESC NULLS LAST 讓 40、30、28、12 排在前面，杯蓋和吸管在最後。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC, id LIMIT 3;
```

阿哲說：「用預設的 DESC 取前三筆。」

```
 id | item | qty 
----+------+-----
  2 | 杯蓋 |    
  5 | 吸管 |    
  4 | 紙杯 |  40
(3 rows)
```

老周說：「前三筆是杯蓋、吸管和紙杯 40。兩筆沒有填數量的資料佔了前兩個位置。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC NULLS LAST, id LIMIT 3;
```

淑芬說：「加上 NULLS LAST，再取前三筆。」

```
 id | item | qty 
----+------+-----
  4 | 紙杯 |  40
  6 | 糖包 |  30
  3 | 茶包 |  28
(3 rows)
```

阿哲說：「這次是紙杯 40、糖包 30、茶包 28，三筆都是有填數量的資料。」

```
INSERT INTO null_sort_demo
SELECT n, '示範', CASE WHEN n % 10 = 0 THEN NULL ELSE n % 30 END
FROM generate_series(7, 1000) AS n;
```

老周說：「接著看索引。為了讓資料多一些，用 generate_series 再加入資料。編號是 10 的倍數時，數量是 NULL，其他是編號除以 30 的餘數。」

```
INSERT 0 994
```

淑芬說：「回覆 INSERT 0 994，加入了 994 筆。」

```
ANALYZE null_sort_demo;
```

阿哲說：「用 ANALYZE 更新這張示範資料表的統計資料。」

```
ANALYZE
```

```
CREATE INDEX null_sort_demo_default_idx ON null_sort_demo (qty DESC, id);
```

老周說：「建立第一個索引，只寫 qty DESC, id。索引裡的 DESC 也是預設把空值放在最前面。」

```
CREATE INDEX
```

淑芬說：「回覆 CREATE INDEX。」

```
EXPLAIN (COSTS OFF) SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC, id LIMIT 3;
```

阿哲說：「用 EXPLAIN 看預設 DESC 取前三筆的計畫。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Limit
   ->  Index Scan using null_sort_demo_default_idx on null_sort_demo
(2 rows)
```

老周說：「Limit 下面是 Index Scan，用的是 null_sort_demo_default_idx。」

```
EXPLAIN (COSTS OFF) SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC NULLS LAST, id LIMIT 3;
```

淑芬說：「同一個索引，看 DESC NULLS LAST 的計畫。」

```
                QUERY PLAN                 
-------------------------------------------
 Limit
   ->  Sort
         Sort Key: qty DESC NULLS LAST, id
         ->  Seq Scan on null_sort_demo
(4 rows)
```

阿哲說：「這次是 Seq Scan 讀整張表，再 Sort，排序鍵是 qty DESC NULLS LAST, id。第一個索引的空值位置和這句查詢不同，這次沒有用它。」

```
CREATE INDEX null_sort_demo_last_idx ON null_sort_demo (qty DESC NULLS LAST, id);
```

老周說：「建立第二個索引，寫成 qty DESC NULLS LAST, id。」

```
CREATE INDEX
```

淑芬說：「回覆 CREATE INDEX。」

```
EXPLAIN (COSTS OFF) SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC NULLS LAST, id LIMIT 3;
```

阿哲說：「再看一次 DESC NULLS LAST 的計畫。」

```
                            QUERY PLAN                            
------------------------------------------------------------------
 Limit
   ->  Index Scan using null_sort_demo_last_idx on null_sort_demo
(2 rows)
```

老周說：「這次是 Index Scan，用的是 null_sort_demo_last_idx，沒有另外排序。」

```
SELECT id, item, qty FROM null_sort_demo ORDER BY qty DESC NULLS LAST, id LIMIT 3;
```

淑芬說：「實際查一下加入資料後的前三筆。」

```
 id | item | qty 
----+------+-----
  4 | 紙杯 |  40
  6 | 糖包 |  30
 29 | 示範 |  29
(3 rows)
```

阿哲說：「前三筆是紙杯 40、糖包 30，以及編號 29 的示範資料 29。」

```
ROLLBACK;
```

老周說：「示範到這裡，把整個交易撤回。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.null_sort_demo') IS NULL AS demo_removed;
```

阿哲說：「確認一下示範資料表。」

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

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。剛才兩個示範索引也不在了。」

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

淑芬說：「ASC 預設把空值放在最後，DESC 預設把空值放在最前面。NULLS FIRST 和 NULLS LAST 可以自己決定空值的位置。」

阿哲說：「取前三筆時，預設的 DESC 取到兩筆空值。加上 NULLS LAST 後，取到的是紙杯 40、糖包 30、茶包 28。索引寫成相同的 DESC NULLS LAST，這次 EXPLAIN 就用了那個索引。」

老周說：「以後要取數量最大的幾筆，我會先決定空值放在哪裡。撤回交易後，示範資料表和索引都不在了，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百二十九篇終端機畫面：用 NULLS FIRST 和 NULLS LAST 決定空值排在哪裡](/images/posts/pg-113-nulls-order/terminal.png)
