---
title: "用 RETURNING 同時取得修改前後的資料"
date: 2026-12-29T07:41:21+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "RETURNING", "變更紀錄"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇比較外鍵刪除時的 CASCADE、SET NULL 和 RESTRICT，這一篇用 RETURNING 的 old 和 new，在新增、修改、刪除資料，以及發生衝突而改為更新時，同時取得變更前後的內容，並把變更寫入紀錄表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[比較外鍵刪除時的 CASCADE、SET NULL 和 RESTRICT](/posts/pg-138-foreign-key-on-delete/)

# 用 RETURNING 同時取得修改前後的資料

淑芬說：「修改庫存時，我想在同一句裡看到修改前和修改後的數量。」

阿哲說：「RETURNING 裡可以用 old 代表變更前的資料，用 new 代表變更後的資料。PostgreSQL 從 18 版開始支援這種寫法。」

老周說：「那我們用庫存資料來試。」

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
CREATE TABLE stock_return_demo (item text PRIMARY KEY, qty integer);
```

老周說：「建立庫存示範表 stock_return_demo。」

```
CREATE TABLE
```

```
INSERT INTO stock_return_demo VALUES ('咖啡豆',12),('茶包',28)
RETURNING old.item AS old_item, old.qty AS old_qty,
          new.item AS new_item, new.qty AS new_qty;
```

淑芬說：「新增咖啡豆和茶包，並傳回新增前後的資料。」

```
 old_item | old_qty | new_item | new_qty 
----------+---------+----------+---------
          |         | 咖啡豆   |      12
          |         | 茶包     |      28
(2 rows)

INSERT 0 2
```

阿哲說：「old 的兩欄都是空值，new 則是咖啡豆 12 和茶包 28。新增之前原本沒有這兩筆。」

```
UPDATE stock_return_demo SET qty = qty + 5
RETURNING old.item AS item, old.qty AS old_qty, new.qty AS new_qty,
          new.qty - old.qty AS changed;
```

老周說：「把兩種庫存各加 5，並計算差額。」

```
  item  | old_qty | new_qty | changed 
--------+---------+---------+---------
 咖啡豆 |      12 |      17 |       5
 茶包   |      28 |      33 |       5
(2 rows)

UPDATE 2
```

淑芬說：「咖啡豆從 12 變成 17，茶包從 28 變成 33，差額都是 5。」

```
INSERT INTO stock_return_demo VALUES ('咖啡豆',3),('紙杯',40)
ON CONFLICT (item) DO UPDATE
SET qty = stock_return_demo.qty + EXCLUDED.qty
RETURNING coalesce(new.item, old.item) AS item,
          old.qty AS old_qty, new.qty AS new_qty;
```

阿哲說：「再新增咖啡豆和紙杯。如果品項已存在，就把數量加上去。」

```
  item  | old_qty | new_qty 
--------+---------+---------
 咖啡豆 |      17 |      20
 紙杯   |         |      40
(2 rows)

INSERT 0 2
```

老周說：「咖啡豆原本是 17，變成 20。紙杯是新加入的，所以 old_qty 是空值，new_qty 是 40。」

```
DELETE FROM stock_return_demo WHERE item = '茶包'
RETURNING old.item AS old_item, old.qty AS old_qty,
          new.item AS new_item, new.qty AS new_qty;
```

淑芬說：「刪除茶包。」

```
 old_item | old_qty | new_item | new_qty 
----------+---------+----------+---------
 茶包     |      33 |          |        
(1 row)

DELETE 1
```

阿哲說：「old 顯示刪除前的茶包 33，new 的兩欄都是空值。」

```
UPDATE stock_return_demo SET qty = NULL WHERE item = '紙杯'
RETURNING WITH (OLD AS before_row, NEW AS after_row)
 before_row.qty AS old_qty,
 after_row.qty AS new_qty,
 after_row.qty - before_row.qty AS changed;
```

老周說：「把紙杯的數量改成空值，這次用 RETURNING WITH 替 old 和 new 取別名。」

```
 old_qty | new_qty | changed 
---------+---------+---------
      40 |         |        
(1 row)

UPDATE 1
```

淑芬說：「紙杯從 40 變成空值，兩者相減也是空值。這次紙杯這一列還在，只是數量改成了空值。」

```
CREATE TABLE stock_return_log_demo (item text, old_qty integer, new_qty integer);
```

阿哲說：「建立紀錄示範表。」

```
CREATE TABLE
```

```
WITH changed AS (
 UPDATE stock_return_demo SET qty = 25 WHERE item = '咖啡豆'
 RETURNING new.item, old.qty AS old_qty, new.qty AS new_qty
)
INSERT INTO stock_return_log_demo
SELECT * FROM changed
RETURNING *;
```

老周說：「把咖啡豆改成 25，並在同一句裡寫入變更紀錄。」

```
  item  | old_qty | new_qty 
--------+---------+---------
 咖啡豆 |      20 |      25
(1 row)

INSERT 0 1
```

淑芬說：「紀錄表存下咖啡豆從 20 改成 25。」

```
SELECT * FROM stock_return_demo ORDER BY item;
```

阿哲說：「看看現在的庫存。」

```
  item  | qty 
--------+-----
 咖啡豆 |  25
 紙杯   |    
(2 rows)
```

老周說：「咖啡豆是 25，紙杯的數量是空值。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.stock_return_demo') IS NULL AS stock_removed,
 to_regclass('public.stock_return_log_demo') IS NULL AS log_removed;
```

老周說：「確認兩張示範資料表。」

```
 stock_removed | log_removed 
---------------+-------------
 t             | t
(1 row)
```

淑芬說：「兩個欄位都是 t，示範資料表已經不在了。」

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

阿哲說：「RETURNING 搭配 old 和 new，可以在變更資料時直接比較前後內容。」

老周說：「這次新增時 old 是空值，刪除時 new 是空值，修改時兩邊都能取到資料。」

淑芬說：「需要保留變更紀錄時，也可以把這些結果寫進另一張表。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十五篇終端機畫面：用 RETURNING 同時取得修改前後的資料](/images/posts/pg-139-returning-old-new/terminal.png)
