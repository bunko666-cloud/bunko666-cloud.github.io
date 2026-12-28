---
title: "每個供應商只留數量最大的那一筆"
date: 2026-12-28T23:19:10+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "DISTINCT ON", "ORDER BY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想知道每個供應商數量最大的是哪一筆進貨。阿哲先照供應商和數量排好，再用 DISTINCT 看有哪些供應商，接著用 DISTINCT ON 每個供應商只留一筆，把數量改成由小到大就留下最小的那一筆，也示範排序沒有先寫供應商時的錯誤，最後和 GROUP BY 加上 max 比較。"
---

上一篇：[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)

# 每個供應商只留數量最大的那一筆

淑芬拿著進貨清單，問阿哲。

「每個供應商都有好幾筆進貨，我想知道每一家數量最大的是哪一筆，連品項一起看到。」

阿哲說：「可以用 DISTINCT ON。它會照我們指定的欄位分組，每一組只留排在最前面的那一列，所以要搭配 ORDER BY 一起用。」

老周說：「一組只留一列，這樣看報表比較清爽。」

阿哲說：「今天我們先把資料排好，再看有哪些供應商，然後用 DISTINCT ON 留最大的、留最小的，也看看排序寫錯時會怎樣，最後和 GROUP BY 比較。我們先進到 `island_light`。」

```
psql -d island_light
```

阿哲說：「先照供應商排，同一家裡面再照數量由大到小排。」

```
SELECT item, qty, supplier FROM purchase ORDER BY supplier, qty DESC;
```

```
  item  | qty | supplier 
--------+-----+----------
 茶包   |  28 | 山嵐茶行
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
 糖包   |  30 | 青山紙品
(5 rows)
```

淑芬說：「山嵐茶行的第一筆是茶包 28，青山紙品的第一筆是攪拌棒 80。」

阿哲說：「對，排好之後，每一家的第一筆就是數量最大的那一筆。DISTINCT ON 做的，就是把每一家的第一筆留下來。」

老周說：「先看看進貨裡有哪些供應商。」

```
SELECT DISTINCT supplier FROM purchase;
```

```
 supplier 
----------
 山嵐茶行
 青山紙品
(2 rows)
```

淑芬說：「只有兩家，山嵐茶行和青山紙品。」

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

老周說：「供應商表裡有三家，港口杯行也登記了。」

阿哲說：「港口杯行還沒有進貨紀錄，所以不會出現在 `purchase` 的供應商裡。DISTINCT 只看這一欄有哪些不同的值，不會把別張表的資料帶進來。」

阿哲說：「現在用 DISTINCT ON。括號裡寫 `supplier`，表示每個供應商只留一列。ORDER BY 先寫 `supplier`，再寫 `qty DESC`，每一家數量最大的就排在最前面。」

```
SELECT DISTINCT ON (supplier) supplier, item, qty FROM purchase ORDER BY supplier, qty DESC;
```

```
 supplier |  item  | qty 
----------+--------+-----
 山嵐茶行 | 茶包   |  28
 青山紙品 | 攪拌棒 |  80
(2 rows)
```

淑芬說：「兩家各留一筆，山嵐茶行是茶包 28，青山紙品是攪拌棒 80，品項也一起出來了。」

阿哲說：「是的。資料庫先照 ORDER BY 排好，再從每個供應商的第一列留下，其他列就拿掉。」

老周說：「如果想看每一家數量最小的那一筆呢。」

阿哲說：「把數量的排序反過來，改成 `qty ASC`，由小到大排，每一家的第一筆就變成最小的。」

```
SELECT DISTINCT ON (supplier) supplier, item, qty FROM purchase ORDER BY supplier, qty ASC;
```

```
 supplier |  item  | qty 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |  12
 青山紙品 | 糖包   |  30
(2 rows)
```

淑芬說：「山嵐茶行變成咖啡豆 12，青山紙品變成糖包 30。」

阿哲說：「同一句 DISTINCT ON，只改排序的方向，留下的就是另一端的那一筆。」

老周說：「ORDER BY 可以隨便寫嗎。」

阿哲說：「不行。DISTINCT ON 括號裡的欄位，一定要放在 ORDER BY 的最前面。我們故意只寫 `ORDER BY qty DESC`，看看會怎樣。」

```
SELECT DISTINCT ON (supplier) supplier, item, qty FROM purchase ORDER BY qty DESC;
```

```
ERROR:  SELECT DISTINCT ON expressions must match initial ORDER BY expressions
LINE 1: SELECT DISTINCT ON (supplier) supplier, item, qty FROM purch...
                            ^
```

淑芬說：「出現錯誤了，說 DISTINCT ON 的欄位要和 ORDER BY 開頭的欄位一致。」

阿哲說：「對，這一句沒有先照供應商排，資料庫不知道每一家的列會排在一起，所以不讓它執行。把 `supplier` 放回 ORDER BY 的第一個位置就可以了。這是查詢的錯誤，資料沒有被改動。」

老周說：「用 GROUP BY 加上 max，不是也能算出最大數量嗎。」

```
SELECT supplier, max(qty) FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier | max 
----------+-----
 山嵐茶行 |  28
 青山紙品 |  80
(2 rows)
```

淑芬說：「最大數量有了，可是沒有品項。」

阿哲說：「GROUP BY 會把同一家的幾列合成一列，max 只算出數量，品項名稱不會跟著出來。如果也要品項，就要把這個結果再和 `purchase` 對回去。」

```
SELECT p.supplier, p.item, p.qty FROM purchase p JOIN (SELECT supplier, max(qty) AS qty FROM purchase GROUP BY supplier) m ON p.supplier = m.supplier AND p.qty = m.qty ORDER BY p.supplier;
```

```
 supplier |  item  | qty 
----------+--------+-----
 山嵐茶行 | 茶包   |  28
 青山紙品 | 攪拌棒 |  80
(2 rows)
```

老周說：「對回去之後，品項也出來了，和 DISTINCT ON 的結果一樣。」

阿哲說：「結果相同，只是寫法比較長。DISTINCT ON 一句就能同時拿到供應商、品項和數量。要注意，如果同一家有兩筆數量一樣大，對回去的寫法會把兩筆都列出來，DISTINCT ON 則只留其中一列。目前的資料沒有這種情況。」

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

阿哲把這幾句寫在一起。「`SELECT DISTINCT ON (supplier)` 會讓每個供應商只留一列。`ORDER BY` 要先寫 `supplier`，後面再寫決定留下哪一筆的欄位，`qty DESC` 留最大的，`qty ASC` 留最小的。如果 ORDER BY 沒有先寫 DISTINCT ON 的欄位，就會出現錯誤。`GROUP BY` 加上 `max(qty)` 可以算出最大數量，但要拿到品項，還要再對回原表。」

下面是實際在終端機跑過的畫面。

![第四十一篇終端機畫面：每個供應商只留數量最大的那一筆](/images/posts/pg-25-distinct-on/terminal.png)
