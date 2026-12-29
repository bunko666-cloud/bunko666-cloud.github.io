---
title: "用 make_time 和 make_timestamp 組合供應商送貨時間"
date: 2026-12-29T08:39:42+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "日期時間", "make_time", "make_timestamp"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 lower_inf 和 upper_inf 找出沒有起訖限制的優惠，這一篇用 make_time 和 make_timestamp 把分開記錄的年月日與時分組合成送貨時間，再用 make_timestamptz 比較不同時區。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 lower_inf 和 upper_inf 找出沒有起訖限制的優惠](/posts/pg-158-lower-inf-upper-inf/)

# 用 make_time 和 make_timestamp 組合供應商送貨時間

淑芬說：「供應商傳來的送貨表，把年、月、日、時和分分開記錄，我想合成完整的送貨時間。」

阿哲說：「make_time 可以用時、分、秒組成時間，make_timestamp 可以把日期和時間一起組成不帶時區的日期時間。」

老周說：「我們用幾筆示範送貨資料試試看。」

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
CREATE TABLE delivery_demo (
 id integer PRIMARY KEY,
 supplier text,
 y integer,
 m integer,
 d integer,
 hh integer,
 mi integer
);
```

老周說：「建立送貨示範表，分別存放年月日、時和分。」

```
CREATE TABLE
```

```
INSERT INTO delivery_demo VALUES
 (1,'山嵐茶行',2026,12,29,9,30),
 (2,'青山紙品',2026,12,29,14,0),
 (3,'港口杯行',2026,12,30,8,15),
 (4,'新供應商',2026,12,30,NULL,NULL);
```

淑芬說：「放入四家供應商的示範資料，新供應商還沒告知送貨時間。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT id, supplier,
 make_time(hh,mi,0) AS delivery_time,
 make_timestamp(y,m,d,hh,mi,0) AS delivery_at
FROM delivery_demo ORDER BY id;
```

老周說：「分別組成送貨時刻和完整的送貨日期時間，秒數先設為 0。」

```
 id | supplier | delivery_time |     delivery_at     
----+----------+---------------+---------------------
  1 | 山嵐茶行 | 09:30:00      | 2026-12-29 09:30:00
  2 | 青山紙品 | 14:00:00      | 2026-12-29 14:00:00
  3 | 港口杯行 | 08:15:00      | 2026-12-30 08:15:00
  4 | 新供應商 |               | 
(4 rows)
```

淑芬說：「山嵐茶行是 12 月 29 日 09:30，青山紙品是同一天 14:00，港口杯行是 12 月 30 日 08:15。新供應商缺少時間，兩個函式都回傳空值。」

```
SELECT id, supplier,
 make_timestamp(y,m,d,hh,mi,0) AS delivery_at,
 make_timestamp(y,m,d,hh,mi,0) + interval '2 hours' AS expected_end
FROM delivery_demo
WHERE hh IS NOT NULL
 AND make_time(hh,mi,0) < make_time(12,0,0)
ORDER BY id;
```

阿哲說：「找出中午十二點以前的送貨，並假設每次送貨需要兩小時。」

```
 id | supplier |     delivery_at     |    expected_end     
----+----------+---------------------+---------------------
  1 | 山嵐茶行 | 2026-12-29 09:30:00 | 2026-12-29 11:30:00
  3 | 港口杯行 | 2026-12-30 08:15:00 | 2026-12-30 10:15:00
(2 rows)
```

老周說：「只有山嵐茶行和港口杯行，預計完成時間分別是 11:30 和 10:15。」

```
SET LOCAL TIME ZONE 'Asia/Taipei';
```

淑芬說：「只在這個交易裡，把顯示時區設為台北時間。」

```
SET
```

```
SELECT make_timestamptz(2026,12,29,9,30,0,'Asia/Taipei') AS taipei,
 make_timestamptz(2026,12,29,9,30,0,'Asia/Tokyo') AS tokyo,
 make_timestamptz(2026,12,29,9,30,0,'Asia/Tokyo')
   - make_timestamptz(2026,12,29,9,30,0,'Asia/Taipei') AS difference;
```

阿哲說：「用 make_timestamptz 分別以台北和東京的時間建立同一天的 09:30。」

```
         taipei         |         tokyo          | difference 
------------------------+------------------------+------------
 2026-12-29 09:30:00+08 | 2026-12-29 08:30:00+08 | -01:00:00
(1 row)
```

老周說：「結果都以台北時間顯示。東京的 09:30 是台北的 08:30，比台北的 09:30 早一小時。」

```
SAVEPOINT delivery_check;
```

淑芬說：「設定儲存點，試試不存在的日期。」

```
SAVEPOINT
```

```
SELECT make_timestamp(2027,2,29,9,30,0);
```

阿哲說：「試著建立 2027 年 2 月 29 日的送貨時間。」

```
ERROR:  date field value out of range: 2027-02-29
```

老周說：「資料庫回報日期超出範圍，因為 2027 年不是閏年。」

```
ROLLBACK TO SAVEPOINT delivery_check;
```

淑芬說：「退回儲存點。」

```
ROLLBACK
```

```
SELECT make_time(9,30,15.5) AS fractional_seconds,
 make_timestamp(2028,2,29,23,0,0) AS leap_day,
 make_timestamp(2028,2,29,23,0,0) + interval '2 hours' AS two_hours_later;
```

阿哲說：「再試試帶小數的秒數，以及 2028 年閏日晚上十一點。」

```
 fractional_seconds |      leap_day       |   two_hours_later   
--------------------+---------------------+---------------------
 09:30:15.5         | 2028-02-29 23:00:00 | 2028-03-01 01:00:00
(1 row)
```

老周說：「make_time 保留了 15.5 秒。2028 年 2 月 29 日 23:00 加兩小時，會跨到 3 月 1 日 01:00。」

```
UPDATE delivery_demo
SET hh = 16, mi = 45
WHERE id = 4
RETURNING id, supplier, make_timestamp(y,m,d,hh,mi,0) AS delivery_at;
```

淑芬說：「替新供應商補上 16 點 45 分。」

```
 id | supplier |     delivery_at     
----+----------+---------------------
  4 | 新供應商 | 2026-12-30 16:45:00
(1 row)

UPDATE 1
```

阿哲說：「新供應商的送貨時間現在是 2026 年 12 月 30 日 16:45。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.delivery_demo') IS NULL AS demo_removed;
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

淑芬說：「分開記錄的數字可以直接組成送貨時間，之後篩選和計算兩小時後的時間都很方便。」

阿哲說：「遇到不存在的日期，資料庫會直接回報錯誤，不會自動改成別的日期。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十五篇終端機畫面：用 make_time 和 make_timestamp 組合供應商送貨時間](/images/posts/pg-159-make-time-timestamp/terminal.png)
