---
title: "比較複合外鍵的 MATCH FULL 和 MATCH SIMPLE"
date: 2026-12-29T07:58:57+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "外鍵", "MATCH FULL"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 array_replace 更換組合商品裡的品項，這一篇比較複合外鍵的 MATCH SIMPLE 和 MATCH FULL，看看只填一個欄位時會發生什麼事。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 array_replace 更換組合商品裡的品項](/posts/pg-144-array-replace/)

# 比較複合外鍵的 MATCH FULL 和 MATCH SIMPLE

淑芬說：「送貨單要同時記錄供應商和分店，有時候只填了供應商，分店卻漏掉了。」

阿哲說：「如果這兩個欄位一起組成外鍵，可以用 MATCH FULL 或 MATCH SIMPLE 決定遇到空值時怎麼處理。」

老周說：「尚未指定分店的送貨單也要能先存下來，我們來比較看看。」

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
CREATE TABLE branch_demo (
 company text,
 branch text,
 PRIMARY KEY (company, branch)
);
```

老周說：「建立供應商分店示範表 branch_demo，用供應商和分店兩個欄位組成主鍵。」

```
CREATE TABLE
```

```
INSERT INTO branch_demo VALUES
 ('山嵐茶行','台中'),('青山紙品','台北');
```

淑芬說：「放入山嵐茶行台中店和青山紙品台北店。」

```
INSERT 0 2
```

阿哲說：「回覆 INSERT 0 2。」

```
CREATE TABLE simple_ship_demo (
 id integer PRIMARY KEY,
 company text,
 branch text,
 FOREIGN KEY (company, branch)
   REFERENCES branch_demo (company, branch) MATCH SIMPLE
);
```

老周說：「建立第一張送貨示範表，使用 MATCH SIMPLE。沒有指定時，預設就是這一種。」

```
CREATE TABLE
```

```
CREATE TABLE full_ship_demo (
 id integer PRIMARY KEY,
 company text,
 branch text,
 FOREIGN KEY (company, branch)
   REFERENCES branch_demo (company, branch) MATCH FULL
);
```

淑芬說：「建立第二張送貨示範表，改用 MATCH FULL。」

```
CREATE TABLE
```

```
INSERT INTO simple_ship_demo VALUES
 (1,'山嵐茶行','台中'),(2,NULL,NULL),(3,'山嵐茶行',NULL),(4,NULL,'台北');
```

阿哲說：「在 MATCH SIMPLE 的資料表放入四筆資料：兩欄都填、兩欄都不填，以及各自只填一欄。」

```
INSERT 0 4
```

老周說：「回覆 INSERT 0 4，四筆都寫入了。」

```
SELECT * FROM simple_ship_demo ORDER BY id;
```

淑芬說：「看看這四筆資料。」

```
 id | company  | branch 
----+----------+--------
  1 | 山嵐茶行 | 台中
  2 |          | 
  3 | 山嵐茶行 | 
  4 |          | 台北
(4 rows)
```

阿哲說：「第三筆只有山嵐茶行，第四筆只有台北，兩筆都保存下來了。」

```
INSERT INTO full_ship_demo VALUES
 (1,'山嵐茶行','台中'),(2,NULL,NULL);
```

老周說：「現在試試 MATCH FULL，先放入兩欄都填和兩欄都不填的資料。」

```
INSERT 0 2
```

淑芬說：「這兩筆都成功了。兩欄都不填時，MATCH FULL 也允許寫入。」

```
SAVEPOINT partial_check;
```

阿哲說：「設定一個儲存點，方便接著測試會被拒絕的資料。」

```
SAVEPOINT
```

```
INSERT INTO full_ship_demo VALUES (3,'山嵐茶行',NULL);
```

老周說：「在 MATCH FULL 的資料表只填山嵐茶行。」

```
ERROR:  insert or update on table "full_ship_demo" violates foreign key constraint "full_ship_demo_company_branch_fkey"
DETAIL:  MATCH FULL does not allow mixing of null and nonnull key values.
```

淑芬說：「寫入失敗，資料庫說明 MATCH FULL 不允許一部分欄位是空值、另一部分欄位有值。」

```
ROLLBACK TO SAVEPOINT partial_check;
```

阿哲說：「退回儲存點。」

```
ROLLBACK
```

```
INSERT INTO full_ship_demo VALUES (4,NULL,'台北');
```

老周說：「反過來，只填台北。」

```
ERROR:  insert or update on table "full_ship_demo" violates foreign key constraint "full_ship_demo_company_branch_fkey"
DETAIL:  MATCH FULL does not allow mixing of null and nonnull key values.
```

淑芬說：「同樣被拒絕了。」

```
ROLLBACK TO SAVEPOINT partial_check;
```

阿哲說：「再次退回儲存點。」

```
ROLLBACK
```

```
INSERT INTO simple_ship_demo VALUES (5,'山嵐茶行','台北');
```

老周說：「回到 MATCH SIMPLE，填入山嵐茶行和台北，這是一個不存在的組合。」

```
ERROR:  insert or update on table "simple_ship_demo" violates foreign key constraint "simple_ship_demo_company_branch_fkey"
DETAIL:  Key (company, branch)=(山嵐茶行, 台北) is not present in table "branch_demo".
```

淑芬說：「即使是 MATCH SIMPLE，兩欄都有值時仍會檢查，找不到這個組合就拒絕寫入。」

```
ROLLBACK TO SAVEPOINT partial_check;
```

阿哲說：「退回儲存點，繼續整理資料。」

```
ROLLBACK
```

```
SELECT id, company, branch FROM simple_ship_demo
WHERE (company IS NULL) <> (branch IS NULL)
ORDER BY id;
```

老周說：「找出 MATCH SIMPLE 資料表中只有一個欄位是空值的資料。」

```
 id | company  | branch 
----+----------+--------
  3 | 山嵐茶行 | 
  4 |          | 台北
(2 rows)
```

淑芬說：「找到第三筆和第四筆，兩欄都沒填的第二筆沒有列入。」

```
INSERT INTO full_ship_demo
SELECT id, company, '台中'
FROM simple_ship_demo
WHERE id = 3
RETURNING *;
```

阿哲說：「替第三筆補上台中，再寫入 MATCH FULL 的資料表。」

```
 id | company  | branch 
----+----------+--------
  3 | 山嵐茶行 | 台中
(1 row)

INSERT 0 1
```

老周說：「補齊之後，第三筆成功寫入。」

```
SELECT * FROM full_ship_demo ORDER BY id;
```

淑芬說：「看看 MATCH FULL 資料表最後的內容。」

```
 id | company  | branch 
----+----------+--------
  1 | 山嵐茶行 | 台中
  2 |          | 
  3 | 山嵐茶行 | 台中
(3 rows)
```

阿哲說：「共有三筆，每一筆不是兩欄都有值，就是兩欄都是空值。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.branch_demo') IS NULL
   AND to_regclass('public.simple_ship_demo') IS NULL
   AND to_regclass('public.full_ship_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，三張示範資料表都已經不在了。」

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

淑芬說：「MATCH SIMPLE 允許只填一部分，MATCH FULL 則要求外鍵的欄位全部填寫，或全部不填。」

阿哲說：「送貨單可以先保留未指定的狀態，但只要開始填，就應該把供應商和分店一起填好，所以這裡適合用 MATCH FULL。」

老周說：「如果每一筆都必須指定分店，那就要另外替欄位加上 NOT NULL。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十一篇終端機畫面：比較複合外鍵的 MATCH FULL 和 MATCH SIMPLE](/images/posts/pg-145-foreign-key-match-full/terminal.png)
