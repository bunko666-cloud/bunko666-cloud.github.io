---
title: "寫入或修改之後，把結果直接拿回來"
date: 2026-12-28T23:12:33+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "RETURNING", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬寫入一筆進貨後，想馬上看到資料庫實際存下的內容。阿哲在交易裡示範 INSERT、UPDATE、DELETE 加上 RETURNING，讓寫入、修改、刪除的那一列直接回傳，也用 RETURNING 星號拿回整列，最後 ROLLBACK，練習用的資料沒有改變。"
---

上一篇：[替數量加上不能是負數的規則](/posts/pg-23-check/)

# 寫入或修改之後，把結果直接拿回來

淑芬剛寫完一筆進貨，轉頭問阿哲。

「我寫進去之後，畫面只回了一行 INSERT 0 1。我想知道資料庫實際存下的是什麼，還要再查一次嗎。」

阿哲說：「可以不用再查。在寫入、修改或刪除的句子後面加上 RETURNING，資料庫就會把剛剛動到的那一列直接拿回來。」

老周說：「這樣好。改完帳馬上看到改完的數字，不用自己再翻一次。」

阿哲說：「今天我們在交易裡試新增、修改、刪除三種，最後撤回，資料不會改變。我們先進到 `island_light`，看看 `purchase` 現在的內容。」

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

淑芬說：「五筆，茶包是 28。」

阿哲說：「先開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「提示變成了 `island_light=*>`，表示現在在交易裡。」

阿哲說：「先新增一筆杯蓋，數量 10，供應商是港口杯行。句子最後加上 `RETURNING item, qty, supplier`。」

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯蓋', 10, '港口杯行') RETURNING item, qty, supplier;
```

```
 item | qty | supplier 
------+-----+----------
 杯蓋 |  10 | 港口杯行
(1 row)

INSERT 0 1
```

淑芬說：「這次多了一張小表，寫著杯蓋、10、港口杯行，下面才是 INSERT 0 1。」

阿哲說：「對，RETURNING 後面寫哪些欄位，就拿回哪些欄位。港口杯行在供應商表裡有登記，所以這一筆可以寫入。」

老周說：「接下來改一筆看看。」

阿哲說：「茶包原本是 28，我們把它加 2，並用 RETURNING 拿回品項和新的數量。」

```
UPDATE purchase SET qty = qty + 2 WHERE item = '茶包' RETURNING item, qty;
```

```
 item | qty 
------+-----
 茶包 |  30
(1 row)

UPDATE 1
```

淑芬說：「回傳的是茶包 30，是改完之後的數量。」

阿哲說：「是的，UPDATE 的 RETURNING 拿回來的是修改後的那一列。下面的 UPDATE 1 表示改了一列。」

老周說：「刪除也能這樣拿回來嗎。」

阿哲說：「可以。我們把剛才新增的杯蓋刪掉，並拿回被刪掉的那一列。」

```
DELETE FROM purchase WHERE item = '杯蓋' RETURNING item, qty, supplier;
```

```
 item | qty | supplier 
------+-----+----------
 杯蓋 |  10 | 港口杯行
(1 row)

DELETE 1
```

淑芬說：「刪掉的杯蓋、10、港口杯行也列出來了。」

阿哲說：「刪除之後，那一列已經不在表裡，可是 RETURNING 還是把刪掉之前的內容拿回來，方便確認刪掉的是哪一筆。」

老周說：「RETURNING 後面一定要一個一個寫欄位嗎。」

阿哲說：「不一定。寫一個星號，就會拿回整列的所有欄位。我們把紙杯的數量加 5，用 `RETURNING *` 看看。」

```
UPDATE purchase SET qty = qty + 5 WHERE item = '紙杯' RETURNING *;
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  45 | 青山紙品
(1 row)

UPDATE 1
```

淑芬說：「三個欄位都回來了，紙杯從 40 變成 45，供應商是青山紙品。」

阿哲說：「`purchase` 只有品項、數量、供應商三個欄位，所以星號拿回這三欄。再看一次交易裡的內容。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  45 | 青山紙品
 茶包   |  30 | 山嵐茶行
(5 rows)
```

老周說：「杯蓋已經刪掉了，所以還是五筆。茶包是 30，紙杯是 45。」

阿哲說：「這些都是練習，我們撤回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 `island_light=>`，交易結束了。看看資料有沒有回到原來的樣子。」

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

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
```

老周說：「進貨回到五筆，茶包回到 28，紙杯也回到 40。」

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

淑芬說：「供應商仍然是三家，三個索引和兩個檢視都還在，`purchase` 也沒有多出限制。」

阿哲把這幾句寫在一起。「在 `INSERT`、`UPDATE`、`DELETE` 的最後加上 `RETURNING` 和欄位名稱，資料庫就會把動到的那一列直接拿回來。`INSERT` 拿回寫入的內容，`UPDATE` 拿回修改後的內容，`DELETE` 拿回被刪掉的內容。`RETURNING *` 會拿回整列的所有欄位。這次都在交易裡做，最後用 `ROLLBACK` 撤回，練習用的資料沒有改變。」

下面是實際在終端機跑過的畫面。

![第四十篇終端機畫面：寫入或修改之後，把結果直接拿回來](/images/posts/pg-24-returning/terminal.png)
