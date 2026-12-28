---
title: "用 CREATE TABLE LIKE 複製庫存表的結構"
date: 2026-12-29T07:53:42+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "資料表", "CREATE TABLE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 date_bin 依固定時段統計銷售數量，這一篇比較 CREATE TABLE LIKE、INCLUDING ALL 和 INCLUDING DEFAULTS，看看哪些欄位、預設值、限制和索引會被複製。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 date_bin 依固定時段統計銷售數量](/posts/pg-142-date-bin/)

# 用 CREATE TABLE LIKE 複製庫存表的結構

淑芬說：「月底要另外準備一張盤點用的資料表，欄位和現在的庫存表一樣，有沒有辦法不用全部重寫？」

阿哲說：「可以用 CREATE TABLE LIKE，照原本的資料表建立新的資料表。」

老周說：「預設值和檢查條件也要一起帶過去嗎？我們比較幾種寫法。」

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
CREATE TABLE stock_demo (
 id integer PRIMARY KEY,
 item text NOT NULL DEFAULT '未命名',
 qty integer NOT NULL DEFAULT 1 CHECK (qty > 0)
);
```

老周說：「建立庫存示範表 stock_demo。編號是主鍵，品項預設為未命名，數量預設為 1，而且必須大於 0。」

```
CREATE TABLE
```

```
CREATE INDEX stock_demo_item_idx ON stock_demo (item);
```

淑芬說：「替品項欄位建立索引。」

```
CREATE INDEX
```

```
INSERT INTO stock_demo VALUES (1,'咖啡豆',12),(2,'茶包',28);
```

阿哲說：「放入咖啡豆和茶包兩筆資料。」

```
INSERT 0 2
```

老周說：「回覆 INSERT 0 2。」

```
CREATE TABLE plain_copy_demo (LIKE stock_demo);
```

淑芬說：「只用 LIKE 建立 plain_copy_demo。」

```
CREATE TABLE
```

```
CREATE TABLE full_copy_demo (LIKE stock_demo INCLUDING ALL);
```

阿哲說：「再加上 INCLUDING ALL，建立 full_copy_demo。」

```
CREATE TABLE
```

```
SELECT 'stock_demo' AS table_name, count(*) AS rows FROM stock_demo
UNION ALL SELECT 'plain_copy_demo', count(*) FROM plain_copy_demo
UNION ALL SELECT 'full_copy_demo', count(*) FROM full_copy_demo;
```

老周說：「看看三張資料表各有幾筆。」

```
   table_name    | rows 
-----------------+------
 stock_demo      |    2
 plain_copy_demo |    0
 full_copy_demo  |    0
(3 rows)
```

淑芬說：「原表有兩筆，兩張新表都是空的。LIKE 複製的是結構，不會複製資料。」

```
SELECT table_name, column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
 AND table_name IN ('plain_copy_demo','full_copy_demo')
ORDER BY table_name DESC, ordinal_position;
```

阿哲說：「比較兩張新表的欄位。」

```
   table_name    | column_name | data_type | is_nullable | column_default 
-----------------+-------------+-----------+-------------+----------------
 plain_copy_demo | id          | integer   | NO          | 
 plain_copy_demo | item        | text      | NO          | 
 plain_copy_demo | qty         | integer   | NO          | 
 full_copy_demo  | id          | integer   | NO          | 
 full_copy_demo  | item        | text      | NO          | '未命名'::text
 full_copy_demo  | qty         | integer   | NO          | 1
(6 rows)
```

老周說：「兩張都複製了欄位名稱、資料型別和不可為空值的限制。只有 full_copy_demo 帶有預設值，品項是未命名，數量是 1。」

```
SELECT c.relname AS table_name, k.conname, pg_get_constraintdef(k.oid) AS definition
FROM pg_constraint k
JOIN pg_class c ON c.oid = k.conrelid
WHERE c.relnamespace = 'public'::regnamespace
 AND c.relname IN ('plain_copy_demo','full_copy_demo')
 AND k.contype <> 'n'
ORDER BY c.relname, k.contype, k.conname;
```

淑芬說：「查看其他限制條件，這裡先略過剛才看過的不可為空值限制。」

```
   table_name   |       conname        |    definition     
----------------+----------------------+-------------------
 full_copy_demo | stock_demo_qty_check | CHECK ((qty > 0))
 full_copy_demo | full_copy_demo_pkey  | PRIMARY KEY (id)
(2 rows)
```

阿哲說：「只有 full_copy_demo 有主鍵和數量大於 0 的檢查條件。檢查條件保留了原本的名稱 stock_demo_qty_check。」

```
SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
 AND tablename IN ('plain_copy_demo','full_copy_demo')
ORDER BY tablename, indexname;
```

老周說：「索引呢。」

```
   tablename    |        indexname        |                                     indexdef                                      
----------------+-------------------------+-----------------------------------------------------------------------------------
 full_copy_demo | full_copy_demo_item_idx | CREATE INDEX full_copy_demo_item_idx ON public.full_copy_demo USING btree (item)
 full_copy_demo | full_copy_demo_pkey     | CREATE UNIQUE INDEX full_copy_demo_pkey ON public.full_copy_demo USING btree (id)
(2 rows)
```

淑芬說：「同樣只有 full_copy_demo 有索引，一個是主鍵，一個是品項欄位的索引。」

```
INSERT INTO full_copy_demo SELECT * FROM stock_demo;
```

阿哲說：「需要資料的話，另外用 INSERT 把原表資料放進去。」

```
INSERT 0 2
```

老周說：「回覆 INSERT 0 2。」

```
INSERT INTO full_copy_demo (id) VALUES (3) RETURNING *;
```

淑芬說：「在 full_copy_demo 只填編號 3，看看預設值。」

```
 id |  item  | qty 
----+--------+-----
  3 | 未命名 |   1
(1 row)

INSERT 0 1
```

阿哲說：「品項自動填入未命名，數量自動填入 1。」

```
INSERT INTO plain_copy_demo (id, item, qty) VALUES
 (1,'紙杯',-1),(1,'糖包',5) RETURNING *;
```

老周說：「在只用 LIKE 建立的資料表放入兩筆相同編號，其中一筆數量是負數。」

```
 id | item | qty 
----+------+-----
  1 | 紙杯 |  -1
  1 | 糖包 |   5
(2 rows)

INSERT 0 2
```

淑芬說：「兩筆都寫入成功，因為這張表沒有複製主鍵和數量的檢查條件。」

```
SAVEPOINT duplicate_check;
```

阿哲說：「先設定一個儲存點，接著測試另一張表。」

```
SAVEPOINT
```

```
INSERT INTO full_copy_demo (id, item, qty) VALUES (1,'糖包',5);
```

老周說：「在 full_copy_demo 放入重複的編號 1。」

```
ERROR:  duplicate key value violates unique constraint "full_copy_demo_pkey"
DETAIL:  Key (id)=(1) already exists.
```

淑芬說：「資料庫拒絕了這筆資料，因為 full_copy_demo 的主鍵不允許重複編號。」

```
ROLLBACK TO SAVEPOINT duplicate_check;
```

阿哲說：「退回到剛才的儲存點，交易就可以繼續。」

```
ROLLBACK
```

```
SELECT * FROM full_copy_demo ORDER BY id;
```

老周說：「看看 full_copy_demo 現在的資料。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 茶包   |  28
  3 | 未命名 |   1
(3 rows)
```

淑芬說：「仍是原本複製過來的兩筆，加上編號 3 的那一筆。」

```
CREATE TABLE default_copy_demo (LIKE stock_demo INCLUDING DEFAULTS);
```

阿哲說：「再建一張表，只用 INCLUDING DEFAULTS 複製預設值。」

```
CREATE TABLE
```

```
INSERT INTO default_copy_demo (id) VALUES (1),(1) RETURNING *;
```

老周說：「在這張表放入兩筆相同的編號。」

```
 id |  item  | qty 
----+--------+-----
  1 | 未命名 |   1
  1 | 未命名 |   1
(2 rows)

INSERT 0 2
```

淑芬說：「兩筆都填入了預設的未命名和 1，但重複的編號沒有被擋下。」

```
ALTER TABLE stock_demo ADD COLUMN note text;
```

阿哲說：「回到原表，新增一個備註欄位。」

```
ALTER TABLE
```

```
SELECT table_name, string_agg(column_name, ', ' ORDER BY ordinal_position) AS columns
FROM information_schema.columns
WHERE table_schema = 'public'
 AND table_name IN ('stock_demo','plain_copy_demo','full_copy_demo','default_copy_demo')
GROUP BY table_name ORDER BY table_name;
```

老周說：「比較四張表的欄位。」

```
    table_name     |       columns       
-------------------+---------------------
 default_copy_demo | id, item, qty
 full_copy_demo    | id, item, qty
 plain_copy_demo   | id, item, qty
 stock_demo        | id, item, qty, note
(4 rows)
```

淑芬說：「只有原表多了 note。三張複製出來的資料表仍是 id、item 和 qty。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT count(*) AS remaining_demo_tables
FROM pg_tables
WHERE schemaname = 'public'
 AND tablename IN ('stock_demo','plain_copy_demo','full_copy_demo','default_copy_demo');
```

淑芬說：「確認示範資料表。」

```
 remaining_demo_tables 
-----------------------
                     0
(1 row)
```

阿哲說：「剩下 0 張，四張示範資料表都已經不在了。」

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

老周說：「只需要相同欄位時可以用 LIKE；只需要預設值可以用 INCLUDING DEFAULTS；需要預設值、檢查條件和索引，可以用 INCLUDING ALL。」

淑芬說：「資料要另外搬移。新表建立之後，就算原表新增欄位，新表也不會跟著改變。」

阿哲說：「這樣準備月底盤點表就清楚多了。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十九篇終端機畫面：用 CREATE TABLE LIKE 複製庫存表的結構](/images/posts/pg-143-create-table-like/terminal.png)
