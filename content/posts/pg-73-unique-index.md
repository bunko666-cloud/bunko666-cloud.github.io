---
title: "用唯一索引避免重複的值"
date: 2026-12-29T02:51:15+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "唯一索引", "唯一限制", "索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 GiST 索引支援範圍查詢，這一篇用唯一索引避免重複的值。阿哲在交易裡建立示範資料表 item_code，寫入 5 筆。表裡已經有兩筆相同的 sku 時，CREATE UNIQUE INDEX 失敗，DETAIL 寫著 is duplicated。退回重複的那一筆後，唯一索引建立成功，列出索引時看得到它，查看資料表時顯示 UNIQUE, btree (sku)，sku 這一欄沒有變成 not null。寫入重複的 sku 會被擋下來，錯誤寫著 duplicate key value violates unique constraint。一般的唯一索引寫入兩筆 sku 是 NULL 的資料都成功。加上 NULLS NOT DISTINCT 的唯一索引，在已有兩筆 NULL 時建不起來；只剩一筆 NULL 後建立成功，再寫入一筆 NULL 就被擋下來。在 barcode 上加上唯一限制後，查看資料表時顯示 UNIQUE CONSTRAINT, btree (barcode)。替 code_id 加上主鍵後，code_id 變成 not null。pg_constraint 裡有唯一限制和主鍵，沒有直接建立的唯一索引。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 GiST 索引支援範圍查詢](/posts/pg-72-gist-range/)

# 用唯一索引避免重複的值

淑芬說：「上一篇用 GiST 索引支援範圍查詢。第二十三篇替 vendor 加上主鍵，同一家供應商就不能寫兩次。如果有一張表，某一欄不能重複，但那一欄不是主鍵，或者同一張表有好幾欄都各自不能重複，可以怎麼做。」

阿哲說：「可以建立唯一索引。CREATE UNIQUE INDEX 建好之後，這一欄就不能寫入重複的值。一張表只能有一個主鍵，唯一索引則可以建立好幾個。」

老周說：「第六十八篇也用過 CREATE UNIQUE INDEX，後面加了 WHERE，只檢查數量三十以上的列。那一次是部分唯一索引。」

阿哲說：「對。今天看的是沒有 WHERE 的唯一索引，整欄都不能重複。也會看資料表裡已經有重複值時建不建得起來，還有 NULL 的情況。最後把唯一索引、唯一限制和主鍵放在一起比較，看看查看資料表時各自怎麼顯示。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表、索引和限制都在交易裡建立，看完之後 ROLLBACK。」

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

淑芬說：「五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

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

```
BEGIN;
```

```
BEGIN
```

淑芬說：「開始交易了，提示變成 island_light=*>。」

```
CREATE TABLE item_code (code_id integer, sku text, item text, supplier text, barcode text);
```

```
CREATE TABLE
```

阿哲說：「建立示範資料表 item_code，放品項的編號。code_id 是流水號，sku 是品項編號，item 是品項，supplier 是供應商，barcode 是條碼。這張表先不設主鍵。」

```
INSERT INTO item_code VALUES (1, 'SL-001', '咖啡豆', '山嵐茶行', '4710001'), (2, 'SL-002', '茶包', '山嵐茶行', '4710002'),
  (3, 'QS-001', '攪拌棒', '青山紙品', '4710003'), (4, 'QS-002', '糖包', '青山紙品', NULL), (5, 'QS-003', '紙杯', '青山紙品', NULL);
```

```
INSERT 0 5
```

阿哲說：「寫入 5 筆。這一句分成兩行輸入，第二行前面的提示是 island_light-*>，表示這一句還沒結束。糖包和紙杯的 barcode 先寫 NULL，表示還沒有條碼。」

```
SELECT code_id, sku, item, supplier, barcode FROM item_code ORDER BY code_id;
```

```
 code_id |  sku   |  item  | supplier | barcode 
---------+--------+--------+----------+---------
       1 | SL-001 | 咖啡豆 | 山嵐茶行 | 4710001
       2 | SL-002 | 茶包   | 山嵐茶行 | 4710002
       3 | QS-001 | 攪拌棒 | 青山紙品 | 4710003
       4 | QS-002 | 糖包   | 青山紙品 | 
       5 | QS-003 | 紙杯   | 青山紙品 | 
(5 rows)
```

淑芬說：「五筆。sku 是 SL-001、SL-002、QS-001、QS-002、QS-003，都沒有重複。糖包和紙杯的 barcode 是空白的。」

```
SAVEPOINT before_existing_dup;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點 before_existing_dup，看看資料表裡已經有重複的值時，唯一索引建不建得起來。」

```
INSERT INTO item_code VALUES (6, 'SL-002', '濾紙', '山嵐茶行', '4710006');
```

```
INSERT 0 1
```

老周說：「又放了一筆 SL-002，和茶包那一筆的 sku 一樣。現在表裡有兩筆 SL-002。」

```
CREATE UNIQUE INDEX item_code_sku_uidx ON item_code (sku);
```

```
ERROR:  could not create unique index "item_code_sku_uidx"
DETAIL:  Key (sku)=(SL-002) is duplicated.
```

淑芬說：「出現錯誤，could not create unique index item_code_sku_uidx，下面的 DETAIL 寫著 Key (sku)=(SL-002) is duplicated。」

阿哲說：「對。資料表裡已經有重複的 sku，唯一索引就建不起來。唯一索引不只擋之後寫進來的重複值，建立的時候也會先檢查現有的資料。」

老周說：「提示變成 island_light=!>，表示交易裡剛剛有錯誤。」

```
ROLLBACK TO SAVEPOINT before_existing_dup;
```

```
ROLLBACK
```

老周說：「回到儲存點，剛剛多放的那筆 SL-002 退掉了，提示也回到 island_light=*>。」

```
SELECT count(*) FROM item_code;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「回到 5 筆。」

```
CREATE UNIQUE INDEX item_code_sku_uidx ON item_code (sku);
```

```
CREATE INDEX
```

阿哲說：「現在 sku 沒有重複，再建立一次唯一索引 item_code_sku_uidx，這次成功了，顯示 CREATE INDEX。」

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |   Table   
--------+-----------------------+-------+-------+-----------
 public | item_code_sku_uidx    | index | box   | item_code
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(4 rows)
```

淑芬說：「四個索引。除了原本的三個，多了 item_code 的 item_code_sku_uidx。」

```
\d item_code
```

```
              Table "public.item_code"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 code_id  | integer |           |          | 
 sku      | text    |           |          | 
 item     | text    |           |          | 
 supplier | text    |           |          | 
 barcode  | text    |           |          | 
Indexes:
    "item_code_sku_uidx" UNIQUE, btree (sku)
```

老周說：「\d item_code 底下的 Indexes 寫著 item_code_sku_uidx 是 UNIQUE, btree (sku)。UNIQUE 表示這是唯一索引。」

阿哲說：「注意 sku 這一欄的 Nullable 還是空白，沒有變成 not null。第二十三篇替 vendor 加上主鍵之後，name 那一欄變成 not null。唯一索引不會要求這一欄一定要有值，這是它和主鍵不同的地方之一。」

```
SAVEPOINT before_dup;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點 before_dup，再故意寫入一筆重複的 sku。」

```
INSERT INTO item_code VALUES (6, 'SL-001', '濾紙', '山嵐茶行', '4710006');
```

```
ERROR:  duplicate key value violates unique constraint "item_code_sku_uidx"
DETAIL:  Key (sku)=(SL-001) already exists.
```

淑芬說：「出現錯誤，duplicate key value violates unique constraint item_code_sku_uidx，DETAIL 寫著 Key (sku)=(SL-001) already exists。」

阿哲說：「錯誤訊息裡寫的是 unique constraint，雖然我們建立的是唯一索引。PostgreSQL 用唯一索引來執行這個檢查，所以訊息這樣寫。」

```
ROLLBACK TO SAVEPOINT before_dup;
```

```
ROLLBACK
```

老周說：「回到儲存點，提示又變回 island_light=*>。」

```
INSERT INTO item_code VALUES (6, 'GK-001', '濾紙', '港口杯行', '4710006');
```

```
INSERT 0 1
```

阿哲說：「換一個沒有出現過的 sku，GK-001，就寫得進去，顯示 INSERT 0 1。」

```
INSERT INTO item_code VALUES (7, NULL, '奶精', '港口杯行', NULL), (8, NULL, '杯蓋', '港口杯行', NULL);
```

```
INSERT 0 2
```

淑芬說：「再寫入兩筆，奶精和杯蓋，sku 都是 NULL。顯示 INSERT 0 2，兩筆都寫進去了。」

```
SELECT code_id, sku, item, supplier FROM item_code WHERE sku IS NULL ORDER BY code_id;
```

```
 code_id | sku | item | supplier 
---------+-----+------+----------
       7 |     | 奶精 | 港口杯行
       8 |     | 杯蓋 | 港口杯行
(2 rows)
```

老周說：「兩筆的 sku 都是空白的。」

```
SELECT count(*) AS rows, count(sku) AS sku_filled FROM item_code;
```

```
 rows | sku_filled 
------+------------
    8 |          6
(1 row)
```

阿哲說：「一共 8 筆，count(sku) 只算 sku 有值的，是 6 筆，所以有 2 筆 sku 是 NULL。」

淑芬說：「同一個 NULL 出現了兩次，唯一索引沒有擋下來。」

阿哲說：「對。PostgreSQL 預設把 NULL 當成彼此不同的值，所以一般的唯一索引可以有很多筆 NULL。如果業務上規定品項編號還沒填的也只能有一筆，就要另外處理。」

```
SAVEPOINT before_nulls_not_distinct;
```

```
SAVEPOINT
```

阿哲說：「PostgreSQL 可以在唯一索引後面加上 NULLS NOT DISTINCT，把 NULL 當成相同的值。先設一個儲存點 before_nulls_not_distinct，試著建立。」

```
CREATE UNIQUE INDEX item_code_sku_nnd ON item_code (sku) NULLS NOT DISTINCT;
```

```
ERROR:  could not create unique index "item_code_sku_nnd"
DETAIL:  Key (sku)=(null) is duplicated.
```

老周說：「出現錯誤，could not create unique index item_code_sku_nnd，DETAIL 寫著 Key (sku)=(null) is duplicated。」

阿哲說：「因為表裡已經有兩筆 sku 是 NULL，加上 NULLS NOT DISTINCT 之後，這兩筆就算重複，所以索引建不起來。」

```
ROLLBACK TO SAVEPOINT before_nulls_not_distinct;
```

```
ROLLBACK
```

淑芬說：「回到儲存點。」

```
DELETE FROM item_code WHERE code_id = 8;
```

```
DELETE 1
```

阿哲說：「刪掉 code_id 是 8 的杯蓋，只留下一筆 sku 是 NULL 的奶精。」

```
CREATE UNIQUE INDEX item_code_sku_nnd ON item_code (sku) NULLS NOT DISTINCT;
```

```
CREATE INDEX
```

阿哲說：「再建立一次 NULLS NOT DISTINCT 的唯一索引，這次顯示 CREATE INDEX。」

```
\d item_code
```

```
              Table "public.item_code"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 code_id  | integer |           |          | 
 sku      | text    |           |          | 
 item     | text    |           |          | 
 supplier | text    |           |          | 
 barcode  | text    |           |          | 
Indexes:
    "item_code_sku_nnd" UNIQUE, btree (sku) NULLS NOT DISTINCT
    "item_code_sku_uidx" UNIQUE, btree (sku)
```

淑芬說：「Indexes 多了一行 item_code_sku_nnd，後面寫著 UNIQUE, btree (sku) NULLS NOT DISTINCT。」

```
SAVEPOINT before_second_null;
```

```
SAVEPOINT
```

老周說：「設儲存點 before_second_null，再寫入一筆 sku 是 NULL 的杯蓋。」

```
INSERT INTO item_code VALUES (8, NULL, '杯蓋', '港口杯行', NULL);
```

```
ERROR:  duplicate key value violates unique constraint "item_code_sku_nnd"
DETAIL:  Key (sku)=(null) already exists.
```

淑芬說：「這次被擋下來了，duplicate key value violates unique constraint item_code_sku_nnd，DETAIL 寫著 Key (sku)=(null) already exists。」

阿哲說：「加上 NULLS NOT DISTINCT 之後，第二筆 NULL 就不能寫入了。這和剛剛一般唯一索引允許兩筆 NULL 的結果不一樣。」

```
ROLLBACK TO SAVEPOINT before_second_null;
```

```
ROLLBACK
```

老周說：「回到儲存點。」

```
DROP INDEX item_code_sku_nnd;
```

```
DROP INDEX
```

阿哲說：「把 item_code_sku_nnd 刪掉，接下來比較唯一索引和唯一限制。」

```
ALTER TABLE item_code ADD CONSTRAINT item_code_barcode_key UNIQUE (barcode);
```

```
ALTER TABLE
```

阿哲說：「在 barcode 上加上唯一限制，用 ALTER TABLE item_code ADD CONSTRAINT item_code_barcode_key UNIQUE (barcode)。」

```
\d item_code
```

```
              Table "public.item_code"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 code_id  | integer |           |          | 
 sku      | text    |           |          | 
 item     | text    |           |          | 
 supplier | text    |           |          | 
 barcode  | text    |           |          | 
Indexes:
    "item_code_barcode_key" UNIQUE CONSTRAINT, btree (barcode)
    "item_code_sku_uidx" UNIQUE, btree (sku)
```

淑芬說：「Indexes 裡，item_code_barcode_key 寫著 UNIQUE CONSTRAINT, btree (barcode)，item_code_sku_uidx 寫著 UNIQUE, btree (sku)。」

老周說：「一個多了 CONSTRAINT 這個字。」

阿哲說：「對。加上唯一限制時，PostgreSQL 會替它建立一個唯一索引，\d 會把這個索引標成 UNIQUE CONSTRAINT。直接用 CREATE UNIQUE INDEX 建立的唯一索引，只寫 UNIQUE。兩者都會擋重複的值，差別在於唯一限制是資料表上的限制，記在系統的限制資料裡，唯一索引則只是索引。」

```
SAVEPOINT before_dup_barcode;
```

```
SAVEPOINT
```

阿哲說：「設儲存點 before_dup_barcode，寫入一筆 barcode 是 4710003 的杯蓋。4710003 已經是攪拌棒的條碼。」

```
INSERT INTO item_code VALUES (8, 'GK-002', '杯蓋', '港口杯行', '4710003');
```

```
ERROR:  duplicate key value violates unique constraint "item_code_barcode_key"
DETAIL:  Key (barcode)=(4710003) already exists.
```

老周說：「被擋下來了，duplicate key value violates unique constraint item_code_barcode_key，DETAIL 寫著 Key (barcode)=(4710003) already exists。」

```
ROLLBACK TO SAVEPOINT before_dup_barcode;
```

```
ROLLBACK
```

淑芬說：「回到儲存點。」

```
ALTER TABLE item_code ADD PRIMARY KEY (code_id);
```

```
ALTER TABLE
```

阿哲說：「再替 code_id 加上主鍵，和唯一索引放在同一張表裡比較。」

```
\d item_code
```

```
              Table "public.item_code"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 code_id  | integer |           | not null | 
 sku      | text    |           |          | 
 item     | text    |           |          | 
 supplier | text    |           |          | 
 barcode  | text    |           |          | 
Indexes:
    "item_code_pkey" PRIMARY KEY, btree (code_id)
    "item_code_barcode_key" UNIQUE CONSTRAINT, btree (barcode)
    "item_code_sku_uidx" UNIQUE, btree (sku)
```

淑芬說：「多了一行 item_code_pkey，寫著 PRIMARY KEY, btree (code_id)。code_id 的 Nullable 變成 not null。」

阿哲說：「主鍵也是靠唯一索引做到不重複，但它另外要求這一欄不能是 NULL，而且一張表只能有一個主鍵。唯一索引可以在同一張表上建立好幾個，像這裡 sku 和 barcode 各有一個。」

```
SELECT conname, contype FROM pg_constraint WHERE conrelid = 'item_code'::regclass ORDER BY conname;
```

```
          conname           | contype 
----------------------------+---------
 item_code_barcode_key      | u
 item_code_code_id_not_null | n
 item_code_pkey             | p
(3 rows)
```

老周說：「pg_constraint 列出三筆。item_code_barcode_key 的 contype 是 u，表示唯一限制。item_code_pkey 的 contype 是 p，表示主鍵。還有 item_code_code_id_not_null，contype 是 n，這是主鍵帶出來的 not null。」

阿哲說：「item_code_sku_uidx 沒有出現在這裡。直接建立的唯一索引不是限制，所以不會記在 pg_constraint 裡。」

```
SELECT indexrelid::regclass AS index_name, indisunique, indisprimary FROM pg_index WHERE indrelid = 'item_code'::regclass ORDER BY 1;
```

```
      index_name       | indisunique | indisprimary 
-----------------------+-------------+--------------
 item_code_sku_uidx    | t           | f
 item_code_barcode_key | t           | f
 item_code_pkey        | t           | t
(3 rows)
```

淑芬說：「pg_index 列出三個索引，indisunique 都是 t，表示三個都是唯一的。只有 item_code_pkey 的 indisprimary 是 t。」

阿哲說：「所以主鍵、唯一限制和唯一索引，底層都有一個唯一索引。差別在於有沒有記成限制，以及是不是主鍵。」

```
SELECT code_id, sku, item, supplier, barcode FROM item_code ORDER BY code_id;
```

```
 code_id |  sku   |  item  | supplier | barcode 
---------+--------+--------+----------+---------
       1 | SL-001 | 咖啡豆 | 山嵐茶行 | 4710001
       2 | SL-002 | 茶包   | 山嵐茶行 | 4710002
       3 | QS-001 | 攪拌棒 | 青山紙品 | 4710003
       4 | QS-002 | 糖包   | 青山紙品 | 
       5 | QS-003 | 紙杯   | 青山紙品 | 
       6 | GK-001 | 濾紙   | 港口杯行 | 4710006
       7 |        | 奶精   | 港口杯行 | 
(7 rows)
```

老周說：「最後看一下示範資料表，7 筆。奶精那一筆的 sku 是空白的，糖包、紙杯和奶精的 barcode 也是空白的。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，item_code 和上面的索引、限制都退回。」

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

淑芬說：「進貨仍是五筆。」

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
\dm
```

```
Did not find any materialized views.
```

阿哲說：「沒有實體化檢視。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「沒有序號。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「沒有函式和程序。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

阿哲說：「沒有觸發器。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

老周說：「沒有 domain。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「沒有自己建立的資料型別。」

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
(1 row)
```

阿哲說：「schema 只有 public。」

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

```
\du
```

```
                             List of roles
 Role name |                         Attributes                         
-----------+------------------------------------------------------------
 box       | 
 bunko     | 
 postgres  | Superuser, Create role, Create DB, Replication, Bypass RLS
 yuan      | 
```

老周說：「角色仍是 box、bunko、postgres 和 yuan。」

阿哲說：「好。今天看到用唯一索引避免重複的值。資料表裡已經有重複的 sku 時，CREATE UNIQUE INDEX 會失敗，DETAIL 寫著 is duplicated。建好之後，寫入重複的 sku 會被擋下來，錯誤寫著 duplicate key value violates unique constraint。唯一索引不會讓欄位變成 not null，而且預設允許很多筆 NULL。加上 NULLS NOT DISTINCT 之後，第二筆 NULL 就會被擋下來。唯一限制在 \d 裡顯示 UNIQUE CONSTRAINT，直接建立的唯一索引只顯示 UNIQUE，也不會出現在 pg_constraint 裡。主鍵同樣靠唯一索引，但會讓欄位變成 not null，而且一張表只能有一個。」

下面是實際在終端機跑過的畫面。

![第八十九篇終端機畫面：用唯一索引避免重複的值](/images/posts/pg-73-unique-index/terminal.png)
