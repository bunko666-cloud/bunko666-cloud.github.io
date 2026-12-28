---
title: "用 fillfactor 保留資料頁的空間"
date: 2026-12-29T04:47:35+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "fillfactor", "VACUUM FULL", "HOT 更新"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 pg_locks 看目前的鎖，這一篇用 fillfactor 保留資料頁的空間。fillfactor 是寫入資料表時，一個資料頁填到多少百分比，剩下的空間留給之後的更新。建立兩張欄位相同的示範資料表，ff_default 用預設值，ff_low 設成 50。描述資料表的指令和 pg_class 的 reloptions 都看得到 fillfactor=50。各放進 2000 筆之後，ff_default 是 104 kB、13 頁，ff_low 是 208 kB、26 頁。兩張都更新 2000 筆之後，ff_default 的 HOT 更新是 0 筆，大小變成 208 kB，ff_low 的 HOT 更新是 2000 筆，大小仍是 208 kB。用 ALTER TABLE 把 ff_low 的 fillfactor 改成 100，大小沒有變，一般的 VACUUM 之後也沒有變，VACUUM FULL 重寫之後變成 104 kB、13 頁。fillfactor 設成 5 或 101 都會出現超出範圍的錯誤。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 pg_locks 看目前的鎖](/posts/pg-92-pg-locks/)

# 用 fillfactor 保留資料頁的空間

淑芬說：「上一篇用 pg_locks 看目前的鎖。資料表常常要更新，更新之後資料表有時會變大，有沒有辦法先留一點空間給更新用。」

阿哲說：「可以設定 fillfactor。fillfactor 是寫入資料表時，一個資料頁填到多少百分比。設成 50，寫入時每一頁大約只填一半，另一半留著，之後更新的新版本比較有機會放在同一頁。」

老周說：「沒有設定的時候，fillfactor 是多少。」

阿哲說：「資料表的預設 fillfactor 是 100，寫入時盡量把頁填滿。今天用兩張示範資料表比較預設值和 50 的差別。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 ff_default 和 ff_low，最後把它們刪掉。」

```
pwd
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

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

淑芬說：「提示是 island_light=>，已經連進 island_light。」

阿哲說：「今天不改 purchase 和 vendor，另外建立兩張示範資料表，欄位一樣，都是 id、item、qty。第一張 ff_default 不指定 fillfactor。」

```
CREATE TABLE ff_default (id integer, item text, qty integer);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

阿哲說：「第二張 ff_low 在最後加上 WITH (fillfactor = 50)，把 fillfactor 設成 50。」

```
CREATE TABLE ff_low (id integer, item text, qty integer) WITH (fillfactor = 50);
```

```
CREATE TABLE
```

淑芬說：「也是回覆 CREATE TABLE。」

阿哲說：「用描述資料表的指令看 ff_default。這個指令會多列出儲存方式和選項。」

```
\d+ ff_default
```

```
                                        Table "public.ff_default"
 Column |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
--------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 id     | integer |           |          |         | plain    |             |              | 
 item   | text    |           |          |         | extended |             |              | 
 qty    | integer |           |          |         | plain    |             |              | 
Access method: heap
```

老周說：「列出三個欄位，下面一行是 Access method: heap。沒有 Options 那一行。」

阿哲說：「沒有 Options，表示沒有另外設定儲存參數，fillfactor 用預設值。再用同一個指令看 ff_low。」

```
\d+ ff_low
```

```
                                          Table "public.ff_low"
 Column |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
--------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 id     | integer |           |          |         | plain    |             |              | 
 item   | text    |           |          |         | extended |             |              | 
 qty    | integer |           |          |         | plain    |             |              | 
Access method: heap
Options: fillfactor=50
```

淑芬說：「欄位和 ff_default 一樣，最後多了一行 Options: fillfactor=50。」

阿哲說：「也可以直接查 pg_class 的 reloptions 欄位，一次看兩張資料表。」

```
SELECT relname, reloptions FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   |   reloptions    
------------+-----------------
 ff_default | 
 ff_low     | {fillfactor=50}
(2 rows)
```

老周說：「ff_default 的 reloptions 是空的，ff_low 是 {fillfactor=50}，和剛才看到的一樣。」

阿哲說：「接著放進一樣多的資料。用 generate_series 從 1 到 2000，每張資料表放 2000 筆，item 都是咖啡豆，qty 是 id 除以 100 的餘數。」

```
INSERT INTO ff_default SELECT g, '咖啡豆', g % 100 FROM generate_series(1, 2000) g;
```

```
INSERT 0 2000
```

淑芬說：「回覆 INSERT 0 2000。」

阿哲說：「ff_low 也放 2000 筆。」

```
INSERT INTO ff_low SELECT g, '咖啡豆', g % 100 FROM generate_series(1, 2000) g;
```

```
INSERT 0 2000
```

老周說：「也是 INSERT 0 2000。」

阿哲說：「比較兩張資料表的大小。pg_relation_size 是資料表本身佔的位元組數，pg_size_pretty 把它換成比較好讀的單位。資料頁預設是 8192 位元組，所以位元組數除以 8192 就是資料頁的數目。」

```
SELECT relname, pg_relation_size(oid) AS bytes, pg_size_pretty(pg_relation_size(oid)) AS size, pg_relation_size(oid) / 8192 AS pages FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   | bytes  |  size  | pages 
------------+--------+--------+-------
 ff_default | 106496 | 104 kB |    13
 ff_low     | 212992 | 208 kB |    26
(2 rows)
```

淑芬說：「ff_default 是 106496 位元組，104 kB，13 頁。ff_low 是 212992 位元組，208 kB，26 頁。」

阿哲說：「一樣是 2000 筆，fillfactor 50 的 ff_low 用了兩倍的頁。每一頁大約只填一半，剩下的空間留著給之後的更新。再看每一張資料表最後一筆的 ctid。」

```
SELECT max(ctid) AS last_ctid FROM ff_default;
```

```
 last_ctid 
-----------
 (12,116)
(1 row)
```

老周說：「ff_default 的 max(ctid) 是 (12,116)。ctid 前面的數字是頁的編號，頁從 0 開始編號，所以最後一頁是第 12 頁，一共 13 頁。」

阿哲說：「再看 ff_low。」

```
SELECT max(ctid) AS last_ctid FROM ff_low;
```

```
 last_ctid 
-----------
 (25,50)
(1 row)
```

淑芬說：「ff_low 的 max(ctid) 是 (25,50)，最後一頁是第 25 頁，一共 26 頁，和剛才算出來的頁數一致。」

阿哲說：「現在把兩張資料表的 2000 筆都更新一次，qty 加 1。PostgreSQL 更新一筆資料時，會寫入一個新版本。如果新版本能放在同一頁，而且沒有索引欄位被改到，就可以做成 HOT 更新。」

```
UPDATE ff_default SET qty = qty + 1;
```

```
UPDATE 2000
```

老周說：「回覆 UPDATE 2000。」

阿哲說：「ff_low 也更新 2000 筆。」

```
UPDATE ff_low SET qty = qty + 1;
```

```
UPDATE 2000
```

淑芬說：「也是 UPDATE 2000。」

阿哲說：「統計資訊不會馬上寫出來，先呼叫 pg_stat_force_next_flush，讓這個連線的統計資訊在下一次讀取前寫出。」

```
SELECT pg_stat_force_next_flush();
```

```
 pg_stat_force_next_flush 
--------------------------
 
(1 row)
```

老周說：「回覆一列，內容是空的。」

阿哲說：「看 pg_stat_user_tables 的 n_tup_upd 和 n_tup_hot_upd。n_tup_upd 是更新的筆數，n_tup_hot_upd 是其中 HOT 更新的筆數。」

```
SELECT relname, n_tup_upd, n_tup_hot_upd FROM pg_stat_user_tables WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   | n_tup_upd | n_tup_hot_upd 
------------+-----------+---------------
 ff_default |      2000 |             0
 ff_low     |      2000 |          2000
(2 rows)
```

淑芬說：「兩張資料表的 n_tup_upd 都是 2000。ff_default 的 n_tup_hot_upd 是 0，ff_low 的 n_tup_hot_upd 是 2000。」

阿哲說：「ff_default 每一頁原本就填得比較滿，新版本放不進同一頁，所以沒有 HOT 更新。ff_low 每一頁留了一半空間，2000 筆更新都是 HOT 更新。再比較一次大小。」

```
SELECT relname, pg_relation_size(oid) AS bytes, pg_size_pretty(pg_relation_size(oid)) AS size, pg_relation_size(oid) / 8192 AS pages FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   | bytes  |  size  | pages 
------------+--------+--------+-------
 ff_default | 212992 | 208 kB |    26
 ff_low     | 212992 | 208 kB |    26
(2 rows)
```

老周說：「ff_default 變成 212992 位元組，208 kB，26 頁，比更新前多了一倍。ff_low 仍是 208 kB，26 頁。」

阿哲說：「ff_default 的新版本寫到新的頁，舊版本還留在原來的頁，所以變大了。ff_low 的新版本放在原來的頁，頁數沒有增加。接著對兩張資料表做一般的 VACUUM，清掉舊版本。」

```
VACUUM ff_default;
```

```
VACUUM
```

淑芬說：「回覆 VACUUM。」

```
VACUUM ff_low;
```

```
VACUUM
```

老周說：「也是回覆 VACUUM。」

阿哲說：「再看大小。」

```
SELECT relname, pg_relation_size(oid) AS bytes, pg_size_pretty(pg_relation_size(oid)) AS size, pg_relation_size(oid) / 8192 AS pages FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   | bytes  |  size  | pages 
------------+--------+--------+-------
 ff_default | 212992 | 208 kB |    26
 ff_low     | 212992 | 208 kB |    26
(2 rows)
```

淑芬說：「兩張都還是 208 kB，26 頁。一般的 VACUUM 把舊版本佔的空間標成可以再用，但不會把資料表縮小，也不會照新的 fillfactor 重新排。」

阿哲說：「現在用 ALTER TABLE 把 ff_low 的 fillfactor 改成 100。」

```
ALTER TABLE ff_low SET (fillfactor = 100);
```

```
ALTER TABLE
```

老周說：「回覆 ALTER TABLE。」

阿哲說：「看 reloptions 有沒有改到。」

```
SELECT relname, reloptions FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   |    reloptions    
------------+------------------
 ff_default | 
 ff_low     | {fillfactor=100}
(2 rows)
```

淑芬說：「ff_low 的 reloptions 變成 {fillfactor=100}，設定已經改了。」

阿哲說：「看大小有沒有跟著改。」

```
SELECT relname, pg_relation_size(oid) AS bytes, pg_size_pretty(pg_relation_size(oid)) AS size, pg_relation_size(oid) / 8192 AS pages FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   | bytes  |  size  | pages 
------------+--------+--------+-------
 ff_default | 212992 | 208 kB |    26
 ff_low     | 212992 | 208 kB |    26
(2 rows)
```

老周說：「ff_low 仍是 208 kB，26 頁。ALTER TABLE 只改設定，已經寫好的資料頁不會馬上重新排列。」

阿哲說：「再做一次一般的 VACUUM。」

```
VACUUM ff_low;
```

```
VACUUM
```

淑芬說：「回覆 VACUUM。」

```
SELECT relname, pg_size_pretty(pg_relation_size(oid)) AS size, pg_relation_size(oid) / 8192 AS pages FROM pg_class WHERE relname = 'ff_low';
```

```
 relname |  size  | pages 
---------+--------+-------
 ff_low  | 208 kB |    26
(1 row)
```

老周說：「ff_low 仍是 208 kB，26 頁。一般的 VACUUM 也不會照新的 fillfactor 重新排。」

阿哲說：「改用 VACUUM FULL。VACUUM FULL 會把資料表重寫一份。」

```
VACUUM FULL ff_low;
```

```
VACUUM
```

淑芬說：「回覆是 VACUUM。」

阿哲說：「再看兩張資料表的設定和大小。」

```
SELECT relname, reloptions, pg_size_pretty(pg_relation_size(oid)) AS size, pg_relation_size(oid) / 8192 AS pages FROM pg_class WHERE relname IN ('ff_default', 'ff_low') ORDER BY relname;
```

```
  relname   |    reloptions    |  size  | pages 
------------+------------------+--------+-------
 ff_default |                  | 208 kB |    26
 ff_low     | {fillfactor=100} | 104 kB |    13
(2 rows)
```

老周說：「ff_low 的 reloptions 是 {fillfactor=100}，大小變成 104 kB，13 頁。ff_default 仍是 208 kB，26 頁。」

阿哲說：「VACUUM FULL 重寫 ff_low 時，照新的 fillfactor 100 把資料排緊，所以從 26 頁變回 13 頁。改了 fillfactor 之後，要等 VACUUM FULL 或 CLUSTER 這種重寫，已經存在的資料頁才會照新的設定排列。接著試一個超出範圍的 fillfactor，先試 5。」

```
CREATE TABLE ff_bad (id integer) WITH (fillfactor = 5);
```

```
ERROR:  value 5 out of bounds for option "fillfactor"
DETAIL:  Valid values are between "10" and "100".
```

淑芬說：「出現 ERROR: value 5 out of bounds for option "fillfactor"，下一行 DETAIL: Valid values are between "10" and "100"。fillfactor 最小是 10，5 不行，ff_bad 沒有建立。」

阿哲說：「再試 101。」

```
CREATE TABLE ff_bad (id integer) WITH (fillfactor = 101);
```

```
ERROR:  value 101 out of bounds for option "fillfactor"
DETAIL:  Valid values are between "10" and "100".
```

老周說：「出現 ERROR: value 101 out of bounds for option "fillfactor"，DETAIL 一樣是 Valid values are between "10" and "100"。最大是 100，101 也不行。」

阿哲說：「示範結束，刪除 ff_default。」

```
DROP TABLE ff_default;
```

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

阿哲說：「再刪除 ff_low。」

```
DROP TABLE ff_low;
```

```
DROP TABLE
```

老周說：「回覆 DROP TABLE。」

阿哲說：「最後確認資料庫沒有改變。」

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

阿哲說：「離開 psql，回到 shell。」

老周說：「今天用 fillfactor 保留資料頁的空間。ff_default 用預設值，ff_low 設成 50，描述資料表的指令看到 Options: fillfactor=50，pg_class 的 reloptions 看到 {fillfactor=50}。各放進 2000 筆之後，ff_default 是 104 kB、13 頁，ff_low 是 208 kB、26 頁。兩張都更新 2000 筆之後，ff_default 的 HOT 更新是 0 筆，大小變成 208 kB、26 頁，ff_low 的 HOT 更新是 2000 筆，大小仍是 208 kB、26 頁。一般的 VACUUM 之後，兩張都還是 208 kB。用 ALTER TABLE 把 ff_low 改成 fillfactor 100，設定改了，大小仍是 208 kB，再做一般的 VACUUM 也一樣。VACUUM FULL 重寫之後，ff_low 變成 104 kB、13 頁。fillfactor 設成 5 和 101，都出現超出範圍的錯誤，可用的值在 10 到 100 之間。最後刪除兩張示範資料表，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零九篇終端機畫面：用 fillfactor 保留資料頁的空間](/images/posts/pg-93-fillfactor/terminal.png)
