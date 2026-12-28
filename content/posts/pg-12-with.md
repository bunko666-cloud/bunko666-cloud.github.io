---
title: "先把查詢取個名字，再用 WITH 接著查"
date: 2026-12-28T22:10:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "WITH"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬覺得括號裡的子查詢不容易一眼看出先算哪一段。阿哲用 WITH 先把查詢取個名字，再拿這個名字接著查平均、台北供應商、城市和進貨筆數。"
---

上一篇：[把另一句查詢的結果拿來當條件](/posts/pg-11-subquery/)

# 先把查詢取個名字，再用 WITH 接著查

淑芬把上一篇的子查詢又看了一遍。

「括號裡那一句，每次都要讀到條件那裡才看得到。」她說。「如果同一句要用好幾次，或者括號越寫越長，我會有點看不清楚哪一段是先算的。」

老周說：「帳上有些中間結果，我們會先寫在旁邊，取一個名字，後面要用時就寫那個名字。查詢能不能也這樣做。」

阿哲說：「可以。`WITH` 就是先把一句查詢取個名字，後面的查詢再把這個名字當成一張表來用。上一篇的子查詢是同一個意思，只是這次先寫名字。」

```
psql -d island_light
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

阿哲說：「進貨還是這五筆。先從平均開始。」

```
WITH avg_qty AS (SELECT avg(qty) AS avg_qty FROM purchase) SELECT * FROM avg_qty;
```

```
       avg_qty       
---------------------
 38.0000000000000000
(1 row)
```

淑芬說：「`WITH avg_qty AS (...)` 把括號裡算平均的那一句取名為 `avg_qty`。後面的 `SELECT * FROM avg_qty` 就直接從這個名字查，看到的是平均本身。」

```
WITH avg_qty AS (SELECT avg(qty) AS avg_qty FROM purchase) SELECT round(avg_qty, 2) AS avg_qty FROM avg_qty;
```

```
 avg_qty 
---------
   38.00
(1 row)
```

老周說：「名字取好之後，後面可以對它再做處理。`round(avg_qty, 2)` 把平均留到小數兩位，就是 38.00。」

```
WITH avg_qty AS (SELECT avg(qty) AS avg_qty FROM purchase) SELECT purchase.item, purchase.qty, purchase.supplier FROM purchase, avg_qty WHERE purchase.qty > avg_qty.avg_qty ORDER BY purchase.item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
(2 rows)
```

阿哲說：「這一句把 `avg_qty` 和 `purchase` 放在一起，條件寫 `purchase.qty > avg_qty.avg_qty`。比平均高的是攪拌棒 80 和紙杯 40。」

```
SELECT item, qty, supplier FROM purchase WHERE qty > (SELECT avg(qty) FROM purchase) ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
(2 rows)
```

淑芬說：「這是上一篇的寫法，把算平均的子查詢放在括號裡。結果一樣是攪拌棒和紙杯。差別只在平均那一句是先取名字，還是寫在條件的括號裡。」

```
WITH taipei_vendor AS (SELECT name FROM vendor WHERE city = '台北') SELECT * FROM taipei_vendor;
```

```
   name   
----------
 青山紙品
(1 row)
```

老周說：「取名字的查詢不一定只回一個數字。`taipei_vendor` 是在台北的供應商，現在只有青山紙品。」

```
WITH taipei_vendor AS (SELECT name FROM vendor WHERE city = '台北') SELECT item, qty, supplier FROM purchase WHERE supplier IN (SELECT name FROM taipei_vendor) ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

阿哲說：「後面用 `supplier IN (SELECT name FROM taipei_vendor)`，從這個名字裡拿那串供應商。台北的青山紙品有三筆，攪拌棒、糖包、紙杯。」

```
island_light=> WITH city_purchase AS (
island_light(> SELECT purchase.item, purchase.qty, purchase.supplier, vendor.city
island_light(> FROM purchase JOIN vendor ON purchase.supplier = vendor.name)
island_light-> SELECT * FROM city_purchase ORDER BY item;
```

```
  item  | qty | supplier | city 
--------+-----+----------+------
 咖啡豆 |  12 | 山嵐茶行 | 台中
 攪拌棒 |  80 | 青山紙品 | 台北
 糖包   |  30 | 青山紙品 | 台北
 紙杯   |  40 | 青山紙品 | 台北
 茶包   |  28 | 山嵐茶行 | 台中
(5 rows)
```

淑芬說：「比較長的查詢可以分行寫。括號還沒關起來時，提示會變成 `island_light(>`，括號關了、句子還沒結束時是 `island_light->`。`city_purchase` 把進貨和供應商的城市對起來，五筆都帶著城市。」

```
island_light=> WITH city_purchase AS (
island_light(> SELECT purchase.item, purchase.qty, purchase.supplier, vendor.city
island_light(> FROM purchase JOIN vendor ON purchase.supplier = vendor.name)
island_light-> SELECT item, qty, supplier, city
island_light-> FROM city_purchase
island_light-> WHERE city = '台中'
island_light-> ORDER BY item;
```

```
  item  | qty | supplier | city 
--------+-----+----------+------
 咖啡豆 |  12 | 山嵐茶行 | 台中
 茶包   |  28 | 山嵐茶行 | 台中
(2 rows)
```

老周說：「名字取好之後，後面可以像查一張表一樣加條件。`WHERE city = '台中'` 留下咖啡豆 12 和茶包 28，供應商都是山嵐茶行。」

```
island_light=> WITH vendor_count AS (
island_light(> SELECT vendor.name, vendor.city, count(purchase.item) AS purchase_count
island_light(> FROM vendor LEFT JOIN purchase ON purchase.supplier = vendor.name
island_light(> GROUP BY vendor.name, vendor.city)
island_light-> SELECT name, city, purchase_count FROM vendor_count ORDER BY name;
```

```
   name   | city | purchase_count 
----------+------+----------------
 山嵐茶行 | 台中 |              2
 港口杯行 | 基隆 |              0
 青山紙品 | 台北 |              3
(3 rows)
```

阿哲說：「`WITH` 裡也可以放分組和 LEFT JOIN。`vendor_count` 算出每家供應商的進貨筆數，山嵐茶行 2，港口杯行 0，青山紙品 3。」

```
island_light=> WITH vendor_count AS (
island_light(> SELECT vendor.name, vendor.city, count(purchase.item) AS purchase_count
island_light(> FROM vendor LEFT JOIN purchase ON purchase.supplier = vendor.name
island_light(> GROUP BY vendor.name, vendor.city)
island_light-> SELECT name, city, purchase_count
island_light-> FROM vendor_count
island_light-> WHERE purchase_count = 0;
```

```
   name   | city | purchase_count 
----------+------+----------------
 港口杯行 | 基隆 |              0
(1 row)
```

淑芬說：「同一個名字，後面換一個條件就能問另一件事。筆數是 0 的只有港口杯行，城市是基隆。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
```

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

```
\q
```

淑芬把這幾句寫在一起。「`WITH` 先把一句查詢取個名字，後面的查詢把這個名字當成一張表來用。名字可以是一個平均，也可以是一串供應商、對好城市的進貨，或是分組後的筆數。它和上一篇的子查詢是同一個意思，只是先取名字，再接著查。」

老周說：「`WITH` 取的名字只在這一句裡有效，不會像檢視那樣留下來。這幾句都只是查，進貨仍然是五筆，茶包仍然是 28，兩個檢視也都還在。」

下面是實際在終端機跑過的畫面。

![第二十八篇終端機畫面：先把查詢取個名字，再用 WITH 接著查](/images/posts/pg-12-with/terminal.png)
