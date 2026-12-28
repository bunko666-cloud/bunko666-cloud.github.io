---
title: "把常看的查詢存成檢視"
date: 2026-12-28T20:14:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "檢視"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬不想每次重寫 JOIN。阿哲把查詢存成檢視，表裡的資料改了，檢視看出去的結果也跟著變。"
---

上一篇：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

淑芬又把進貨和供應商對在一起看。

「每次都要重寫 JOIN，城市才會出現在旁邊。」她說。「這一句如果能存起來，下次直接看就好。」

老周說：「存起來的如果只是查詢，表裡的資料改了，看出去的結果也要跟著變。」

阿哲說：「可以把查詢存成檢視。檢視本身不另外存一份資料，查的時候才去看原來的表。」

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

```
CREATE VIEW purchase_with_city AS SELECT purchase.item, purchase.qty, purchase.supplier, vendor.city FROM purchase JOIN vendor ON purchase.supplier = vendor.name;
```

```
CREATE VIEW
```

阿哲說：「`CREATE VIEW purchase_with_city` 把這一句 JOIN 存成名叫 `purchase_with_city` 的檢視。」

```
SELECT item, qty, supplier, city FROM purchase_with_city ORDER BY item;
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

淑芬說：「不用再寫 JOIN，直接查這個檢視，城市就在旁邊。山嵐茶行是台中，青山紙品是台北。」

```
\dv
```

```
               List of views
 Schema |        Name        | Type | Owner 
--------+--------------------+------+-------
 public | purchase_with_city | view | box
(1 row)
```

老周說：「`\dv` 列出檢視。現在看得到 `purchase_with_city`。」

```
CREATE VIEW vendor_purchase_count AS SELECT vendor.name, vendor.city, count(purchase.item) AS purchase_count FROM vendor LEFT JOIN purchase ON purchase.supplier = vendor.name GROUP BY vendor.name, vendor.city;
```

```
CREATE VIEW
```

```
SELECT name, city, purchase_count FROM vendor_purchase_count ORDER BY name;
```

```
   name   | city | purchase_count 
----------+------+----------------
 山嵐茶行 | 台中 |              2
 港口杯行 | 基隆 |              0
 青山紙品 | 台北 |              3
(3 rows)
```

淑芬說：「另一個檢視用 LEFT JOIN 來數。港口杯行還沒有進貨，所以是 0，名字還在。」

```
BEGIN;
```

```
BEGIN
```

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯蓋', 10, '港口杯行');
```

```
INSERT 0 1
```

```
SELECT item, qty, supplier, city FROM purchase_with_city ORDER BY item;
```

```
  item  | qty | supplier | city 
--------+-----+----------+------
 咖啡豆 |  12 | 山嵐茶行 | 台中
 攪拌棒 |  80 | 青山紙品 | 台北
 杯蓋   |  10 | 港口杯行 | 基隆
 糖包   |  30 | 青山紙品 | 台北
 紙杯   |  40 | 青山紙品 | 台北
 茶包   |  28 | 山嵐茶行 | 台中
(6 rows)
```

```
SELECT name, city, purchase_count FROM vendor_purchase_count ORDER BY name;
```

```
   name   | city | purchase_count 
----------+------+----------------
 山嵐茶行 | 台中 |              2
 港口杯行 | 基隆 |              1
 青山紙品 | 台北 |              3
(3 rows)
```

老周說：「交易裡補了一筆杯蓋。兩個檢視都跟著變了。杯蓋出現了，港口杯行的筆數從 0 變成 1。」

```
ROLLBACK;
```

```
ROLLBACK
```

```
SELECT count(*) FROM purchase_with_city;
```

```
 count 
-------
     5
(1 row)
```

```
SELECT name, city, purchase_count FROM vendor_purchase_count ORDER BY name;
```

```
   name   | city | purchase_count 
----------+------+----------------
 山嵐茶行 | 台中 |              2
 港口杯行 | 基隆 |              0
 青山紙品 | 台北 |              3
(3 rows)
```

阿哲說：「撤回之後，杯蓋不在了。檢視又回到五筆，港口杯行回到 0。」

```
CREATE OR REPLACE VIEW purchase_with_city AS SELECT purchase.item, purchase.qty, purchase.supplier, vendor.city FROM purchase JOIN vendor ON purchase.supplier = vendor.name WHERE purchase.qty >= 30;
```

```
CREATE VIEW
```

```
SELECT item, qty, supplier, city FROM purchase_with_city ORDER BY item;
```

```
  item  | qty | supplier | city 
--------+-----+----------+------
 攪拌棒 |  80 | 青山紙品 | 台北
 糖包   |  30 | 青山紙品 | 台北
 紙杯   |  40 | 青山紙品 | 台北
(3 rows)
```

淑芬說：「`CREATE OR REPLACE VIEW` 可以改掉同一個檢視的查詢。加上數量至少 30 之後，只剩攪拌棒、糖包、紙杯。」

```
CREATE OR REPLACE VIEW purchase_with_city AS SELECT purchase.item, purchase.qty, purchase.supplier, vendor.city FROM purchase JOIN vendor ON purchase.supplier = vendor.name;
```

```
CREATE VIEW
```

```
SELECT item, qty, supplier, city FROM purchase_with_city ORDER BY item;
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

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

老周說：「再換回原來的查詢，五筆又都看得到。進貨表本身仍然是五筆。」

```
\q
```

淑芬把這幾句寫在一起。「`CREATE VIEW` 把查詢存成檢視。查檢視時，看到的是原來的表現在的資料。`\dv` 列出檢視。`CREATE OR REPLACE VIEW` 改掉同一個檢視的查詢。」

下面是實際在終端機跑過的畫面。

![第二十六篇終端機畫面：把常看的查詢存成檢視](/images/posts/pg-10-view/terminal.png)
