---
title: "把文字轉成數字，再轉成日期"
date: 2026-12-28T22:54:31+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "型別轉換", "CAST"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想知道文字的 12 和數字的 12 有沒有差別，老周想把數量和包接在一起。阿哲用 pg_typeof 看型別，比較接文字和轉成整數相加的結果，再用 CAST 和雙冒號轉換，把整數轉成文字來接，把文字轉成日期再加天數、相減，也看了轉不動的錯誤和小數轉整數的四捨五入。"
---

上一篇：[看今天的日期，再算相差幾天](/posts/pg-21-date/)

# 把文字轉成數字，再轉成日期

淑芬把供應商傳來的進貨清單攤在桌上，指著其中一格。

「這一格寫的是 12，看起來就是數字。可是對方說，他們那邊存的是文字。文字的 12 和數字的 12，在資料庫裡有差別嗎。」

老周說：「我這邊也有類似的問題。我想把數量和『包』這個字接在一起，寫成 12 包，結果接不起來。」

阿哲說：「這兩件事都和型別轉換有關。上一篇我們用過 `::date`，把帶時間的結果轉回日期。今天就把轉換本身看清楚。我們先進到 `island_light`，看看 `purchase` 的欄位是什麼型別。」

```
psql -d island_light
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

淑芬說：「`qty` 那一欄寫的是 `integer`，也就是整數。`item` 和 `supplier` 是 `text`，也就是文字。」

阿哲說：「對。欄位的型別在建立資料表時就決定了。再用 `pg_typeof` 直接問一次 `qty` 的型別。」

```
SELECT pg_typeof(qty) AS qty_type FROM purchase LIMIT 1;
```

```
 qty_type 
----------
 integer
(1 row)
```

老周說：「結果是 `integer`，和剛才看到的一樣。」

阿哲說：「`pg_typeof` 會告訴我們一個值是什麼型別。接下來看看引號裡的 12。」

```
SELECT '12' || '3' AS joined;
```

```
 joined 
--------
 123
(1 row)
```

淑芬說：「結果是 123，不是 15。」

阿哲說：「`||` 是把文字接起來的運算子。兩邊都放在引號裡，資料庫就把它們當成文字，前後接在一起，所以得到 123。如果先把 '12' 轉成整數，再加 3，結果就不一樣了。」

```
SELECT '12'::integer + 3 AS added;
```

```
 added 
-------
    15
(1 row)
```

老周說：「這次是 15，真的是相加。」

阿哲說：「`::integer` 就是把前面的值轉成整數。'12' 轉成整數 12 之後，加 3 得到 15。同樣寫在引號裡的 12，用 `||` 接起來是文字，轉成整數再相加就是數字。我們再看一次這幾個寫法各自是什麼型別。」

```
SELECT pg_typeof('12') AS quoted,
       pg_typeof('12'::text) AS as_text,
       pg_typeof('12'::integer) AS as_integer;
```

```
 quoted  | as_text | as_integer 
---------+---------+------------
 unknown | text    | integer
(1 row)
```

淑芬說：「只放在引號裡的 '12'，型別是 `unknown`。加上 `::text` 是 `text`，加上 `::integer` 是 `integer`。」

阿哲說：「`unknown` 表示這個引號裡的值還沒有決定型別，資料庫會看它旁邊的運算子來決定。放在 `||` 旁邊，就當成文字。如果寫成 '12' + 3，加號旁邊需要數字，引號裡的 12 也會被當成數字。所以引號裡的值本身還沒有定案，要看前後怎麼用，或者我們自己用轉換把它定下來。」

淑芬說：「那轉換有沒有別種寫法。」

```
SELECT CAST('28' AS integer) AS cast_word, '28'::integer AS cast_colon;
```

```
 cast_word | cast_colon 
-----------+------------
        28 |         28
(1 row)
```

老周說：「兩個結果都是 28。」

阿哲說：「`CAST('28' AS integer)` 和 `'28'::integer` 做的是同一件事，都是把文字轉成整數。`CAST` 是標準的寫法，`::` 是 PostgreSQL 比較簡短的寫法。兩個都可以用，這一篇後面多用 `::`。」

淑芬說：「反過來，也可以把整數轉成文字嗎。」

```
SELECT item, qty, qty::text AS qty_text FROM purchase ORDER BY item;
```

```
  item  | qty | qty_text 
--------+-----+----------
 咖啡豆 |  12 | 12
 攪拌棒 |  80 | 80
 糖包   |  30 | 30
 紙杯   |  40 | 40
 茶包   |  28 | 28
(5 rows)
```

老周說：「`qty` 和 `qty_text` 的內容看起來一樣，都是 12、80、30、40、28。不過 `qty` 靠右排，`qty_text` 靠左排。」

阿哲說：「`qty::text` 把整數的 `qty` 轉成文字。數字在畫面上靠右排，文字靠左排，所以從排列就能看出型別不同。內容沒有變，型別變了。」

老周說：「我剛才想把數量接兩次，直接寫 `qty || qty`，結果出錯。」

```
SELECT qty || qty FROM purchase;
```

```
ERROR:  operator does not exist: integer || integer
LINE 1: SELECT qty || qty FROM purchase;
                   ^
DETAIL:  No operator of that name accepts the given argument types.
HINT:  You might need to add explicit type casts.
```

淑芬說：「錯誤是 operator does not exist: integer || integer，下面還提示 You might need to add explicit type casts，意思是也許需要明確地轉換型別。」

阿哲說：「`||` 是接文字用的，兩邊都是整數時，資料庫找不到可以這樣用的 `||`。這一句沒有改到任何資料，出錯之後 psql 也還能繼續查詢。照提示，把兩邊都轉成文字再接。」

```
SELECT item, qty::text || qty::text AS twice FROM purchase ORDER BY item;
```

```
  item  | twice 
--------+-------
 咖啡豆 | 1212
 攪拌棒 | 8080
 糖包   | 3030
 紙杯   | 4040
 茶包   | 2828
(5 rows)
```

老周說：「這次接起來了，咖啡豆是 1212，茶包是 2828。」

阿哲說：「兩邊都先用 `::text` 轉成文字，`||` 就能把兩個文字接在一起。接起來的是文字，不是相加，所以 12 接 12 是 1212，不是 24。老周想要的 12 包，也可以這樣寫。」

```
SELECT item || ' ' || qty::text || ' 包' AS label FROM purchase ORDER BY item;
```

```
    label     
--------------
 咖啡豆 12 包
 攪拌棒 80 包
 糖包 30 包
 紙杯 40 包
 茶包 28 包
(5 rows)
```

淑芬說：「每一列都寫出品項、數量和包，例如咖啡豆 12 包、茶包 28 包。」

阿哲說：「`item` 本身就是文字，空格和『包』也是文字，中間的 `qty` 轉成文字之後，就可以一路接起來。這裡 `qty` 轉成文字，是為了讓型別清楚。如果數量要拿來計算，就保持整數，不要轉成文字。」

老周說：「日期也能這樣轉嗎。上一篇寫的是 `DATE '2026-12-28'`。」

```
SELECT '2026-12-28'::date AS day, CAST('2026-12-28' AS date) AS cast_day;
```

```
    day     |  cast_day  
------------+------------
 2026-12-28 | 2026-12-28
(1 row)
```

老周說：「兩個欄位都是 2026-12-28。」

阿哲說：「把日期寫成文字，再用 `::date` 或 `CAST(... AS date)` 轉成日期，結果一樣。轉成日期之後，就能做上一篇的日期計算。」

```
SELECT '2026-12-28'::date + 7 AS plus_7_days;
```

```
 plus_7_days 
-------------
 2027-01-04
(1 row)
```

淑芬說：「再過七天是 2027-01-04，和上一篇的結果相同。」

阿哲說：「對。文字先轉成日期，加上 7 就是往後七天。兩個寫成文字的日期，也都可以先轉成日期再相減。」

```
SELECT '2026-12-28'::date - '2026-12-01'::date AS days_between;
```

```
 days_between 
--------------
           27
(1 row)
```

老周說：「相差 27 天，也和上一篇一樣。」

阿哲說：「兩邊都用 `::date` 轉成日期，相減得到相差的天數。如果兩邊都明確寫成文字，就不能這樣相減。」

淑芬說：「如果文字的內容根本不是數字，轉成整數會怎樣。」

```
SELECT '二十八'::integer;
```

```
ERROR:  invalid input syntax for type integer: "二十八"
LINE 1: SELECT '二十八'::integer;
               ^
```

淑芬說：「出現錯誤，invalid input syntax for type integer: "二十八"。」

阿哲說：「轉換只是換型別，不會替我們翻譯內容。'二十八' 不是阿拉伯數字，所以不能轉成整數。這一句同樣沒有改到資料，後面可以繼續查詢。寫成 28 就可以轉。」

老周說：「有小數的數字，轉成整數會怎樣。」

```
SELECT 38.6::integer AS rounded_up, 38.4::integer AS rounded_down;
```

```
 rounded_up | rounded_down 
------------+--------------
         39 |           38
(1 row)
```

老周說：「38.6 變成 39，38.4 變成 38。」

阿哲說：「轉成整數時會四捨五入，不是直接把小數去掉。38.6 比較接近 39，所以是 39。38.4 比較接近 38，所以是 38。」

淑芬說：「我們看一下資料有沒有被動到。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「進貨仍然是五筆。」

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
```

老周說：「茶包仍然是 28。」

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

淑芬說：「進貨仍然是五筆，茶包仍然是 28，供應商仍然是三家。三個索引和兩個檢視也都還在。」

老周把這幾句寫在一起。「`pg_typeof` 可以看出一個值的型別。引號裡的值一開始是 `unknown`，會依照旁邊的運算子決定。`CAST(值 AS 型別)` 和 `值::型別` 都是轉換型別。明確寫成文字的值，要先轉成整數才能相加。整數要先轉成文字，才能用 `||` 接起來。文字轉成日期之後，可以加天數，也可以相減算天數。內容不是數字的文字，轉成整數會出錯。有小數的數字轉成整數時會四捨五入。」

下面是實際在終端機跑過的畫面。

![第三十八篇終端機畫面：把文字轉成數字，再轉成日期](/images/posts/pg-22-cast/terminal.png)
