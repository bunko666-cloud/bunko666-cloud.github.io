---
title: "用 UPDATE FROM 依另一張表修改資料"
date: 2026-12-29T06:18:26+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "UPDATE", "FROM"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 percentile_cont 和 mode 計算中位數和眾數，這一篇用 UPDATE FROM 依照另一張表的內容修改資料。在交易裡建立 stock_demo 和 recount_demo。stock_demo 有五筆庫存，recount_demo 列出盤點後的數量，其中杯蓋不在庫存裡，茶包的數量和原本相同。先用 JOIN 預覽對到的列，再用 UPDATE FROM 修改，並加上 IS DISTINCT FROM，只改數量不同的列，RETURNING 列出咖啡豆 15 和糖包 24，回覆 UPDATE 2。拿掉這個條件再改一次，對到的三列都寫入，回覆 UPDATE 3，茶包仍是 28。盤點表本身沒有改變。撤回交易後，兩張示範資料表都不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用 percentile_cont 和 mode 計算中位數和眾數](/posts/pg-110-percentile/)

# 用 UPDATE FROM 依另一張表修改資料

淑芬說：「盤點後的數量放在另一張表。庫存表裡，對得上的品項要改成盤點後的數量。可以依照另一張表來改嗎。」

阿哲說：「可以。UPDATE 的 SET 後面加上 FROM，就能參照另一張表，再用 WHERE 寫出兩張表怎麼對起來。第一百二十五篇[用 DELETE USING 依另一張表刪除資料](/posts/pg-109-delete-using/)談過依照另一張表刪除，今天接著看依照另一張表修改。」

老周說：「改之前想先看看會改到哪些列。數量本來就一樣的，也可以不要再寫一次。」

阿哲說：「可以先用 JOIN 預覽。只改數量不同的列，可以在 WHERE 裡加上 IS DISTINCT FROM。修改時加上 RETURNING，把改完的列拿回來。今天建立兩張示範資料表，放在交易裡，最後撤回。」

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
CREATE TABLE stock_demo (item text PRIMARY KEY, qty integer, supplier text);
```

老周說：「建立示範資料表 stock_demo，item 記品名並設成主鍵，qty 記數量，supplier 記供應商。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO stock_demo VALUES ('咖啡豆',12,'山嵐茶行'),('茶包',28,'山嵐茶行'),('糖包',30,'青山紙品'),
       ('紙杯',40,'青山紙品'),('攪拌棒',80,'青山紙品');
```

阿哲說：「放入五筆庫存。咖啡豆 12 山嵐茶行，茶包 28 山嵐茶行，糖包 30 青山紙品，紙杯 40 青山紙品，攪拌棒 80 青山紙品。」

```
INSERT 0 5
```

老周說：「回覆 INSERT 0 5，寫入了五筆。」

```
CREATE TABLE recount_demo (item text, new_qty integer);
```

淑芬說：「再建立 recount_demo，放盤點後的品項和數量。」

```
CREATE TABLE
```

阿哲說：「回覆 CREATE TABLE。」

```
INSERT INTO recount_demo VALUES ('咖啡豆',15),('茶包',28),('杯蓋',6),('糖包',24);
```

老周說：「放入四筆。咖啡豆 15，茶包 28，杯蓋 6，糖包 24。」

```
INSERT 0 4
```

淑芬說：「回覆 INSERT 0 4，寫入了四筆。」

```
SELECT item, qty, supplier FROM stock_demo ORDER BY item;
```

阿哲說：「先看庫存。」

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

老周說：「五筆都在，咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

```
SELECT item, new_qty FROM recount_demo ORDER BY item;
```

淑芬說：「再看盤點表。」

```
  item  | new_qty 
--------+---------
 咖啡豆 |      15
 杯蓋   |       6
 糖包   |      24
 茶包   |      28
(4 rows)
```

阿哲說：「四筆。咖啡豆 15，杯蓋 6，糖包 24，茶包 28。杯蓋不在庫存裡。」

```
SELECT s.item, s.qty AS old_qty, r.new_qty, s.supplier
FROM stock_demo s JOIN recount_demo r ON s.item = r.item
ORDER BY s.item;
```

老周說：「改之前，先用 JOIN 看看庫存和盤點表對得上的列。」

```
  item  | old_qty | new_qty | supplier 
--------+---------+---------+----------
 咖啡豆 |      12 |      15 | 山嵐茶行
 糖包   |      30 |      24 | 青山紙品
 茶包   |      28 |      28 | 山嵐茶行
(3 rows)
```

淑芬說：「對上三列。咖啡豆原本 12，盤點後 15。糖包原本 30，盤點後 24。茶包原本 28，盤點後也是 28。杯蓋沒有出現，因為庫存裡沒有杯蓋。」

```
UPDATE stock_demo s
SET qty = r.new_qty
FROM recount_demo r
WHERE s.item = r.item AND s.qty IS DISTINCT FROM r.new_qty
RETURNING s.item, s.qty, r.new_qty;
```

阿哲說：「現在修改。UPDATE stock_demo s，SET qty = r.new_qty，FROM recount_demo r，WHERE 寫 s.item = r.item，再加上 s.qty IS DISTINCT FROM r.new_qty，只改數量不同的列。RETURNING 看改完的數量。」

```
  item  | qty | new_qty 
--------+-----+---------
 咖啡豆 |  15 |      15
 糖包   |  24 |      24
(2 rows)

UPDATE 2
```

老周說：「RETURNING 列出兩列。咖啡豆 15，糖包 24。回覆 UPDATE 2。茶包沒有列出，因為原本和盤點後都是 28。」

```
SELECT item, qty, supplier FROM stock_demo ORDER BY item;
```

淑芬說：「看一下改完的庫存。」

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  15 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  24 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(5 rows)
```

阿哲說：「咖啡豆變成 15，糖包變成 24。茶包仍是 28，攪拌棒仍是 80，紙杯仍是 40。」

```
UPDATE stock_demo s
SET qty = r.new_qty
FROM recount_demo r
WHERE s.item = r.item
RETURNING s.item, s.qty, r.new_qty;
```

老周說：「如果拿掉 IS DISTINCT FROM，對到的列都會寫入嗎。」

```
  item  | qty | new_qty 
--------+-----+---------
 咖啡豆 |  15 |      15
 茶包   |  28 |      28
 糖包   |  24 |      24
(3 rows)

UPDATE 3
```

淑芬說：「RETURNING 列出三列。咖啡豆 15，茶包 28，糖包 24。回覆 UPDATE 3。這次茶包也寫入了，只是寫入的數量仍是 28。」

```
SELECT item, qty, supplier FROM stock_demo ORDER BY item;
```

阿哲說：「再看一次庫存。」

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  15 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  24 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(5 rows)
```

老周說：「庫存仍是五筆，咖啡豆 15、攪拌棒 80、糖包 24、紙杯 40、茶包 28。和剛才只改不同數量之後一樣。」

```
SELECT item, new_qty FROM recount_demo ORDER BY item;
```

淑芬說：「盤點表本身有沒有被改到。」

```
  item  | new_qty 
--------+---------
 咖啡豆 |      15
 杯蓋   |       6
 糖包   |      24
 茶包   |      28
(4 rows)
```

阿哲說：「盤點表還是四筆，咖啡豆 15、杯蓋 6、糖包 24、茶包 28。UPDATE FROM 只改 UPDATE 指定的那張表，FROM 裡的表不會被改。」

```
ROLLBACK;
```

老周說：「示範到這裡，把整個交易撤回。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.stock_demo') IS NULL AS stock_removed,
       to_regclass('public.recount_demo') IS NULL AS recount_removed;
```

阿哲說：「確認兩張示範資料表。to_regclass 找不到名稱時會回傳空值。」

```
 stock_removed | recount_removed 
---------------+-----------------
 t             | t
(1 row)
```

老周說：「stock_removed 和 recount_removed 都是 t，兩張示範資料表都不在了。」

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

淑芬說：「UPDATE FROM 依照另一張表修改 UPDATE 指定的資料表。先用 JOIN 預覽，可以看到咖啡豆和糖包的數量不同，茶包的數量相同，杯蓋對不到庫存。」

阿哲說：「加上 IS DISTINCT FROM，只改數量不同的列，回覆 UPDATE 2。拿掉這個條件，對到的三列都寫入，回覆 UPDATE 3，茶包仍是 28。盤點表沒有被改。撤回交易後，兩張示範資料表都不在了，purchase 和 vendor 沒有改變。」

老周說：「以後要依照盤點表改庫存，我可以先 JOIN 預覽，只改數量不同的列，再用 RETURNING 核對改完的數量。」

下面是實際在終端機跑過的畫面。

![第一百二十七篇終端機畫面：用 UPDATE FROM 依另一張表修改資料](/images/posts/pg-111-update-from/terminal.png)
