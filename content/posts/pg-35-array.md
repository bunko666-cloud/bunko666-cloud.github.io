---
title: "把多個值放進一個陣列"
date: 2026-12-29T00:00:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "陣列", "array_agg", "unnest"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用序號產生連續的編號，這一篇把多個值放進一個陣列。阿哲先看目前的進貨，再用 ARRAY 直接寫出一個陣列，用 array_agg 把整張表的品名收成一個陣列，再用 GROUP BY 讓每個供應商一列。接著用 unnest 把陣列拆回一列一個值，用 array_length 數陣列裡有幾個值，用下標 [1] 取出第一個值。然後用 ANY 檢查一個值在不在陣列裡，用 @> 檢查一個陣列有沒有包含另一個陣列，也把它們放進 WHERE 和 HAVING。最後確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用序號產生連續的編號](/posts/pg-34-sequence/)

# 把多個值放進一個陣列

淑芬拿著一張便條紙，對阿哲說：「我想在每個供應商旁邊，把這家供應商的品名全部列出來。之前用 string_agg 接成一串文字，看是看得到，可是如果之後還要拿其中一個品名來比對，一段文字就不太好拆。」

阿哲說：「那可以改用陣列。陣列是把多個值放在一起，而且每個值還是分開的，之後可以數有幾個、取出其中一個，或是檢查某個值在不在裡面。」

老周說：「這樣會不會在資料表裡多一個欄位。」

阿哲說：「不會。今天的陣列都是在查詢裡算出來的，查完就結束，不改資料表，也不改資料。」

阿哲先看一下目前所在的目錄，再進入 island_light。

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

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

阿哲說：「五筆，和之前一樣。先直接寫一個陣列看看。用 ARRAY，後面用方括號把值列出來，值與值之間用逗號隔開。」

```
SELECT ARRAY['咖啡豆', '茶包'];
```

```
     array     
---------------
 {咖啡豆,茶包}
(1 row)
```

淑芬說：「結果是 {咖啡豆,茶包}。大括號表示這是一個陣列，裡面有兩個值。」

老周說：「如果值不是自己寫，而是從資料表裡拿，要怎麼做。」

阿哲說：「用 array_agg。它和 count、sum 一樣是聚合函數，只是它把一組值收成一個陣列。在函數裡加上 ORDER BY item，陣列裡的順序就固定照品名排。」

```
SELECT array_agg(item ORDER BY item) AS items FROM purchase;
```

```
             items              
--------------------------------
 {咖啡豆,攪拌棒,糖包,紙杯,茶包}
(1 row)
```

淑芬說：「五個品名都在同一個陣列裡，照品名排好了。」

阿哲說：「這是整張表收成一個陣列。要讓每個供應商各自一個陣列，就加上 GROUP BY supplier。」

```
SELECT supplier, array_agg(item ORDER BY item) AS items FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier |       items        
----------+--------------------
 山嵐茶行 | {咖啡豆,茶包}
 青山紙品 | {攪拌棒,糖包,紙杯}
(2 rows)
```

老周說：「山嵐茶行有咖啡豆和茶包，青山紙品有攪拌棒、糖包和紙杯。港口杯行沒有進貨，所以沒有出現。」

淑芬說：「這就是我想要的樣子，每個供應商一列，品名放在同一個陣列裡。」

阿哲說：「陣列收起來之後，有時候也要把它拆回一列一個值。這時候用 unnest。」

```
SELECT unnest(ARRAY['咖啡豆', '茶包']) AS item;
```

```
  item  
--------
 咖啡豆
 茶包
(2 rows)
```

淑芬說：「原本一列的陣列，變成兩列，一列一個品名。」

阿哲說：「用 array_agg 收起來的陣列，也可以交給 unnest 拆開。」

```
SELECT unnest(array_agg(item ORDER BY item)) AS item FROM purchase;
```

```
  item  
--------
 咖啡豆
 攪拌棒
 糖包
 紙杯
 茶包
(5 rows)
```

老周說：「先收成一個陣列，再拆回五列，順序還是照品名。」

阿哲說：「接下來看看陣列裡有幾個值。array_length 的第一個參數是陣列，第二個參數是維度。我們這裡的陣列只有一層，所以寫 1。」

```
SELECT array_length(array_agg(item ORDER BY item), 1) AS item_count FROM purchase;
```

```
 item_count 
------------
          5
(1 row)
```

淑芬說：「是 5，就是五個品名。」

阿哲說：「如果只想取出陣列裡的某一個值，在陣列後面加上方括號，裡面寫位置。PostgreSQL 的陣列位置從 1 開始，所以 [1] 是第一個值。」

```
SELECT (array_agg(item ORDER BY item))[1] AS first_item FROM purchase;
```

```
 first_item 
------------
 咖啡豆
(1 row)
```

老周說：「第一個是咖啡豆，和排好順序後的第一個品名一樣。」

阿哲說：「括號要包住 array_agg 的結果，再寫 [1]，表示取出這個陣列的第一個值。把每個供應商的陣列、個數和第一個品名放在一起看。」

```
SELECT supplier, array_agg(item ORDER BY item) AS items, array_length(array_agg(item ORDER BY item), 1) AS item_count, (array_agg(item ORDER BY item))[1] AS first_item FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier |       items        | item_count | first_item 
----------+--------------------+------------+------------
 山嵐茶行 | {咖啡豆,茶包}      |          2 | 咖啡豆
 青山紙品 | {攪拌棒,糖包,紙杯} |          3 | 攪拌棒
(2 rows)
```

淑芬說：「山嵐茶行有 2 個品名，第一個是咖啡豆。青山紙品有 3 個品名，第一個是攪拌棒。」

老周說：「如果想知道某個品名在不在陣列裡，要怎麼問。」

阿哲說：「可以用 ANY。寫成一個值 = ANY (陣列)，意思是這個值只要等於陣列裡的任何一個，結果就是真。」

```
SELECT '茶包' = ANY (ARRAY['咖啡豆', '茶包']) AS has_tea;
```

```
 has_tea 
---------
 t
(1 row)
```

```
SELECT '紙杯' = ANY (ARRAY['咖啡豆', '茶包']) AS has_cup;
```

```
 has_cup 
---------
 f
(1 row)
```

淑芬說：「茶包在裡面，結果是 t。紙杯不在裡面，結果是 f。」

阿哲說：「另一種寫法是 @>，左邊的陣列有沒有包含右邊的陣列。右邊也要寫成陣列。」

```
SELECT ARRAY['咖啡豆', '茶包'] @> ARRAY['茶包'] AS contains_tea;
```

```
 contains_tea 
--------------
 t
(1 row)
```

老周說：「{咖啡豆,茶包} 包含 {茶包}，所以是 t。」

阿哲說：「ANY 也可以放在 WHERE 裡，挑出品名在這個陣列裡的進貨。」

```
SELECT item, supplier FROM purchase WHERE item = ANY (ARRAY['咖啡豆', '茶包']) ORDER BY item;
```

```
  item  | supplier 
--------+----------
 咖啡豆 | 山嵐茶行
 茶包   | 山嵐茶行
(2 rows)
```

淑芬說：「挑出了咖啡豆和茶包，都是山嵐茶行的。」

阿哲說：「@> 可以放在 HAVING 裡，挑出陣列裡包含某個品名的供應商。例如找出進了糖包的供應商。」

```
SELECT supplier, array_agg(item ORDER BY item) AS items FROM purchase GROUP BY supplier HAVING array_agg(item ORDER BY item) @> ARRAY['糖包'] ORDER BY supplier;
```

```
 supplier |       items        
----------+--------------------
 青山紙品 | {攪拌棒,糖包,紙杯}
(1 row)
```

老周說：「只有青山紙品，它的陣列裡有糖包。」

阿哲說：「這些都只是查詢，最後把進貨、供應商、索引和檢視都看一次。」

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

```
SELECT count(*) FROM vendor;
```

```
 count 
-------
     3
(1 row)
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
\ds
```

```
Did not find any sequences.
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

老周說：「進貨還是五筆，供應商還是三家，內容也和開始時一樣。索引和檢視都還在，也沒有多出序號。」

阿哲把這幾句寫在一起。「ARRAY 後面用方括號直接寫出一個陣列。array_agg 把一組值收成一個陣列，加上 GROUP BY 就讓每一組各自一個陣列。unnest 把陣列拆回一列一個值。array_length 數陣列裡有幾個值，[1] 取出第一個值。一個值 = ANY (陣列) 檢查這個值在不在陣列裡，@> 檢查左邊的陣列有沒有包含右邊的陣列。」

淑芬說：「這樣每個供應商的品名放在一個陣列裡，之後要數、要取、要比對，都還能一個一個分開處理。」

下面是實際在終端機跑過的畫面。

![第五十一篇終端機畫面：把多個值放進一個陣列](/images/posts/pg-35-array/terminal.png)
