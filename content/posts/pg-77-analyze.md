---
title: "用 ANALYZE 更新統計資料"
date: 2026-12-29T03:11:11+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "ANALYZE", "統計資料"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 TRUNCATE 清空資料表，這一篇用 ANALYZE 更新統計資料。阿哲在交易裡建立示範資料表 stat_demo，用 generate_series 寫入四千筆。還沒有分析之前，pg_class 的 reltuples 是 -1，EXPLAIN 估計 item 等於咖啡豆的列數是 13。執行 ANALYZE 之後，reltuples 變成 4000，估計列數變成 1000，pg_stats 顯示 item 有 4 種品項，各占 0.25。再寫入兩千筆咖啡豆之後，統計資料仍停在舊的數字，估計列數是 1548，再執行一次 ANALYZE 之後 reltuples 變成 6000，估計列數變成 3000，咖啡豆的比例變成 0.5。對不存在的資料表執行 ANALYZE 會出現錯誤，回到儲存點之後，最後 ROLLBACK，示範資料表和它的統計資料都沒有留下，purchase 和 vendor 沒有改變。"
---

上一篇：[用 TRUNCATE 清空資料表](/posts/pg-76-truncate/)

# 用 ANALYZE 更新統計資料

淑芬說：「上一篇用 TRUNCATE 清空資料表。清空之後又重新匯入一大批資料，查詢會不會因為資料變了很多，就選到不適合的做法。」

阿哲說：「有可能。PostgreSQL 執行查詢之前，會先由規劃器決定怎麼讀資料。規劃器判斷的依據之一，是資料表的統計資料，例如大約有幾列、某一欄有幾種值、哪些值最常見。第五十六篇用 EXPLAIN 看查詢計畫的時候，計畫裡的 rows 就是規劃器估計的列數。」

老周說：「統計資料是資料庫自己記的嗎。資料改了以後，它會跟著改嗎。」

阿哲說：「統計資料要用 ANALYZE 來更新。ANALYZE 會讀資料表的一部分資料，算出統計資料存起來。平常 autovacuum 會在背景自動做這件事，也可以自己執行 ANALYZE。今天在交易裡用示範資料表，看 ANALYZE 前後統計資料怎麼變，資料改了以後舊的統計資料會停在哪裡，再分析一次之後又怎麼更新。」

淑芬說：「今天會對 purchase 和 vendor 執行 ANALYZE 嗎。」

阿哲說：「不會。只分析交易裡建立的示範資料表，也不執行 VACUUM。看完之後 ROLLBACK。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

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

阿哲說：「開始交易，提示變成 island_light=*>，多了一顆星號。」

```
CREATE TABLE stat_demo (demo_no integer, item text, qty integer, supplier text);
```

```
CREATE TABLE
```

阿哲說：「示範資料表 stat_demo 用來放統計用的進貨明細，有明細編號、品項、數量和供應商。顯示 CREATE TABLE。」

```
INSERT INTO stat_demo SELECT g, (ARRAY['咖啡豆','茶包','糖包','紙杯'])[1 + g % 4], g % 100, CASE WHEN g % 4 < 2 THEN '山嵐茶行' ELSE '青山紙品' END FROM generate_series(1, 4000) g;
```

```
INSERT 0 4000
```

阿哲說：「用 generate_series 產生 1 到 4000，每一個數字寫成一筆。品項在茶包、糖包、紙杯、咖啡豆之間輪流，所以四種品項各一千筆。咖啡豆和茶包的供應商是山嵐茶行，糖包和紙杯的供應商是青山紙品。顯示 INSERT 0 4000。」

```
SELECT count(*) FROM stat_demo;
```

```
 count 
-------
  4000
(1 row)
```

淑芬說：「count 是 4000，四千筆都寫進去了。」

```
SELECT relname, reltuples, relpages FROM pg_class WHERE relname = 'stat_demo';
```

```
  relname  | reltuples | relpages 
-----------+-----------+----------
 stat_demo |        -1 |        0
(1 row)
```

老周說：「pg_class 裡 stat_demo 的 reltuples 是 -1，relpages 是 0。」

阿哲說：「reltuples 是資料表記錄的估計列數，relpages 是記錄的頁數。從 PostgreSQL 14 開始，還沒有分析過的資料表，reltuples 記成 -1，表示還不知道有幾列。這裡的 -1 和 0 就是還沒有統計資料的意思。」

```
SELECT relname, n_live_tup, n_mod_since_analyze, last_analyze FROM pg_stat_user_tables WHERE relname = 'stat_demo';
```

```
  relname  | n_live_tup | n_mod_since_analyze | last_analyze 
-----------+------------+---------------------+--------------
 stat_demo |          0 |                   0 | 
(1 row)
```

阿哲說：「再看 pg_stat_user_tables。n_live_tup 是 0，n_mod_since_analyze 是 0，last_analyze 是空的。」

老周說：「明明寫了四千筆，n_live_tup 卻是 0。」

阿哲說：「這張示範資料表是在目前這個交易裡建立的，交易還沒有結束，pg_stat_user_tables 這裡看到的是 0 和空白。今天判斷統計資料，以 pg_class 和 pg_stats 為準。」

```
EXPLAIN SELECT * FROM stat_demo WHERE item = '咖啡豆';
```

```
                         QUERY PLAN                         
------------------------------------------------------------
 Seq Scan on stat_demo  (cost=0.00..62.39 rows=13 width=72)
   Filter: (item = '咖啡豆'::text)
(2 rows)
```

阿哲說：「用 EXPLAIN 看查詢 item 等於咖啡豆的計畫。第五十六篇看過，計畫裡的 rows 是估計會得到的列數。今天只借這個估計列數，看統計資料有沒有更新。」

```
ANALYZE stat_demo;
```

```
ANALYZE
```

淑芬說：「計畫是 Seq Scan，rows=13。實際咖啡豆有一千筆，估計只有 13 列。」

阿哲說：「還沒有統計資料的時候，規劃器只能用預設的方式估，所以估出來和實際差很多。」

```
SELECT relname, reltuples, relpages FROM pg_class WHERE relname = 'stat_demo';
```

```
  relname  | reltuples | relpages 
-----------+-----------+----------
 stat_demo |      4000 |       31
(1 row)
```

阿哲說：「ANALYZE stat_demo，只分析這張示範資料表。顯示 ANALYZE。」

```
SELECT relname, n_live_tup, n_mod_since_analyze, last_analyze FROM pg_stat_user_tables WHERE relname = 'stat_demo';
```

```
  relname  | n_live_tup | n_mod_since_analyze | last_analyze 
-----------+------------+---------------------+--------------
 stat_demo |          0 |                   0 | 
(1 row)
```

老周說：「reltuples 變成 4000，relpages 變成 31。ANALYZE 把列數和頁數記下來了。」

```
EXPLAIN SELECT * FROM stat_demo WHERE item = '咖啡豆';
```

```
                          QUERY PLAN                          
--------------------------------------------------------------
 Seq Scan on stat_demo  (cost=0.00..81.00 rows=1000 width=28)
   Filter: (item = '咖啡豆'::text)
(2 rows)
```

淑芬說：「pg_stat_user_tables 還是 n_live_tup 0，last_analyze 空白。和剛才說的一樣，交易裡看不到這裡的變化。」

```
SELECT attname, null_frac, n_distinct, most_common_vals, most_common_freqs FROM pg_stats WHERE tablename = 'stat_demo' AND attname = 'item';
```

```
 attname | null_frac | n_distinct |    most_common_vals     |   most_common_freqs   
---------+-----------+------------+-------------------------+-----------------------
 item    |         0 |          4 | {咖啡豆,糖包,紙杯,茶包} | {0.25,0.25,0.25,0.25}
(1 row)
```

阿哲說：「再看一次同一句 EXPLAIN。」

```
SELECT attname, null_frac, n_distinct, most_common_vals, most_common_freqs FROM pg_stats WHERE tablename = 'stat_demo' AND attname = 'supplier';
```

```
 attname  | null_frac | n_distinct |  most_common_vals   | most_common_freqs 
----------+-----------+------------+---------------------+-------------------
 supplier |         0 |          2 | {山嵐茶行,青山紙品} | {0.5,0.5}
(1 row)
```

淑芬說：「rows=1000。四千筆裡咖啡豆占四分之一，估計一千列，和實際一樣。」

老周說：「width 也從 72 變成 28。有了統計資料，估計每一列的平均大小也跟著調整了。」

```
INSERT INTO stat_demo SELECT g, '咖啡豆', g % 100, '山嵐茶行' FROM generate_series(4001, 6000) g;
```

```
INSERT 0 2000
```

阿哲說：「pg_stats 是看統計資料內容的檢視。先看 item 這一欄。」

```
SELECT count(*) FROM stat_demo;
```

```
 count 
-------
  6000
(1 row)
```

阿哲說：「null_frac 是 0，表示這一欄沒有 NULL。n_distinct 是 4，表示有 4 種不同的品項。most_common_vals 列出最常見的值，咖啡豆、糖包、紙杯、茶包。most_common_freqs 是這些值各占的比例，四個都是 0.25。」

```
SELECT relname, reltuples, relpages FROM pg_class WHERE relname = 'stat_demo';
```

```
  relname  | reltuples | relpages 
-----------+-----------+----------
 stat_demo |      4000 |       31
(1 row)
```

阿哲說：「再看 supplier 這一欄。」

```
EXPLAIN SELECT * FROM stat_demo WHERE item = '咖啡豆';
```

```
                          QUERY PLAN                           
---------------------------------------------------------------
 Seq Scan on stat_demo  (cost=0.00..125.43 rows=1548 width=28)
   Filter: (item = '咖啡豆'::text)
(2 rows)
```

老周說：「supplier 的 n_distinct 是 2，最常見的值是山嵐茶行和青山紙品，比例各是 0.5。兩家各占一半，和寫入的資料一致。」

```
SELECT attname, null_frac, n_distinct, most_common_vals, most_common_freqs FROM pg_stats WHERE tablename = 'stat_demo' AND attname = 'item';
```

```
 attname | null_frac | n_distinct |    most_common_vals     |   most_common_freqs   
---------+-----------+------------+-------------------------+-----------------------
 item    |         0 |          4 | {咖啡豆,糖包,紙杯,茶包} | {0.25,0.25,0.25,0.25}
(1 row)
```

阿哲說：「接著改資料。再寫入 2000 筆，品項全部是咖啡豆，供應商是山嵐茶行。顯示 INSERT 0 2000。」

```
ANALYZE stat_demo;
```

```
ANALYZE
```

淑芬說：「count 是 6000。現在咖啡豆有三千筆。」

```
SELECT relname, reltuples, relpages FROM pg_class WHERE relname = 'stat_demo';
```

```
  relname  | reltuples | relpages 
-----------+-----------+----------
 stat_demo |      6000 |       48
(1 row)
```

老周說：「reltuples 還是 4000，relpages 還是 31。資料已經變成六千筆，記錄的列數還停在四千。」

```
EXPLAIN SELECT * FROM stat_demo WHERE item = '咖啡豆';
```

```
                          QUERY PLAN                           
---------------------------------------------------------------
 Seq Scan on stat_demo  (cost=0.00..123.00 rows=3000 width=29)
   Filter: (item = '咖啡豆'::text)
(2 rows)
```

阿哲說：「再看一次 EXPLAIN。」

```
SELECT attname, null_frac, n_distinct, most_common_vals, most_common_freqs FROM pg_stats WHERE tablename = 'stat_demo' AND attname = 'item';
```

```
 attname | null_frac | n_distinct |    most_common_vals     |           most_common_freqs            
---------+-----------+------------+-------------------------+----------------------------------------
 item    |         0 |          4 | {咖啡豆,糖包,紙杯,茶包} | {0.5,0.16666667,0.16666667,0.16666667}
(1 row)
```

淑芬說：「rows=1548。實際咖啡豆是三千筆，估計是 1548 列。」

阿哲說：「規劃器知道資料表變大了，所以估計比一千多，但它手上的統計資料還是舊的，估出來和實際的三千筆不一樣。」

```
SAVEPOINT before_analyze;
```

```
SAVEPOINT
```

阿哲說：「再看 item 的 pg_stats。」

```
ANALYZE stat_missing;
```

```
ERROR:  relation "stat_missing" does not exist
```

老周說：「比例還是四個 0.25。統計資料沒有跟著新寫入的資料改變。」

阿哲說：「寫入、修改、刪除資料的時候，統計資料不會馬上更新。要再執行一次 ANALYZE，才會重新計算。」

```
ROLLBACK TO SAVEPOINT before_analyze;
```

```
ROLLBACK
```

阿哲說：「再執行一次 ANALYZE stat_demo，顯示 ANALYZE。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「reltuples 變成 6000，relpages 變成 48。」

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

阿哲說：「再看 EXPLAIN。」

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

淑芬說：「rows=3000。咖啡豆實際是三千筆，估計也是三千列。」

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

老周說：「item 的比例變成 0.5、0.16666667、0.16666667、0.16666667。第一個是咖啡豆，六千筆裡有三千筆，占一半。另外三種各一千筆，各占大約六分之一。」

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

阿哲說：「看一個錯誤。先設一個儲存點 before_analyze。」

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

阿哲說：「對一張不存在的資料表 stat_missing 執行 ANALYZE。」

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

淑芬說：「失敗了。錯誤寫著 relation "stat_missing" does not exist。提示變成 island_light=!>，表示交易裡有錯誤。」

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「回到儲存點，提示回到 island_light=*>，交易可以繼續。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「示範資料表 stat_demo 和它的統計資料，都用 ROLLBACK 退回。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

老周說：「只剩 purchase 和 vendor。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

淑芬說：「進貨仍是五筆。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

老周說：「供應商仍是三家。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「purchase 的欄位沒有變，索引仍是 purchase_qty_idx 和 purchase_supplier_idx，外鍵仍指向 vendor。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「沒有實體化檢視。」

```
SELECT relname, reltuples FROM pg_class WHERE relname IN ('purchase', 'vendor') ORDER BY relname;
```

```
 relname  | reltuples 
----------+-----------
 purchase |         5
 vendor   |         3
(2 rows)
```

阿哲說：「沒有序號。」

```
SELECT count(*) FROM pg_stats WHERE tablename = 'stat_demo';
```

```
 count 
-------
     0
(1 row)
```

阿哲說：「沒有函式和程序。」

阿哲說：「好。今天看到用 ANALYZE 更新統計資料。stat_demo 寫入四千筆之後還沒有分析，reltuples 是 -1，EXPLAIN 估計咖啡豆是 13 列。ANALYZE stat_demo 之後，reltuples 是 4000，估計列數是 1000，pg_stats 裡 item 有 4 種品項，各占 0.25，supplier 有 2 家，各占 0.5。再寫入兩千筆咖啡豆，reltuples 仍是 4000，估計列數是 1548，比例仍是 0.25，舊的統計資料留著。再執行一次 ANALYZE，reltuples 變成 6000，估計列數變成 3000，咖啡豆的比例變成 0.5。交易裡 pg_stat_user_tables 的 n_live_tup 和 last_analyze 沒有顯示變化。對不存在的 stat_missing 執行 ANALYZE，錯誤寫著 relation 不存在，回到儲存點後繼續。最後 ROLLBACK，stat_demo 和它的統計資料都沒有留下，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十三篇終端機畫面：用 ANALYZE 更新統計資料](/images/posts/pg-77-analyze/terminal.png)
