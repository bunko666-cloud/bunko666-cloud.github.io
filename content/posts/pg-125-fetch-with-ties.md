---
title: "用 FETCH FIRST WITH TIES 一起取出並列的資料"
date: 2026-12-29T06:59:24+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "FETCH FIRST", "WITH TIES"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 WITH ORDINALITY 保留展開資料的順序，這一篇用 FETCH FIRST WITH TIES 一起取出排序並列的資料。比較 ROWS ONLY 和 WITH TIES，說明多加一個排序欄位會改變並列的判斷，並示範 OFFSET、每家供應商各自取前幾名，以及由小到大排序。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 WITH ORDINALITY 保留展開資料的順序](/posts/pg-124-with-ordinality/)

# 用 FETCH FIRST WITH TIES 一起取出並列的資料

淑芬說：「我想看數量排前面的品項，如果有幾個品項數量一樣，希望把它們都列出來。」

阿哲說：「可以用 FETCH FIRST 搭配 WITH TIES。它會把和最後一列排序相同的資料一起取出來。」

老周說：「這樣就不會只留下其中一筆，漏掉其他相同數量的品項。」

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
CREATE TABLE ties_demo (id integer, item text, supplier text, qty integer);
```

老周說：「建立示範資料表 ties_demo。」

```
CREATE TABLE
```

```
INSERT INTO ties_demo VALUES
 (1,'咖啡豆','山嵐茶行',50),(2,'茶包','山嵐茶行',40),
 (3,'糖包','青山紙品',40),(4,'紙杯','青山紙品',40),
 (5,'杯蓋','港口杯行',30),(6,'吸管','港口杯行',20);
```

淑芬說：「放入六筆資料，其中三筆數量都是 40。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6。」

```
SELECT id, item, supplier, qty FROM ties_demo ORDER BY qty DESC, id;
```

老周說：「依數量由大到小列出。」

```
 id |  item  | supplier | qty 
----+--------+----------+-----
  1 | 咖啡豆 | 山嵐茶行 |  50
  2 | 茶包   | 山嵐茶行 |  40
  3 | 糖包   | 青山紙品 |  40
  4 | 紙杯   | 青山紙品 |  40
  5 | 杯蓋   | 港口杯行 |  30
  6 | 吸管   | 港口杯行 |  20
(6 rows)
```

淑芬說：「咖啡豆是 50，茶包、糖包、紙杯都是 40，杯蓋是 30，吸管是 20。」

```
SELECT id, item, supplier, qty FROM ties_demo
ORDER BY qty DESC, id
FETCH FIRST 2 ROWS ONLY;
```

阿哲說：「先用 FETCH FIRST 2 ROWS ONLY，只取前兩列。」

```
 id |  item  | supplier | qty 
----+--------+----------+-----
  1 | 咖啡豆 | 山嵐茶行 |  50
  2 | 茶包   | 山嵐茶行 |  40
(2 rows)
```

老周說：「只有咖啡豆和茶包。同樣是 40 的糖包和紙杯沒有出現。」

```
SELECT id, item, supplier, qty FROM ties_demo
ORDER BY qty DESC
FETCH FIRST 2 ROWS WITH TIES;
```

淑芬說：「改成 WITH TIES，而且只依數量排序。」

```
 id |  item  | supplier | qty 
----+--------+----------+-----
  1 | 咖啡豆 | 山嵐茶行 |  50
  2 | 茶包   | 山嵐茶行 |  40
  3 | 糖包   | 青山紙品 |  40
  4 | 紙杯   | 青山紙品 |  40
(4 rows)
```

阿哲說：「這次有四列。第二列的數量是 40，後面同樣是 40 的糖包和紙杯也一起取出來了。」

```
SELECT id, item, supplier, qty FROM ties_demo
ORDER BY qty DESC, id
FETCH FIRST 2 ROWS WITH TIES;
```

老周說：「如果排序再加上 id 呢。」

```
 id |  item  | supplier | qty 
----+--------+----------+-----
  1 | 咖啡豆 | 山嵐茶行 |  50
  2 | 茶包   | 山嵐茶行 |  40
(2 rows)
```

淑芬說：「又只剩兩列。WITH TIES 會比較 ORDER BY 裡的所有欄位，茶包和糖包的 id 不同，所以不算並列。」

```
SELECT id, item, supplier, qty FROM ties_demo
ORDER BY qty DESC
FETCH FIRST 5 ROWS WITH TIES;
```

阿哲說：「改成取前五列，只依數量排序。」

```
 id |  item  | supplier | qty 
----+--------+----------+-----
  1 | 咖啡豆 | 山嵐茶行 |  50
  2 | 茶包   | 山嵐茶行 |  40
  3 | 糖包   | 青山紙品 |  40
  4 | 紙杯   | 青山紙品 |  40
  5 | 杯蓋   | 港口杯行 |  30
(5 rows)
```

老周說：「剛好五列。第五列杯蓋是 30，後面的吸管是 20，沒有並列的資料。」

```
SELECT id, item, supplier, qty FROM ties_demo
ORDER BY qty DESC
OFFSET 1 ROW FETCH FIRST 1 ROW WITH TIES;
```

淑芬說：「用 OFFSET 跳過第一列，再取一列和它並列的資料。」

```
 id | item | supplier | qty 
----+------+----------+-----
  2 | 茶包 | 山嵐茶行 |  40
  3 | 糖包 | 青山紙品 |  40
  4 | 紙杯 | 青山紙品 |  40
(3 rows)
```

阿哲說：「跳過咖啡豆後，取出茶包、糖包和紙杯，三筆都是 40。」

```
SELECT s.supplier, t.item, t.qty
FROM (SELECT DISTINCT supplier FROM ties_demo) s
CROSS JOIN LATERAL (
  SELECT d.item, d.qty FROM ties_demo d
  WHERE d.supplier = s.supplier
  ORDER BY d.qty DESC
  FETCH FIRST 1 ROW WITH TIES
) t
ORDER BY s.supplier, t.item;
```

老周說：「用 LATERAL 替每家供應商取出數量最多的品項。」

```
 supplier |  item  | qty 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |  50
 港口杯行 | 杯蓋   |  30
 青山紙品 | 糖包   |  40
 青山紙品 | 紙杯   |  40
(4 rows)
```

淑芬說：「山嵐茶行是咖啡豆，港口杯行是杯蓋。青山紙品的糖包和紙杯都是 40，所以兩筆都取出來了。」

```
UPDATE ties_demo SET qty = 30 WHERE id = 6;
```

阿哲說：「把吸管的數量改成 30。」

```
UPDATE 1
```

老周說：「回覆 UPDATE 1。」

```
SELECT id, item, supplier, qty FROM ties_demo
ORDER BY qty ASC
FETCH FIRST 1 ROW WITH TIES;
```

淑芬說：「由小到大排序，取數量最少的資料。」

```
 id | item | supplier | qty 
----+------+----------+-----
  5 | 杯蓋 | 港口杯行 |  30
  6 | 吸管 | 港口杯行 |  30
(2 rows)
```

阿哲說：「杯蓋和吸管都是 30，兩筆一起取出來了。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.ties_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「demo_removed 是 t，示範資料表已經不在了。」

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

淑芬說：「FETCH FIRST 2 ROWS ONLY 只取兩列，WITH TIES 則一起取出並列的資料，這次得到四列。」

阿哲說：「是否並列要看 ORDER BY 的所有欄位，所以想保留同數量的資料時，不要再加上其他排序欄位。」

老周說：「以後做排名時，我會先確認並列的資料要不要一起保留。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十一篇終端機畫面：用 FETCH FIRST WITH TIES 一起取出並列的資料](/images/posts/pg-125-fetch-with-ties/terminal.png)
