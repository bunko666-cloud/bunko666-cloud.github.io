---
title: "在同一句統計裡，分開算符合條件的筆數"
date: 2026-12-28T23:24:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "FILTER", "聚合函數"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想在同一張統計裡，同時看到全部進貨有幾筆，以及數量 30 以上的有幾筆。阿哲先看全部的筆數和數量合計，再在 count 和 sum 後面加上 FILTER，把符合條件的列分開算，接著把全部、30 以上、未滿 30 三個數字並排，再用 GROUP BY 看每個供應商，最後和寫在聚合函數裡的 CASE 比較。"
---

上一篇：[每個供應商只留數量最大的那一筆](/posts/pg-25-distinct-on/)

# 在同一句統計裡，分開算符合條件的筆數

淑芬拿著一張紙，問阿哲。

「我想知道進貨一共有幾筆，也想知道數量 30 以上的有幾筆。可以一次算出來嗎。」

阿哲說：「可以。在 count 或 sum 後面加上 FILTER，就能指定這個統計只算符合條件的列。同一句 SELECT 裡可以放好幾個統計，每個統計用自己的條件。」

老周說：「這樣總數和分類的數字可以放在同一列，對帳比較方便。」

阿哲說：「今天我們先看全部的進貨，再算全部的筆數和數量合計，然後用 FILTER 算 30 以上的，把全部、30 以上、未滿 30 並排，再用 GROUP BY 看每個供應商，最後和 CASE 的寫法比較。我們先進到 `island_light`。」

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

淑芬說：「五筆進貨，數量分別是 12、80、30、40、28。」

阿哲說：「先算全部的筆數和數量合計。」

```
SELECT count(*), sum(qty) FROM purchase;
```

```
 count | sum 
-------+-----
     5 | 190
(1 row)
```

老周說：「一共 5 筆，數量合計 190。」

阿哲說：「現在只算數量 30 以上的。在聚合函數後面寫 `FILTER (WHERE qty >= 30)`，這個統計就只看符合條件的列。」

```
SELECT count(*) FILTER (WHERE qty >= 30) AS big_count,
       sum(qty) FILTER (WHERE qty >= 30) AS big_qty
FROM purchase;
```

```
 big_count | big_qty 
-----------+---------
         3 |     150
(1 row)
```

淑芬說：「30 以上的有 3 筆，數量合計 150。」

阿哲說：「對，是攪拌棒 80、糖包 30、紙杯 40。糖包剛好是 30，`>=` 包含等於，所以也算進去。80 加 30 加 40 是 150。」

老周說：「把全部的筆數也放在旁邊吧。」

阿哲說：「好，同一句裡放三個 count。第一個不加 FILTER，算全部。第二個算 30 以上。第三個算未滿 30。」

```
SELECT count(*) AS total,
       count(*) FILTER (WHERE qty >= 30) AS big_count,
       count(*) FILTER (WHERE qty < 30) AS small_count
FROM purchase;
```

```
 total | big_count | small_count 
-------+-----------+-------------
     5 |         3 |           2
(1 row)
```

淑芬說：「全部 5 筆，30 以上 3 筆，未滿 30 的 2 筆。」

老周說：「3 加 2 剛好是 5，兩邊合起來就是全部。」

阿哲說：「是的。每一筆不是 30 以上，就是未滿 30，所以這兩個條件把全部的列分成兩部分。如果想確認，可以把兩個數字加起來，和 total 對一下。」

淑芬說：「每個供應商分開看，也可以嗎。」

阿哲說：「可以，加上 GROUP BY supplier，每個供應商一列，旁邊放全部筆數、30 以上的筆數、全部數量合計，以及 30 以上的數量合計。」

```
SELECT supplier,
       count(*) AS total,
       count(*) FILTER (WHERE qty >= 30) AS big_count,
       sum(qty) AS total_qty,
       sum(qty) FILTER (WHERE qty >= 30) AS big_qty
FROM purchase
GROUP BY supplier
ORDER BY supplier;
```

```
 supplier | total | big_count | total_qty | big_qty 
----------+-------+-----------+-----------+---------
 山嵐茶行 |     2 |         0 |        40 |        
 青山紙品 |     3 |         3 |       150 |     150
(2 rows)
```

老周說：「山嵐茶行有 2 筆，30 以上的是 0 筆。青山紙品有 3 筆，3 筆都是 30 以上。」

淑芬說：「山嵐茶行的 big_qty 是空白的，不是 0。」

阿哲說：「山嵐茶行的咖啡豆 12 和茶包 28 都未滿 30，沒有任何一列符合條件。count 遇到這種情況會得到 0，sum 沒有數字可以加，結果是空值，所以畫面上看起來是空白。青山紙品三筆都符合，合計 150，和它的 total_qty 一樣。」

老周說：「以前用 CASE 也能把數量分類，這兩種寫法有什麼不同。」

阿哲說：「CASE 寫在聚合函數裡面，也可以只算符合條件的列。我們把兩種寫法放在同一句裡比比看。」

```
SELECT count(*) FILTER (WHERE qty >= 30) AS filter_count,
       count(CASE WHEN qty >= 30 THEN 1 END) AS case_count,
       sum(qty) FILTER (WHERE qty >= 30) AS filter_qty,
       sum(CASE WHEN qty >= 30 THEN qty ELSE 0 END) AS case_qty
FROM purchase;
```

```
 filter_count | case_count | filter_qty | case_qty 
--------------+------------+------------+----------
            3 |          3 |        150 |      150
(1 row)
```

淑芬說：「筆數都是 3，數量合計都是 150。」

阿哲說：「`count(CASE WHEN qty >= 30 THEN 1 END)` 在不符合條件時沒有寫 ELSE，結果是空值，count 不算空值，所以只數到符合條件的 3 筆。sum 的 CASE 寫了 `ELSE 0`，不符合的列加 0，合計也是 150。結果相同，FILTER 把條件寫在函數後面，讀起來比較直接。」

老周說：「剛才山嵐茶行的空白，用 CASE 也會一樣嗎。」

```
SELECT supplier,
       sum(qty) FILTER (WHERE qty >= 30) AS filter_qty,
       sum(CASE WHEN qty >= 30 THEN qty END) AS case_qty,
       sum(CASE WHEN qty >= 30 THEN qty ELSE 0 END) AS case_qty_zero
FROM purchase
GROUP BY supplier
ORDER BY supplier;
```

```
 supplier | filter_qty | case_qty | case_qty_zero 
----------+------------+----------+---------------
 山嵐茶行 |            |          |             0
 青山紙品 |        150 |      150 |           150
(2 rows)
```

淑芬說：「山嵐茶行的 filter_qty 和 case_qty 都是空白，只有寫了 ELSE 0 的那一欄是 0。」

阿哲說：「對，CASE 沒有寫 ELSE 時，不符合的列也是空值，所以和 FILTER 一樣得到空值。寫了 `ELSE 0` 才會變成 0。看報表時要知道空白代表沒有符合的列，不一定是數量為 0。」

淑芬說：「最後確認資料有沒有變。」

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
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

老周說：「還是五筆，數量也都一樣。」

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
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

```
\q
```

淑芬說：「三個索引和兩個檢視都還在，`purchase` 也沒有改變。」

阿哲把這幾句寫在一起。「在聚合函數後面加上 `FILTER (WHERE 條件)`，這個統計就只算符合條件的列。同一句 SELECT 可以放全部的 `count(*)`，也可以放 `count(*) FILTER (WHERE qty >= 30)` 和 `count(*) FILTER (WHERE qty < 30)`，把總數和分開的筆數並排。搭配 `GROUP BY supplier`，就能看每個供應商的情況。沒有任何一列符合條件時，count FILTER 得到 0，sum FILTER 得到空值。把 CASE 寫在 count 或 sum 裡面也能做類似的分類，只是條件寫在函數裡面。」

下面是實際在終端機跑過的畫面。

![第四十二篇終端機畫面：在同一句統計裡，分開算符合條件的筆數](/images/posts/pg-26-filter/terminal.png)
