---
title: "用 ROLLUP 同時看分組和小計"
date: 2026-12-28T23:38:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "ROLLUP", "GROUP BY", "GROUPING"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "老周想看每家供應商的進貨筆數和數量，也想在同一張結果裡看到全部的合計。阿哲先用一般的 GROUP BY 依供應商分組，再改成 GROUP BY ROLLUP (supplier)，結果多出一列合計，合計那一列的供應商是空白。接著連接供應商資料表，依城市做 ROLLUP，再依供應商和品項兩層做 ROLLUP，看到每一家的小計和最後的合計。用 GROUPING 分辨小計產生的空白，並用 CASE 把小計和合計寫上文字。最後比較 ROLLUP (city, supplier) 和 CUBE，看 CUBE 多出來的品項合計。全程只讀取，最後確認資料沒有改變。"
---

上一篇：[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)

# 用 ROLLUP 同時看分組和小計

老周拿著一張紙，上面已經寫好每家供應商的進貨數量，抬頭問阿哲。

「每家供應商的筆數和數量我都算出來了，可是最後還要一個全部加起來的合計。平常我是另外再查一次總數，再抄到最下面。能不能一次查詢，就把分組和合計放在同一張結果裡。」

阿哲說：「可以，用 ROLLUP。它是寫在 GROUP BY 後面的，會先照一般的方式分組，再多算出往上一層的小計，最後還有一列全部的合計。」

淑芬說：「聽起來像是帳冊最後那一行的總計。」

阿哲說：「對，就是那個意思。今天全程只查詢，不寫入。先進到 `island_light`，先看一下進貨。」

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

淑芬說：「進貨有五筆，山嵐茶行兩筆，青山紙品三筆。」

阿哲說：「先用一般的 GROUP BY，依供應商分組，算出筆數和數量合計。」

```
SELECT supplier, count(*) AS cnt, sum(qty) AS total_qty
FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier | cnt | total_qty 
----------+-----+-----------
 山嵐茶行 |   2 |        40
 青山紙品 |   3 |       150
(2 rows)
```

老周說：「山嵐茶行 2 筆，數量 40。青山紙品 3 筆，數量 150。和我紙上寫的一樣，不過沒有合計。」

阿哲說：「現在把 GROUP BY supplier 改成 GROUP BY ROLLUP (supplier)，其他都不動。」

```
SELECT supplier, count(*) AS cnt, sum(qty) AS total_qty
FROM purchase GROUP BY ROLLUP (supplier) ORDER BY supplier;
```

```
 supplier | cnt | total_qty 
----------+-----+-----------
 山嵐茶行 |   2 |        40
 青山紙品 |   3 |       150
          |   5 |       190
(3 rows)
```

淑芬說：「多了一列，5 筆，數量 190。2 加 3 是 5，40 加 150 是 190，這就是合計。」

老周說：「可是合計那一列的供應商是空白的。」

阿哲說：「那一列不是某一家供應商，而是把所有供應商合在一起算的，所以 supplier 顯示 NULL，在畫面上就是空白。只有一個分組欄位時，ROLLUP 多出來的就是這一列合計。」

淑芬說：「如果我想依城市來看呢。城市在供應商那張表。」

阿哲說：「那就先把進貨和供應商連接起來，看看每一筆進貨的城市。」

```
SELECT v.city, p.supplier, p.item, p.qty
FROM purchase p JOIN vendor v ON v.name = p.supplier
ORDER BY v.city, p.supplier, p.item;
```

```
 city | supplier |  item  | qty 
------+----------+--------+-----
 台中 | 山嵐茶行 | 咖啡豆 |  12
 台中 | 山嵐茶行 | 茶包   |  28
 台北 | 青山紙品 | 攪拌棒 |  80
 台北 | 青山紙品 | 糖包   |  30
 台北 | 青山紙品 | 紙杯   |  40
(5 rows)
```

老周說：「台中是山嵐茶行，台北是青山紙品。港口杯行在基隆，不過這次沒有進貨。」

阿哲說：「對，一般的 JOIN 只留下對得上的進貨。現在依城市分組，再用 ROLLUP (v.city) 加上合計。」

```
SELECT v.city, count(*) AS cnt, sum(p.qty) AS total_qty
FROM purchase p JOIN vendor v ON v.name = p.supplier
GROUP BY ROLLUP (v.city) ORDER BY v.city;
```

```
 city | cnt | total_qty 
------+-----+-----------
 台中 |   2 |        40
 台北 |   3 |       150
      |   5 |       190
(3 rows)
```

淑芬說：「台中 2 筆 40，台北 3 筆 150，合計一樣是 5 筆 190。」

老周說：「如果每一家供應商底下，還想看到各個品項的數量呢。」

阿哲說：「ROLLUP 的括號裡可以放兩個欄位，寫成 ROLLUP (supplier, item)。它會先列出每一家的每一個品項，再列出每一家的小計，最後列出全部的合計。」

```
SELECT supplier, item, sum(qty) AS total_qty
FROM purchase GROUP BY ROLLUP (supplier, item)
ORDER BY supplier, item;
```

```
 supplier |  item  | total_qty 
----------+--------+-----------
 山嵐茶行 | 咖啡豆 |        12
 山嵐茶行 | 茶包   |        28
 山嵐茶行 |        |        40
 青山紙品 | 攪拌棒 |        80
 青山紙品 | 糖包   |        30
 青山紙品 | 紙杯   |        40
 青山紙品 |        |       150
          |        |       190
(8 rows)
```

淑芬說：「山嵐茶行的咖啡豆 12、茶包 28，下面一列是 40，那是山嵐茶行的小計。青山紙品三個品項下面一列是 150，最後一列 190 是合計。」

老周說：「小計那一列的品項是空白，合計那一列的供應商和品項都是空白。如果資料裡本來就有空白的品項，不就分不出來了。」

阿哲說：「問得好。這時候可以用 GROUPING。GROUPING(item) 在這一列的空白是 ROLLUP 做出來的時候回傳 1，是原本的資料時回傳 0。GROUPING(supplier) 也是一樣。」

```
SELECT supplier, item, GROUPING(supplier) AS g_supplier, GROUPING(item) AS g_item, sum(qty) AS total_qty
FROM purchase GROUP BY ROLLUP (supplier, item)
ORDER BY supplier, item;
```

```
 supplier |  item  | g_supplier | g_item | total_qty 
----------+--------+------------+--------+-----------
 山嵐茶行 | 咖啡豆 |          0 |      0 |        12
 山嵐茶行 | 茶包   |          0 |      0 |        28
 山嵐茶行 |        |          0 |      1 |        40
 青山紙品 | 攪拌棒 |          0 |      0 |        80
 青山紙品 | 糖包   |          0 |      0 |        30
 青山紙品 | 紙杯   |          0 |      0 |        40
 青山紙品 |        |          0 |      1 |       150
          |        |          1 |      1 |       190
(8 rows)
```

老周說：「兩家的小計那一列，g_supplier 是 0，g_item 是 1。最後的合計，兩個都是 1。明細的列兩個都是 0。」

阿哲說：「有了這兩個數字，就可以用 CASE 把小計和合計寫成文字，看起來比較清楚。排序也一起調整，讓每一家的小計排在那一家的品項後面，合計排在最後。」

```
SELECT CASE WHEN GROUPING(supplier) = 1 THEN '合計' ELSE supplier END AS supplier,
       CASE WHEN GROUPING(item) = 1 AND GROUPING(supplier) = 0 THEN '小計' WHEN GROUPING(item) = 1 THEN '' ELSE item END AS item,
       sum(qty) AS total_qty
FROM purchase GROUP BY ROLLUP (supplier, item)
ORDER BY GROUPING(supplier), supplier, GROUPING(item), item;
```

```
 supplier |  item  | total_qty 
----------+--------+-----------
 山嵐茶行 | 咖啡豆 |        12
 山嵐茶行 | 茶包   |        28
 山嵐茶行 | 小計   |        40
 青山紙品 | 攪拌棒 |        80
 青山紙品 | 糖包   |        30
 青山紙品 | 紙杯   |        40
 青山紙品 | 小計   |       150
 合計     |        |       190
(8 rows)
```

淑芬說：「這樣一眼就看得出哪一列是小計，哪一列是合計，不用再猜空白是什麼意思。」

阿哲說：「品項那一欄的 CASE 有兩個條件。GROUPING(item) 是 1，而且 GROUPING(supplier) 是 0，表示這是某一家的小計，所以寫小計。合計那一列兩個都是 1，品項就留空白。」

老周說：「城市和供應商也可以一起做 ROLLUP 嗎。」

阿哲說：「可以，寫成 ROLLUP (v.city, p.supplier)。先看城市裡的每一家供應商，再看每個城市的小計，最後是合計。」

```
SELECT v.city, p.supplier, count(*) AS cnt, sum(p.qty) AS total_qty
FROM purchase p JOIN vendor v ON v.name = p.supplier
GROUP BY ROLLUP (v.city, p.supplier)
ORDER BY v.city, p.supplier;
```

```
 city | supplier | cnt | total_qty 
------+----------+-----+-----------
 台中 | 山嵐茶行 |   2 |        40
 台中 |          |   2 |        40
 台北 | 青山紙品 |   3 |       150
 台北 |          |   3 |       150
      |          |   5 |       190
(5 rows)
```

淑芬說：「每個城市目前只有一家供應商，所以城市的小計和那一家的數字一樣。台中 40，台北 150，合計 190。」

老周說：「ROLLUP 是一層一層往上加。如果我也想看每個品項不分供應商的合計呢。」

阿哲說：「那可以用 CUBE。CUBE 會算出所有的組合，不只往上一層，也會算出只依品項分組的結果。」

```
SELECT supplier, item, sum(qty) AS total_qty
FROM purchase GROUP BY CUBE (supplier, item)
ORDER BY supplier, item;
```

```
 supplier |  item  | total_qty 
----------+--------+-----------
 山嵐茶行 | 咖啡豆 |        12
 山嵐茶行 | 茶包   |        28
 山嵐茶行 |        |        40
 青山紙品 | 攪拌棒 |        80
 青山紙品 | 糖包   |        30
 青山紙品 | 紙杯   |        40
 青山紙品 |        |       150
          | 咖啡豆 |        12
          | 攪拌棒 |        80
          | 糖包   |        30
          | 紙杯   |        40
          | 茶包   |        28
          |        |       190
(13 rows)
```

老周說：「比 ROLLUP 多了五列，這五列的供應商是空白，品項有名字。咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

阿哲說：「這五列就是只依品項算的合計。這次每個品項只出現一次，所以數字和明細一樣。ROLLUP 有 8 列，CUBE 有 13 列，差別就在這裡。只要一層一層的小計時用 ROLLUP，需要各種組合時再用 CUBE。」

淑芬說：「這些查詢有沒有動到進貨或供應商。」

阿哲說：「沒有，ROLLUP 和 CUBE 都只是在 GROUP BY 裡多算幾列，不會寫入任何資料表。我們再確認一次。」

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

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「進貨還是五筆，供應商還是三家。」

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
\d vendor
```

```
             Table "public.vendor"
 Column | Type | Collation | Nullable | Default 
--------+------+-----------+----------+---------
 name   | text |           | not null | 
 city   | text |           |          | 
Indexes:
    "vendor_pkey" PRIMARY KEY, btree (name)
Referenced by:
    TABLE "purchase" CONSTRAINT "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

```
\q
```

老周說：「三個索引和兩個檢視都還在，兩張表的結構也一樣。」

阿哲把這幾句寫在一起。「一般的 `GROUP BY supplier` 只列出每一家的分組。`GROUP BY ROLLUP (supplier)` 會多一列合計，合計那一列的 supplier 是 NULL。`ROLLUP (supplier, item)` 會先列品項，再列每一家的小計，最後列合計。`GROUPING(supplier)` 和 `GROUPING(item)` 在 ROLLUP 做出來的空白上回傳 1，可以用 CASE 把小計和合計寫成文字。連接供應商資料表後，也可以用 `ROLLUP (v.city)` 或 `ROLLUP (v.city, p.supplier)`。`CUBE (supplier, item)` 會多算出只依品項分組的合計。」

老周說：「以後合計不用再另外查一次，也不用再抄到最下面了。」

下面是實際在終端機跑過的畫面。

![第四十七篇終端機畫面：用 ROLLUP 同時看分組和小計](/images/posts/pg-31-rollup/terminal.png)
