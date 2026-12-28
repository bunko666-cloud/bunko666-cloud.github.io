---
title: "用產生欄位依其他欄位算出一欄"
date: 2026-12-29T00:51:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "產生欄位", "GENERATED"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用正規表示式比對文字，這一篇用產生欄位依其他欄位算出一欄。阿哲在交易裡建立 purchase_calc，除了品名、數量、供應商，再加兩個產生欄位，double_qty 是數量乘以 2，label 是品名接上供應商，從 purchase 複製五筆之後，兩個產生欄位都已經算好。接著先設 SAVEPOINT，試著直接修改 double_qty，再試著新增時直接寫入 label，兩次都被擋下，提示變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 回到交易裡。把咖啡豆的數量改成 15，double_qty 跟著變成 30，再把品名改成咖啡豆(深焙)，label 也跟著變。用 d purchase_calc 看到兩個產生欄位的算式。最後 ROLLBACK，purchase_calc 退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用正規表示式比對文字](/posts/pg-46-regex/)

# 用產生欄位依其他欄位算出一欄

淑芬說：「採購這邊常常要看數量的兩倍，或者把品名和供應商接在一起，寫成一個標籤。每次查詢都要自己寫一次算式，有時候會漏掉，或者寫得不一樣。」

阿哲說：「可以用產生欄位。產生欄位是在建立資料表的時候，寫好它要怎麼從其他欄位算出來。之後寫入或修改資料，資料庫會自己算出這一欄，不用每次查詢都再寫算式。」

老周說：「帳務這邊也有類似的情形，例如金額乘上某個比例。如果算出來的那一欄有人可以直接改，就會和原本的數字對不上。產生欄位可以改嗎。」

阿哲說：「不能直接改，等一下實際試試看。今天在交易裡另外建立一張 purchase_calc，從 purchase 複製資料過去，不動 purchase 本身，最後再退回。先看一下目前所在的目錄，再進入 island_light。」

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
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

阿哲說：「先看一次 purchase，確認現在的資料。」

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

淑芬說：「五筆，咖啡豆、攪拌棒、糖包、紙杯、茶包。」

阿哲說：「再看一次 purchase 的結構。」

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

老周說：「三欄，item、qty、supplier，沒有產生欄位。」

阿哲說：「對。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「建立 purchase_calc。item、qty、supplier 和 purchase 一樣，另外加兩個產生欄位。double_qty 寫成 GENERATED ALWAYS AS (qty * 2) STORED，label 寫成 GENERATED ALWAYS AS (item || ' / ' || supplier) STORED。」

```
CREATE TABLE purchase_calc (item text, qty integer, supplier text, double_qty integer GENERATED ALWAYS AS (qty * 2) STORED, label text GENERATED ALWAYS AS (item || ' / ' || supplier) STORED);
```

```
CREATE TABLE
```

老周說：「GENERATED ALWAYS AS 後面括號裡的，就是這一欄的算式。」

阿哲說：「對。STORED 表示算出來的值會存起來，來源欄位改變的時候再重新算。|| 是把文字接起來，中間放一個斜線，前後各一個空白。接著只寫 item、qty、supplier 三欄，從 purchase 複製五筆過來。」

```
INSERT INTO purchase_calc (item, qty, supplier) SELECT item, qty, supplier FROM purchase;
```

```
INSERT 0 5
```

淑芬說：「寫進去五筆。產生欄位沒有寫，會是什麼。」

```
SELECT item, qty, supplier, double_qty, label FROM purchase_calc ORDER BY item;
```

```
  item  | qty | supplier | double_qty |       label       
--------+-----+----------+------------+-------------------
 咖啡豆 |  12 | 山嵐茶行 |         24 | 咖啡豆 / 山嵐茶行
 攪拌棒 |  80 | 青山紙品 |        160 | 攪拌棒 / 青山紙品
 糖包   |  30 | 青山紙品 |         60 | 糖包 / 青山紙品
 紙杯   |  40 | 青山紙品 |         80 | 紙杯 / 青山紙品
 茶包   |  28 | 山嵐茶行 |         56 | 茶包 / 山嵐茶行
(5 rows)
```

老周說：「double_qty 都算好了，咖啡豆 12 是 24，攪拌棒 80 是 160，糖包 30 是 60，紙杯 40 是 80，茶包 28 是 56。label 也接好了，例如咖啡豆 / 山嵐茶行。」

阿哲說：「對，寫入的時候只給了三欄，兩個產生欄位是資料庫照算式算出來的。」

淑芬說：「老周剛才問，產生欄位可以改嗎。」

阿哲說：「試著直接把咖啡豆的 double_qty 改成 99。先設一個 SAVEPOINT，如果出錯，可以回到這裡，不用把整個交易退掉。」

```
SAVEPOINT before_direct_write;
```

```
SAVEPOINT
```

```
UPDATE purchase_calc SET double_qty = 99 WHERE item = '咖啡豆';
```

```
ERROR:  column "double_qty" can only be updated to DEFAULT
DETAIL:  Column "double_qty" is a generated column.
```

老周說：「出現錯誤，說 double_qty 只能更新成 DEFAULT，因為它是產生欄位。」

阿哲說：「對，產生欄位不能直接寫入別的值。出錯之後，提示從 island_light=*> 變成 island_light=!>，表示交易已經因為錯誤停住，要先回到 SAVEPOINT 才能繼續。」

```
ROLLBACK TO SAVEPOINT before_direct_write;
```

```
ROLLBACK
```

淑芬說：「修改不行，那新增的時候直接給產生欄位一個值呢。」

阿哲說：「也試一次。再設一個 SAVEPOINT，新增一筆奶精，同時寫入 label。」

```
SAVEPOINT before_direct_insert;
```

```
SAVEPOINT
```

```
INSERT INTO purchase_calc (item, qty, supplier, label) VALUES ('奶精', 5, '青山紙品', '奶精 / 青山紙品');
```

```
ERROR:  cannot insert a non-DEFAULT value into column "label"
DETAIL:  Column "label" is a generated column.
```

老周說：「新增也被擋下，說不能把不是 DEFAULT 的值寫進 label，因為 label 是產生欄位。」

阿哲說：「對，修改和新增都不能直接寫產生欄位。回到這個 SAVEPOINT。」

```
ROLLBACK TO SAVEPOINT before_direct_insert;
```

```
ROLLBACK
```

```
SELECT item, qty, supplier, double_qty, label FROM purchase_calc ORDER BY item;
```

```
  item  | qty | supplier | double_qty |       label       
--------+-----+----------+------------+-------------------
 咖啡豆 |  12 | 山嵐茶行 |         24 | 咖啡豆 / 山嵐茶行
 攪拌棒 |  80 | 青山紙品 |        160 | 攪拌棒 / 青山紙品
 糖包   |  30 | 青山紙品 |         60 | 糖包 / 青山紙品
 紙杯   |  40 | 青山紙品 |         80 | 紙杯 / 青山紙品
 茶包   |  28 | 山嵐茶行 |         56 | 茶包 / 山嵐茶行
(5 rows)
```

淑芬說：「還是五筆，咖啡豆的 double_qty 還是 24，奶精沒有寫進去。」

阿哲說：「對，兩次錯誤都回到 SAVEPOINT 了。接下來改來源欄位，看產生欄位會不會跟著變。把咖啡豆的數量從 12 改成 15。」

```
UPDATE purchase_calc SET qty = 15 WHERE item = '咖啡豆';
```

```
UPDATE 1
```

```
SELECT item, qty, supplier, double_qty, label FROM purchase_calc ORDER BY item;
```

```
  item  | qty | supplier | double_qty |       label       
--------+-----+----------+------------+-------------------
 咖啡豆 |  15 | 山嵐茶行 |         30 | 咖啡豆 / 山嵐茶行
 攪拌棒 |  80 | 青山紙品 |        160 | 攪拌棒 / 青山紙品
 糖包   |  30 | 青山紙品 |         60 | 糖包 / 青山紙品
 紙杯   |  40 | 青山紙品 |         80 | 紙杯 / 青山紙品
 茶包   |  28 | 山嵐茶行 |         56 | 茶包 / 山嵐茶行
(5 rows)
```

老周說：「咖啡豆的 qty 變成 15，double_qty 跟著變成 30。其他四筆沒有變。」

阿哲說：「對，改的是 qty，double_qty 是資料庫重新算出來的。label 用的是品名和供應商，沒有用到數量，所以 label 還是咖啡豆 / 山嵐茶行。再改一次品名，看 label。」

```
UPDATE purchase_calc SET item = '咖啡豆(深焙)' WHERE item = '咖啡豆';
```

```
UPDATE 1
```

```
SELECT item, qty, supplier, double_qty, label FROM purchase_calc ORDER BY item;
```

```
     item     | qty | supplier | double_qty |          label          
--------------+-----+----------+------------+-------------------------
 咖啡豆(深焙) |  15 | 山嵐茶行 |         30 | 咖啡豆(深焙) / 山嵐茶行
 攪拌棒       |  80 | 青山紙品 |        160 | 攪拌棒 / 青山紙品
 糖包         |  30 | 青山紙品 |         60 | 糖包 / 青山紙品
 紙杯         |  40 | 青山紙品 |         80 | 紙杯 / 青山紙品
 茶包         |  28 | 山嵐茶行 |         56 | 茶包 / 山嵐茶行
(5 rows)
```

淑芬說：「品名變成咖啡豆(深焙)，label 也變成咖啡豆(深焙) / 山嵐茶行。」

阿哲說：「對，來源欄位改了，用到它的產生欄位就會跟著重新算。看一下 purchase_calc 的結構，確認算式記在哪裡。」

```
\d purchase_calc
```

```
                                         Table "public.purchase_calc"
   Column   |  Type   | Collation | Nullable |                            Default                             
------------+---------+-----------+----------+----------------------------------------------------------------
 item       | text    |           |          | 
 qty        | integer |           |          | 
 supplier   | text    |           |          | 
 double_qty | integer |           |          | generated always as (qty * 2) stored
 label      | text    |           |          | generated always as ((item || ' / '::text) || supplier) stored
```

老周說：「Default 那一欄，double_qty 寫著 generated always as (qty * 2) stored，label 寫著 generated always as ((item || ' / '::text) || supplier) stored。」

阿哲說：「對，產生欄位的算式會顯示在 Default 這一欄。label 的算式外面多了一層括號，斜線後面也多了 ::text，這是資料庫記下來的寫法，意思和我們寫的一樣。」

淑芬說：「今天都在交易裡，最後退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「退回之後，提示回到 island_light=>。確認一下資料表和資料。」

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
\dm
```

```
Did not find any materialized views.
```

```
\ds
```

```
Did not find any sequences.
```

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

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

老周說：「purchase_calc 退回了，資料表只有 purchase 和 vendor。進貨還是五筆，咖啡豆還是 12，品名也還是咖啡豆，供應商還是三家。purchase 的欄位還是 item、qty、supplier。」

淑芬說：「索引和檢視都和原來一樣，沒有實體化檢視，也沒有序號。沒有自己建立的函式，也沒有觸發器，schema 只有 public。」

阿哲說：「好。今天看到產生欄位用 GENERATED ALWAYS AS 寫下算式，再用 STORED 存起來。寫入或修改來源欄位時，資料庫會自己算出產生欄位。直接修改或直接寫入產生欄位都會被擋下，出錯之後可以用 SAVEPOINT 回到交易裡繼續。」

下面是實際在終端機跑過的畫面。

![第六十三篇終端機畫面：用產生欄位依其他欄位算出一欄](/images/posts/pg-47-generated/terminal.png)
