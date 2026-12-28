---
title: "找出還沒填的空值"
date: 2026-12-28T22:36:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "NULL", "COALESCE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "杯蓋的供應商還沒填。阿哲在交易裡放進一筆供應商是 NULL 的進貨，示範 supplier = NULL 找不到任何列，改用 IS NULL 和 IS NOT NULL，再用 COALESCE 在空的地方顯示說明，並比較 count(*) 和 count(supplier)，最後撤回這一筆。"
---

上一篇：[把兩句查詢的結果接在一起](/posts/pg-16-union/)

# 找出還沒填的空值

淑芬拿著一張新的進貨單走過來。

「杯蓋到了十個，可是單子上的供應商還沒填。」她說。「如果先把這一筆放進進貨表，之後要怎樣把它找出來。」

老周說：「帳上還沒填的格子，不能當成一個普通的名字來比。找空白的格子，要用另外的寫法。」

阿哲說：「在 PostgreSQL 裡，還沒有值的地方叫做 `NULL`。`NULL` 不等於任何東西，也不等於另一個 `NULL`。要找它，用 `IS NULL`。我們先進到 `island_light`，看看現在的資料。」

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
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「進貨是五筆，每一筆的供應商都有填。供應商有三家，城市也都有寫。」

阿哲說：「`supplier` 這一欄可以是空的。外鍵 `purchase_supplier_fkey` 要求填了的供應商必須在供應商表裡，但是沒有填的 `NULL` 可以放進去。我們先開一個交易，把杯蓋這一筆放進去，看完再撤回。」

```
BEGIN;
```

```
BEGIN
```

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯蓋', 10, NULL);
```

```
INSERT 0 1
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 杯蓋   |  10 | 
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

老周說：「現在是六筆。杯蓋排在攪拌棒和糖包中間，它的供應商那一格是空白的。psql 顯示 `NULL` 時，就是留白。」

「那我寫 `supplier = NULL`，應該就能找到它。」淑芬說。

```
SELECT item, qty, supplier FROM purchase WHERE supplier = NULL;
```

```
 item | qty | supplier 
------+-----+----------
(0 rows)
```

阿哲說：「結果是零列。`=` 拿來比較時，只要有一邊是 `NULL`，結果就不是成立，也不是不成立，而是不知道。`WHERE` 只留下成立的列，所以杯蓋沒有出現。這一句不會報錯，只是找不到。」

老周說：「所以要換成 `IS NULL`。」

```
SELECT item, qty, supplier FROM purchase WHERE supplier IS NULL;
```

```
 item | qty | supplier 
------+-----+----------
 杯蓋 |  10 | 
(1 row)
```

淑芬說：「這次找到了，就是杯蓋，數量 10，一列。」

```
SELECT item, qty, supplier FROM purchase WHERE supplier IS NOT NULL ORDER BY item;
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

阿哲說：「`IS NOT NULL` 留下已經填了供應商的列。結果是原來的五筆，杯蓋不在裡面。」

淑芬說：「列出來的時候，空白的格子不容易看出是還沒填，還是漏看了。能不能在那裡寫上幾個字。」

```
SELECT item, qty, supplier, COALESCE(supplier, '尚未填供應商') AS supplier_shown FROM purchase ORDER BY item;
```

```
  item  | qty | supplier | supplier_shown 
--------+-----+----------+----------------
 咖啡豆 |  12 | 山嵐茶行 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品 | 青山紙品
 杯蓋   |  10 |          | 尚未填供應商
 糖包   |  30 | 青山紙品 | 青山紙品
 紙杯   |  40 | 青山紙品 | 青山紙品
 茶包   |  28 | 山嵐茶行 | 山嵐茶行
(6 rows)
```

老周說：「`COALESCE` 從左到右看，拿出第一個不是 `NULL` 的值。杯蓋的 `supplier` 是 `NULL`，所以 `supplier_shown` 寫成尚未填供應商。其他五筆本來就有供應商，照原樣顯示。表裡的資料沒有被改掉，只是查詢結果換了顯示。」

阿哲說：「數筆數的時候，`NULL` 也有差別。」

```
SELECT count(*) AS all_rows, count(supplier) AS with_supplier FROM purchase;
```

```
 all_rows | with_supplier 
----------+---------------
        6 |             5
(1 row)
```

淑芬說：「`count(*)` 是 6，六筆都算進去。`count(supplier)` 是 5，只算 `supplier` 不是 `NULL` 的列，所以杯蓋沒有算進去。」

老周說：「之前存的檢視 `purchase_with_city`，是把進貨和供應商用 `JOIN` 對起來。供應商是空的那一筆，會不會出現在檢視裡。」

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

阿哲說：「檢視裡還是五筆，沒有杯蓋。這個檢視用的是一般的 `JOIN`，要兩邊的供應商名字對得上才留下。杯蓋的供應商是 `NULL`，對不上任何一家，所以不會出現。要看還沒填供應商的進貨，要直接查進貨表，並用 `IS NULL`。」

淑芬說：「看完了，把剛才放進去的杯蓋撤回。」

```
ROLLBACK;
```

```
ROLLBACK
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
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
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

老周說：「撤回之後，進貨回到五筆，茶包仍然是 28，杯蓋不在了。三個索引和兩個檢視也都還在。」

淑芬把這幾句寫在一起。「`NULL` 表示還沒有值。找它不能用 `= NULL`，要用 `IS NULL`，已經有值的用 `IS NOT NULL`。`COALESCE` 可以在空的地方換上一個說明。`count(*)` 會算進空值的列，`count(供應商)` 不會。」

下面是實際在終端機跑過的畫面。

![第三十三篇終端機畫面：找出還沒填的空值](/images/posts/pg-17-null/terminal.png)
