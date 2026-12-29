---
title: "用 IS TRUE、IS FALSE 和 IS UNKNOWN 區分供應商回覆"
date: 2026-12-29T08:42:33+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "布林值", "IS TRUE", "IS FALSE", "IS UNKNOWN"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 make_time 和 make_timestamp 組合供應商送貨時間，這一篇用 IS TRUE、IS FALSE 和 IS UNKNOWN 區分已確認、無法送貨和尚未回覆的供應商，並比較不等於 true 和 IS NOT TRUE 的差別。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 make_time 和 make_timestamp 組合供應商送貨時間](/posts/pg-159-make-time-timestamp/)

# 用 IS TRUE、IS FALSE 和 IS UNKNOWN 區分供應商回覆

淑芬說：「供應商有的確認送貨，有的回覆無法送貨，還有的沒有回覆，不要把沒有回覆的當成拒絕。」

阿哲說：「布林值可以是 true、false，也可以是空值。IS TRUE、IS FALSE 和 IS UNKNOWN 可以分開判斷這三種情況。」

老周說：「我們用幾筆示範回覆試試看。」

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
CREATE TABLE confirm_demo (
 id integer PRIMARY KEY,
 supplier text,
 confirmed boolean
);
```

老周說：「建立送貨確認示範表，用布林值記錄供應商的回覆。」

```
CREATE TABLE
```

```
INSERT INTO confirm_demo VALUES
 (1,'山嵐茶行',true),
 (2,'青山紙品',false),
 (3,'港口杯行',NULL),
 (4,'新供應商',NULL),
 (5,'沿海茶行',true);
```

淑芬說：「放入五筆示範資料，港口杯行和新供應商尚未回覆，記為 NULL。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT id, supplier, confirmed,
 confirmed IS TRUE AS is_true,
 confirmed IS FALSE AS is_false,
 confirmed IS UNKNOWN AS is_unknown
FROM confirm_demo ORDER BY id;
```

老周說：「同時檢查每一筆的三種判斷結果。」

```
 id | supplier | confirmed | is_true | is_false | is_unknown 
----+----------+-----------+---------+----------+------------
  1 | 山嵐茶行 | t         | t       | f        | f
  2 | 青山紙品 | f         | f       | t        | f
  3 | 港口杯行 |           | f       | f        | t
  4 | 新供應商 |           | f       | f        | t
  5 | 沿海茶行 | t         | t       | f        | f
(5 rows)
```

淑芬說：「每一筆只有一項是 t。港口杯行和新供應商的空值，只有 IS UNKNOWN 是 t。」

```
SELECT id, supplier, confirmed
FROM confirm_demo
WHERE confirmed <> true
ORDER BY id;
```

阿哲說：「先用不等於 true 找出資料。」

```
 id | supplier | confirmed 
----+----------+-----------
  2 | 青山紙品 | f
(1 row)
```

老周說：「只有青山紙品。空值和 true 比較時，結果不是真，所以 WHERE 不會保留這兩筆尚未回覆的資料。」

```
SELECT id, supplier, confirmed
FROM confirm_demo
WHERE confirmed IS NOT TRUE
ORDER BY id;
```

淑芬說：「改用 IS NOT TRUE，找出所有不是真的資料。」

```
 id | supplier | confirmed 
----+----------+-----------
  2 | 青山紙品 | f
  3 | 港口杯行 | 
  4 | 新供應商 | 
(3 rows)
```

阿哲說：「這次有三筆，除了青山紙品，還包括尚未回覆的港口杯行和新供應商。」

```
SELECT count(*) FILTER (WHERE confirmed IS TRUE) AS confirmed,
 count(*) FILTER (WHERE confirmed IS FALSE) AS declined,
 count(*) FILTER (WHERE confirmed IS UNKNOWN) AS unknown
FROM confirm_demo;
```

老周說：「分別統計三種回覆的數量。」

```
 confirmed | declined | unknown 
-----------+----------+---------
         2 |        1 |       2
(1 row)
```

淑芬說：「已確認的有兩家，無法送貨的有一家，尚未回覆的有兩家。」

```
UPDATE confirm_demo
SET confirmed = true
WHERE id = 3 AND confirmed IS UNKNOWN
RETURNING id, supplier, confirmed;
```

阿哲說：「港口杯行剛回覆可以送貨，把它從未知狀態更新為 true。」

```
 id | supplier | confirmed 
----+----------+-----------
  3 | 港口杯行 | t
(1 row)

UPDATE 1
```

老周說：「港口杯行已更新為 t。」

```
SELECT id, supplier,
 CASE
   WHEN confirmed IS TRUE THEN '已確認送貨'
   WHEN confirmed IS FALSE THEN '無法送貨'
   WHEN confirmed IS UNKNOWN THEN '等待回覆'
 END AS status
FROM confirm_demo ORDER BY id;
```

淑芬說：「用 CASE 把回覆轉成容易閱讀的狀態。」

```
 id | supplier |   status   
----+----------+------------
  1 | 山嵐茶行 | 已確認送貨
  2 | 青山紙品 | 無法送貨
  3 | 港口杯行 | 已確認送貨
  4 | 新供應商 | 等待回覆
  5 | 沿海茶行 | 已確認送貨
(5 rows)
```

阿哲說：「山嵐茶行、港口杯行和沿海茶行已確認送貨，青山紙品無法送貨，新供應商仍在等待回覆。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.confirm_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，示範資料表已經不在了。」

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

淑芬說：「這樣就能分清楚哪些供應商需要改找其他來源，哪些只需要再聯絡一次。」

阿哲說：「要找全部尚未確認的供應商時，可以用 IS NOT TRUE，這樣也會包含還沒回覆的資料。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十六篇終端機畫面：用 IS TRUE、IS FALSE 和 IS UNKNOWN 區分供應商回覆](/images/posts/pg-160-boolean-true-false-unknown/terminal.png)
