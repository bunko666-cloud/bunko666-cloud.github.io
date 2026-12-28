---
title: "用 TOAST 存放較大的欄位值"
date: 2026-12-29T05:34:55+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "TOAST", "儲存"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用規則改寫對資料表的操作，這一篇看 PostgreSQL 怎麼用 TOAST 存放較大的欄位值。先建立示範資料表 toast_demo，寫入一個 100 個 a 的短值和一個 10000 個 b 的長值。octet_length 分別是 100 和 10000，pg_column_size 卻是 101 和 58，長值被壓縮了。pg_column_toast_chunk_id 兩筆都是空的，TOAST 資料表的大小是 0。用反斜線 d 加號看資料表，note 的 Storage 是 extended。把 note 改成 SET STORAGE EXTERNAL 之後，再寫入一個 10000 個 c 的長值，這一筆的 pg_column_size 是 10000，chunk_id 有編號，TOAST 資料表變成 16384 位元組，而先前那一筆仍是 58。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用規則改寫對資料表的操作](/posts/pg-100-rules/)

# 用 TOAST 存放較大的欄位值

淑芬說：「如果某一欄要放很長的說明文字，資料庫會怎麼存。會不會把整張表撐得很大。」

阿哲說：「PostgreSQL 遇到比較大的欄位值時，會先試著壓縮。如果壓縮之後還是太大，就把它搬到旁邊另一張專門存放的資料表，原本那一列只留一個指向那邊的記號。這套做法叫做 TOAST。」

老周說：「旁邊那張資料表，我們自己看得到嗎。」

阿哲說：「平常查詢時不用管它，讀出來的值和原本寫進去的一樣。今天用一張示範資料表，比較短的值和長的值實際佔多少空間，再看看什麼時候會搬到旁邊。」

淑芬說：「那會動到 purchase 或 vendor 嗎。」

阿哲說：「不會。只建立 toast_demo，最後刪掉，purchase 和 vendor 只在最後讀一次。」

```
pwd
```

老周說：「先確認目前在哪個目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「照平常的方式連進 island_light。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
CREATE TABLE toast_demo (id integer PRIMARY KEY, label text, note text);
```

淑芬說：「建立示範資料表。」

```
CREATE TABLE
```

阿哲說：「回覆 CREATE TABLE。id 是主鍵，label 記這一筆是什麼，note 是等一下要放短值和長值的文字欄位。」

```
\d+ toast_demo
```

老周說：「用反斜線 d 加號看這張表，會比平常多列出一些資訊。」

```
                                        Table "public.toast_demo"
 Column |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
--------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 id     | integer |           | not null |         | plain    |             |              | 
 label  | text    |           |          |         | extended |             |              | 
 note   | text    |           |          |         | extended |             |              | 
Indexes:
    "toast_demo_pkey" PRIMARY KEY, btree (id)
Not-null constraints:
    "toast_demo_id_not_null" NOT NULL "id"
Access method: heap
```

淑芬說：「多了 Storage 這一欄。id 是 plain，label 和 note 都是 extended。」

阿哲說：「extended 是 text 的預設做法，可以壓縮，也可以搬到旁邊。plain 表示不壓縮也不搬，integer 這種固定長度的型別就是這樣。」

```
INSERT INTO toast_demo (id, label, note) VALUES (1, '短的', repeat('a', 100));
```

老周說：「先寫入一筆短的，note 用 repeat 產生 100 個 a。」

```
INSERT 0 1
```

淑芬說：「回覆 INSERT 0 1。」

```
INSERT INTO toast_demo (id, label, note) VALUES (2, '重複的長字串', repeat('b', 10000));
```

阿哲說：「再寫入一筆長的，note 是 10000 個 b。」

```
INSERT 0 1
```

老周說：「也是 INSERT 0 1。」

```
SELECT id, label, left(note, 8) AS prefix, octet_length(note) AS bytes, pg_column_size(note) AS stored FROM toast_demo ORDER BY id;
```

淑芬說：「比較這兩筆的長度。octet_length 算的是內容本身有幾個位元組，pg_column_size 算的是這個值實際存放時佔多少。left 只取前面 8 個字，確認內容是什麼，不用把整串印出來。」

```
 id |    label     |  prefix  | bytes | stored 
----+--------------+----------+-------+--------
  1 | 短的         | aaaaaaaa |   100 |    101
  2 | 重複的長字串 | bbbbbbbb | 10000 |     58
(2 rows)
```

阿哲說：「短的那筆 prefix 是 aaaaaaaa，bytes 是 100，stored 是 101，多出來的 1 是記錄長度用的。」

老周說：「長的那筆 prefix 是 bbbbbbbb，bytes 是 10000，stored 卻只有 58。同樣的 b 重複很多次，壓縮之後變得很小。」

```
SELECT id, label, pg_column_toast_chunk_id(note) AS chunk_id FROM toast_demo ORDER BY id;
```

淑芬說：「壓縮了，那它有沒有被搬到旁邊。用 pg_column_toast_chunk_id 看，這個函式會回傳值在 TOAST 資料表裡的編號，沒有搬出去的話就是空的。」

```
 id |    label     | chunk_id 
----+--------------+----------
  1 | 短的         |         
  2 | 重複的長字串 |         
(2 rows)
```

阿哲說：「兩筆的 chunk_id 都是空的。長的那筆雖然有 10000 個位元組，壓縮後只有 58，還放得進原本那一列。」

```
SELECT relname, reltoastrelid::regclass AS toast_table FROM pg_class WHERE oid = 'toast_demo'::regclass;
```

老周說：「那旁邊那張 TOAST 資料表叫什麼名字。」

```
  relname   |       toast_table       
------------+-------------------------
 toast_demo | pg_toast.pg_toast_22910
(1 row)
```

淑芬說：「toast_demo 的 TOAST 資料表是 pg_toast.pg_toast_22910，在 pg_toast 這個 schema 裡。」

```
SELECT pg_relation_size('toast_demo') AS main_bytes, pg_relation_size(reltoastrelid) AS toast_bytes FROM pg_class WHERE oid = 'toast_demo'::regclass;
```

阿哲說：「再看兩邊各佔多少位元組。」

```
 main_bytes | toast_bytes 
------------+-------------
       8192 |           0
(1 row)
```

老周說：「toast_demo 本身是 8192，TOAST 資料表是 0。旁邊還沒有放東西。」

```
ALTER TABLE toast_demo ALTER COLUMN note SET STORAGE EXTERNAL;
```

淑芬說：「如果長的值不能壓縮，會怎麼樣。」

阿哲說：「把 note 的儲存方式改成 EXTERNAL。EXTERNAL 表示不壓縮，太大的時候直接搬到旁邊。」

```
ALTER TABLE
```

老周說：「回覆 ALTER TABLE。」

```
\d+ toast_demo
```

淑芬說：「再看一次這張表。」

```
                                        Table "public.toast_demo"
 Column |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
--------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 id     | integer |           | not null |         | plain    |             |              | 
 label  | text    |           |          |         | extended |             |              | 
 note   | text    |           |          |         | external |             |              | 
Indexes:
    "toast_demo_pkey" PRIMARY KEY, btree (id)
Not-null constraints:
    "toast_demo_id_not_null" NOT NULL "id"
Access method: heap
```

阿哲說：「note 的 Storage 從 extended 變成 external 了。id 還是 plain，label 還是 extended。」

```
INSERT INTO toast_demo (id, label, note) VALUES (3, '不壓縮的長字串', repeat('c', 10000));
```

老周說：「寫入第三筆，note 是 10000 個 c。」

```
INSERT 0 1
```

淑芬說：「回覆 INSERT 0 1。」

```
SELECT id, label, left(note, 8) AS prefix, octet_length(note) AS bytes, pg_column_size(note) AS stored, pg_column_toast_chunk_id(note) AS chunk_id FROM toast_demo ORDER BY id;
```

阿哲說：「把長度、存放大小和 chunk_id 一起查出來。」

```
 id |     label      |  prefix  | bytes | stored | chunk_id 
----+----------------+----------+-------+--------+----------
  1 | 短的           | aaaaaaaa |   100 |    101 |         
  2 | 重複的長字串   | bbbbbbbb | 10000 |     58 |         
  3 | 不壓縮的長字串 | cccccccc | 10000 |  10000 |    22918
(3 rows)
```

老周說：「第三筆 prefix 是 cccccccc，bytes 是 10000，stored 也是 10000，沒有被壓縮。它的 chunk_id 是 22918，表示已經搬到旁邊了。」

淑芬說：「第二筆還是 stored 58，chunk_id 也還是空的。」

阿哲說：「對，改儲存方式只影響之後寫入的值，先前已經存好的第二筆不會重新處理。」

```
SELECT pg_relation_size('toast_demo') AS main_bytes, pg_relation_size(reltoastrelid) AS toast_bytes FROM pg_class WHERE oid = 'toast_demo'::regclass;
```

淑芬說：「再看一次兩邊的大小。」

```
 main_bytes | toast_bytes 
------------+-------------
       8192 |       16384
(1 row)
```

阿哲說：「toast_demo 本身還是 8192，TOAST 資料表變成 16384。第三筆的內容放在旁邊了。」

```
DROP TABLE toast_demo;
```

老周說：「刪除示範資料表。」

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE，旁邊的 TOAST 資料表也會一起刪掉。」

```
\dt
```

阿哲說：「看看剩下哪些資料表。」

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

阿哲說：「是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「檢視呢。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「還是 purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「較大的值預設會先壓縮，壓縮後夠小就留在原本那一列。不壓縮又太大的值，才會搬到旁邊的 TOAST 資料表。這些都是資料庫自己處理的，查詢時看到的內容不會變。」

老周說：「今天看了 TOAST 怎麼存放較大的欄位值。100 個 a 的短值，octet_length 是 100，pg_column_size 是 101。10000 個 b 的長值，octet_length 是 10000，pg_column_size 只有 58，是壓縮後留在原本那一列，chunk_id 是空的。把 note 改成 EXTERNAL 之後寫入的 10000 個 c，pg_column_size 是 10000，chunk_id 有編號，TOAST 資料表從 0 變成 16384 位元組。最後示範資料表刪掉了。」

淑芬說：「我也記住了，長的值不一定會搬到旁邊，能壓縮得很小的話，還是會留在原本那一列。」

下面是實際在終端機跑過的畫面。

![第一百一十七篇終端機畫面：用 TOAST 存放較大的欄位值](/images/posts/pg-101-toast/terminal.png)
