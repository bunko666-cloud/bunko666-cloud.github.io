---
title: "替數量加上不能是負數的規則"
date: 2026-12-28T22:58:38+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "CHECK", "限制條件"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬發現數量欄位可以寫進負數，老周擔心帳上出現負的進貨。阿哲在交易裡替 purchase 的 qty 加上 CHECK 限制，試了數量 10 和 0 可以寫入，數量 -1 和把茶包改成 -3 都被擋下，出錯後用 SAVEPOINT 退回那一段，最後 ROLLBACK，限制和試寫的資料都沒有留下。"
---

上一篇：[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)

# 替數量加上不能是負數的規則

淑芬拿著一張便條走過來。

「我剛剛在想一件事。進貨的數量，如果有人不小心寫成負數，資料庫會收下來嗎。」

老周說：「帳上要是出現負的進貨，月底對帳就麻煩了。數量最少也該是 0，不該是負數。」

阿哲說：「可以替數量加上一條規則，讓資料庫自己擋下負數。這種規則叫 CHECK 限制。今天我們先在交易裡加上去試看看，試完再撤回，不留下這條規則。我們先進到 `island_light`，看看 `purchase` 現在有哪些限制。」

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

淑芬說：「下面有兩個索引，還有一個外鍵，要求供應商必須在供應商表裡。沒有看到 CHECK。」

阿哲說：「對，現在數量還沒有這種規則。我們先開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「提示從 `island_light=>` 變成了 `island_light=*>`，中間多了一個星號，表示現在在交易裡。」

```
ALTER TABLE purchase ADD CONSTRAINT purchase_qty_nonnegative CHECK (qty >= 0);
```

```
ALTER TABLE
```

阿哲說：「`ADD CONSTRAINT` 是加上限制，後面替它取名字 `purchase_qty_nonnegative`。`CHECK (qty >= 0)` 表示每一列的 `qty` 都要大於或等於 0。再用 `\d purchase` 看一次。」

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
Check constraints:
    "purchase_qty_nonnegative" CHECK (qty >= 0)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

淑芬說：「多了一段 Check constraints，寫著 `purchase_qty_nonnegative` 和 `CHECK (qty >= 0)`。」

阿哲說：「規則加上去了。先寫一筆正常的進貨，杯蓋 10 個，供應商是港口杯行。」

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯蓋', 10, '港口杯行');
```

```
INSERT 0 1
```

老周說：「寫進去了。那數量剛好是 0 呢？」

阿哲說：「條件是大於或等於 0，所以 0 應該也可以。我們寫一筆試用品，數量 0。」

```
INSERT INTO purchase (item, qty, supplier) VALUES ('試用品', 0, '青山紙品');
```

```
INSERT 0 1
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 杯蓋   |  10 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
 試用品 |   0 | 青山紙品
(7 rows)
```

淑芬說：「現在是七筆，杯蓋是 10，試用品是 0，兩筆都在。」

阿哲說：「接下來要試負數。出錯之後，交易會停在出錯的狀態，後面的指令都不能用，要退回才能繼續。所以先記一個位置，出錯時只退回這個位置之後的部分。」

```
SAVEPOINT before_bad;
```

```
SAVEPOINT
```

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯墊', -1, '港口杯行');
```

```
ERROR:  new row for relation "purchase" violates check constraint "purchase_qty_nonnegative"
DETAIL:  Failing row contains (杯墊, -1, 港口杯行).
```

老周說：「被擋下來了。錯誤訊息說這一列違反了 `purchase_qty_nonnegative` 這條 CHECK 限制，下面還寫出那一列是杯墊、-1、港口杯行。」

淑芬說：「提示也變了，星號變成了驚嘆號。」

阿哲說：「`island_light=!>` 表示交易已經因為錯誤停住了。我們故意再查一次，看看會怎樣。」

```
SELECT count(*) FROM purchase;
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

老周說：「這句查詢本身沒有問題，可是也被拒絕了。訊息說交易已經中止，在交易結束之前，後面的指令都會被忽略。」

阿哲說：「所以要退回到剛才記的位置。」

```
ROLLBACK TO SAVEPOINT before_bad;
```

```
ROLLBACK
```

淑芬說：「提示又回到 `island_light=*>`，可以繼續了。」

阿哲說：「新增會被擋，修改也會被擋。我們試著把茶包的數量改成 -3。」

```
UPDATE purchase SET qty = -3 WHERE item = '茶包';
```

```
ERROR:  new row for relation "purchase" violates check constraint "purchase_qty_nonnegative"
DETAIL:  Failing row contains (茶包, -3, 山嵐茶行).
```

老周說：「修改也被擋下來了，那一列寫的是茶包、-3、山嵐茶行。提示又變成了驚嘆號。」

```
ROLLBACK TO SAVEPOINT before_bad;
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
 杯蓋   |  10 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
 試用品 |   0 | 青山紙品
(7 rows)
```

淑芬說：「還是七筆，茶包仍然是 28，杯墊沒有寫進去。」

阿哲說：「試完了。今天只是看看這條規則怎麼運作，所以把整個交易撤回。」

```
ROLLBACK;
```

```
ROLLBACK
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

老周說：「Check constraints 那一段不見了，規則跟著交易一起撤回了。兩個索引和外鍵都還在。」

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

淑芬說：「杯蓋和試用品也跟著撤回了，進貨回到五筆。」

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

老周說：「供應商仍然是三家，三個索引和兩個檢視也都還在。」

淑芬把這幾句寫在一起。「`ALTER TABLE 資料表 ADD CONSTRAINT 名字 CHECK (條件)` 可以替欄位加上規則。`CHECK (qty >= 0)` 讓數量不能是負數，0 可以。加上之後，新增和修改都會檢查，不符合的會被擋下，並指出是哪一條限制。在交易裡出錯後，交易會停住，要退回才能繼續。先用 `SAVEPOINT` 記位置，出錯後用 `ROLLBACK TO SAVEPOINT` 只退回那一段。最後用 `ROLLBACK` 撤回整個交易，加上的限制和試寫的資料都不會留下。」

下面是實際在終端機跑過的畫面。

![第三十九篇終端機畫面：替數量加上不能是負數的規則](/images/posts/pg-23-check/terminal.png)
