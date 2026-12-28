---
title: "用 split_part 拆開送貨編碼並找出缺漏資料"
date: 2026-12-29T07:47:40+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "字串", "split_part"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 range_intersect_agg 找出多份合約的共同期間，這一篇用 split_part 拆開以斜線分隔的送貨編碼，找出缺漏的資料，再彙總數量並對照供應商。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 range_intersect_agg 找出多份合約的共同期間](/posts/pg-140-range-intersect-agg/)

# 用 split_part 拆開送貨編碼並找出缺漏資料

淑芬說：「供應商傳來的送貨編碼，把城市、供應商、品項和數量連在一起，中間用斜線隔開，有幾筆好像漏填了。」

阿哲說：「可以用 split_part，依分隔符號取出指定的那一段。」

老周說：「那我們準備幾筆完整和不完整的編碼來看看。」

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
CREATE TABLE delivery_code_demo (id integer PRIMARY KEY, code text);
```

老周說：「建立送貨編碼示範表 delivery_code_demo。」

```
CREATE TABLE
```

```
INSERT INTO delivery_code_demo VALUES
 (1,'台中/山嵐茶行/咖啡豆/12'),
 (2,'台北/青山紙品/紙杯/40'),
 (3,'台中/山嵐茶行/茶包/28'),
 (4,'基隆//杯蓋/'),
 (5,'台北/青山紙品/糖包'),
 (6,NULL);
```

淑芬說：「放入六筆編碼。前三筆完整，第四筆少了供應商和數量，第五筆沒有寫數量，第六筆整段是空值。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6。」

```
SELECT id,
 CASE WHEN code IS NULL THEN '（空值）' ELSE concat('[', code, ']') END AS original_code
FROM delivery_code_demo ORDER BY id;
```

老周說：「看看原始編碼。我在文字外圍加上方括號，空值則直接標示出來。」

```
 id |       original_code       
----+---------------------------
  1 | [台中/山嵐茶行/咖啡豆/12]
  2 | [台北/青山紙品/紙杯/40]
  3 | [台中/山嵐茶行/茶包/28]
  4 | [基隆//杯蓋/]
  5 | [台北/青山紙品/糖包]
  6 | （空值）
(6 rows)
```

淑芬說：「第四筆中間有兩個連續的斜線，結尾也有一個斜線。」

```
SELECT id,
 split_part(code, '/', 1) AS city,
 split_part(code, '/', 2) AS supplier,
 split_part(code, '/', 3) AS item,
 split_part(code, '/', 4) AS qty
FROM delivery_code_demo ORDER BY id;
```

阿哲說：「用斜線拆開，依序取第一段到第四段。」

```
 id | city | supplier |  item  | qty 
----+------+----------+--------+-----
  1 | 台中 | 山嵐茶行 | 咖啡豆 | 12
  2 | 台北 | 青山紙品 | 紙杯   | 40
  3 | 台中 | 山嵐茶行 | 茶包   | 28
  4 | 基隆 |          | 杯蓋   | 
  5 | 台北 | 青山紙品 | 糖包   | 
  6 |      |          |        | 
(6 rows)
```

老周說：「第一筆拆成台中、山嵐茶行、咖啡豆和 12。位置從 1 開始算，想取哪一段，就指定那個位置。」

```
SELECT id,
 concat('[', split_part(code, '/', -1), ']') AS last_part,
 concat('[', split_part(code, '/', -2), ']') AS second_last,
 cardinality(string_to_array(code, '/')) AS parts
FROM delivery_code_demo ORDER BY id;
```

淑芬說：「改用負數從後面取，再用 string_to_array 算出每一筆有幾段。」

```
 id | last_part | second_last | parts 
----+-----------+-------------+-------
  1 | [12]      | [咖啡豆]    |     4
  2 | [40]      | [紙杯]      |     4
  3 | [28]      | [茶包]      |     4
  4 | []        | [杯蓋]      |     4
  5 | [糖包]    | [青山紙品]  |     3
  6 | []        | []          |      
(6 rows)
```

阿哲說：「第一筆最後一段是 12，倒數第二段是咖啡豆。第五筆只有三段，所以最後一段是糖包。這裡的 concat 會略過空值，第六筆因此和沒有文字的情況一樣只顯示方括號。」

```
SELECT id,
 CASE WHEN code IS NULL THEN '（空值）'
      ELSE '[' || split_part(code, '/', 4) || ']' END AS fourth_part,
 CASE WHEN code IS NULL THEN '（空值）'
      ELSE '[' || split_part(code, '/', 5) || ']' END AS fifth_part,
 string_to_array(code, '/') AS all_parts
FROM delivery_code_demo WHERE id IN (1,4,5,6) ORDER BY id;
```

老周說：「把空值另外標示出來，比較第四段和不存在的第五段。」

```
 id | fourth_part | fifth_part |         all_parts         
----+-------------+------------+---------------------------
  1 | [12]        | []         | {台中,山嵐茶行,咖啡豆,12}
  4 | []          | []         | {基隆,"",杯蓋,""}
  5 | []          | []         | {台北,青山紙品,糖包}
  6 | （空值）    | （空值）   | 
(4 rows)
```

淑芬說：「第四筆的第四段原本就是空字串，第五筆沒有第四段，取出來也是空字串。第六筆本來是空值，拆出來仍是空值。」

```
SELECT id, code
FROM delivery_code_demo
WHERE code IS NULL
   OR cardinality(string_to_array(code, '/')) <> 4
   OR split_part(code, '/', 1) = ''
   OR split_part(code, '/', 2) = ''
   OR split_part(code, '/', 3) = ''
   OR split_part(code, '/', 4) = ''
ORDER BY id;
```

阿哲說：「找出整段是空值、段數不是四段，或任何一段沒有填寫的編碼。」

```
 id |        code        
----+--------------------
  4 | 基隆//杯蓋/
  5 | 台北/青山紙品/糖包
  6 | 
(3 rows)
```

老周說：「找到第四、第五和第六筆，可以請供應商補上資料。」

```
WITH complete AS (
 SELECT id,
        split_part(code, '/', 2) AS supplier,
        CAST(split_part(code, '/', 4) AS integer) AS qty
 FROM delivery_code_demo
 WHERE id IN (1,2,3)
)
SELECT supplier, count(*) AS deliveries, sum(qty) AS total_qty
FROM complete
GROUP BY supplier ORDER BY supplier;
```

淑芬說：「取出前三筆完整資料，把數量轉成整數，依供應商加總。」

```
 supplier | deliveries | total_qty 
----------+------------+-----------
 山嵐茶行 |          2 |        40
 青山紙品 |          1 |        40
(2 rows)
```

阿哲說：「山嵐茶行兩筆，12 加 28 共 40。青山紙品一筆，也是 40。」

```
SELECT id,
 CASE WHEN code IS NULL THEN '（空值）'
      ELSE '[' || split_part(code, '::', 1) || ']' END AS first_part,
 CASE WHEN code IS NULL THEN '（空值）'
      ELSE '[' || split_part(code, '::', 2) || ']' END AS second_part
FROM (VALUES
 (1,'山嵐茶行::咖啡豆'),
 (2,'青山紙品'),
 (3,''),
 (4,NULL)
) AS sample(id, code)
ORDER BY id;
```

老周說：「換成分隔符號是兩個冒號的另一組例子。」

```
 id | first_part | second_part 
----+------------+-------------
  1 | [山嵐茶行] | [咖啡豆]
  2 | [青山紙品] | []
  3 | []         | []
  4 | （空值）   | （空值）
(4 rows)
```

淑芬說：「分隔符號可以由多個字元組成。青山紙品這筆沒有分隔符號，第一段就是原本的青山紙品，第二段是空字串。」

```
SELECT d.id, d.supplier, v.city, d.qty
FROM (
 SELECT id,
        nullif(split_part(code, '/', 2), '') AS supplier,
        nullif(split_part(code, '/', 4), '') AS qty
 FROM delivery_code_demo
) d
LEFT JOIN vendor v ON v.name = d.supplier
ORDER BY d.id;
```

阿哲說：「用 nullif 把拆出來的空字串轉成空值，再以供應商名稱對照 vendor。」

```
 id | supplier | city | qty 
----+----------+------+-----
  1 | 山嵐茶行 | 台中 | 12
  2 | 青山紙品 | 台北 | 40
  3 | 山嵐茶行 | 台中 | 28
  4 |          |      | 
  5 | 青山紙品 | 台北 | 
  6 |          |      | 
(6 rows)
```

老周說：「第一、二、三、五筆都找到了供應商所在的城市，第五筆仍然缺少數量。第四和第六筆保留在結果中，方便繼續追查。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.delivery_code_demo') IS NULL AS demo_removed;
```

老周說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，示範資料表已經不在了。」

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

阿哲說：「編碼的格式固定時，split_part 很適合直接取出某一段。從後面取的時候，則要注意少了一段的編碼。」

老周說：「第四、第五和第六筆還需要補資料。第四筆和第五筆取出的數量都是空字串，但只有第五筆少了一段。」

淑芬說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十七篇終端機畫面：用 split_part 拆開送貨編碼並找出缺漏資料](/images/posts/pg-141-split-part/terminal.png)
