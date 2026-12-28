---
title: "用 INSTEAD OF 觸發器寫入合併兩張表的檢視"
date: 2026-12-29T07:22:34+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "檢視", "trigger"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇分開查看資料表、索引和 TOAST 佔用的空間，這一篇建立一個合併供應商和訂單的檢視，再用 INSTEAD OF 觸發器決定透過這個檢視新增、修改和刪除資料時要怎麼寫入。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[分開查看資料表、索引和 TOAST 佔用的空間](/posts/pg-131-relation-sizes/)

# 用 INSTEAD OF 觸發器寫入合併兩張表的檢視

淑芬說：「我想讓同事透過一個檢視看到訂單和供應商名稱，也能直接在這個檢視新增訂單。」

阿哲說：「如果檢視合併了兩張資料表，通常不能直接寫入。可以加上 INSTEAD OF 觸發器，自己決定資料要寫到哪裡。」

老周說：「那我們分成供應商和訂單兩張表來試。」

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
CREATE TABLE supplier_demo (id integer PRIMARY KEY, name text UNIQUE);
```

老周說：「建立供應商示範表 supplier_demo。」

```
CREATE TABLE
```

```
CREATE TABLE order_demo (id integer PRIMARY KEY, supplier_id integer,
 item text, qty integer);
```

淑芬說：「建立訂單示範表 order_demo，用 supplier_id 記錄供應商。」

```
CREATE TABLE
```

```
INSERT INTO supplier_demo VALUES (1,'山嵐茶行'),(2,'青山紙品');
```

阿哲說：「放入山嵐茶行和青山紙品。」

```
INSERT 0 2
```

```
INSERT INTO order_demo VALUES (1,1,'咖啡豆',12),(2,2,'紙杯',40);
```

老周說：「放入咖啡豆和紙杯兩筆訂單。」

```
INSERT 0 2
```

```
CREATE VIEW order_view_demo AS
SELECT o.id, o.item, o.qty, s.name AS supplier
FROM order_demo o JOIN supplier_demo s ON s.id = o.supplier_id;
```

淑芬說：「建立檢視 order_view_demo，把訂單和供應商名稱合在一起。」

```
CREATE VIEW
```

```
SELECT * FROM order_view_demo ORDER BY id;
```

阿哲說：「看看這個檢視。」

```
 id |  item  | qty | supplier 
----+--------+-----+----------
  1 | 咖啡豆 |  12 | 山嵐茶行
  2 | 紙杯   |  40 | 青山紙品
(2 rows)
```

老周說：「咖啡豆 12 是山嵐茶行，紙杯 40 是青山紙品。」

```
SAVEPOINT before_insert;
```

淑芬說：「先設一個儲存點。」

```
SAVEPOINT
```

```
INSERT INTO order_view_demo VALUES (3,'茶包',28,'山嵐茶行');
```

阿哲說：「試著透過檢視新增一筆茶包。」

```
ERROR:  cannot insert into view "order_view_demo"
DETAIL:  Views that do not select from a single table or view are not automatically updatable.
HINT:  To enable inserting into the view, provide an INSTEAD OF INSERT trigger or an unconditional ON INSERT DO INSTEAD rule.
```

老周說：「出現錯誤，cannot insert into view。這個檢視不是只從一張資料表查詢，所以不能自動寫入。提示也提到可以建立 INSTEAD OF INSERT 觸發器。」

```
ROLLBACK TO SAVEPOINT before_insert;
```

淑芬說：「回到剛才的儲存點。」

```
ROLLBACK
```

```
CREATE FUNCTION order_view_write_demo() RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
 IF TG_OP = ''INSERT'' THEN
   INSERT INTO order_demo
   SELECT NEW.id, s.id, NEW.item, NEW.qty
   FROM supplier_demo s WHERE s.name = NEW.supplier;
   RETURN NEW;
 ELSIF TG_OP = ''UPDATE'' THEN
   UPDATE order_demo SET qty = NEW.qty WHERE id = OLD.id;
   RETURN NEW;
 ELSE
   DELETE FROM order_demo WHERE id = OLD.id;
   RETURN OLD;
 END IF;
END;';
```

阿哲說：「建立觸發器函式。新增時依供應商名稱找到編號，再寫入訂單表；修改時只改數量；刪除時刪除對應的訂單。」

```
CREATE FUNCTION
```

老周說：「函式建立完成。這個示範假設新增時填的都是已有的供應商。」

```
CREATE TRIGGER order_view_write_trg
INSTEAD OF INSERT OR UPDATE OR DELETE ON order_view_demo
FOR EACH ROW EXECUTE FUNCTION order_view_write_demo();
```

淑芬說：「在檢視上建立 INSTEAD OF 觸發器，處理新增、修改和刪除。」

```
CREATE TRIGGER
```

```
INSERT INTO order_view_demo VALUES (3,'茶包',28,'山嵐茶行') RETURNING *;
```

阿哲說：「再透過檢視新增茶包。」

```
 id | item | qty | supplier 
----+------+-----+----------
  3 | 茶包 |  28 | 山嵐茶行
(1 row)

INSERT 0 1
```

老周說：「這次成功了，傳回茶包 28，供應商是山嵐茶行。」

```
SELECT * FROM order_demo ORDER BY id;
```

淑芬說：「看看原本的訂單表。」

```
 id | supplier_id |  item  | qty 
----+-------------+--------+-----
  1 |           1 | 咖啡豆 |  12
  2 |           2 | 紙杯   |  40
  3 |           1 | 茶包   |  28
(3 rows)
```

阿哲說：「訂單表新增了第 3 筆茶包，supplier_id 是 1，也就是山嵐茶行。」

```
UPDATE order_view_demo SET qty = 15 WHERE id = 1 RETURNING *;
```

老周說：「透過檢視把咖啡豆改成 15。」

```
 id |  item  | qty | supplier 
----+--------+-----+----------
  1 | 咖啡豆 |  15 | 山嵐茶行
(1 row)

UPDATE 1
```

淑芬說：「修改成功，咖啡豆現在是 15。」

```
DELETE FROM order_view_demo WHERE id = 2 RETURNING *;
```

阿哲說：「透過檢視刪除紙杯。」

```
 id | item | qty | supplier 
----+------+-----+----------
  2 | 紙杯 |  40 | 青山紙品
(1 row)

DELETE 1
```

老周說：「傳回被刪除的紙杯 40，回覆 DELETE 1。」

```
SELECT * FROM order_view_demo ORDER BY id;
```

淑芬說：「再看看整個檢視。」

```
 id |  item  | qty | supplier 
----+--------+-----+----------
  1 | 咖啡豆 |  15 | 山嵐茶行
  3 | 茶包   |  28 | 山嵐茶行
(2 rows)
```

阿哲說：「剩下咖啡豆 15 和茶包 28。」

```
SELECT event_manipulation, action_timing FROM information_schema.triggers
WHERE event_object_table = 'order_view_demo'
ORDER BY event_manipulation;
```

老周說：「從 information_schema.triggers 確認這個檢視的觸發器。」

```
 event_manipulation | action_timing 
--------------------+---------------
 DELETE             | INSTEAD OF
 INSERT             | INSTEAD OF
 UPDATE             | INSTEAD OF
(3 rows)
```

淑芬說：「DELETE、INSERT 和 UPDATE 都是 INSTEAD OF。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.order_view_demo') IS NULL AS view_removed,
 to_regclass('public.order_demo') IS NULL AS order_removed,
 to_regclass('public.supplier_demo') IS NULL AS supplier_removed,
 to_regprocedure('public.order_view_write_demo()') IS NULL AS function_removed;
```

淑芬說：「確認示範用的檢視、資料表和函式。」

```
 view_removed | order_removed | supplier_removed | function_removed 
--------------+---------------+------------------+------------------
 t            | t             | t                | t
(1 row)
```

阿哲說：「四個欄位都是 t，這些示範物件已經不在了。」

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

老周說：「合併多張資料表的檢視，可以用 INSTEAD OF 觸發器決定新增、修改和刪除時要做什麼。」

淑芬說：「這次透過檢視新增茶包時，觸發器把山嵐茶行轉成了供應商編號 1。」

阿哲說：「如果實際使用，我會再加上找不到供應商時的處理方式。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十八篇終端機畫面：用 INSTEAD OF 觸發器寫入合併兩張表的檢視](/images/posts/pg-132-instead-of-trigger/terminal.png)
