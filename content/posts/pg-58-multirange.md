---
title: "用多重範圍把幾段不連續的範圍放在一起"
date: 2026-12-29T01:40:30+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "多重範圍", "int4multirange"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用範圍型別表示一段數量或日期，這一篇用多重範圍把幾段不連續的範圍放在一起。阿哲在交易裡把兩段範圍寫成 int4multirange，看到重疊或相鄰的範圍會合併成一段，順序顛倒的範圍會排好，中間空一個整數的兩段則保持分開。用 unnest 把多重範圍拆成一段一段，用 lower 和 upper 取出整體的下界和上界。用 @> 判斷多重範圍是否包含某個數量，找出數量落在兩端兩段裡的品項，用 && 判斷多重範圍和一個範圍或另一個多重範圍是否重疊。用加號、乘號和減號做聯集、交集和差集。datemultirange 用同樣的寫法表示幾段不連續的日期。接著建立新資料表 purchase_band_rule，qty_bands 這一欄用 int4multirange，放入兩端和中段兩種規則，再用 @> 把 purchase 的每一筆對到所屬的規則，用 && 確認兩種規則沒有重疊。多重範圍少了最後的大括號會出現錯誤，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，新資料表退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用範圍型別表示一段數量或日期](/posts/pg-57-range/)

# 用多重範圍把幾段不連續的範圍放在一起

淑芬說：「上一篇用一個範圍表示一段數量。可是採購的時候，我有時候要找的不是中間那一段，而是兩頭。例如數量少於 20 的，或是數量 40 以上的，中間 20 到 40 的先不看。這種分開的兩段，可以放在一起嗎。」

老周說：「對帳的時候也會遇到。供應商的送貨日有時候分成前後兩段，中間幾天不送。如果每一段都要分開寫條件，再用或連起來，條件也會變長。」

阿哲說：「PostgreSQL 有多重範圍型別，一個值可以放好幾段不連續的範圍。int4multirange 放好幾段整數範圍，datemultirange 放好幾段日期範圍。上一篇的 @> 和 && 也可以用在多重範圍上。」

淑芬說：「如果放進去的兩段剛好重疊，或是剛好接在一起，會怎麼樣。」

阿哲說：「等一下實際跑跑看，看資料庫怎麼處理。」

老周說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡看多重範圍，也會建立一張新資料表，看完之後 ROLLBACK，新資料表會退回。」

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

阿哲說：「先寫一個多重範圍。外面用大括號包起來，裡面放兩段範圍 [1,10) 和 [20,30)，中間用逗號分開，再用兩個冒號轉成 int4multirange。」

```
SELECT '{[1,10),[20,30)}'::int4multirange AS qty_bands;
```

```
    qty_bands     
------------------
 {[1,10),[20,30)}
(1 row)
```

老周說：「結果是 {[1,10),[20,30)}。外面的大括號表示這是多重範圍，裡面是兩段範圍。」

阿哲說：「接著看淑芬剛才問的，兩段重疊的時候會怎麼樣。這裡放 [1,10) 和 [5,15)，兩段在 5 到 10 之間重疊。」

```
SELECT '{[1,10),[5,15)}'::int4multirange AS overlap_merged;
```

```
 overlap_merged 
----------------
 {[1,15)}
(1 row)
```

淑芬說：「結果是 {[1,15)}，只剩一段。重疊的兩段被合併成一段了。」

阿哲說：「再看相鄰的兩段。[1,10) 的上界是 10，[10,20) 的下界也是 10，兩段剛好接在一起。」

```
SELECT '{[1,10),[10,20)}'::int4multirange AS adjacent_merged;
```

```
 adjacent_merged 
-----------------
 {[1,20)}
(1 row)
```

老周說：「結果是 {[1,20)}。相鄰的兩段也合併成一段了。」

阿哲說：「如果寫的順序顛倒，後面那一段比較小，也看看。」

```
SELECT '{[20,30),[1,10)}'::int4multirange AS sorted_bands;
```

```
   sorted_bands   
------------------
 {[1,10),[20,30)}
(1 row)
```

淑芬說：「結果是 {[1,10),[20,30)}，小的那段排到前面了。多重範圍裡的範圍會依照大小排好。」

阿哲說：「再看中間有空隙的情況。[1,10) 不包含 10，[11,20) 從 11 開始，中間空了 10 這個整數。」

```
SELECT '{[1,10),[11,20)}'::int4multirange AS gap_of_one;
```

```
    gap_of_one    
------------------
 {[1,10),[11,20)}
(1 row)
```

老周說：「結果是 {[1,10),[11,20)}，兩段還是分開的。中間只要空一個整數，就不會合併。」

阿哲說：「要把多重範圍拆成一段一段，用 unnest。每一段會變成一列。」

```
SELECT unnest('{[1,10),[20,30)}'::int4multirange) AS one_band;
```

```
 one_band 
----------
 [1,10)
 [20,30)
(2 rows)
```

淑芬說：「兩列，[1,10) 和 [20,30)。拆出來的每一段就是上一篇看到的範圍。」

阿哲說：「lower 和 upper 也可以用在多重範圍上。」

```
SELECT lower('{[1,10),[20,30)}'::int4multirange) AS low, upper('{[1,10),[20,30)}'::int4multirange) AS high;
```

```
 low | high 
-----+------
   1 |   30
(1 row)
```

老周說：「low 是 1，high 是 30。這是整個多重範圍最前面的下界和最後面的上界，中間空掉的 10 到 20 看不出來。」

淑芬說：「所以要知道中間有沒有空隙，還是要用 unnest 拆開來看。」

阿哲說：「對。要判斷某個數量在不在多重範圍裡，一樣用 @>。只要落在其中任何一段，結果就是 t。這裡分別判斷 5、15 和 25。」

```
SELECT '{[1,10),[20,30)}'::int4multirange @> 5 AS has_5, '{[1,10),[20,30)}'::int4multirange @> 15 AS has_15, '{[1,10),[20,30)}'::int4multirange @> 25 AS has_25;
```

```
 has_5 | has_15 | has_25 
-------+--------+--------
 t     | f      | t
(1 row)
```

淑芬說：「has_5 是 t，has_15 是 f，has_25 是 t。5 在第一段，25 在第二段，15 在中間的空隙，所以不在裡面。」

阿哲說：「回到淑芬一開始說的，數量少於 20 或是 40 以上。寫成 {[1,20),[40,100)}。」

```
SELECT '{[1,20),[40,100)}'::int4multirange AS edge_bands;
```

```
    edge_bands     
-------------------
 {[1,20),[40,100)}
(1 row)
```

老周說：「結果是 {[1,20),[40,100)}，兩段中間隔著 [20,40)。」

阿哲說：「把右邊換成 purchase 的 qty，找出數量落在這兩段裡的品項。」

```
SELECT item, qty FROM purchase WHERE '{[1,20),[40,100)}'::int4multirange @> qty ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 攪拌棒 |  80
 紙杯   |  40
(3 rows)
```

淑芬說：「三筆。咖啡豆 12、紙杯 40、攪拌棒 80。糖包 30 和茶包 28 在中間那一段，所以沒有列出來。」

老周說：「紙杯剛好是 40，列出來了，因為第二段從 40 開始，而且包含 40。」

阿哲說：「要判斷多重範圍和一個範圍有沒有重疊，用 &&。這裡拿 {[1,10),[20,30)} 分別和 [8,22)、[10,20) 比較。」

```
SELECT '{[1,10),[20,30)}'::int4multirange && '[8,22)'::int4range AS overlap_range, '{[1,10),[20,30)}'::int4multirange && '[10,20)'::int4range AS gap_range;
```

```
 overlap_range | gap_range 
---------------+-----------
 t             | f
(1 row)
```

淑芬說：「和 [8,22) 的結果是 t，和 [10,20) 的結果是 f。」

老周說：「[8,22) 碰到了第一段的 8 和 9，也碰到了第二段的 20 和 21，所以有重疊。[10,20) 剛好落在中間的空隙，和兩段都沒有共同的數量。」

阿哲說：「&& 的兩邊也可以都是多重範圍。這裡分別和 {[25,40),[50,60)}、{[10,20),[40,50)} 比較。」

```
SELECT '{[1,10),[20,30)}'::int4multirange && '{[25,40),[50,60)}'::int4multirange AS overlap_multi, '{[1,10),[20,30)}'::int4multirange && '{[10,20),[40,50)}'::int4multirange AS no_overlap_multi;
```

```
 overlap_multi | no_overlap_multi 
---------------+------------------
 t             | f
(1 row)
```

淑芬說：「和 {[25,40),[50,60)} 的結果是 t，和 {[10,20),[40,50)} 的結果是 f。」

老周說：「第一個的 [25,40) 和第二段 [20,30) 有重疊。第二個的兩段都落在空隙裡，所以沒有重疊。」

阿哲說：「多重範圍也可以做聯集、交集和差集。先看聯集，用加號，把 {[1,10),[20,30)} 和 {[25,40)} 合在一起。」

```
SELECT '{[1,10),[20,30)}'::int4multirange + '{[25,40)}'::int4multirange AS union_bands;
```

```
   union_bands    
------------------
 {[1,10),[20,40)}
(1 row)
```

淑芬說：「結果是 {[1,10),[20,40)}。[25,40) 和 [20,30) 重疊，所以合併成 [20,40)。」

阿哲說：「交集用乘號，留下兩邊都有的部分。這裡和 {[5,25)} 取交集。」

```
SELECT '{[1,10),[20,30)}'::int4multirange * '{[5,25)}'::int4multirange AS common_bands;
```

```
   common_bands   
------------------
 {[5,10),[20,25)}
(1 row)
```

老周說：「結果是 {[5,10),[20,25)}。第一段留下 5 到 10，第二段留下 20 到 25，中間的空隙沒有留下來。」

阿哲說：「差集用減號，從左邊拿掉右邊有的部分。」

```
SELECT '{[1,10),[20,30)}'::int4multirange - '{[5,25)}'::int4multirange AS rest_bands;
```

```
   rest_bands    
-----------------
 {[1,5),[25,30)}
(1 row)
```

淑芬說：「結果是 {[1,5),[25,30)}。第一段被拿掉 5 以後的部分，第二段被拿掉 25 以前的部分。」

阿哲說：「接著看日期。datemultirange 的寫法和 int4multirange 一樣，只是裡面放的是日期範圍。這裡放兩段送貨日，12 月 1 日到 5 日之前，和 12 月 10 日到 15 日之前。」

```
SELECT '{[2026-12-01,2026-12-05),[2026-12-10,2026-12-15)}'::datemultirange AS delivery_days;
```

```
                   delivery_days                   
---------------------------------------------------
 {[2026-12-01,2026-12-05),[2026-12-10,2026-12-15)}
(1 row)
```

老周說：「結果是 {[2026-12-01,2026-12-05),[2026-12-10,2026-12-15)}，中間 12 月 5 日到 9 日不在裡面。」

阿哲說：「日期範圍相鄰的時候，也看看會不會合併。這裡放 [2026-12-01,2026-12-05) 和 [2026-12-05,2026-12-08)。」

```
SELECT '{[2026-12-01,2026-12-05),[2026-12-05,2026-12-08)}'::datemultirange AS adjacent_days;
```

```
       adjacent_days       
---------------------------
 {[2026-12-01,2026-12-08)}
(1 row)
```

淑芬說：「結果是 {[2026-12-01,2026-12-08)}，兩段合併成一段了。日期和整數一樣，相鄰的範圍會合併。」

阿哲說：「日期的多重範圍也可以用 @> 判斷某一天在不在裡面。右邊的日期要轉成 date。」

```
SELECT '{[2026-12-01,2026-12-05),[2026-12-10,2026-12-15)}'::datemultirange @> '2026-12-03'::date AS has_dec_03, '{[2026-12-01,2026-12-05),[2026-12-10,2026-12-15)}'::datemultirange @> '2026-12-07'::date AS has_dec_07;
```

```
 has_dec_03 | has_dec_07 
------------+------------
 t          | f
(1 row)
```

老周說：「12 月 3 日是 t，在第一段裡。12 月 7 日是 f，在中間不送貨的那幾天。」

阿哲說：「接著把多重範圍存進資料表。建立新資料表 purchase_band_rule，rule_name 放規則的名稱，qty_bands 放這條規則包含的幾段數量，型別用 int4multirange。」

```
CREATE TABLE purchase_band_rule (rule_name text, qty_bands int4multirange);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「用 \d 看看這張新資料表。」

```
\d purchase_band_rule
```

```
              Table "public.purchase_band_rule"
  Column   |      Type      | Collation | Nullable | Default 
-----------+----------------+-----------+----------+---------
 rule_name | text           |           |          | 
 qty_bands | int4multirange |           |          | 
```

淑芬說：「rule_name 是 text，qty_bands 是 int4multirange。多重範圍也可以直接當成資料表的一欄。」

阿哲說：「放入兩條規則。兩端是 {[1,20),[40,100)}，中段是 {[20,40)}。」

```
INSERT INTO purchase_band_rule VALUES ('兩端', '{[1,20),[40,100)}'), ('中段', '{[20,40)}');
```

```
INSERT 0 2
```

老周說：「INSERT 0 2，放入兩筆。」

阿哲說：「查出來看看，依照規則名稱排序。」

```
SELECT rule_name, qty_bands FROM purchase_band_rule ORDER BY rule_name;
```

```
 rule_name |     qty_bands     
-----------+-------------------
 中段      | {[20,40)}
 兩端      | {[1,20),[40,100)}
(2 rows)
```

淑芬說：「中段是 {[20,40)}，只有一段。兩端是 {[1,20),[40,100)}，有兩段。只有一段的時候，也可以用多重範圍存。」

阿哲說：「用 @> 把 purchase 和這張表連接起來，條件是 qty_bands 包含 qty，就可以看到每一筆進貨屬於哪一條規則。」

```
SELECT p.item, p.qty, r.rule_name FROM purchase p JOIN purchase_band_rule r ON r.qty_bands @> p.qty ORDER BY p.item;
```

```
  item  | qty | rule_name 
--------+-----+-----------
 咖啡豆 |  12 | 兩端
 攪拌棒 |  80 | 兩端
 糖包   |  30 | 中段
 紙杯   |  40 | 兩端
 茶包   |  28 | 中段
(5 rows)
```

老周說：「五筆都對到了。咖啡豆 12、紙杯 40、攪拌棒 80 是兩端，糖包 30 和茶包 28 是中段。」

阿哲說：「再用 && 確認這兩條規則有沒有重疊。」

```
SELECT a.rule_name AS rule_a, b.rule_name AS rule_b, a.qty_bands && b.qty_bands AS overlap FROM purchase_band_rule a JOIN purchase_band_rule b ON a.rule_name < b.rule_name;
```

```
 rule_a | rule_b | overlap 
--------+--------+---------
 中段   | 兩端   | f
(1 row)
```

淑芬說：「只有一個組合，中段和兩端，overlap 是 f。兩條規則沒有重疊，所以每一筆只會對到一條。」

阿哲說：「接下來看看寫錯的多重範圍。先設一個儲存點 before_bad_multirange，再故意少寫最後的大括號。」

```
SAVEPOINT before_bad_multirange;
```

```
SAVEPOINT
```

```
SELECT '{[1,10),[20,30'::int4multirange;
```

```
ERROR:  malformed multirange literal: "{[1,10),[20,30"
LINE 1: SELECT '{[1,10),[20,30'::int4multirange;
               ^
DETAIL:  Unexpected end of input.
```

老周說：「出現錯誤，說這是格式不對的多重範圍文字，下面還有一行說明，意思是內容提早結束了。提示變成 island_light=!>。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_bad_multirange;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*>，交易可以繼續。」

阿哲說：「看完了，ROLLBACK，把交易裡建立的新資料表退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「提示回到 island_light=>。看看目前有哪些資料表。」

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

淑芬說：「只有 purchase 和 vendor，purchase_band_rule 已經退回了。」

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

阿哲說：「好。今天看到多重範圍可以用一個值放好幾段不連續的範圍。int4multirange 放整數範圍，datemultirange 放日期範圍，外面用大括號包起來。重疊或相鄰的範圍會合併成一段，順序顛倒的範圍會排好，中間有空隙的範圍保持分開。unnest 把多重範圍拆成一段一段，lower 和 upper 取出整體最前面的下界和最後面的上界。@> 判斷多重範圍是否包含某個值，&& 判斷多重範圍和一個範圍或另一個多重範圍是否重疊。加號、乘號和減號可以做聯集、交集和差集。多重範圍可以當成資料表的一欄，存進兩端和中段這類規則之後，就能把每一筆進貨對到所屬的規則。多重範圍少了大括號會出現錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十四篇終端機畫面：用多重範圍把幾段不連續的範圍放在一起](/images/posts/pg-58-multirange/terminal.png)

