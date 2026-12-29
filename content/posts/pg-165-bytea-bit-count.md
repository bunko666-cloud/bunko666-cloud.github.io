---
title: "用 bit_count、get_byte 和 set_byte 管理送貨日標記"
date: 2026-12-29T08:56:45+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "二進位資料", "bytea", "bit_count"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 xmlelement 和 xmlagg 把訂單資料組成 XML，這一篇用兩個位元組記錄兩週的送貨日，透過 bit_count 計算送貨天數，並用 get_byte 和 set_byte 讀取及修改單一位元組。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 xmlelement 和 xmlagg 把訂單資料組成 XML](/posts/pg-164-xmlelement-xmlagg/)

# 用 bit_count、get_byte 和 set_byte 管理送貨日標記

淑芬說：「供應商這週和下週的送貨日，可以用比較精簡的方式記錄嗎。」

阿哲說：「可以用 bytea 存放二進位資料，讓每一個位元代表一天。這裡用兩個位元組，分別記錄這週和下週。」

老周說：「我們用幾筆示範資料試試看。」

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
CREATE TABLE flag_demo (
 id integer PRIMARY KEY,
 supplier text,
 flags bytea
);
```

老周說：「建立送貨標記示範表，用 bytea 存放標記。」

```
CREATE TABLE
```

```
INSERT INTO flag_demo VALUES
 (1,'山嵐茶行',decode('0501','hex')),
 (2,'青山紙品',decode('1f00','hex')),
 (3,'港口杯行',decode('0000','hex')),
 (4,'新供應商',NULL);
```

淑芬說：「放入四家供應商的示範資料，用 decode 把十六進位文字轉成二進位資料。新供應商還沒有記錄。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT id, supplier,
 encode(flags,'hex') AS hex_flags,
 octet_length(flags) AS bytes,
 bit_count(flags) AS delivery_days
FROM flag_demo ORDER BY id;
```

老周說：「用 encode 把二進位資料顯示成十六進位，並計算長度以及值為 1 的位元數。」

```
 id | supplier | hex_flags | bytes | delivery_days 
----+----------+-----------+-------+---------------
  1 | 山嵐茶行 | 0501      |     2 |             3
  2 | 青山紙品 | 1f00      |     2 |             5
  3 | 港口杯行 | 0000      |     2 |             0
  4 | 新供應商 |           |       |              
(4 rows)
```

淑芬說：「山嵐茶行有三個送貨日，青山紙品有五個，港口杯行是零。新供應商沒有記錄，結果是空值。」

```
SELECT id, supplier,
 get_byte(flags,0) AS this_week,
 get_byte(flags,1) AS next_week
FROM flag_demo ORDER BY id;
```

阿哲說：「用 get_byte 分別讀取兩個位元組，第一個位元組的位置是 0。」

```
 id | supplier | this_week | next_week 
----+----------+-----------+-----------
  1 | 山嵐茶行 |         5 |         1
  2 | 青山紙品 |        31 |         0
  3 | 港口杯行 |         0 |         0
  4 | 新供應商 |           |          
(4 rows)
```

老周說：「山嵐茶行這週是 5，下週是 1。青山紙品這週是 31，十六進位的 1f 就是十進位的 31，下週是 0。」

```
SELECT id, supplier,
 encode(flags,'hex') AS before_change,
 encode(set_byte(flags,1,3),'hex') AS after_change,
 bit_count(set_byte(flags,1,3)) AS delivery_days
FROM flag_demo
WHERE id = 1;
```

淑芬說：「先預覽把山嵐茶行下週的值從 1 改成 3。原本的 1 是二進位 01，3 是二進位 11，所以會多一個送貨日。」

```
 id | supplier | before_change | after_change | delivery_days 
----+----------+---------------+--------------+---------------
  1 | 山嵐茶行 | 0501          | 0503         |             4
(1 row)
```

阿哲說：「資料會從 0501 變成 0503，送貨天數從三天變成四天，這週的第一個位元組沒有改變。」

```
UPDATE flag_demo
SET flags = set_byte(flags,1,3)
WHERE id = 1
RETURNING id, supplier, encode(flags,'hex') AS hex_flags,
 bit_count(flags) AS delivery_days;
```

老周說：「確認後，把這個變更寫入示範表。」

```
 id | supplier | hex_flags | delivery_days 
----+----------+-----------+---------------
  1 | 山嵐茶行 | 0503      |             4
(1 row)

UPDATE 1
```

淑芬說：「山嵐茶行已更新，目前共有四個送貨日。」

```
SELECT encode(decode('00','hex'),'hex') AS zero_byte,
 bit_count(decode('00','hex')) AS zero_bits,
 octet_length(decode('','hex')) AS empty_bytes,
 bit_count(decode('','hex')) AS empty_bits,
 bit_count(B'101010') AS bit_string;
```

阿哲說：「比較內容為零的位元組、完全沒有內容的二進位資料，以及位元字串。」

```
 zero_byte | zero_bits | empty_bytes | empty_bits | bit_string 
-----------+-----------+-------------+------------+------------
 00        |         0 |           0 |          0 |          3
(1 row)
```

老周說：「零位元組和空的二進位資料，bit_count 都是 0，但兩者的長度不同，後者的長度是 0。bit_count 也能用於位元字串，101010 裡有三個 1。」

```
SELECT count(flags) AS recorded,
 sum(bit_count(flags)) AS total_delivery_days
FROM flag_demo;
```

淑芬說：「統計已有記錄的供應商數量和全部送貨天數。」

```
 recorded | total_delivery_days 
----------+---------------------
        3 |                   9
(1 row)
```

阿哲說：「三家有記錄，合計九個送貨日。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.flag_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，示範資料表已經不在了。」

```
\dt
```

淑芬說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只有 purchase 和 vendor。」

```
\di
```

老周說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

阿哲說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

淑芬說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

老周說：「看一下進貨。」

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

阿哲說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「每一個設為 1 的位元代表一個送貨日，算出來就能快速知道排了幾天。」

阿哲說：「位元組的位置從 0 開始，修改前先確認位置，才不會改到另一週。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十一篇終端機畫面：用 bit_count、get_byte 和 set_byte 管理送貨日標記](/images/posts/pg-165-bytea-bit-count/terminal.png)
