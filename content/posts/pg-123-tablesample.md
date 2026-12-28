---
title: "用 TABLESAMPLE 從資料表隨機抽取樣本"
date: 2026-12-29T06:54:06+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "TABLESAMPLE", "抽樣"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 GROUPS 和 EXCLUDE 調整視窗計算的範圍，這一篇用 TABLESAMPLE 從一萬筆示範資料隨機抽樣。BERNOULLI 逐列抽樣，SYSTEM 以資料頁抽樣，REPEATABLE 可以重複取得相同的樣本。接著用 EXPLAIN 查看 Sample Scan，並用樣本估計全部資料。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 GROUPS 和 EXCLUDE 調整視窗計算的範圍](/posts/pg-122-window-groups-exclude/)

# 用 TABLESAMPLE 從資料表隨機抽取樣本

淑芬說：「資料很多的時候，我想先隨機看一部分，有辦法直接讓資料庫抽樣嗎。」

阿哲說：「可以用 TABLESAMPLE，指定大約抽取多少百分比的資料。」

老周說：「抽樣可以先看看大概的情況，正式對帳還是要看全部資料。」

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
CREATE TABLE sample_demo (id integer, supplier text, qty integer);
```

老周說：「建立示範資料表 sample_demo。」

```
CREATE TABLE
```

```
INSERT INTO sample_demo
SELECT n, CASE WHEN n % 2 = 0 THEN '山嵐茶行' ELSE '青山紙品' END, n % 100
FROM generate_series(1, 10000) AS n;
```

淑芬說：「放入一萬筆資料，分成兩家供應商。」

```
INSERT 0 10000
```

阿哲說：「回覆 INSERT 0 10000。」

```
ANALYZE sample_demo;
```

老周說：「用 ANALYZE 收集統計資料。」

```
ANALYZE
```

```
SELECT count(*) AS all_rows, sum(qty) AS all_qty FROM sample_demo;
```

淑芬說：「先看全部資料的筆數和數量總和。」

```
 all_rows | all_qty 
----------+---------
    10000 |  495000
(1 row)
```

阿哲說：「共有 10000 筆，數量總和是 495000。」

```
SELECT count(*) AS bernoulli_rows
FROM sample_demo TABLESAMPLE BERNOULLI (10);
```

老周說：「用 TABLESAMPLE BERNOULLI (10) 抽樣。BERNOULLI 會逐列決定要不要抽取，每一列有 10% 的機會被抽到。」

```
 bernoulli_rows 
----------------
           1010
(1 row)
```

淑芬說：「這次抽到 1010 筆。抽樣不保證剛好是一千筆。」

```
SELECT count(*) AS system_rows
FROM sample_demo TABLESAMPLE SYSTEM (10);
```

阿哲說：「改用 SYSTEM (10)。SYSTEM 以資料頁為單位抽樣，選到的資料頁會取出其中所有的列。」

```
 system_rows 
-------------
        1099
(1 row)
```

老周說：「這次抽到 1099 筆。」

```
SELECT id, supplier, qty
FROM sample_demo TABLESAMPLE BERNOULLI (0.1) REPEATABLE (42)
ORDER BY id;
```

淑芬說：「加上 REPEATABLE (42)，並把比例降到 0.1%，方便看抽到哪些資料。」

```
  id  | supplier | qty 
------+----------+-----
  138 | 山嵐茶行 |  38
  879 | 青山紙品 |  79
 1479 | 青山紙品 |  79
 2681 | 青山紙品 |  81
 3580 | 山嵐茶行 |  80
 4032 | 山嵐茶行 |  32
 4217 | 青山紙品 |  17
 4617 | 青山紙品 |  17
 5732 | 山嵐茶行 |  32
 6955 | 青山紙品 |  55
 7403 | 青山紙品 |   3
 8184 | 山嵐茶行 |  84
 8448 | 山嵐茶行 |  48
(13 rows)
```

阿哲說：「抽到 13 筆，第一筆是 id 138。」

```
SELECT id, supplier, qty
FROM sample_demo TABLESAMPLE BERNOULLI (0.1) REPEATABLE (42)
ORDER BY id;
```

老周說：「用同一個種子再查一次。」

```
  id  | supplier | qty 
------+----------+-----
  138 | 山嵐茶行 |  38
  879 | 青山紙品 |  79
 1479 | 青山紙品 |  79
 2681 | 青山紙品 |  81
 3580 | 山嵐茶行 |  80
 4032 | 山嵐茶行 |  32
 4217 | 青山紙品 |  17
 4617 | 青山紙品 |  17
 5732 | 山嵐茶行 |  32
 6955 | 青山紙品 |  55
 7403 | 青山紙品 |   3
 8184 | 山嵐茶行 |  84
 8448 | 山嵐茶行 |  48
(13 rows)
```

淑芬說：「還是同樣的 13 筆。資料沒有改變時，相同的種子會得到相同的樣本。」

```
SELECT id, supplier, qty
FROM sample_demo TABLESAMPLE BERNOULLI (0.1) REPEATABLE (7)
ORDER BY id;
```

阿哲說：「把種子改成 7。」

```
  id  | supplier | qty 
------+----------+-----
 2084 | 山嵐茶行 |  84
 2470 | 山嵐茶行 |  70
 3878 | 山嵐茶行 |  78
 4094 | 山嵐茶行 |  94
 4207 | 青山紙品 |   7
 6382 | 山嵐茶行 |  82
 7785 | 青山紙品 |  85
 8026 | 山嵐茶行 |  26
 8664 | 山嵐茶行 |  64
 9607 | 青山紙品 |   7
(10 rows)
```

老周說：「這次是另外 10 筆，第一筆是 id 2084。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT * FROM sample_demo TABLESAMPLE BERNOULLI (10) REPEATABLE (42);
```

淑芬說：「看 BERNOULLI 的執行計畫。」

```
                               QUERY PLAN                               
------------------------------------------------------------------------
 Sample Scan on sample_demo (actual rows=1036.00 loops=1)
   Sampling: bernoulli ('10'::real) REPEATABLE ('42'::double precision)
(2 rows)
```

阿哲說：「計畫是 Sample Scan，使用 bernoulli，實際取出 1036 筆。」

```
EXPLAIN (ANALYZE, TIMING OFF, SUMMARY OFF, COSTS OFF, BUFFERS OFF)
SELECT * FROM sample_demo TABLESAMPLE SYSTEM (10) REPEATABLE (42);
```

老周說：「再看 SYSTEM 的執行計畫。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Sample Scan on sample_demo (actual rows=1051.00 loops=1)
   Sampling: system ('10'::real) REPEATABLE ('42'::double precision)
(2 rows)
```

淑芬說：「也是 Sample Scan，使用 system，這次取出 1051 筆。」

```
SELECT count(*) AS sample_rows, count(*) * 10 AS estimated_rows,
       sum(qty) * 10 AS estimated_qty
FROM sample_demo TABLESAMPLE BERNOULLI (10) REPEATABLE (42);
```

阿哲說：「用 10% 的樣本估計全部資料，把樣本的結果乘以 10。」

```
 sample_rows | estimated_rows | estimated_qty 
-------------+----------------+---------------
        1036 |          10360 |        512110
(1 row)
```

老周說：「樣本有 1036 筆，估計全部是 10360 筆，數量總和估計是 512110。實際全部是 10000 筆和 495000，所以這只能當作估計。」

```
SELECT count(*) AS filtered_rows
FROM sample_demo TABLESAMPLE BERNOULLI (10) REPEATABLE (42)
WHERE supplier = '山嵐茶行';
```

淑芬說：「在抽樣後加上條件，只留山嵐茶行。」

```
 filtered_rows 
---------------
           533
(1 row)
```

阿哲說：「剩下 533 筆。WHERE 是在抽樣之後再篩選，所以筆數會比原本的樣本少。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.sample_demo') IS NULL AS demo_removed;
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

淑芬說：「BERNOULLI 逐列抽樣，SYSTEM 以資料頁為單位抽樣。加上 REPEATABLE，就能用相同的種子重複取得樣本。」

阿哲說：「這次用 10% 的樣本估計全部有 10360 筆，實際是 10000 筆，抽樣結果和實際資料會有一些差距。」

老周說：「以後要先了解大量資料的大概情況，我會用 TABLESAMPLE。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十九篇終端機畫面：用 TABLESAMPLE 從資料表隨機抽取樣本](/images/posts/pg-123-tablesample/terminal.png)
