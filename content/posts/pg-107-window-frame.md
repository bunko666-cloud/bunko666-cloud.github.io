---
title: "用視窗的範圍計算累計和移動平均"
date: 2026-12-29T06:00:57+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "視窗函數", "移動平均"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 jsonb_set 修改 JSON 資料，這一篇接著第三十五篇的視窗函數，把視窗的範圍寫出來。在交易裡建立示範資料表 daily_qty_demo，放入六天的數量。先比較沒寫範圍的累計和明寫 ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW 的累計，再用 2 PRECEDING 算最近三天的合計、列數和移動平均，也看前一天到後一天的範圍。最後照數量排序，比較 ROWS 和 RANGE 在數量相同時的差別。撤回交易後，示範資料表不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用 jsonb_set 修改 JSON 資料](/posts/pg-106-jsonb-set/)

# 用視窗的範圍計算累計和移動平均

淑芬說：「第三十五篇看過累計，每一列旁邊寫到目前為止的合計。我想再看只算最近三天的合計和平均。」

阿哲說：「那要把視窗的範圍寫出來。第三十五篇[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)用 OVER 裡的 ORDER BY 一列一列往下加，沒有寫範圍。今天把範圍寫出來，看累計、最近三天的合計和移動平均。」

老周說：「如果排序用的數量有相同的，算法會不會不一樣。」

阿哲說：「會。最後用 ROWS 和 RANGE 比較。今天用一張示範資料表，放在交易裡，最後撤回。」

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
CREATE TABLE daily_qty_demo (day_no integer, item text, qty integer);
```

老周說：「建立示範資料表 daily_qty_demo，day_no 記第幾天，item 記品名，qty 記數量。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO daily_qty_demo VALUES (1,'咖啡豆',12),(2,'茶包',20),(3,'糖包',20),(4,'紙杯',16),(5,'攪拌棒',32),(6,'杯蓋',24);
```

阿哲說：「放入六天的數量。第 1 天咖啡豆 12，第 2 天茶包 20，第 3 天糖包 20，第 4 天紙杯 16，第 5 天攪拌棒 32，第 6 天杯蓋 24。」

```
INSERT 0 6
```

老周說：「回覆 INSERT 0 6，寫入了六筆。」

```
SELECT day_no, item, qty FROM daily_qty_demo ORDER BY day_no;
```

淑芬說：「先把六天照天數排出來。」

```
 day_no |  item  | qty 
--------+--------+-----
      1 | 咖啡豆 |  12
      2 | 茶包   |  20
      3 | 糖包   |  20
      4 | 紙杯   |  16
      5 | 攪拌棒 |  32
      6 | 杯蓋   |  24
(6 rows)
```

阿哲說：「六筆都在。第 2 天和第 3 天的數量都是 20，後面比較 ROWS 和 RANGE 時會用到這兩筆。」

```
SELECT day_no, item, qty, sum(qty) OVER (ORDER BY day_no) AS running_default FROM daily_qty_demo ORDER BY day_no;
```

老周說：「先不寫範圍，只在 OVER 裡照 day_no 排序，算累計。」

```
 day_no |  item  | qty | running_default 
--------+--------+-----+-----------------
      1 | 咖啡豆 |  12 |              12
      2 | 茶包   |  20 |              32
      3 | 糖包   |  20 |              52
      4 | 紙杯   |  16 |              68
      5 | 攪拌棒 |  32 |             100
      6 | 杯蓋   |  24 |             124
(6 rows)
```

淑芬說：「累計是 12、32、52、68、100、124。第 1 天 12，加上第 2 天 20 是 32，再加上第 3 天 20 是 52，加上第 4 天 16 是 68，加上第 5 天 32 是 100，加上第 6 天 24 是 124。」

```
SELECT day_no, item, qty, sum(qty) OVER (ORDER BY day_no ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_rows FROM daily_qty_demo ORDER BY day_no;
```

阿哲說：「現在把範圍寫出來。ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW 是從第一列算到目前這一列，一列一列算。」

```
 day_no |  item  | qty | running_rows 
--------+--------+-----+--------------
      1 | 咖啡豆 |  12 |           12
      2 | 茶包   |  20 |           32
      3 | 糖包   |  20 |           52
      4 | 紙杯   |  16 |           68
      5 | 攪拌棒 |  32 |          100
      6 | 杯蓋   |  24 |          124
(6 rows)
```

老周說：「running_rows 也是 12、32、52、68、100、124，和剛才沒寫範圍的結果一樣。照天數排序時，每一天只有一列，所以預設的累計和這個寫法相同。」

```
SELECT day_no, item, qty, sum(qty) OVER (ORDER BY day_no ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS sum_3days FROM daily_qty_demo ORDER BY day_no;
```

淑芬說：「如果不要從第一天加到現在，只看最近三天呢。」

```
 day_no |  item  | qty | sum_3days 
--------+--------+-----+-----------
      1 | 咖啡豆 |  12 |        12
      2 | 茶包   |  20 |        32
      3 | 糖包   |  20 |        52
      4 | 紙杯   |  16 |        56
      5 | 攪拌棒 |  32 |        68
      6 | 杯蓋   |  24 |        72
(6 rows)
```

阿哲說：「ROWS BETWEEN 2 PRECEDING AND CURRENT ROW 是目前這一列，加上前面兩列。第 1 天 sum_3days 是 12。第 2 天是 12 加 20，等於 32。第 3 天是 12、20、20，等於 52。第 4 天是 20、20、16，等於 56。第 5 天是 20、16、32，等於 68。第 6 天是 16、32、24，等於 72。」

```
SELECT day_no, item, qty, count(*) OVER (ORDER BY day_no ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS rows_in_window FROM daily_qty_demo ORDER BY day_no;
```

老周說：「前面幾天還沒有滿三天，這個範圍裡實際有幾列。」

```
 day_no |  item  | qty | rows_in_window 
--------+--------+-----+----------------
      1 | 咖啡豆 |  12 |              1
      2 | 茶包   |  20 |              2
      3 | 糖包   |  20 |              3
      4 | 紙杯   |  16 |              3
      5 | 攪拌棒 |  32 |              3
      6 | 杯蓋   |  24 |              3
(6 rows)
```

淑芬說：「rows_in_window 第 1 天是 1，第 2 天是 2，從第 3 天開始都是 3。前面不夠三列時，就只算已經有的列。」

```
SELECT day_no, item, qty, round(avg(qty) OVER (ORDER BY day_no ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS avg_3days FROM daily_qty_demo ORDER BY day_no;
```

阿哲說：「同一個範圍改成平均，就是最近三天的移動平均。用 round 留兩位小數。」

```
 day_no |  item  | qty | avg_3days 
--------+--------+-----+-----------
      1 | 咖啡豆 |  12 |     12.00
      2 | 茶包   |  20 |     16.00
      3 | 糖包   |  20 |     17.33
      4 | 紙杯   |  16 |     18.67
      5 | 攪拌棒 |  32 |     22.67
      6 | 杯蓋   |  24 |     24.00
(6 rows)
```

老周說：「avg_3days 是 12.00、16.00、17.33、18.67、22.67、24.00。第 1 天只有 12，平均 12.00。第 2 天是 32 除以 2，平均 16.00。第 3 天是 52 除以 3，平均 17.33。後面三天的合計除以 3，分別是 18.67、22.67 和 24.00。」

```
SELECT day_no, item, qty, sum(qty) OVER (ORDER BY day_no ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING) AS sum_around FROM daily_qty_demo ORDER BY day_no;
```

淑芬說：「範圍也可以往後看嗎。」

```
 day_no |  item  | qty | sum_around 
--------+--------+-----+------------
      1 | 咖啡豆 |  12 |         32
      2 | 茶包   |  20 |         52
      3 | 糖包   |  20 |         56
      4 | 紙杯   |  16 |         68
      5 | 攪拌棒 |  32 |         72
      6 | 杯蓋   |  24 |         56
(6 rows)
```

阿哲說：「可以。ROWS BETWEEN 1 PRECEDING AND 1 FOLLOWING 看前一列、目前這一列和後一列。第 1 天沒有前一列，12 加 20 是 32。第 2 天是 12、20、20，等於 52。第 3 天是 20、20、16，等於 56。第 4 天是 20、16、32，等於 68。第 5 天是 16、32、24，等於 72。第 6 天沒有後一列，32 加 24 是 56。」

```
SELECT day_no, item, qty,
       sum(qty) OVER (ORDER BY qty ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS rows_running,
       sum(qty) OVER (ORDER BY qty RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS range_running
FROM daily_qty_demo ORDER BY qty, day_no;
```

老周說：「如果改成照數量排序，第 2 天和第 3 天的數量都是 20，ROWS 和 RANGE 會不會不同。」

```
 day_no |  item  | qty | rows_running | range_running 
--------+--------+-----+--------------+---------------
      1 | 咖啡豆 |  12 |           12 |            12
      4 | 紙杯   |  16 |           28 |            28
      2 | 茶包   |  20 |           48 |            68
      3 | 糖包   |  20 |           68 |            68
      6 | 杯蓋   |  24 |           92 |            92
      5 | 攪拌棒 |  32 |          124 |           124
(6 rows)
```

淑芬說：「有不同。咖啡豆 12 兩邊都是 12，紙杯 16 兩邊都是 28。茶包 20 的 rows_running 是 48，range_running 是 68。糖包 20 兩邊都是 68。杯蓋 24 兩邊都是 92，攪拌棒 32 兩邊都是 124。」

阿哲說：「ROWS 一列一列算。照數量排時，茶包排在糖包前面，所以茶包的 ROWS 累計是 12、16、20，等於 48，還沒有加上糖包的 20。RANGE 把排序值相同的列看成一起，茶包和糖包的數量都是 20，所以兩列的 RANGE 累計都把兩個 20 算進去，都是 68。」

```
ROLLBACK;
```

老周說：「示範到這裡，把整個交易撤回。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.daily_qty_demo') IS NULL AS demo_removed;
```

阿哲說：「確認一下示範資料表。to_regclass 找不到這個名稱時會回傳空值。」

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

淑芬說：「ROWS 照列數決定範圍，RANGE 照排序的值決定範圍。數量沒有相同時，這次的累計一樣。數量相同時，RANGE 會把相同的列一起算進去。」

阿哲說：「今天把累計的範圍明寫出來，再用前面兩列到目前這一列算最近三天的合計和移動平均，也看了前一列到後一列。撤回交易後，daily_qty_demo 不在了，purchase 和 vendor 沒有改變。」

老周說：「以後要看最近幾天的平均，我可以先寫好範圍，再核對前面幾列實際算了幾筆。」

下面是實際在終端機跑過的畫面。

![第一百二十三篇終端機畫面：用視窗的範圍計算累計和移動平均](/images/posts/pg-107-window-frame/terminal.png)
