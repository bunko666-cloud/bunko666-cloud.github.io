---
title: "用 WITH CHECK OPTION 限制透過檢視寫入的資料"
date: 2026-12-29T07:04:58+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "檢視", "WITH CHECK OPTION"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇比較 NOT IN 和 NOT EXISTS 遇到空值的結果，這一篇比較一般檢視和加上 WITH CHECK OPTION 的檢視。一般檢視可以寫入不符合條件的資料，而且寫入後看不到那一筆；加上 WITH CHECK OPTION 後，不符合條件的新增和修改都會被擋下。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[比較 NOT IN 和 NOT EXISTS 遇到空值的結果](/posts/pg-126-not-in-null/)

# 用 WITH CHECK OPTION 限制透過檢視寫入的資料

淑芬說：「如果做一個只看待出貨訂單的檢視，同事透過這個檢視寫入資料，會不會寫進已出貨的訂單。」

阿哲說：「一般的檢視擋不住。建立檢視時加上 WITH CHECK OPTION，就能要求新增或修改的資料也符合檢視的條件。」

老周說：「那我們建立兩個檢視來比較。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「還是示範用的採購目錄。」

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
CREATE TABLE order_check_demo (id integer, item text, qty integer, status text);
```

老周說：「建立訂單示範表 order_check_demo。」

```
CREATE TABLE
```

```
INSERT INTO order_check_demo VALUES
 (1,'咖啡豆',12,'待出貨'),(2,'茶包',28,'待出貨'),(3,'糖包',30,'已出貨');
```

淑芬說：「放入三筆訂單，兩筆待出貨，一筆已出貨。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3。」

```
CREATE VIEW pending_plain_demo AS
SELECT id, item, qty, status FROM order_check_demo WHERE status = '待出貨';
```

老周說：「建立一般的檢視 pending_plain_demo，只顯示待出貨的訂單。」

```
CREATE VIEW
```

```
CREATE VIEW pending_checked_demo AS
SELECT id, item, qty, status FROM order_check_demo WHERE status = '待出貨'
WITH CHECK OPTION;
```

淑芬說：「建立條件相同的第二個檢視，加上 WITH CHECK OPTION。」

```
CREATE VIEW
```

```
SELECT * FROM pending_plain_demo ORDER BY id;
```

阿哲說：「看看一般的檢視。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  1 | 咖啡豆 |  12 | 待出貨
  2 | 茶包   |  28 | 待出貨
(2 rows)
```

老周說：「有咖啡豆和茶包，都是待出貨。」

```
INSERT INTO pending_plain_demo VALUES (4,'紙杯',40,'已出貨');
```

淑芬說：「透過一般的檢視，寫入一筆已出貨的紙杯。」

```
INSERT 0 1
```

阿哲說：「回覆 INSERT 0 1，寫入成功了。」

```
SELECT * FROM pending_plain_demo ORDER BY id;
```

老周說：「再看這個檢視。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  1 | 咖啡豆 |  12 | 待出貨
  2 | 茶包   |  28 | 待出貨
(2 rows)
```

淑芬說：「還是只有咖啡豆和茶包，看不到剛才寫入的紙杯。」

```
SELECT * FROM order_check_demo ORDER BY id;
```

阿哲說：「看看原本的資料表。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  1 | 咖啡豆 |  12 | 待出貨
  2 | 茶包   |  28 | 待出貨
  3 | 糖包   |  30 | 已出貨
  4 | 紙杯   |  40 | 已出貨
(4 rows)
```

老周說：「原本的資料表裡有紙杯 40，狀態是已出貨。一般檢視只限制查詢看到的資料，不會擋下不符合條件的寫入。」

```
SAVEPOINT before_checked;
```

淑芬說：「設一個儲存點，接著試有檢查的檢視。」

```
SAVEPOINT
```

```
INSERT INTO pending_checked_demo VALUES (5,'杯蓋',6,'已出貨');
```

阿哲說：「透過有檢查的檢視，寫入一筆已出貨的杯蓋。」

```
ERROR:  new row violates check option for view "pending_checked_demo"
DETAIL:  Failing row contains (5, 杯蓋, 6, 已出貨).
```

老周說：「出現錯誤，new row violates check option for view，杯蓋這一筆被擋下來了。」

```
ROLLBACK TO SAVEPOINT before_checked;
```

淑芬說：「回到剛才的儲存點。」

```
ROLLBACK
```

```
INSERT INTO pending_checked_demo VALUES (5,'杯蓋',6,'待出貨') RETURNING *;
```

阿哲說：「把杯蓋改成待出貨，再寫入一次。」

```
 id | item | qty | status 
----+------+-----+--------
  5 | 杯蓋 |   6 | 待出貨
(1 row)

INSERT 0 1
```

老周說：「這次寫入成功，杯蓋 6，狀態是待出貨。」

```
SAVEPOINT before_update;
```

淑芬說：「再設一個儲存點。」

```
SAVEPOINT
```

```
UPDATE pending_checked_demo SET status = '已出貨' WHERE id = 1;
```

阿哲說：「透過有檢查的檢視，把咖啡豆改成已出貨。」

```
ERROR:  new row violates check option for view "pending_checked_demo"
DETAIL:  Failing row contains (1, 咖啡豆, 12, 已出貨).
```

老周說：「也出現同樣的錯誤，這次是咖啡豆。修改後的資料也必須符合檢視的條件。」

```
ROLLBACK TO SAVEPOINT before_update;
```

淑芬說：「回到修改前的儲存點。」

```
ROLLBACK
```

```
UPDATE pending_checked_demo SET qty = 15 WHERE id = 1 RETURNING *;
```

阿哲說：「只把咖啡豆的數量改成 15。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  1 | 咖啡豆 |  15 | 待出貨
(1 row)

UPDATE 1
```

老周說：「修改成功，咖啡豆變成 15，仍然是待出貨。」

```
SELECT table_name, check_option FROM information_schema.views
WHERE table_schema = 'public'
  AND table_name IN ('pending_plain_demo','pending_checked_demo')
ORDER BY table_name;
```

淑芬說：「從 information_schema.views 看兩個檢視的設定。」

```
      table_name      | check_option 
----------------------+--------------
 pending_checked_demo | CASCADED
 pending_plain_demo   | NONE
(2 rows)
```

阿哲說：「pending_checked_demo 是 CASCADED，表示這個檢視會檢查自己和底下檢視的條件。pending_plain_demo 是 NONE。」

```
SELECT * FROM order_check_demo ORDER BY id;
```

老周說：「看看原本的資料表。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  1 | 咖啡豆 |  15 | 待出貨
  2 | 茶包   |  28 | 待出貨
  3 | 糖包   |  30 | 已出貨
  4 | 紙杯   |  40 | 已出貨
  5 | 杯蓋   |   6 | 待出貨
(5 rows)
```

淑芬說：「共有五筆。咖啡豆是 15，杯蓋是待出貨，之前透過一般檢視寫入的紙杯也還在。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.order_check_demo') IS NULL AS table_removed,
       to_regclass('public.pending_plain_demo') IS NULL AS plain_removed,
       to_regclass('public.pending_checked_demo') IS NULL AS checked_removed;
```

淑芬說：「確認示範資料表和兩個檢視。」

```
 table_removed | plain_removed | checked_removed 
---------------+---------------+-----------------
 t             | t             | t
(1 row)
```

阿哲說：「三個欄位都是 t，示範用的資料表和檢視都已經不在了。」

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

老周說：「一般檢視只決定查詢時看得到哪些資料。加上 WITH CHECK OPTION 後，透過檢視新增或修改的資料也要符合條件。」

淑芬說：「這次不符合條件的新增和修改都被擋下，符合條件的杯蓋和咖啡豆則寫入成功。」

阿哲說：「如果同事會透過檢視維護資料，我會考慮加上 WITH CHECK OPTION。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十三篇終端機畫面：用 WITH CHECK OPTION 限制透過檢視寫入的資料](/images/posts/pg-127-view-check-option/terminal.png)
