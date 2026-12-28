---
title: "把另一句查詢的結果拿來當條件"
date: 2026-12-28T21:09:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "子查詢"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想找出數量比平均高的品項。阿哲在條件裡放另一句查詢，用平均、一串供應商名字和最大數量來挑出資料。"
---

上一篇：[把常看的查詢存成檢視](/posts/pg-10-view/)

淑芬看著本週進貨。

「我想知道哪些品項的數量，比這一批的平均還高。」她說。「可是平均要先算出來，我不知道該把哪個數字寫進條件裡。」

老周說：「平均不是固定的數字。進貨改了，平均也會跟著變。如果先抄下來再寫進條件，下次就要再抄一次。」

阿哲說：「可以在條件裡再放一句查詢。括號裡的那一句叫子查詢，外面這一句拿它算出來的結果當條件。」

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
SELECT avg(qty) FROM purchase;
```

```
         avg         
---------------------
 38.0000000000000000
(1 row)
```

阿哲說：「`avg(qty)` 算出五筆數量的平均。這裡直接顯示的小數很長。」

```
SELECT round(avg(qty), 2) AS avg_qty FROM purchase;
```

```
 avg_qty 
---------
   38.00
(1 row)
```

老周說：「`round` 把平均留到小數兩位，就是 38.00。先看清楚平均是多少，再拿它來比。」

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

淑芬說：「括號裡的 `SELECT avg(qty) FROM purchase` 先算出平均，外面的 `qty >` 再跟它比。比 38 高的是攪拌棒 80 和紙杯 40。」

```
SELECT name FROM vendor WHERE city = '台北';
```

```
   name   
----------
 青山紙品
(1 row)
```

阿哲說：「另一種情況是，子查詢回來的不是一個數字，而是一串名字。在台北的供應商，現在只有青山紙品。」

```
SELECT item, qty, supplier FROM purchase WHERE supplier IN (SELECT name FROM vendor WHERE city = '台北') ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

淑芬說：「`IN` 看供應商在不在括號裡那串名字之中。台北的青山紙品有三筆，攪拌棒、糖包、紙杯。」

```
SELECT name, city FROM vendor WHERE name NOT IN (SELECT supplier FROM purchase) ORDER BY name;
```

```
   name   | city 
----------+------
 港口杯行 | 基隆
(1 row)
```

老周說：「反過來問，哪些供應商還沒有進貨。`NOT IN` 把出現在進貨表裡的供應商排除，剩下港口杯行，城市是基隆。」

```
SELECT name, city FROM vendor WHERE NOT EXISTS (SELECT 1 FROM purchase WHERE purchase.supplier = vendor.name) ORDER BY name;
```

```
   name   | city 
----------+------
 港口杯行 | 基隆
(1 row)
```

阿哲說：「`NOT EXISTS` 是另一種寫法。外面每看一家供應商，括號裡就去進貨表找有沒有它的紀錄，找不到的才留下。結果一樣是港口杯行。」

```
SELECT max(qty) FROM purchase;
```

```
 max 
-----
  80
(1 row)
```

```
SELECT item, qty, supplier FROM purchase WHERE qty >= (SELECT max(qty) FROM purchase);
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
(1 row)
```

淑芬說：「最大的數量是 80。條件寫 `qty >=` 括號裡的最大值，找到的就是數量最大的那一筆，攪拌棒 80。」

```
SELECT name, city, purchase_count FROM vendor_purchase_count WHERE purchase_count = (SELECT min(purchase_count) FROM vendor_purchase_count);
```

```
   name   | city | purchase_count 
----------+------+----------------
 港口杯行 | 基隆 |              0
(1 row)
```

老周說：「子查詢也可以查檢視。`vendor_purchase_count` 裡最少的筆數是 0，外面再找出筆數等於這個最小值的供應商，還是港口杯行。」

```
SELECT item, qty, city FROM purchase_with_city WHERE qty > (SELECT avg(qty) FROM purchase_with_city) ORDER BY item;
```

```
  item  | qty | city 
--------+-----+------
 攪拌棒 |  80 | 台北
 紙杯   |  40 | 台北
(2 rows)
```

阿哲說：「換成檢視 `purchase_with_city` 也一樣。平均從檢視算，比平均高的仍是攪拌棒和紙杯，城市台北也一起列出來。」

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

淑芬把這幾句寫在一起。「子查詢是放在括號裡的另一句查詢。回來一個數字時，可以用 `>` 或 `>=` 來比。回來一串名字時，可以用 `IN` 或 `NOT IN`。`NOT EXISTS` 則是看括號裡找不找得到對應的紀錄。檢視也可以放進子查詢裡。」

老周說：「這幾句都只是查，沒有改資料。進貨仍然是五筆，兩個檢視也都還在。」

下面是實際在終端機跑過的畫面。

![第二十七篇終端機畫面：把另一句查詢的結果拿來當條件](/images/posts/pg-11-subquery/terminal.png)
