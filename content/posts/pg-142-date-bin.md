---
title: "用 date_bin 依固定時段統計銷售數量"
date: 2026-12-29T07:50:17+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "時間", "date_bin"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 split_part 拆開送貨編碼，這一篇用 date_bin 每 30 分鐘將銷售資料分組，比較不同的起算時間，並補上沒有銷售的時段。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 split_part 拆開送貨編碼並找出缺漏資料](/posts/pg-141-split-part/)

# 用 date_bin 依固定時段統計銷售數量

淑芬說：「我想知道每半小時賣出多少商品，好安排店員補貨。」

阿哲說：「可以用 date_bin，指定每一段的長度，再指定從哪個時間開始對齊。」

老周說：「我們準備幾筆不同時間的銷售紀錄。」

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
CREATE TABLE sales_time_demo (id integer PRIMARY KEY, sold_at timestamp, qty integer);
```

老周說：「建立銷售時間示範表 sales_time_demo。」

```
CREATE TABLE
```

```
INSERT INTO sales_time_demo VALUES
 (1,'2027-02-01 09:00:00',3),
 (2,'2027-02-01 09:29:59',2),
 (3,'2027-02-01 09:30:00',5),
 (4,'2027-02-01 10:10:00',4),
 (5,'2027-02-01 11:15:00',6),
 (6,NULL,1);
```

淑芬說：「放入六筆銷售紀錄。第二筆和第三筆剛好在 9 點 30 分前後，第六筆沒有記錄時間。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6。」

```
SELECT id, sold_at, qty,
 date_bin(INTERVAL '30 minutes', sold_at,
          TIMESTAMP '2027-02-01 00:00:00') AS half_hour,
 date_trunc('hour', sold_at) AS hour_start
FROM sales_time_demo ORDER BY id;
```

老周說：「每 30 分鐘分一段，同時用 date_trunc 算出每一筆所在的整點，方便比較。」

```
 id |       sold_at       | qty |      half_hour      |     hour_start      
----+---------------------+-----+---------------------+---------------------
  1 | 2027-02-01 09:00:00 |   3 | 2027-02-01 09:00:00 | 2027-02-01 09:00:00
  2 | 2027-02-01 09:29:59 |   2 | 2027-02-01 09:00:00 | 2027-02-01 09:00:00
  3 | 2027-02-01 09:30:00 |   5 | 2027-02-01 09:30:00 | 2027-02-01 09:00:00
  4 | 2027-02-01 10:10:00 |   4 | 2027-02-01 10:00:00 | 2027-02-01 10:00:00
  5 | 2027-02-01 11:15:00 |   6 | 2027-02-01 11:00:00 | 2027-02-01 11:00:00
  6 |                     |   1 |                     | 
(6 rows)
```

淑芬說：「9 點整和 9 點 29 分 59 秒都歸在 9 點這一段，9 點 30 分則進入下一段。若以整點計算，前三筆都在 9 點。沒有時間的第六筆，結果也是空值。」

```
SELECT date_bin(INTERVAL '30 minutes', sold_at,
                TIMESTAMP '2027-02-01 00:00:00') AS half_hour,
 count(*) AS orders, sum(qty) AS total_qty
FROM sales_time_demo
WHERE sold_at IS NOT NULL
GROUP BY 1
ORDER BY 1;
```

阿哲說：「排除沒有時間的那一筆，依半小時計算筆數和數量。」

```
      half_hour      | orders | total_qty 
---------------------+--------+-----------
 2027-02-01 09:00:00 |      2 |         5
 2027-02-01 09:30:00 |      1 |         5
 2027-02-01 10:00:00 |      1 |         4
 2027-02-01 11:00:00 |      1 |         6
(4 rows)
```

老周說：「9 點這一段有兩筆，3 加 2 共 5 件。9 點 30 分也是 5 件。10 點是 4 件，11 點是 6 件。」

```
SELECT id, sold_at,
 date_bin(INTERVAL '30 minutes', sold_at,
          TIMESTAMP '2027-02-01 00:00:00') AS from_hour,
 date_bin(INTERVAL '30 minutes', sold_at,
          TIMESTAMP '2027-02-01 00:15:00') AS from_quarter
FROM sales_time_demo
WHERE id BETWEEN 1 AND 4
ORDER BY id;
```

淑芬說：「比較兩種起算時間，一種從午夜開始，另一種從 00:15 開始。」

```
 id |       sold_at       |      from_hour      |    from_quarter     
----+---------------------+---------------------+---------------------
  1 | 2027-02-01 09:00:00 | 2027-02-01 09:00:00 | 2027-02-01 08:45:00
  2 | 2027-02-01 09:29:59 | 2027-02-01 09:00:00 | 2027-02-01 09:15:00
  3 | 2027-02-01 09:30:00 | 2027-02-01 09:30:00 | 2027-02-01 09:15:00
  4 | 2027-02-01 10:10:00 | 2027-02-01 10:00:00 | 2027-02-01 09:45:00
(4 rows)
```

阿哲說：「改從 00:15 開始後，分段的邊界變成每小時的 15 分和 45 分。第一筆 9 點整因此歸到 8 點 45 分那一段。」

```
SELECT sold_at,
 date_bin(INTERVAL '30 minutes', sold_at,
          TIMESTAMP '2027-02-01 00:00:00') AS before_origin
FROM (VALUES (TIMESTAMP '2027-01-31 23:45:00')) AS sample(sold_at);
```

老周說：「看看比起算時間還早的資料會怎麼分。」

```
       sold_at       |    before_origin    
---------------------+---------------------
 2027-01-31 23:45:00 | 2027-01-31 23:30:00
(1 row)
```

淑芬說：「1 月 31 日 23 點 45 分歸在同一天的 23 點 30 分。date_bin 也會往起算時間之前，依相同長度分段。」

```
SELECT slots.slot,
 count(s.id) AS orders,
 coalesce(sum(s.qty), 0) AS total_qty
FROM generate_series(TIMESTAMP '2027-02-01 09:00:00',
                     TIMESTAMP '2027-02-01 11:30:00',
                     INTERVAL '30 minutes') AS slots(slot)
LEFT JOIN sales_time_demo s
 ON date_bin(INTERVAL '30 minutes', s.sold_at,
             TIMESTAMP '2027-02-01 00:00:00') = slots.slot
GROUP BY slots.slot
ORDER BY slots.slot;
```

阿哲說：「用 generate_series 列出 9 點到 11 點 30 分的每個時段，再接上銷售資料。」

```
        slot         | orders | total_qty 
---------------------+--------+-----------
 2027-02-01 09:00:00 |      2 |         5
 2027-02-01 09:30:00 |      1 |         5
 2027-02-01 10:00:00 |      1 |         4
 2027-02-01 10:30:00 |      0 |         0
 2027-02-01 11:00:00 |      1 |         6
 2027-02-01 11:30:00 |      0 |         0
(6 rows)
```

老周說：「共六個時段。10 點 30 分和 11 點 30 分沒有銷售，現在也會顯示 0 筆、0 件。」

```
SELECT id, sold_at,
 date_trunc('day', sold_at) AS day_start,
 date_bin(INTERVAL '90 minutes', sold_at,
          TIMESTAMP '2027-02-01 09:00:00') AS ninety_minutes
FROM sales_time_demo ORDER BY id;
```

淑芬說：「從 9 點開始，改成每 90 分鐘分一段。」

```
 id |       sold_at       |      day_start      |   ninety_minutes    
----+---------------------+---------------------+---------------------
  1 | 2027-02-01 09:00:00 | 2027-02-01 00:00:00 | 2027-02-01 09:00:00
  2 | 2027-02-01 09:29:59 | 2027-02-01 00:00:00 | 2027-02-01 09:00:00
  3 | 2027-02-01 09:30:00 | 2027-02-01 00:00:00 | 2027-02-01 09:00:00
  4 | 2027-02-01 10:10:00 | 2027-02-01 00:00:00 | 2027-02-01 09:00:00
  5 | 2027-02-01 11:15:00 | 2027-02-01 00:00:00 | 2027-02-01 10:30:00
  6 |                     |                     | 
(6 rows)
```

阿哲說：「第一到第四筆都在 9 點開始的那一段，第五筆 11 點 15 分歸在 10 點 30 分開始的那一段。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.sales_time_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，示範資料表已經不在了。」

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

淑芬說：「date_bin 適合依固定長度統計，例如半小時或 90 分鐘。改變起算時間，每一段的邊界也會跟著改變。」

阿哲說：「搭配 generate_series，可以把沒有銷售的時段也列出來，安排人力時不容易漏看。」

老周說：「沒有記錄時間的第六筆沒有算進各時段，之後還要另外確認。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十八篇終端機畫面：用 date_bin 依固定時段統計銷售數量](/images/posts/pg-142-date-bin/terminal.png)
