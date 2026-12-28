---
title: "用 VACUUM 清掉已刪除的資料列"
date: 2026-12-29T04:14:54+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "VACUUM", "VACUUM FULL", "dead tuple"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用死結看兩個交易互相等待，這一篇用 VACUUM 清掉已刪除的資料列。建立示範資料表 vacuum_demo，寫入四千筆。刪除之前，n_live_tup 是 4000，n_dead_tup 是 0。刪掉三千筆之後，n_live_tup 是 1000，n_dead_tup 是 3000，資料表仍是 192 kB。在交易外面執行 VACUUM VERBOSE，輸出寫著清掉三千筆、留下一千筆、24 頁都還留著。之後 n_dead_tup 回到 0，大小仍是 192 kB。在 BEGIN 之後執行 VACUUM，出現 VACUUM cannot run inside a transaction block，再用 ROLLBACK 結束。VACUUM FULL 之後，大小變成 48 kB。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用死結看兩個交易互相等待](/posts/pg-86-deadlock/)

# 用 VACUUM 清掉已刪除的資料列

淑芬說：「上一篇用死結看兩個交易互相等待。平常刪除資料的時候，刪掉的資料列會馬上從資料表裡消失嗎。」

阿哲說：「不會馬上消失。PostgreSQL 刪除一筆資料列時，先把它記成已刪除，舊的資料列還留在原來的位置。更新一筆資料列時也類似，舊的版本會留下來。這些留下來的舊資料列，叫做已刪除的資料列。」

老周說：「那這些舊的資料列什麼時候才會清掉。」

阿哲說：「用 VACUUM 清掉。VACUUM 會把已經沒有任何交易需要的舊資料列清掉，空出來的位置留給之後寫入再用。平常 autovacuum 會在背景自動做這件事，也可以自己執行 VACUUM。」

淑芬說：「第九十三篇講過 ANALYZE。VACUUM 和 ANALYZE 是同一件事嗎。」

阿哲說：「不是同一件事。ANALYZE 更新的是規劃器參考的統計資料。今天只看 VACUUM 怎麼清掉已刪除的資料列。」

老周說：「今天會對 purchase 和 vendor 執行 VACUUM 嗎。」

阿哲說：「不會。今天另外建立示範資料表 vacuum_demo，刪除和 VACUUM 只在這張資料表上做，最後把它刪掉。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，已經連進 island_light。」

```
CREATE TABLE vacuum_demo (id integer, item text, qty integer);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。vacuum_demo 有 id、item、qty 三欄。」

阿哲說：「用 generate_series 產生 1 到 4000，寫進 4000 筆。品項用陣列依 id 輪流放咖啡豆、攪拌棒、糖包、紙杯。」

```
INSERT INTO vacuum_demo SELECT g, (ARRAY['咖啡豆','攪拌棒','糖包','紙杯'])[1 + g % 4], 1 + g % 50 FROM generate_series(1, 4000) AS g;
```

```
INSERT 0 4000
```

淑芬說：「INSERT 0 4000，寫進了四千筆。」

阿哲說：「看 pg_stat_user_tables 的 n_live_tup 和 n_dead_tup。n_live_tup 是估計還活著的資料列數，n_dead_tup 是估計已經刪除或被更新取代、但還沒清掉的資料列數。」

```
SELECT relname, n_live_tup, n_dead_tup FROM pg_stat_user_tables WHERE relname = 'vacuum_demo';
```

```
   relname   | n_live_tup | n_dead_tup 
-------------+------------+------------
 vacuum_demo |       4000 |          0
(1 row)
```

老周說：「n_live_tup 是 4000，n_dead_tup 是 0。剛寫進去，還沒有刪除任何資料列。」

阿哲說：「順便看資料表本身佔多大。用 pg_relation_size 看 vacuum_demo 的大小，再用 pg_size_pretty 換成容易讀的單位。」

```
SELECT pg_size_pretty(pg_relation_size('vacuum_demo')) AS size;
```

```
  size  
--------
 192 kB
(1 row)
```

淑芬說：「size 是 192 kB。」

阿哲說：「刪除 id 小於或等於 3000 的資料列，也就是刪掉四千筆裡的三千筆。」

```
DELETE FROM vacuum_demo WHERE id <= 3000;
```

```
DELETE 3000
```

老周說：「DELETE 3000，刪掉了三千筆。」

阿哲說：「刪除之後，再看一次 n_live_tup 和 n_dead_tup。」

```
SELECT relname, n_live_tup, n_dead_tup FROM pg_stat_user_tables WHERE relname = 'vacuum_demo';
```

```
   relname   | n_live_tup | n_dead_tup 
-------------+------------+------------
 vacuum_demo |       1000 |       3000
(1 row)
```

淑芬說：「n_live_tup 是 1000，n_dead_tup 是 3000。刪掉的三千筆沒有馬上從資料表裡消失，而是先記成已刪除的資料列。」

阿哲說：「這些已刪除的資料列還佔著位置。再看一次資料表大小。」

```
SELECT pg_size_pretty(pg_relation_size('vacuum_demo')) AS size;
```

```
  size  
--------
 192 kB
(1 row)
```

老周說：「還是 192 kB。刪掉三千筆之後，資料表沒有變小。」

阿哲說：「對 vacuum_demo 執行 VACUUM VERBOSE。VERBOSE 會把清理的過程印出來。VACUUM 不能放在交易裡，所以這一句在交易外面執行。」

```
VACUUM VERBOSE vacuum_demo;
```

```
INFO:  vacuuming "island_light.public.vacuum_demo"
INFO:  finished vacuuming "island_light.public.vacuum_demo": index scans: 0
pages: 0 removed, 24 remain, 24 scanned (100.00% of total), 0 eagerly scanned
tuples: 3000 removed, 1000 remain, 0 are dead but not yet removable
removable cutoff: 11293, which was 0 XIDs old when operation ended
new relfrozenxid: 11290, which is 1 XIDs ahead of previous value
frozen: 0 pages from table (0.00% of total) had 0 tuples frozen
visibility map: 24 pages set all-visible, 17 pages set all-frozen (0 were all-visible)
index scan not needed: 0 pages from table (0.00% of total) had 0 dead item identifiers removed
avg read rate: 0.000 MB/s, avg write rate: 59.524 MB/s
buffer usage: 63 hits, 0 reads, 4 dirtied
WAL usage: 28 records, 4 full page images, 40654 bytes, 32768 full page image bytes, 0 buffers full
memory usage: dead item storage 0.02 MB accumulated across 0 resets (limit 64.00 MB each)
system usage: CPU: user: 0.00 s, system: 0.00 s, elapsed: 0.00 s
INFO:  vacuuming "island_light.pg_toast.pg_toast_22491"
INFO:  finished vacuuming "island_light.pg_toast.pg_toast_22491": index scans: 0
pages: 0 removed, 0 remain, 0 scanned (100.00% of total), 0 eagerly scanned
tuples: 0 removed, 0 remain, 0 are dead but not yet removable
removable cutoff: 11293, which was 0 XIDs old when operation ended
new relfrozenxid: 11293, which is 4 XIDs ahead of previous value
frozen: 0 pages from table (100.00% of total) had 0 tuples frozen
visibility map: 0 pages set all-visible, 0 pages set all-frozen (0 were all-visible)
index scan not needed: 0 pages from table (100.00% of total) had 0 dead item identifiers removed
avg read rate: 28.513 MB/s, avg write rate: 0.000 MB/s
buffer usage: 27 hits, 1 reads, 0 dirtied
WAL usage: 1 records, 0 full page images, 258 bytes, 0 full page image bytes, 0 buffers full
memory usage: dead item storage 0.02 MB accumulated across 0 resets (limit 64.00 MB each)
system usage: CPU: user: 0.00 s, system: 0.00 s, elapsed: 0.00 s
VACUUM
```

淑芬說：「第一段是 vacuum_demo 本身。tuples 那一行寫 tuples: 3000 removed, 1000 remain, 0 are dead but not yet removable，清掉了三千筆已刪除的資料列，留下一千筆。」

阿哲說：「pages 那一行寫 pages: 0 removed, 24 remain, 24 scanned。掃過 24 頁，沒有移除任何一頁，24 頁都還留著。清掉的是頁裡面已刪除的資料列，空出來的位置以後可以再放新的資料列。」

老周說：「第二段是 vacuum_demo 的 TOAST 資料表，用來放比較長的值。這裡 tuples: 0 removed, 0 remain，沒有東西要清。最後回覆 VACUUM。」

```
SELECT relname, n_live_tup, n_dead_tup FROM pg_stat_user_tables WHERE relname = 'vacuum_demo';
```

```
   relname   | n_live_tup | n_dead_tup 
-------------+------------+------------
 vacuum_demo |       1000 |          0
(1 row)
```

淑芬說：「n_live_tup 是 1000，n_dead_tup 是 0。三千筆已刪除的資料列清掉了。」

```
SELECT pg_size_pretty(pg_relation_size('vacuum_demo')) AS size;
```

```
  size  
--------
 192 kB
(1 row)
```

老周說：「還是 192 kB。已刪除的資料列清掉了，資料表的大小沒有變。空出來的位置留在資料表裡，之後寫入可以再用。」

阿哲說：「數一下剩下幾筆。」

```
SELECT count(*) FROM vacuum_demo;
```

```
 count 
-------
  1000
(1 row)
```

淑芬說：「count 是 1000，剩下一千筆。」

阿哲說：「再看 VACUUM 放在交易裡會怎麼樣。先用 BEGIN 開始交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，表示正在交易裡。」

```
VACUUM vacuum_demo;
```

```
ERROR:  VACUUM cannot run inside a transaction block
```

淑芬說：「出現 ERROR: VACUUM cannot run inside a transaction block。VACUUM 不能在交易區塊裡執行。提示的結尾從星號變成驚嘆號，表示這個交易出錯了。」

阿哲說：「用 ROLLBACK 結束這個出錯的交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「剛才看到一般的 VACUUM 不會讓資料表變小。如果要把空出來的空間還給作業系統，可以用 VACUUM FULL。VACUUM FULL 會重寫整張資料表，執行期間會鎖住資料表，平常不要隨便對大的資料表使用。」

```
VACUUM FULL vacuum_demo;
```

```
VACUUM
```

淑芬說：「回覆 VACUUM。」

```
SELECT pg_size_pretty(pg_relation_size('vacuum_demo')) AS size;
```

```
 size  
-------
 48 kB
(1 row)
```

老周說：「size 變成 48 kB。剛才一直是 192 kB，VACUUM FULL 之後才變小。」

阿哲說：「示範資料表可以刪掉了。」

```
DROP TABLE vacuum_demo;
```

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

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

老周說：「只有 purchase 和 vendor，vacuum_demo 已經不在了。」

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

淑芬說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

老周說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「擴充仍只有 plpgsql。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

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

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「今天用 VACUUM 清掉已刪除的資料列。vacuum_demo 寫入四千筆之後，n_live_tup 是 4000，n_dead_tup 是 0，大小是 192 kB。刪掉三千筆之後，n_live_tup 是 1000，n_dead_tup 是 3000，大小仍是 192 kB。在交易外面執行 VACUUM VERBOSE，輸出寫著清掉三千筆、留下一千筆，24 頁都還留著。之後 n_dead_tup 回到 0，大小仍是 192 kB，剩下一千筆。在 BEGIN 之後執行 VACUUM，出現 VACUUM cannot run inside a transaction block，用 ROLLBACK 結束。VACUUM FULL 之後，大小變成 48 kB。最後刪除 vacuum_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零三篇終端機畫面：用 VACUUM 清掉已刪除的資料列](/images/posts/pg-87-vacuum/terminal.png)
