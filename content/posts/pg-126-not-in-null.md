---
title: "比較 NOT IN 和 NOT EXISTS 遇到空值的結果"
date: 2026-12-29T07:02:17+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "NOT IN", "NOT EXISTS", "NULL"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 FETCH FIRST WITH TIES 一起取出並列的資料，這一篇比較 NOT IN 和 NOT EXISTS 遇到 NULL 的結果。子查詢加入一個 NULL 後，NOT IN 沒有傳回任何資料，NOT EXISTS 仍找到港口杯行和候選名單中的空值。在子查詢排除 NULL 後，NOT IN 又找到港口杯行。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 FETCH FIRST WITH TIES 一起取出並列的資料](/posts/pg-125-fetch-with-ties/)

# 比較 NOT IN 和 NOT EXISTS 遇到空值的結果

淑芬說：「之前找還沒有進貨的供應商時，NOT IN 和 NOT EXISTS 得到的結果一樣。這兩種寫法可以隨時互換嗎。」

阿哲說：「不一定。如果資料裡有 NULL，兩種寫法可能得到不同的結果。」

老周說：「那我們用兩張示範資料表來比較。」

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
CREATE TABLE candidate_demo (id integer, supplier text);
```

老周說：「建立候選供應商的示範表 candidate_demo。」

```
CREATE TABLE
```

```
CREATE TABLE delivered_demo (id integer, supplier text);
```

淑芬說：「再建已送貨的示範表 delivered_demo。」

```
CREATE TABLE
```

```
INSERT INTO candidate_demo VALUES
 (1,'山嵐茶行'),(2,'青山紙品'),(3,'港口杯行'),(4,NULL);
```

阿哲說：「候選名單放入四筆，第四筆的供應商是 NULL。」

```
INSERT 0 4
```

```
INSERT INTO delivered_demo VALUES (1,'山嵐茶行'),(2,'青山紙品');
```

老周說：「已送貨的名單先放山嵐茶行和青山紙品。」

```
INSERT 0 2
```

```
SELECT id, supplier FROM candidate_demo ORDER BY id;
```

淑芬說：「看看候選名單。」

```
 id | supplier 
----+----------
  1 | 山嵐茶行
  2 | 青山紙品
  3 | 港口杯行
  4 | 
(4 rows)
```

阿哲說：「有山嵐茶行、青山紙品、港口杯行，以及 id 4 的空值。」

```
SELECT id, supplier FROM delivered_demo ORDER BY id;
```

老周說：「看看已送貨的名單。」

```
 id | supplier 
----+----------
  1 | 山嵐茶行
  2 | 青山紙品
(2 rows)
```

淑芬說：「只有山嵐茶行和青山紙品。」

```
SELECT id, supplier FROM candidate_demo
WHERE supplier NOT IN (SELECT supplier FROM delivered_demo)
ORDER BY id;
```

阿哲說：「用 NOT IN 找還沒送貨的供應商。」

```
 id | supplier 
----+----------
  3 | 港口杯行
(1 row)
```

老周說：「找到港口杯行。」

```
SELECT c.id, c.supplier FROM candidate_demo c
WHERE NOT EXISTS (
  SELECT 1 FROM delivered_demo d WHERE d.supplier = c.supplier
)
ORDER BY c.id;
```

淑芬說：「改用 NOT EXISTS。」

```
 id | supplier 
----+----------
  3 | 港口杯行
  4 | 
(2 rows)
```

阿哲說：「找到港口杯行，還有 id 4。候選名單裡的空值，在已送貨名單中找不到相同的供應商，所以 NOT EXISTS 會保留它。」

```
INSERT INTO delivered_demo VALUES (3,NULL);
```

老周說：「在已送貨名單加入一筆供應商是 NULL 的資料。」

```
INSERT 0 1
```

```
SELECT id, supplier FROM delivered_demo ORDER BY id;
```

淑芬說：「再看已送貨的名單。」

```
 id | supplier 
----+----------
  1 | 山嵐茶行
  2 | 青山紙品
  3 | 
(3 rows)
```

阿哲說：「現在有三筆，第三筆是空值。」

```
SELECT id, supplier FROM candidate_demo
WHERE supplier NOT IN (SELECT supplier FROM delivered_demo)
ORDER BY id;
```

老周說：「再執行一次 NOT IN。」

```
 id | supplier 
----+----------
(0 rows)
```

淑芬說：「變成 0 rows，港口杯行也不見了。」

```
SELECT c.id, c.supplier FROM candidate_demo c
WHERE NOT EXISTS (
  SELECT 1 FROM delivered_demo d WHERE d.supplier = c.supplier
)
ORDER BY c.id;
```

阿哲說：「NOT EXISTS 呢。」

```
 id | supplier 
----+----------
  3 | 港口杯行
  4 | 
(2 rows)
```

老周說：「NOT EXISTS 仍然找到港口杯行和 id 4。」

```
SELECT id, supplier,
       supplier NOT IN (SELECT supplier FROM delivered_demo) AS not_in_result
FROM candidate_demo ORDER BY id;
```

淑芬說：「把 NOT IN 的判斷結果直接列出來。」

```
 id | supplier | not_in_result 
----+----------+---------------
  1 | 山嵐茶行 | f
  2 | 青山紙品 | f
  3 | 港口杯行 | 
  4 |          | 
(4 rows)
```

阿哲說：「山嵐茶行和青山紙品是 f。港口杯行和 id 4 是空值，表示結果不明。WHERE 只保留結果為真的列，所以剛才一筆都沒有。」

```
SELECT id, supplier FROM candidate_demo
WHERE supplier NOT IN (
  SELECT supplier FROM delivered_demo WHERE supplier IS NOT NULL
)
ORDER BY id;
```

老周說：「在 NOT IN 的子查詢裡排除 NULL。」

```
 id | supplier 
----+----------
  3 | 港口杯行
(1 row)
```

淑芬說：「港口杯行又出現了。」

```
EXPLAIN (COSTS OFF)
SELECT c.id, c.supplier FROM candidate_demo c
WHERE NOT EXISTS (
  SELECT 1 FROM delivered_demo d WHERE d.supplier = c.supplier
);
```

阿哲說：「看一下 NOT EXISTS 的執行計畫。」

```
                QUERY PLAN                
------------------------------------------
 Hash Anti Join
   Hash Cond: (c.supplier = d.supplier)
   ->  Seq Scan on candidate_demo c
   ->  Hash
         ->  Seq Scan on delivered_demo d
(5 rows)
```

老周說：「計畫是 Hash Anti Join，保留左邊找不到相同供應商的資料列。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.candidate_demo') IS NULL AS candidate_removed,
       to_regclass('public.delivered_demo') IS NULL AS delivered_removed;
```

老周說：「確認兩張示範資料表。」

```
 candidate_removed | delivered_removed 
-------------------+-------------------
 t                 | t
(1 row)
```

淑芬說：「candidate_removed 和 delivered_removed 都是 t，兩張示範表已經不在了。」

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

阿哲說：「NOT IN 的子查詢裡只要有 NULL，找不到相符資料的那些列，判斷結果就會變成不明，不會被 WHERE 保留。」

老周說：「NOT EXISTS 只檢查有沒有相符的資料。候選名單本身是 NULL 的那一列，NOT EXISTS 也會保留，使用時要決定是否需要這一列。」

淑芬說：「以後要找沒有對應資料的列，我會先確認欄位裡有沒有 NULL，再選擇寫法。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十二篇終端機畫面：比較 NOT IN 和 NOT EXISTS 遇到空值的結果](/images/posts/pg-126-not-in-null/terminal.png)
