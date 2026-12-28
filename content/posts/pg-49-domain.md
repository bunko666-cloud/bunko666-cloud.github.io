---
title: "用 domain 自訂欄位型別"
date: 2026-12-29T01:03:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "domain", "自訂型別"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 identity 欄位自動編號，這一篇用 domain 自訂欄位型別。阿哲在交易裡建立 positive_qty，以 integer 為基礎，要求 VALUE 大於 0，再建立 supplier_name，以 text 為基礎，要求不是空字串，用 dD 列出兩個 domain。接著建立 purchase_domain，qty 用 positive_qty，supplier 用 supplier_name，從 purchase 複製五筆並查出來。然後分別先設 SAVEPOINT，試著新增數量 0 的奶精、把咖啡豆的數量改成 -5、新增供應商是空字串的杯蓋，三次都被 domain 的檢查擋下，提示變成 island_light=!>，每次都用 ROLLBACK TO SAVEPOINT 回到交易裡，再查一次仍是原來的五筆。用 dD 加上加號看詳細清單，也只看 positive_qty，並看 purchase_domain 的結構，qty 和 supplier 的型別就是 domain 的名字。最後 ROLLBACK，domain 和新資料表都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 identity 欄位自動編號](/posts/pg-48-identity/)

# 用 domain 自訂欄位型別

淑芬說：「採購的數量，不應該是 0，也不應該是負數。供應商名稱也不應該是空白。現在 purchase 的 qty 是 integer，supplier 是 text，資料庫不會幫我們擋這些值。」

阿哲說：「可以用 domain 自訂欄位型別。domain 是在既有的型別上，加上自己的檢查條件，做成一個新的型別。之後建立資料表時，欄位可以直接用這個型別，檢查條件就跟著欄位走。」

老周說：「如果同一個規則要用在好幾張表，每一張都寫一次 CHECK，以後要改規則就得一張一張改。做成 domain，規則只寫在一個地方。」

阿哲說：「今天在交易裡建立兩個 domain，再建立一張使用它們的新資料表，不動 purchase 和 vendor，最後再退回。先看一下目前所在的目錄，再進入 island_light。」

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

老周說：「qty 是 integer，supplier 是 text，這兩欄本身沒有檢查條件。」

阿哲說：「對。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「先建立第一個 domain，名字叫 positive_qty，以 integer 為基礎，加上 CHECK (VALUE > 0)。VALUE 代表要放進這個型別的值，條件要求它大於 0。」

```
CREATE DOMAIN positive_qty AS integer CHECK (VALUE > 0);
```

```
CREATE DOMAIN
```

老周說：「回應是 CREATE DOMAIN，這個型別建立好了。」

阿哲說：「再建第二個 domain，名字叫 supplier_name，以 text 為基礎，加上 CHECK (VALUE <> '')，條件要求它不等於空字串。」

```
CREATE DOMAIN supplier_name AS text CHECK (VALUE <> '');
```

```
CREATE DOMAIN
```

淑芬說：「用反斜線 dD 列出 domain。」

```
\dD
```

```
                                        List of domains
 Schema |     Name      |  Type   | Collation | Nullable | Default |           Check           
--------+---------------+---------+-----------+----------+---------+---------------------------
 public | positive_qty  | integer |           |          |         | CHECK (VALUE > 0)
 public | supplier_name | text    |           |          |         | CHECK (VALUE <> ''::text)
(2 rows)
```

老周說：「兩個 domain 都在 public。positive_qty 的型別是 integer，Check 欄是 CHECK (VALUE > 0)。supplier_name 的型別是 text，Check 欄是 CHECK (VALUE <> ''::text)，空字串後面多了 ::text，這是資料庫把型別標出來。」

阿哲說：「建立 purchase_domain。item 還是 text，qty 改用 positive_qty，supplier 改用 supplier_name。」

```
CREATE TABLE purchase_domain (item text, qty positive_qty, supplier supplier_name);
```

```
CREATE TABLE
```

阿哲說：「從 purchase 依 item 順序，把五筆複製到 purchase_domain。」

```
INSERT INTO purchase_domain (item, qty, supplier) SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
INSERT 0 5
```

淑芬說：「INSERT 0 5，寫入五筆。」

老周說：「查一下這五筆。」

```
SELECT item, qty, supplier FROM purchase_domain ORDER BY item;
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

淑芬說：「五筆都在，數量都大於 0，供應商也都有名字，所以都通過了 domain 的檢查。」

阿哲說：「接下來試著放入不符合條件的值。出錯之後交易會進入中止狀態，所以先設一個 SAVEPOINT，名字叫 before_zero_qty。」

```
SAVEPOINT before_zero_qty;
```

```
SAVEPOINT
```

阿哲說：「新增一筆奶精，數量寫 0。」

```
INSERT INTO purchase_domain (item, qty, supplier) VALUES ('奶精', 0, '青山紙品');
```

```
ERROR:  value for domain positive_qty violates check constraint "positive_qty_check"
```

老周說：「出現錯誤，value for domain positive_qty violates check constraint positive_qty_check。0 沒有大於 0，所以被 positive_qty 的檢查擋下。」

淑芬說：「提示變成 island_light=!>，表示交易已經中止。回到剛才的 SAVEPOINT。」

```
ROLLBACK TO SAVEPOINT before_zero_qty;
```

```
ROLLBACK
```

阿哲說：「提示回到 island_light=*>，交易可以繼續。」

老周說：「新增會被擋，修改會不會也被擋。再設一個 SAVEPOINT，名字叫 before_negative_qty。」

```
SAVEPOINT before_negative_qty;
```

```
SAVEPOINT
```

老周說：「把咖啡豆的數量改成 -5。」

```
UPDATE purchase_domain SET qty = -5 WHERE item = '咖啡豆';
```

```
ERROR:  value for domain positive_qty violates check constraint "positive_qty_check"
```

阿哲說：「同樣的錯誤，value for domain positive_qty violates check constraint positive_qty_check。修改也要通過 domain 的檢查，-5 不通過。」

淑芬說：「提示又變成 island_light=!>。回到這個 SAVEPOINT。」

```
ROLLBACK TO SAVEPOINT before_negative_qty;
```

```
ROLLBACK
```

阿哲說：「再試第二個 domain。設一個 SAVEPOINT，名字叫 before_empty_supplier。」

```
SAVEPOINT before_empty_supplier;
```

```
SAVEPOINT
```

阿哲說：「新增一筆杯蓋，數量 20，供應商寫成空字串。」

```
INSERT INTO purchase_domain (item, qty, supplier) VALUES ('杯蓋', 20, '');
```

```
ERROR:  value for domain supplier_name violates check constraint "supplier_name_check"
```

老周說：「這次的錯誤是 value for domain supplier_name violates check constraint supplier_name_check。空字串被 supplier_name 的檢查擋下。」

淑芬說：「提示變成 island_light=!>。回到這個 SAVEPOINT。」

```
ROLLBACK TO SAVEPOINT before_empty_supplier;
```

```
ROLLBACK
```

阿哲說：「三次不符合條件的寫入都退回了，再查一次 purchase_domain。」

```
SELECT item, qty, supplier FROM purchase_domain ORDER BY item;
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

老周說：「還是原來的五筆，咖啡豆的數量仍是 12，沒有被改成 -5，也沒有多出奶精或杯蓋。」

淑芬說：「用反斜線 dD 加上加號，看看比較詳細的 domain 清單。」

```
\dD+
```

```
                                                         List of domains
 Schema |     Name      |  Type   | Collation | Nullable | Default |           Check           | Access privileges | Description 
--------+---------------+---------+-----------+----------+---------+---------------------------+-------------------+-------------
 public | positive_qty  | integer |           |          |         | CHECK (VALUE > 0)         |                   | 
 public | supplier_name | text    |           |          |         | CHECK (VALUE <> ''::text) |                   | 
(2 rows)
```

老周說：「比剛才多了 Access privileges 和 Description 兩欄，兩個 domain 的檢查條件都還在。」

阿哲說：「在反斜線 dD 後面加上名字，可以只看一個 domain。這裡看 positive_qty。」

```
\dD+ positive_qty
```

```
                                                    List of domains
 Schema |     Name     |  Type   | Collation | Nullable | Default |       Check       | Access privileges | Description 
--------+--------------+---------+-----------+----------+---------+-------------------+-------------------+-------------
 public | positive_qty | integer |           |          |         | CHECK (VALUE > 0) |                   | 
(1 row)
```

淑芬說：「只列出 positive_qty 一列，型別是 integer，Check 欄是 CHECK (VALUE > 0)。」

阿哲說：「再看 purchase_domain 的結構，確認欄位用的是哪一個型別。」

```
\d purchase_domain
```

```
              Table "public.purchase_domain"
  Column  |     Type      | Collation | Nullable | Default 
----------+---------------+-----------+----------+---------
 item     | text          |           |          | 
 qty      | positive_qty  |           |          | 
 supplier | supplier_name |           |          | 
```

老周說：「qty 的 Type 欄是 positive_qty，supplier 的 Type 欄是 supplier_name，item 仍是 text。資料表的定義裡直接寫著 domain 的名字。」

阿哲說：「看完了，退回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，已經不在交易裡。」

老周說：「看看 domain 還在不在。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

阿哲說：「列出 0 列，兩個 domain 都跟著交易退回了。」

淑芬說：「再看資料表。」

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

老周說：「只有 purchase 和 vendor，purchase_domain 也退回了。」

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

老周說：「欄位還是 item、qty、supplier，qty 仍是 integer，supplier 仍是 text。」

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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx、vendor_pkey，和原來一樣。」

淑芬說：「看看檢視。」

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

老周說：「沒有實體化檢視，沒有序號，沒有自己建立的函式，也沒有觸發器，schema 只有 public。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 domain 可以在既有的型別上加上檢查條件，做成自己的欄位型別。positive_qty 要求數量大於 0，supplier_name 要求名稱不是空字串。欄位用了 domain 之後，新增和修改都要通過檢查，不符合的值會被擋下，錯誤訊息會寫出是哪一個 domain 的哪一個檢查條件。規則寫在 domain 裡，之後其他資料表也可以用同一個 domain。用反斜線 dD 或反斜線 dD 加上加號可以列出 domain，資料表的結構裡則會顯示欄位使用的 domain 名字。」

下面是實際在終端機跑過的畫面。

![第六十五篇終端機畫面：用 domain 自訂欄位型別](/images/posts/pg-49-domain/terminal.png)

