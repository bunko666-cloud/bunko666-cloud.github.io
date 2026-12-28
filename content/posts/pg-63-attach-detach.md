---
title: "用 ATTACH 和 DETACH 接上或卸下分割區"
date: 2026-12-29T02:01:43+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "分割表", "ATTACH", "DETACH"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用雜湊分割把資料分散到幾個分割區，這一篇用 ATTACH 和 DETACH 接上或卸下分割區。阿哲在交易裡建立依數量範圍分割的 purchase_part，只先建立 1 到 20 和 40 到 100 兩個分割區，把落在這兩段的三筆複製進去。接著另外建立一張欄位相同的普通資料表 purchase_part_20_40，放入落在 20 到 40 這一段的茶包和糖包，再用 ALTER TABLE purchase_part ATTACH PARTITION 把它接成 20 到 40 的分割區。接上之後，查詢上層的資料表會列出五筆，用 tableoid::regclass 和描述資料表的指令可以看出它已經是分割區。再用 DETACH PARTITION 卸下，卸下的資料表仍然保有茶包和糖包兩筆，上層的查詢則不再包含這兩筆。另外準備一張放著紙杯 40 和攪拌棒 80 的資料表，試著把它接成 20 到 40 的分割區，因為有資料落在範圍外而出現錯誤，先設儲存點，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後把 purchase_part_20_40 再接回去，然後 ROLLBACK，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用雜湊分割把資料分散到幾個分割區](/posts/pg-62-hash-partition/)

# 用 ATTACH 和 DETACH 接上或卸下分割區

淑芬說：「前面用範圍分割的時候，分割區是直接在分割表底下建立的。如果已經有一張普通的資料表，裡面剛好放著某一段範圍的資料，能不能把它變成分割區。」

阿哲說：「可以。用 ATTACH PARTITION，就能把一張已經存在的資料表接成分割表的一個分割區。反過來，用 DETACH PARTITION，可以把一個分割區從分割表卸下來，變回一張普通的資料表。」

老周說：「卸下來之後，裡面的資料會不見嗎。」

阿哲說：「不會。卸下來的分割區只是不再屬於分割表，資料表和裡面的資料都還在，只是查詢分割表的時候不會再看到它。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立新的分割表和資料表，看完之後 ROLLBACK，全部退回。」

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

淑芬說：「五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。港口杯行目前沒有進貨。」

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

阿哲說：「開始交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回應是 BEGIN，提示變成 island_light=*>。」

阿哲說：「建立分割表 purchase_part，欄位和 purchase 一樣，最後加上 PARTITION BY RANGE (qty)，表示依照數量的範圍來分割。範圍沿用前面範圍分割那一篇的三段：1 到 20、20 到 40、40 到 100。」

```
CREATE TABLE purchase_part (item text, qty integer, supplier text) PARTITION BY RANGE (qty);
```

```
CREATE TABLE
```

淑芬說：「回應是 CREATE TABLE。」

阿哲說：「這次只建立其中兩個分割區。先建立 purchase_part_1_20，範圍是 1 到 20。」

```
CREATE TABLE purchase_part_1_20 PARTITION OF purchase_part FOR VALUES FROM (1) TO (20);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「再建立 purchase_part_40_100，範圍是 40 到 100。中間 20 到 40 這一段先不建立，留給等一下要接上來的資料表。」

```
CREATE TABLE purchase_part_40_100 PARTITION OF purchase_part FOR VALUES FROM (40) TO (100);
```

```
CREATE TABLE
```

淑芬說：「看一下 purchase_part，確認分割區。」

```
\d+ purchase_part
```

```
                                 Partitioned table "public.purchase_part"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: RANGE (qty)
Partitions:
    purchase_part_1_20 FOR VALUES FROM (1) TO (20)
    purchase_part_40_100 FOR VALUES FROM (40) TO (100)
```

淑芬說：「標題寫著 Partitioned table，表示這是分割表。Partition key 是 RANGE (qty)，下面的 Partitions 只有兩個分割區，一個是 1 到 20，一個是 40 到 100。中間 20 到 40 這一段確實還沒有分割區。」

阿哲說：「把 purchase 的資料複製進 purchase_part，只挑數量小於 20，或者數量大於等於 40 的。落在 20 到 40 的資料，現在沒有分割區可以放。」

```
INSERT INTO purchase_part SELECT item, qty, supplier FROM purchase WHERE qty < 20 OR qty >= 40;
```

```
INSERT 0 3
```

老周說：「INSERT 0 3，寫入三筆。」

阿哲說：「看看這三筆放在哪個分割區。」

```
SELECT tableoid::regclass AS part, item, qty, supplier FROM purchase_part ORDER BY qty;
```

```
         part         |  item  | qty | supplier 
----------------------+--------+-----+----------
 purchase_part_1_20   | 咖啡豆 |  12 | 山嵐茶行
 purchase_part_40_100 | 紙杯   |  40 | 青山紙品
 purchase_part_40_100 | 攪拌棒 |  80 | 青山紙品
(3 rows)
```

淑芬說：「咖啡豆 12 在 purchase_part_1_20，紙杯 40 和攪拌棒 80 在 purchase_part_40_100。茶包 28 和糖包 30 沒有進來。」

阿哲說：「接著建立一張普通的資料表 purchase_part_20_40，欄位和 purchase_part 一樣，是 item、qty、supplier。這張表建立的時候不寫 PARTITION OF，所以它現在和分割表沒有關係。」

```
CREATE TABLE purchase_part_20_40 (item text, qty integer, supplier text);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「把 purchase 裡數量大於等於 20 而且小於 40 的資料放進去，也就是剛才沒有進分割表的那一段。」

```
INSERT INTO purchase_part_20_40 SELECT item, qty, supplier FROM purchase WHERE qty >= 20 AND qty < 40;
```

```
INSERT 0 2
```

淑芬說：「INSERT 0 2，寫入兩筆。」

```
SELECT item, qty, supplier FROM purchase_part_20_40 ORDER BY qty;
```

```
 item | qty | supplier 
------+-----+----------
 茶包 |  28 | 山嵐茶行
 糖包 |  30 | 青山紙品
(2 rows)
```

淑芬說：「茶包 28 和糖包 30，兩筆都落在 20 到 40 這一段。」

老周說：「看一下這張表的描述。」

```
\d+ purchase_part_20_40
```

```
                                    Table "public.purchase_part_20_40"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Access method: heap
```

老周說：「標題是 Table，下面只有欄位和 Access method: heap，沒有寫它是誰的分割區。它現在就是一張普通的資料表。」

阿哲說：「現在把這張表接成分割區。用 ALTER TABLE purchase_part ATTACH PARTITION purchase_part_20_40 FOR VALUES FROM (20) TO (40)，表示把 purchase_part_20_40 接成 purchase_part 的分割區，負責 20 到 40 這一段。」

```
ALTER TABLE purchase_part ATTACH PARTITION purchase_part_20_40 FOR VALUES FROM (20) TO (40);
```

```
ALTER TABLE
```

淑芬說：「回應是 ALTER TABLE。接上的時候，資料庫會檢查表裡的每一筆是不是都落在這一段範圍裡。茶包 28 和糖包 30 都在範圍內，所以接得上。」

阿哲說：「查詢上層的 purchase_part。」

```
SELECT item, qty, supplier FROM purchase_part ORDER BY qty;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 攪拌棒 |  80 | 青山紙品
(5 rows)
```

老周說：「五筆都在了。剛才只有三筆，接上之後，茶包 28 和糖包 30 也一起列出來。」

阿哲說：「看看每一筆實際放在哪個分割區。」

```
SELECT tableoid::regclass AS part, item, qty, supplier FROM purchase_part ORDER BY qty;
```

```
         part         |  item  | qty | supplier 
----------------------+--------+-----+----------
 purchase_part_1_20   | 咖啡豆 |  12 | 山嵐茶行
 purchase_part_20_40  | 茶包   |  28 | 山嵐茶行
 purchase_part_20_40  | 糖包   |  30 | 青山紙品
 purchase_part_40_100 | 紙杯   |  40 | 青山紙品
 purchase_part_40_100 | 攪拌棒 |  80 | 青山紙品
(5 rows)
```

淑芬說：「咖啡豆 12 在 purchase_part_1_20，茶包 28 和糖包 30 在 purchase_part_20_40，紙杯 40 和攪拌棒 80 在 purchase_part_40_100。原本普通的資料表，現在放著中間這一段的資料。」

阿哲說：「再看一次 purchase_part 的描述。」

```
\d+ purchase_part
```

```
                                 Partitioned table "public.purchase_part"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: RANGE (qty)
Partitions:
    purchase_part_1_20 FOR VALUES FROM (1) TO (20)
    purchase_part_20_40 FOR VALUES FROM (20) TO (40)
    purchase_part_40_100 FOR VALUES FROM (40) TO (100)
```

老周說：「Partitions 下面現在有三個分割區，中間多了 purchase_part_20_40，範圍是 20 到 40。」

阿哲說：「也看一下 purchase_part_20_40 自己的描述。」

```
\d+ purchase_part_20_40
```

```
                                    Table "public.purchase_part_20_40"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition of: purchase_part FOR VALUES FROM (20) TO (40)
Partition constraint: ((qty IS NOT NULL) AND (qty >= 20) AND (qty < 40))
Access method: heap
```

淑芬說：「和接上之前不一樣了。下面多了 Partition of: purchase_part FOR VALUES FROM (20) TO (40)，還有一行 Partition constraint，寫明數量不能是空值，要大於等於 20 而且小於 40。」

阿哲說：「接下來反過來，把這個分割區卸下來。用 ALTER TABLE purchase_part DETACH PARTITION purchase_part_20_40。」

```
ALTER TABLE purchase_part DETACH PARTITION purchase_part_20_40;
```

```
ALTER TABLE
```

老周說：「回應是 ALTER TABLE。」

阿哲說：「查詢上層的 purchase_part。」

```
SELECT item, qty, supplier FROM purchase_part ORDER BY qty;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 紙杯   |  40 | 青山紙品
 攪拌棒 |  80 | 青山紙品
(3 rows)
```

淑芬說：「剩三筆，咖啡豆 12、紙杯 40 和攪拌棒 80。茶包和糖包不在裡面了。」

老周說：「那這兩筆是不是被刪掉了。」

阿哲說：「直接查詢 purchase_part_20_40 看看。」

```
SELECT item, qty, supplier FROM purchase_part_20_40 ORDER BY qty;
```

```
 item | qty | supplier 
------+-----+----------
 茶包 |  28 | 山嵐茶行
 糖包 |  30 | 青山紙品
(2 rows)
```

老周說：「茶包 28 和糖包 30 都還在。卸下只是讓它離開分割表，資料沒有被刪掉。」

阿哲說：「看一下 purchase_part 的描述。」

```
\d+ purchase_part
```

```
                                 Partitioned table "public.purchase_part"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: RANGE (qty)
Partitions:
    purchase_part_1_20 FOR VALUES FROM (1) TO (20)
    purchase_part_40_100 FOR VALUES FROM (40) TO (100)
```

淑芬說：「Partitions 下面又只剩兩個分割區，1 到 20 和 40 到 100。」

阿哲說：「再看 purchase_part_20_40 的描述。」

```
\d+ purchase_part_20_40
```

```
                                    Table "public.purchase_part_20_40"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Access method: heap
```

老周說：「Partition of 和 Partition constraint 那兩行都不見了，又變回接上之前的樣子，是一張普通的資料表。」

淑芬說：「如果要接上的資料表裡，有資料不在寫明的範圍內，會怎麼樣。」

阿哲說：「準備一張 purchase_part_wrong，欄位一樣。」

```
CREATE TABLE purchase_part_wrong (item text, qty integer, supplier text);
```

```
CREATE TABLE
```

阿哲說：「把 purchase 裡數量大於等於 40 的資料放進去。」

```
INSERT INTO purchase_part_wrong SELECT item, qty, supplier FROM purchase WHERE qty >= 40;
```

```
INSERT 0 2
```

老周說：「INSERT 0 2。」

```
SELECT item, qty, supplier FROM purchase_part_wrong ORDER BY qty;
```

```
  item  | qty | supplier 
--------+-----+----------
 紙杯   |  40 | 青山紙品
 攪拌棒 |  80 | 青山紙品
(2 rows)
```

淑芬說：「紙杯 40 和攪拌棒 80。這兩筆都在 40 以上，不在 20 到 40 這一段。」

阿哲說：「先設儲存點 before_wrong_attach，再試著把 purchase_part_wrong 接成 20 到 40 的分割區。」

```
SAVEPOINT before_wrong_attach;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
ALTER TABLE purchase_part ATTACH PARTITION purchase_part_wrong FOR VALUES FROM (20) TO (40);
```

```
ERROR:  partition constraint of relation "purchase_part_wrong" is violated by some row
```

淑芬說：「出現錯誤，說 purchase_part_wrong 的分割區限制被某些資料違反了。提示變成 island_light=!>。」

阿哲說：「接上的時候，資料庫會逐筆檢查。只要有一筆不在寫明的範圍裡，就不能接上。這樣可以確保分割區裡的資料都符合它負責的範圍。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_wrong_attach;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK，提示回到 island_light=*>。再看一次 purchase_part。」

```
\d+ purchase_part
```

```
                                 Partitioned table "public.purchase_part"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: RANGE (qty)
Partitions:
    purchase_part_1_20 FOR VALUES FROM (1) TO (20)
    purchase_part_40_100 FOR VALUES FROM (40) TO (100)
```

淑芬說：「Partitions 下面還是只有兩個分割區，purchase_part_wrong 沒有接上去。」

阿哲說：「剛才卸下的 purchase_part_20_40 還在，裡面的兩筆也符合 20 到 40 這一段，可以再接回去。」

```
ALTER TABLE purchase_part ATTACH PARTITION purchase_part_20_40 FOR VALUES FROM (20) TO (40);
```

```
ALTER TABLE
```

老周說：「回應是 ALTER TABLE。」

```
SELECT tableoid::regclass AS part, item, qty, supplier FROM purchase_part ORDER BY qty;
```

```
         part         |  item  | qty | supplier 
----------------------+--------+-----+----------
 purchase_part_1_20   | 咖啡豆 |  12 | 山嵐茶行
 purchase_part_20_40  | 茶包   |  28 | 山嵐茶行
 purchase_part_20_40  | 糖包   |  30 | 青山紙品
 purchase_part_40_100 | 紙杯   |  40 | 青山紙品
 purchase_part_40_100 | 攪拌棒 |  80 | 青山紙品
(5 rows)
```

淑芬說：「五筆又都在了，茶包 28 和糖包 30 回到 purchase_part_20_40。卸下來的分割區，只要資料符合範圍，就可以再接回去。」

阿哲說：「看完了，ROLLBACK，把交易裡建立的分割表和資料表一起退回。」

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

淑芬說：「只有 purchase 和 vendor，分割表和另外建立的資料表都已經退回了。」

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

阿哲說：「看看目前安裝了哪些擴充。」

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

淑芬說：「只有 plpgsql。purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到分割區不一定要直接在分割表底下建立，也可以把一張已經存在、欄位相同的普通資料表接上來。用 ALTER TABLE 分割表 ATTACH PARTITION 資料表 FOR VALUES FROM (下限) TO (上限)，就能把它接成負責這一段範圍的分割區。接上之後，查詢上層的資料表會把這張表裡的資料一起列出來，用 tableoid::regclass 可以看出每一筆放在哪個分割區，描述資料表時也會看到 Partition of 和 Partition constraint。用 ALTER TABLE 分割表 DETACH PARTITION 分割區，可以把分割區卸下來，變回普通的資料表，裡面的資料仍然保留，只是查詢上層的資料表時不再包含它們。卸下來的資料表，之後也可以再接回去。如果要接上的資料表裡有資料落在寫明的範圍外，會出現錯誤，提示會變成 island_light=!>，先設好儲存點，再用 ROLLBACK TO SAVEPOINT 回到先前的位置。」

下面是實際在終端機跑過的畫面。

![第七十九篇終端機畫面：用 ATTACH 和 DETACH 接上或卸下分割區](/images/posts/pg-63-attach-detach/terminal.png)
