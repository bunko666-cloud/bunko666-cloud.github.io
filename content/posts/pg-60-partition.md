---
title: "用分割表把資料依範圍分開放"
date: 2026-12-29T01:48:04+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "分割表", "範圍"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用排除條件避免範圍互相重疊，這一篇用分割表把資料依範圍分開放。阿哲在交易裡建立分割表 purchase_part，用 PARTITION BY RANGE (qty) 依數量分割，再建立三個分割區，分別是數量 1 到 20、20 到 40、40 到 100。用描述資料表的指令可以看到分割鍵和三個分割區的範圍。把 purchase 的五筆複製進 purchase_part 之後，用 tableoid::regclass 看出每一筆放在哪個分割區：咖啡豆 12 在第一個分割區，茶包 28 和糖包 30 在第二個分割區，紙杯 40 和攪拌棒 80 在第三個分割區。查詢上層的 purchase_part 會把五筆一起列出來，也可以直接查詢某一個分割區。對限定數量 20 到 40 的查詢使用 EXPLAIN，計畫只掃描 purchase_part_20_40，沒有限定範圍的查詢則用 Append 掃描三個分割區。放入數量 120 的資料時，因為不在任何分割區的範圍內，出現找不到分割區的錯誤，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，分割表和分割區都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用排除條件避免範圍互相重疊](/posts/pg-59-exclude/)

# 用分割表把資料依範圍分開放

淑芬說：「上一篇用排除條件，讓互相重疊的範圍不能寫進同一張表。我在想另一件事。進貨資料以後如果愈來愈多，我想把數量少的、中間的、數量多的分開放，查其中一段的時候比較清楚。」

老周說：「月底對帳的時候，我也常常只看數量在某一段的進貨。如果資料能照數量分開放，看起來會比較有條理。」

阿哲說：「可以用分割表。分割表本身是一張上層的資料表，下面再分成幾個分割區，每一個分割區負責一段範圍。寫入的時候，資料庫會依照分割鍵的值，把資料放進對應的分割區。」

淑芬說：「那查詢的時候，要一個一個分割區去查嗎。」

阿哲說：「不用。查詢上層的資料表，就會把各個分割區的資料一起列出來。如果只想看某一個分割區，也可以直接查那個分割區。」

老周說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立新的分割表，把 purchase 的資料複製過去看，看完之後 ROLLBACK，分割表和分割區都會退回。」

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

阿哲說：「開始交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回應是 BEGIN，提示變成 island_light=*>。」

阿哲說：「建立分割表 purchase_part，欄位和 purchase 一樣，是 item、qty、supplier。最後加上 PARTITION BY RANGE (qty)，表示依照 qty 的範圍來分割。」

```
CREATE TABLE purchase_part (item text, qty integer, supplier text) PARTITION BY RANGE (qty);
```

```
CREATE TABLE
```

淑芬說：「回應是 CREATE TABLE。這樣就分好了嗎。」

阿哲說：「還沒有。現在只有上層的資料表，還沒有分割區。接下來建立第一個分割區 purchase_part_1_20，範圍是 FROM (1) TO (20)。」

```
CREATE TABLE purchase_part_1_20 PARTITION OF purchase_part FOR VALUES FROM (1) TO (20);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「再建立第二個分割區 purchase_part_20_40，範圍是 FROM (20) TO (40)。」

```
CREATE TABLE purchase_part_20_40 PARTITION OF purchase_part FOR VALUES FROM (20) TO (40);
```

```
CREATE TABLE
```

老周說：「也是 CREATE TABLE。」

阿哲說：「最後建立第三個分割區 purchase_part_40_100，範圍是 FROM (40) TO (100)。」

```
CREATE TABLE purchase_part_40_100 PARTITION OF purchase_part FOR VALUES FROM (40) TO (100);
```

```
CREATE TABLE
```

淑芬說：「三個分割區都建立好了。範圍的邊界怎麼算，例如數量剛好是 20 的，會放在哪一個。」

阿哲說：「FROM 後面的值包含在內，TO 後面的值不包含在內。所以第一個分割區是 1 到 19，第二個分割區從 20 開始，到 39 為止，第三個分割區從 40 開始，到 99 為止。數量 20 會放在第二個分割區。」

老周說：「用 \d+ 看一下 purchase_part，確認分割區。」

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

淑芬說：「標題寫著 Partitioned table，表示這是分割表。下面有 Partition key: RANGE (qty)，再下面的 Partitions 列出三個分割區和各自的範圍，和剛才建立的一樣。」

阿哲說：「把 purchase 的五筆複製進 purchase_part。寫入的時候只要寫上層的資料表名稱，資料庫會自己決定每一筆放進哪個分割區。」

```
INSERT INTO purchase_part SELECT item, qty, supplier FROM purchase;
```

```
INSERT 0 5
```

老周說：「INSERT 0 5，寫入五筆。」

阿哲說：「看看每一筆放在哪個分割區。tableoid 是每一列實際所在的資料表，轉成 regclass 之後會顯示資料表名稱，這裡把它取名為 part。」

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

淑芬說：「咖啡豆 12 在 purchase_part_1_20。茶包 28 和糖包 30 在 purchase_part_20_40。紙杯 40 和攪拌棒 80 在 purchase_part_40_100。」

老周說：「紙杯的數量剛好是 40，放在第三個分割區。這和剛才說的一樣，FROM (40) 包含 40。」

阿哲說：「查詢上層的 purchase_part，看看五筆會不會一起列出來。」

```
SELECT item, qty, supplier FROM purchase_part ORDER BY item;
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

淑芬說：「五筆都在，順序和 purchase 一樣。雖然資料分開放在三個分割區，查詢上層的資料表就能一起看到。」

阿哲說：「如果只想看第二個分割區，也可以直接查詢 purchase_part_20_40。」

```
SELECT item, qty, supplier FROM purchase_part_20_40 ORDER BY item;
```

```
 item | qty | supplier 
------+-----+----------
 糖包 |  30 | 青山紙品
 茶包 |  28 | 山嵐茶行
(2 rows)
```

老周說：「兩筆，糖包 30 和茶包 28。直接查詢分割區，只會看到放在那個分割區裡的資料。」

淑芬說：「如果查詢上層的資料表，但是條件只限定在一段範圍，資料庫會去看每一個分割區嗎。」

阿哲說：「用 EXPLAIN 看看。查詢 purchase_part，條件是 qty 大於等於 20，而且小於 40。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase_part WHERE qty >= 20 AND qty < 40;
```

```
                                    QUERY PLAN                                     
-----------------------------------------------------------------------------------
 Seq Scan on purchase_part_20_40 purchase_part  (cost=0.00..22.75 rows=4 width=68)
   Filter: ((qty >= 20) AND (qty < 40))
(2 rows)
```

老周說：「計畫只有一行 Seq Scan on purchase_part_20_40，下面一行是 Filter，條件是 qty 大於等於 20 而且小於 40。沒有出現另外兩個分割區。」

阿哲說：「這是實際跑出來的計畫。條件限定在 20 到 40 之間，這一段只會落在 purchase_part_20_40，所以計畫裡只掃描這個分割區。這裡沒有增加資料，也沒有調整設定，就是這五筆資料跑出來的結果。」

淑芬說：「那沒有限定範圍的時候呢。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase_part;
```

```
                                          QUERY PLAN                                          
----------------------------------------------------------------------------------------------
 Append  (cost=0.00..68.25 rows=2550 width=68)
   ->  Seq Scan on purchase_part_1_20 purchase_part_1  (cost=0.00..18.50 rows=850 width=68)
   ->  Seq Scan on purchase_part_20_40 purchase_part_2  (cost=0.00..18.50 rows=850 width=68)
   ->  Seq Scan on purchase_part_40_100 purchase_part_3  (cost=0.00..18.50 rows=850 width=68)
(4 rows)
```

老周說：「這次是 Append，下面列出三個 Seq Scan，分別掃描 purchase_part_1_20、purchase_part_20_40 和 purchase_part_40_100。」

阿哲說：「沒有限定範圍，就要把三個分割區都看過，所以三個分割區都出現在計畫裡。兩個計畫放在一起比較，可以看出條件限定範圍時的差別。」

阿哲說：「最後試一筆不在任何分割區範圍內的資料。先設儲存點 before_outside，再放入茶葉罐，數量 120，供應商山嵐茶行。第三個分割區只到 100 之前，120 不在任何一段裡。」

```
SAVEPOINT before_outside;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
INSERT INTO purchase_part VALUES ('茶葉罐', 120, '山嵐茶行');
```

```
ERROR:  no partition of relation "purchase_part" found for row
DETAIL:  Partition key of the failing row contains (qty) = (120).
```

淑芬說：「出現錯誤，說找不到 purchase_part 的分割區可以放這一列。下面一行說明，這一列的分割鍵 qty 是 120。提示變成 island_light=!>。」

阿哲說：「分割表只接受落在某個分割區範圍內的資料。如果以後需要放更大的數量，就要另外建立對應範圍的分割區。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_outside;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK，提示回到 island_light=*>。數一下 purchase_part 有幾筆。」

```
SELECT count(*) FROM purchase_part;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「還是五筆，數量 120 的那一筆沒有寫進去。」

阿哲說：「看完了，ROLLBACK，把交易裡建立的分割表和分割區一起退回。」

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

淑芬說：「只有 purchase 和 vendor，分割表和三個分割區都已經退回了。」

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

阿哲說：「好。今天看到分割表可以把資料依範圍分開放。先建立上層的資料表，加上 PARTITION BY RANGE (欄位)，再一個一個建立分割區，寫明 FOR VALUES FROM 和 TO。FROM 的值包含在內，TO 的值不包含在內，所以數量 40 放在從 40 開始的分割區。用 \d+ 可以看到分割鍵和各個分割區的範圍。寫入時只要寫上層的資料表，資料庫會把每一筆放進對應的分割區，用 tableoid::regclass 可以看出每一筆實際放在哪裡。查詢上層的資料表會把各個分割區的資料一起列出來，也可以直接查詢某一個分割區。條件限定在一段範圍時，EXPLAIN 的計畫只掃描對應的分割區，沒有限定範圍時則會掃描各個分割區。不在任何分割區範圍內的資料會出現找不到分割區的錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十六篇終端機畫面：用分割表把資料依範圍分開放](/images/posts/pg-60-partition/terminal.png)
