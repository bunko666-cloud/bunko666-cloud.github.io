---
title: "把供應商另放一張表，再對起來"
date: 2026-12-28T16:18:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JOIN"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想知道供應商在哪個城市。阿哲另外建一張供應商表，用 JOIN 把進貨和城市對起來，再用 LEFT JOIN 留下還沒有進貨的港口杯行。"
---

上一篇：[加上供應商，再分組來看](/posts/pg-05-group-by/)

淑芬想知道每一家供應商在哪個城市。

「供應商的名字已經寫在進貨表裡了。」她說。「可是城市如果也寫在每一筆進貨後面，同一家就會重複寫好幾次。」

老周說：「青山紙品有三筆，城市就會重複三次。」

阿哲說：「可以把供應商另外放一張表。進貨表留著名字，城市放在供應商那張表。要用的時候，再把兩張表對起來。」

```
psql -d island_light
```

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
(1 row)
```

```
CREATE TABLE vendor (name text, city text);
```

```
CREATE TABLE
```

```
INSERT INTO vendor (name, city) VALUES ('青山紙品', '台北'), ('山嵐茶行', '台中'), ('港口杯行', '基隆');
```

```
INSERT 0 3
```

```
SELECT * FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「港口杯行也放進去了。這一家目前還沒有進貨。」

```
SELECT purchase.item, purchase.qty, purchase.supplier, vendor.city FROM purchase JOIN vendor ON purchase.supplier = vendor.name ORDER BY vendor.city, purchase.item;
```

```
  item  | qty | supplier | city 
--------+-----+----------+------
 咖啡豆 |  12 | 山嵐茶行 | 台中
 茶包   |  28 | 山嵐茶行 | 台中
 攪拌棒 |  80 | 青山紙品 | 台北
 糖包   |  30 | 青山紙品 | 台北
 紙杯   |  40 | 青山紙品 | 台北
(5 rows)
```

阿哲說：「`JOIN` 是把兩張表對起來。`ON purchase.supplier = vendor.name` 是對的條件：進貨表裡的供應商名字，要等於供應商表裡的名字。對上了，城市就出現在同一列。」

老周說：「這裡只有五筆。港口杯行沒有出現，因為它還沒有對上任何一筆進貨。」

「那我想把還沒有進貨的供應商也看到。」淑芬說。

```
SELECT vendor.name, vendor.city, purchase.item, purchase.qty FROM vendor LEFT JOIN purchase ON purchase.supplier = vendor.name ORDER BY vendor.name, purchase.item;
```

```
   name   | city |  item  | qty 
----------+------+--------+-----
 山嵐茶行 | 台中 | 咖啡豆 |  12
 山嵐茶行 | 台中 | 茶包   |  28
 港口杯行 | 基隆 |        |    
 青山紙品 | 台北 | 攪拌棒 |  80
 青山紙品 | 台北 | 糖包   |  30
 青山紙品 | 台北 | 紙杯   |  40
(6 rows)
```

阿哲說：「`LEFT JOIN` 會把左邊那張表的資料都留下。這裡左邊是 `vendor`，所以港口杯行還在。它沒有對上的進貨，品名和數量就是空的。」

```
SELECT vendor.name, count(purchase.item) AS 筆數 FROM vendor LEFT JOIN purchase ON purchase.supplier = vendor.name GROUP BY vendor.name ORDER BY vendor.name;
```

```
   name   | 筆數 
----------+------
 山嵐茶行 |    2
 港口杯行 |    0
 青山紙品 |    3
(3 rows)
```

老周說：「`count(purchase.item)` 不算空的品名。所以港口杯行是 0 筆，山嵐茶行是 2 筆，青山紙品是 3 筆。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

淑芬說：「現在有兩張表了。進貨還在 `purchase`，供應商和城市在 `vendor`。」

阿哲說：「`JOIN` 只留下兩邊都對得上的。`LEFT JOIN` 會把左邊沒有對上的也留下。城市只寫在供應商那張表，就不用在每一筆進貨後面重複寫。」

```
\q
```

淑芬把這幾句寫在一起。「另外一張表用 `CREATE TABLE`。兩張表對起來用 `JOIN`，條件寫在 `ON`。要留下左邊沒有對上的，用 `LEFT JOIN`。再搭配 `GROUP BY`，沒有進貨的供應商也可以算出 0 筆。」

下面是實際在終端機跑過的畫面。

![第二十二篇終端機畫面：把供應商另放一張表，再對起來](/images/posts/pg-06-join/terminal.png)
