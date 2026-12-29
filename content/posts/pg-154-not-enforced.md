---
title: "用 NOT ENFORCED 先整理舊資料再啟用檢查條件"
date: 2026-12-29T08:24:55+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "限制條件", "CHECK", "NOT ENFORCED"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 array_dims 查看倉庫庫存陣列的形狀，這一篇先用 NOT ENFORCED 定義數量檢查條件，匯入並修正舊資料，再改成 ENFORCED 擋下不符合條件的新資料。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 array_dims 查看倉庫庫存陣列的形狀](/posts/pg-153-array-dims/)

# 用 NOT ENFORCED 先整理舊資料再啟用檢查條件

淑芬說：「舊庫存資料有些數量不正確，我想先把規則寫好，等舊資料整理完再正式啟用。」

阿哲說：「PostgreSQL 18 開始，檢查條件可以加上 NOT ENFORCED，先保存規則，暫時不強制執行。」

老周說：「那就用這次的 PostgreSQL 19 試試看。」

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
CREATE TABLE stock_limit_demo (
 id integer PRIMARY KEY,
 item text,
 qty integer,
 CONSTRAINT stock_qty_positive CHECK (qty > 0) NOT ENFORCED
);
```

老周說：「建立庫存示範表，加入數量必須大於 0 的檢查條件，並設為 NOT ENFORCED。」

```
CREATE TABLE
```

```
INSERT INTO stock_limit_demo VALUES
 (1,'咖啡豆',12),(2,'茶包',0),(3,'紙杯',-2),(4,'糖包',NULL);
```

淑芬說：「放入四筆舊資料，其中兩筆數量小於或等於 0，另一筆尚未記錄數量。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4，四筆都寫入了。」

```
SELECT conname, contype, conenforced, convalidated,
 pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid = 'stock_limit_demo'::regclass
 AND conname = 'stock_qty_positive';
```

老周說：「從系統目錄查看這個檢查條件的狀態。」

```
      conname       | contype | conenforced | convalidated |           definition           
--------------------+---------+-------------+--------------+--------------------------------
 stock_qty_positive | c       | f           | f            | CHECK ((qty > 0)) NOT ENFORCED
(1 row)
```

淑芬說：「conenforced 和 convalidated 都是 f，表示目前沒有強制執行，也還沒有驗證通過。」

```
SELECT * FROM stock_limit_demo
WHERE qty <= 0
ORDER BY id;
```

阿哲說：「找出數量小於或等於 0 的資料。」

```
 id | item | qty 
----+------+-----
  2 | 茶包 |   0
  3 | 紙杯 |  -2
(2 rows)
```

老周說：「茶包是 0，紙杯是 -2。」

```
SAVEPOINT enforce_check;
```

淑芬說：「設定儲存點，試著現在就啟用檢查。」

```
SAVEPOINT
```

```
ALTER TABLE stock_limit_demo ALTER CONSTRAINT stock_qty_positive ENFORCED;
```

阿哲說：「把檢查條件改成 ENFORCED。」

```
ERROR:  check constraint "stock_qty_positive" of relation "stock_limit_demo" is violated by some row
```

老周說：「啟用失敗，因為資料表裡還有不符合條件的資料。」

```
ROLLBACK TO SAVEPOINT enforce_check;
```

淑芬說：「退回儲存點。」

```
ROLLBACK
```

```
UPDATE stock_limit_demo
SET qty = 5
WHERE qty <= 0
RETURNING id, item, qty;
```

阿哲說：「確認實際庫存後，把這兩筆都改成 5。」

```
 id | item | qty 
----+------+-----
  2 | 茶包 |   5
  3 | 紙杯 |   5
(2 rows)

UPDATE 2
```

老周說：「茶包和紙杯都改成 5 了。」

```
ALTER TABLE stock_limit_demo ALTER CONSTRAINT stock_qty_positive ENFORCED;
```

淑芬說：「再次啟用檢查條件。」

```
ALTER TABLE
```

阿哲說：「這次成功了。」

```
SELECT conname, conenforced, convalidated,
 pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE conrelid = 'stock_limit_demo'::regclass
 AND conname = 'stock_qty_positive';
```

老周說：「重新查看檢查條件的狀態。」

```
      conname       | conenforced | convalidated |    definition     
--------------------+-------------+--------------+-------------------
 stock_qty_positive | t           | t            | CHECK ((qty > 0))
(1 row)
```

淑芬說：「conenforced 和 convalidated 現在都是 t。」

```
SAVEPOINT insert_check;
```

阿哲說：「再設一個儲存點，測試新的資料。」

```
SAVEPOINT
```

```
INSERT INTO stock_limit_demo VALUES (5,'攪拌棒',0);
```

老周說：「試著新增一筆數量為 0 的攪拌棒。」

```
ERROR:  new row for relation "stock_limit_demo" violates check constraint "stock_qty_positive"
DETAIL:  Failing row contains (5, 攪拌棒, 0).
```

淑芬說：「資料庫拒絕了這筆資料，因為數量不符合檢查條件。」

```
ROLLBACK TO SAVEPOINT insert_check;
```

阿哲說：「退回儲存點。」

```
ROLLBACK
```

```
INSERT INTO stock_limit_demo VALUES (5,'攪拌棒',8)
RETURNING *;
```

老周說：「改成數量 8，再新增一次。」

```
 id |  item  | qty 
----+--------+-----
  5 | 攪拌棒 |   8
(1 row)

INSERT 0 1
```

淑芬說：「攪拌棒 8 成功寫入。」

```
SELECT * FROM stock_limit_demo ORDER BY id;
```

阿哲說：「看看最後的資料。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 茶包   |   5
  3 | 紙杯   |   5
  4 | 糖包   |    
  5 | 攪拌棒 |   8
(5 rows)
```

老周說：「共有五筆。糖包仍是空值，因為 CHECK 允許空值通過；如果也不允許空值，還需要另外加上 NOT NULL。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.stock_limit_demo') IS NULL AS demo_removed;
```

老周說：「確認示範資料表。」

```
 demo_removed 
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

阿哲說：「NOT ENFORCED 可以先把規則記在資料表裡，但這段期間的資料仍需要另外檢查。」

老周說：「修正舊資料後改成 ENFORCED，接下來不符合條件的新資料就會被擋下來。」

淑芬說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十篇終端機畫面：用 NOT ENFORCED 先整理舊資料再啟用檢查條件](/images/posts/pg-154-not-enforced/terminal.png)
