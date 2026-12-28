---
title: "用觸發器的轉移資料表記錄整句變更"
date: 2026-12-29T07:36:06+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "trigger", "轉移資料表"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 jsonb_to_recordset 把 JSON 陣列轉成資料列，這一篇用 AFTER 觸發器和 REFERENCING 取得一句新增、修改或刪除所影響的全部資料，每執行一句就記錄一筆統計。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 jsonb_to_recordset 把 JSON 陣列轉成資料列](/posts/pg-136-jsonb-recordset/)

# 用觸發器的轉移資料表記錄整句變更

淑芬說：「如果一次新增很多筆庫存，能不能不要每一筆都觸發一次記錄。」

阿哲說：「可以使用 FOR EACH STATEMENT 的 AFTER 觸發器，再用 REFERENCING 替變更前後的資料取名字。這些資料稱為轉移資料表。」

老周說：「很好，我想每句只留一筆紀錄，寫下改了幾筆、數量多少。」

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
CREATE TABLE stock_trans_demo (id integer PRIMARY KEY, item text, qty integer);
```

老周說：「建立庫存示範表 stock_trans_demo。」

```
CREATE TABLE
```

```
CREATE TABLE audit_trans_demo (action text, rows_count integer, qty_total integer);
```

淑芬說：「建立紀錄示範表 audit_trans_demo。」

```
CREATE TABLE
```

```
CREATE FUNCTION stock_trans_log_demo() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
 IF TG_OP = ''INSERT'' THEN
   INSERT INTO audit_trans_demo
   SELECT TG_OP, count(*), coalesce(sum(qty),0) FROM new_rows;
 ELSIF TG_OP = ''UPDATE'' THEN
   INSERT INTO audit_trans_demo
   SELECT TG_OP, count(*), coalesce(sum(n.qty - o.qty),0)
   FROM new_rows n JOIN old_rows o ON o.id = n.id;
 ELSE
   INSERT INTO audit_trans_demo
   SELECT TG_OP, count(*), coalesce(sum(qty),0) FROM old_rows;
 END IF;
 RETURN NULL;
END;';
```

阿哲說：「建立觸發器函式。新增和刪除時計算筆數與數量，修改時計算新舊數量的差額。」

```
CREATE FUNCTION
```

```
CREATE TRIGGER stock_trans_ins AFTER INSERT ON stock_trans_demo
REFERENCING NEW TABLE AS new_rows
FOR EACH STATEMENT EXECUTE FUNCTION stock_trans_log_demo();
```

老周說：「建立新增後執行的觸發器，把新資料命名為 new_rows。」

```
CREATE TRIGGER
```

```
CREATE TRIGGER stock_trans_upd AFTER UPDATE ON stock_trans_demo
REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows
FOR EACH STATEMENT EXECUTE FUNCTION stock_trans_log_demo();
```

淑芬說：「建立修改後執行的觸發器，同時取得修改前和修改後的資料。」

```
CREATE TRIGGER
```

```
CREATE TRIGGER stock_trans_del AFTER DELETE ON stock_trans_demo
REFERENCING OLD TABLE AS old_rows
FOR EACH STATEMENT EXECUTE FUNCTION stock_trans_log_demo();
```

阿哲說：「建立刪除後執行的觸發器，取得被刪除的資料。」

```
CREATE TRIGGER
```

```
INSERT INTO stock_trans_demo VALUES
 (1,'咖啡豆',12),(2,'茶包',28),(3,'紙杯',40);
```

老周說：「一次新增咖啡豆、茶包和紙杯。」

```
INSERT 0 3
```

```
SELECT * FROM audit_trans_demo;
```

淑芬說：「看看紀錄。」

```
 action | rows_count | qty_total 
--------+------------+-----------
 INSERT |          3 |        80
(1 row)
```

阿哲說：「只有一筆 INSERT 紀錄，記錄了三筆資料，數量合計 80。」

```
UPDATE stock_trans_demo SET qty = qty + 5 WHERE id IN (1,2);
```

老周說：「把咖啡豆和茶包各加 5。」

```
UPDATE 2
```

淑芬說：「回覆 UPDATE 2。」

```
DELETE FROM stock_trans_demo WHERE id = 3;
```

阿哲說：「刪除紙杯。」

```
DELETE 1
```

老周說：「回覆 DELETE 1。」

```
DELETE FROM stock_trans_demo WHERE id = 99;
```

淑芬說：「再刪除一個不存在的編號。」

```
DELETE 0
```

阿哲說：「回覆 DELETE 0。」

```
SELECT * FROM audit_trans_demo ORDER BY action, rows_count;
```

老周說：「看看全部紀錄。」

```
 action | rows_count | qty_total 
--------+------------+-----------
 DELETE |          0 |         0
 DELETE |          1 |        40
 INSERT |          3 |        80
 UPDATE |          2 |        10
(4 rows)
```

淑芬說：「UPDATE 記錄了兩筆，數量增加 10。刪除紙杯記錄了 40。刪除不存在的編號時也留下紀錄，筆數和數量都是 0，因為以語句為單位的觸發器仍然會執行。」

```
SELECT * FROM stock_trans_demo ORDER BY id;
```

阿哲說：「看看現在的庫存。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  17
  2 | 茶包   |  33
(2 rows)
```

老周說：「剩下咖啡豆 17 和茶包 33。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.stock_trans_demo') IS NULL AS stock_removed,
 to_regclass('public.audit_trans_demo') IS NULL AS audit_removed,
 to_regprocedure('public.stock_trans_log_demo()') IS NULL AS function_removed;
```

老周說：「確認示範資料表和函式。」

```
 stock_removed | audit_removed | function_removed 
---------------+---------------+------------------
 t             | t             | t
(1 row)
```

淑芬說：「三個欄位都是 t，示範用的資料表和函式都已經不在了。」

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

阿哲說：「想針對每一句變更留下一筆紀錄，可以用語句層級的 AFTER 觸發器和轉移資料表。」

老周說：「這次一次新增三筆庫存，紀錄表只增加了一筆，記錄的數量合計是 80。」

淑芬說：「轉移資料表只能在觸發器執行期間讀取，要保留資料就在那時寫進紀錄表。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十三篇終端機畫面：用觸發器的轉移資料表記錄整句變更](/images/posts/pg-137-transition-tables/terminal.png)
