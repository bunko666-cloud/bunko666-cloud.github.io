---
title: "用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料"
date: 2026-12-29T08:59:39+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JSON", "JSON_SCALAR", "JSON_ARRAYAGG", "JSON_OBJECTAGG"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 bit_count、get_byte 和 set_byte 管理送貨日標記，這一篇用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 把單一值和多列商品資料轉成 JSON，並比較保留或省略空值的差別。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 bit_count、get_byte 和 set_byte 管理送貨日標記](/posts/pg-165-bytea-bit-count/)

# 用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料

淑芬說：「我想把供應商的商品和數量整理成 JSON，有的供應商要看清單，有的要看每種商品對應的數量。」

阿哲說：「JSON_ARRAYAGG 可以組成陣列，JSON_OBJECTAGG 可以組成物件，單一值則可以用 JSON_SCALAR 轉換。」

老周說：「糖包還沒有填數量，也順便看看空值會怎麼處理。」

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
CREATE TABLE json_demo (
 id integer PRIMARY KEY,
 supplier text,
 product text,
 qty integer
);
```

老周說：「建立商品數量示範表。」

```
CREATE TABLE
```

```
INSERT INTO json_demo VALUES
 (1,'山嵐茶行','咖啡豆',12),
 (2,'山嵐茶行','茶包',28),
 (3,'青山紙品','紙杯',40),
 (4,'青山紙品','糖包',NULL);
```

淑芬說：「放入四筆示範資料，糖包的數量還沒有填。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT JSON_SCALAR('咖啡豆') AS text_value,
 JSON_SCALAR(12) AS number_value,
 JSON_SCALAR(true) AS boolean_value,
 JSON_SCALAR(NULL) AS null_value;
```

老周說：「先用 JSON_SCALAR 把幾種單一值轉成 JSON。」

```
 text_value | number_value | boolean_value | null_value 
------------+--------------+---------------+------------
 "咖啡豆"   | 12           | true          | 
(1 row)
```

淑芬說：「文字轉成 JSON 後會帶雙引號，數字和布林值則不加引號。傳入 SQL 的空值時，結果也是 SQL 的空值。」

```
SELECT JSON_ARRAYAGG(qty ORDER BY id) AS default_array,
 JSON_ARRAYAGG(qty ORDER BY id NULL ON NULL) AS with_nulls,
 JSON_ARRAYAGG(qty ORDER BY id ABSENT ON NULL) AS without_nulls
FROM json_demo;
```

阿哲說：「用 JSON_ARRAYAGG 把數量合併成 JSON 陣列，比較不同的空值處理方式。」

```
 default_array |     with_nulls     | without_nulls 
---------------+--------------------+---------------
 [12, 28, 40]  | [12, 28, 40, null] | [12, 28, 40]
(1 row)
```

老周說：「預設會省略空值，和 ABSENT ON NULL 一樣只有 12、28、40。使用 NULL ON NULL 時，陣列最後會保留一個 null。」

```
SELECT JSON_OBJECTAGG(product VALUE qty NULL ON NULL) AS with_nulls,
 JSON_OBJECTAGG(product VALUE qty ABSENT ON NULL) AS without_nulls
FROM json_demo;
```

淑芬說：「改用 JSON_OBJECTAGG，以商品名稱作為鍵，數量作為值。」

```
                         with_nulls                         |                without_nulls                
------------------------------------------------------------+---------------------------------------------
 { "咖啡豆" : 12, "茶包" : 28, "紙杯" : 40, "糖包" : null } | { "咖啡豆" : 12, "茶包" : 28, "紙杯" : 40 }
(1 row)
```

阿哲說：「保留空值時，糖包仍在物件裡，值是 null。省略空值時，就沒有糖包這個鍵。」

```
SELECT supplier,
 JSON_OBJECTAGG(product VALUE qty ABSENT ON NULL) AS products,
 sum(qty) AS total_qty
FROM json_demo
GROUP BY supplier
ORDER BY supplier;
```

老周說：「依照供應商分組，分別產生每家的商品物件並加總數量。」

```
 supplier |            products            | total_qty 
----------+--------------------------------+-----------
 山嵐茶行 | { "咖啡豆" : 12, "茶包" : 28 } |        40
 青山紙品 | { "紙杯" : 40 }                |        40
(2 rows)
```

淑芬說：「兩家的已知數量合計都是 40。青山紙品的物件只列出有填數量的紙杯。」

```
SELECT JSON_ARRAYAGG(product ORDER BY id) AS no_rows,
 JSON_ARRAYAGG(product ORDER BY id) IS NULL AS is_null
FROM json_demo
WHERE qty > 100;
```

阿哲說：「看看沒有任何符合資料時的結果。」

```
 no_rows | is_null 
---------+---------
         | t
(1 row)
```

老周說：「沒有資料列時，JSON_ARRAYAGG 回傳的是 SQL 空值，不是空陣列。」

```
UPDATE json_demo
SET qty = 30
WHERE id = 4
RETURNING id, product, qty;
```

淑芬說：「替糖包補上數量 30。」

```
 id | product | qty 
----+---------+-----
  4 | 糖包    |  30
(1 row)

UPDATE 1
```

阿哲說：「糖包已更新為 30。」

```
SELECT supplier,
 JSON_ARRAYAGG(JSON_SCALAR(qty) ORDER BY id) AS quantities
FROM json_demo
GROUP BY supplier
ORDER BY supplier;
```

老周說：「再次依供應商產生數量陣列。」

```
 supplier | quantities 
----------+------------
 山嵐茶行 | [12, 28]
 青山紙品 | [40, 30]
(2 rows)
```

淑芬說：「山嵐茶行是 12 和 28，青山紙品現在是 40 和 30。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.json_demo') IS NULL AS demo_removed;
```

淑芬說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，示範資料表已經不在了。」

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

老周說：「依照商品名稱查數量時用物件很方便，只需要依順序列出數量時用陣列就好。」

淑芬說：「傳資料給對方之前，要先確認缺少的數量應該保留為 null，還是直接省略。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十二篇終端機畫面：用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料](/images/posts/pg-166-json-arrayagg-objectagg/terminal.png)
