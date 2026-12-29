---
title: "綜合演練八：供應商價格調整與成本比較"
date: 2026-12-29T09:42:46+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "價格", "daterange", "EXCLUDE", "LAG"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入供應商新價目，用日期範圍和排除條件避免生效期間重疊，保留舊價格歷史，再比較調價前後的採購成本。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練七：倉庫盤點與差異處理](/posts/pg-177-integrated-warehouse-stocktake/)

# 綜合演練八：供應商價格調整與成本比較

淑芬說：「供應商傳來明年的新價目，我們要從指定日期開始使用新價格，但過去的採購還是要查得到原本的價格。」

阿哲說：「這次用日期範圍保存每一段價格，讓新舊價格相接而不重疊，再用相同的採購數量比較成本。」

老周說：「整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：建立價格歷史並匯入新價目

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[用排除條件避免範圍互相重疊](/posts/pg-59-exclude/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA price_demo;
```

老周說：「建立獨立的 price_demo 結構描述，處理供應商的新年價格調整。」

```
CREATE SCHEMA
```

```
SELECT name,installed_version,default_version
FROM pg_available_extensions
WHERE name='btree_gist';
```

淑芬說：「先確認資料庫有沒有提供 btree_gist，這個擴充能讓不同供應商和商品使用同一種排除條件。」

```
    name    | installed_version | default_version 
------------+-------------------+-----------------
 btree_gist |                   | 1.9
(1 row)
```

阿哲說：「btree_gist 可以安裝，目前資料庫尚未安裝它，可用版本是 1.9。」

```
CREATE EXTENSION btree_gist WITH SCHEMA price_demo;
```

老周說：「把擴充安裝在這次演練的結構描述中，並只在這個交易裡設定搜尋順序。」

```
CREATE EXTENSION
```

```
SET LOCAL search_path TO price_demo, public;
```

淑芬說：「將這個交易的搜尋順序設為 price_demo，再來是 public。」

```
SET
```

```
CREATE TABLE price_demo.prices (
 id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 supplier text NOT NULL,
 product text NOT NULL,
 price integer NOT NULL CHECK (price >= 0),
 valid daterange NOT NULL CHECK (NOT isempty(valid)),
 EXCLUDE USING gist (
   supplier WITH =,
   product WITH =,
   valid WITH &&
 )
);
```

阿哲說：「建立價格歷史表。同一家供應商的同一種商品，有效期間不能重疊；期間包含開始日，不包含結束日。」

```
CREATE TABLE
```

```
INSERT INTO price_demo.prices(supplier,product,price,valid) VALUES
 ('山嵐茶行','茶包',28,'[2026-09-01,2026-11-01)'),
 ('山嵐茶行','茶包',30,'[2026-11-01,)'),
 ('山嵐茶行','咖啡豆',100,'[2026-09-01,)'),
 ('青山紙品','紙杯',5,'[2026-09-01,)');
```

老周說：「放入現有價格，茶包另外保留九月到十月的舊價格。沒有結束日的期間表示目前仍有效。」

```
INSERT 0 4
```

淑芬說：「回覆 INSERT 0 4。」

```
CREATE TABLE price_demo.incoming (
 id integer PRIMARY KEY,
 supplier text NOT NULL,
 product text NOT NULL,
 price integer NOT NULL CHECK (price >= 0),
 start_day date NOT NULL
);
```

阿哲說：「建立接收表，存放供應商傳來的新價格。」

```
CREATE TABLE
```

```
\copy price_demo.incoming FROM '匯入/供應商新價目.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入新價目 CSV，每筆新價格從指定日期開始生效。」

```
COPY 4
```

淑芬說：「回覆 COPY 4。」

## 第二階段：檢查生效期間是否重疊

相關文章：[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[用多重範圍把幾段不連續的範圍放在一起](/posts/pg-58-multirange/)、[用排除條件避免範圍互相重疊](/posts/pg-59-exclude/)、[用 range_intersect_agg 找出多份合約的共同期間](/posts/pg-140-range-intersect-agg/)

```
SELECT a.id AS first_id,b.id AS second_id,
 a.supplier,a.product
FROM price_demo.incoming AS a
JOIN price_demo.incoming AS b
 ON a.id < b.id
 AND a.supplier=b.supplier AND a.product=b.product
 AND daterange(a.start_day,NULL,'[)') &&
     daterange(b.start_day,NULL,'[)')
ORDER BY a.id,b.id;
```

阿哲說：「先檢查新價目內部有沒有重疊。新價格都沒有設定結束日，所以同一商品若有兩個生效日，就會重疊。」

```
 first_id | second_id | supplier | product 
----------+-----------+----------+---------
        1 |         4 | 山嵐茶行 | 茶包
(1 row)
```

老周說：「第一筆和第四筆都是山嵐茶行的茶包，生效期間重疊。第四筆先保留，請山嵐茶行確認。」

```
SELECT i.id,i.supplier,i.product,p.price AS old_price,
 i.price AS new_price,p.valid
FROM price_demo.incoming AS i
LEFT JOIN price_demo.prices AS p
 ON p.supplier=i.supplier AND p.product=i.product
 AND p.valid && daterange(i.start_day,NULL,'[)')
ORDER BY i.id;
```

淑芬說：「再對照既有價格，看看哪些目前價格需要在新生效日結束。」

```
 id | supplier | product | old_price | new_price |     valid     
----+----------+---------+-----------+-----------+---------------
  1 | 山嵐茶行 | 茶包    |        30 |        36 | [2026-11-01,)
  2 | 山嵐茶行 | 咖啡豆  |       100 |        95 | [2026-09-01,)
  3 | 青山紙品 | 糖包    |           |         3 | 
  4 | 山嵐茶行 | 茶包    |        30 |        38 | [2026-11-01,)
(4 rows)
```

阿哲說：「茶包原本 30 元，新價格 36 元；咖啡豆原本 100 元，新價格 95 元。糖包是新商品，所以沒有舊價格。」

## 第三階段：結束舊價格並保留歷史

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[用排除條件避免範圍互相重疊](/posts/pg-59-exclude/)

```
SAVEPOINT before_price_change;
```

老周說：「設定儲存點，準備關閉舊價格並加入新價格。」

```
SAVEPOINT
```

```
UPDATE price_demo.prices AS p
SET valid=daterange(lower(p.valid),i.start_day,'[)')
FROM price_demo.incoming AS i
WHERE p.supplier=i.supplier AND p.product=i.product
 AND p.valid @> i.start_day
 AND i.id IN (1,2)
RETURNING p.supplier,p.product,p.price,p.valid;
```

淑芬說：「先處理第一、第二筆，將原本價格的結束日設為新價格的生效日。」

```
 supplier | product | price |          valid          
----------+---------+-------+-------------------------
 山嵐茶行 | 茶包    |    30 | [2026-11-01,2027-01-01)
 山嵐茶行 | 咖啡豆  |   100 | [2026-09-01,2027-01-01)
(2 rows)

UPDATE 2
```

阿哲說：「原本兩種商品的價格都會在 2027 年 1 月 1 日結束，舊資料列仍然保留。」

```
\set VERBOSITY terse
```

老周說：「衝突錯誤的詳細訊息比較長，這裡先改成只顯示主要錯誤，方便查看畫面。」

```
INSERT INTO price_demo.prices(supplier,product,price,valid)
SELECT supplier,product,price,daterange(start_day,NULL,'[)')
FROM price_demo.incoming
WHERE id IN (1,2,3,4);
```

淑芬說：「試著把全部四筆新價格寫入。」

```
ERROR:  conflicting key value violates exclusion constraint "prices_supplier_product_valid_excl"
```

阿哲說：「排除條件擋下了這次寫入，因為山嵐茶行的茶包在第一筆和第四筆有重疊的生效期間，所以四筆都沒有寫入。」

```
ROLLBACK TO SAVEPOINT before_price_change;
```

老周說：「退回儲存點，連同剛才關閉舊價格的修改一起還原。」

```
ROLLBACK
```

```
\set VERBOSITY default
```

淑芬說：「恢復原本的錯誤訊息顯示方式。」

```
UPDATE price_demo.prices AS p
SET valid=daterange(lower(p.valid),i.start_day,'[)')
FROM price_demo.incoming AS i
WHERE p.supplier=i.supplier AND p.product=i.product
 AND p.valid @> i.start_day
 AND i.id IN (1,2)
RETURNING p.supplier,p.product,p.valid;
```

阿哲說：「確認採用的新價格後，重新結束原本的價格。第四筆留待山嵐茶行確認。」

```
 supplier | product |          valid          
----------+---------+-------------------------
 山嵐茶行 | 茶包    | [2026-11-01,2027-01-01)
 山嵐茶行 | 咖啡豆  | [2026-09-01,2027-01-01)
(2 rows)

UPDATE 2
```

老周說：「兩種商品的舊價格再次設定為 2027 年 1 月 1 日結束。」

```
INSERT INTO price_demo.prices(supplier,product,price,valid)
SELECT supplier,product,price,daterange(start_day,NULL,'[)')
FROM price_demo.incoming
WHERE id IN (1,2,3)
RETURNING supplier,product,price,valid;
```

淑芬說：「加入確認過的前三筆新價格。」

```
 supplier | product | price |     valid     
----------+---------+-------+---------------
 山嵐茶行 | 茶包    |    36 | [2027-01-01,)
 山嵐茶行 | 咖啡豆  |    95 | [2027-01-01,)
 青山紙品 | 糖包    |     3 | [2027-01-15,)
(3 rows)

INSERT 0 3
```

阿哲說：「加入三筆新價格，包括青山紙品從 1 月 15 日開始供應的糖包。」

## 第四階段：查看價格變動歷史

相關文章：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[用 lower_inf 和 upper_inf 找出沒有起訖限制的優惠](/posts/pg-158-lower-inf-upper-inf/)

```
SELECT supplier,product,price,lower(valid) AS start_day,
 lag(price) OVER (
   PARTITION BY supplier,product ORDER BY lower(valid)
 ) AS previous_price,
 price - lag(price) OVER (
   PARTITION BY supplier,product ORDER BY lower(valid)
 ) AS change
FROM price_demo.prices
ORDER BY supplier,product,lower(valid);
```

老周說：「查看完整價格歷史，用 LAG 取出同一家供應商、同一種商品的前一個價格。」

```
 supplier | product | price | start_day  | previous_price | change 
----------+---------+-------+------------+----------------+--------
 山嵐茶行 | 咖啡豆  |   100 | 2026-09-01 |                |       
 山嵐茶行 | 咖啡豆  |    95 | 2027-01-01 |            100 |     -5
 山嵐茶行 | 茶包    |    28 | 2026-09-01 |                |       
 山嵐茶行 | 茶包    |    30 | 2026-11-01 |             28 |      2
 山嵐茶行 | 茶包    |    36 | 2027-01-01 |             30 |      6
 青山紙品 | 糖包    |     3 | 2027-01-15 |                |       
 青山紙品 | 紙杯    |     5 | 2026-09-01 |                |       
(7 rows)
```

淑芬說：「茶包從 28 元調到 30 元，再調到 36 元；咖啡豆從 100 元降到 95 元。沒有前一個價格的紀錄會顯示空白。」

## 第五階段：比較調價前後的採購成本

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[找出還沒填的空值](/posts/pg-17-null/)、[把常看的查詢存成檢視](/posts/pg-10-view/)

```
CREATE TABLE price_demo.purchases (
 id integer PRIMARY KEY,
 supplier text NOT NULL,
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty > 0),
 buy_day date NOT NULL
);
```

阿哲說：「建立採購示範表，放入調價前後的採購。」

```
CREATE TABLE
```

```
INSERT INTO price_demo.purchases VALUES
 (1,'山嵐茶行','茶包',10,'2026-12-20'),
 (2,'山嵐茶行','茶包',10,'2027-01-05'),
 (3,'山嵐茶行','咖啡豆',4,'2027-01-05'),
 (4,'青山紙品','紙杯',40,'2027-01-10'),
 (5,'青山紙品','糖包',20,'2027-01-15');
```

老周說：「放入五筆採購，其中第一筆發生在調價前。」

```
INSERT 0 5
```

淑芬說：「回覆 INSERT 0 5。」

```
CREATE VIEW price_demo.cost_compare AS
SELECT o.id,o.supplier,o.product,o.qty,o.buy_day,
 o.qty*p.price AS actual_cost,
 o.qty*b.price AS baseline_cost
FROM price_demo.purchases AS o
LEFT JOIN price_demo.prices AS p
 ON p.supplier=o.supplier AND p.product=o.product
 AND p.valid @> o.buy_day
LEFT JOIN price_demo.prices AS b
 ON b.supplier=o.supplier AND b.product=o.product
 AND b.valid @> DATE '2026-12-31';
```

阿哲說：「用範圍運算子找出每筆採購當天的價格，同時以 2026 年 12 月 31 日的價格作為比較基準。」

```
CREATE VIEW
```

```
SELECT id,product,buy_day,actual_cost,baseline_cost,
 actual_cost-baseline_cost AS difference
FROM price_demo.cost_compare
ORDER BY id;
```

老周說：「逐筆比較實際成本和原本價格下的成本。」

```
 id | product |  buy_day   | actual_cost | baseline_cost | difference 
----+---------+------------+-------------+---------------+------------
  1 | 茶包    | 2026-12-20 |         300 |           300 |          0
  2 | 茶包    | 2027-01-05 |         360 |           300 |         60
  3 | 咖啡豆  | 2027-01-05 |         380 |           400 |        -20
  4 | 紙杯    | 2027-01-10 |         200 |           200 |          0
  5 | 糖包    | 2027-01-15 |          60 |               |           
(5 rows)
```

淑芬說：「十二月的茶包仍以原本 300 元計算。一月第二筆採購的茶包多花 60 元，咖啡豆少花 20 元，紙杯沒有改變。糖包沒有原本的價格可比較，因此差異欄位留空。」

## 第六階段：彙總調價影響與匯出

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)

```
SELECT supplier,
 sum(actual_cost) AS actual_cost,
 sum(baseline_cost) AS baseline_cost,
 sum(actual_cost-baseline_cost) AS difference,
 count(*) FILTER (WHERE baseline_cost IS NULL) AS new_items
FROM price_demo.cost_compare
WHERE buy_day >= DATE '2027-01-01'
GROUP BY supplier
ORDER BY supplier;
```

阿哲說：「只看 2027 年的採購，依供應商彙總調價影響。」

```
 supplier | actual_cost | baseline_cost | difference | new_items 
----------+-------------+---------------+------------+-----------
 山嵐茶行 |         740 |           700 |         40 |         0
 青山紙品 |         260 |           200 |          0 |         1
(2 rows)
```

老周說：「一月山嵐茶行實際成本 740 元，比原本價格多 40 元。青山紙品實際成本 260 元，其中糖包是新商品；差異欄只加總有比較基準的資料，所以顯示 0。」

```
COPY (
 SELECT supplier,product,price,
 lower(valid) AS start_day,upper(valid) AS end_day
 FROM price_demo.prices
 ORDER BY supplier,product,lower(valid)
) TO STDOUT WITH (FORMAT csv, HEADER);
```

淑芬說：「把完整價格歷史匯出成 CSV。」

```
supplier,product,price,start_day,end_day
山嵐茶行,咖啡豆,100,2026-09-01,2027-01-01
山嵐茶行,咖啡豆,95,2027-01-01,
山嵐茶行,茶包,28,2026-09-01,2026-11-01
山嵐茶行,茶包,30,2026-11-01,2027-01-01
山嵐茶行,茶包,36,2027-01-01,
青山紙品,糖包,3,2027-01-15,
青山紙品,紙杯,5,2026-09-01,
```

阿哲說：「CSV 匯出七段價格歷史。沒有結束日的欄位保持空白，表示該價格仍然有效。」

## 第七階段：退回交易並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

老周說：「演練結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('price_demo') IS NULL AS demo_removed,
 NOT EXISTS (
   SELECT 1 FROM pg_extension WHERE extname='btree_gist'
 ) AS extension_removed;
```

阿哲說：「確認整個演練用的結構描述和擴充。」

```
 demo_removed | extension_removed 
--------------+-------------------
 t            | t
(1 row)
```

老周說：「兩項結果都是 t，price_demo 和剛才安裝的 btree_gist 都已經移除。」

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

## 演練回顧

淑芬說：「這次採用了三筆新價格，第四筆茶包價格還要向山嵐茶行確認。一月山嵐茶行的採購成本比照原本價格計算多了 40 元。」

阿哲說：「結束舊價格和新增價格要一起完成。中途發生錯誤時退回同一個儲存點，價格歷史才不會留下空缺。」

老周說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十四篇終端機畫面：綜合演練八：供應商價格調整與成本比較](/images/posts/pg-178-integrated-supplier-price-changes/terminal.png)
