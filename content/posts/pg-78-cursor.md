---
title: "用游標逐筆讀取查詢結果"
date: 2026-12-29T03:17:04+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "游標", "FETCH"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 ANALYZE 更新統計資料，這一篇用游標逐筆讀取查詢結果。阿哲先在交易外面宣告游標，出現只能在交易區塊裡宣告游標的錯誤。BEGIN 之後宣告 purchase_cur，查詢 purchase 並照品項排序。FETCH 2 讀到咖啡豆和攪拌棒，FETCH NEXT 讀到糖包，再 FETCH 2 讀到紙杯和茶包。FETCH BACKWARD 1 往回讀到紙杯，MOVE BACKWARD 1 只移動位置不列出資料，接著 FETCH NEXT 又讀到紙杯，FETCH ALL 讀出剩下的茶包，再 FETCH 一次得到 0 rows。CLOSE 關閉游標之後再讀取，出現游標不存在的錯誤，回到儲存點之後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 ANALYZE 更新統計資料](/posts/pg-77-analyze/)

# 用游標逐筆讀取查詢結果

淑芬說：「上一篇用 ANALYZE 更新統計資料。我在想，如果查詢結果很多，不想一次全部列出來，能不能先看幾筆，再接著看後面幾筆。」

阿哲說：「可以。PostgreSQL 有游標。先用 DECLARE 宣告一個游標，把一句查詢交給它，再用 FETCH 一次讀幾筆。游標會記住讀到哪裡，下一次 FETCH 就從上次停的地方繼續。」

老周說：「這樣和在查詢後面加 LIMIT 有什麼不同。」

阿哲說：「LIMIT 是在一句查詢裡限制列數。游標是在同一個交易裡，對同一份查詢結果一段一段往下讀，也可以往回讀，或只移動位置。今天在一個交易裡，用 purchase 照品項排序的結果，看 DECLARE、FETCH、MOVE 和 CLOSE。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。只讀這兩張表，不寫入，也不建立示範資料表。看完之後 ROLLBACK。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「提示是 island_light=>，最後是大於號。」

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

淑芬說：「五筆。照品項排序，依序是咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「先在交易外面宣告一個游標 outside_cur，看看會怎樣。」

```
DECLARE outside_cur CURSOR FOR SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
ERROR:  DECLARE CURSOR can only be used in transaction blocks
```

淑芬說：「失敗了。錯誤寫著 DECLARE CURSOR can only be used in transaction blocks，意思是宣告游標只能在交易區塊裡使用。提示還是 island_light=>，因為本來就不在交易裡。」

阿哲說：「所以等一下要先 BEGIN，再宣告游標。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「開始交易，提示變成 island_light=*>，多了一顆星號。」

```
DECLARE purchase_cur CURSOR FOR
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
DECLARE CURSOR
```

阿哲說：「宣告游標 purchase_cur，內容是剛才那一句查詢，照品項排序。這一句分成兩行輸入，第二行前面的提示是 island_light-*>，表示這一句還沒結束，而且還在交易裡面。顯示 DECLARE CURSOR。」

老周說：「宣告的時候沒有列出任何資料。」

阿哲說：「對。宣告游標只是把查詢準備好，並記住目前讀到哪裡。要讀資料，再用 FETCH。」

```
FETCH 2 FROM purchase_cur;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
(2 rows)
```

淑芬說：「兩筆，咖啡豆 12 和攪拌棒 80。就是排序後的第一筆和第二筆。」

```
FETCH NEXT FROM purchase_cur;
```

```
 item | qty | supplier 
------+-----+----------
 糖包 |  30 | 青山紙品
(1 row)
```

老周說：「一筆，糖包 30。接著剛才的位置往下讀。」

```
FETCH 2 FROM purchase_cur;
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  40 | 青山紙品
 茶包 |  28 | 山嵐茶行
(2 rows)
```

淑芬說：「兩筆，紙杯 40 和茶包 28。五筆都讀過了，每次都從上次停的地方繼續往下。」

```
FETCH BACKWARD 1 FROM purchase_cur;
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  40 | 青山紙品
(1 row)
```

老周說：「一筆，紙杯 40。」

阿哲說：「剛才最後讀到的是茶包，往回一筆就是它前面的紙杯。這個游標宣告時沒有寫 SCROLL 或 NO SCROLL，這次可以往回讀。」

```
MOVE BACKWARD 1 FROM purchase_cur;
```

```
MOVE 1
```

淑芬說：「顯示 MOVE 1，沒有列出資料。」

阿哲說：「MOVE 和 FETCH 很像，差別是 MOVE 只移動位置，不把資料列回來。顯示的 MOVE 1 表示移動了一筆。」

```
FETCH NEXT FROM purchase_cur;
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  40 | 青山紙品
(1 row)
```

老周說：「又是紙杯 40。」

阿哲說：「剛才往回讀到紙杯，再往回移動一筆，停在紙杯前面。所以往前讀下一筆，又讀到紙杯。」

```
FETCH ALL FROM purchase_cur;
```

```
 item | qty | supplier 
------+-----+----------
 茶包 |  28 | 山嵐茶行
(1 row)
```

淑芬說：「一筆，茶包 28。紙杯之後剩下的只有茶包。」

```
FETCH 1 FROM purchase_cur;
```

```
 item | qty | supplier 
------+-----+----------
(0 rows)
```

老周說：「0 rows，只有欄位名稱，沒有資料列。後面已經沒有資料了。」

```
CLOSE purchase_cur;
```

```
CLOSE CURSOR
```

阿哲說：「CLOSE purchase_cur，關閉游標。顯示 CLOSE CURSOR。」

```
SAVEPOINT before_closed;
```

```
SAVEPOINT
```

阿哲說：「看一個錯誤。先設一個儲存點 before_closed。」

```
FETCH 1 FROM purchase_cur;
```

```
ERROR:  cursor "purchase_cur" does not exist
```

淑芬說：「失敗了。錯誤寫著 cursor "purchase_cur" does not exist。提示變成 island_light=!>，表示交易裡有錯誤。」

```
ROLLBACK TO SAVEPOINT before_closed;
```

```
ROLLBACK
```

阿哲說：「回到儲存點，提示回到 island_light=*>，交易可以繼續。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「今天只讀資料，沒有寫入。最後還是用 ROLLBACK 結束交易。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只剩 purchase 和 vendor。」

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

淑芬說：「進貨仍是五筆，順序和內容都和開始時一樣。」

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

老周說：「供應商仍是三家。」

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

阿哲說：「purchase 的欄位沒有變，索引仍是 purchase_qty_idx 和 purchase_supplier_idx，外鍵仍指向 vendor。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「擴充仍只有 plpgsql。」

阿哲說：「好。今天看到用游標逐筆讀取查詢結果。在交易外面宣告游標，錯誤寫著只能在交易區塊裡使用。BEGIN 之後宣告 purchase_cur，FETCH 2 讀到咖啡豆和攪拌棒，FETCH NEXT 讀到糖包，再 FETCH 2 讀到紙杯和茶包。FETCH BACKWARD 1 往回讀到紙杯，MOVE BACKWARD 1 顯示 MOVE 1，沒有列出資料，接著 FETCH NEXT 又讀到紙杯。FETCH ALL 讀出剩下的茶包，再 FETCH 1 得到 0 rows。CLOSE 關閉游標之後再讀取，錯誤寫著游標不存在，回到儲存點後繼續。最後 ROLLBACK，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十四篇終端機畫面：用游標逐筆讀取查詢結果](/images/posts/pg-78-cursor/terminal.png)
