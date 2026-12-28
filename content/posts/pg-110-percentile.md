---
title: "用 percentile_cont 和 mode 計算中位數和眾數"
date: 2026-12-29T06:15:01+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "percentile_cont", "mode"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 DELETE USING 依另一張表刪除資料，這一篇用 ordered-set aggregate 計算中位數、百分位數和眾數。在交易裡建立示範資料表 qty_stat_demo，放入兩家供應商的六筆數量，照數量排是 12、20、20、30、40、80。先把平均和兩種中位數放在一起，percentile_cont 得到 25，percentile_disc 得到 20。再看 0.25 和 0.75 的位置，並用陣列一次算出三個百分位數。mode 得到出現最多的 20。最後依供應商分組，各算平均、中位數和眾數。撤回交易後，示範資料表不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用 DELETE USING 依另一張表刪除資料](/posts/pg-109-delete-using/)

# 用 percentile_cont 和 mode 計算中位數和眾數

淑芬說：「平均數量容易被特別大的一筆拉高。我想看排在中間的數量，也想看哪一個數量出現最多。」

阿哲說：「排在中間的數量叫中位數，出現最多的數量叫眾數。PostgreSQL 用 percentile_cont 和 percentile_disc 計算百分位數，中位數就是 0.5 的位置。眾數用 mode。這幾個都要在 WITHIN GROUP 裡寫出排序。」

老周說：「這兩種百分位數算出來會一樣嗎。如果依供應商分開算，也可以嗎。」

阿哲說：「不一定一樣。等一下看實際結果。分組也可以，加上 GROUP BY 就好。今天建立一張示範資料表，放在交易裡，最後撤回。」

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
CREATE TABLE qty_stat_demo (supplier text, item text, qty integer);
```

老周說：「建立示範資料表 qty_stat_demo，supplier 記供應商，item 記品名，qty 記數量。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO qty_stat_demo VALUES ('山嵐茶行','咖啡豆',12),('山嵐茶行','茶包',20),('山嵐茶行','紅茶',20),
       ('青山紙品','糖包',30),('青山紙品','紙杯',40),('青山紙品','攪拌棒',80);
```

阿哲說：「放入六筆。山嵐茶行咖啡豆 12、茶包 20、紅茶 20。青山紙品糖包 30、紙杯 40、攪拌棒 80。」

```
INSERT 0 6
```

老周說：「回覆 INSERT 0 6，寫入了六筆。」

```
SELECT supplier, item, qty FROM qty_stat_demo ORDER BY qty, item;
```

淑芬說：「先把六筆照數量排出來。」

```
 supplier |  item  | qty 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |  12
 山嵐茶行 | 紅茶   |  20
 山嵐茶行 | 茶包   |  20
 青山紙品 | 糖包   |  30
 青山紙品 | 紙杯   |  40
 青山紙品 | 攪拌棒 |  80
(6 rows)
```

阿哲說：「照數量排是 12、20、20、30、40、80。20 出現兩次，其他數量各出現一次。」

```
SELECT avg(qty) AS avg_qty,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY qty) AS median_cont,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY qty) AS median_disc
FROM qty_stat_demo;
```

老周說：「把平均和兩種中位數放在一起算。」

```
       avg_qty       | median_cont | median_disc 
---------------------+-------------+-------------
 33.6666666666666667 |          25 |          20
(1 row)
```

淑芬說：「平均是 33.6666666666666667。median_cont 是 25，median_disc 是 20。兩種中位數不一樣。」

阿哲說：「六筆的中間是第三筆和第四筆，也就是 20 和 30。percentile_cont 會在兩個值之間計算，所以是 25。percentile_disc 回傳資料裡實際有的值，這次是 20。平均比兩個中位數都大，是被攪拌棒 80 拉高的。」

```
SELECT percentile_cont(0.25) WITHIN GROUP (ORDER BY qty) AS p25_cont,
       percentile_disc(0.25) WITHIN GROUP (ORDER BY qty) AS p25_disc,
       percentile_cont(0.75) WITHIN GROUP (ORDER BY qty) AS p75_cont,
       percentile_disc(0.75) WITHIN GROUP (ORDER BY qty) AS p75_disc
FROM qty_stat_demo;
```

老周說：「0.25 和 0.75 的位置呢。」

```
 p25_cont | p25_disc | p75_cont | p75_disc 
----------+----------+----------+----------
       20 |       20 |     37.5 |       40
(1 row)
```

淑芬說：「p25_cont 和 p25_disc 都是 20。p75_cont 是 37.5，p75_disc 是 40。」

阿哲說：「位置剛好落在資料裡的值時，兩種寫法相同，0.25 就是這樣。位置落在兩個值之間時，percentile_cont 會算出中間的值，percentile_disc 回傳資料裡的值，0.75 就是這樣。」

```
SELECT percentile_cont(ARRAY[0.25, 0.5, 0.75]) WITHIN GROUP (ORDER BY qty) AS quartiles
FROM qty_stat_demo;
```

老周說：「可以一次算出好幾個百分位數嗎。」

```
  quartiles   
--------------
 {20,25,37.5}
(1 row)
```

淑芬說：「可以。percentile_cont 的參數寫成陣列 ARRAY[0.25, 0.5, 0.75]，quartiles 是 {20,25,37.5}，和剛才分開算的 20、25、37.5 一樣。」

```
SELECT mode() WITHIN GROUP (ORDER BY qty) AS mode_qty FROM qty_stat_demo;
```

阿哲說：「接著看眾數。」

```
 mode_qty 
----------
       20
(1 row)
```

老周說：「mode_qty 是 20。六筆裡只有 20 出現兩次，其他數量都只出現一次。」

```
SELECT supplier, count(*) AS n, avg(qty) AS avg_qty,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY qty) AS median_cont,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY qty) AS median_disc,
       mode() WITHIN GROUP (ORDER BY qty) AS mode_qty
FROM qty_stat_demo
GROUP BY supplier
ORDER BY supplier;
```

淑芬說：「依供應商分開算呢。」

```
 supplier | n |       avg_qty       | median_cont | median_disc | mode_qty 
----------+---+---------------------+-------------+-------------+----------
 山嵐茶行 | 3 | 17.3333333333333333 |          20 |          20 |       20
 青山紙品 | 3 | 50.0000000000000000 |          40 |          40 |       30
(2 rows)
```

阿哲說：「兩家各三筆。山嵐茶行平均 17.3333333333333333，兩種中位數都是 20，眾數也是 20。青山紙品平均 50，兩種中位數都是 40，眾數是 30。」

老周說：「青山紙品的眾數是 30，可是三個數量都只出現一次。」

```
ROLLBACK;
```

淑芬說：「青山紙品的數量是 30、40、80，每個都只出現一次，出現次數相同。這時 mode 回傳照 ORDER BY qty 排在前面的 30。山嵐茶行是 12、20、20，20 出現比較多，所以眾數是 20。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.qty_stat_demo') IS NULL AS demo_removed;
```

老周說：「確認一下示範資料表。to_regclass 找不到這個名稱時會回傳空值。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「demo_removed 是 t，示範資料表已經不在了。」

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

阿哲說：「percentile_cont 在位置落在兩個值之間時，會算出中間的值。percentile_disc 回傳資料裡實際有的值。六筆的中位數，前者是 25，後者是 20。mode 回傳出現最多的值，出現次數相同時，回傳排序後的第一個。」

老周說：「依供應商分組後，山嵐茶行的中位數和眾數都是 20。青山紙品的中位數是 40，眾數是 30。撤回交易後，qty_stat_demo 不在了，purchase 和 vendor 沒有改變。」

淑芬說：「以後平均被特別大的數量拉高時，我可以一起看中位數和眾數。」

下面是實際在終端機跑過的畫面。

![第一百二十六篇終端機畫面：用 percentile_cont 和 mode 計算中位數和眾數](/images/posts/pg-110-percentile/terminal.png)
