---
title: "用 date_add 和 date_subtract 安排跨日光節約時間的送貨"
date: 2026-12-29T09:04:44+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "日期時間", "時區", "date_add", "date_subtract"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 gcd 和 lcm 計算禮包份數與包裝批量，這一篇用 date_add 和 date_subtract 指定時區，比較跨越紐約日光節約時間時，加一天和加 24 小時的差別。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 gcd 和 lcm 計算禮包份數與包裝批量](/posts/pg-167-gcd-lcm-packaging/)

# 用 date_add 和 date_subtract 安排跨日光節約時間的送貨

淑芬說：「紐約的客戶希望每天早上九點收貨，但我聽說那邊一年會調整兩次時鐘。」

阿哲說：「date_add 和 date_subtract 可以指定計算用的時區。我們用紐約的日光節約時間來比較。」

老周說：「我們用幾筆示範排程試試看。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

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
SET LOCAL TIME ZONE 'America/New_York';
```

老周說：「只在這個交易裡把顯示時區設為紐約時間，方便查看當地的時鐘。」

```
SET
```

```
CREATE TABLE schedule_demo (
 id integer PRIMARY KEY,
 label text,
 starts_at timestamptz
);
```

淑芬說：「建立送貨排程示範表，用 timestamptz 保存時間點。」

```
CREATE TABLE
```

```
INSERT INTO schedule_demo VALUES
 (1,'春季撥快時鐘前','2026-03-07 09:00 America/New_York'),
 (2,'秋季撥慢時鐘前','2026-10-31 09:00 America/New_York'),
 (3,'一般日期','2026-06-10 09:00 America/New_York');
```

阿哲說：「放入紐約春季和秋季調整時鐘前的日期，以及一個一般日期。」

```
INSERT 0 3
```

老周說：「回覆 INSERT 0 3。」

```
SELECT id, starts_at,
 date_add(starts_at,interval '1 day','America/New_York') AS next_day
FROM schedule_demo ORDER BY id;
```

淑芬說：「用 date_add 依照紐約時區加上一天。」

```
 id |       starts_at        |        next_day        
----+------------------------+------------------------
  1 | 2026-03-07 09:00:00-05 | 2026-03-08 09:00:00-04
  2 | 2026-10-31 09:00:00-04 | 2026-11-01 09:00:00-05
  3 | 2026-06-10 09:00:00-04 | 2026-06-11 09:00:00-04
(3 rows)
```

阿哲說：「三筆都是隔天當地時間 09:00，但春季和秋季的 UTC 偏移量改變了。」

```
SELECT id,
 date_add(starts_at,interval '1 day','America/New_York') - starts_at
   AS day_elapsed,
 date_add(starts_at,interval '24 hours','America/New_York')
   AS after_24_hours
FROM schedule_demo ORDER BY id;
```

老周說：「比較加一天實際經過多久，以及直接加 24 小時會到幾點。」

```
 id |  day_elapsed   |     after_24_hours     
----+----------------+------------------------
  1 | 23:00:00       | 2026-03-08 10:00:00-04
  2 | 1 day 01:00:00 | 2026-11-01 08:00:00-05
  3 | 1 day          | 2026-06-11 09:00:00-04
(3 rows)
```

淑芬說：「春季的一天只有 23 小時，加 24 小時會變成當地 10:00。秋季的一天有 25 小時，加 24 小時會變成當地 08:00。一般日期則剛好是 24 小時。」

```
SELECT id,
 date_add(starts_at,interval '1 day','Asia/Taipei') AS taipei_day,
 date_add(starts_at,interval '1 day','America/New_York') AS newyork_day
FROM schedule_demo
WHERE id = 1;
```

阿哲說：「同一個起始時間，分別指定台北和紐約時區來加一天。」

```
 id |       taipei_day       |      newyork_day       
----+------------------------+------------------------
  1 | 2026-03-08 10:00:00-04 | 2026-03-08 09:00:00-04
(1 row)
```

老周說：「兩欄都以紐約時間顯示。依台北時區加一天，因為台北沒有日光節約時間，經過的是 24 小時；依紐約時區加一天，保留當地早上九點。」

```
SELECT id, starts_at,
 date_subtract(
   date_add(starts_at,interval '1 day','America/New_York'),
   interval '1 day','America/New_York') AS restored
FROM schedule_demo ORDER BY id;
```

淑芬說：「用 date_subtract 從隔天的時間減去一天。」

```
 id |       starts_at        |        restored        
----+------------------------+------------------------
  1 | 2026-03-07 09:00:00-05 | 2026-03-07 09:00:00-05
  2 | 2026-10-31 09:00:00-04 | 2026-10-31 09:00:00-04
  3 | 2026-06-10 09:00:00-04 | 2026-06-10 09:00:00-04
(3 rows)
```

阿哲說：「三筆都回到原本的起始時間。」

```
SELECT date_subtract(
 '2026-03-31 09:00 America/New_York'::timestamptz,
 interval '1 month','America/New_York') AS previous_month,
 date_add(NULL::timestamptz,interval '1 day','America/New_York') AS unknown_start;
```

老周說：「再試試 3 月 31 日往前減一個月，以及起始時間是空值的情況。」

```
     previous_month     | unknown_start 
------------------------+---------------
 2026-02-28 09:00:00-05 | 
(1 row)
```

淑芬說：「往前一個月是 2026 年 2 月 28 日，也就是二月的最後一天。起始時間是空值時，結果仍是空值。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易，顯示時區也會恢復。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.schedule_demo') IS NULL AS demo_removed;
```

淑芬說：「確認示範資料表。」

```
 demo_removed 
--------------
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

老周說：「要固定在當地每天同一點送貨，就指定當地時區加一天。」

淑芬說：「如果是冷藏貨品要計算實際經過的 24 小時，就應該加 24 小時。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十四篇終端機畫面：用 date_add 和 date_subtract 安排跨日光節約時間的送貨](/images/posts/pg-168-date-add-subtract-timezone/terminal.png)
