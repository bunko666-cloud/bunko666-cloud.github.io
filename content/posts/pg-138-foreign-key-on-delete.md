---
title: "比較外鍵刪除時的 CASCADE、SET NULL 和 RESTRICT"
date: 2026-12-29T07:38:50+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "外鍵", "ON DELETE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用觸發器的轉移資料表記錄整句變更，這一篇比較刪除供應商時，外鍵設定 CASCADE、SET NULL 和 RESTRICT 分別如何處理聯絡人、訂單和合約。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用觸發器的轉移資料表記錄整句變更](/posts/pg-137-transition-tables/)

# 比較外鍵刪除時的 CASCADE、SET NULL 和 RESTRICT

淑芬說：「如果刪除一家停止合作的供應商，它的聯絡人、訂單和合約會怎麼樣。」

阿哲說：「要看外鍵的 ON DELETE 設定。CASCADE 會一起刪除，SET NULL 會把外鍵改成空值，RESTRICT 則會阻止刪除。」

老周說：「那我們建立三種資料來比較。」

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
CREATE TABLE fk_supplier_demo (id integer PRIMARY KEY, name text);
```

老周說：「建立供應商示範表。」

```
CREATE TABLE
```

```
CREATE TABLE fk_contact_demo (item text,
 supplier_id integer REFERENCES fk_supplier_demo(id) ON DELETE CASCADE);
```

淑芬說：「聯絡人表用 CASCADE，供應商刪除時，聯絡人也一起刪除。」

```
CREATE TABLE
```

```
CREATE TABLE fk_order_demo (item text,
 supplier_id integer REFERENCES fk_supplier_demo(id) ON DELETE SET NULL);
```

阿哲說：「訂單表用 SET NULL，刪除供應商後保留訂單。」

```
CREATE TABLE
```

```
CREATE TABLE fk_contract_demo (item text,
 supplier_id integer REFERENCES fk_supplier_demo(id) ON DELETE RESTRICT);
```

老周說：「合約表用 RESTRICT，還有合約時就不能刪除供應商。」

```
CREATE TABLE
```

```
INSERT INTO fk_supplier_demo VALUES (1,'山嵐茶行'),(2,'青山紙品');
```

淑芬說：「放入山嵐茶行和青山紙品。」

```
INSERT 0 2
```

```
INSERT INTO fk_contact_demo VALUES ('山嵐聯絡人',1),('青山聯絡人',2);
```

阿哲說：「放入兩位聯絡人。」

```
INSERT 0 2
```

```
INSERT INTO fk_order_demo VALUES ('咖啡豆',1),('紙杯',2);
```

老周說：「放入咖啡豆和紙杯兩筆訂單。」

```
INSERT 0 2
```

```
INSERT INTO fk_contract_demo VALUES ('青山年度合約',2);
```

淑芬說：「放入青山紙品的年度合約。」

```
INSERT 0 1
```

```
DELETE FROM fk_supplier_demo WHERE id = 1 RETURNING *;
```

阿哲說：「刪除沒有合約的山嵐茶行。」

```
 id |   name   
----+----------
  1 | 山嵐茶行
(1 row)

DELETE 1
```

老周說：「刪除成功，傳回山嵐茶行。」

```
SELECT * FROM fk_contact_demo ORDER BY item;
```

淑芬說：「看看聯絡人表。」

```
    item    | supplier_id 
------------+-------------
 青山聯絡人 |           2
(1 row)
```

阿哲說：「只剩青山聯絡人，山嵐聯絡人已經一起刪除了。」

```
SELECT * FROM fk_order_demo ORDER BY item;
```

老周說：「看看訂單表。」

```
  item  | supplier_id 
--------+-------------
 咖啡豆 |            
 紙杯   |           2
(2 rows)
```

淑芬說：「咖啡豆的訂單還在，但 supplier_id 變成空值。紙杯仍連到青山紙品。」

```
SAVEPOINT before_restrict;
```

阿哲說：「設一個儲存點。」

```
SAVEPOINT
```

```
DELETE FROM fk_supplier_demo WHERE id = 2;
```

老周說：「試著刪除青山紙品。」

```
ERROR:  update or delete on table "fk_supplier_demo" violates RESTRICT setting of foreign key constraint "fk_contract_demo_supplier_id_fkey" on table "fk_contract_demo"
DETAIL:  Key (id)=(2) is referenced from table "fk_contract_demo".
```

淑芬說：「出現錯誤，合約表的 RESTRICT 阻止了這次刪除。」

```
ROLLBACK TO SAVEPOINT before_restrict;
```

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK
```

```
SELECT * FROM fk_supplier_demo ORDER BY id;
```

老周說：「看看供應商表。」

```
 id |   name   
----+----------
  2 | 青山紙品
(1 row)
```

淑芬說：「青山紙品還在。」

```
DELETE FROM fk_contract_demo WHERE supplier_id = 2;
```

阿哲說：「先刪除青山紙品的示範合約。」

```
DELETE 1
```

老周說：「回覆 DELETE 1。」

```
DELETE FROM fk_supplier_demo WHERE id = 2 RETURNING *;
```

淑芬說：「再次刪除青山紙品。」

```
 id |   name   
----+----------
  2 | 青山紙品
(1 row)

DELETE 1
```

阿哲說：「這次刪除成功。」

```
SELECT
 (SELECT count(*) FROM fk_supplier_demo) AS suppliers,
 (SELECT count(*) FROM fk_contact_demo) AS contacts,
 (SELECT count(*) FROM fk_order_demo) AS orders,
 (SELECT count(*) FROM fk_order_demo WHERE supplier_id IS NULL) AS orders_without_supplier;
```

老周說：「統計剩下的資料。」

```
 suppliers | contacts | orders | orders_without_supplier 
-----------+----------+--------+-------------------------
         0 |        0 |      2 |                       2
(1 row)
```

淑芬說：「供應商和聯絡人都是 0 筆，訂單剩兩筆，而且兩筆的供應商都是空值。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT count(*) AS remaining FROM pg_class
WHERE relnamespace = 'public'::regnamespace
 AND relname LIKE 'fk_%_demo%';
```

淑芬說：「確認四張示範資料表。」

```
 remaining 
-----------
         0
(1 row)
```

阿哲說：「remaining 是 0，示範資料表都已經不在了。」

```
\dt
```

老周說：「看看現在有哪些資料表。」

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

阿哲說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

老周說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

淑芬說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

阿哲說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

老周說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

阿哲說：「看一下進貨。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

淑芬說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

阿哲說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

老周說：「需要保留的訂單可以用 SET NULL，不希望在仍有關聯資料時刪除，可以用 RESTRICT。」

淑芬說：「這次刪除山嵐茶行時，聯絡人一起刪除，咖啡豆訂單則保留下來。」

阿哲說：「使用 CASCADE 前，要確認相關資料真的可以一起刪除。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十四篇終端機畫面：比較外鍵刪除時的 CASCADE、SET NULL 和 RESTRICT](/images/posts/pg-138-foreign-key-on-delete/terminal.png)
