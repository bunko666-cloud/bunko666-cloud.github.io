---
title: "用排除條件避免範圍互相重疊"
date: 2026-12-29T01:44:23+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "排除條件", "範圍型別"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用多重範圍把幾段不連續的範圍放在一起，這一篇用排除條件避免範圍互相重疊。阿哲在交易裡建立新資料表 qty_band_rule，qty_band 這一欄用 int4range，並加上 EXCLUDE USING gist (qty_band WITH &&)。放入不重疊的少量和大量兩段，都能寫入。放入和少量重疊的 [15,25) 時出現排除條件的錯誤，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。和少量相鄰的中量 [20,40) 可以寫入，因為 [1,20) 不包含 20，兩段沒有共同的數量，&& 的結果是 f。日期範圍 daterange 也可以加上排除條件，相鄰的兩段送貨日可以寫入，重疊的送貨日會被擋下。接著先確認 btree_gist 可以使用，在交易裡建立 btree_gist，再建立 supplier_delivery_slot，排除條件同時比較 supplier 相等和 delivery_day 重疊，所以不同供應商可以用同一段送貨日，同一家供應商的送貨日不能重疊。最後 ROLLBACK，新資料表和 btree_gist 都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用多重範圍把幾段不連續的範圍放在一起](/posts/pg-58-multirange/)

# 用排除條件避免範圍互相重疊

淑芬說：「上一篇把兩端和中段兩種規則放進資料表，再用 && 確認兩條規則沒有重疊。可是那是放好之後自己去查的。如果以後有人再加一條規則，剛好和原本的規則重疊，資料庫會不會擋下來。」

老周說：「送貨日也一樣。同一家供應商如果排了兩段送貨日，兩段重疊的話，到時候不知道該照哪一段算。」

阿哲說：「可以在資料表上加排除條件。排除條件會比較同一張表裡的兩列，如果兩列的範圍互相重疊，就不讓新的那一列寫進去。」

淑芬說：「那剛好接在一起的兩段呢。例如 [10,20) 和 [20,30)，算重疊嗎。」

阿哲說：「等一下實際放進去看看，看資料庫怎麼判斷。」

老周說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立新資料表，看完之後 ROLLBACK，新資料表會退回。」

阿哲說：「先看一下目前所在的目錄，再進入 island_light。」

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

淑芬說：「五筆。咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

老周說：「也看一次 vendor。」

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

阿哲說：「看看目前有哪些資料表。」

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

淑芬說：「只有 purchase 和 vendor。」

阿哲說：「再用 \dT 看看目前有沒有自己建立的資料型別。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

老周說：「0 rows，目前沒有。」

阿哲說：「好。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「建立新資料表 qty_band_rule，rule_name 放規則的名稱，qty_band 放這條規則的數量範圍，型別用 int4range。後面加上 EXCLUDE USING gist (qty_band WITH &&)，意思是用 gist 索引檢查 qty_band，只要新的一列和已有的某一列在 qty_band 上 && 成立，也就是兩段重疊，就不讓它寫進去。」

```
CREATE TABLE qty_band_rule (rule_name text, qty_band int4range, EXCLUDE USING gist (qty_band WITH &&));
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「用 \d 看看這張新資料表。」

```
\d qty_band_rule
```

```
              Table "public.qty_band_rule"
  Column   |   Type    | Collation | Nullable | Default 
-----------+-----------+-----------+----------+---------
 rule_name | text      |           |          | 
 qty_band  | int4range |           |          | 
Indexes:
    "qty_band_rule_qty_band_excl" EXCLUDE USING gist (qty_band WITH &&)
```

淑芬說：「rule_name 是 text，qty_band 是 int4range。下面的 Indexes 裡有 qty_band_rule_qty_band_excl，寫著 EXCLUDE USING gist (qty_band WITH &&)。排除條件會在這裡列出來。」

阿哲說：「先放入少量，數量範圍是 [1,20)。」

```
INSERT INTO qty_band_rule VALUES ('少量', '[1,20)');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1，寫入一筆。」

阿哲說：「再放入大量，數量範圍是 [40,100)。這一段和少量中間隔著 [20,40)，沒有重疊。」

```
INSERT INTO qty_band_rule VALUES ('大量', '[40,100)');
```

```
INSERT 0 1
```

老周說：「也是 INSERT 0 1。」

阿哲說：「查出來看看，依照數量範圍排序。」

```
SELECT rule_name, qty_band FROM qty_band_rule ORDER BY qty_band;
```

```
 rule_name | qty_band 
-----------+----------
 少量      | [1,20)
 大量      | [40,100)
(2 rows)
```

淑芬說：「兩筆。少量是 [1,20)，大量是 [40,100)。不重疊的範圍都可以寫入。」

阿哲說：「接下來故意放入一段重疊的範圍。先設一個儲存點 before_overlap，再放入重疊，數量範圍是 [15,25)。」

```
SAVEPOINT before_overlap;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
INSERT INTO qty_band_rule VALUES ('重疊', '[15,25)');
```

```
ERROR:  conflicting key value violates exclusion constraint "qty_band_rule_qty_band_excl"
DETAIL:  Key (qty_band)=([15,25)) conflicts with existing key (qty_band)=([1,20)).
```

淑芬說：「出現錯誤，說這個值違反了排除條件 qty_band_rule_qty_band_excl。下面一行說明，[15,25) 和已經存在的 [1,20) 衝突。提示變成 island_light=!>。」

老周說：「[15,25) 和少量在 15 到 20 之間重疊，所以被擋下來了。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_overlap;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*>，交易可以繼續。」

阿哲說：「現在看淑芬剛才問的，剛好接在一起的兩段。放入中量，數量範圍是 [20,40)。它的下界 20 剛好是少量的上界，上界 40 剛好是大量的下界。」

```
INSERT INTO qty_band_rule VALUES ('中量', '[20,40)');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1，寫入成功了。」

阿哲說：「查出來看看。」

```
SELECT rule_name, qty_band FROM qty_band_rule ORDER BY qty_band;
```

```
 rule_name | qty_band 
-----------+----------
 少量      | [1,20)
 中量      | [20,40)
 大量      | [40,100)
(3 rows)
```

淑芬說：「三筆。少量 [1,20)、中量 [20,40)、大量 [40,100)，三段剛好一段接一段。」

阿哲說：「相鄰的範圍可以同時存在。原因是範圍的寫法，右括號表示不包含上界。[1,20) 不包含 20，[20,40) 從 20 開始，所以兩段沒有共同的數量。用 && 確認一下。」

```
SELECT '[1,20)'::int4range && '[20,40)'::int4range AS adjacent_overlap, '[1,20)'::int4range && '[15,25)'::int4range AS real_overlap;
```

```
 adjacent_overlap | real_overlap 
------------------+--------------
 f                | t
(1 row)
```

老周說：「adjacent_overlap 是 f，[1,20) 和 [20,40) 沒有重疊。real_overlap 是 t，[1,20) 和 [15,25) 有重疊。」

淑芬說：「所以相鄰不算重疊，排除條件會讓相鄰的範圍寫進去。」

阿哲說：「日期範圍也可以加上排除條件。建立新資料表 delivery_slot，delivery_day 用 daterange，排除條件一樣是 EXCLUDE USING gist (delivery_day WITH &&)。」

```
CREATE TABLE delivery_slot (slot_name text, delivery_day daterange, EXCLUDE USING gist (delivery_day WITH &&));
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「放入第一段送貨日，12 月 1 日到 5 日之前。」

```
INSERT INTO delivery_slot VALUES ('第一段', '[2026-12-01,2026-12-05)');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1。」

阿哲說：「再放入第二段送貨日，12 月 5 日到 10 日之前。這一段從 12 月 5 日開始，和第一段剛好接在一起。」

```
INSERT INTO delivery_slot VALUES ('第二段', '[2026-12-05,2026-12-10)');
```

```
INSERT 0 1
```

老周說：「也是 INSERT 0 1。」

```
SELECT slot_name, delivery_day FROM delivery_slot ORDER BY delivery_day;
```

```
 slot_name |      delivery_day       
-----------+-------------------------
 第一段    | [2026-12-01,2026-12-05)
 第二段    | [2026-12-05,2026-12-10)
(2 rows)
```

淑芬說：「兩筆。第一段是 [2026-12-01,2026-12-05)，第二段是 [2026-12-05,2026-12-10)。日期範圍相鄰的時候，也可以同時存在。」

阿哲說：「再試一段重疊的送貨日。先設儲存點 before_day_overlap，再放入 12 月 8 日到 12 日之前。」

```
SAVEPOINT before_day_overlap;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
INSERT INTO delivery_slot VALUES ('重疊', '[2026-12-08,2026-12-12)');
```

```
ERROR:  conflicting key value violates exclusion constraint "delivery_slot_delivery_day_excl"
DETAIL:  Key (delivery_day)=([2026-12-08,2026-12-12)) conflicts with existing key (delivery_day)=([2026-12-05,2026-12-10)).
```

淑芬說：「出現錯誤，違反了排除條件 delivery_slot_delivery_day_excl。[2026-12-08,2026-12-12) 和第二段 [2026-12-05,2026-12-10) 在 12 月 8 日和 9 日重疊。提示又變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_day_overlap;
```

```
ROLLBACK
```

老周說：「提示回到 island_light=*>。」

淑芬說：「剛才老周說的是同一家供應商的送貨日不能重疊。如果是不同的供應商，同一段送貨日應該可以吧。」

阿哲說：「可以。排除條件可以同時比較兩個欄位，supplier 用相等，delivery_day 用重疊。只有 supplier 相同，而且 delivery_day 重疊的時候，才會擋下來。不過 text 這種型別原本不能直接用在 gist 的相等比較上，要先用 btree_gist 這個擴充。先看看它能不能用。」

```
SELECT name, installed_version, default_version FROM pg_available_extensions WHERE name = 'btree_gist';
```

```
    name    | installed_version | default_version 
------------+-------------------+-----------------
 btree_gist |                   | 1.9
(1 row)
```

老周說：「btree_gist 列出來了，default_version 是 1.9，installed_version 是空的，表示可以使用，但目前沒有安裝。」

阿哲說：「在交易裡建立 btree_gist。因為在交易裡，等一下 ROLLBACK 就會一起退回。」

```
CREATE EXTENSION btree_gist;
```

```
CREATE EXTENSION
```

老周說：「回應是 CREATE EXTENSION。」

阿哲說：「建立新資料表 supplier_delivery_slot，supplier 放供應商，delivery_day 放送貨日。排除條件寫成 EXCLUDE USING gist (supplier WITH =, delivery_day WITH &&)。」

```
CREATE TABLE supplier_delivery_slot (supplier text, delivery_day daterange, EXCLUDE USING gist (supplier WITH =, delivery_day WITH &&));
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「用 \d 看看。」

```
\d supplier_delivery_slot
```

```
           Table "public.supplier_delivery_slot"
    Column    |   Type    | Collation | Nullable | Default 
--------------+-----------+-----------+----------+---------
 supplier     | text      |           |          | 
 delivery_day | daterange |           |          | 
Indexes:
    "supplier_delivery_slot_supplier_delivery_day_excl" EXCLUDE USING gist (supplier WITH =, delivery_day WITH &&)
```

淑芬說：「supplier 是 text，delivery_day 是 daterange。下面的排除條件是 supplier_delivery_slot_supplier_delivery_day_excl，寫著 EXCLUDE USING gist (supplier WITH =, delivery_day WITH &&)，兩個欄位都在裡面。」

阿哲說：「先放入山嵐茶行，送貨日 12 月 1 日到 5 日之前。」

```
INSERT INTO supplier_delivery_slot VALUES ('山嵐茶行', '[2026-12-01,2026-12-05)');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1。」

阿哲說：「再放入青山紙品，送貨日也是 12 月 1 日到 5 日之前。送貨日和山嵐茶行完全一樣，但供應商不同。」

```
INSERT INTO supplier_delivery_slot VALUES ('青山紙品', '[2026-12-01,2026-12-05)');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1，寫入成功。」

淑芬說：「不同供應商可以用同一段送貨日。」

阿哲說：「再放入山嵐茶行的第二段，12 月 5 日到 10 日之前，和它的第一段相鄰。」

```
INSERT INTO supplier_delivery_slot VALUES ('山嵐茶行', '[2026-12-05,2026-12-10)');
```

```
INSERT 0 1
```

老周說：「也是 INSERT 0 1。」

```
SELECT supplier, delivery_day FROM supplier_delivery_slot ORDER BY supplier, delivery_day;
```

```
 supplier |      delivery_day       
----------+-------------------------
 山嵐茶行 | [2026-12-01,2026-12-05)
 山嵐茶行 | [2026-12-05,2026-12-10)
 青山紙品 | [2026-12-01,2026-12-05)
(3 rows)
```

淑芬說：「三筆。山嵐茶行有兩段，[2026-12-01,2026-12-05) 和 [2026-12-05,2026-12-10)。青山紙品有一段，和山嵐茶行的第一段一樣。」

阿哲說：「最後試著讓同一家供應商的送貨日重疊。先設儲存點 before_same_supplier，再放入山嵐茶行，12 月 3 日到 6 日之前。」

```
SAVEPOINT before_same_supplier;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
INSERT INTO supplier_delivery_slot VALUES ('山嵐茶行', '[2026-12-03,2026-12-06)');
```

```
ERROR:  conflicting key value violates exclusion constraint "supplier_delivery_slot_supplier_delivery_day_excl"
DETAIL:  Key (supplier, delivery_day)=(山嵐茶行, [2026-12-03,2026-12-06)) conflicts with existing key (supplier, delivery_day)=(山嵐茶行, [2026-12-01,2026-12-05)).
```

淑芬說：「出現錯誤，違反了排除條件 supplier_delivery_slot_supplier_delivery_day_excl。下面一行說明，山嵐茶行的 [2026-12-03,2026-12-06) 和山嵐茶行已經存在的 [2026-12-01,2026-12-05) 衝突。提示變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_same_supplier;
```

```
ROLLBACK
```

老周說：「提示回到 island_light=*>。再查一次。」

```
SELECT supplier, delivery_day FROM supplier_delivery_slot ORDER BY supplier, delivery_day;
```

```
 supplier |      delivery_day       
----------+-------------------------
 山嵐茶行 | [2026-12-01,2026-12-05)
 山嵐茶行 | [2026-12-05,2026-12-10)
 青山紙品 | [2026-12-01,2026-12-05)
(3 rows)
```

淑芬說：「還是三筆，被擋下來的那一筆沒有寫進去。」

阿哲說：「看完了，ROLLBACK，把交易裡建立的新資料表和 btree_gist 一起退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「提示回到 island_light=>。看看目前安裝了哪些擴充。」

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

淑芬說：「只有 plpgsql，btree_gist 已經退回了。」

阿哲說：「看看目前有哪些資料表。」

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

淑芬說：「只有 purchase 和 vendor，三張新資料表都已經退回了。」

阿哲說：「再看一次 purchase。」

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

老周說：「還是五筆，數量和供應商都沒有變。」

淑芬說：「再看一次 vendor。」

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

淑芬說：「還是三家。」

阿哲說：「看看 purchase 的結構。」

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

老周說：「三個欄位，item、qty、supplier，兩個索引，還有指向 vendor 的外鍵，都和原本一樣。」

阿哲說：「看看索引。」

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

阿哲說：「看看檢視。」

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

阿哲說：「看看實體化檢視。」

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「看看序號。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「看看函式和程序。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「看看觸發器。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

老周說：「看看 domain。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

阿哲說：「看看自己建立的資料型別。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「最後看看 schema。」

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

老周說：「沒有實體化檢視，沒有序號，沒有函式和程序，沒有觸發器，沒有 domain，沒有自己建立的型別，schema 只有 public。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到排除條件可以讓資料庫自己擋下互相重疊的範圍。寫法是 EXCLUDE USING gist (範圍欄位 WITH &&)，建立之後可以用 \d 看到它列在 Indexes 裡。不重疊的範圍可以寫入，重疊的範圍會出現違反排除條件的錯誤，錯誤裡會列出新的值和衝突的舊值，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。相鄰的範圍，例如 [1,20) 和 [20,40)，因為右括號不包含上界，兩段沒有共同的數量，所以可以同時存在。日期範圍也一樣。如果只想限制同一家供應商的範圍不能重疊，可以在排除條件裡同時寫 supplier WITH = 和範圍欄位 WITH &&，這時候要用到 btree_gist。在交易裡建立的擴充，ROLLBACK 之後也會退回。」

下面是實際在終端機跑過的畫面。

![第七十五篇終端機畫面：用排除條件避免範圍互相重疊](/images/posts/pg-59-exclude/terminal.png)
