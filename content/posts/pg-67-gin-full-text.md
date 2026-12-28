---
title: "用 GIN 索引加快全文檢索"
date: 2026-12-29T02:20:03+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "全文檢索", "GIN 索引", "EXPLAIN"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用全文檢索找出文字裡的詞，這一篇用 GIN 索引加快全文檢索。阿哲在交易裡建立英文備註的示範資料表 note_gin，寫入時就把 note 轉成 tsvector 放進 note_tsv，再對 note_tsv 建立 GIN 索引。直接對 to_tsvector(note) 建立運算式索引時，出現 functions in index expression must be marked IMMUTABLE，先設儲存點再回到交易裡，改成明確寫上 english 之後建立成功。用反斜線 di 和 pg_indexes 看到兩個 GIN 索引，再用 @@ 查出符合的資料列。預設的 EXPLAIN 計畫是 Seq Scan，因為示範資料表只有五筆，規劃器認為全部讀一遍比較省。在交易裡把 enable_seqscan 設成 off 之後，計畫換成 Bitmap Heap Scan 和 Bitmap Index Scan，分別用到 note_gin_tsv_idx 和 note_gin_expr_idx，表示這兩個索引可以被使用。設回 on 之後，計畫又回到 Seq Scan。最後 ROLLBACK，示範資料表和索引退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用全文檢索找出文字裡的詞](/posts/pg-66-full-text/)

# 用 GIN 索引加快全文檢索

淑芬說：「上一篇用全文檢索找出備註裡有某個詞的資料列。如果備註愈來愈多，每次查詢都要把每一筆重新轉成詞再比對，會不會愈來愈慢。」

阿哲說：「會。資料列多了以後，可以替 tsvector 建立 GIN 索引。GIN 索引記下每一個詞出現在哪些資料列，查詢時就能先從索引找出可能符合的資料列。」

老周說：「上一篇已經把 tsvector 存成欄位了，這樣還不夠嗎。」

阿哲說：「存成欄位可以省下每次重新轉換的時間，但沒有索引時，查詢仍然要逐筆比對。今天就替這個欄位加上 GIN 索引，也看看沒有另外存欄位時，怎麼直接對原文建立索引。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表和索引都在交易裡建立，看完之後 ROLLBACK。」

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
CREATE TABLE note_gin (id integer, note text, note_tsv tsvector);
```

```
CREATE TABLE
```

阿哲說：「新的資料表 note_gin 有三個欄位，id、note，還有 tsvector 型別的 note_tsv。」

```
INSERT INTO note_gin VALUES (1, 'fresh coffee beans from the mountain', to_tsvector('fresh coffee beans from the mountain'));
```

```
INSERT 0 1
```

```
INSERT INTO note_gin VALUES (2, 'paper cups and wooden stirrers', to_tsvector('paper cups and wooden stirrers'));
```

```
INSERT 0 1
```

```
INSERT INTO note_gin VALUES (3, 'green tea bags and coffee filters', to_tsvector('green tea bags and coffee filters'));
```

```
INSERT 0 1
```

```
INSERT INTO note_gin VALUES (4, 'sugar packets for the coffee bar', to_tsvector('sugar packets for the coffee bar'));
```

```
INSERT 0 1
```

```
INSERT INTO note_gin VALUES (5, 'black tea and herbal tea', to_tsvector('black tea and herbal tea'));
```

```
INSERT 0 1
```

老周說：「五筆都寫進去了。這一次寫入時，就順便把 note 轉成 tsvector 放進 note_tsv。」

```
SELECT id, note, note_tsv FROM note_gin ORDER BY id;
```

```
 id |                 note                 |                    note_tsv                    
----+--------------------------------------+------------------------------------------------
  1 | fresh coffee beans from the mountain | 'bean':3 'coffe':2 'fresh':1 'mountain':6
  2 | paper cups and wooden stirrers       | 'cup':2 'paper':1 'stirrer':5 'wooden':4
  3 | green tea bags and coffee filters    | 'bag':3 'coffe':5 'filter':6 'green':1 'tea':2
  4 | sugar packets for the coffee bar     | 'bar':6 'coffe':5 'packet':2 'sugar':1
  5 | black tea and herbal tea             | 'black':1 'herbal':4 'tea':2,5
(5 rows)
```

淑芬說：「五筆英文備註，note_tsv 裡是整理過的詞。coffee 變成 coffe，beans 變成 bean，和上一篇看到的一樣。」

阿哲說：「對。上一篇是把欄位加上去之後再用 UPDATE 填值。這一篇在寫入時就一起填好，後面建立索引之前，這張表不會再被 UPDATE。」

```
CREATE INDEX note_gin_tsv_idx ON note_gin USING gin (note_tsv);
```

```
CREATE INDEX
```

阿哲說：「在 note_tsv 上建立 GIN 索引 note_gin_tsv_idx。GIN 是全文檢索常用的索引類型，它記下每一個詞出現在哪些資料列。」

```
SAVEPOINT before_expr_index;
```

```
SAVEPOINT
```

老周說：「先設一個儲存點，再試著直接對 note 建立運算式索引。」

```
CREATE INDEX note_gin_expr_idx ON note_gin USING gin (to_tsvector(note));
```

```
ERROR:  functions in index expression must be marked IMMUTABLE
LINE 1: ...TE INDEX note_gin_expr_idx ON note_gin USING gin (to_tsvecto...
                                                             ^
```

淑芬說：「錯誤是 functions in index expression must be marked IMMUTABLE。沒有指定設定的 to_tsvector 會跟著 default_text_search_config 改變，所以不能拿來建立索引。」

阿哲說：「交易進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_expr_index;
```

```
ROLLBACK
```

老周說：「回到儲存點之後，提示又變回 island_light=*>，可以繼續。」

```
CREATE INDEX note_gin_expr_idx ON note_gin USING gin (to_tsvector('english', note));
```

```
CREATE INDEX
```

阿哲說：「這一次明確寫上 english，to_tsvector 的結果就不會跟著設定改變，索引建立成功。」

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | note_gin_expr_idx     | index | box   | note_gin
 public | note_gin_tsv_idx      | index | box   | note_gin
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(5 rows)
```

淑芬說：「五個索引。除了原本的三個，多了 note_gin 的 note_gin_expr_idx 和 note_gin_tsv_idx。」

```
\d note_gin
```

```
               Table "public.note_gin"
  Column  |   Type   | Collation | Nullable | Default 
----------+----------+-----------+----------+---------
 id       | integer  |           |          | 
 note     | text     |           |          | 
 note_tsv | tsvector |           |          | 
Indexes:
    "note_gin_expr_idx" gin (to_tsvector('english'::regconfig, note))
    "note_gin_tsv_idx" gin (note_tsv)
```

老周說：「note_gin 底下兩個索引都寫著 gin。一個建在 note_tsv，一個建在 to_tsvector 加上 english 和 note 的運算式上。」

```
SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'note_gin' ORDER BY indexname;
```

```
     indexname     |                                               indexdef                                                
-------------------+-------------------------------------------------------------------------------------------------------
 note_gin_expr_idx | CREATE INDEX note_gin_expr_idx ON public.note_gin USING gin (to_tsvector('english'::regconfig, note))
 note_gin_tsv_idx  | CREATE INDEX note_gin_tsv_idx ON public.note_gin USING gin (note_tsv)
(2 rows)
```

阿哲說：「pg_indexes 的 indexdef 把兩個索引的建立指令完整列出來，看得更清楚。」

```
SELECT id, note FROM note_gin WHERE note_tsv @@ to_tsquery('coffee') ORDER BY id;
```

```
 id |                 note                 
----+--------------------------------------
  1 | fresh coffee beans from the mountain
  3 | green tea bags and coffee filters
  4 | sugar packets for the coffee bar
(3 rows)
```

淑芬說：「用存好的 note_tsv 比對 coffee，找到第 1、3、4 筆。」

```
SELECT id, note FROM note_gin WHERE note_tsv @@ to_tsquery('tea & bags') ORDER BY id;
```

```
 id |               note                
----+-----------------------------------
  3 | green tea bags and coffee filters
(1 row)
```

老周說：「tea 和 bags 都要有的，只有第 3 筆。」

```
SELECT id, note FROM note_gin WHERE to_tsvector('english', note) @@ to_tsquery('tea') ORDER BY id;
```

```
 id |               note                
----+-----------------------------------
  3 | green tea bags and coffee filters
  5 | black tea and herbal tea
(2 rows)
```

淑芬說：「這一次不看 note_tsv，直接用 to_tsvector 加上 english 和 note 來比對 tea，找到第 3 筆和第 5 筆。這種寫法和運算式索引一致。」

```
EXPLAIN SELECT id, note FROM note_gin WHERE note_tsv @@ to_tsquery('coffee');
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on note_gin  (cost=0.00..2.31 rows=1 width=36)
   Filter: (note_tsv @@ to_tsquery('coffee'::text))
(2 rows)
```

阿哲說：「用 EXPLAIN 看查詢計畫。」

```
EXPLAIN SELECT id, note FROM note_gin WHERE to_tsvector('english', note) @@ to_tsquery('tea');
```

```
                                   QUERY PLAN                                   
--------------------------------------------------------------------------------
 Seq Scan on note_gin  (cost=0.00..3.56 rows=1 width=36)
   Filter: (to_tsvector('english'::regconfig, note) @@ to_tsquery('tea'::text))
(2 rows)
```

老周說：「計畫是 Seq Scan on note_gin，條件放在 Filter。沒有用到 note_gin_tsv_idx。」

淑芬說：「索引明明建好了，為什麼不用。」

阿哲說：「這張表示範資料只有五筆，一個資料頁就放得下。全部讀一遍比先查索引再回資料表更省，所以規劃器選擇循序掃描。索引建好，不代表每一次查詢都會用它。」

```
SET enable_seqscan = off;
```

```
SET
```

阿哲說：「運算式的寫法也一樣，計畫是 Seq Scan on note_gin，條件裡是 to_tsvector 加上 english 和 note。」

```
EXPLAIN SELECT id, note FROM note_gin WHERE note_tsv @@ to_tsquery('coffee');
```

```
                                  QUERY PLAN                                   
-------------------------------------------------------------------------------
 Bitmap Heap Scan on note_gin  (cost=8.78..13.04 rows=1 width=36)
   Recheck Cond: (note_tsv @@ to_tsquery('coffee'::text))
   ->  Bitmap Index Scan on note_gin_tsv_idx  (cost=0.00..8.78 rows=1 width=0)
         Index Cond: (note_tsv @@ to_tsquery('coffee'::text))
(4 rows)
```

老周說：「那要怎麼確認這兩個索引真的能用。」

阿哲說：「可以在交易裡把 enable_seqscan 設成 off。這不會完全禁止循序掃描，而是讓規劃器把循序掃描算得非常貴。如果這樣還是循序掃描，就表示這個索引在這裡用不上。」

```
EXPLAIN SELECT id, note FROM note_gin WHERE to_tsvector('english', note) @@ to_tsquery('tea');
```

```
                                        QUERY PLAN                                        
------------------------------------------------------------------------------------------
 Bitmap Heap Scan on note_gin  (cost=8.78..13.29 rows=1 width=36)
   Recheck Cond: (to_tsvector('english'::regconfig, note) @@ to_tsquery('tea'::text))
   ->  Bitmap Index Scan on note_gin_expr_idx  (cost=0.00..8.78 rows=1 width=0)
         Index Cond: (to_tsvector('english'::regconfig, note) @@ to_tsquery('tea'::text))
(4 rows)
```

淑芬說：「設定好了。」

```
SET enable_seqscan = on;
```

```
SET
```

阿哲說：「這一次計畫換成 Bitmap Heap Scan，底下是 Bitmap Index Scan on note_gin_tsv_idx，條件放在 Index Cond。表示 note_gin_tsv_idx 可以用在這個查詢上。」

```
EXPLAIN SELECT id, note FROM note_gin WHERE note_tsv @@ to_tsquery('coffee');
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on note_gin  (cost=0.00..2.31 rows=1 width=36)
   Filter: (note_tsv @@ to_tsquery('coffee'::text))
(2 rows)
```

老周說：「運算式的查詢也換成 Bitmap Heap Scan，底下是 Bitmap Index Scan on note_gin_expr_idx。運算式索引也能用。」

淑芬說：「不過這是把循序掃描調貴之後的計畫，不是預設的計畫。」

阿哲說：「對。預設的計畫仍然是循序掃描。這裡只是確認索引可以被使用。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「把 enable_seqscan 設回 on。」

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

淑芬說：「計畫又回到 Seq Scan on note_gin，和剛才預設的計畫一樣。」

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

阿哲說：「ROLLBACK，note_gin 和兩個 GIN 索引都退回。」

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

老周說：「只剩 purchase 和 vendor。」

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

淑芬說：「進貨仍是五筆。」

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

老周說：「供應商仍是三家。」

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

阿哲說：「purchase 的欄位沒有變，索引仍是 purchase_qty_idx 和 purchase_supplier_idx，外鍵仍指向 vendor。」

```
\dm
```

```
Did not find any materialized views.
```

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\ds
```

```
Did not find any sequences.
```

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「沒有實體化檢視。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

阿哲說：「沒有序號。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

阿哲說：「沒有函式和程序。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「沒有觸發器。」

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

老周說：「沒有 domain。」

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

阿哲說：「沒有自己建立的資料型別。」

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

阿哲說：「schema 只有 public。」

阿哲說：「好。今天看到用 GIN 索引加快全文檢索。可以對存好的 tsvector 欄位建立 GIN 索引，也可以對 to_tsvector 的運算式建立 GIN 索引，但運算式裡要明確寫上文字搜尋設定，例如 english，否則會出現 functions in index expression must be marked IMMUTABLE。建立索引之後，查詢的寫法不必改變，仍然用 @@ 比對。不過索引建好，不代表每一次查詢都會用它。示範資料表只有五筆，預設的計畫是 Seq Scan。把 enable_seqscan 設成 off 之後，計畫才換成 Bitmap Heap Scan 和 Bitmap Index Scan，可以看出這兩個索引可以被使用。資料量大的時候，規劃器才比較可能在預設情況下選擇索引。」

下面是實際在終端機跑過的畫面。

![第八十三篇終端機畫面：用 GIN 索引加快全文檢索](/images/posts/pg-67-gin-full-text/terminal.png)
