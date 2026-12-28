---
title: "用三連字找出相近的文字"
date: 2026-12-29T02:24:58+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "pg_trgm", "三連字", "相似度"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 GIN 索引加快全文檢索，這一篇用三連字找出相近的文字。阿哲在交易裡安裝 pg_trgm，用 show_trgm 看 coffee 被切成哪些三連字，再用 similarity 比較 coffee 和拼錯的 cofee。示範資料表 item_spell 放六筆英文品名，ILIKE 找 cofee 一筆都沒有，% 運算子卻找得到 coffee beans。門檻預設是 0.3，在交易裡改成 0.2 之後，相似度 0.22727273 的 coffee filters 也被找出來。中文咖啡豆的 show_trgm 列出十六進位的值，沒有看到分詞，但咖啡豆和咖啡荳的相似度仍算得出來。不指定運算子類別建立 GIN 索引會出錯，回到儲存點後指定 gin_trgm_ops 建立成功。預設的 EXPLAIN 計畫是 Seq Scan，把 enable_seqscan 設成 off 之後才看到 Bitmap Index Scan，這不是預設的計畫。最後 ROLLBACK，pg_trgm 沒有留下來，擴充仍只有 plpgsql。"
---

上一篇：[用 GIN 索引加快全文檢索](/posts/pg-67-gin-full-text/)

# 用三連字找出相近的文字

淑芬說：「上一篇用全文檢索找備註裡的詞。可是如果有人把 coffee 拼成 cofee，全文檢索和 ILIKE 都找不到，怎麼辦。」

阿哲說：「可以改用三連字。PostgreSQL 的 pg_trgm 擴充把文字切成連續三個字元的片段，再比較兩段文字共用多少片段，就能找出拼法相近的文字。」

老周說：「前兩篇的全文檢索，是看詞有沒有出現。三連字看的是什麼。」

阿哲說：「全文檢索比對的是整理過的詞，三連字比對的是字元片段。所以就算拼錯一兩個字母，只要大部分片段還在，仍然可以算成相近。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。pg_trgm、示範資料表和索引都在交易裡建立，看完之後 ROLLBACK，pg_trgm 也不會留下來。」

阿哲說：「先看一下目前所在的目錄。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「目錄是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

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

淑芬說：「開始交易了。」

```
CREATE EXTENSION pg_trgm;
```

```
CREATE EXTENSION
```

阿哲說：「pg_trgm 裝好了，提示變成 island_light=*>。」

```
\dx
```

```
                                             List of installed extensions
  Name   | Version | Default version |   Schema   |                            Description                            
---------+---------+-----------------+------------+-------------------------------------------------------------------
 pg_trgm | 1.6     | 1.6             | public     | text similarity measurement and index searching based on trigrams
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(2 rows)
```

淑芬說：「擴充清單裡多了 pg_trgm，版本 1.6，裝在 public。說明寫的是用三連字衡量文字相似度和建立索引搜尋。」

老周說：「三連字是什麼。」

阿哲說：「把一段文字切成連續三個字元的小片段，這些片段就叫三連字。兩段文字共用的三連字愈多，就愈相近。」

```
SELECT show_trgm('coffee');
```

```
              show_trgm              
-------------------------------------
 {"  c"," co",cof,"ee ",fee,ffe,off}
(1 row)
```

淑芬說：「coffee 被切成七個三連字。前面補了空格，所以有兩個空格加 c、一個空格加 co，後面也有 ee 加空格。中間是 cof、fee、ffe、off。」

阿哲說：「前後補空格，是為了讓開頭和結尾的字元也能組成三連字。帶空格的片段在畫面上用雙引號括起來。」

```
SELECT similarity('coffee', 'cofee') AS coffee_cofee;
```

```
 coffee_cofee 
--------------
        0.625
(1 row)
```

老周說：「coffee 和 cofee 只差一個字母，相似度是 0.625。」

阿哲說：「相似度介於 0 和 1 之間。完全相同是 1，沒有共用的三連字是 0。0.625 表示這兩個拼法相當接近。」

```
SHOW pg_trgm.similarity_threshold;
```

```
 pg_trgm.similarity_threshold 
------------------------------
 0.3
(1 row)
```

淑芬說：「門檻是 0.3。% 運算子就是拿相似度來和這個門檻比，大於門檻就算相近。」

```
CREATE TABLE item_spell (id integer, item_name text, note text);
```

```
CREATE TABLE
```

阿哲說：「建立示範資料表 item_spell，欄位是 id、品名 item_name 和備註 note。」

```
INSERT INTO item_spell VALUES (1, 'coffee beans', 'fresh coffee beans from the mountain');
```

```
INSERT 0 1
```

```
INSERT INTO item_spell VALUES (2, 'paper cups', 'paper cups and wooden stirrers');
```

```
INSERT 0 1
```

```
INSERT INTO item_spell VALUES (3, 'sugar packets', 'sugar packets for the coffee bar');
```

```
INSERT 0 1
```

```
INSERT INTO item_spell VALUES (4, 'tea bags', 'green tea bags');
```

```
INSERT 0 1
```

```
INSERT INTO item_spell VALUES (5, 'stirrers', 'wooden stirrers');
```

```
INSERT 0 1
```

```
INSERT INTO item_spell VALUES (6, 'coffee filters', 'paper coffee filters');
```

```
INSERT 0 1
```

老周說：「六筆英文品名都寫進去了。」

```
SELECT id, item_name, note FROM item_spell ORDER BY id;
```

```
 id |   item_name    |                 note                 
----+----------------+--------------------------------------
  1 | coffee beans   | fresh coffee beans from the mountain
  2 | paper cups     | paper cups and wooden stirrers
  3 | sugar packets  | sugar packets for the coffee bar
  4 | tea bags       | green tea bags
  5 | stirrers       | wooden stirrers
  6 | coffee filters | paper coffee filters
(6 rows)
```

淑芬說：「六筆。coffee beans、paper cups、sugar packets、tea bags、stirrers 和 coffee filters。」

```
SELECT id, item_name FROM item_spell WHERE item_name ILIKE '%cofee%';
```

```
 id | item_name 
----+-----------
(0 rows)
```

淑芬說：「先用 ILIKE 找含有 cofee 的品名，一筆都沒有。ILIKE 要字元完全照順序出現才找得到，拼錯一個字母就找不到了。」

```
SELECT id, item_name FROM item_spell WHERE item_name % 'cofee beans' ORDER BY id;
```

```
 id |  item_name   
----+--------------
  1 | coffee beans
(1 row)
```

阿哲說：「改用 % 運算子，找和 cofee beans 相近的品名，找到第 1 筆 coffee beans。」

老周說：「拼錯的 cofee beans，用三連字還是找得到正確的 coffee beans。」

```
SELECT id, item_name, similarity(item_name, 'cofee beans') AS sim FROM item_spell ORDER BY sim DESC, id;
```

```
 id |   item_name    |     sim     
----+----------------+-------------
  1 | coffee beans   |  0.78571427
  6 | coffee filters |  0.22727273
  4 | tea bags       |        0.05
  2 | paper cups     | 0.045454547
  3 | sugar packets  |           0
  5 | stirrers       |           0
(6 rows)
```

淑芬說：「把每一筆和 cofee beans 的相似度都列出來。coffee beans 最高，是 0.78571427。第二高的 coffee filters 只有 0.22727273，低於門檻 0.3，所以剛才沒有被 % 選出來。」

```
SET pg_trgm.similarity_threshold = 0.2;
```

```
SET
```

阿哲說：「在交易裡把門檻改成 0.2，看看結果會不會改變。」

```
SHOW pg_trgm.similarity_threshold;
```

```
 pg_trgm.similarity_threshold 
------------------------------
 0.2
(1 row)
```

老周說：「門檻已經是 0.2。」

```
SELECT id, item_name FROM item_spell WHERE item_name % 'cofee beans' ORDER BY id;
```

```
 id |   item_name    
----+----------------
  1 | coffee beans
  6 | coffee filters
(2 rows)
```

淑芬說：「同一個查詢，這一次找到兩筆，coffee beans 和 coffee filters。coffee filters 的 0.22727273 高於 0.2，所以也被算成相近。」

阿哲說：「門檻調低，找到的範圍就變寬，也可能多出不太相關的品名。門檻要依資料來調整。」

```
SET pg_trgm.similarity_threshold = 0.3;
```

```
SET
```

阿哲說：「把門檻設回 0.3。」

```
SELECT show_trgm('咖啡豆');
```

```
               show_trgm               
---------------------------------------
 {0xfa36bc,0x14dee1,0x312aab,0x5bb883}
(1 row)
```

老周說：「中文的咖啡豆，show_trgm 列出四個十六進位的值，沒有列出中文字。」

阿哲說：「中文字不是英數字，pg_trgm 把它們的三連字用十六進位的值表示。畫面上看到的是這些值，不是切開的中文字，也沒有看到任何分詞。」

```
SELECT similarity('咖啡豆', '咖啡荳') AS sim, '咖啡豆' % '咖啡荳' AS nearby;
```

```
    sim     | nearby 
------------+--------
 0.33333334 | t
(1 row)
```

淑芬說：「咖啡豆和咖啡荳的相似度是 0.33333334，% 的結果是 t，也就是相近。雖然三連字顯示成十六進位的值，相似度仍然算得出來。」

```
SAVEPOINT before_plain_gin;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點，再試著不指定運算子類別，直接對 item_name 建立 GIN 索引。」

```
CREATE INDEX item_spell_plain_idx ON item_spell USING gin (item_name);
```

```
ERROR:  data type text has no default operator class for access method "gin"
HINT:  You must specify an operator class for the index or define a default operator class for the data type.
```

淑芬說：「錯誤是 data type text has no default operator class for access method gin。提示也建議要指定運算子類別。」

老周說：「交易進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_plain_gin;
```

```
ROLLBACK
```

老周說：「回到儲存點之後，提示又變回 island_light=*>，可以繼續。」

```
CREATE INDEX item_spell_trgm_idx ON item_spell USING gin (item_name gin_trgm_ops);
```

```
CREATE INDEX
```

阿哲說：「這一次指定 gin_trgm_ops，索引建立成功。這個運算子類別讓 GIN 索引可以用三連字支援 % 這類相近比對。」

```
\di
```

```
                       List of indexes
 Schema |         Name          | Type  | Owner |   Table    
--------+-----------------------+-------+-------+------------
 public | item_spell_trgm_idx   | index | box   | item_spell
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(4 rows)
```

淑芬說：「四個索引。除了原本的三個，多了 item_spell 的 item_spell_trgm_idx。」

```
EXPLAIN SELECT id, item_name FROM item_spell WHERE item_name % 'cofee beans';
```

```
                        QUERY PLAN                         
-----------------------------------------------------------
 Seq Scan on item_spell  (cost=0.00..1.07 rows=1 width=36)
   Filter: (item_name % 'cofee beans'::text)
(2 rows)
```

老周說：「計畫是 Seq Scan on item_spell，條件放在 Filter。沒有用到 item_spell_trgm_idx。」

淑芬說：「索引建好了，為什麼不用。」

阿哲說：「示範資料表只有六筆，全部讀一遍比先查索引再回資料表更省，所以規劃器選擇循序掃描。」

```
SET enable_seqscan = off;
```

```
SET
```

阿哲說：「在交易裡把 enable_seqscan 設成 off，讓規劃器把循序掃描算得非常貴，看看這個索引能不能被使用。」

```
EXPLAIN SELECT id, item_name FROM item_spell WHERE item_name % 'cofee beans';
```

```
                                    QUERY PLAN                                     
-----------------------------------------------------------------------------------
 Bitmap Heap Scan on item_spell  (cost=57.02..61.03 rows=1 width=36)
   Recheck Cond: (item_name % 'cofee beans'::text)
   ->  Bitmap Index Scan on item_spell_trgm_idx  (cost=0.00..57.02 rows=1 width=0)
         Index Cond: (item_name % 'cofee beans'::text)
(4 rows)
```

淑芬說：「計畫換成 Bitmap Heap Scan，底下是 Bitmap Index Scan on item_spell_trgm_idx，條件放在 Index Cond。表示這個索引可以用在 % 查詢上。」

老周說：「不過這是把循序掃描調貴之後的計畫，不是預設的計畫。預設的計畫是剛才的 Seq Scan。」

```
SET enable_seqscan = on;
```

```
SET
```

阿哲說：「把 enable_seqscan 設回 on。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，pg_trgm、item_spell 和索引都退回。」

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

淑芬說：「擴充又只剩 plpgsql，pg_trgm 沒有留下來。」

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

阿哲說：「好。今天看到用三連字找出相近的文字。show_trgm 列出一段文字的三連字，similarity 算出兩段文字的相似度，% 運算子把相似度和門檻 pg_trgm.similarity_threshold 比較，預設門檻是 0.3。門檻調低，找到的範圍就變寬。ILIKE 要求字元完全照順序出現，拼錯就找不到，% 則能找出拼法相近的文字。中文的三連字在 show_trgm 裡顯示成十六進位的值，這次沒有看到分詞，但相似度仍然算得出來。要讓 GIN 索引支援相近比對，建立索引時要指定 gin_trgm_ops。示範資料表只有六筆，預設的計畫是 Seq Scan，把 enable_seqscan 設成 off 之後才看到索引被使用。」

下面是實際在終端機跑過的畫面。

![第八十四篇終端機畫面：用三連字找出相近的文字](/images/posts/pg-68-trigram/terminal.png)
