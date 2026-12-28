---
title: "用 pg_stat_user_indexes 找出沒有用到的索引"
date: 2026-12-29T06:28:20+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "索引", "pg_stat_user_indexes"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 NULLS FIRST 和 NULLS LAST 決定空值排在哪裡，這一篇用 pg_stat_user_indexes 和 pg_stat_user_tables 看索引有沒有被用到。建立一千筆的示範資料表 idx_usage_demo 和三個索引，查詢幾次後，品名索引掃描 2 次，主鍵索引 1 次，供應商索引 0 次。接上 pg_index 確認供應商索引不是主鍵或唯一索引，再刪除它。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 NULLS FIRST 和 NULLS LAST 決定空值排在哪裡](/posts/pg-113-nulls-order/)

# 用 pg_stat_user_indexes 找出沒有用到的索引

淑芬說：「資料表上的索引越來越多，我怎麼知道哪些索引真的有被用到。」

阿哲說：「可以看 pg_stat_user_indexes。它會記錄每個索引被掃描了幾次。pg_stat_user_tables 則記錄整張表的掃描次數。」

老周說：「如果某個索引一次都沒用到，就可以直接刪掉嗎。」

阿哲說：「還要先確認它是不是主鍵或唯一索引，也要看統計累積了多久。月底才跑的報表，可能平常都沒用到某個索引。今天用一張示範資料表，統計要等每一句寫入完成後才看得到，所以這次不包在同一個交易裡，最後刪除示範資料表。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
CREATE TABLE idx_usage_demo (id integer PRIMARY KEY, item text, supplier text, qty integer);
```

淑芬說：「建立示範資料表 idx_usage_demo，id 是主鍵，另外記品名、供應商和數量。」

```
CREATE TABLE
```

阿哲說：「回覆 CREATE TABLE。」

```
INSERT INTO idx_usage_demo
SELECT n, '品項' || n, CASE WHEN n % 2 = 0 THEN '山嵐茶行' ELSE '青山紙品' END, n % 100
FROM generate_series(1, 1000) AS n;
```

老周說：「用 generate_series 放入一千筆。編號是偶數時供應商是山嵐茶行，奇數時是青山紙品。」

```
INSERT 0 1000
```

淑芬說：「回覆 INSERT 0 1000，寫入了一千筆。」

```
CREATE INDEX idx_usage_demo_item_idx ON idx_usage_demo (item);
```

阿哲說：「替 item 建一個索引。」

```
CREATE INDEX
```

```
CREATE INDEX idx_usage_demo_supplier_idx ON idx_usage_demo (supplier);
```

老周說：「再替 supplier 建一個索引。」

```
CREATE INDEX
```

```
ANALYZE idx_usage_demo;
```

淑芬說：「用 ANALYZE 更新這張示範資料表的統計資料。」

```
ANALYZE
```

```
SELECT indexrelname, idx_scan, idx_tup_read
FROM pg_stat_user_indexes WHERE relname = 'idx_usage_demo' ORDER BY indexrelname;
```

阿哲說：「從 pg_stat_user_indexes 看這張表的索引。」

```
        indexrelname         | idx_scan | idx_tup_read 
-----------------------------+----------+--------------
 idx_usage_demo_item_idx     |        0 |            0
 idx_usage_demo_pkey         |        0 |            0
 idx_usage_demo_supplier_idx |        0 |            0
(3 rows)
```

老周說：「有三個索引，品名索引、主鍵索引和供應商索引。idx_scan 和 idx_tup_read 都是 0。idx_scan 是索引掃描的次數，idx_tup_read 是從索引讀取的筆數。」

```
SELECT id, item FROM idx_usage_demo WHERE item = '品項500';
```

淑芬說：「查品項500。」

```
 id  |  item   
-----+---------
 500 | 品項500
(1 row)
```

阿哲說：「找到 id 500，品項500。」

```
SELECT id, item FROM idx_usage_demo WHERE item = '品項600';
```

老周說：「再查品項600。」

```
 id  |  item   
-----+---------
 600 | 品項600
(1 row)
```

淑芬說：「找到 id 600，品項600。」

```
SELECT id, item FROM idx_usage_demo WHERE id = 20;
```

阿哲說：「用主鍵查 id 20。」

```
 id |  item  
----+--------
 20 | 品項20
(1 row)
```

老周說：「找到品項20。」

```
SELECT count(*) FROM idx_usage_demo WHERE supplier = '山嵐茶行';
```

淑芬說：「數一下山嵐茶行有幾筆。」

```
 count 
-------
   500
(1 row)
```

阿哲說：「山嵐茶行有 500 筆。」

```
SELECT pg_stat_force_next_flush();
```

老周說：「統計資料不一定馬上更新。用 pg_stat_force_next_flush，讓這個連線把還沒寫出的統計資料寫出去。」

```
 pg_stat_force_next_flush 
--------------------------
 
(1 row)
```

```
SELECT indexrelname, idx_scan, idx_tup_read
FROM pg_stat_user_indexes WHERE relname = 'idx_usage_demo' ORDER BY indexrelname;
```

淑芬說：「再看一次索引的統計。」

```
        indexrelname         | idx_scan | idx_tup_read 
-----------------------------+----------+--------------
 idx_usage_demo_item_idx     |        2 |            2
 idx_usage_demo_pkey         |        1 |            1
 idx_usage_demo_supplier_idx |        0 |            0
(3 rows)
```

阿哲說：「品名索引的 idx_scan 是 2，主鍵索引是 1，供應商索引仍是 0。品名查了兩次，主鍵查了一次，和這裡的數字一樣。」

```
SELECT relname, seq_scan, idx_scan, n_live_tup
FROM pg_stat_user_tables WHERE relname = 'idx_usage_demo';
```

老周說：「再從 pg_stat_user_tables 看整張表。」

```
    relname     | seq_scan | idx_scan | n_live_tup 
----------------+----------+----------+------------
 idx_usage_demo |        4 |        3 |       1000
(1 row)
```

淑芬說：「seq_scan 是 4，idx_scan 是 3，n_live_tup 是 1000。seq_scan 是循序掃描的次數，idx_scan 是這張表所有索引掃描次數的合計，2 加 1 就是 3。」

```
SELECT s.indexrelname, s.idx_scan, i.indisprimary, i.indisunique
FROM pg_stat_user_indexes s JOIN pg_index i ON i.indexrelid = s.indexrelid
WHERE s.relname = 'idx_usage_demo' AND s.idx_scan = 0
ORDER BY s.indexrelname;
```

阿哲說：「找出 idx_scan 是 0 的索引，並接上 pg_index，看它是不是主鍵或唯一索引。」

```
        indexrelname         | idx_scan | indisprimary | indisunique 
-----------------------------+----------+--------------+-------------
 idx_usage_demo_supplier_idx |        0 | f            | f
(1 row)
```

老周說：「只有供應商索引。indisprimary 和 indisunique 都是 f，表示它不是主鍵，也不是唯一索引。主鍵和唯一索引即使很少被掃描，也負責避免重複，不能只因為次數是 0 就刪掉。」

```
DROP INDEX idx_usage_demo_supplier_idx;
```

淑芬說：「刪除這張示範表的供應商索引。」

```
DROP INDEX
```

阿哲說：「回覆 DROP INDEX。」

```
SELECT indexrelname FROM pg_stat_user_indexes
WHERE relname = 'idx_usage_demo' ORDER BY indexrelname;
```

老周說：「看看還剩哪些索引。」

```
      indexrelname       
-------------------------
 idx_usage_demo_item_idx
 idx_usage_demo_pkey
(2 rows)
```

淑芬說：「剩下品名索引和主鍵索引。」

```
SELECT count(*) FROM idx_usage_demo WHERE supplier = '山嵐茶行';
```

阿哲說：「再數一次山嵐茶行。」

```
 count 
-------
   500
(1 row)
```

老周說：「還是 500 筆。刪除索引不會刪除資料。」

```
DROP TABLE idx_usage_demo;
```

淑芬說：「示範到這裡，刪除示範資料表。」

```
DROP TABLE
```

阿哲說：「回覆 DROP TABLE。」

```
SELECT to_regclass('public.idx_usage_demo') IS NULL AS demo_removed;
```

老周說：「確認一下示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「demo_removed 是 t，示範資料表已經不在了。」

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

阿哲說：「pg_stat_user_indexes 記錄每個索引的掃描次數。這次品名索引是 2，主鍵索引是 1，供應商索引是 0。」

老周說：「找出 idx_scan 是 0 的索引後，可以接上 pg_index，確認它不是主鍵或唯一索引。刪除示範的供應商索引後，山嵐茶行仍是 500 筆。」

淑芬說：「以後要整理索引，我會先看一段時間的統計，再確認索引有沒有負責避免重複。今天的示範資料表已經刪除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十篇終端機畫面：用 pg_stat_user_indexes 找出沒有用到的索引](/images/posts/pg-114-index-usage/terminal.png)
