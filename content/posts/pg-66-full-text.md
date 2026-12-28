---
title: "用全文檢索找出文字裡的詞"
date: 2026-12-29T02:15:12+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "全文檢索", "to_tsvector", "to_tsquery"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用資料列層級安全性限制角色只能看到部分資料，這一篇用全文檢索找出文字裡的詞。阿哲先用 to_tsvector 把文字轉成詞的清單，再用 to_tsquery 寫查詢，並用 @@ 比對兩者。預設的文字搜尋設定是 english，中文品名咖啡豆被當成一個完整的詞，查整個咖啡豆找得到，只查咖啡則是零筆，這裡沒有中文斷詞，要找品名的一部分可以用 LIKE。接著在交易裡建立英文備註的示範資料表 note_fts，看到 coffee 會變成 coffe，cups 會變成 cup。查詢可以用 & 表示都要有，用直線表示其中一個有就可以，用驚嘆號表示不要。plainto_tsquery 會把一般文字轉成用 & 連起來的查詢，phraseto_tsquery 則要求詞照順序緊鄰，順序反過來就找不到。故意寫出 & 後面沒有詞的查詢，會出現 no operand in tsquery，先設儲存點再回到交易裡。也可以把 tsvector 存進新欄位，再用 ts_rank 看相關程度，用 ts_headline 標出符合的詞。最後 ROLLBACK，示範資料表退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用資料列層級安全性限制角色只能看到部分資料](/posts/pg-65-row-security/)

# 用全文檢索找出文字裡的詞

淑芬說：「上一篇限制了角色看得到哪些資料列。今天想換個方向。備註或說明這種文字，如果想找出裡面有某個詞的資料列，要怎麼找。」

阿哲說：「可以用全文檢索。做法是用 to_tsvector 把文字轉成詞的清單，用 to_tsquery 把要找的詞轉成查詢，再用 @@ 比對，左邊的詞清單裡有沒有符合右邊的查詢。」

老周說：「這和 LIKE 有什麼不同。」

阿哲說：「LIKE 是比對字元。全文檢索會先把文字拆成詞，英文還會把複數、過去式整理成同一個詞，也可以組合幾個詞的條件。不過拆詞要看文字搜尋設定，中文不一定拆得開，今天會實際看一次。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。中文的部分直接查 purchase。英文的部分在交易裡建立新的示範資料表，看完之後 ROLLBACK。」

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
SHOW default_text_search_config;
```

```
 default_text_search_config 
----------------------------
 pg_catalog.english
(1 row)
```

阿哲說：「預設的文字搜尋設定是 pg_catalog.english。to_tsvector 和 to_tsquery 沒有指定設定時，就用這一個。」

```
SELECT to_tsvector('咖啡豆');
```

```
 to_tsvector 
-------------
 '咖啡豆':1
(1 row)
```

淑芬說：「結果是咖啡豆，後面跟著冒號和 1。這表示咖啡豆被當成一個詞，出現在第 1 個位置。」

```
SELECT to_tsvector('山嵐茶行 咖啡豆');
```

```
       to_tsvector       
-------------------------
 '咖啡豆':2 '山嵐茶行':1
(1 row)
```

老周說：「中間有空格，所以拆成兩個詞。山嵐茶行在第 1 個位置，咖啡豆在第 2 個位置。兩個詞都是照空格切開的，沒有再往下拆。」

```
SELECT item, to_tsvector(item) AS item_tsv FROM purchase ORDER BY item;
```

```
  item  |  item_tsv  
--------+------------
 咖啡豆 | '咖啡豆':1
 攪拌棒 | '攪拌棒':1
 糖包   | '糖包':1
 紙杯   | '紙杯':1
 茶包   | '茶包':1
(5 rows)
```

阿哲說：「purchase 的五個品名，每一個都被當成一個完整的詞。」

```
SELECT to_tsquery('咖啡豆');
```

```
 to_tsquery 
------------
 '咖啡豆'
(1 row)
```

淑芬說：「to_tsquery 也把咖啡豆當成一個詞。」

```
SELECT item FROM purchase WHERE to_tsvector(item) @@ to_tsquery('咖啡豆');
```

```
  item  
--------
 咖啡豆
(1 row)
```

老周說：「整個詞一樣，所以找得到咖啡豆。」

```
SELECT item FROM purchase WHERE to_tsvector(item) @@ to_tsquery('咖啡');
```

```
 item 
------
(0 rows)
```

淑芬說：「只找咖啡，結果是零筆。品名裡明明有咖啡豆，卻找不到。」

```
SELECT item FROM purchase WHERE to_tsvector(item) @@ plainto_tsquery('咖啡豆');
```

```
  item  
--------
 咖啡豆
(1 row)
```

阿哲說：「plainto_tsquery 也一樣，咖啡豆還是一個詞，所以找得到咖啡豆，但這不代表它會把中文拆開。」

```
SELECT item FROM purchase WHERE item LIKE '%咖啡%';
```

```
  item  
--------
 咖啡豆
(1 row)
```

老周說：「改用 LIKE，找品名裡含有咖啡的資料列，就找得到咖啡豆。所以中文品名要找其中一部分，LIKE 比較直接。」

阿哲說：「對。這裡沒有中文斷詞，預設設定不會把咖啡豆拆成咖啡和豆。要讓全文檢索的運算子看得清楚，我們在交易裡另外建一張英文備註的示範資料表。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「開始交易了。」

```
CREATE TABLE note_fts (id integer, note text);
```

```
CREATE TABLE
```

阿哲說：「新的資料表 note_fts 有兩個欄位，id 和 note。」

```
INSERT INTO note_fts VALUES (1, 'fresh coffee beans from the mountain');
```

```
INSERT 0 1
```

```
INSERT INTO note_fts VALUES (2, 'paper cups and wooden stirrers');
```

```
INSERT 0 1
```

```
INSERT INTO note_fts VALUES (3, 'green tea bags and coffee filters');
```

```
INSERT 0 1
```

```
INSERT INTO note_fts VALUES (4, 'sugar packets for the coffee bar');
```

```
INSERT 0 1
```

```
INSERT INTO note_fts VALUES (5, 'black tea and herbal tea');
```

```
INSERT 0 1
```

老周說：「五筆都寫進去了。」

```
SELECT id, note FROM note_fts ORDER BY id;
```

```
 id |                 note                 
----+--------------------------------------
  1 | fresh coffee beans from the mountain
  2 | paper cups and wooden stirrers
  3 | green tea bags and coffee filters
  4 | sugar packets for the coffee bar
  5 | black tea and herbal tea
(5 rows)
```

淑芬說：「五筆英文備註。第 1、3、4 筆有 coffee，第 2 筆有 cups，第 3 筆和第 5 筆有 tea。」

```
SELECT to_tsvector('The quick brown foxes are jumping');
```

```
             to_tsvector              
--------------------------------------
 'brown':3 'fox':4 'jump':6 'quick':2
(1 row)
```

阿哲說：「這一句先看英文的處理方式。The 和 are 這種常見的字被拿掉了，foxes 變成 fox，jumping 變成 jump。留下來的詞後面的數字，是它在句子裡的位置。」

```
SELECT id, to_tsvector(note) AS note_tsv FROM note_fts ORDER BY id;
```

```
 id |                    note_tsv                    
----+------------------------------------------------
  1 | 'bean':3 'coffe':2 'fresh':1 'mountain':6
  2 | 'cup':2 'paper':1 'stirrer':5 'wooden':4
  3 | 'bag':3 'coffe':5 'filter':6 'green':1 'tea':2
  4 | 'bar':6 'coffe':5 'packet':2 'sugar':1
  5 | 'black':1 'herbal':4 'tea':2,5
(5 rows)
```

老周說：「備註也一樣。coffee 變成 coffe，beans 變成 bean，cups 變成 cup，bags 變成 bag。第 5 筆的 tea 出現兩次，所以寫成 2,5。」

淑芬說：「from、and、for、the 這些字都不見了。」

```
SELECT to_tsquery('coffee');
```

```
 to_tsquery 
------------
 'coffe'
(1 row)
```

阿哲說：「查詢 coffee 時，to_tsquery 也把它變成 coffe，所以兩邊對得起來。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ to_tsquery('coffee') ORDER BY id;
```

```
 id |                 note                 
----+--------------------------------------
  1 | fresh coffee beans from the mountain
  3 | green tea bags and coffee filters
  4 | sugar packets for the coffee bar
(3 rows)
```

淑芬說：「三筆，第 1、3、4 筆。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ to_tsquery('cups') ORDER BY id;
```

```
 id |              note              
----+--------------------------------
  2 | paper cups and wooden stirrers
(1 row)
```

老周說：「查 cups，找到第 2 筆。備註裡寫的是 cups，查詢寫 cups，兩邊都變成 cup。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ to_tsquery('tea & bags') ORDER BY id;
```

```
 id |               note                
----+-----------------------------------
  3 | green tea bags and coffee filters
(1 row)
```

淑芬說：「& 表示兩個詞都要有。tea 和 bags 都有的，只有第 3 筆。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ to_tsquery('coffee | tea') ORDER BY id;
```

```
 id |                 note                 
----+--------------------------------------
  1 | fresh coffee beans from the mountain
  3 | green tea bags and coffee filters
  4 | sugar packets for the coffee bar
  5 | black tea and herbal tea
(4 rows)
```

老周說：「直線表示其中一個有就可以。有 coffee 或有 tea 的，是第 1、3、4、5 筆，共四筆。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ to_tsquery('tea & !coffee') ORDER BY id;
```

```
 id |           note           
----+--------------------------
  5 | black tea and herbal tea
(1 row)
```

淑芬說：「驚嘆號表示不要。有 tea 而且沒有 coffee 的，只剩第 5 筆。」

```
SELECT plainto_tsquery('coffee beans');
```

```
 plainto_tsquery  
------------------
 'coffe' & 'bean'
(1 row)
```

阿哲說：「plainto_tsquery 會把一般的文字轉成查詢，中間自動用 & 連起來，不必自己寫運算子。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ plainto_tsquery('coffee beans') ORDER BY id;
```

```
 id |                 note                 
----+--------------------------------------
  1 | fresh coffee beans from the mountain
(1 row)
```

老周說：「兩個詞都要有，只有第 1 筆。」

```
SELECT phraseto_tsquery('coffee beans');
```

```
  phraseto_tsquery  
--------------------
 'coffe' <-> 'bean'
(1 row)
```

淑芬說：「phraseto_tsquery 中間是 < 接著 - 再接著 >，表示兩個詞要照順序緊鄰。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ phraseto_tsquery('coffee beans') ORDER BY id;
```

```
 id |                 note                 
----+--------------------------------------
  1 | fresh coffee beans from the mountain
(1 row)
```

阿哲說：「第 1 筆的 coffee beans 正好是這個順序，所以找得到。」

```
SELECT phraseto_tsquery('beans coffee');
```

```
  phraseto_tsquery  
--------------------
 'bean' <-> 'coffe'
(1 row)
```

老周說：「順序反過來，bean 在前，coffe 在後。」

```
SELECT id, note FROM note_fts WHERE to_tsvector(note) @@ phraseto_tsquery('beans coffee') ORDER BY id;
```

```
 id | note 
----+------
(0 rows)
```

淑芬說：「零筆。plainto_tsquery 不管順序，phraseto_tsquery 會管順序。」

```
SAVEPOINT before_bad_query;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點，再故意寫一個不完整的查詢。」

```
SELECT to_tsquery('coffee &');
```

```
ERROR:  no operand in tsquery: "coffee &"
```

老周說：「錯誤是 no operand in tsquery，& 後面沒有詞。交易因此進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_bad_query;
```

```
ROLLBACK
```

淑芬說：「回到儲存點之後，提示又變回 island_light=*>，可以繼續。」

```
ALTER TABLE note_fts ADD COLUMN note_tsv tsvector;
```

```
ALTER TABLE
```

阿哲說：「在 note_fts 加上一個 tsvector 型別的欄位 note_tsv。」

```
UPDATE note_fts SET note_tsv = to_tsvector(note);
```

```
UPDATE 5
```

老周說：「五筆都更新了。」

```
SELECT id, note_tsv FROM note_fts ORDER BY id;
```

```
 id |                    note_tsv                    
----+------------------------------------------------
  1 | 'bean':3 'coffe':2 'fresh':1 'mountain':6
  2 | 'cup':2 'paper':1 'stirrer':5 'wooden':4
  3 | 'bag':3 'coffe':5 'filter':6 'green':1 'tea':2
  4 | 'bar':6 'coffe':5 'packet':2 'sugar':1
  5 | 'black':1 'herbal':4 'tea':2,5
(5 rows)
```

淑芬說：「存起來的內容，和剛才每次查詢時算出來的 to_tsvector 一樣。」

```
SELECT id, note FROM note_fts WHERE note_tsv @@ to_tsquery('tea') ORDER BY id;
```

```
 id |               note                
----+-----------------------------------
  3 | green tea bags and coffee filters
  5 | black tea and herbal tea
(2 rows)
```

阿哲說：「直接用存好的欄位比對，不必每次重新計算。有 tea 的是第 3 筆和第 5 筆。」

```
SELECT id, note, ts_rank(note_tsv, to_tsquery('coffee')) AS rank FROM note_fts WHERE note_tsv @@ to_tsquery('coffee') ORDER BY rank DESC, id;
```

```
 id |                 note                 |    rank    
----+--------------------------------------+------------
  1 | fresh coffee beans from the mountain | 0.06079271
  3 | green tea bags and coffee filters    | 0.06079271
  4 | sugar packets for the coffee bar     | 0.06079271
(3 rows)
```

老周說：「ts_rank 算出相關程度。三筆都是 0.06079271，因為每一筆都只出現一次 coffee。」

```
SELECT id, ts_headline(note, to_tsquery('coffee')) AS headline FROM note_fts WHERE note_tsv @@ to_tsquery('coffee') ORDER BY id;
```

```
 id |                  headline                   
----+---------------------------------------------
  1 | fresh <b>coffee</b> beans from the mountain
  3 | green tea bags and <b>coffee</b> filters
  4 | sugar packets for the <b>coffee</b> bar
(3 rows)
```

淑芬說：「ts_headline 把符合的 coffee 用 b 標籤標出來。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，note_fts 和加上的欄位都退回。」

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

淑芬說：「擴充只有 plpgsql。」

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

阿哲說：「好。今天看到用全文檢索找出文字裡的詞。to_tsvector 把文字轉成詞的清單，to_tsquery 把要找的詞轉成查詢，@@ 比對兩者。預設的文字搜尋設定是 english，英文會拿掉常見的字，也會把複數整理成同一個詞。中文品名在這個設定下被當成一個完整的詞，查整個詞找得到，只查其中一部分找不到，這裡沒有中文斷詞，要找一部分可以用 LIKE。查詢裡可以用 & 表示都要有，用直線表示其中一個有就可以，用驚嘆號表示不要。plainto_tsquery 把一般文字轉成用 & 連起來的查詢，phraseto_tsquery 要求詞照順序緊鄰。查詢寫錯時，先設好儲存點，再用 ROLLBACK TO SAVEPOINT 回到先前的位置。tsvector 也可以存成欄位，之後直接拿來比對，並用 ts_rank 看相關程度，用 ts_headline 標出符合的詞。」

下面是實際在終端機跑過的畫面。

![第八十二篇終端機畫面：用全文檢索找出文字裡的詞](/images/posts/pg-66-full-text/terminal.png)
