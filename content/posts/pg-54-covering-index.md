---
title: "用 INCLUDE 把查詢要用的欄位放進索引"
date: 2026-12-29T01:23:30+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "索引", "INCLUDE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用運算式索引替算出來的值建索引，這一篇用 INCLUDE 把查詢要用的欄位放進索引。阿哲在交易裡建立 purchase_supplier_cover_idx，以 supplier 為鍵，INCLUDE 放進 item 和 qty。查看 purchase 的結構時看到 btree (supplier) INCLUDE (item, qty)，直接查看這個索引時，supplier 的 Key? 是 yes，item 和 qty 的 Key? 是 no；原本沒有 INCLUDE 的 purchase_supplier_idx 只有 supplier 一欄。pg_indexes 的 indexdef 也看得到 INCLUDE。查青山紙品和山嵐茶行的 supplier、item、qty，EXPLAIN 的計畫是 Seq Scan，因為資料表只有五筆。接著建立以 item 為鍵、INCLUDE 放 qty 的 purchase_item_cover_idx，查糖包的計畫也是 Seq Scan。故意在 INCLUDE 後面少寫括號，出現 syntax error，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，兩個新索引都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用運算式索引替算出來的值建索引](/posts/pg-53-expression-index/)

# 用 INCLUDE 把查詢要用的欄位放進索引

淑芬說：「我常常查某一家供應商的進貨，例如青山紙品。查的時候用的是供應商，可是我真正要看的，是那一家送來的品項和數量。」

老周說：「第三十一篇替 supplier 建的 purchase_supplier_idx，索引裡放的是 supplier。用供應商找到資料列之後，品項和數量是不是還要再回資料表去拿。」

阿哲說：「一般的索引是這樣。索引的鍵是用來查找的欄位，查詢還要的其他欄位，不一定放在索引裡。CREATE INDEX 可以在鍵的括號後面加上 INCLUDE，再接一組括號，把查詢要用、但不拿來查找的欄位一起放進索引。這樣的索引有時叫做覆蓋索引，因為查詢要用的欄位都被索引涵蓋了。」

淑芬說：「那原本的 purchase_supplier_idx 會被換掉嗎。」

阿哲說：「不會。帶 INCLUDE 的索引是另外建立的，原本的索引都會留著，剛好可以拿來對照。今天在交易裡建立，看完之後再退回，不動 purchase 和 vendor。」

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

老周說：「下面的 Indexes 有兩個，purchase_qty_idx 和 purchase_supplier_idx，都沒有 INCLUDE。」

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

阿哲說：「建立第一個帶 INCLUDE 的索引。CREATE INDEX 後面寫索引名稱 purchase_supplier_cover_idx，ON purchase 後面的括號裡寫 supplier，這是鍵。接著寫 INCLUDE，括號裡寫 item 和 qty，這是一起放進索引的欄位。」

```
CREATE INDEX purchase_supplier_cover_idx ON purchase (supplier) INCLUDE (item, qty);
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
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_cover_idx" btree (supplier) INCLUDE (item, qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「Indexes 多了一行 purchase_supplier_cover_idx，後面寫著 btree (supplier) INCLUDE (item, qty)。原本的 purchase_supplier_idx 也還在，它後面只有 btree (supplier)，沒有 INCLUDE。」

淑芬說：「同一個 supplier，一個索引後面多了 INCLUDE (item, qty)，一個沒有。」

阿哲說：「對。直接查看這個新索引本身，可以看到每一欄是不是鍵。」

```
\d purchase_supplier_cover_idx
```

```
Index "public.purchase_supplier_cover_idx"
  Column  |  Type   | Key? | Definition 
----------+---------+------+------------
 supplier | text    | yes  | supplier
 item     | text    | no   | item
 qty      | integer | no   | qty
btree, for table "public.purchase"
```

老周說：「有三欄。supplier 的 Key? 是 yes，item 和 qty 的 Key? 是 no。」

阿哲說：「對。Key? 是 yes 的 supplier 是鍵，用來查找。Key? 是 no 的 item 和 qty，是 INCLUDE 放進去的欄位，跟著存在索引裡，但不拿來當查找的鍵。再看原本沒有 INCLUDE 的 purchase_supplier_idx。」

```
\d purchase_supplier_idx
```

```
Index "public.purchase_supplier_idx"
  Column  | Type | Key? | Definition 
----------+------+------+------------
 supplier | text | yes  | supplier
btree, for table "public.purchase"
```

淑芬說：「這一個只有一欄 supplier，Key? 是 yes。沒有 item，也沒有 qty。」

阿哲說：「對。這就是有 INCLUDE 和沒有 INCLUDE 的差別。再查 pg_indexes 這個系統檢視，看 indexdef 這一欄。」

```
SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'purchase' ORDER BY indexname;
```

```
          indexname          |                                                indexdef                                                
-----------------------------+--------------------------------------------------------------------------------------------------------
 purchase_qty_idx            | CREATE INDEX purchase_qty_idx ON public.purchase USING btree (qty)
 purchase_supplier_cover_idx | CREATE INDEX purchase_supplier_cover_idx ON public.purchase USING btree (supplier) INCLUDE (item, qty)
 purchase_supplier_idx       | CREATE INDEX purchase_supplier_idx ON public.purchase USING btree (supplier)
(3 rows)
```

老周說：「purchase_supplier_cover_idx 的定義最後是 USING btree (supplier) INCLUDE (item, qty)。另外兩個索引的定義，最後只有括號裡的欄位。」

阿哲說：「再用 \di+ 看看索引的大小。」

```
\di+
```

```
                                                   List of indexes
 Schema |            Name             | Type  | Owner |  Table   | Persistence | Access method | Size  | Description 
--------+-----------------------------+-------+-------+----------+-------------+---------------+-------+-------------
 public | purchase_qty_idx            | index | box   | purchase | permanent   | btree         | 16 kB | 
 public | purchase_supplier_cover_idx | index | box   | purchase | permanent   | btree         | 16 kB | 
 public | purchase_supplier_idx       | index | box   | purchase | permanent   | btree         | 16 kB | 
 public | vendor_pkey                 | index | box   | vendor   | permanent   | btree         | 16 kB | 
(4 rows)
```

淑芬說：「四個索引的 Size 都是 16 kB，帶 INCLUDE 的那一個也是。」

阿哲說：「對。在這張只有五筆的表上，每個索引都只佔一個最小的單位，所以大小看起來一樣。資料多的時候，多放了欄位的索引通常會比較大，那時候再看就會有差別。」

淑芬說：「那我來查青山紙品的進貨，把供應商、品項和數量一起列出來。」

```
SELECT supplier, item, qty FROM purchase WHERE supplier = '青山紙品' ORDER BY item;
```

```
 supplier |  item  | qty 
----------+--------+-----
 青山紙品 | 攪拌棒 |  80
 青山紙品 | 糖包   |  30
 青山紙品 | 紙杯   |  40
(3 rows)
```

淑芬說：「三筆。攪拌棒 80、糖包 30、紙杯 40，都是青山紙品。」

阿哲說：「這個查詢的條件用 supplier，要列出的是 supplier、item、qty，剛好就是 purchase_supplier_cover_idx 裡的鍵和 INCLUDE 的欄位。用 EXPLAIN 看看計畫。」

```
EXPLAIN SELECT supplier, item, qty FROM purchase WHERE supplier = '青山紙品';
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=1 width=68)
   Filter: (supplier = '青山紙品'::text)
(2 rows)
```

老周說：「計畫寫的是 Seq Scan on purchase，下面一行是 Filter: (supplier = '青山紙品'::text)。沒有出現索引掃描，也沒有出現只用索引的掃描。」

阿哲說：「是的。purchase 只有五筆，從頭讀一遍的成本很低，規劃器就選了 Seq Scan，沒有用剛建立的索引。INCLUDE 的用意，是讓索引裡就有查詢要列出的欄位，資料多的時候，規劃器有機會只讀索引，不必再回資料表拿其他欄位。這張小表上實際出現的計畫是 Seq Scan，我們照實記下來，也不為了讓計畫改變而把資料加大。」

老周說：「換山嵐茶行查一次。」

```
SELECT supplier, item, qty FROM purchase WHERE supplier = '山嵐茶行' ORDER BY item;
```

```
 supplier |  item  | qty 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |  12
 山嵐茶行 | 茶包   |  28
(2 rows)
```

淑芬說：「兩筆。咖啡豆 12、茶包 28，都是山嵐茶行。」

阿哲說：「INCLUDE 也可以用在別的鍵上。再建一個索引，以 item 為鍵，INCLUDE 只放 qty。」

```
CREATE INDEX purchase_item_cover_idx ON purchase (item) INCLUDE (qty);
```

```
CREATE INDEX
```

阿哲說：「顯示 CREATE INDEX。用 \d purchase 看看。」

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
    "purchase_item_cover_idx" btree (item) INCLUDE (qty)
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_cover_idx" btree (supplier) INCLUDE (item, qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「Indexes 多了一行 purchase_item_cover_idx，後面寫著 btree (item) INCLUDE (qty)。兩個帶 INCLUDE 的索引和原本的兩個索引都在。」

淑芬說：「那我用品項查糖包，只列出品項和數量。」

```
SELECT item, qty FROM purchase WHERE item = '糖包';
```

```
 item | qty 
------+-----
 糖包 |  30
(1 row)
```

淑芬說：「一筆，糖包，數量 30。」

阿哲說：「這個查詢的條件用 item，要列出的是 item 和 qty，剛好是 purchase_item_cover_idx 裡的鍵和 INCLUDE 的欄位。用 EXPLAIN 看看計畫。」

```
EXPLAIN SELECT item, qty FROM purchase WHERE item = '糖包';
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=1 width=36)
   Filter: (item = '糖包'::text)
(2 rows)
```

老周說：「計畫也是 Seq Scan on purchase，下面一行是 Filter: (item = '糖包'::text)。」

阿哲說：「對。這一次也是 Seq Scan，沒有出現索引掃描。兩次 EXPLAIN 的計畫都是 Seq Scan。」

淑芬說：「如果 INCLUDE 後面的括號忘了寫，會怎麼樣。」

阿哲說：「先設一個 SAVEPOINT，名字叫 before_syntax，再故意不寫括號試試看。」

```
SAVEPOINT before_syntax;
```

```
SAVEPOINT
```

```
CREATE INDEX purchase_bad_cover_idx ON purchase (supplier) INCLUDE item, qty;
```

```
ERROR:  syntax error at or near "item"
LINE 1: ...hase_bad_cover_idx ON purchase (supplier) INCLUDE item, qty;
                                                             ^
```

老周說：「出現 ERROR，寫著 syntax error at or near，後面指出是 item。下一行把那一句列出來，前面太長的部分用刪節號省略，再用一個記號指在 item 的位置。」

淑芬說：「提示也從 island_light=*> 變成 island_light=!>，表示交易裡剛剛有錯誤。」

阿哲說：「對。INCLUDE 後面的欄位要放在括號裡，少了括號就會出現語法錯誤。回到 SAVEPOINT before_syntax，就可以繼續在交易裡做事。」

```
ROLLBACK TO SAVEPOINT before_syntax;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*> 了。」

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

淑芬說：「Indexes 只剩 purchase_qty_idx 和 purchase_supplier_idx，兩個帶 INCLUDE 的索引都退回了。」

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

阿哲說：「好。今天看到 CREATE INDEX 在鍵的括號後面加上 INCLUDE，再接一組括號，就能把查詢要用的欄位一起放進索引。查看 purchase 的結構和 pg_indexes 的 indexdef，都看得到 INCLUDE。直接查看索引本身，鍵的 Key? 是 yes，INCLUDE 放進去的欄位 Key? 是 no；原本沒有 INCLUDE 的 purchase_supplier_idx 只有鍵那一欄。在這張只有五筆的表上，兩個帶 INCLUDE 的索引大小都是 16 kB，和其他索引一樣，兩次 EXPLAIN 看到的計畫也都是 Seq Scan，沒有用到索引，我們就照實際的計畫記下來。INCLUDE 後面少寫括號時會出現 syntax error，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十篇終端機畫面：用 INCLUDE 把查詢要用的欄位放進索引](/images/posts/pg-54-covering-index/terminal.png)
