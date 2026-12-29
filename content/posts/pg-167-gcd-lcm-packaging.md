---
title: "用 gcd 和 lcm 計算禮包份數與包裝批量"
date: 2026-12-29T09:02:12+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "數學函式", "gcd", "lcm"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料，這一篇用 gcd 計算最多能組成幾份相同的禮包，用 lcm 找出不同包裝規格共同的最小訂購量。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料](/posts/pg-166-json-arrayagg-objectagg/)

# 用 gcd 和 lcm 計算禮包份數與包裝批量

淑芬說：「我要把兩種規格的商品分成內容相同的禮包，另外也想知道不同包裝規格要訂多少，才能讓總數量相同。」

阿哲說：「前者可以用 gcd 求最大公因數，後者可以用 lcm 求最小公倍數。」

老周說：「我們用幾組示範數量試試看。」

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
CREATE TABLE pack_demo (
 id integer PRIMARY KEY,
 product text,
 qty_a integer,
 qty_b integer
);
```

老周說：「建立包裝示範表，每列存放兩個數量。」

```
CREATE TABLE
```

```
INSERT INTO pack_demo VALUES
 (1,'茶包',6,8),
 (2,'紙杯',12,18),
 (3,'咖啡豆',5,7),
 (4,'糖包',0,10);
```

淑芬說：「放入四筆示範資料，糖包這一筆用來看看其中一個數量是零的情況。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT id, product, qty_a, qty_b,
 gcd(qty_a,qty_b) AS common_divisor,
 lcm(qty_a,qty_b) AS common_multiple
FROM pack_demo ORDER BY id;
```

老周說：「計算每一對數量的最大公因數和最小公倍數。」

```
 id | product | qty_a | qty_b | common_divisor | common_multiple 
----+---------+-------+-------+----------------+-----------------
  1 | 茶包    |     6 |     8 |              2 |              24
  2 | 紙杯    |    12 |    18 |              6 |              36
  3 | 咖啡豆  |     5 |     7 |              1 |              35
  4 | 糖包    |     0 |    10 |             10 |               0
(4 rows)
```

淑芬說：「茶包的 6 和 8，最大公因數是 2，最小公倍數是 24。0 和 10 的最大公因數是 10，最小公倍數則是 0。」

```
SELECT product, qty_a, qty_b,
 gcd(qty_a,qty_b) AS bundles,
 qty_a / gcd(qty_a,qty_b) AS a_per_bundle,
 qty_b / gcd(qty_a,qty_b) AS b_per_bundle
FROM pack_demo
WHERE qty_a > 0
ORDER BY id;
```

阿哲說：「假設每列有兩種規格的商品要組成禮包，用最大公因數算出最多能分成幾份相同的禮包。」

```
 product | qty_a | qty_b | bundles | a_per_bundle | b_per_bundle 
---------+-------+-------+---------+--------------+--------------
 茶包    |     6 |     8 |       2 |            3 |            4
 紙杯    |    12 |    18 |       6 |            2 |            3
 咖啡豆  |     5 |     7 |       1 |            5 |            7
(3 rows)
```

老周說：「紙杯最多可以分成 6 份，每份 2 個和 3 個。咖啡豆的 5 和 7 只能全部放成一份。」

```
SELECT product,
 lcm(qty_a,qty_b) AS total,
 lcm(qty_a,qty_b) / qty_a AS packs_a,
 lcm(qty_a,qty_b) / qty_b AS packs_b
FROM pack_demo
WHERE qty_a > 0
ORDER BY id;
```

淑芬說：「換個角度，假設同一種商品有兩種包裝規格，找出兩種規格都能整包裝滿的最小總量。」

```
 product | total | packs_a | packs_b 
---------+-------+---------+---------
 茶包    |    24 |       4 |       3
 紙杯    |    36 |       3 |       2
 咖啡豆  |    35 |       7 |       5
(3 rows)
```

阿哲說：「茶包最少是 24 個，可以用 4 包 6 個裝，或 3 包 8 個裝。咖啡豆則至少要 35 個。」

```
SELECT gcd(-12,18) AS negative_gcd,
 lcm(-12,18) AS negative_lcm,
 gcd(12.5,7.5) AS decimal_gcd,
 lcm(12.5,7.5) AS decimal_lcm,
 gcd(NULL,6) AS unknown_gcd,
 lcm(NULL,6) AS unknown_lcm;
```

老周說：「再看看負數、小數和空值的計算結果。」

```
 negative_gcd | negative_lcm | decimal_gcd | decimal_lcm | unknown_gcd | unknown_lcm 
--------------+--------------+-------------+-------------+-------------+-------------
            6 |           36 |         2.5 |        37.5 |             |            
(1 row)
```

淑芬說：「負數會得到和正數相同的非負結果。12.5 和 7.5 的最大公因數是 2.5，最小公倍數是 37.5。只要有一個值是空值，兩個函式都回傳空值。」

```
SELECT gcd(gcd(6,8),10) AS three_gcd,
 lcm(lcm(6,8),10) AS three_lcm;
```

阿哲說：「如果有三種規格，可以把函式連續套用。」

```
 three_gcd | three_lcm 
-----------+-----------
         2 |       120
(1 row)
```

老周說：「6、8、10 的最大公因數是 2，最小公倍數是 120。」

```
UPDATE pack_demo
SET qty_a = 4
WHERE id = 4
RETURNING id, product, gcd(qty_a,qty_b) AS common_divisor,
 lcm(qty_a,qty_b) AS common_multiple;
```

淑芬說：「把糖包原本為零的數量改成 4。」

```
 id | product | common_divisor | common_multiple 
----+---------+----------------+-----------------
  4 | 糖包    |              2 |              20
(1 row)

UPDATE 1
```

阿哲說：「糖包 4 和 10 的最大公因數是 2，最小公倍數是 20。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.pack_demo') IS NULL AS demo_removed;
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

淑芬說：「分成相同的小份用 gcd，找出共同的訂購批量用 lcm，這樣就很容易記住。」

阿哲說：「計算分裝份數之前，先排除數量為零的資料，否則進一步相除時會出錯。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十三篇終端機畫面：用 gcd 和 lcm 計算禮包份數與包裝批量](/images/posts/pg-167-gcd-lcm-packaging/terminal.png)
