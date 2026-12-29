---
title: "用 array_dims 查看倉庫庫存陣列的形狀"
date: 2026-12-29T08:22:17+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "陣列", "array_dims", "cardinality"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 array_sort 排列貨架上的庫存數量，這一篇用 array_dims、array_length、cardinality、array_lower 和 array_upper 檢查一維與二維庫存陣列，並處理從零開始編號的陣列。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 array_sort 排列貨架上的庫存數量](/posts/pg-152-array-sort/)

# 用 array_dims 查看倉庫庫存陣列的形狀

淑芬說：「倉庫有單排放貨，也有雙層貨架，存成陣列後，要怎麼知道每個陣列有幾層、多少格？」

阿哲說：「可以用 array_dims 查看陣列的維度，再用其他幾個函式分別查看長度和編號範圍。」

老周說：「空倉庫和還沒登記的情況也一起比較吧。」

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
CREATE TABLE warehouse_demo (id integer PRIMARY KEY, name text, stock integer[]);
```

老周說：「建立倉庫示範表 warehouse_demo。」

```
CREATE TABLE
```

```
INSERT INTO warehouse_demo VALUES
 (1,'單排',ARRAY[10,20,30]),
 (2,'雙層',ARRAY[[10,20,30],[40,NULL,60]]),
 (3,'從零編號','[0:2]={7,8,9}'),
 (4,'空倉庫',ARRAY[]::integer[]),
 (5,'未登記',NULL);
```

淑芬說：「放入五筆資料：單排、兩層各三格、從零開始編號、空陣列和空值。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT * FROM warehouse_demo ORDER BY id;
```

老周說：「先看原始資料。」

```
 id |   name   |           stock           
----+----------+---------------------------
  1 | 單排     | {10,20,30}
  2 | 雙層     | {{10,20,30},{40,NULL,60}}
  3 | 從零編號 | [0:2]={7,8,9}
  4 | 空倉庫   | {}
  5 | 未登記   | 
(5 rows)
```

淑芬說：「雙層貨架第二層中間有一格尚未記錄。從零編號的陣列前面標示了 [0:2]。」

```
SELECT name, array_dims(stock) AS dimensions,
 array_ndims(stock) AS dimension_count
FROM warehouse_demo ORDER BY id;
```

阿哲說：「查看每個陣列的維度範圍和維度數量。」

```
   name   | dimensions | dimension_count 
----------+------------+-----------------
 單排     | [1:3]      |               1
 雙層     | [1:2][1:3] |               2
 從零編號 | [0:2]      |               1
 空倉庫   |            |                
 未登記   |            |                
(5 rows)
```

老周說：「單排是 [1:3]，有一個維度。雙層是 [1:2][1:3]，表示兩層，每層三格。空陣列和空值在這兩個函式中都傳回空值。」

```
SELECT name,
 array_length(stock, 1) AS first_dimension,
 array_length(stock, 2) AS second_dimension,
 cardinality(stock) AS all_elements
FROM warehouse_demo ORDER BY id;
```

淑芬說：「比較各維度的長度和全部元素的數量。」

```
   name   | first_dimension | second_dimension | all_elements 
----------+-----------------+------------------+--------------
 單排     |               3 |                  |            3
 雙層     |               2 |                3 |            6
 從零編號 |               3 |                  |            3
 空倉庫   |                 |                  |            0
 未登記   |                 |                  |             
(5 rows)
```

阿哲說：「雙層的第一個維度長度是 2，第二個是 3，cardinality 算出總共 6 個元素，尚未記錄的那一格也算在內。空陣列的 array_length 是空值，cardinality 則是 0。」

```
SELECT name,
 array_lower(stock, 1) AS lower_bound,
 array_upper(stock, 1) AS upper_bound,
 stock[0] AS position_zero,
 stock[1] AS position_one
FROM warehouse_demo
WHERE id <> 2
ORDER BY id;
```

老周說：「查看第一個維度的起點和終點，並取出第 0 和第 1 個位置。」

```
   name   | lower_bound | upper_bound | position_zero | position_one 
----------+-------------+-------------+---------------+--------------
 單排     |           1 |           3 |               |           10
 從零編號 |           0 |           2 |             7 |            8
 空倉庫   |             |             |               |             
 未登記   |             |             |               |             
(4 rows)
```

淑芬說：「單排從 1 到 3，第 1 個位置是 10，第 0 個位置沒有值。從零編號的陣列從 0 到 2，第 0 個位置是 7，第 1 個位置是 8。」

```
SELECT name, stock[2][1] AS second_layer_first,
 stock[2][2] AS second_layer_second
FROM warehouse_demo
WHERE array_ndims(stock) = 2;
```

阿哲說：「找出二維陣列，取出第二層的前兩格。」

```
 name | second_layer_first | second_layer_second 
------+--------------------+---------------------
 雙層 |                 40 |                    
(1 row)
```

老周說：「第二層第一格是 40，第二格是原本就沒有記錄的空值。」

```
SELECT name, r.position AS expanded_order,
 array_lower(w.stock, 1) + r.position - 1 AS actual_subscript,
 r.value
FROM warehouse_demo w
CROSS JOIN LATERAL unnest(w.stock)
 WITH ORDINALITY AS r(value, position)
WHERE w.id = 3
ORDER BY r.position;
```

淑芬說：「把從零編號的陣列拆開，對照拆開後的順序和原本的編號。」

```
   name   | expanded_order | actual_subscript | value 
----------+----------------+------------------+-------
 從零編號 |              1 |                0 |     7
 從零編號 |              2 |                1 |     8
 從零編號 |              3 |                2 |     9
(3 rows)
```

阿哲說：「WITH ORDINALITY 從 1 開始計數。加上原來的起點再減 1，就得到原本的編號 0、1、2。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.warehouse_demo') IS NULL AS demo_removed;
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

淑芬說：「要看某個維度有多長可以用 array_length，要計算全部元素可以用 cardinality。」

阿哲說：「PostgreSQL 的陣列通常從 1 開始，但也可以指定其他起點，讀取不熟悉的陣列前可以先查 array_dims。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十九篇終端機畫面：用 array_dims 查看倉庫庫存陣列的形狀](/images/posts/pg-153-array-dims/terminal.png)
