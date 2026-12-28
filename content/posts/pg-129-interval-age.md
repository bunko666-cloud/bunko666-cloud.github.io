---
title: "用 age 和 INTERVAL 計算合約期間與月底日期"
date: 2026-12-29T07:13:22+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "日期", "INTERVAL", "age"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 ANY 和 ALL 把資料和子查詢的結果做比較，這一篇比較 age 和時間相減的結果，再看月底加上一個月、閏年，以及整理時間間隔的方式。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 ANY 和 ALL 把資料和子查詢的結果做比較](/posts/pg-128-any-all-subquery/)

# 用 age 和 INTERVAL 計算合約期間與月底日期

淑芬說：「我想知道每份供應商合約經過了幾年幾個月，還有月底續約時要算到哪一天。」

阿哲說：「age 會用年、月、日和時間表示兩個時間點的差距。兩個時間戳記直接相減，則會用天數和時間表示。」

老周說：「那我們準備三份合約來比較。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「今天改用新的工作目錄，這裡也是示範用的採購目錄。」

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
CREATE TABLE contract_demo (supplier text, started timestamp, ended timestamp);
```

老周說：「建立合約示範表 contract_demo。」

```
CREATE TABLE
```

```
INSERT INTO contract_demo VALUES
 ('山嵐茶行','2024-01-31 09:00','2026-03-15 12:00'),
 ('青山紙品','2025-02-28 08:00','2026-02-28 08:00'),
 ('港口杯行','2026-01-31 10:00','2026-03-01 10:00');
```

淑芬說：「放入三家供應商的合約開始和結束時間。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3。」

```
SELECT * FROM contract_demo ORDER BY started;
```

老周說：「依開始時間看看這三份合約。」

```
 supplier |       started       |        ended        
----------+---------------------+---------------------
 山嵐茶行 | 2024-01-31 09:00:00 | 2026-03-15 12:00:00
 青山紙品 | 2025-02-28 08:00:00 | 2026-02-28 08:00:00
 港口杯行 | 2026-01-31 10:00:00 | 2026-03-01 10:00:00
(3 rows)
```

淑芬說：「最早的是山嵐茶行，從 2024 年 1 月 31 日開始，到 2026 年 3 月 15 日結束。」

```
SELECT supplier,
 age(ended, started) AS calendar_age,
 ended - started AS difference
FROM contract_demo ORDER BY started;
```

阿哲說：「比較 age 和直接相減的結果。age 的第一個參數放結束時間，第二個放開始時間。」

```
 supplier |          calendar_age          |    difference     
----------+--------------------------------+-------------------
 山嵐茶行 | 2 years 1 mon 15 days 03:00:00 | 774 days 03:00:00
 青山紙品 | 1 year                         | 365 days
 港口杯行 | 1 mon 1 day                    | 29 days
(3 rows)
```

老周說：「山嵐茶行用 age 算是 2 年 1 個月 15 天又 3 小時，直接相減是 774 天又 3 小時。青山紙品分別是 1 年和 365 天，港口杯行分別是 1 個月 1 天和 29 天。」

```
SELECT d::date AS start_date,
 (d + INTERVAL '1 month')::date AS plus_month,
 (d + INTERVAL '30 days')::date AS plus_30_days
FROM (VALUES (DATE '2026-01-31'),(DATE '2024-01-31'),(DATE '2026-03-31')) AS v(d);
```

淑芬說：「比較加一個月和加 30 天。」

```
 start_date | plus_month | plus_30_days 
------------+------------+--------------
 2026-01-31 | 2026-02-28 | 2026-03-02
 2024-01-31 | 2024-02-29 | 2024-03-01
 2026-03-31 | 2026-04-30 | 2026-04-30
(3 rows)
```

阿哲說：「2026 年 1 月 31 日加一個月是 2 月 28 日，加 30 天是 3 月 2 日。2024 年是閏年，所以 1 月 31 日加一個月是 2 月 29 日。2026 年 3 月 31 日用兩種方式都得到 4 月 30 日。」

```
SELECT (DATE '2026-01-31' + INTERVAL '1 month' + INTERVAL '1 month')::date AS two_steps,
 (DATE '2026-01-31' + INTERVAL '2 months')::date AS two_months;
```

老周說：「再比較分兩次各加一個月，和一次加兩個月。」

```
 two_steps  | two_months 
------------+------------
 2026-03-28 | 2026-03-31
(1 row)
```

淑芬說：「分兩次加得到 2026 年 3 月 28 日，因為第一次先變成 2 月 28 日。一次加兩個月則是 3 月 31 日。」

```
SELECT INTERVAL '1 month' = INTERVAL '30 days' AS equal_intervals,
 INTERVAL '1 day' = INTERVAL '24 hours' AS equal_days;
```

阿哲說：「看看一個月和 30 天、一天和 24 小時是否相等。」

```
 equal_intervals | equal_days 
-----------------+------------
 t               | t
(1 row)
```

老周說：「兩個結果都是 t。PostgreSQL 比較時間間隔時，把一個月當成 30 天、一天當成 24 小時，但加到日期上的結果不一定相同。」

```
SELECT INTERVAL '65 days' AS original,
 justify_days(INTERVAL '65 days') AS days_justified,
 justify_hours(INTERVAL '50 hours') AS hours_justified,
 justify_interval(INTERVAL '1 mon -1 day') AS mixed_justified;
```

淑芬說：「用 justify_days、justify_hours 和 justify_interval 整理時間間隔。」

```
 original | days_justified | hours_justified | mixed_justified 
----------+----------------+-----------------+-----------------
 65 days  | 2 mons 5 days  | 2 days 02:00:00 | 29 days
(1 row)
```

阿哲說：「65 天變成 2 個月 5 天，50 小時變成 2 天 2 小時。1 個月減 1 天則整理成 29 天。」

```
SELECT supplier, ended,
 ended + INTERVAL '1 year 2 months' AS renewed
FROM contract_demo ORDER BY started;
```

老周說：「把每份合約的結束時間往後延一年兩個月。」

```
 supplier |        ended        |       renewed       
----------+---------------------+---------------------
 山嵐茶行 | 2026-03-15 12:00:00 | 2027-05-15 12:00:00
 青山紙品 | 2026-02-28 08:00:00 | 2027-04-28 08:00:00
 港口杯行 | 2026-03-01 10:00:00 | 2027-05-01 10:00:00
(3 rows)
```

淑芬說：「山嵐茶行延到 2027 年 5 月 15 日，青山紙品延到 2027 年 4 月 28 日，港口杯行延到 2027 年 5 月 1 日，時間都沒有變。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.contract_demo') IS NULL AS contract_removed;
```

淑芬說：「確認合約示範表。」

```
 contract_removed 
------------------
 t
(1 row)
```

阿哲說：「結果是 t，示範資料表已經不在了。」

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

老周說：「想用年、月、日來看合約期間，可以用 age；想知道實際經過幾天，可以把兩個時間戳記直接相減。」

淑芬說：「這次從 1 月 31 日分兩次各加一個月，和一次加兩個月，得到不同的日期。」

阿哲說：「計算續約日期時，我會先確認是照月份還是照天數來算。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十五篇終端機畫面：用 age 和 INTERVAL 計算合約期間與月底日期](/images/posts/pg-129-interval-age/terminal.png)
