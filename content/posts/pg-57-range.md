---
title: "用範圍型別表示一段數量或日期"
date: 2026-12-29T01:35:31+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "範圍型別", "int4range"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用複合型別把幾個欄位組成一個型別，這一篇用範圍型別表示一段數量或日期。阿哲在交易裡把文字轉成 int4range，看到左方括號表示包含下界、右圓括號表示不包含上界。兩端都用方括號，或兩端都用圓括號時，整數範圍會改寫成左包含、右不包含的形式。用 lower 和 upper 取出下界和上界，用 lower_inc 和 upper_inc 看兩端是否包含。用 @> 判斷範圍是否包含某個數量，找出 purchase 裡數量在範圍內的品項，用 && 判斷兩個範圍是否重疊。daterange 用同樣的寫法表示一段日期。接著建立新資料表 purchase_qty_band，qty_range 這一欄用 int4range，放入少量、一般、大量三段數量，再用 @> 把 purchase 的每一筆對到所屬的區間，用 && 確認三段之間沒有重疊。下界比上界大，或是範圍少了右括號，都會出現錯誤，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，新資料表退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用複合型別把幾個欄位組成一個型別](/posts/pg-56-composite/)

# 用範圍型別表示一段數量或日期

淑芬說：「上一篇把幾個欄位組成一個複合型別。採購的時候，我常常說的不是一個數字，而是一段範圍，例如數量在 10 到 40 之間，或是 12 月第一週。這種一段範圍，資料庫裡可以怎麼表示。」

老周說：「對帳的時候也一樣。我會把進貨數量分成少量、一般、大量，每一段都有自己的起點和終點。如果每一段都要寫成大於等於多少、小於多少，條件會變得很長。」

阿哲說：「PostgreSQL 有範圍型別，一個值就可以表示一段範圍。int4range 表示一段整數，適合放數量。daterange 表示一段日期，適合放期間。範圍可以存進資料表，也可以直接拿來判斷某個值在不在裡面，或是兩段範圍有沒有重疊。」

淑芬說：「範圍的兩端，有時候要算進去，有時候不算。這個可以分得出來嗎。」

阿哲說：「可以。寫範圍的時候，左方括號表示包含下界，左圓括號表示不包含下界。右邊也一樣，右方括號表示包含上界，右圓括號表示不包含上界。」

老周說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡看範圍型別，也會建立一張新資料表，看完之後 ROLLBACK，新資料表會退回。」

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

阿哲說：「先寫一個整數範圍。單引號裡寫左方括號、10、逗號、40、右圓括號，再用兩個冒號轉成 int4range。」

```
SELECT '[10,40)'::int4range AS qty_range;
```

```
 qty_range 
-----------
 [10,40)
(1 row)
```

老周說：「結果就是 [10,40)，和寫進去的一樣。左邊是方括號，右邊是圓括號。」

阿哲說：「左方括號表示 10 包含在範圍裡，右圓括號表示 40 不包含在範圍裡。所以這個範圍是從 10 開始，到 40 之前為止。接著看看兩端都用方括號，和兩端都用圓括號的寫法。」

```
SELECT '[10,40]'::int4range AS closed_range, '(10,40)'::int4range AS open_range;
```

```
 closed_range | open_range 
--------------+------------
 [10,41)      | [11,40)
(1 row)
```

淑芬說：「咦，[10,40] 變成 [10,41)，(10,40) 變成 [11,40)。寫進去的樣子和顯示出來的不一樣。」

阿哲說：「整數是一個一個的，中間沒有別的整數。PostgreSQL 會把整數範圍改寫成左邊包含、右邊不包含的形式。[10,40] 包含 40，所以右邊改成不包含 41，40 仍然在範圍裡。(10,40) 不包含 10，所以左邊改成包含 11，意思相同。」

老周說：「原來是同一段範圍換一種寫法。之後看到整數範圍，多半會是左邊方括號、右邊圓括號。」

阿哲說：「對。接著用 lower 和 upper 取出範圍的下界和上界。」

```
SELECT lower('[10,40)'::int4range) AS low, upper('[10,40)'::int4range) AS high;
```

```
 low | high 
-----+------
  10 |   40
(1 row)
```

淑芬說：「low 是 10，high 是 40。lower 取出下界，upper 取出上界。」

阿哲說：「upper 取出的是寫在右邊的 40，至於 40 有沒有包含在範圍裡，要另外看。用 lower_inc 和 upper_inc 可以知道兩端是否包含。」

```
SELECT lower_inc('[10,40)'::int4range) AS low_included, upper_inc('[10,40)'::int4range) AS high_included;
```

```
 low_included | high_included 
--------------+---------------
 t            | f
(1 row)
```

老周說：「low_included 是 t，upper_included 是 f。下界 10 包含在範圍裡，上界 40 不包含。」

阿哲說：「要判斷某個數量在不在範圍裡，用 @>。左邊放範圍，右邊放要判斷的值。這裡分別判斷 10、25 和 40。」

```
SELECT '[10,40)'::int4range @> 10 AS has_10, '[10,40)'::int4range @> 25 AS has_25, '[10,40)'::int4range @> 40 AS has_40;
```

```
 has_10 | has_25 | has_40 
--------+--------+--------
 t      | t      | f
(1 row)
```

淑芬說：「has_10 是 t，has_25 是 t，has_40 是 f。10 和 25 在範圍裡，40 不在。」

阿哲說：「把右邊換成 purchase 的 qty，就可以找出數量在這段範圍裡的品項。」

```
SELECT item, qty FROM purchase WHERE '[10,40)'::int4range @> qty ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
 茶包   |  28
(3 rows)
```

老周說：「三筆。咖啡豆 12、茶包 28、糖包 30。紙杯是 40，剛好在上界，不包含，所以沒有列出來。攪拌棒 80 超過範圍，也沒有列出來。」

阿哲說：「要判斷兩個範圍有沒有重疊，用 &&。左邊和右邊都放範圍。」

```
SELECT '[10,40)'::int4range && '[30,50)'::int4range AS overlap_30_50, '[10,40)'::int4range && '[40,60)'::int4range AS overlap_40_60;
```

```
 overlap_30_50 | overlap_40_60 
---------------+---------------
 t             | f
(1 row)
```

淑芬說：「[10,40) 和 [30,50) 重疊，結果是 t。[10,40) 和 [40,60) 的結果是 f。」

老周說：「第二個雖然都碰到 40，但是 [10,40) 不包含 40，[40,60) 從 40 開始，所以兩段沒有共同的數量。」

阿哲說：「對。接著看日期。daterange 的寫法和 int4range 一樣，只是裡面放的是日期。這裡寫 12 月 1 日到 12 月 8 日之前的一段。」

```
SELECT '[2026-12-01,2026-12-08)'::daterange AS week_range;
```

```
       week_range        
-------------------------
 [2026-12-01,2026-12-08)
(1 row)
```

淑芬說：「結果是 [2026-12-01,2026-12-08)，左邊包含 12 月 1 日，右邊不包含 12 月 8 日。」

阿哲說：「日期也可以用 lower 和 upper 取出兩端。」

```
SELECT lower('[2026-12-01,2026-12-08)'::daterange) AS first_day, upper('[2026-12-01,2026-12-08)'::daterange) AS end_day;
```

```
 first_day  |  end_day   
------------+------------
 2026-12-01 | 2026-12-08
(1 row)
```

老周說：「first_day 是 2026-12-01，end_day 是 2026-12-08。」

阿哲說：「用 @> 判斷某一天在不在這段日期裡。右邊的日期要轉成 date。」

```
SELECT '[2026-12-01,2026-12-08)'::daterange @> '2026-12-05'::date AS has_dec_05, '[2026-12-01,2026-12-08)'::daterange @> '2026-12-08'::date AS has_dec_08;
```

```
 has_dec_05 | has_dec_08 
------------+------------
 t          | f
(1 row)
```

淑芬說：「12 月 5 日是 t，在這段日期裡。12 月 8 日是 f，因為右邊不包含 12 月 8 日。」

阿哲說：「日期範圍也可以用 && 判斷重疊。這裡拿這一段和 12 月 6 日開始的另一段比較。」

```
SELECT '[2026-12-01,2026-12-08)'::daterange && '[2026-12-06,2026-12-12)'::daterange AS overlap_next_week;
```

```
 overlap_next_week 
-------------------
 t
(1 row)
```

老周說：「結果是 t。兩段都包含 12 月 6 日和 12 月 7 日，所以有重疊。」

淑芬說：「數量和日期的寫法一樣，學會一種，另一種也就會了。」

阿哲說：「對。接著把範圍存進資料表。建立新資料表 purchase_qty_band，band_name 放區間的名稱，qty_range 放這一段數量，型別用 int4range。」

```
CREATE TABLE purchase_qty_band (band_name text, qty_range int4range);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「用 \d 看看這張新資料表。」

```
\d purchase_qty_band
```

```
            Table "public.purchase_qty_band"
  Column   |   Type    | Collation | Nullable | Default 
-----------+-----------+-----------+----------+---------
 band_name | text      |           |          | 
 qty_range | int4range |           |          | 
```

淑芬說：「band_name 是 text，qty_range 是 int4range。範圍型別可以直接當成資料表的一欄。」

阿哲說：「放入三段數量。少量是 [1,20)，一般是 [20,40)，大量是 [40,100)。」

```
INSERT INTO purchase_qty_band VALUES ('少量', '[1,20)'), ('一般', '[20,40)'), ('大量', '[40,100)');
```

```
INSERT 0 3
```

老周說：「INSERT 0 3，放入三筆。」

阿哲說：「查出來看看，順便用 lower 和 upper 列出每一段的下界和上界，並依照下界排序。」

```
SELECT band_name, qty_range, lower(qty_range) AS low, upper(qty_range) AS high FROM purchase_qty_band ORDER BY low;
```

```
 band_name | qty_range | low | high 
-----------+-----------+-----+------
 少量      | [1,20)    |   1 |   20
 一般      | [20,40)   |  20 |   40
 大量      | [40,100)  |  40 |  100
(3 rows)
```

淑芬說：「少量 [1,20)，一般 [20,40)，大量 [40,100)。每一段的上界就是下一段的下界，而且上界不包含，所以三段接在一起，不會重複。」

阿哲說：「用 @> 把 purchase 和這張表連接起來，條件是 qty_range 包含 qty，就可以看到每一筆進貨屬於哪一段。」

```
SELECT p.item, p.qty, b.band_name FROM purchase p JOIN purchase_qty_band b ON b.qty_range @> p.qty ORDER BY p.item;
```

```
  item  | qty | band_name 
--------+-----+-----------
 咖啡豆 |  12 | 少量
 攪拌棒 |  80 | 大量
 糖包   |  30 | 一般
 紙杯   |  40 | 大量
 茶包   |  28 | 一般
(5 rows)
```

老周說：「五筆都對到了。咖啡豆 12 是少量，糖包 30 和茶包 28 是一般，紙杯 40 和攪拌棒 80 是大量。」

淑芬說：「紙杯剛好是 40，落在大量，因為一般的上界 40 不包含，大量的下界 40 包含。」

阿哲說：「對。再用 && 確認這三段彼此之間有沒有重疊。把這張表和自己連接，只留下名稱不同的組合。」

```
SELECT a.band_name AS band_a, b.band_name AS band_b, a.qty_range && b.qty_range AS overlap FROM purchase_qty_band a JOIN purchase_qty_band b ON a.band_name < b.band_name ORDER BY band_a, band_b;
```

```
 band_a | band_b | overlap 
--------+--------+---------
 一般   | 大量   | f
 一般   | 少量   | f
 大量   | 少量   | f
(3 rows)
```

淑芬說：「三個組合，一般和大量、一般和少量、大量和少量，overlap 都是 f。三段之間沒有重疊。」

阿哲說：「接下來看看寫錯的範圍。先設一個儲存點 before_bad_range，再寫一個下界比上界大的範圍。」

```
SAVEPOINT before_bad_range;
```

```
SAVEPOINT
```

```
SELECT '[40,10)'::int4range;
```

```
ERROR:  range lower bound must be less than or equal to range upper bound
LINE 1: SELECT '[40,10)'::int4range;
               ^
```

老周說：「出現錯誤，說範圍的下界必須小於或等於上界。提示變成 island_light=!>。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_bad_range;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*>，交易可以繼續。」

阿哲說：「再設一個儲存點 before_bad_literal，這次故意少寫右邊的括號。」

```
SAVEPOINT before_bad_literal;
```

```
SAVEPOINT
```

```
SELECT '[10,40'::int4range;
```

```
ERROR:  malformed range literal: "[10,40"
LINE 1: SELECT '[10,40'::int4range;
               ^
DETAIL:  Unexpected end of input.
```

老周說：「出現錯誤，說這是格式不對的範圍文字，下面還有一行說明，意思是內容提早結束了。提示又變成 island_light=!>。」

阿哲說：「回到這個儲存點。」

```
ROLLBACK TO SAVEPOINT before_bad_literal;
```

```
ROLLBACK
```

淑芬說：「提示又回到 island_light=*>。」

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

淑芬說：「只有 purchase 和 vendor，purchase_qty_band 已經退回了。」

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

阿哲說：「好。今天看到範圍型別可以用一個值表示一段數量或日期。int4range 放整數，daterange 放日期，寫法相同。左方括號表示包含下界，右圓括號表示不包含上界。整數範圍如果寫成別的括號組合，會改寫成左邊包含、右邊不包含的形式。lower 和 upper 取出下界和上界，lower_inc 和 upper_inc 可以看出兩端是否包含。@> 判斷範圍是否包含某個值，&& 判斷兩個範圍是否重疊。範圍型別可以當成資料表的一欄，存進幾段數量之後，就能把每一筆進貨對到所屬的區間。下界比上界大，或是範圍少了括號，都會出現錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十三篇終端機畫面：用範圍型別表示一段數量或日期](/images/posts/pg-57-range/terminal.png)

