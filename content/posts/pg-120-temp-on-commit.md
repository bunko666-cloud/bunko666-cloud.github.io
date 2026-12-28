---
title: "用 ON COMMIT 決定暫存表在提交後留下什麼"
date: 2026-12-29T06:45:23+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "暫存表", "ON COMMIT"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 MATERIALIZED 決定 WITH 查詢要不要先存結果，這一篇比較暫存表的三種 ON COMMIT 設定。提交前三張暫存表各有兩筆；提交後，PRESERVE ROWS 保留資料，DELETE ROWS 只保留空的暫存表，DROP 刪除整張暫存表。接著再用清空的暫存表寫入資料，並查看 ROLLBACK 的結果。最後刪除剩下的暫存表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 MATERIALIZED 決定 WITH 查詢要不要先存結果](/posts/pg-119-cte-materialized/)

# 用 ON COMMIT 決定暫存表在提交後留下什麼

淑芬說：「之前用暫存表放中間結果，同一個連線裡，暫存表會一直留著。如果交易結束後就不需要了，可以讓資料庫自動清掉嗎。」

阿哲說：「可以。建立暫存表時加上 ON COMMIT，就能決定提交交易後要保留資料、只刪除資料，還是刪除整張表。」

老周說：「那我們三種都試一次。」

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

阿哲說：「開始一個交易。」

```
BEGIN
```

```
CREATE TEMP TABLE temp_keep_demo (item text, qty integer) ON COMMIT PRESERVE ROWS;
```

老周說：「建立第一張暫存表，ON COMMIT PRESERVE ROWS 表示提交後保留資料，這也是預設方式。」

```
CREATE TABLE
```

```
CREATE TEMP TABLE temp_clear_demo (item text, qty integer) ON COMMIT DELETE ROWS;
```

淑芬說：「第二張用 ON COMMIT DELETE ROWS，提交後刪除資料，但保留暫存表。」

```
CREATE TABLE
```

```
CREATE TEMP TABLE temp_drop_demo (item text, qty integer) ON COMMIT DROP;
```

阿哲說：「第三張用 ON COMMIT DROP，提交後連暫存表一起刪除。」

```
CREATE TABLE
```

```
INSERT INTO temp_keep_demo VALUES ('咖啡豆',12),('茶包',28);
```

老周說：「在第一張暫存表放入咖啡豆和茶包。」

```
INSERT 0 2
```

```
INSERT INTO temp_clear_demo SELECT item, qty FROM temp_keep_demo;
```

淑芬說：「把同樣的資料放進第二張。」

```
INSERT 0 2
```

```
INSERT INTO temp_drop_demo SELECT item, qty FROM temp_keep_demo;
```

阿哲說：「第三張也放一樣的資料。」

```
INSERT 0 2
```

```
SELECT (SELECT count(*) FROM temp_keep_demo) AS keep_rows,
       (SELECT count(*) FROM temp_clear_demo) AS clear_rows,
       (SELECT count(*) FROM temp_drop_demo) AS drop_rows;
```

老周說：「提交前數一下三張表。」

```
 keep_rows | clear_rows | drop_rows 
-----------+------------+-----------
         2 |          2 |         2
(1 row)
```

淑芬說：「三張表各有 2 筆。」

```
COMMIT;
```

阿哲說：「提交這個交易。」

```
COMMIT
```

老周說：「回覆 COMMIT。」

```
SELECT item, qty FROM temp_keep_demo ORDER BY qty;
```

淑芬說：「看第一張暫存表。」

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 茶包   |  28
(2 rows)
```

阿哲說：「咖啡豆 12 和茶包 28 都還在。」

```
SELECT item, qty FROM temp_clear_demo ORDER BY qty;
```

老周說：「看第二張。」

```
 item | qty 
------+-----
(0 rows)
```

淑芬說：「查詢成功，但結果是 0 rows。暫存表還在，資料已經清掉了。」

```
SELECT to_regclass('pg_temp.temp_drop_demo') IS NULL AS drop_removed;
```

阿哲說：「第三張呢。」

```
 drop_removed 
--------------
 t
(1 row)
```

老周說：「drop_removed 是 t，第三張暫存表已經不存在了。」

```
BEGIN;
```

淑芬說：「開始第二個交易。」

```
BEGIN
```

```
INSERT INTO temp_clear_demo VALUES ('糖包',30) RETURNING item, qty;
```

阿哲說：「在第二張暫存表再放一筆糖包。」

```
 item | qty 
------+-----
 糖包 |  30
(1 row)

INSERT 0 1
```

老周說：「寫入了糖包 30，清空後的暫存表還能繼續使用。」

```
INSERT INTO temp_keep_demo VALUES ('紙杯',40) RETURNING item, qty;
```

淑芬說：「在第一張再放一筆紙杯。」

```
 item | qty 
------+-----
 紙杯 |  40
(1 row)

INSERT 0 1
```

阿哲說：「寫入了紙杯 40。」

```
ROLLBACK;
```

老周說：「這次退回交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT item, qty FROM temp_keep_demo ORDER BY qty;
```

阿哲說：「看第一張暫存表。」

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 茶包   |  28
(2 rows)
```

老周說：「還是咖啡豆和茶包，剛才的紙杯退回了。」

```
SELECT item, qty FROM temp_clear_demo ORDER BY qty;
```

淑芬說：「第二張呢。」

```
 item | qty 
------+-----
(0 rows)
```

阿哲說：「也是 0 rows。」

```
BEGIN;
```

老周說：「再開始一個交易。」

```
BEGIN
```

```
INSERT INTO temp_clear_demo VALUES ('攪拌棒',80) RETURNING item, qty;
```

淑芬說：「在第二張暫存表放入攪拌棒。」

```
  item  | qty 
--------+-----
 攪拌棒 |  80
(1 row)

INSERT 0 1
```

阿哲說：「寫入了攪拌棒 80。」

```
COMMIT;
```

老周說：「提交。」

```
COMMIT
```

```
SELECT count(*) AS clear_rows FROM temp_clear_demo;
```

淑芬說：「再數一次第二張暫存表。」

```
 clear_rows 
------------
          0
(1 row)
```

阿哲說：「clear_rows 是 0，提交後資料又清掉了。」

```
DROP TABLE temp_keep_demo, temp_clear_demo;
```

老周說：「示範結束，刪除剩下的兩張暫存表。」

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

```
SELECT to_regclass('pg_temp.temp_keep_demo') IS NULL AS keep_removed,
       to_regclass('pg_temp.temp_clear_demo') IS NULL AS clear_removed,
       to_regclass('pg_temp.temp_drop_demo') IS NULL AS drop_removed;
```

阿哲說：「確認三張暫存表。」

```
 keep_removed | clear_removed | drop_removed 
--------------+---------------+--------------
 t            | t             | t
(1 row)
```

老周說：「三個欄位都是 t，三張暫存表都已經不在了。」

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

淑芬說：「PRESERVE ROWS 保留資料，DELETE ROWS 保留空表，DROP 刪除整張暫存表。」

阿哲說：「用 DELETE ROWS 的暫存表，提交後還能在下一個交易繼續寫入。」

老周說：「如果只在一個交易裡使用中間結果，我會用 ON COMMIT DROP；要重複使用同一張空表，就用 ON COMMIT DELETE ROWS。今天的暫存表都已經刪除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百三十六篇終端機畫面：用 ON COMMIT 決定暫存表在提交後留下什麼](/images/posts/pg-120-temp-on-commit/terminal.png)
