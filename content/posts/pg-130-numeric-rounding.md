---
title: "比較 numeric 和浮點數的捨入與轉型結果"
date: 2026-12-29T07:16:40+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "numeric", "捨入"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 age 和 INTERVAL 計算合約期間與月底日期，這一篇比較不同型別的捨入方式、整數除法、浮點數的誤差，以及寫入 numeric 欄位時的捨入和溢位。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 age 和 INTERVAL 計算合約期間與月底日期](/posts/pg-129-interval-age/)

# 比較 numeric 和浮點數的捨入與轉型結果

淑芬說：「我在對帳時發現，同樣是 2.5，用不同方式取整數，結果好像不一樣。」

阿哲說：「捨入結果會受到數字型別影響。我們用 numeric 和 double precision 來比較，也看看除法和寫入資料表時會發生什麼。」

老周說：「好，連負數也一起看看。」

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
CREATE TABLE rounding_demo (id integer, amount numeric);
```

老周說：「建立示範表 rounding_demo，amount 欄位用 numeric。」

```
CREATE TABLE
```

```
INSERT INTO rounding_demo VALUES (1,1.5),(2,2.5),(3,-1.5),(4,-2.5);
```

淑芬說：「放入 1.5、2.5、-1.5 和 -2.5。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT amount,
 round(amount) AS numeric_round,
 round(amount::double precision) AS float_round,
 amount::integer AS as_integer
FROM rounding_demo ORDER BY id;
```

老周說：「比較 numeric 的 round、轉成 double precision 後的 round，以及直接轉成整數。」

```
 amount | numeric_round | float_round | as_integer 
--------+---------------+-------------+------------
    1.5 |             2 |           2 |          2
    2.5 |             3 |           2 |          3
   -1.5 |            -2 |          -2 |         -2
   -2.5 |            -3 |          -2 |         -3
(4 rows)
```

淑芬說：「2.5 用 numeric 的 round 得到 3，轉成 double precision 後得到 2。-2.5 則分別是 -3 和 -2。numeric 遇到剛好一半時會遠離零，double precision 會取最接近的偶數。這次 numeric 直接轉成整數的結果和 numeric 的 round 相同。」

```
SELECT amount, trunc(amount) AS truncated,
 floor(amount) AS floored, ceil(amount) AS ceiled
FROM rounding_demo ORDER BY id;
```

阿哲說：「再比較 trunc、floor 和 ceil。」

```
 amount | truncated | floored | ceiled 
--------+-----------+---------+--------
    1.5 |         1 |       1 |      2
    2.5 |         2 |       2 |      3
   -1.5 |        -1 |      -2 |     -1
   -2.5 |        -2 |      -3 |     -2
(4 rows)
```

老周說：「-1.5 用 trunc 去掉小數後是 -1，用 floor 往較小的整數取是 -2，用 ceil 往較大的整數取是 -1。正數的 trunc 和 floor 這次結果相同。」

```
SELECT 5 / 2 AS integer_division,
 5::numeric / 2 AS numeric_division,
 round(5 / 2, 1) AS rounded_after_division,
 round(5::numeric / 2, 1) AS rounded_numeric;
```

淑芬說：「看看 5 除以 2。」

```
 integer_division |  numeric_division  | rounded_after_division | rounded_numeric 
------------------+--------------------+------------------------+-----------------
                2 | 2.5000000000000000 |                    2.0 |             2.5
(1 row)
```

阿哲說：「兩個整數相除得到 2，先把 5 轉成 numeric 再除，得到 2.5。整數除完再捨入到小數第一位仍是 2.0，先轉型再除並捨入才是 2.5。」

```
SELECT 0.1::numeric + 0.2::numeric = 0.3::numeric AS numeric_equal,
 0.1::double precision + 0.2::double precision = 0.3::double precision AS float_equal,
 (0.1::double precision + 0.2::double precision) - 0.3::double precision AS difference;
```

老周說：「比較 0.1 加 0.2 是否等於 0.3。」

```
 numeric_equal | float_equal |      difference       
---------------+-------------+-----------------------
 t             | f           | 5.551115123125783e-17
(1 row)
```

淑芬說：「numeric_equal 是 t，float_equal 是 f。浮點數相加後和 0.3 相差 5.551115123125783e-17，因為 0.1 和 0.2 無法用二進位浮點數完全精確地表示。」

```
CREATE TABLE amount_demo (id integer, amount numeric(5,2));
```

阿哲說：「建立 amount_demo，amount 用 numeric(5,2)，總共最多五位數，其中兩位是小數。」

```
CREATE TABLE
```

```
INSERT INTO amount_demo VALUES (1,12.345),(2,12.344),(3,999.994) RETURNING *;
```

老周說：「寫入三個有三位小數的數字。」

```
 id | amount 
----+--------
  1 |  12.35
  2 |  12.34
  3 | 999.99
(3 rows)

INSERT 0 3
```

淑芬說：「12.345 存成 12.35，12.344 存成 12.34，999.994 存成 999.99。寫入時就捨入到小數第二位了。」

```
SELECT sum(round(v, 2)) AS sum_of_rounded,
 round(sum(v), 2) AS rounded_sum
FROM (VALUES (1.335::numeric),(1.335),(1.335)) AS t(v);
```

阿哲說：「比較每一筆先捨入再加總，和先加總再捨入。」

```
 sum_of_rounded | rounded_sum 
----------------+-------------
           4.02 |        4.01
(1 row)
```

老周說：「三個 1.335，每一筆先捨入成 1.34，加總是 4.02。先加總是 4.005，再捨入是 4.01。」

```
SAVEPOINT before_overflow;
```

淑芬說：「設一個儲存點，接著試一個更大的數字。」

```
SAVEPOINT
```

```
INSERT INTO amount_demo VALUES (4,999.995);
```

阿哲說：「寫入 999.995。」

```
ERROR:  numeric field overflow
DETAIL:  A field with precision 5, scale 2 must round to an absolute value less than 10^3.
```

老周說：「出現 numeric field overflow。999.995 捨入後會變成 1000，超過 numeric(5,2) 能存放的範圍。」

```
ROLLBACK TO SAVEPOINT before_overflow;
```

淑芬說：「回到剛才的儲存點。」

```
ROLLBACK
```

```
SELECT * FROM amount_demo ORDER BY id;
```

阿哲說：「看看金額示範表。」

```
 id | amount 
----+--------
  1 |  12.35
  2 |  12.34
  3 | 999.99
(3 rows)
```

老周說：「還是原來的三筆，第四筆沒有寫入。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.rounding_demo') IS NULL AS rounding_removed,
       to_regclass('public.amount_demo') IS NULL AS amount_removed;
```

老周說：「確認兩張示範資料表。」

```
 rounding_removed | amount_removed 
------------------+----------------
 t                | t
(1 row)
```

淑芬說：「兩個欄位都是 t，示範資料表已經不在了。」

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

阿哲說：「記錄金額時，我會用 numeric，並先決定每一筆先捨入，還是加總後才捨入。」

老周說：「這次三個 1.335，因為捨入順序不同，分別得到 4.02 和 4.01。」

淑芬說：「除法如果需要保留小數，也要在相除之前先轉成 numeric。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十六篇終端機畫面：比較 numeric 和浮點數的捨入與轉型結果](/images/posts/pg-130-numeric-rounding/terminal.png)
