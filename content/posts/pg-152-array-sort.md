---
title: "用 array_sort 排列貨架上的庫存數量"
date: 2026-12-29T08:18:56+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "陣列", "array_sort", "array_reverse"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 isfinite 區分有期限與無期限的合約，這一篇用 array_sort 將貨架陣列中的數量排序，決定空值放在前面或後面，並與反轉順序的 array_reverse 比較。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 isfinite 區分有期限與無期限的合約](/posts/pg-151-isfinite-dates/)

# 用 array_sort 排列貨架上的庫存數量

淑芬說：「每個貨架的各格數量都記在一個陣列裡，我想直接把陣列裡的數字排好。」

阿哲說：「可以用 array_sort，不必先把陣列拆開。」

老周說：「有些格子還沒盤點，記得看看空值會排到哪裡。」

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
CREATE TABLE shelf_demo (id integer PRIMARY KEY, shelf text, qty integer[]);
```

老周說：「建立貨架示範表 shelf_demo。」

```
CREATE TABLE
```

```
INSERT INTO shelf_demo VALUES
 (1,'A架',ARRAY[30,10,NULL,20,10]),
 (2,'B架',ARRAY[5,50,15]),
 (3,'C架',ARRAY[]::integer[]),
 (4,'D架',NULL);
```

淑芬說：「放入四個貨架。A架有一格尚未盤點，也有兩個相同的數量 10；C架是空的，D架沒有清單。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT * FROM shelf_demo ORDER BY id;
```

老周說：「先看原始資料。」

```
 id | shelf |        qty         
----+-------+--------------------
  1 | A架   | {30,10,NULL,20,10}
  2 | B架   | {5,50,15}
  3 | C架   | {}
  4 | D架   | 
(4 rows)
```

淑芬說：「A架是 30、10、空值、20、10。B架是 5、50、15。」

```
SELECT shelf, qty,
 array_sort(qty) AS ascending,
 array_sort(qty, true) AS descending
FROM shelf_demo ORDER BY id;
```

阿哲說：「預設由小到大排序，第二個參數設為 true 則由大到小排序。」

```
 shelf |        qty         |     ascending      |     descending     
-------+--------------------+--------------------+--------------------
 A架   | {30,10,NULL,20,10} | {10,10,20,30,NULL} | {NULL,30,20,10,10}
 B架   | {5,50,15}          | {5,15,50}          | {50,15,5}
 C架   | {}                 | {}                 | {}
 D架   |                    |                    | 
(4 rows)
```

老周說：「A架由小到大是 10、10、20、30，空值在最後。由大到小時，空值預設跑到最前面。重複的數字都保留了。」

```
SELECT shelf,
 array_sort(qty, false, true) AS asc_null_first,
 array_sort(qty, true, false) AS desc_null_last,
 array_reverse(qty) AS reversed
FROM shelf_demo
WHERE id IN (1,2)
ORDER BY id;
```

淑芬說：「用第三個參數指定空值的位置，並和 array_reverse 比較。」

```
 shelf |   asc_null_first   |   desc_null_last   |      reversed      
-------+--------------------+--------------------+--------------------
 A架   | {NULL,10,10,20,30} | {30,20,10,10,NULL} | {10,20,NULL,10,30}
 B架   | {5,15,50}          | {50,15,5}          | {15,50,5}
(2 rows)
```

阿哲說：「第三個參數是 true 時，空值放前面；是 false 時，空值放後面。array_reverse 只把原本的順序倒過來，A架變成 10、20、空值、10、30，並沒有依大小排列。」

```
SELECT shelf,
 (array_sort(qty))[1] AS smallest,
 (array_sort(qty, true))[1] AS default_descending_first,
 (array_sort(qty, true, false))[1] AS largest
FROM shelf_demo ORDER BY id;
```

老周說：「取出排序後的第一個元素，分別找最小值和最大值。」

```
 shelf | smallest | default_descending_first | largest 
-------+----------+--------------------------+---------
 A架   |       10 |                          |      30
 B架   |        5 |                       50 |      50
 C架   |          |                          |        
 D架   |          |                          |        
(4 rows)
```

淑芬說：「A架最小是 10。預設由大到小時，A架第一個是空值；把空值放到後面，取出的最大數量才是 30。」

```
SELECT shelf, qty,
 qty = array_sort(qty, true, false) AS already_descending,
 array_reverse(array_sort(qty)) AS reversed_ascending
FROM shelf_demo
WHERE id IN (1,2)
ORDER BY id;
```

阿哲說：「檢查原本的資料是否已經由大到小，並把由小到大的結果反轉。」

```
 shelf |        qty         | already_descending | reversed_ascending 
-------+--------------------+--------------------+--------------------
 A架   | {30,10,NULL,20,10} | f                  | {NULL,30,20,10,10}
 B架   | {5,50,15}          | f                  | {50,15,5}
(2 rows)
```

老周說：「兩個貨架原本都不是由大到小。先排序再反轉，A架的空值也會跟著移到最前面。」

```
UPDATE shelf_demo
SET qty = array_sort(qty)
WHERE shelf IN ('A架','B架')
RETURNING shelf, qty;
```

淑芬說：「把 A架和 B架改成由小到大並保存。」

```
 shelf |        qty         
-------+--------------------
 A架   | {10,10,20,30,NULL}
 B架   | {5,15,50}
(2 rows)

UPDATE 2
```

阿哲說：「更新了兩個貨架，A架和 B架都已由小到大排列。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.shelf_demo') IS NULL AS demo_removed;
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

淑芬說：「要依數值排列就用 array_sort，只想把原本順序倒過來，就用 array_reverse。」

阿哲說：「陣列裡可能有空值時，最好明確指定空值的位置，取出第一個元素時才不會誤會。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十八篇終端機畫面：用 array_sort 排列貨架上的庫存數量](/images/posts/pg-152-array-sort/terminal.png)
