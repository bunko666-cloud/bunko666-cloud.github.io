---
title: "用 LATERAL 讓後面的查詢用到前面的每一列"
date: 2026-12-29T00:10:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "LATERAL", "JOIN"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇把一筆資料寫成 JSON，這一篇用 LATERAL 讓後面的查詢用到前面的每一列。阿哲先看供應商和進貨，再示範 FROM 裡的子查詢沒有 LATERAL 時，不能引用前面資料表的欄位。接著用 JOIN LATERAL 替每一家供應商列出它的進貨，也在子查詢裡用 ORDER BY 和 LIMIT 取出每一家數量最多的一筆。然後改用 LEFT JOIN LATERAL，讓沒有進貨的港口杯行也留在結果裡，進貨欄位是空白。再和寫在 SELECT 裡的相關子查詢比較，看兩者各自適合的情況。最後用 LATERAL 搭配 unnest，把每一家供應商的品名陣列拆成一列一列，並確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[把一筆資料寫成 JSON](/posts/pg-36-json/)

# 用 LATERAL 讓後面的查詢用到前面的每一列

淑芬拿著一張清單，對阿哲說：「我想每一家供應商都列出來，旁邊放它自己的進貨。如果可以，也想知道每一家數量最多的是哪一筆。」

阿哲說：「這可以用 LATERAL。LATERAL 寫在 FROM 裡的子查詢前面，意思是這個子查詢可以用到寫在它前面的資料表的每一列。前面換一列，後面的子查詢就照那一列再算一次。」

老周說：「港口杯行目前沒有進貨。這樣列出來，它會不會不見。」

阿哲說：「用一般的 JOIN LATERAL 會不見，改成 LEFT JOIN LATERAL 就會留下來。我們一步一步看。」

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

阿哲先看供應商，再看進貨。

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

淑芬說：「三家供應商，五筆進貨。山嵐茶行有咖啡豆和茶包，青山紙品有攪拌棒、糖包和紙杯，港口杯行沒有進貨。」

阿哲說：「先試一個沒有 LATERAL 的寫法。FROM 後面放 vendor，取別名 v，再用逗號接一個子查詢，子查詢裡的條件寫 supplier 等於 v.name，想用目前這一家供應商的名字去找它的進貨。」

```
SELECT v.name, p.item FROM vendor v, (SELECT item FROM purchase WHERE supplier = v.name) p;
```

```
ERROR:  invalid reference to FROM-clause entry for table "v"
LINE 1: ...or v, (SELECT item FROM purchase WHERE supplier = v.name) p;
                                                             ^
DETAIL:  There is an entry for table "v", but it cannot be referenced from this part of the query.
HINT:  To reference that table, you must mark this subquery with LATERAL.
```

老周說：「出現錯誤了。它說這裡有 v，可是這一段不能引用 v。」

阿哲說：「對。FROM 裡用逗號或 JOIN 接起來的子查詢，預設看不到旁邊的資料表。提示那一行也寫了，要引用那張表，就要在這個子查詢前面加上 LATERAL。」

淑芬說：「那就加上 LATERAL 看看。」

阿哲說：「好。這次用 JOIN LATERAL，子查詢前面寫 LATERAL，子查詢後面取別名 p，再用 ON true 接起來。ON true 表示不另外加條件，因為要找哪一家，已經寫在子查詢裡面了。子查詢裡照品名排序，最後整個結果先照供應商、再照品名排。」

```
SELECT v.name, v.city, p.item, p.qty FROM vendor v JOIN LATERAL (SELECT item, qty FROM purchase WHERE supplier = v.name ORDER BY item) p ON true ORDER BY v.name, p.item;
```

```
   name   | city |  item  | qty 
----------+------+--------+-----
 山嵐茶行 | 台中 | 咖啡豆 |  12
 山嵐茶行 | 台中 | 茶包   |  28
 青山紙品 | 台北 | 攪拌棒 |  80
 青山紙品 | 台北 | 糖包   |  30
 青山紙品 | 台北 | 紙杯   |  40
(5 rows)
```

淑芬說：「這次成功了。山嵐茶行旁邊是咖啡豆和茶包，青山紙品旁邊是攪拌棒、糖包和紙杯。」

老周說：「可是港口杯行不見了。」

阿哲說：「因為 JOIN LATERAL 和一般的 INNER JOIN 一樣，後面的子查詢沒有算出任何一列時，前面那一列就不會出現。港口杯行的子查詢找不到進貨，所以它沒有列出來。」

淑芬說：「那每一家數量最多的一筆呢。」

阿哲說：「在子查詢裡加上 ORDER BY qty DESC, item，再加 LIMIT 1。ORDER BY qty DESC 讓數量大的排前面，後面的 item 是數量一樣時再照品名排，LIMIT 1 只留下第一筆。這樣前面每一家供應商，後面的子查詢都會替它挑出數量最多的一筆。」

```
SELECT v.name, p.item, p.qty FROM vendor v JOIN LATERAL (SELECT item, qty FROM purchase WHERE supplier = v.name ORDER BY qty DESC, item LIMIT 1) p ON true ORDER BY v.name;
```

```
   name   |  item  | qty 
----------+--------+-----
 山嵐茶行 | 茶包   |  28
 青山紙品 | 攪拌棒 |  80
(2 rows)
```

老周說：「山嵐茶行是茶包 28，比咖啡豆 12 多。青山紙品是攪拌棒 80，比紙杯 40 和糖包 30 多。」

淑芬說：「港口杯行還是沒有出現。我想三家都列出來。」

阿哲說：「改用 LEFT JOIN LATERAL。LEFT JOIN 會保留左邊的每一列，右邊沒有對到時，右邊的欄位就是空白。先把每一家的全部進貨列出來。」

```
SELECT v.name, v.city, p.item, p.qty FROM vendor v LEFT JOIN LATERAL (SELECT item, qty FROM purchase WHERE supplier = v.name ORDER BY item) p ON true ORDER BY v.name, p.item;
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

老周說：「變成六列。港口杯行出現了，它的 item 和 qty 都是空白。」

淑芬說：「每一家數量最多的一筆，也可以讓港口杯行留下來嗎。」

阿哲說：「可以，一樣用 LEFT JOIN LATERAL，子查詢裡保留 ORDER BY qty DESC, item 和 LIMIT 1。」

```
SELECT v.name, v.city, p.item, p.qty FROM vendor v LEFT JOIN LATERAL (SELECT item, qty FROM purchase WHERE supplier = v.name ORDER BY qty DESC, item LIMIT 1) p ON true ORDER BY v.name;
```

```
   name   | city |  item  | qty 
----------+------+--------+-----
 山嵐茶行 | 台中 | 茶包   |  28
 港口杯行 | 基隆 |        |    
 青山紙品 | 台北 | 攪拌棒 |  80
(3 rows)
```

淑芬說：「三家都在。山嵐茶行是茶包 28，青山紙品是攪拌棒 80，港口杯行的品名和數量是空白。」

老周說：「之前學過，寫在 SELECT 裡的子查詢也可以用到外面那一列。那個和 LATERAL 有什麼不同。」

阿哲說：「那個叫相關子查詢。它寫在 SELECT 後面，每一列算一次，可是一個子查詢只能回傳一個值。要同時拿到品名和數量，就要寫兩個子查詢。這一句比較長，所以分成幾行輸入。」

```
SELECT v.name,
       (SELECT p.item FROM purchase p WHERE p.supplier = v.name ORDER BY p.qty DESC, p.item LIMIT 1) AS top_item,
       (SELECT p.qty FROM purchase p WHERE p.supplier = v.name ORDER BY p.qty DESC, p.item LIMIT 1) AS top_qty
FROM vendor v ORDER BY v.name;
```

```
   name   | top_item | top_qty 
----------+----------+---------
 山嵐茶行 | 茶包     |      28
 港口杯行 |          |        
 青山紙品 | 攪拌棒   |      80
(3 rows)
```

老周說：「結果和剛才 LEFT JOIN LATERAL 取最多一筆一樣，港口杯行也是空白。」

阿哲說：「對。只是這一句把同一個條件和排序寫了兩次，一次取品名，一次取數量。LATERAL 的子查詢可以一次回傳好幾個欄位，也可以回傳好幾列，所以要列出每一家的全部進貨，或是一次取出品名和數量，用 LATERAL 比較方便。只取一個值的時候，相關子查詢也很好用。」

淑芬說：「第五十一篇把多個值放進一個陣列，陣列和 LATERAL 可以一起用嗎。」

阿哲說：「可以。先用 ARRAY 加上一個子查詢，把每一家供應商的品名收成一個陣列，再用 unnest 把陣列拆成一列一個品名。unnest 前面加上 LATERAL，它就能用到前面那一家供應商。這裡也用 LEFT JOIN LATERAL，讓沒有品名的港口杯行留下來。」

```
SELECT v.name, x.item FROM vendor v LEFT JOIN LATERAL unnest(ARRAY(SELECT item FROM purchase p WHERE p.supplier = v.name ORDER BY item)) AS x(item) ON true ORDER BY v.name, x.item;
```

```
   name   |  item  
----------+--------
 山嵐茶行 | 咖啡豆
 山嵐茶行 | 茶包
 港口杯行 | 
 青山紙品 | 攪拌棒
 青山紙品 | 糖包
 青山紙品 | 紙杯
(6 rows)
```

老周說：「山嵐茶行拆成咖啡豆和茶包兩列，青山紙品拆成攪拌棒、糖包和紙杯三列，港口杯行的陣列是空的，拆開後品名是空白，但它還在。」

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

阿哲把這幾句寫在一起。「FROM 裡的子查詢前面加上 LATERAL，就可以引用寫在它前面的資料表的每一列。JOIN LATERAL 在後面沒有結果時，前面那一列不會出現。LEFT JOIN LATERAL 會保留前面的每一列，後面沒有結果時，後面的欄位是空白。子查詢裡用 ORDER BY 和 LIMIT，可以替前面每一列挑出前幾筆。寫在 SELECT 裡的相關子查詢一次只能回傳一個值，LATERAL 的子查詢可以回傳好幾個欄位和好幾列。LATERAL 也可以和 unnest 一起用，把每一列的陣列拆成好幾列。」

淑芬說：「這樣每一家供應商旁邊都能放它自己的進貨，數量最多的一筆也找得到，沒有進貨的港口杯行也還留在清單上。」

下面是實際在終端機跑過的畫面。

![第五十三篇終端機畫面：用 LATERAL 讓後面的查詢用到前面的每一列](/images/posts/pg-37-lateral/terminal.png)
