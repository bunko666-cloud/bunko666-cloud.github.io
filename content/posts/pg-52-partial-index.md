---
title: "用部分索引只替符合條件的資料列建索引"
date: 2026-12-29T01:16:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "索引", "部分索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 MERGE 依來源決定新增或修改，這一篇用部分索引只替符合條件的資料列建索引。阿哲在交易裡替 purchase 的 qty 建立部分索引 purchase_big_qty_idx，條件是 WHERE qty >= 30，查看 purchase 的結構，以及查詢 pg_indexes，都看得到這個 WHERE 條件，原本的 purchase_qty_idx 仍然留著。EXPLAIN 查 qty 大於等於 30 和小於 30，兩次計畫都是 Seq Scan，因為資料表只有五筆。接著建立部分唯一索引 purchase_big_item_uidx，只要求 qty 大於等於 30 的列 item 不能重複。先設 SAVEPOINT，故意再放一筆數量 50 的攪拌棒，被擋下並出現 duplicate key value violates unique constraint，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。數量 5 的攪拌棒不符合條件，所以可以寫入，之後也退回。最後 ROLLBACK，兩個新索引都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 MERGE 依來源決定新增或修改](/posts/pg-51-merge/)

# 用部分索引只替符合條件的資料列建索引

淑芬說：「我查進貨的時候，最常挑的是數量比較多的品項，例如三十以上的。數量少的那些，我很少特別去找。」

老周說：「第三十一篇替 qty 加上索引的時候，是整張表每一列都放進索引。如果只有一部分的列常常被查，索引裡也要把其他列一起放進去嗎。」

阿哲說：「不一定。建立索引的時候，可以在後面加上 WHERE，只替符合條件的資料列建索引。這種索引叫做部分索引。不符合條件的列不會放進這個索引，索引裡只留下我們在意的那一部分。」

淑芬說：「那原本的索引會被換掉嗎。」

阿哲說：「不會。部分索引是另外建立的，原本的 purchase_qty_idx 還是留著。今天在交易裡建立，看完之後再退回，不動 purchase 和 vendor。」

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

淑芬說：「五筆。數量三十以上的是攪拌棒 80、糖包 30、紙杯 40，一共三筆。咖啡豆 12 和茶包 28 不到三十。」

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

老周說：「下面的 Indexes 有兩個，purchase_qty_idx 和 purchase_supplier_idx。」

阿哲說：「再用 \di 看一次目前所有的索引。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx，還有 vendor 的主鍵 vendor_pkey。」

阿哲說：「好。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「現在建立部分索引。CREATE INDEX 後面寫索引名稱 purchase_big_qty_idx，ON purchase (qty) 表示替 purchase 的 qty 建索引，最後加上 WHERE qty >= 30，只替數量大於等於三十的列建索引。」

```
CREATE INDEX purchase_big_qty_idx ON purchase (qty) WHERE qty >= 30;
```

```
CREATE INDEX
```

阿哲說：「顯示 CREATE INDEX，表示建立好了。用 \d purchase 看看。」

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
    "purchase_big_qty_idx" btree (qty) WHERE qty >= 30
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「Indexes 多了一行 purchase_big_qty_idx，後面寫著 WHERE qty >= 30。原本的 purchase_qty_idx 也還在，它後面沒有 WHERE。」

淑芬說：「所以兩個索引都在 qty 上，差別是一個只收一部分的列，一個收全部的列。」

阿哲說：「對。再用 \di+ 看索引清單，加號會多列出大小等資訊。」

```
\di+
```

```
                                                List of indexes
 Schema |         Name          | Type  | Owner |  Table   | Persistence | Access method | Size  | Description 
--------+-----------------------+-------+-------+----------+-------------+---------------+-------+-------------
 public | purchase_big_qty_idx  | index | box   | purchase | permanent   | btree         | 16 kB | 
 public | purchase_qty_idx      | index | box   | purchase | permanent   | btree         | 16 kB | 
 public | purchase_supplier_idx | index | box   | purchase | permanent   | btree         | 16 kB | 
 public | vendor_pkey           | index | box   | vendor   | permanent   | btree         | 16 kB | 
(4 rows)
```

老周說：「清單裡有四個索引，多了 purchase_big_qty_idx。大小那一欄，四個都是 16 kB。」

阿哲說：「對。部分索引只收一部分的列，資料多的時候通常會比較小。不過我們的表只有五筆，這裡四個索引顯示的大小都是 16 kB，看不出差別，就照畫面上記下來。」

阿哲說：「\di+ 沒有列出索引的定義。可以查 pg_indexes 這個系統檢視，看 indexdef 這一欄。」

```
SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'purchase' ORDER BY indexname;
```

```
       indexname       |                                         indexdef                                         
-----------------------+------------------------------------------------------------------------------------------
 purchase_big_qty_idx  | CREATE INDEX purchase_big_qty_idx ON public.purchase USING btree (qty) WHERE (qty >= 30)
 purchase_qty_idx      | CREATE INDEX purchase_qty_idx ON public.purchase USING btree (qty)
 purchase_supplier_idx | CREATE INDEX purchase_supplier_idx ON public.purchase USING btree (supplier)
(3 rows)
```

老周說：「purchase_big_qty_idx 的定義最後有 WHERE (qty >= 30)，另外兩個索引的定義後面沒有條件。」

淑芬說：「那查數量三十以上的時候，會用到這個部分索引嗎。」

阿哲說：「用 EXPLAIN 看查詢計畫就知道。第五十六篇看過，我們的表很小，就算有索引，計畫也可能是 Seq Scan。先看符合條件的查詢，qty 大於等於 30。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase WHERE qty >= 30;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=2 width=68)
   Filter: (qty >= 30)
(2 rows)
```

老周說：「計畫寫的是 Seq Scan on purchase，下面一行是 Filter: (qty >= 30)。沒有出現索引掃描。」

阿哲說：「是的。purchase 只有五筆，從頭讀一遍的成本很低，規劃器就選了 Seq Scan，沒有用部分索引，也沒有用原本的 purchase_qty_idx。這是這張小表上實際出現的計畫。」

阿哲說：「再看不符合部分索引條件的查詢，qty 小於 30。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase WHERE qty < 30;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=2 width=68)
   Filter: (qty < 30)
(2 rows)
```

淑芬說：「這一次也是 Seq Scan，下面一行是 Filter: (qty < 30)。」

阿哲說：「對。部分索引只收 qty 大於等於 30 的列，所以 qty 小於 30 的查詢本來就不能靠它找到那些列。這一次兩種查詢的計畫都是 Seq Scan。之後資料變多，規劃器可能會改選別的做法，到時候再看計畫就知道了。」

老周說：「部分索引除了查詢，還能拿來限制資料嗎。」

阿哲說：「可以。把部分索引建成唯一索引，就只要求符合條件的列不能重複，不符合條件的列不受這個限制。例如，數量三十以上的品項，同一個品項只能有一筆；數量不到三十的，就不在這個限制裡。」

```
CREATE UNIQUE INDEX purchase_big_item_uidx ON purchase (item) WHERE qty >= 30;
```

```
CREATE INDEX
```

阿哲說：「CREATE UNIQUE INDEX 建立唯一索引，ON purchase (item) 表示檢查 item，WHERE qty >= 30 表示只檢查數量大於等於三十的列。再用 \d purchase 看看。」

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
    "purchase_big_item_uidx" UNIQUE, btree (item) WHERE qty >= 30
    "purchase_big_qty_idx" btree (qty) WHERE qty >= 30
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「多了一行 purchase_big_item_uidx，前面寫 UNIQUE，後面寫 WHERE qty >= 30。」

阿哲說：「先設一個 SAVEPOINT，名字叫 before_dup，再故意放一筆攪拌棒，數量 50。攪拌棒原本就有一筆，數量 80，兩筆都大於等於三十。」

```
SAVEPOINT before_dup;
```

```
SAVEPOINT
```

```
INSERT INTO purchase (item, qty, supplier) VALUES ('攪拌棒', 50, '青山紙品');
```

```
ERROR:  duplicate key value violates unique constraint "purchase_big_item_uidx"
DETAIL:  Key (item)=(攪拌棒) already exists.
```

淑芬說：「出現 ERROR，寫著 duplicate key value violates unique constraint，後面是 purchase_big_item_uidx。下一行 DETAIL 寫著 Key (item)=(攪拌棒) already exists。」

老周說：「提示也從 island_light=*> 變成 island_light=!>，表示交易裡剛剛有錯誤。」

阿哲說：「對。回到 SAVEPOINT before_dup，就可以繼續在交易裡做事。」

```
ROLLBACK TO SAVEPOINT before_dup;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*> 了。」

阿哲說：「再試一次不符合條件的情況。設 SAVEPOINT before_small，放一筆攪拌棒，數量改成 5。5 不到三十，所以這一筆不在部分唯一索引的範圍裡。」

```
SAVEPOINT before_small;
```

```
SAVEPOINT
```

```
INSERT INTO purchase (item, qty, supplier) VALUES ('攪拌棒', 5, '青山紙品');
```

```
INSERT 0 1
```

老周說：「這一次顯示 INSERT 0 1，寫進去了。查一下。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item, qty;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |   5 | 青山紙品
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

淑芬說：「六筆，攪拌棒有兩筆，一筆數量 5，一筆數量 80。」

阿哲說：「對。數量 5 的攪拌棒不符合 WHERE qty >= 30，所以部分唯一索引沒有擋它。如果是一般的唯一索引，建在 item 上，這一筆也會被擋下來。回到 SAVEPOINT before_small，把這一筆退掉。」

```
ROLLBACK TO SAVEPOINT before_small;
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

老周說：「回到五筆，攪拌棒只剩數量 80 那一筆。」

阿哲說：「好。退回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，交易結束了。」

阿哲說：「看看資料表。」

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

老周說：「只有 purchase 和 vendor 兩張。」

阿哲說：「看看 purchase 的資料。」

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

淑芬說：「還是五筆，咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

阿哲說：「看看 vendor。」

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

老周說：「三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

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

淑芬說：「Indexes 只剩 purchase_qty_idx 和 purchase_supplier_idx，兩個部分索引都退回了。」

阿哲說：「看看索引清單。」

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

阿哲說：「看看函式。」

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

老周說：「看看自己建立的型別。」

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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx、vendor_pkey，檢視是 purchase_with_city 和 vendor_purchase_count。沒有實體化檢視，沒有序號，沒有自己建立的函式，沒有觸發器，沒有 domain，也沒有自己建立的型別，schema 只有 public。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 CREATE INDEX 後面加上 WHERE，就能建立部分索引，只替符合條件的資料列建索引。\d purchase 和 pg_indexes 的 indexdef 都看得到這個 WHERE 條件，原本的索引也會一起留著。在這張只有五筆的表上，EXPLAIN 看到的計畫是 Seq Scan，沒有用到索引，我們就照實際的計畫記下來。部分索引加上 UNIQUE，就成為部分唯一索引，只要求符合條件的列不能重複；不符合條件的列，就算值重複也可以寫入。交易裡出錯時，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第六十八篇終端機畫面：用部分索引只替符合條件的資料列建索引](/images/posts/pg-52-partial-index/terminal.png)
