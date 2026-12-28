---
title: "用 array_replace 更換組合商品裡的品項"
date: 2026-12-29T07:56:22+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "陣列", "array_replace"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 CREATE TABLE LIKE 複製庫存表的結構，這一篇用 array_replace 更換組合商品陣列中的品項，處理空值，並比較 array_remove 和文字用的 replace。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 CREATE TABLE LIKE 複製庫存表的結構](/posts/pg-143-create-table-like/)

# 用 array_replace 更換組合商品裡的品項

淑芬說：「店裡要把組合商品中的紙杯換成環保杯，清單是用陣列記錄的，要怎麼一次改好？」

阿哲說：「可以用 array_replace，把陣列中每個相同的元素換成另一個值。」

老周說：「有些清單還缺少品項，我們一起看看。」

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
CREATE TABLE bundle_demo (id integer PRIMARY KEY, bundle text, items text[]);
```

老周說：「建立組合商品示範表 bundle_demo，items 欄位存放文字陣列。」

```
CREATE TABLE
```

```
INSERT INTO bundle_demo VALUES
 (1,'早茶組',ARRAY['紙杯','糖包','紙杯']),
 (2,'午茶組',ARRAY['茶包',NULL,'紙杯']),
 (3,'空禮盒',ARRAY[]::text[]),
 (4,'未建清單',NULL);
```

淑芬說：「放入四筆資料。早茶組有兩個紙杯，午茶組中間少了一個品項，另外還有一個空陣列和一筆沒有清單的資料。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT * FROM bundle_demo ORDER BY id;
```

老周說：「先看原始資料。」

```
 id |  bundle  |      items       
----+----------+------------------
  1 | 早茶組   | {紙杯,糖包,紙杯}
  2 | 午茶組   | {茶包,NULL,紙杯}
  3 | 空禮盒   | {}
  4 | 未建清單 | 
(4 rows)
```

淑芬說：「空禮盒顯示的是空的大括號，未建清單則是空白。」

```
SELECT id, bundle, items,
 array_replace(items, '紙杯', '環保杯') AS replaced
FROM bundle_demo ORDER BY id;
```

阿哲說：「用 array_replace 把紙杯換成環保杯。」

```
 id |  bundle  |      items       |       replaced       
----+----------+------------------+----------------------
  1 | 早茶組   | {紙杯,糖包,紙杯} | {環保杯,糖包,環保杯}
  2 | 午茶組   | {茶包,NULL,紙杯} | {茶包,NULL,環保杯}
  3 | 空禮盒   | {}               | {}
  4 | 未建清單 |                  | 
(4 rows)
```

老周說：「早茶組的兩個紙杯都換掉了，位置沒有變。午茶組中的空值也保留著。空陣列和沒有清單的資料維持原樣。這次只用 SELECT，所以資料表裡的 items 還沒有改變。」

```
SELECT id,
 array_replace(items, NULL, '攪拌棒') AS fill_null,
 array_replace(items, '紙杯', NULL) AS remove_to_null,
 array_remove(items, '紙杯') AS removed
FROM bundle_demo ORDER BY id;
```

淑芬說：「比較幾種處理方式：補上空值、把紙杯改成空值，以及直接移除紙杯。」

```
 id |     fill_null      |  remove_to_null  |   removed   
----+--------------------+------------------+-------------
  1 | {紙杯,糖包,紙杯}   | {NULL,糖包,NULL} | {糖包}
  2 | {茶包,攪拌棒,紙杯} | {茶包,NULL,NULL} | {茶包,NULL}
  3 | {}                 | {}               | {}
  4 |                    |                  | 
(4 rows)
```

阿哲說：「array_replace 可以找出陣列中的空值，午茶組的空值因此補成攪拌棒。把紙杯換成 NULL，原本的位置還在；用 array_remove 則會直接拿掉該元素，早茶組只剩糖包。」

```
SELECT
 array_replace(sample.items, '杯', '環保杯') AS whole_element,
 replace(sample.items[1], '杯', '環保杯') AS partial_text
FROM (VALUES (ARRAY['紙杯','玻璃杯','杯'])) AS sample(items);
```

老周說：「再比較 array_replace 和處理文字的 replace。」

```
    whole_element     | partial_text 
----------------------+--------------
 {紙杯,玻璃杯,環保杯} | 紙環保杯
(1 row)
```

淑芬說：「array_replace 要求整個元素相同，所以只有單獨的杯換成了環保杯。replace 會替換文字中的一部分，因此紙杯變成了紙環保杯。」

```
UPDATE bundle_demo
SET items = array_replace(
              array_replace(items, '紙杯', '環保杯'),
              NULL, '攪拌棒')
WHERE id IN (1,2)
RETURNING id, bundle, items;
```

阿哲說：「確定結果後，更新前兩組商品，同時更換紙杯並補上空值。」

```
 id | bundle |        items         
----+--------+----------------------
  1 | 早茶組 | {環保杯,糖包,環保杯}
  2 | 午茶組 | {茶包,攪拌棒,環保杯}
(2 rows)

UPDATE 2
```

老周說：「回覆 UPDATE 2。早茶組現在是環保杯、糖包、環保杯。午茶組現在是茶包、攪拌棒、環保杯。」

```
SELECT item, count(*) AS occurrences
FROM bundle_demo, unnest(items) AS item
GROUP BY item ORDER BY item;
```

淑芬說：「用 unnest 把更新後的陣列拆開，統計每個品項出現幾次。」

```
  item  | occurrences 
--------+-------------
 攪拌棒 |           1
 環保杯 |           3
 糖包   |           1
 茶包   |           1
(4 rows)
```

阿哲說：「環保杯 3 次，攪拌棒、糖包和茶包各 1 次，已經沒有紙杯。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.bundle_demo') IS NULL AS demo_removed;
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

淑芬說：「要保留位置就用 array_replace，要拿掉整個元素就用 array_remove。」

阿哲說：「它是以完整的元素來比對，紙杯和玻璃杯不會因為裡面有杯這個字就被換掉。」

老周說：「這樣整理組合商品很方便。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十篇終端機畫面：用 array_replace 更換組合商品裡的品項](/images/posts/pg-144-array-replace/terminal.png)
