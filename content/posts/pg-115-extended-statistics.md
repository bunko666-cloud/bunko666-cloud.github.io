---
title: "用 CREATE STATISTICS 記錄欄位之間的關係"
date: 2026-12-29T06:31:48+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "CREATE STATISTICS", "延伸統計"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 pg_stat_user_indexes 找出沒有用到的索引，這一篇用 CREATE STATISTICS 記錄城市和供應商之間的關係。一萬筆示範資料中，兩個相關條件原本估計 100 筆，實際 1000 筆。建立 dependencies 並執行 ANALYZE 後，估計變成 1000 筆。不存在的組合原本估計 1000 筆，加上 mcv 後估計變成 1 筆，實際是 0 筆。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 pg_stat_user_indexes 找出沒有用到的索引](/posts/pg-114-index-usage/)

# 用 CREATE STATISTICS 記錄欄位之間的關係

淑芬說：「如果每個城市都固定向同一家供應商進貨，同時用城市和供應商查詢，資料庫會知道這兩件事有關嗎。」

阿哲說：「預設不知道。ANALYZE 通常分別記錄每個欄位的統計。可以用 CREATE STATISTICS 建立延伸統計，記錄欄位之間的關係。」

老周說：「那我們看看估計的筆數會怎麼變。」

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
CREATE TABLE ext_stat_demo (city text, supplier text, qty integer);
```

老周說：「建立示範資料表 ext_stat_demo，記錄城市、供應商和數量。」

```
CREATE TABLE
```

```
INSERT INTO ext_stat_demo
SELECT (ARRAY['台中','台北','基隆','台南','高雄','新竹','花蓮','宜蘭','嘉義','屏東'])[1 + n % 10],
       (ARRAY['山嵐茶行','青山紙品','港口杯行','南山茶行','海邊商店','竹林文具','花東雜貨','宜蘭食品','嘉義紙行','南風用品'])[1 + n % 10],
       (n / 10) % 5
FROM generate_series(1, 10000) AS n;
```

淑芬說：「放入一萬筆。兩個陣列用同一個位置取值，所以每個城市固定對應一家供應商。數量是 0 到 4。」

```
INSERT 0 10000
```

阿哲說：「回覆 INSERT 0 10000。」

```
SELECT city, supplier, count(*) AS n FROM ext_stat_demo
GROUP BY city, supplier ORDER BY city, supplier;
```

老周說：「看看城市和供應商有哪些組合。」

```
 city | supplier |  n   
------+----------+------
 台中 | 山嵐茶行 | 1000
 台北 | 青山紙品 | 1000
 台南 | 南山茶行 | 1000
 嘉義 | 嘉義紙行 | 1000
 基隆 | 港口杯行 | 1000
 宜蘭 | 宜蘭食品 | 1000
 屏東 | 南風用品 | 1000
 新竹 | 竹林文具 | 1000
 花蓮 | 花東雜貨 | 1000
 高雄 | 海邊商店 | 1000
(10 rows)
```

淑芬說：「只有十種組合，每種一千筆。台中只配山嵐茶行，台北只配青山紙品。」

```
ANALYZE ext_stat_demo;
```

阿哲說：「用 ANALYZE 收集統計資料。」

```
ANALYZE
```

```
EXPLAIN SELECT * FROM ext_stat_demo WHERE city = '台中';
```

老周說：「先看只查台中時，PostgreSQL 估計有幾筆。」

```
                            QUERY PLAN                             
-------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..189.00 rows=1000 width=24)
   Filter: (city = '台中'::text)
(2 rows)
```

淑芬說：「rows=1000，估計一千筆。」

```
EXPLAIN SELECT * FROM ext_stat_demo
WHERE city = '台中' AND supplier = '山嵐茶行';
```

阿哲說：「再加上山嵐茶行這個條件。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..214.00 rows=100 width=24)
   Filter: ((city = '台中'::text) AND (supplier = '山嵐茶行'::text))
(2 rows)
```

老周說：「這次 rows=100，只估計一百筆。預設會把兩個欄位當成互不相關，各取十分之一，所以估成一萬筆的百分之一。」

```
SELECT count(*) FROM ext_stat_demo
WHERE city = '台中' AND supplier = '山嵐茶行';
```

淑芬說：「實際數一下。」

```
 count 
-------
  1000
(1 row)
```

阿哲說：「實際是 1000 筆，比估計的 100 筆多很多。」

```
CREATE STATISTICS ext_stat_demo_dep (dependencies)
ON city, supplier FROM ext_stat_demo;
```

老周說：「用 CREATE STATISTICS 建立 dependencies，記錄 city 和 supplier 之間的相依關係。」

```
CREATE STATISTICS
```

淑芬說：「回覆 CREATE STATISTICS。」

```
EXPLAIN SELECT * FROM ext_stat_demo
WHERE city = '台中' AND supplier = '山嵐茶行';
```

阿哲說：「剛建立好，再看一次估計。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..214.00 rows=100 width=24)
   Filter: ((city = '台中'::text) AND (supplier = '山嵐茶行'::text))
(2 rows)
```

老周說：「還是 rows=100。」

```
ANALYZE ext_stat_demo;
```

淑芬說：「建立之後要再執行 ANALYZE，才會收集這些統計資料。」

```
ANALYZE
```

```
SELECT statistics_name, attnames, kinds, dependencies
FROM pg_stats_ext WHERE tablename = 'ext_stat_demo';
```

阿哲說：「從 pg_stats_ext 看收集到的內容。」

```
  statistics_name  |    attnames     | kinds |                                                     dependencies                                                     
-------------------+-----------------+-------+----------------------------------------------------------------------------------------------------------------------
 ext_stat_demo_dep | {city,supplier} | {f}   | [{"attributes": [1], "dependency": 2, "degree": 1.000000}, {"attributes": [2], "dependency": 1, "degree": 1.000000}]
(1 row)
```

老周說：「kinds 是 {f}，表示相依關係。兩個方向的 degree 都是 1.000000，表示知道其中一個欄位，就能確定另一個欄位。」

```
EXPLAIN SELECT * FROM ext_stat_demo
WHERE city = '台中' AND supplier = '山嵐茶行';
```

淑芬說：「再看同一個查詢的估計。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..214.00 rows=1000 width=24)
   Filter: ((city = '台中'::text) AND (supplier = '山嵐茶行'::text))
(2 rows)
```

阿哲說：「現在是 rows=1000，和實際筆數一樣了。」

```
EXPLAIN SELECT * FROM ext_stat_demo
WHERE city = '台中' AND supplier = '山嵐茶行' AND qty = 1;
```

老周說：「再加上 qty = 1。」

```
                                    QUERY PLAN                                     
-----------------------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..239.00 rows=200 width=24)
   Filter: ((city = '台中'::text) AND (supplier = '山嵐茶行'::text) AND (qty = 1))
(2 rows)
```

淑芬說：「估計是 rows=200。」

```
SELECT count(*) FROM ext_stat_demo
WHERE city = '台中' AND supplier = '山嵐茶行' AND qty = 1;
```

阿哲說：「實際數一下這三個條件。」

```
 count 
-------
   200
(1 row)
```

老周說：「實際也是 200 筆。」

```
EXPLAIN SELECT * FROM ext_stat_demo
WHERE city = '台中' AND supplier = '青山紙品';
```

淑芬說：「換一個不存在的組合，查台中和青山紙品。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..214.00 rows=1000 width=24)
   Filter: ((city = '台中'::text) AND (supplier = '青山紙品'::text))
(2 rows)
```

阿哲說：「這次估計 rows=1000，看起來太多了。」

```
CREATE STATISTICS ext_stat_demo_mcv (mcv)
ON city, supplier FROM ext_stat_demo;
```

老周說：「再建一個 mcv 統計，記錄常見的城市和供應商組合。」

```
CREATE STATISTICS
```

```
ANALYZE ext_stat_demo;
```

淑芬說：「再執行一次 ANALYZE。」

```
ANALYZE
```

```
SELECT statistics_name, kinds FROM pg_stats_ext
WHERE tablename = 'ext_stat_demo' ORDER BY statistics_name;
```

阿哲說：「看看現在有哪些延伸統計。」

```
  statistics_name  | kinds 
-------------------+-------
 ext_stat_demo_dep | {f}
 ext_stat_demo_mcv | {m}
(2 rows)
```

老周說：「有兩個，{f} 是相依關係，{m} 是常見值的組合。」

```
EXPLAIN SELECT * FROM ext_stat_demo
WHERE city = '台中' AND supplier = '青山紙品';
```

淑芬說：「再看台中和青山紙品的估計。」

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Seq Scan on ext_stat_demo  (cost=0.00..214.00 rows=1 width=24)
   Filter: ((city = '台中'::text) AND (supplier = '青山紙品'::text))
(2 rows)
```

阿哲說：「估計變成 rows=1。」

```
SELECT count(*) FROM ext_stat_demo
WHERE city = '台中' AND supplier = '青山紙品';
```

老周說：「實際數一下。」

```
 count 
-------
     0
(1 row)
```

淑芬說：「實際是 0 筆。估計雖然不是 0，但比剛才的 1000 接近很多。這些統計只改變估計，這裡的計畫仍然都是 Seq Scan。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.ext_stat_demo') IS NULL AS demo_removed,
       NOT EXISTS (SELECT 1 FROM pg_statistic_ext WHERE stxname IN ('ext_stat_demo_dep', 'ext_stat_demo_mcv')) AS stats_removed;
```

淑芬說：「確認示範資料表和兩個延伸統計。」

```
 demo_removed | stats_removed 
--------------+---------------
 t            | t
(1 row)
```

阿哲說：「demo_removed 和 stats_removed 都是 t，都已經不在了。」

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

老周說：「兩個欄位有固定關係時，預設的估計可能差很多。這次台中和山嵐茶行原本估計 100 筆，建立 dependencies 並 ANALYZE 後變成 1000 筆。」

淑芬說：「台中和青山紙品這個不存在的組合，加上 mcv 後，估計從 1000 筆變成 1 筆。」

阿哲說：「以後看到估計筆數和實際差很多，我會先看看條件裡的欄位是不是彼此有關。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十一篇終端機畫面：用 CREATE STATISTICS 記錄欄位之間的關係](/images/posts/pg-115-extended-statistics/terminal.png)
