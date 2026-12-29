---
title: "用 array_positions 找出配送路線中的站點"
date: 2026-12-29T08:07:41+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "陣列", "array_positions"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 width_bucket 將訂購數量分成不同區間，這一篇用 array_position 和 array_positions 定位配送路線中的站點，查出空缺站點及下一站，並列出重複經過同一站的路線。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 width_bucket 將訂購數量分成不同區間](/posts/pg-147-width-bucket/)

# 用 array_positions 找出配送路線中的站點

淑芬說：「有一條配送路線會經過台北好幾次，我想知道每次是第幾站。」

阿哲說：「array_position 會找第一次出現的位置，array_positions 則會找出所有位置。」

老周說：「有些站點還沒確定，我們也把它們放進來一起查。」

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
CREATE TABLE route_demo (id integer PRIMARY KEY, route text, stops text[]);
```

老周說：「建立配送路線示範表 route_demo，用陣列依序保存站點。」

```
CREATE TABLE
```

```
INSERT INTO route_demo VALUES
 (1,'北線',ARRAY['台北','台中','台北','基隆','台北']),
 (2,'中線',ARRAY['台中',NULL,'彰化',NULL]),
 (3,'東線',ARRAY[]::text[]),
 (4,'未排班',NULL);
```

淑芬說：「放入四條路線。北線經過三次台北，中線有兩個尚未填寫的站點，東線是空陣列，最後一條還沒有清單。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT * FROM route_demo ORDER BY id;
```

老周說：「先看原始路線。」

```
 id | route  |           stops            
----+--------+----------------------------
  1 | 北線   | {台北,台中,台北,基隆,台北}
  2 | 中線   | {台中,NULL,彰化,NULL}
  3 | 東線   | {}
  4 | 未排班 | 
(4 rows)
```

淑芬說：「北線依序是台北、台中、台北、基隆、台北。」

```
SELECT id, route,
 array_position(stops, '台北') AS first_position,
 array_positions(stops, '台北') AS all_positions
FROM route_demo ORDER BY id;
```

阿哲說：「找出台北第一次出現的位置和所有位置。」

```
 id | route  | first_position | all_positions 
----+--------+----------------+---------------
  1 | 北線   |              1 | {1,3,5}
  2 | 中線   |                | {}
  3 | 東線   |                | {}
  4 | 未排班 |                | 
(4 rows)
```

老周說：「北線第一次出現在第 1 站，全部位置是第 1、3、5 站。中線和東線找不到台北，array_positions 傳回空陣列；沒有清單的路線則傳回空值。」

```
SELECT id,
 array_position(stops, '台北', 3) AS from_third,
 array_position(stops, '台中') AS taichung,
 array_position(stops, '高雄') AS missing,
 array_positions(stops, '高雄') AS all_missing
FROM route_demo WHERE id = 1;
```

淑芬說：「在北線從第 3 站開始找台北，同時找台中和高雄。」

```
 id | from_third | taichung | missing | all_missing 
----+------------+----------+---------+-------------
  1 |          3 |        2 |         | {}
(1 row)
```

阿哲說：「從第 3 站開始，找到的台北在第 3 站。台中在第 2 站。高雄沒有出現，所以一個結果是空值，另一個是空陣列。」

```
SELECT id, route,
 array_position(stops, NULL) AS first_null,
 array_positions(stops, NULL) AS all_nulls
FROM route_demo ORDER BY id;
```

老周說：「搜尋陣列裡尚未填寫的站點。」

```
 id | route  | first_null | all_nulls 
----+--------+------------+-----------
  1 | 北線   |            | {}
  2 | 中線   |          2 | {2,4}
  3 | 東線   |            | {}
  4 | 未排班 |            | 
(4 rows)
```

淑芬說：「兩個函式都能找到空值元素。中線的第 2 站和第 4 站都還沒填。」

```
SELECT p.trip,
 p.position,
 r.stops[p.position] AS stop,
 r.stops[p.position + 1] AS next_stop
FROM route_demo r
CROSS JOIN LATERAL unnest(array_positions(r.stops, '台北'))
 WITH ORDINALITY AS p(position, trip)
WHERE r.id = 1
ORDER BY p.trip;
```

阿哲說：「把北線所有台北的位置拆成一列一列，看看每次離開台北後的下一站。」

```
 trip | position | stop | next_stop 
------+----------+------+-----------
    1 |        1 | 台北 | 台中
    2 |        3 | 台北 | 基隆
    3 |        5 | 台北 | 
(3 rows)
```

老周說：「第一次離開台北後到台中，第二次後到基隆。第三次是第 5 站，也是最後一站，所以沒有下一站。」

```
SELECT id, route,
 cardinality(array_positions(stops, '台北')) AS taipei_count,
 array_positions(stops, '台北') AS positions
FROM route_demo
WHERE cardinality(array_positions(stops, '台北')) > 1
ORDER BY id;
```

淑芬說：「用 cardinality 計算位置的數量，找出超過一次經過台北的路線。」

```
 id | route | taipei_count | positions 
----+-------+--------------+-----------
  1 | 北線  |            3 | {1,3,5}
(1 row)
```

阿哲說：「只有北線，共三次。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.route_demo') IS NULL AS demo_removed;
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

淑芬說：「只需要第一個位置就用 array_position；要列出每一次出現的位置，就用 array_positions。」

阿哲說：「利用這些位置，可以查看每次經過台北後的下一站；搜尋空值，則能列出還沒填寫的站點。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十四篇終端機畫面：用 array_positions 找出配送路線中的站點](/images/posts/pg-148-array-positions/terminal.png)
