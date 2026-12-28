---
title: "用資料表繼承讓子資料表沿用父資料表的欄位"
date: 2026-12-29T03:26:17+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "資料表繼承", "INHERITS"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用預備語句重複執行同一句查詢，這一篇用資料表繼承讓子資料表沿用父資料表的欄位。阿哲在交易裡建立父資料表 item_base，再用 INHERITS 建立子資料表 item_special，子資料表多一個 note 欄位。用描述資料表的指令看到子資料表沿用了 item、qty、supplier。分別寫入之後，查詢父資料表列出四筆，加上 ONLY 只列出父資料表的兩筆，查詢子資料表只列出子資料表的兩筆。pg_inherits 列出子資料表和父資料表的關係。子資料表寫入父資料表已經有的咖啡豆，結果成功，因為父資料表的主鍵不會跨子資料表檢查；在父資料表再寫入咖啡豆則出現重複鍵值的錯誤，用儲存點回到交易裡。最後 ROLLBACK，示範資料表都退回，purchase 和 vendor 沒有改變。"
---

上一篇：[用預備語句重複執行同一句查詢](/posts/pg-79-prepared/)

# 用資料表繼承讓子資料表沿用父資料表的欄位

淑芬說：「上一篇用預備語句重複執行同一句查詢。我記得第七十六篇到第七十九篇講過分割表，把資料分開放在幾個分割區。資料表繼承聽起來也有父資料表和子資料表，這兩個是同一件事嗎。」

阿哲說：「不是同一件事。分割表是比較新的做法，專門用來把一張資料表的資料分開放。資料表繼承是另一個比較早的功能，讓子資料表沿用父資料表的欄位。今天只看繼承，不重複分割表的內容。」

老周說：「繼承會怎麼用。」

阿哲說：「建立子資料表時，在後面加上 INHERITS 和父資料表的名稱，子資料表就會有父資料表的欄位，也可以再加上自己的欄位。查詢父資料表時，子資料表的資料也會一起列出來，除非加上 ONLY。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在一個交易裡建立示範用的父資料表和子資料表，看完之後 ROLLBACK，示範資料表都會退回。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，最後是大於號。」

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

老周說：「五筆。照品項排序，依序是咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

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

淑芬說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「開始交易。提示從 island_light=> 變成 island_light=*>，多了一個星號，表示現在在交易裡。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「顯示 BEGIN。」

阿哲說：「先建立父資料表 item_base，有三個欄位：item、qty、supplier。item 設成主鍵。這一句分成五行輸入，後面幾行前面的提示是 island_light(*>，括號表示前面有一個左括號還沒關起來。」

```
CREATE TABLE item_base (
    item text PRIMARY KEY,
    qty integer,
    supplier text
);
```

```
CREATE TABLE
```

老周說：「顯示 CREATE TABLE。」

阿哲說：「再建立子資料表 item_special，只另外寫一個 note 欄位，後面加上 INHERITS (item_base)，表示繼承 item_base。」

```
CREATE TABLE item_special (
    note text
) INHERITS (item_base);
```

```
CREATE TABLE
```

淑芬說：「也顯示 CREATE TABLE。子資料表會有哪些欄位，用描述資料表的指令看。」

```
\d item_base
```

```
              Table "public.item_base"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           | not null | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "item_base_pkey" PRIMARY KEY, btree (item)
Number of child tables: 1 (Use \d+ to list them.)
```

老周說：「item_base 有 item、qty、supplier 三個欄位。item 是 not null，索引有 item_base_pkey。最下面寫著 Number of child tables: 1，表示它有一個子資料表。」

```
\d item_special
```

```
             Table "public.item_special"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           | not null | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
 note     | text    |           |          | 
Inherits:
    item_base
```

淑芬說：「item_special 有四個欄位。item、qty、supplier 是從 item_base 沿用過來的，note 是它自己的欄位。最下面的 Inherits 寫著 item_base。」

阿哲說：「子資料表沿用了父資料表的欄位，連 item 的 not null 也一起沿用了。接著分別寫入資料。」

```
INSERT INTO item_base (item, qty, supplier) VALUES ('咖啡豆', 12, '山嵐茶行'), ('攪拌棒', 80, '青山紙品');
```

```
INSERT 0 2
```

老周說：「INSERT 0 2。父資料表寫入咖啡豆 12 和攪拌棒 80。」

```
INSERT INTO item_special (item, qty, supplier, note) VALUES ('茶包', 28, '山嵐茶行', '附試飲包'), ('紙杯', 40, '青山紙品', '加印店名');
```

```
INSERT 0 2
```

淑芬說：「INSERT 0 2。子資料表寫入茶包 28，備註是附試飲包；紙杯 40，備註是加印店名。」

```
SELECT item, qty, supplier FROM item_base ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(4 rows)
```

老周說：「四筆。咖啡豆、攪拌棒、紙杯、茶包都列出來了。查詢父資料表，子資料表的資料也一起出來。」

```
SELECT item, qty, supplier FROM ONLY item_base ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
(2 rows)
```

淑芬說：「兩筆，只有咖啡豆和攪拌棒。加上 ONLY 之後，只看父資料表自己的資料，不看子資料表。」

```
SELECT item, qty, supplier, note FROM item_special ORDER BY item;
```

```
 item | qty | supplier |   note   
------+-----+----------+----------
 紙杯 |  40 | 青山紙品 | 加印店名
 茶包 |  28 | 山嵐茶行 | 附試飲包
(2 rows)
```

老周說：「兩筆，紙杯和茶包，還有各自的 note。直接查詢子資料表，只列出子資料表的資料。」

```
SELECT tableoid::regclass AS source, item, qty, supplier FROM item_base ORDER BY item;
```

```
    source    |  item  | qty | supplier 
--------------+--------+-----+----------
 item_base    | 咖啡豆 |  12 | 山嵐茶行
 item_base    | 攪拌棒 |  80 | 青山紙品
 item_special | 紙杯   |  40 | 青山紙品
 item_special | 茶包   |  28 | 山嵐茶行
(4 rows)
```

淑芬說：「多了一欄 source。咖啡豆和攪拌棒的 source 是 item_base，紙杯和茶包的 source 是 item_special。這樣就看得出每一筆來自哪一張資料表。」

阿哲說：「tableoid 是每一筆資料所在的資料表，轉成 regclass 就顯示成資料表名稱。接著看系統目錄裡的繼承關係。」

```
SELECT c.relname AS child, p.relname AS parent
FROM pg_inherits i
JOIN pg_class c ON c.oid = i.inhrelid
JOIN pg_class p ON p.oid = i.inhparent
WHERE p.relname = 'item_base';
```

```
    child     |  parent   
--------------+-----------
 item_special | item_base
(1 row)
```

老周說：「一筆。child 是 item_special，parent 是 item_base。pg_inherits 記下了這個繼承關係。」

```
SELECT conrelid::regclass AS table_name, conname, contype
FROM pg_constraint
WHERE conrelid IN ('item_base'::regclass, 'item_special'::regclass)
ORDER BY table_name, conname;
```

```
  table_name  |         conname         | contype 
--------------+-------------------------+---------
 item_base    | item_base_item_not_null | n
 item_base    | item_base_pkey          | p
 item_special | item_base_item_not_null | n
(3 rows)
```

淑芬說：「三筆。item_base 有 item_base_item_not_null，contype 是 n，表示 not null；還有 item_base_pkey，contype 是 p，表示主鍵。item_special 只有 item_base_item_not_null，沒有主鍵。」

阿哲說：「這就是繼承的一個限制。not null 會沿用到子資料表，主鍵不會沿用到子資料表，也不會跨父資料表和子資料表一起檢查。」

```
INSERT INTO item_special (item, qty, supplier, note) VALUES ('咖啡豆', 6, '山嵐茶行', '重複品項');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1，成功了。子資料表寫入了咖啡豆 6，可是父資料表已經有咖啡豆 12，而且 item 在父資料表是主鍵。」

```
SELECT tableoid::regclass AS source, item, qty, supplier FROM item_base ORDER BY item, source;
```

```
    source    |  item  | qty | supplier 
--------------+--------+-----+----------
 item_base    | 咖啡豆 |  12 | 山嵐茶行
 item_special | 咖啡豆 |   6 | 山嵐茶行
 item_base    | 攪拌棒 |  80 | 青山紙品
 item_special | 紙杯   |  40 | 青山紙品
 item_special | 茶包   |  28 | 山嵐茶行
(5 rows)
```

淑芬說：「五筆。咖啡豆出現兩次，一次在 item_base，數量 12；一次在 item_special，數量 6。主鍵沒有擋住子資料表裡重複的品項。」

阿哲說：「反過來，在父資料表自己裡面重複，主鍵還是會擋住。先設一個儲存點。」

```
SAVEPOINT before_dup;
```

```
SAVEPOINT
```

老周說：「顯示 SAVEPOINT。」

```
INSERT INTO item_base (item, qty, supplier) VALUES ('咖啡豆', 3, '山嵐茶行');
```

```
ERROR:  duplicate key value violates unique constraint "item_base_pkey"
DETAIL:  Key (item)=(咖啡豆) already exists.
```

淑芬說：「失敗了。錯誤寫著 duplicate key value violates unique constraint "item_base_pkey"，意思是重複的鍵值違反了 item_base_pkey。提示最後的大於號變成了驚嘆號，表示交易裡剛才有錯誤。」

阿哲說：「父資料表的主鍵只管父資料表自己。回到儲存點，交易就可以繼續。」

```
ROLLBACK TO SAVEPOINT before_dup;
```

```
ROLLBACK
```

老周說：「顯示 ROLLBACK。提示回到 island_light=*>。」

```
SELECT tableoid::regclass AS source, item, qty, supplier FROM item_base ORDER BY item, source;
```

```
    source    |  item  | qty | supplier 
--------------+--------+-----+----------
 item_base    | 咖啡豆 |  12 | 山嵐茶行
 item_special | 咖啡豆 |   6 | 山嵐茶行
 item_base    | 攪拌棒 |  80 | 青山紙品
 item_special | 紙杯   |  40 | 青山紙品
 item_special | 茶包   |  28 | 山嵐茶行
(5 rows)
```

淑芬說：「還是五筆，和剛才一樣。回到儲存點之後，交易裡的示範資料都還在。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，整個交易退回。提示回到 island_light=>。」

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

老周說：「只剩 purchase 和 vendor。item_base 和 item_special 都退回了。」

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

阿哲說：「擴充仍只有 plpgsql。」

老周說：「今天看到用資料表繼承讓子資料表沿用父資料表的欄位。父資料表 item_base 有 item、qty、supplier，子資料表 item_special 用 INHERITS 繼承它，沿用了這三個欄位，另外有自己的 note。查詢 item_base 列出四筆，加上 ONLY 只列出父資料表的兩筆，查詢 item_special 只列出子資料表的兩筆。用 tableoid 可以看出每一筆來自哪一張資料表，pg_inherits 列出 item_special 繼承 item_base。限制是父資料表的主鍵不會跨子資料表檢查，子資料表寫入父資料表已經有的咖啡豆也成功了；在父資料表自己再寫入咖啡豆，就出現重複鍵值的錯誤。最後 ROLLBACK，示範資料表都退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十六篇終端機畫面：用資料表繼承讓子資料表沿用父資料表的欄位](/images/posts/pg-80-inheritance/terminal.png)
