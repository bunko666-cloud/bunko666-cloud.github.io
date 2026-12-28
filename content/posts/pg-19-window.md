---
title: "在每一列旁邊寫出名次和分組累計"
date: 2026-12-28T22:43:58+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "視窗函數", "row_number"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想在每一筆進貨旁邊寫出名次和供應商合計，又不想把品名併掉。阿哲用 row_number、rank 和 dense_rank 排名次，用 PARTITION BY 寫出分組累計，再用 ORDER BY 一列一列往下加，最後用空的 OVER 把平均 38 寫在每一列旁邊。"
---

上一篇：[把文字接起來，再看長度和擷取](/posts/pg-18-string/)

# 在每一列旁邊寫出名次和分組累計

淑芬把這週的進貨單放在桌上，旁邊寫了幾個想看的數字。

「我想知道哪一筆數量最多，排出名次。也想在每一筆旁邊看到這家供應商一共進了多少。」她說。「可是我不想把每一筆併成一行，品名還是要一筆一筆留著。」

老周說：「分組加總會把同一家的幾筆合成一列。要保留每一筆，又要在旁邊寫上合計，就要換一種算法。」

阿哲說：「這種算法叫視窗函數。它在每一列旁邊開一個小窗，看同一組或排好順序的其他列，算出名次或累計，再寫回這一列。原來的列不會被併掉。我們先進到 `island_light` 看看。」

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

淑芬說：「還是五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

阿哲說：「先看第二十一篇用過的 `GROUP BY`，對照一下它會把列變成什麼樣子。」

```
SELECT supplier, count(*) AS 筆數, sum(qty) AS 數量 FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier | 筆數 | 數量 
----------+------+------
 山嵐茶行 |    2 |   40
 青山紙品 |    3 |  150
(2 rows)
```

老周說：「`GROUP BY supplier` 把五筆併成兩列。山嵐茶行 2 筆，數量合計 40。青山紙品 3 筆，數量合計 150。合計是對的，可是品名不見了。」

阿哲說：「視窗函數要保留這五筆。先排名次，用 `row_number()`，後面的 `OVER` 說明這個名次是怎麼排的。」

```
SELECT item, qty, supplier, row_number() OVER (ORDER BY qty DESC) AS rn FROM purchase;
```

```
  item  | qty | supplier | rn 
--------+-----+----------+----
 攪拌棒 |  80 | 青山紙品 |  1
 紙杯   |  40 | 青山紙品 |  2
 糖包   |  30 | 青山紙品 |  3
 茶包   |  28 | 山嵐茶行 |  4
 咖啡豆 |  12 | 山嵐茶行 |  5
(5 rows)
```

淑芬說：「五筆都還在，每一筆旁邊多了一個 `rn`。攪拌棒 80 是第 1，紙杯 40 是第 2，糖包 30 是第 3，茶包 28 是第 4，咖啡豆 12 是第 5。」

阿哲說：「`OVER (ORDER BY qty DESC)` 是先把數量由大排到小，再依這個順序給號碼。`row_number()` 從 1 開始，一列一個號碼。這句最後沒有寫 `ORDER BY`，結果仍然照數量由大到小排出來，是因為視窗裡的順序剛好把列排成這樣。要固定顯示的順序，最好在查詢最後自己寫 `ORDER BY`。」

老周說：「名次還有 `rank()` 和 `dense_rank()`。數量都不一樣的時候，它們和 `row_number()` 有沒有差別。」

```
SELECT item, qty, supplier, row_number() OVER (ORDER BY qty DESC) AS rn, rank() OVER (ORDER BY qty DESC) AS rk, dense_rank() OVER (ORDER BY qty DESC) AS drk FROM purchase ORDER BY rn;
```

```
  item  | qty | supplier | rn | rk | drk 
--------+-----+----------+----+----+-----
 攪拌棒 |  80 | 青山紙品 |  1 |  1 |   1
 紙杯   |  40 | 青山紙品 |  2 |  2 |   2
 糖包   |  30 | 青山紙品 |  3 |  3 |   3
 茶包   |  28 | 山嵐茶行 |  4 |  4 |   4
 咖啡豆 |  12 | 山嵐茶行 |  5 |  5 |   5
(5 rows)
```

阿哲說：「這五筆的數量是 80、40、30、28、12，沒有兩筆相同。所以 `rn`、`rk` 和 `drk` 都是 1 到 5，三欄一樣。我們沒有改資料去做出同分，差別要從資料裡本來就有的重複來看。」

淑芬說：「供應商就有重複。山嵐茶行兩筆，青山紙品三筆。照供應商排名次，就會看到同分了。」

```
SELECT item, qty, supplier, row_number() OVER (ORDER BY supplier, item) AS rn, rank() OVER (ORDER BY supplier) AS rk, dense_rank() OVER (ORDER BY supplier) AS drk FROM purchase ORDER BY supplier, item;
```

```
  item  | qty | supplier | rn | rk | drk 
--------+-----+----------+----+----+-----
 咖啡豆 |  12 | 山嵐茶行 |  1 |  1 |   1
 茶包   |  28 | 山嵐茶行 |  2 |  1 |   1
 攪拌棒 |  80 | 青山紙品 |  3 |  3 |   2
 糖包   |  30 | 青山紙品 |  4 |  3 |   2
 紙杯   |  40 | 青山紙品 |  5 |  3 |   2
(5 rows)
```

老周說：「`row_number()` 還是 1 到 5，同一家也各給不同號碼。`rank()` 遇到同分就給同一個名次：山嵐茶行兩筆都是 1，青山紙品三筆都是 3。青山紙品不是 2，因為前面已經有兩列排在它前面，下一個名次就跳到 3。」

阿哲說：「`dense_rank()` 也讓同分同名次，可是不會跳號。山嵐茶行是 1，青山紙品是 2。`row_number()` 的 `OVER` 裡多寫了 `item`，是讓同一家裡面再照品名排，號碼才有固定的先後。`rank()` 和 `dense_rank()` 只照供應商排，所以同一家的名次相同。」

淑芬說：「名次看懂了。接下來我想在每一筆旁邊看到這家供應商的合計。」

```
SELECT item, qty, supplier, sum(qty) OVER (PARTITION BY supplier) AS supplier_total FROM purchase ORDER BY supplier, item;
```

```
  item  | qty | supplier | supplier_total 
--------+-----+----------+----------------
 咖啡豆 |  12 | 山嵐茶行 |             40
 茶包   |  28 | 山嵐茶行 |             40
 攪拌棒 |  80 | 青山紙品 |            150
 糖包   |  30 | 青山紙品 |            150
 紙杯   |  40 | 青山紙品 |            150
(5 rows)
```

老周說：「五筆都在。咖啡豆和茶包旁邊的 `supplier_total` 都是 40，攪拌棒、糖包和紙杯旁邊都是 150。這和剛才 `GROUP BY` 的合計一樣，只是沒有把品名併掉。」

阿哲說：「`PARTITION BY supplier` 是把同一個供應商的列看成一組，在這一組裡加總，再把合計寫回這一列。`OVER` 裡沒有 `ORDER BY`，所以這一組裡每一列看到的是整組的合計。」

淑芬說：「如果不是看整組，而是一筆一筆往下加，每一列寫到目前為止的累計，可以嗎。」

```
SELECT item, qty, sum(qty) OVER (ORDER BY qty) AS running_qty FROM purchase ORDER BY qty;
```

```
  item  | qty | running_qty 
--------+-----+-------------
 咖啡豆 |  12 |          12
 茶包   |  28 |          40
 糖包   |  30 |          70
 紙杯   |  40 |         110
 攪拌棒 |  80 |         190
(5 rows)
```

阿哲說：「可以。`sum(qty) OVER (ORDER BY qty)` 照數量由小到大往下加。咖啡豆 12，累計 12。加上茶包 28，累計 40。加上糖包 30，累計 70。加上紙杯 40，累計 110。加上攪拌棒 80，累計 190。最後一列的 190 就是五筆數量的總和。」

老周說：「累計要照哪一個順序，結果會不一樣。如果改成品名的順序呢。」

```
SELECT item, qty, sum(qty) OVER (ORDER BY item) AS running_item FROM purchase ORDER BY item;
```

```
  item  | qty | running_item 
--------+-----+--------------
 咖啡豆 |  12 |           12
 攪拌棒 |  80 |           92
 糖包   |  30 |          122
 紙杯   |  40 |          162
 茶包   |  28 |          190
(5 rows)
```

淑芬說：「這次是照品名排。咖啡豆 12，累計 12。攪拌棒 80，累計 92。糖包 30，累計 122。紙杯 40，累計 162。茶包 28，累計 190。」

阿哲說：「中間的累計和剛才不同，因為加的順序不同。最後都是 190，因為五筆都加完了。所以看累計時，要先說清楚是照什麼順序加的。」

老周說：「還有一個平均。五筆的平均數量是 38，能不能也寫在每一列旁邊。」

```
SELECT item, qty, supplier, avg(qty) OVER () AS avg_all FROM purchase ORDER BY item;
```

```
  item  | qty | supplier |       avg_all       
--------+-----+----------+---------------------
 咖啡豆 |  12 | 山嵐茶行 | 38.0000000000000000
 攪拌棒 |  80 | 青山紙品 | 38.0000000000000000
 糖包   |  30 | 青山紙品 | 38.0000000000000000
 紙杯   |  40 | 青山紙品 | 38.0000000000000000
 茶包   |  28 | 山嵐茶行 | 38.0000000000000000
(5 rows)
```

阿哲說：「`OVER ()` 裡面是空的，表示不分組，也不另外排序，五筆一起算。每一列旁邊的 `avg_all` 都是 38，和已知的平均一樣。這樣每一筆都可以直接和全部的平均放在一起看。」

淑芬說：「看完了，資料有沒有被改到。」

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

老周說：「看完之後，進貨仍然是五筆，茶包仍然是 28。三個索引和兩個檢視也都還在。」

淑芬把這幾句寫在一起。「`GROUP BY` 會把同一組併成一列，視窗函數保留每一列。`row_number()` 一列一個號碼。`rank()` 同分同名次，後面會跳號。`dense_rank()` 同分同名次，後面不跳號。`PARTITION BY` 在每一列旁邊寫上這一組的合計。`OVER` 裡寫了 `ORDER BY`，就可以一列一列往下累計，累計的順序要先說清楚。`OVER ()` 把全部的列一起算，例如平均。」

下面是實際在終端機跑過的畫面。

![第三十五篇終端機畫面：在每一列旁邊寫出名次和分組累計](/images/posts/pg-19-window/terminal.png)
