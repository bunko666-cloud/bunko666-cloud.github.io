---
title: "在 WITH 裡寫入資料並搬移已出貨的訂單"
date: 2026-12-29T07:30:41+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "WITH", "RETURNING"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 to_char 調整數字和日期時間的顯示格式，這一篇在 WITH 裡新增、修改和刪除資料，用 RETURNING 把結果交給同一句中的其他步驟，也看看其中一步失敗時會發生什麼。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 to_char 調整數字和日期時間的顯示格式](/posts/pg-134-to-char-formatting/)

# 在 WITH 裡寫入資料並搬移已出貨的訂單

淑芬說：「已出貨的訂單要搬到封存表，我想用一句完成刪除和寫入。」

阿哲說：「WITH 裡也可以放 INSERT、UPDATE 和 DELETE。搭配 RETURNING，就能把改過的資料交給同一句裡的其他部分。」

老周說：「如果其中一步失敗，前面刪掉的資料怎麼辦，也一起看看。」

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
CREATE TABLE order_move_demo (id integer, item text, qty integer, status text);
```

老周說：「建立訂單示範表 order_move_demo。」

```
CREATE TABLE
```

```
CREATE TABLE archive_move_demo (id integer, item text, qty integer CHECK (qty <= 50));
```

淑芬說：「建立封存示範表 archive_move_demo，這裡為了示範，只允許數量小於或等於 50 的資料。」

```
CREATE TABLE
```

```
INSERT INTO order_move_demo VALUES
 (1,'咖啡豆',12,'已出貨'),(2,'茶包',28,'待出貨'),(3,'攪拌棒',80,'待出貨');
```

阿哲說：「放入咖啡豆、茶包和攪拌棒三筆訂單。」

```
INSERT 0 3
```

```
WITH added AS (
 INSERT INTO order_move_demo VALUES
  (4,'紙杯',40,'已出貨'),(5,'糖包',30,'待出貨')
 RETURNING id, item, qty
)
SELECT count(*) AS added_count, sum(qty) AS added_qty FROM added;
```

老周說：「在 WITH 裡新增紙杯和糖包，再用外面的查詢計算新增的資料。」

```
 added_count | added_qty 
-------------+-----------
           2 |        70
(1 row)
```

淑芬說：「新增了兩筆，數量合計 70。」

```
WITH changed AS (
 UPDATE order_move_demo SET status = '已出貨'
 WHERE id = 2
 RETURNING id, item, status
)
SELECT c.id, c.item, o.status AS snapshot_status, c.status AS returned_status
FROM changed c JOIN order_move_demo o ON o.id = c.id;
```

阿哲說：「在 WITH 裡把茶包改成已出貨，同時讀取原本的訂單表。」

```
 id | item | snapshot_status | returned_status 
----+------+-----------------+-----------------
  2 | 茶包 | 待出貨          | 已出貨
(1 row)
```

老周說：「從原本訂單表讀到的 snapshot_status 仍是待出貨，RETURNING 傳回的是已出貨。同一句裡直接讀取資料表，看到的是這一句開始前的資料，所以要取得修改結果，應使用 RETURNING。」

```
SELECT * FROM order_move_demo ORDER BY id;
```

淑芬說：「用下一句看看訂單表。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  1 | 咖啡豆 |  12 | 已出貨
  2 | 茶包   |  28 | 已出貨
  3 | 攪拌棒 |  80 | 待出貨
  4 | 紙杯   |  40 | 已出貨
  5 | 糖包   |  30 | 待出貨
(5 rows)
```

阿哲說：「茶包已經是已出貨，共有五筆訂單。」

```
WITH moved AS (
 DELETE FROM order_move_demo WHERE status = '已出貨'
 RETURNING id, item, qty
), archived AS (
 INSERT INTO archive_move_demo (id, item, qty)
 SELECT id, item, qty FROM moved
 RETURNING id
)
SELECT * FROM moved ORDER BY id;
```

老周說：「刪除已出貨的訂單，並把刪除的資料寫入封存表。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 茶包   |  28
  4 | 紙杯   |  40
(3 rows)
```

淑芬說：「移出了咖啡豆、茶包和紙杯。最後的查詢只讀取 moved，但 archived 裡的 INSERT 也會執行。」

```
SELECT * FROM archive_move_demo ORDER BY id;
```

阿哲說：「看看封存表。」

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 茶包   |  28
  4 | 紙杯   |  40
(3 rows)
```

老周說：「封存表裡也有這三筆。」

```
UPDATE order_move_demo SET status = '已出貨' WHERE id = 3;
```

淑芬說：「把攪拌棒也改成已出貨。」

```
UPDATE 1
```

```
SAVEPOINT before_failed_move;
```

阿哲說：「設一個儲存點。」

```
SAVEPOINT
```

```
WITH moved AS (
 DELETE FROM order_move_demo WHERE id = 3
 RETURNING id, item, qty
)
INSERT INTO archive_move_demo SELECT * FROM moved;
```

老周說：「試著把攪拌棒搬到封存表。」

```
ERROR:  new row for relation "archive_move_demo" violates check constraint "archive_move_demo_qty_check"
DETAIL:  Failing row contains (3, 攪拌棒, 80).
```

淑芬說：「出現錯誤，攪拌棒的數量是 80，不符合封存表小於或等於 50 的限制。」

```
ROLLBACK TO SAVEPOINT before_failed_move;
```

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK
```

```
SELECT * FROM order_move_demo ORDER BY id;
```

老周說：「看看訂單表。」

```
 id |  item  | qty | status 
----+--------+-----+--------
  3 | 攪拌棒 |  80 | 已出貨
  5 | 糖包   |  30 | 待出貨
(2 rows)
```

淑芬說：「攪拌棒還在，糖包也還在。寫入封存表失敗時，同一句裡的刪除也一起取消了。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.order_move_demo') IS NULL AS order_removed,
 to_regclass('public.archive_move_demo') IS NULL AS archive_removed;
```

淑芬說：「確認兩張示範資料表。」

```
 order_removed | archive_removed 
---------------+-----------------
 t             | t
(1 row)
```

阿哲說：「兩個欄位都是 t，示範資料表已經不在了。」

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

老周說：「在 WITH 裡寫入資料後，可以用 RETURNING 把這些資料交給下一步。」

淑芬說：「這次三筆已出貨的訂單用一句就搬到了封存表，攪拌棒那一句失敗時則沒有被刪除。」

阿哲說：「同一句裡要讀取剛修改的資料，記得從寫入步驟的 RETURNING 取得。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十一篇終端機畫面：在 WITH 裡寫入資料並搬移已出貨的訂單](/images/posts/pg-135-writable-cte/terminal.png)
