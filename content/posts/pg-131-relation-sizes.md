---
title: "分開查看資料表、索引和 TOAST 佔用的空間"
date: 2026-12-29T07:19:48+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "儲存空間", "pg_size_pretty"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇比較 numeric 和浮點數的捨入與轉型結果，這一篇用 pg_relation_size、pg_table_size、pg_indexes_size 和 pg_total_relation_size 分開查看資料表佔用的空間，再用 pg_size_pretty 換成容易讀的單位。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[比較 numeric 和浮點數的捨入與轉型結果](/posts/pg-130-numeric-rounding/)

# 分開查看資料表、索引和 TOAST 佔用的空間

淑芬說：「進貨紀錄越存越多，我想知道資料表本身和索引各佔多少空間。」

阿哲說：「可以用幾個不同的函式分開看。較長的資料還可能存到另外的 TOAST 資料表，所以只看資料表本身不一定是全部。」

老周說：「那我們從一張空的示範表開始看。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

```
psql -d island_light
```

老周說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。」

```
BEGIN;
```

阿哲說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
SELECT pg_size_pretty(512::bigint) AS small,
 pg_size_pretty(20480::bigint) AS kilobytes,
 pg_size_pretty(10485760::bigint) AS megabytes;
```

老周說：「先用 pg_size_pretty 把幾個位元組數換成容易讀的單位。」

```
   small   | kilobytes | megabytes 
-----------+-----------+-----------
 512 bytes | 20 kB     | 10 MB
(1 row)
```

淑芬說：「512 顯示為 512 bytes，20480 是 20 kB，10485760 是 10 MB。」

```
CREATE TABLE size_demo (id integer, note text);
```

阿哲說：「建立示範表 size_demo。」

```
CREATE TABLE
```

```
SELECT c.reltoastrelid::regclass AS toast_table,
 pg_total_relation_size(c.reltoastrelid) AS toast_total
FROM pg_class c WHERE c.oid = 'size_demo'::regclass;
```

老周說：「看看 PostgreSQL 為這張表建立的 TOAST 資料表，它用來存放較長的資料。」

```
       toast_table       | toast_total 
-------------------------+-------------
 pg_toast.pg_toast_23713 |        8192
(1 row)
```

淑芬說：「TOAST 資料表是 pg_toast.pg_toast_23713，總共佔 8192 位元組。」

```
SELECT pg_relation_size('size_demo') AS table_bytes,
 pg_total_relation_size('size_demo') AS total_bytes;
```

阿哲說：「看看空的 size_demo。」

```
 table_bytes | total_bytes 
-------------+-------------
           0 |        8192
(1 row)
```

老周說：「資料表本身是 0，總大小是 8192 位元組，和剛才 TOAST 的大小相同。」

```
INSERT INTO size_demo
SELECT g, '進貨' || g FROM generate_series(1,2000) AS g;
```

淑芬說：「放入兩千筆簡短的進貨備註。」

```
INSERT 0 2000
```

阿哲說：「回覆 INSERT 0 2000。」

```
SELECT pg_relation_size('size_demo') AS table_bytes,
 pg_indexes_size('size_demo') AS index_bytes,
 pg_total_relation_size('size_demo') AS total_bytes;
```

老周說：「再看一次大小。」

```
 table_bytes | index_bytes | total_bytes 
-------------+-------------+-------------
       90112 |           0 |      122880
(1 row)
```

淑芬說：「資料表本身是 90112 位元組。這張表還沒有自己的索引，所以 pg_indexes_size 是 0。總大小是 122880 位元組，還包含 TOAST 和其他輔助空間。」

```
CREATE INDEX size_demo_id_idx ON size_demo (id);
```

阿哲說：「在 id 上建立索引。」

```
CREATE INDEX
```

```
SELECT pg_size_pretty(pg_relation_size('size_demo')) AS table_size,
 pg_size_pretty(pg_relation_size('size_demo_id_idx')) AS index_size,
 pg_size_pretty(pg_indexes_size('size_demo')) AS all_indexes,
 pg_size_pretty(pg_total_relation_size('size_demo')) AS total_size;
```

老周說：「用容易讀的單位比較各個部分。」

```
 table_size | index_size | all_indexes | total_size 
------------+------------+-------------+------------
 88 kB      | 64 kB      | 64 kB       | 184 kB
(1 row)
```

淑芬說：「資料表本身是 88 kB，新索引是 64 kB，總大小是 184 kB。pg_relation_size 也可以直接查看某一個索引。」

```
UPDATE size_demo SET note = (
 SELECT string_agg(md5(id::text || '-' || g::text), '')
 FROM generate_series(1,100) AS g
) WHERE id <= 100;
```

阿哲說：「把前一百筆的備註改成較長、不容易壓縮的文字。」

```
UPDATE 100
```

老周說：「回覆 UPDATE 100。」

```
SELECT pg_size_pretty(pg_relation_size('size_demo')) AS main_size,
 pg_size_pretty(pg_table_size('size_demo')) AS table_with_toast,
 pg_size_pretty(pg_indexes_size('size_demo')) AS all_indexes,
 pg_size_pretty(pg_total_relation_size('size_demo')) AS total_size;
```

淑芬說：「比較 pg_relation_size 和 pg_table_size。」

```
 main_size | table_with_toast | all_indexes | total_size 
-----------+------------------+-------------+------------
 96 kB     | 560 kB           | 72 kB       | 632 kB
(1 row)
```

阿哲說：「資料表本身是 96 kB，pg_table_size 是 560 kB，因為它還包含 TOAST 和輔助空間。索引是 72 kB，總大小是 632 kB。」

```
SELECT pg_table_size('size_demo') + pg_indexes_size('size_demo')
 = pg_total_relation_size('size_demo') AS total_matches;
```

老周說：「確認兩個部分加起來是否等於總大小。」

```
 total_matches 
---------------
 t
(1 row)
```

淑芬說：「結果是 t。pg_table_size 加上 pg_indexes_size，等於 pg_total_relation_size。」

```
DELETE FROM size_demo;
```

阿哲說：「刪除示範表裡的全部資料。」

```
DELETE 2000
```

老周說：「回覆 DELETE 2000。」

```
SELECT count(*) AS remaining,
 pg_size_pretty(pg_total_relation_size('size_demo')) AS total_size
FROM size_demo;
```

淑芬說：「看看刪除後的大小。」

```
 remaining | total_size 
-----------+------------
         0 | 632 kB
(1 row)
```

阿哲說：「資料已經是 0 筆，總大小仍然是 632 kB。DELETE 不會立刻把這些空間還給作業系統。」

```
TRUNCATE size_demo;
```

老周說：「再用 TRUNCATE 清空這張示範表。」

```
TRUNCATE TABLE
```

淑芬說：「回覆 TRUNCATE TABLE。」

```
SELECT pg_relation_size('size_demo') AS table_bytes,
 pg_indexes_size('size_demo') AS index_bytes,
 pg_total_relation_size('size_demo') AS total_bytes;
```

阿哲說：「看看 TRUNCATE 後的大小。」

```
 table_bytes | index_bytes | total_bytes 
-------------+-------------+-------------
           0 |        8192 |       49152
(1 row)
```

老周說：「資料表本身變成 0，索引是 8192 位元組，總大小是 49152 位元組，比剛才小了很多。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.size_demo') IS NULL AS size_removed;
```

老周說：「確認示範資料表。」

```
 size_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，示範資料表已經不在了。」

```
\dt
```

阿哲說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor。」

```
\di
```

淑芬說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

阿哲說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

阿哲說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

老周說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

淑芬說：「看一下進貨。」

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

阿哲說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

老周說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「要知道一張資料表總共佔多少空間，可以看 pg_total_relation_size；想分開檢查，再看資料表本身和索引。」

老周說：「這次寫入較長的文字後，資料表本身只有 96 kB，總大小卻有 632 kB。」

淑芬說：「刪除資料後，檔案大小也不一定馬上變小。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十七篇終端機畫面：分開查看資料表、索引和 TOAST 佔用的空間](/images/posts/pg-131-relation-sizes/terminal.png)
