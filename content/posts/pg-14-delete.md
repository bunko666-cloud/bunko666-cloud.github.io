---
title: "在交易裡刪掉資料，再撤回"
date: 2026-12-28T22:21:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "DELETE", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想先刪掉一筆進貨看看，又怕刪錯找不回來。阿哲把 DELETE 放在交易裡，刪完看剩下什麼，再用 ROLLBACK 撤回，也看到刪除供應商被外鍵擋住，以及用 RETURNING 列出刪掉的那一筆。"
---

上一篇：[用 CASE 把數量分成幾類](/posts/pg-13-case/)

# 在交易裡刪掉資料，再撤回

淑芬翻著進貨的紀錄。

「有一筆咖啡豆，我想先把它拿掉看看。」她說。「可是刪掉以後，如果發現不該刪，還拿得回來嗎。」

老周說：「帳上刪錯一行，最麻煩的就是找不回來。最好先刪刪看，看清楚剩下什麼，再決定要不要真的刪。」

阿哲說：「可以。`DELETE` 是把符合條件的資料刪掉。把它放在交易裡，先用 `BEGIN` 開始，刪完看一下，不想留下就用 `ROLLBACK` 撤回。第二十四篇改資料的時候，也是這樣先改看看。」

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

阿哲說：「進貨還是這五筆。先開始一個交易，再刪掉咖啡豆。」

```
BEGIN;
```

```
BEGIN
```

```
DELETE FROM purchase WHERE item = '咖啡豆';
```

```
DELETE 1
```

淑芬說：「`DELETE FROM purchase` 是從進貨這張表刪。`WHERE item = '咖啡豆'` 只挑出品名是咖啡豆的那一筆。`DELETE 1` 表示刪掉了 1 筆。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(4 rows)
```

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     4
(1 row)
```

老周說：「咖啡豆不見了，剩下攪拌棒、糖包、紙杯、茶包，一共 4 筆。提示字變成 `island_light=*>`，表示現在還在交易裡。」

```
ROLLBACK;
```

```
ROLLBACK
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

阿哲說：「`ROLLBACK` 把這個交易撤回，剛才刪掉的咖啡豆又回來了，進貨回到 5 筆。提示字也回到 `island_light=>`。」

淑芬說：「如果條件不只挑一筆，會一次刪掉好幾筆嗎。」

```
BEGIN;
```

```
BEGIN
```

```
DELETE FROM purchase WHERE qty < 30;
```

```
DELETE 2
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

老周說：「`WHERE qty < 30` 是數量小於 30 的都刪。咖啡豆 12 和茶包 28 都小於 30，所以 `DELETE 2`，一次刪掉 2 筆。糖包剛好 30，沒有小於 30，所以還在。剩下攪拌棒 80、糖包 30、紙杯 40。」

```
ROLLBACK;
```

```
ROLLBACK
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

阿哲說：「撤回之後，五筆都回來了，咖啡豆 12 和茶包 28 也在。」

淑芬說：「那供應商那張表呢。如果我想刪掉青山紙品。」

```
BEGIN;
```

```
BEGIN
```

```
DELETE FROM vendor WHERE name = '青山紙品';
```

```
ERROR:  update or delete on table "vendor" violates foreign key constraint "purchase_supplier_fkey" on table "purchase"
DETAIL:  Key (name)=(青山紙品) is still referenced from table "purchase".
```

老周說：「這一句沒有刪成功。第二十三篇替兩張表加上的規則還在。青山紙品在進貨裡還有攪拌棒、糖包、紙杯，所以外鍵 `purchase_supplier_fkey` 擋住了這次刪除。`DETAIL` 那一行說，青山紙品還被進貨這張表引用著。」

```
SELECT count(*) FROM vendor;
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

阿哲說：「出錯之後，提示字變成 `island_light=!>`。這個交易已經中止，後面的句子會被忽略，要先結束這個交易。」

```
ROLLBACK;
```

```
ROLLBACK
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

淑芬說：「`ROLLBACK` 結束了這個中止的交易。供應商還是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

「刪掉的時候，能不能順便看到刪掉的是哪一筆。」老周說。

```
BEGIN;
```

```
BEGIN
```

```
DELETE FROM purchase WHERE item = '咖啡豆' RETURNING item, qty, supplier;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
(1 row)

DELETE 1
```

阿哲說：「`RETURNING item, qty, supplier` 會把刪掉的那一筆列出來。這裡看到咖啡豆、12、山嵐茶行，下面再顯示 `DELETE 1`。刪之前不用另外先查一次，也能知道刪掉的是什麼。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     4
(1 row)
```

淑芬說：「在這個交易裡，咖啡豆已經刪掉了，所以是 4 筆。」

```
ROLLBACK;
```

```
ROLLBACK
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

淑芬把這幾句寫在一起。「`DELETE FROM` 加上 `WHERE`，刪掉符合條件的資料。`DELETE 1` 或 `DELETE 2` 是這一句刪掉的筆數。`RETURNING` 會把刪掉的資料列出來。還有進貨引用的供應商，刪除會被外鍵擋住。交易裡出了錯，就用 `ROLLBACK` 結束。」

老周說：「這幾次刪除都在交易裡，最後都用 `ROLLBACK` 撤回，沒有一次留下。進貨仍然是五筆，茶包仍然是 28，供應商仍然是三家，兩個檢視也都還在。」

下面是實際在終端機跑過的畫面。

![第三十篇終端機畫面：在交易裡刪掉資料，再撤回](/images/posts/pg-14-delete/terminal.png)
