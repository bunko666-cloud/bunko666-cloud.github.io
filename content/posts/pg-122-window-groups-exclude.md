---
title: "用 GROUPS 和 EXCLUDE 調整視窗計算的範圍"
date: 2026-12-29T06:51:16+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "視窗函數", "GROUPS"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 JIT 在執行查詢時編譯運算式，這一篇用 GROUPS 把排序值相同的資料列當成一組來計算，並用 EXCLUDE CURRENT ROW、EXCLUDE GROUP 和 EXCLUDE TIES 排除視窗裡的部分資料。六筆示範資料中有三筆數量相同，可以看出 ROWS 和 GROUPS 的差別。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 JIT 在執行查詢時編譯運算式](/posts/pg-121-jit/)

# 用 GROUPS 和 EXCLUDE 調整視窗計算的範圍

淑芬說：「之前用視窗計算累計和移動平均，如果有好幾筆數量一樣，可以把它們當成同一組嗎。」

阿哲說：「可以，用 GROUPS 就能依排序值相同的資料分組。還可以用 EXCLUDE，從計算範圍裡排除目前這一列或同組的資料。」

老周說：「那我們放幾筆數量相同的資料來比較。」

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
CREATE TABLE peer_demo (id integer, item text, qty integer);
```

老周說：「建立示範資料表 peer_demo。」

```
CREATE TABLE
```

```
INSERT INTO peer_demo VALUES (1,'咖啡豆',10),(2,'茶包',20),(3,'糖包',20),
       (4,'紙杯',20),(5,'杯蓋',30),(6,'吸管',40);
```

淑芬說：「放入六筆資料，其中三筆的數量都是 20。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6。」

```
SELECT id, item, qty FROM peer_demo ORDER BY qty, id;
```

老周說：「依數量列出資料。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  10
  2 | 茶包   |  20
  3 | 糖包   |  20
  4 | 紙杯   |  20
  5 | 杯蓋   |  30
  6 | 吸管   |  40
(6 rows)
```

淑芬說：「數量依序是 10、20、20、20、30、40。茶包、糖包和紙杯都是 20。」

```
SELECT id, item, qty,
       sum(qty) OVER (ORDER BY qty ROWS BETWEEN 1 PRECEDING AND CURRENT ROW) AS rows_sum,
       sum(qty) OVER (ORDER BY qty GROUPS BETWEEN 1 PRECEDING AND CURRENT ROW) AS groups_sum
FROM peer_demo ORDER BY qty, id;
```

阿哲說：「比較 ROWS 和 GROUPS。ROWS 往前數一列，GROUPS 把排序值相同的列當成一組，往前數一組。」

```
 id |  item  | qty | rows_sum | groups_sum 
----+--------+-----+----------+------------
  1 | 咖啡豆 |  10 |       10 |         10
  2 | 茶包   |  20 |       30 |         70
  3 | 糖包   |  20 |       40 |         70
  4 | 紙杯   |  20 |       40 |         70
  5 | 杯蓋   |  30 |       50 |         90
  6 | 吸管   |  40 |       70 |         70
(6 rows)
```

老周說：「杯蓋的數量是 30。ROWS 只加上前一列的 20，得到 50；GROUPS 加上前一組的三個 20，得到 90。數量是 20 的三列，groups_sum 都是 70，也就是 10 加 20 加 20 加 20。」

```
SELECT id, item, qty,
       sum(qty) OVER (ORDER BY qty GROUPS BETWEEN CURRENT ROW AND 1 FOLLOWING) AS next_groups
FROM peer_demo ORDER BY qty, id;
```

淑芬說：「改成看目前這一組和後面一組。」

```
 id |  item  | qty | next_groups 
----+--------+-----+-------------
  1 | 咖啡豆 |  10 |          70
  2 | 茶包   |  20 |          90
  3 | 糖包   |  20 |          90
  4 | 紙杯   |  20 |          90
  5 | 杯蓋   |  30 |          70
  6 | 吸管   |  40 |          40
(6 rows)
```

阿哲說：「咖啡豆是 70，包含自己的 10 和後面三個 20。最後的吸管後面沒有其他組，所以只有自己的 40。」

```
SELECT id, item, qty,
       sum(qty) OVER (ORDER BY qty
         ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS all_sum,
       sum(qty) OVER (ORDER BY qty
         ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE CURRENT ROW) AS exclude_current
FROM peer_demo ORDER BY qty, id;
```

老周說：「接著用 EXCLUDE CURRENT ROW，從全部資料的總和排除目前這一列。」

```
 id |  item  | qty | all_sum | exclude_current 
----+--------+-----+---------+-----------------
  1 | 咖啡豆 |  10 |     140 |             130
  2 | 茶包   |  20 |     140 |             120
  3 | 糖包   |  20 |     140 |             120
  4 | 紙杯   |  20 |     140 |             120
  5 | 杯蓋   |  30 |     140 |             110
  6 | 吸管   |  40 |     140 |             100
(6 rows)
```

淑芬說：「全部總和是 140。咖啡豆排除自己的 10，剩下 130；吸管排除自己的 40，剩下 100。」

```
SELECT id, item, qty,
       sum(qty) OVER (ORDER BY qty ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE GROUP) AS exclude_group,
       sum(qty) OVER (ORDER BY qty ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE TIES) AS exclude_ties
FROM peer_demo ORDER BY qty, id;
```

阿哲說：「再比較 EXCLUDE GROUP 和 EXCLUDE TIES。」

```
 id |  item  | qty | exclude_group | exclude_ties 
----+--------+-----+---------------+--------------
  1 | 咖啡豆 |  10 |           130 |          140
  2 | 茶包   |  20 |            80 |          100
  3 | 糖包   |  20 |            80 |          100
  4 | 紙杯   |  20 |            80 |          100
  5 | 杯蓋   |  30 |           110 |          140
  6 | 吸管   |  40 |           100 |          140
(6 rows)
```

老周說：「EXCLUDE GROUP 排除目前這一列和所有同數量的列，所以數量 20 的列是 140 減 60，等於 80。EXCLUDE TIES 保留目前這一列，只排除其他同數量的列，所以數量 20 的列是 100。咖啡豆沒有同數量的其他列，exclude_ties 仍是 140。」

```
SELECT id, item, qty,
       round(qty - avg(qty) OVER (ORDER BY qty
         ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING EXCLUDE GROUP), 2) AS diff_from_others
FROM peer_demo ORDER BY qty, id;
```

淑芬說：「最後算每一列和不同數量資料的平均值差多少。」

```
 id |  item  | qty | diff_from_others 
----+--------+-----+------------------
  1 | 咖啡豆 |  10 |           -16.00
  2 | 茶包   |  20 |            -6.67
  3 | 糖包   |  20 |            -6.67
  4 | 紙杯   |  20 |            -6.67
  5 | 杯蓋   |  30 |             8.00
  6 | 吸管   |  40 |            20.00
(6 rows)
```

阿哲說：「咖啡豆是 -16.00，吸管是 20.00。也就是咖啡豆比不同數量資料的平均值少 16，吸管則多 20。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.peer_demo') IS NULL AS demo_removed;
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

淑芬說：「ROWS 一列一列計算範圍，GROUPS 則把排序值相同的列當成一組。」

阿哲說：「EXCLUDE CURRENT ROW 排除目前這一列，EXCLUDE GROUP 排除整組，EXCLUDE TIES 保留目前這一列，只排除其他同組的列。」

老周說：「以後遇到相同數值的資料，我會先想清楚它們要不要一起計算。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十八篇終端機畫面：用 GROUPS 和 EXCLUDE 調整視窗計算的範圍](/images/posts/pg-122-window-groups-exclude/terminal.png)
