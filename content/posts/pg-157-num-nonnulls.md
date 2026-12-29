---
title: "用 num_nonnulls 確保供應商至少有一種聯絡方式"
date: 2026-12-29T08:33:45+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "限制條件", "num_nonnulls", "num_nulls"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇比較交易開始、語句開始與當下時間，這一篇用 num_nonnulls 和 num_nulls 計算供應商聯絡方式已填和未填的數量，並用 CHECK 確保每位供應商至少有一種聯絡方式。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[比較交易開始、語句開始與當下時間](/posts/pg-156-transaction-timestamps/)

# 用 num_nonnulls 確保供應商至少有一種聯絡方式

淑芬說：「供應商可以留電話、電子郵件或傳真，但不需要三種都填，只要至少有一種就好。」

阿哲說：「num_nonnulls 會計算有幾個值不是空值，num_nulls 則計算有幾個是空值。可以把它們放進 CHECK。」

老周說：「我們用幾筆示範聯絡資料試試看。」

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
CREATE TABLE contact_demo (
 id integer PRIMARY KEY,
 supplier text,
 phone text,
 email text,
 fax text,
 CONSTRAINT contact_at_least_one
   CHECK (num_nonnulls(phone, email, fax) >= 1)
);
```

老周說：「建立聯絡資料示範表，要求電話、電子郵件和傳真至少填一種。」

```
CREATE TABLE
```

```
INSERT INTO contact_demo VALUES
 (1,'山嵐茶行','04-0000-1100','tea@example.com',NULL),
 (2,'青山紙品',NULL,'paper@example.com',NULL),
 (3,'港口杯行','02-0000-2200','cup@example.com','02-0000-3300');
```

淑芬說：「放入三家供應商的示範聯絡資料。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3。」

```
SELECT id, supplier,
 num_nonnulls(phone, email, fax) AS filled,
 num_nulls(phone, email, fax) AS missing
FROM contact_demo ORDER BY id;
```

老周說：「計算每家供應商已填和未填的欄位。」

```
 id | supplier | filled | missing 
----+----------+--------+---------
  1 | 山嵐茶行 |      2 |       1
  2 | 青山紙品 |      1 |       2
  3 | 港口杯行 |      3 |       0
(3 rows)
```

淑芬說：「山嵐茶行填了兩種，青山紙品填了一種，港口杯行三種都填了。」

```
SELECT id, supplier, num_nulls(phone, email, fax) AS missing
FROM contact_demo
WHERE num_nulls(phone, email, fax) >= 2
ORDER BY id;
```

阿哲說：「找出有兩種以上聯絡方式沒填的供應商。」

```
 id | supplier | missing 
----+----------+---------
  2 | 青山紙品 |       2
(1 row)
```

老周說：「只有青山紙品，缺了電話和傳真。」

```
SELECT supplier,
 concat_ws(', ', phone, email, fax) AS contacts,
 num_nonnulls(phone, email, fax) AS filled,
 num_nulls(phone, email, fax) AS missing,
 num_nonnulls(phone, email, fax) + num_nulls(phone, email, fax) AS total_fields
FROM (VALUES
 ('新供應商',NULL::text,NULL::text,NULL::text),
 ('空白電話','',NULL,NULL)
) AS s(supplier, phone, email, fax);
```

淑芬說：「另外看看全部是空值，以及電話填了空字串的情況。」

```
 supplier | contacts | filled | missing | total_fields 
----------+----------+--------+---------+--------------
 新供應商 |          |      0 |       3 |            3
 空白電話 |          |      1 |       2 |            3
(2 rows)
```

阿哲說：「全部是空值時，已填 0 種、未填 3 種。空字串也會被 num_nonnulls 算成已填，所以它不等於空值。」

```
SAVEPOINT contact_check;
```

老周說：「設定儲存點，測試不符合條件的寫入。」

```
SAVEPOINT
```

```
INSERT INTO contact_demo (id, supplier) VALUES (4,'新供應商');
```

淑芬說：「新增一家完全沒有聯絡方式的供應商。」

```
ERROR:  new row for relation "contact_demo" violates check constraint "contact_at_least_one"
DETAIL:  Failing row contains (4, 新供應商, null, null, null).
```

阿哲說：「資料庫拒絕了這筆資料。」

```
ROLLBACK TO SAVEPOINT contact_check;
```

老周說：「退回儲存點。」

```
ROLLBACK
```

```
UPDATE contact_demo
SET email = NULL
WHERE id = 2
RETURNING id, supplier;
```

淑芬說：「試著刪除青山紙品唯一的電子郵件。」

```
ERROR:  new row for relation "contact_demo" violates check constraint "contact_at_least_one"
DETAIL:  Failing row contains (2, 青山紙品, null, null, null).
```

阿哲說：「更新也被拒絕了，因為刪除後就沒有任何聯絡方式。」

```
ROLLBACK TO SAVEPOINT contact_check;
```

老周說：「再次退回儲存點。」

```
ROLLBACK
```

```
UPDATE contact_demo
SET phone = '04-0000-4400'
WHERE id = 2
RETURNING id, supplier, num_nonnulls(phone, email, fax) AS filled;
```

淑芬說：「改成替青山紙品補上電話。」

```
 id | supplier | filled 
----+----------+--------
  2 | 青山紙品 |      2
(1 row)

UPDATE 1
```

阿哲說：「更新成功，青山紙品現在有兩種聯絡方式。」

```
SELECT count(*) AS suppliers,
 sum(num_nulls(phone, email, fax)) AS missing_fields,
 sum(num_nonnulls(phone, email, fax)) AS filled_fields
FROM contact_demo;
```

老周說：「統計全部供應商的聯絡欄位。」

```
 suppliers | missing_fields | filled_fields 
-----------+----------------+---------------
         3 |              2 |             7
(1 row)
```

淑芬說：「三家供應商共有九個聯絡欄位，其中七個已填，兩個未填。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.contact_demo') IS NULL AS demo_removed;
```

淑芬說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，示範資料表已經不在了。」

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

老周說：「需要從幾個欄位中至少填一個時，用 num_nonnulls 寫檢查條件很簡單。」

淑芬說：「如果也不想接受空字串，還要另外檢查空字串，因為 num_nonnulls 不會把它當成空值。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十三篇終端機畫面：用 num_nonnulls 確保供應商至少有一種聯絡方式](/images/posts/pg-157-num-nonnulls/terminal.png)
