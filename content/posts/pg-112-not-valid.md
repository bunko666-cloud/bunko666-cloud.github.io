---
title: "用 NOT VALID 先加上限制，再驗證舊資料"
date: 2026-12-29T06:21:52+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "CHECK", "NOT VALID"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 UPDATE FROM 依另一張表修改資料，這一篇用 NOT VALID 先加上限制，之後再驗證舊資料。在交易裡建立示範資料表 check_demo，放入數量是負數和供應商不存在的舊資料。直接加 CHECK 會失敗，加上 NOT VALID 後，CHECK 和外鍵都能建立，新資料仍會被檢查。接著修正舊資料，用 VALIDATE CONSTRAINT 驗證，pg_constraint 裡的 convalidated 從 f 變成 t。最後撤回交易，示範資料表不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)

# 用 NOT VALID 先加上限制，再驗證舊資料

淑芬說：「資料表裡已經有幾筆舊資料不符合新的規則。能不能先把規則加上，擋住新的錯誤資料，再慢慢修正舊的。」

阿哲說：「可以。第三十九篇[替數量加上不能是負數的規則](/posts/pg-23-check/)談過 CHECK。今天在加上 CHECK 和外鍵時寫 NOT VALID，先不檢查舊資料，再用 VALIDATE CONSTRAINT 驗證。」

老周說：「那要怎麼知道舊資料驗證過了沒有。」

阿哲說：「可以看 pg_constraint 裡的 convalidated。今天全部放在一個交易裡，最後撤回。」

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
BEGIN;
```

淑芬說：「先開始一個交易。」

```
BEGIN
```

阿哲說：「回覆 BEGIN。提示從等號大於變成等號星號大於，表示現在在交易裡。」

```
CREATE TABLE check_demo (id integer, item text, qty integer, supplier text);
```

老周說：「建立示範資料表 check_demo，記編號、品名、數量和供應商，先不加限制。」

```
CREATE TABLE
```

```
INSERT INTO check_demo VALUES (1,'咖啡豆',12,'山嵐茶行'),(2,'茶包',-3,'山嵐茶行'),(3,'糖包',30,'未知供應商');
```

淑芬說：「放入三筆。咖啡豆 12，山嵐茶行。茶包 -3，山嵐茶行。糖包 30，未知供應商。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3，寫入了三筆。」

```
SELECT id, item, qty, supplier FROM check_demo ORDER BY id;
```

老周說：「看看現在的資料。」

```
 id |  item  | qty |  supplier  
----+--------+-----+------------
  1 | 咖啡豆 |  12 | 山嵐茶行
  2 | 茶包   |  -3 | 山嵐茶行
  3 | 糖包   |  30 | 未知供應商
(3 rows)
```

淑芬說：「茶包的數量是 -3，糖包的供應商是未知供應商。這兩筆就是要處理的舊資料。」

```
SAVEPOINT before_normal;
```

阿哲說：「先記一個存檔點 before_normal，出錯時可以退回這裡。」

```
SAVEPOINT
```

```
ALTER TABLE check_demo ADD CONSTRAINT check_demo_qty CHECK (qty >= 0);
```

老周說：「直接加上 CHECK，規定數量不能小於 0。」

```
ERROR:  check constraint "check_demo_qty" of relation "check_demo" is violated by some row
```

淑芬說：「出錯了，訊息說 check_demo_qty 被某些列違反。這時提示變成交易出錯的狀態。」

```
ROLLBACK TO SAVEPOINT before_normal;
```

阿哲說：「退回 before_normal。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，可以繼續這個交易。」

```
ALTER TABLE check_demo ADD CONSTRAINT check_demo_qty CHECK (qty >= 0) NOT VALID;
```

淑芬說：「同一個 CHECK 再加一次，這次最後寫 NOT VALID。」

```
ALTER TABLE
```

阿哲說：「回覆 ALTER TABLE，這次加上去了。」

```
ALTER TABLE check_demo ADD CONSTRAINT check_demo_supplier
FOREIGN KEY (supplier) REFERENCES vendor(name) NOT VALID;
```

老周說：「再用 NOT VALID 加一個外鍵，規定 supplier 要在 vendor 的 name 裡。」

```
ALTER TABLE
```

淑芬說：「外鍵也加上去了，回覆 ALTER TABLE。」

```
SELECT conname, contype, convalidated FROM pg_constraint
WHERE conrelid = 'check_demo'::regclass ORDER BY conname;
```

阿哲說：「到 pg_constraint 看這兩個限制。」

```
       conname       | contype | convalidated 
---------------------+---------+--------------
 check_demo_qty      | c       | f
 check_demo_supplier | f       | f
(2 rows)
```

老周說：「check_demo_qty 的 contype 是 c，表示 CHECK。check_demo_supplier 的 contype 是 f，表示外鍵。兩個 convalidated 都是 f，表示還沒有驗證原本的資料。」

```
SELECT id, item, qty, supplier FROM check_demo ORDER BY id;
```

淑芬說：「舊資料還在嗎。」

```
 id |  item  | qty |  supplier  
----+--------+-----+------------
  1 | 咖啡豆 |  12 | 山嵐茶行
  2 | 茶包   |  -3 | 山嵐茶行
  3 | 糖包   |  30 | 未知供應商
(3 rows)
```

阿哲說：「三筆都還在。茶包仍是 -3，糖包的供應商仍是未知供應商。NOT VALID 加上限制時，沒有檢查原本的資料。」

```
SAVEPOINT before_insert;
```

老周說：「再記一個存檔點 before_insert，試試新增資料。」

```
SAVEPOINT
```

```
INSERT INTO check_demo VALUES (4,'紙杯',-1,'青山紙品');
```

淑芬說：「新增一筆數量是 -1 的紙杯。」

```
ERROR:  new row for relation "check_demo" violates check constraint "check_demo_qty"
DETAIL:  Failing row contains (4, 紙杯, -1, 青山紙品).
```

阿哲說：「出錯了，新的一列違反 check_demo_qty，失敗的那一列是紙杯 -1。」

```
ROLLBACK TO SAVEPOINT before_insert;
```

老周說：「退回 before_insert。」

```
ROLLBACK
```

```
INSERT INTO check_demo VALUES (4,'紙杯',40,'未知供應商');
```

淑芬說：「再試一筆數量 40、供應商是未知供應商的紙杯。」

```
ERROR:  insert or update on table "check_demo" violates foreign key constraint "check_demo_supplier"
DETAIL:  Key (supplier)=(未知供應商) is not present in table "vendor".
```

阿哲說：「這次違反外鍵 check_demo_supplier。訊息說 vendor 裡沒有未知供應商。」

```
ROLLBACK TO SAVEPOINT before_insert;
```

老周說：「再退回 before_insert。」

```
ROLLBACK
```

```
INSERT INTO check_demo VALUES (4,'紙杯',40,'青山紙品');
```

淑芬說：「新增一筆符合兩個限制的紙杯，數量 40，供應商青山紙品。」

```
INSERT 0 1
```

阿哲說：「回覆 INSERT 0 1。舊的資料雖然還在，新加入的資料已經會被這兩個限制檢查。」

```
SAVEPOINT before_validate;
```

老周說：「記一個存檔點 before_validate，試試驗證舊資料。」

```
SAVEPOINT
```

```
ALTER TABLE check_demo VALIDATE CONSTRAINT check_demo_qty;
```

淑芬說：「用 VALIDATE CONSTRAINT 驗證 check_demo_qty。」

```
ERROR:  check constraint "check_demo_qty" of relation "check_demo" is violated by some row
```

阿哲說：「還是出錯，有些列違反 check_demo_qty。茶包的 -3 還沒改。」

```
ROLLBACK TO SAVEPOINT before_validate;
```

老周說：「退回 before_validate。」

```
ROLLBACK
```

```
UPDATE check_demo SET qty = 3 WHERE id = 2 RETURNING id, item, qty, supplier;
```

淑芬說：「把第 2 筆茶包的數量改成 3。」

```
 id | item | qty | supplier 
----+------+-----+----------
  2 | 茶包 |   3 | 山嵐茶行
(1 row)

UPDATE 1
```

阿哲說：「茶包現在是 3，回覆 UPDATE 1。」

```
ALTER TABLE check_demo VALIDATE CONSTRAINT check_demo_qty;
```

老周說：「再驗證一次 check_demo_qty。」

```
ALTER TABLE
```

淑芬說：「回覆 ALTER TABLE，數量的限制驗證成功。」

```
UPDATE check_demo SET supplier = '青山紙品' WHERE id = 3 RETURNING id, item, qty, supplier;
```

阿哲說：「把第 3 筆糖包的供應商改成青山紙品。」

```
 id | item | qty | supplier 
----+------+-----+----------
  3 | 糖包 |  30 | 青山紙品
(1 row)

UPDATE 1
```

老周說：「糖包的供應商現在是青山紙品，數量仍是 30，回覆 UPDATE 1。」

```
ALTER TABLE check_demo VALIDATE CONSTRAINT check_demo_supplier;
```

淑芬說：「驗證外鍵 check_demo_supplier。」

```
ALTER TABLE
```

阿哲說：「回覆 ALTER TABLE，外鍵也驗證成功。」

```
SELECT conname, contype, convalidated FROM pg_constraint
WHERE conrelid = 'check_demo'::regclass ORDER BY conname;
```

老周說：「再看 pg_constraint。」

```
       conname       | contype | convalidated 
---------------------+---------+--------------
 check_demo_qty      | c       | t
 check_demo_supplier | f       | t
(2 rows)
```

淑芬說：「兩個限制的 convalidated 都從 f 變成 t。」

```
SELECT id, item, qty, supplier FROM check_demo ORDER BY id;
```

阿哲說：「看看現在全部的資料。」

```
 id |  item  | qty | supplier 
----+--------+-----+----------
  1 | 咖啡豆 |  12 | 山嵐茶行
  2 | 茶包   |   3 | 山嵐茶行
  3 | 糖包   |  30 | 青山紙品
  4 | 紙杯   |  40 | 青山紙品
(4 rows)
```

老周說：「四筆都在。咖啡豆 12 山嵐茶行，茶包 3 山嵐茶行，糖包 30 青山紙品，紙杯 40 青山紙品。」

```
ROLLBACK;
```

淑芬說：「示範到這裡，把整個交易撤回。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.check_demo') IS NULL AS demo_removed;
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

阿哲說：「NOT VALID 可以先加上 CHECK 和外鍵，不檢查舊資料，但新加入的資料仍會被檢查。」

老周說：「舊資料修正後，用 VALIDATE CONSTRAINT 驗證。這次兩個限制的 convalidated 都從 f 變成 t。撤回交易後，check_demo 不在了，purchase 和 vendor 沒有改變。」

淑芬說：「以後要替已經有資料的表加規則，我可以先加上 NOT VALID，修正舊資料後再驗證，最後確認 convalidated。」

下面是實際在終端機跑過的畫面。

![第一百二十八篇終端機畫面：用 NOT VALID 先加上限制，再驗證舊資料](/images/posts/pg-112-not-valid/terminal.png)
