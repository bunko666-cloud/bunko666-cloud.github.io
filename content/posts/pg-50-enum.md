---
title: "用 enum 限定欄位只能是列出的值"
date: 2026-12-29T01:07:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "enum", "自訂型別"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 domain 自訂欄位型別，這一篇用 enum 限定欄位只能是列出的值。阿哲在交易裡建立 purchase_status，列出待確認、已入庫、已退回三個值，用 dT 列出這個型別。接著建立 purchase_enum，status 用 purchase_status，從 purchase 複製五筆並先都寫成已入庫，再把攪拌棒和茶包改成待確認，把糖包改成已退回。依 status 排序時，順序照宣告的順序，待確認、已入庫、已退回，分組計數也是這個順序。然後先設 SAVEPOINT，試著新增狀態是已取消的奶精，被擋下並出現 invalid input value for enum purchase_status，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。用 enum_range、pg_enum 和 dT 加上加號看列出的值與順序，並看 purchase_enum 的結構。最後 ROLLBACK，型別和新資料表都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 domain 自訂欄位型別](/posts/pg-49-domain/)

# 用 enum 限定欄位只能是列出的值

淑芬說：「進貨單的狀態，我們只用三種：待確認、已入庫、已退回。如果有人打成已取消，或是寫成別的字，資料庫最好能直接擋下來。」

阿哲說：「可以用 enum 限定欄位只能是列出的值。enum 是列舉型別，建立的時候把允許的值一個一個列出來，之後欄位用了這個型別，就只能放入列出來的值。」

老周說：「上一篇的 domain 是在既有的型別上加檢查條件。enum 不一樣，它本身就是一個新的型別，值只有宣告時列出的那幾個。」

阿哲說：「還有一個特點，enum 的值有順序，順序就是宣告時列出的順序。排序的時候會照這個順序，不是照文字的順序。」

淑芬說：「今天在交易裡建立一個 enum，再建立一張使用它的新資料表，不動 purchase 和 vendor，最後再退回。」

阿哲說：「好。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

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

阿哲說：「先看一次 purchase，確認現在的資料。」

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

淑芬說：「五筆，咖啡豆、攪拌棒、糖包、紙杯、茶包。」

阿哲說：「再看一次 purchase 的結構。」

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

老周說：「item、qty、supplier 三欄，沒有狀態這一欄。今天的狀態放在新的資料表裡。」

阿哲說：「對。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「建立 enum，名字叫 purchase_status，用 CREATE TYPE 加上 AS ENUM，括號裡依序列出待確認、已入庫、已退回。」

```
CREATE TYPE purchase_status AS ENUM ('待確認', '已入庫', '已退回');
```

```
CREATE TYPE
```

老周說：「回應是 CREATE TYPE，這個型別建立好了。」

淑芬說：「用反斜線 dT 列出資料型別。」

```
\dT
```

```
           List of data types
 Schema |      Name       | Description 
--------+-----------------+-------------
 public | purchase_status | 
(1 row)
```

老周說：「列出一列，public 裡有 purchase_status。」

阿哲說：「建立 purchase_enum。item、qty、supplier 和 purchase 一樣，再加上 status，型別用 purchase_status。」

```
CREATE TABLE purchase_enum (item text, qty integer, supplier text, status purchase_status);
```

```
CREATE TABLE
```

阿哲說：「從 purchase 依 item 順序，把五筆複製到 purchase_enum，status 先都寫成已入庫。」

```
INSERT INTO purchase_enum (item, qty, supplier, status) SELECT item, qty, supplier, '已入庫' FROM purchase ORDER BY item;
```

```
INSERT 0 5
```

淑芬說：「INSERT 0 5，寫入五筆。」

阿哲說：「把攪拌棒和茶包的狀態改成待確認。」

```
UPDATE purchase_enum SET status = '待確認' WHERE item IN ('攪拌棒', '茶包');
```

```
UPDATE 2
```

老周說：「UPDATE 2，改了兩筆。」

淑芬說：「再把糖包的狀態改成已退回。」

```
UPDATE purchase_enum SET status = '已退回' WHERE item = '糖包';
```

```
UPDATE 1
```

阿哲說：「UPDATE 1，改了一筆。查一下這五筆。」

```
SELECT item, qty, supplier, status FROM purchase_enum ORDER BY item;
```

```
  item  | qty | supplier | status 
--------+-----+----------+--------
 咖啡豆 |  12 | 山嵐茶行 | 已入庫
 攪拌棒 |  80 | 青山紙品 | 待確認
 糖包   |  30 | 青山紙品 | 已退回
 紙杯   |  40 | 青山紙品 | 已入庫
 茶包   |  28 | 山嵐茶行 | 待確認
(5 rows)
```

淑芬說：「咖啡豆已入庫、攪拌棒待確認、糖包已退回、紙杯已入庫、茶包待確認。三種狀態都有了。」

老周說：「依 status 排序看看，enum 的順序會怎麼排。」

```
SELECT item, supplier, status FROM purchase_enum ORDER BY status, item;
```

```
  item  | supplier | status 
--------+----------+--------
 攪拌棒 | 青山紙品 | 待確認
 茶包   | 山嵐茶行 | 待確認
 咖啡豆 | 山嵐茶行 | 已入庫
 紙杯   | 青山紙品 | 已入庫
 糖包   | 青山紙品 | 已退回
(5 rows)
```

阿哲說：「先是待確認的攪拌棒和茶包，再來是已入庫的咖啡豆和紙杯，最後是已退回的糖包。這就是宣告時列出的順序，待確認、已入庫、已退回。同一個狀態裡，再依 item 排序。」

淑芬說：「如果 status 是 text，排序會照文字的順序，不一定是我們想要的流程順序。」

老周說：「對。用 enum，流程的先後可以寫在型別的宣告裡。」

阿哲說：「再依 status 分組計數，也依 status 排序。」

```
SELECT status, count(*) AS cnt FROM purchase_enum GROUP BY status ORDER BY status;
```

```
 status | cnt 
--------+-----
 待確認 |   2
 已入庫 |   2
 已退回 |   1
(3 rows)
```

淑芬說：「待確認 2 筆、已入庫 2 筆、已退回 1 筆，順序一樣是待確認、已入庫、已退回。」

阿哲說：「接下來試著放入沒有列出來的值。出錯之後交易會進入中止狀態，所以先設一個 SAVEPOINT，名字叫 before_bad_status。」

```
SAVEPOINT before_bad_status;
```

```
SAVEPOINT
```

阿哲說：「新增一筆奶精，數量 10，供應商青山紙品，狀態寫成已取消。」

```
INSERT INTO purchase_enum (item, qty, supplier, status) VALUES ('奶精', 10, '青山紙品', '已取消');
```

```
ERROR:  invalid input value for enum purchase_status: "已取消"
LINE 1: ...supplier, status) VALUES ('奶精', 10, '青山紙品', '已取消');
                                                             ^
```

老周說：「出現錯誤，invalid input value for enum purchase_status: 已取消。已取消不在列出的三個值裡，所以被擋下。」

淑芬說：「提示變成 island_light=!>，表示交易已經中止。回到剛才的 SAVEPOINT。」

```
ROLLBACK TO SAVEPOINT before_bad_status;
```

```
ROLLBACK
```

阿哲說：「提示回到 island_light=*>，交易可以繼續。再查一次 purchase_enum。」

```
SELECT item, qty, supplier, status FROM purchase_enum ORDER BY item;
```

```
  item  | qty | supplier | status 
--------+-----+----------+--------
 咖啡豆 |  12 | 山嵐茶行 | 已入庫
 攪拌棒 |  80 | 青山紙品 | 待確認
 糖包   |  30 | 青山紙品 | 已退回
 紙杯   |  40 | 青山紙品 | 已入庫
 茶包   |  28 | 山嵐茶行 | 待確認
(5 rows)
```

老周說：「還是原來的五筆，沒有多出奶精。」

淑芬說：「用 enum_range 看看這個 enum 列出了哪些值。」

```
SELECT enum_range(NULL::purchase_status);
```

```
       enum_range       
------------------------
 {待確認,已入庫,已退回}
(1 row)
```

老周說：「結果是一個陣列，待確認、已入庫、已退回，照宣告的順序排。NULL 加上兩個冒號和型別名字，是告訴資料庫要看哪一個 enum。」

阿哲說：「也可以查系統目錄 pg_enum。enumlabel 是列出的值，enumsortorder 是它的順序。」

```
SELECT enumlabel, enumsortorder FROM pg_enum WHERE enumtypid = 'purchase_status'::regtype ORDER BY enumsortorder;
```

```
 enumlabel | enumsortorder 
-----------+---------------
 待確認    |             1
 已入庫    |             2
 已退回    |             3
(3 rows)
```

淑芬說：「待確認是 1，已入庫是 2，已退回是 3，和宣告的順序一致。」

老周說：「用反斜線 dT 加上加號，看看比較詳細的型別清單。」

```
\dT+
```

```
                                           List of data types
 Schema |      Name       |  Internal name  | Size | Elements | Owner | Access privileges | Description 
--------+-----------------+-----------------+------+----------+-------+-------------------+-------------
 public | purchase_status | purchase_status | 4    | 待確認  +| box   |                   | 
        |                 |                 |      | 已入庫  +|       |                   | 
        |                 |                 |      | 已退回   |       |                   | 
(1 row)
```

阿哲說：「多了 Internal name、Size、Elements、Owner 等欄。Elements 欄把三個值分成三行列出，每一行後面的加號表示這個值還沒列完，接到下一行。」

淑芬說：「在反斜線 dT 後面加上名字，可以只看一個型別。這裡看 purchase_status。」

```
\dT+ purchase_status
```

```
                                           List of data types
 Schema |      Name       |  Internal name  | Size | Elements | Owner | Access privileges | Description 
--------+-----------------+-----------------+------+----------+-------+-------------------+-------------
 public | purchase_status | purchase_status | 4    | 待確認  +| box   |                   | 
        |                 |                 |      | 已入庫  +|       |                   | 
        |                 |                 |      | 已退回   |       |                   | 
(1 row)
```

老周說：「只列出 purchase_status 一列，Elements 一樣是待確認、已入庫、已退回，Size 是 4。」

阿哲說：「再看 purchase_enum 的結構，確認 status 用的是哪一個型別。」

```
\d purchase_enum
```

```
                Table "public.purchase_enum"
  Column  |      Type       | Collation | Nullable | Default 
----------+-----------------+-----------+----------+---------
 item     | text            |           |          | 
 qty      | integer         |           |          | 
 supplier | text            |           |          | 
 status   | purchase_status |           |          | 
```

淑芬說：「status 的 Type 欄是 purchase_status，資料表的定義裡直接寫著 enum 的名字。」

阿哲說：「看完了，退回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，已經不在交易裡。」

老周說：「看看型別還在不在。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「列出 0 列，purchase_status 跟著交易退回了。」

淑芬說：「再從 pg_type 查一次 purchase_status。」

```
SELECT typname FROM pg_type WHERE typname = 'purchase_status';
```

```
 typname 
---------
(0 rows)
```

老周說：「也是 0 列，型別確實不在了。」

阿哲說：「再看資料表。」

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

老周說：「只有 purchase 和 vendor，purchase_enum 也退回了。」

阿哲說：「確認 purchase 的資料。」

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

淑芬說：「還是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

老周說：「再確認 vendor。」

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

淑芬說：「還是三家，山嵐茶行在台中、港口杯行在基隆、青山紙品在台北。」

阿哲說：「看一次 purchase 的結構。」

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

老周說：「結構和開始時一樣，兩個索引和指向 vendor 的外鍵都還在。」

淑芬說：「看看索引。」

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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

阿哲說：「看看檢視。」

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

老周說：「檢視是 purchase_with_city 和 vendor_purchase_count。」

阿哲說：「看看實體化檢視。」

```
\dm
```

```
Did not find any materialized views.
```

淑芬說：「看看序號。」

```
\ds
```

```
Did not find any sequences.
```

老周說：「看看函式。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

淑芬說：「看看觸發器。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

老周說：「看看 domain。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

阿哲說：「最後看看 schema。」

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

老周說：「沒有實體化檢視，沒有序號，沒有自己建立的函式，沒有觸發器，也沒有 domain，schema 只有 public。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 enum 可以把允許的值列出來，做成一個型別。purchase_status 列出待確認、已入庫、已退回，欄位用了這個型別之後，只能放入這三個值，放入已取消會被擋下，錯誤訊息會寫出是哪一個 enum 和哪一個值。enum 的值照宣告的順序排列，所以依狀態排序或分組時，會照待確認、已入庫、已退回的順序。用 enum_range、pg_enum 或反斜線 dT 加上加號，都可以看到列出的值和順序。」

下面是實際在終端機跑過的畫面。

![第六十六篇終端機畫面：用 enum 限定欄位只能是列出的值](/images/posts/pg-50-enum/terminal.png)
