---
title: "用 DELETE USING 依另一張表刪除資料"
date: 2026-12-29T06:11:20+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "DELETE", "USING"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 GROUPING SETS 指定要看的小計，這一篇用 DELETE USING 依照另一張表的內容刪除資料。在交易裡建立 stock_demo 和 remove_demo。stock_demo 有六筆庫存，remove_demo 列出要移除的品項，其中糖包列了兩次，茶葉不在庫存裡。先用 JOIN 預覽會對到的列，再用 DELETE USING 刪除，並用 RETURNING 看刪掉的糖包和杯蓋。清單裡重複的糖包只讓糖包刪一次。再看庫存剩下四筆，清單本身沒有改變。同一句再執行一次，回覆 DELETE 0。撤回交易後，兩張示範資料表都不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用 GROUPING SETS 指定要看的小計](/posts/pg-108-grouping-sets/)

# 用 DELETE USING 依另一張表刪除資料

淑芬說：「有一張清單列出要移除的品項。庫存表裡，這些品項要一起刪掉。可以依照另一張表來刪嗎。」

阿哲說：「可以。DELETE 後面加上 USING，就能參照另一張表，再用 WHERE 寫出兩張表怎麼對起來。第三十篇[在交易裡刪掉資料，再撤回](/posts/pg-14-delete/)談過用條件刪除，今天接著看依照另一張表刪除。」

老周說：「刪之前想先看看會刪到哪些列。刪完也想知道清單本身有沒有被改到。」

阿哲說：「可以先用 JOIN 預覽，刪除時加上 RETURNING，把刪掉的列拿回來。今天建立兩張示範資料表，放在交易裡，最後撤回。」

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
CREATE TABLE stock_demo (item text, qty integer, supplier text);
```

老周說：「建立示範資料表 stock_demo，item 記品名，qty 記數量，supplier 記供應商。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO stock_demo VALUES ('咖啡豆',12,'山嵐茶行'),('茶包',28,'山嵐茶行'),('糖包',30,'青山紙品'),
       ('紙杯',40,'青山紙品'),('攪拌棒',80,'青山紙品'),('杯蓋',6,'港口杯行');
```

阿哲說：「放入六筆庫存。咖啡豆 12 山嵐茶行，茶包 28 山嵐茶行，糖包 30 青山紙品，紙杯 40 青山紙品，攪拌棒 80 青山紙品，杯蓋 6 港口杯行。」

```
INSERT 0 6
```

老周說：「回覆 INSERT 0 6，寫入了六筆。」

```
CREATE TABLE remove_demo (item text, reason text);
```

淑芬說：「再建立 remove_demo，放要移除的品項和原因。」

```
CREATE TABLE
```

阿哲說：「回覆 CREATE TABLE。」

```
INSERT INTO remove_demo VALUES ('糖包','停售'),('杯蓋','停售'),('茶葉','停售'),('糖包','重複列出');
```

老周說：「放入四筆。糖包停售，杯蓋停售，茶葉停售，糖包又列了一次，原因寫重複列出。」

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
 杯蓋   |   6 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

老周說：「六筆都在，咖啡豆 12、攪拌棒 80、杯蓋 6、糖包 30、紙杯 40、茶包 28。」

```
SELECT item, reason FROM remove_demo ORDER BY item, reason;
```

淑芬說：「再看要移除的清單。」

```
 item |  reason  
------+----------
 杯蓋 | 停售
 糖包 | 停售
 糖包 | 重複列出
 茶葉 | 停售
(4 rows)
```

阿哲說：「四筆。杯蓋停售，糖包停售，糖包重複列出，茶葉停售。茶葉不在庫存裡。」

```
SELECT s.item, s.qty, s.supplier, r.reason
FROM stock_demo s JOIN remove_demo r ON s.item = r.item
ORDER BY s.item, r.reason;
```

老周說：「刪之前，先用 JOIN 看看庫存和清單對得上的列。」

```
 item | qty | supplier |  reason  
------+-----+----------+----------
 杯蓋 |   6 | 港口杯行 | 停售
 糖包 |  30 | 青山紙品 | 停售
 糖包 |  30 | 青山紙品 | 重複列出
(3 rows)
```

淑芬說：「對上三列。杯蓋 6 港口杯行，原因停售。糖包 30 青山紙品出現兩次，一次原因停售，一次原因重複列出。茶葉沒有出現，因為庫存裡沒有茶葉。」

```
DELETE FROM stock_demo s
USING remove_demo r
WHERE s.item = r.item
RETURNING s.item, s.qty, s.supplier, r.reason;
```

阿哲說：「現在刪除。DELETE FROM stock_demo s，後面 USING remove_demo r，WHERE 寫 s.item = r.item，再加上 RETURNING，看刪掉的列和對到的原因。」

```
 item | qty | supplier | reason 
------+-----+----------+--------
 糖包 |  30 | 青山紙品 | 停售
 杯蓋 |   6 | 港口杯行 | 停售
(2 rows)

DELETE 2
```

老周說：「RETURNING 列出兩列。糖包 30 青山紙品，原因停售。杯蓋 6 港口杯行，原因停售。回覆 DELETE 2。」

```
SELECT item, qty, supplier FROM stock_demo ORDER BY item;
```

淑芬說：「糖包在清單裡有兩筆，為什麼只刪一次。」

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(4 rows)
```

阿哲說：「庫存裡剩下四筆，咖啡豆 12、攪拌棒 80、紙杯 40、茶包 28。糖包和杯蓋都不在了。糖包在清單裡雖然對到兩筆，庫存裡的糖包只有一列，所以只刪一次，RETURNING 也只列出一列糖包。」

```
SELECT item, reason FROM remove_demo ORDER BY item, reason;
```

老周說：「清單本身有沒有被刪到。」

```
 item |  reason  
------+----------
 杯蓋 | 停售
 糖包 | 停售
 糖包 | 重複列出
 茶葉 | 停售
(4 rows)
```

淑芬說：「清單還是四筆，杯蓋停售、糖包停售、糖包重複列出、茶葉停售。DELETE USING 只刪 DELETE FROM 指定的那張表，USING 裡的表不會被刪。」

```
DELETE FROM stock_demo s
USING remove_demo r
WHERE s.item = r.item
RETURNING s.item;
```

阿哲說：「同一句再執行一次，看已經刪過之後會怎樣。」

```
 item 
------
(0 rows)

DELETE 0
```

老周說：「RETURNING 沒有列出任何列，回覆 DELETE 0。清單上的品項已經不在庫存裡，所以沒有再刪。」

```
SELECT item, qty, supplier FROM stock_demo ORDER BY item;
```

淑芬說：「再看一次庫存。」

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(4 rows)
```

阿哲說：「庫存仍是四筆，咖啡豆 12、攪拌棒 80、紙杯 40、茶包 28。」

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
       to_regclass('public.remove_demo') IS NULL AS remove_removed;
```

阿哲說：「確認兩張示範資料表。to_regclass 找不到名稱時會回傳空值。」

```
 stock_removed | remove_removed 
---------------+----------------
 t             | t
(1 row)
```

老周說：「stock_removed 和 remove_removed 都是 t，兩張示範資料表都不在了。」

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

淑芬說：「DELETE USING 依照另一張表刪除 DELETE FROM 指定的資料表。先用 JOIN 預覽，可以看到清單裡重複的糖包會對到兩列。真正刪除時，庫存裡的糖包只有一列，所以只刪一次。」

阿哲說：「RETURNING 把刪掉的糖包和杯蓋拿回來。清單 remove_demo 沒有被刪。同一句再執行一次，回覆 DELETE 0。撤回交易後，兩張示範資料表都不在了，purchase 和 vendor 沒有改變。」

老周說：「以後要依照清單刪資料，我可以先 JOIN 預覽，刪除時用 RETURNING 核對刪掉的列。」

下面是實際在終端機跑過的畫面。

![第一百二十五篇終端機畫面：用 DELETE USING 依另一張表刪除資料](/images/posts/pg-109-delete-using/terminal.png)
