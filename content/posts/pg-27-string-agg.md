---
title: "把同一組的品名接成一串"
date: 2026-12-28T23:28:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "string_agg", "聚合函數"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想把每個供應商的進貨品名寫在同一格裡。阿哲先看全部進貨，再用 string_agg 把整張表的品名接成一串，並在函數裡加上 ORDER BY 讓順序固定。接著用 GROUP BY 讓每個供應商一列，把數量一起接進去並依數量由大到小排，換成分隔符號逗號，最後把筆數和品名並排。"
---

上一篇：[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)

# 把同一組的品名接成一串

淑芬拿著一張清單，問阿哲。

「我想在每個供應商旁邊，把他們的進貨品名寫在同一格裡，像是咖啡豆、茶包這樣。可以嗎。」

阿哲說：「可以。string_agg 會把同一組裡的文字，用指定的分隔符號接成一串。count 和 sum 把一組資料算成一個數字，string_agg 則是把一組資料接成一段文字。」

老周說：「這樣一個供應商只占一列，看清單比較省地方。」

阿哲說：「今天我們先看全部的進貨，再把整張表的品名接成一串，然後在 string_agg 裡加上 ORDER BY 讓順序固定，接著用 GROUP BY 讓每個供應商一列，把數量一起接進去，換一個分隔符號，最後把筆數和品名並排。我們先進到 `island_light`。」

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

淑芬說：「五筆進貨。山嵐茶行有咖啡豆和茶包，青山紙品有攪拌棒、糖包和紙杯。」

阿哲說：「先把整張表的品名接成一串。string_agg 的第一個參數是要接的欄位，第二個參數是分隔符號，這裡用頓號。」

```
SELECT string_agg(item, '、') AS items FROM purchase;
```

```
              items               
----------------------------------
 紙杯、糖包、攪拌棒、咖啡豆、茶包
(1 row)
```

老周說：「五個品名都在，不過順序和剛才的清單不一樣。」

阿哲說：「沒有寫 ORDER BY 時，string_agg 照資料庫讀到的順序接，這個順序沒有保證。這次是紙杯開頭，換個時候或換個執行計畫，順序可能不同。如果順序重要，就要在 string_agg 裡面寫 ORDER BY。」

```
SELECT string_agg(item, '、' ORDER BY item) AS items FROM purchase;
```

```
              items               
----------------------------------
 咖啡豆、攪拌棒、糖包、紙杯、茶包
(1 row)
```

淑芬說：「這次照品名排好了。」

阿哲說：「對，ORDER BY 寫在分隔符號後面、右括號前面，只決定這一串裡面的順序。」

淑芬說：「現在每個供應商分開接。」

阿哲說：「加上 GROUP BY supplier，每個供應商一列，string_agg 只接這一組裡的品名。」

```
SELECT supplier,
       string_agg(item, '、' ORDER BY item) AS items
FROM purchase
GROUP BY supplier
ORDER BY supplier;
```

```
 supplier |       items        
----------+--------------------
 山嵐茶行 | 咖啡豆、茶包
 青山紙品 | 攪拌棒、糖包、紙杯
(2 rows)
```

老周說：「山嵐茶行是咖啡豆、茶包，青山紙品是攪拌棒、糖包、紙杯。港口杯行沒有進貨，所以沒有出現。」

淑芬說：「可以把數量也寫在品名旁邊嗎。」

阿哲說：「可以。用 `||` 把品名、空格和數量接起來。qty 是整數，先用 `qty::text` 轉成文字。這次在 string_agg 裡用 `ORDER BY qty DESC`，數量大的排前面。」

```
SELECT supplier,
       string_agg(item || ' ' || qty::text, '、' ORDER BY qty DESC) AS items
FROM purchase
GROUP BY supplier
ORDER BY supplier;
```

```
 supplier |            items            
----------+-----------------------------
 山嵐茶行 | 茶包 28、咖啡豆 12
 青山紙品 | 攪拌棒 80、紙杯 40、糖包 30
(2 rows)
```

淑芬說：「山嵐茶行是茶包 28、咖啡豆 12。青山紙品是攪拌棒 80、紙杯 40、糖包 30。」

老周說：「接進去的順序照數量，外面的列還是照供應商名稱排。」

阿哲說：「是的，兩個 ORDER BY 管的是不同的事。string_agg 裡面的 ORDER BY 排一串文字裡的內容，最後的 ORDER BY supplier 排結果的列。」

淑芬說：「分隔符號可以換嗎。」

阿哲說：「可以，第二個參數換成逗號加空格看看。」

```
SELECT string_agg(item, ', ' ORDER BY item) AS items FROM purchase;
```

```
              items               
----------------------------------
 咖啡豆, 攪拌棒, 糖包, 紙杯, 茶包
(1 row)
```

老周說：「品名一樣，中間換成逗號了。」

淑芬說：「每個供應商有幾筆，也可以放在旁邊吧。」

阿哲說：「可以，同一句裡放 count(*) 和 string_agg。」

```
SELECT supplier,
       count(*) AS n,
       string_agg(item, '、' ORDER BY item) AS items
FROM purchase
GROUP BY supplier
ORDER BY supplier;
```

```
 supplier | n |       items        
----------+---+--------------------
 山嵐茶行 | 2 | 咖啡豆、茶包
 青山紙品 | 3 | 攪拌棒、糖包、紙杯
(2 rows)
```

淑芬說：「山嵐茶行 2 筆，青山紙品 3 筆，品名的個數和筆數對得上。」

老周說：「最後確認資料有沒有變。」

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

阿哲把這幾句寫在一起。「`string_agg(欄位, 分隔符號)` 把同一組的文字接成一串。沒有寫 ORDER BY 時，接起來的順序沒有保證，要固定順序就在函數裡寫 `ORDER BY`，例如 `string_agg(item, '、' ORDER BY item)`。搭配 `GROUP BY supplier`，每個供應商一列。要一起帶出數量，可以用 `||` 和 `qty::text`，並用 `ORDER BY qty DESC` 讓數量大的排前面。分隔符號可以換成逗號。同一句裡也可以放 `count(*)`，把筆數和品名並排。」

下面是實際在終端機跑過的畫面。

![第四十三篇終端機畫面：把同一組的品名接成一串](/images/posts/pg-27-string-agg/terminal.png)
