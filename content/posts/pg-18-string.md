---
title: "把文字接起來，再看長度和擷取"
date: 2026-12-28T22:40:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "字串函式", "length"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想把品名和供應商寫在同一格。阿哲用 || 把文字接起來，用 length、char_length 和 octet_length 比較字數和位元組，用 left、right 和 substring 取出一段名字，再用 replace 只在查詢結果裡把台換成臺。"
---

上一篇：[找出還沒填的空值](/posts/pg-17-null/)

# 把文字接起來，再看長度和擷取

淑芬拿著一張要貼在倉庫門口的清單走過來。

「我想把品名和供應商寫在同一格，中間用斜線隔開，像咖啡豆 / 山嵐茶行這樣。」她說。「一筆一筆自己打太慢了，資料庫能不能直接幫我接起來。」

老周說：「帳上的字可以接起來看，也可以只看其中一段。看的時候不要動到原來的格子。」

阿哲說：「可以。把兩段文字接起來用 `||`。看長度用 `length`，取出一段用 `left`、`right` 或 `substring`，換掉其中幾個字用 `replace`。我們先進到 `island_light`，看看現在的資料。」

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

淑芬說：「進貨是五筆，供應商是三家。品名和供應商都在，可以開始接了。」

阿哲說：「先把品名、斜線和供應商接成一欄。」

```
SELECT item, supplier, item || ' / ' || supplier AS item_supplier FROM purchase ORDER BY item;
```

```
  item  | supplier |   item_supplier   
--------+----------+-------------------
 咖啡豆 | 山嵐茶行 | 咖啡豆 / 山嵐茶行
 攪拌棒 | 青山紙品 | 攪拌棒 / 青山紙品
 糖包   | 青山紙品 | 糖包 / 青山紙品
 紙杯   | 青山紙品 | 紙杯 / 青山紙品
 茶包   | 山嵐茶行 | 茶包 / 山嵐茶行
(5 rows)
```

老周說：「`item_supplier` 這一欄就是接好的結果。`||` 把左右兩邊接在一起，`' / '` 是中間那段斜線，前後各留一個空白。原來的 `item` 和 `supplier` 還是分開的兩欄。」

淑芬說：「清單上還要寫數量，能不能把數量也接在後面。」

```
SELECT item, supplier, qty, item || ' / ' || supplier || ' / ' || qty AS label FROM purchase ORDER BY item;
```

```
  item  | supplier | qty |         label          
--------+----------+-----+------------------------
 咖啡豆 | 山嵐茶行 |  12 | 咖啡豆 / 山嵐茶行 / 12
 攪拌棒 | 青山紙品 |  80 | 攪拌棒 / 青山紙品 / 80
 糖包   | 青山紙品 |  30 | 糖包 / 青山紙品 / 30
 紙杯   | 青山紙品 |  40 | 紙杯 / 青山紙品 / 40
 茶包   | 山嵐茶行 |  28 | 茶包 / 山嵐茶行 / 28
(5 rows)
```

阿哲說：「可以。`qty` 是整數，不是文字，但是 `||` 會先把它當成文字，再接上去。所以最後一欄是咖啡豆 / 山嵐茶行 / 12 這樣的一整段。」

淑芬說：「接好之後，我想知道這些名字有幾個字，格子要留多寬。」

```
SELECT item, length(item) AS len, char_length(item) AS chars, octet_length(item) AS bytes FROM purchase ORDER BY item;
```

```
  item  | len | chars | bytes 
--------+-----+-------+-------
 咖啡豆 |   3 |     3 |     9
 攪拌棒 |   3 |     3 |     9
 糖包   |   2 |     2 |     6
 紙杯   |   2 |     2 |     6
 茶包   |   2 |     2 |     6
(5 rows)
```

老周說：「`length` 和 `char_length` 算出來一樣。咖啡豆和攪拌棒是 3，糖包、紙杯和茶包是 2，算的是字數。`octet_length` 算的是位元組，咖啡豆是 9，糖包是 6。」

阿哲說：「這個資料庫的編碼是 UTF8，一個中文字在這裡佔三個位元組。所以三個字是 9，兩個字是 6。要知道有幾個字，看 `length`。要知道存起來佔多少位元組，看 `octet_length`。」

```
SELECT name, length(name) AS chars, octet_length(name) AS bytes FROM vendor ORDER BY name;
```

```
   name   | chars | bytes 
----------+-------+-------
 山嵐茶行 |     4 |    12
 港口杯行 |     4 |    12
 青山紙品 |     4 |    12
(3 rows)
```

淑芬說：「三家供應商的名字都是四個字，位元組都是 12，也是一個字三個位元組。」

老周說：「有時候只要名字的一部分，例如前面兩個字或後面兩個字。」

```
SELECT name, left(name, 2) AS first_two, right(name, 2) AS last_two FROM vendor ORDER BY name;
```

```
   name   | first_two | last_two 
----------+-----------+----------
 山嵐茶行 | 山嵐      | 茶行
 港口杯行 | 港口      | 杯行
 青山紙品 | 青山      | 紙品
(3 rows)
```

阿哲說：「`left(name, 2)` 從左邊取兩個字，`right(name, 2)` 從右邊取兩個字。這裡的 2 也是字數，不是位元組，所以取出來的是完整的兩個中文字。」

淑芬說：「如果不要開頭，也不要結尾，只要中間呢。」

```
SELECT name, substring(name FROM 2 FOR 2) AS middle FROM vendor ORDER BY name;
```

```
   name   | middle 
----------+--------
 山嵐茶行 | 嵐茶
 港口杯行 | 口杯
 青山紙品 | 山紙
(3 rows)
```

老周說：「`substring(name FROM 2 FOR 2)` 從第二個字開始，取兩個字。山嵐茶行取出嵐茶，港口杯行取出口杯，青山紙品取出山紙。位置從 1 開始算，第一個字是 1。」

淑芬說：「城市寫的是台中、台北。有的單子寫臺中、臺北。能不能只在看的時候換成臺，不要改表。」

```
SELECT name, city, replace(city, '台', '臺') AS city_shown FROM vendor ORDER BY name;
```

```
   name   | city | city_shown 
----------+------+------------
 山嵐茶行 | 台中 | 臺中
 港口杯行 | 基隆 | 基隆
 青山紙品 | 台北 | 臺北
(3 rows)
```

阿哲說：「`replace(city, '台', '臺')` 把 `city` 裡的台換成臺。山嵐茶行顯示臺中，青山紙品顯示臺北。港口杯行的基隆裡沒有台，所以還是基隆。`city` 那一欄仍然是原來的寫法。」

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

老周說：「再查一次供應商表，台中和台北都沒有變。`replace` 只改了查詢結果裡顯示的字。」

阿哲說：「第二十一篇用 `LIKE` 照樣子找品名，例如找出以包結尾的品名。那是挑出哪幾列。這次的函式不挑列，五筆都在，改變的是每一列顯示出來的文字。」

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

淑芬把這幾句寫在一起。「`||` 把文字接起來，數字也會先當成文字再接上。`length` 和 `char_length` 算字數，`octet_length` 算位元組。`left` 和 `right` 從兩頭取字，`substring` 從指定的位置取一段。`replace` 換掉顯示的字，表裡的資料不動。」

下面是實際在終端機跑過的畫面。

![第三十四篇終端機畫面：把文字接起來，再看長度和擷取](/images/posts/pg-18-string/terminal.png)
