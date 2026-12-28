---
title: "用 GROUPING SETS 指定要看的小計"
date: 2026-12-29T06:07:44+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "GROUPING SETS", "GROUP BY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用視窗的範圍計算累計和移動平均，這一篇接著第四十七篇的 ROLLUP 和 CUBE，用 GROUPING SETS 指定要看哪幾種小計。在交易裡建立示範資料表 monthly_qty_demo，放入兩個月、兩家供應商的六筆數量。先依月份和供應商分組，再用 GROUPING SETS 同時列出明細、月份小計和全部合計。接著只列出月份合計和供應商合計，不列明細，再列出供應商和品項的四種組合。最後用 GROUPING 分辨小計產生的空白，並用 CASE 寫上全部合計、月份合計和供應商合計。撤回交易後，示範資料表不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)

# 用 GROUPING SETS 指定要看的小計

淑芬說：「第四十七篇用 ROLLUP 看小計和合計，也看過 CUBE。如果我只要某幾種小計，不想把所有組合都算出來，可以嗎。」

阿哲說：「可以。第四十七篇[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)裡，ROLLUP 是一層一層往上加，CUBE 會算出所有組合。GROUPING SETS 是把要看的分組一組一組列出來，沒有列出來的組合就不會出現。」

老周說：「小計那幾列的欄位是空白，要怎麼分辨是哪一種小計。」

阿哲說：「可以用 GROUPING 分辨，再用 CASE 寫上文字。今天建立一張示範資料表，放在交易裡，最後撤回。」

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
CREATE TABLE monthly_qty_demo (month_no integer, supplier text, item text, qty integer);
```

老周說：「建立示範資料表 monthly_qty_demo，month_no 記月份，supplier 記供應商，item 記品名，qty 記數量。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO monthly_qty_demo VALUES (1,'山嵐茶行','咖啡豆',12),(1,'山嵐茶行','茶包',28),(1,'青山紙品','糖包',30),
       (2,'山嵐茶行','咖啡豆',10),(2,'青山紙品','紙杯',40),(2,'青山紙品','攪拌棒',80);
```

阿哲說：「放入六筆。第 1 個月山嵐茶行咖啡豆 12、山嵐茶行茶包 28、青山紙品糖包 30。第 2 個月山嵐茶行咖啡豆 10、青山紙品紙杯 40、青山紙品攪拌棒 80。」

```
INSERT 0 6
```

老周說：「回覆 INSERT 0 6，寫入了六筆。」

```
SELECT month_no, supplier, item, qty FROM monthly_qty_demo ORDER BY month_no, supplier, item;
```

淑芬說：「先把六筆照月份、供應商和品名排出來。」

```
 month_no | supplier |  item  | qty 
----------+----------+--------+-----
        1 | 山嵐茶行 | 咖啡豆 |  12
        1 | 山嵐茶行 | 茶包   |  28
        1 | 青山紙品 | 糖包   |  30
        2 | 山嵐茶行 | 咖啡豆 |  10
        2 | 青山紙品 | 攪拌棒 |  80
        2 | 青山紙品 | 紙杯   |  40
(6 rows)
```

阿哲說：「六筆都在。咖啡豆出現兩次，第 1 個月 12，第 2 個月 10。」

```
SELECT month_no, supplier, sum(qty) AS total_qty FROM monthly_qty_demo GROUP BY month_no, supplier ORDER BY month_no, supplier;
```

老周說：「先用一般的 GROUP BY，依月份和供應商分組加總。」

```
 month_no | supplier | total_qty 
----------+----------+-----------
        1 | 山嵐茶行 |        40
        1 | 青山紙品 |        30
        2 | 山嵐茶行 |        10
        2 | 青山紙品 |       120
(4 rows)
```

淑芬說：「結果有四列。第 1 個月山嵐茶行 40、青山紙品 30，第 2 個月山嵐茶行 10、青山紙品 120。這裡只有明細，沒有小計。」

```
SELECT month_no, supplier, sum(qty) AS total_qty
FROM monthly_qty_demo
GROUP BY GROUPING SETS ((month_no, supplier), (month_no), ())
ORDER BY month_no, supplier;
```

阿哲說：「現在改用 GROUPING SETS，列出三種分組：月份和供應商、只有月份，以及空的括號。」

```
 month_no | supplier | total_qty 
----------+----------+-----------
        1 | 山嵐茶行 |        40
        1 | 青山紙品 |        30
        1 |          |        70
        2 | 山嵐茶行 |        10
        2 | 青山紙品 |       120
        2 |          |       130
          |          |       200
(7 rows)
```

老周說：「結果有七列。其中四列和剛才一樣，是月份和供應商的明細。另外三列的供應商是空白，第 1 個月 70，第 2 個月 130，最後一列月份也是空白，是 200。」

淑芬說：「空的括號是什麼意思。」

```
SELECT month_no, supplier, sum(qty) AS total_qty
FROM monthly_qty_demo
GROUP BY GROUPING SETS ((month_no), (supplier))
ORDER BY month_no, supplier;
```

阿哲說：「空的括號表示不分組，把全部的列加在一起，所以最後一列 200 是全部合計。第 1 個月 70 是 40 加 30，第 2 個月 130 是 10 加 120。這三種分組和 ROLLUP (month_no, supplier) 算出來的一樣，只是這裡是自己列出來的。這一句只列出月份和供應商這兩種分組。」

```
 month_no | supplier | total_qty 
----------+----------+-----------
        1 |          |        70
        2 |          |       130
          | 山嵐茶行 |        50
          | 青山紙品 |       150
(4 rows)
```

老周說：「結果有四列，第 1 個月 70，第 2 個月 130，山嵐茶行 50，青山紙品 150。沒有明細，也沒有全部合計，因為這兩種都沒有列出來。」

淑芬說：「山嵐茶行 50 是怎麼來的。」

```
SELECT supplier, item, sum(qty) AS total_qty
FROM monthly_qty_demo
GROUP BY GROUPING SETS ((supplier, item), (supplier), (item), ())
ORDER BY supplier, item;
```

阿哲說：「山嵐茶行在第 1 個月 40，第 2 個月 10，合起來 50。青山紙品在第 1 個月 30，第 2 個月 120，合起來 150。這一句把明細、供應商、品項和全部合計四種組合都列出來。」

```
 supplier |  item  | total_qty 
----------+--------+-----------
 山嵐茶行 | 咖啡豆 |        22
 山嵐茶行 | 茶包   |        28
 山嵐茶行 |        |        50
 青山紙品 | 攪拌棒 |        80
 青山紙品 | 糖包   |        30
 青山紙品 | 紙杯   |        40
 青山紙品 |        |       150
          | 咖啡豆 |        22
          | 攪拌棒 |        80
          | 糖包   |        30
          | 紙杯   |        40
          | 茶包   |        28
          |        |       200
(13 rows)
```

老周說：「結果有十三列。山嵐茶行咖啡豆 22、茶包 28，小計 50。青山紙品攪拌棒 80、糖包 30、紙杯 40，小計 150。接著五列供應商是空白，是只依品項算的合計，咖啡豆 22、攪拌棒 80、糖包 30、紙杯 40、茶包 28。最後一列是全部合計 200。」

淑芬說：「咖啡豆 22 和原本的 12 不一樣。」

```
SELECT month_no, supplier, GROUPING(month_no) AS g_month, GROUPING(supplier) AS g_supplier, sum(qty) AS total_qty
FROM monthly_qty_demo
GROUP BY GROUPING SETS ((month_no), (supplier), ())
ORDER BY GROUPING(month_no), month_no, GROUPING(supplier), supplier;
```

阿哲說：「對，咖啡豆在兩個月各有一筆，12 加 10 是 22。這四種組合就是 CUBE (supplier, item) 會算出來的組合，這裡是一組一組寫出來的。這一句加上 GROUPING，看小計做出來的空白。」

```
 month_no | supplier | g_month | g_supplier | total_qty 
----------+----------+---------+------------+-----------
        1 |          |       0 |          1 |        70
        2 |          |       0 |          1 |       130
          | 山嵐茶行 |       1 |          0 |        50
          | 青山紙品 |       1 |          0 |       150
          |          |       1 |          1 |       200
(5 rows)
```

老周說：「結果多了 g_month 和 g_supplier 兩欄。第 1 個月和第 2 個月那兩列，g_month 是 0，g_supplier 是 1。山嵐茶行和青山紙品那兩列，g_month 是 1，g_supplier 是 0。最後一列兩個都是 1，合計 200。」

```
SELECT CASE WHEN GROUPING(month_no) = 1 AND GROUPING(supplier) = 1 THEN '全部合計'
            WHEN GROUPING(supplier) = 1 THEN '月份合計'
            ELSE '供應商合計' END AS kind,
       month_no, supplier, sum(qty) AS total_qty
FROM monthly_qty_demo
GROUP BY GROUPING SETS ((month_no), (supplier), ())
ORDER BY kind, month_no, supplier;
```

淑芬說：「這兩個數字可以拿來寫上文字嗎。」

```
    kind    | month_no | supplier | total_qty 
------------+----------+----------+-----------
 供應商合計 |          | 山嵐茶行 |        50
 供應商合計 |          | 青山紙品 |       150
 全部合計   |          |          |       200
 月份合計   |        1 |          |        70
 月份合計   |        2 |          |       130
(5 rows)
```

阿哲說：「GROUPING(month_no) 在這一列的月份空白是小計做出來的時候回傳 1，月份有值時回傳 0。GROUPING(supplier) 也是一樣。剛才那一句用 CASE 判斷：兩個 GROUPING 都是 1，寫全部合計。只有 GROUPING(supplier) 是 1，寫月份合計。其他寫供應商合計。結果裡供應商合計是山嵐茶行 50 和青山紙品 150，全部合計是 200，月份合計是第 1 個月 70 和第 2 個月 130。」

```
ROLLBACK;
```

老周說：「示範到這裡，把整個交易撤回。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.monthly_qty_demo') IS NULL AS demo_removed;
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

淑芬說：「GROUPING SETS 把要看的分組列出來。列了明細、月份和空的括號，就同時看到明細、月份小計和全部合計。只列月份和供應商，就不會出現明細。列出供應商和品項的四種組合，結果和 CUBE 一樣。」

阿哲說：「小計做出來的空白，可以用 GROUPING 分辨，再用 CASE 寫上全部合計、月份合計和供應商合計。撤回交易後，monthly_qty_demo 不在了，purchase 和 vendor 沒有改變。」

老周說：「以後只要某幾種小計，我可以先把那幾種分組列出來，再核對每一列是哪一種合計。」

下面是實際在終端機跑過的畫面。

![第一百二十四篇終端機畫面：用 GROUPING SETS 指定要看的小計](/images/posts/pg-108-grouping-sets/terminal.png)
