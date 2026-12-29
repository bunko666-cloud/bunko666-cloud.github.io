---
title: "用 starts_with 找出舊商品編碼並以 overlay 更換"
date: 2026-12-29T08:45:20+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "文字處理", "starts_with", "overlay"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 IS TRUE、IS FALSE 和 IS UNKNOWN 區分供應商回覆，這一篇用 starts_with 找出指定前綴的商品編碼，再用 overlay 更換或插入部分文字。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 IS TRUE、IS FALSE 和 IS UNKNOWN 區分供應商回覆](/posts/pg-160-boolean-true-false-unknown/)

# 用 starts_with 找出舊商品編碼並以 overlay 更換

淑芬說：「有些商品編碼還是以 OLD- 開頭，我想把它們的前綴換成 NEW。」

阿哲說：「可以用 starts_with 找出這些編碼，再用 overlay 只更換開頭的三個字元。」

老周說：「我們用幾筆示範商品試試看。」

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
CREATE TABLE sku_demo (
 id integer PRIMARY KEY,
 product text,
 sku text
);
```

老周說：「建立商品編碼示範表。」

```
CREATE TABLE
```

```
INSERT INTO sku_demo VALUES
 (1,'咖啡豆','OLD-TP-001'),
 (2,'茶包','OLD-TC-002'),
 (3,'紙杯','NEW-TP-003'),
 (4,'糖包','OLD_TP-004'),
 (5,'待登錄商品',NULL);
```

淑芬說：「放入五筆示範商品，其中糖包的編碼使用底線，待登錄商品還沒有編碼。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT id, product, sku,
 starts_with(sku,'OLD-') AS old_prefix,
 starts_with(sku,'OLD_') AS underscore_prefix,
 sku LIKE 'OLD_%' AS like_pattern
FROM sku_demo ORDER BY id;
```

老周說：「比較 starts_with 和 LIKE 對不同前綴的判斷。」

```
 id |  product   |    sku     | old_prefix | underscore_prefix | like_pattern 
----+------------+------------+------------+-------------------+--------------
  1 | 咖啡豆     | OLD-TP-001 | t          | f                 | t
  2 | 茶包       | OLD-TC-002 | t          | f                 | t
  3 | 紙杯       | NEW-TP-003 | f          | f                 | f
  4 | 糖包       | OLD_TP-004 | f          | t                 | t
  5 | 待登錄商品 |            |            |                   | 
(5 rows)
```

淑芬說：「starts_with 會依照原本的字元比對，找 OLD_ 時只有糖包符合。LIKE 會把底線當成任意一個字元，所以連使用連字號的兩筆也符合。還沒有編碼的商品，三項結果都是空值。」

```
SELECT id, sku,
 overlay(sku PLACING 'NEW' FROM 1 FOR 3) AS changed_sku
FROM sku_demo
WHERE starts_with(sku,'OLD-')
ORDER BY id;
```

阿哲說：「先預覽符合 OLD- 前綴的編碼，從第一個字元開始，把三個字元換成 NEW。」

```
 id |    sku     | changed_sku 
----+------------+-------------
  1 | OLD-TP-001 | NEW-TP-001
  2 | OLD-TC-002 | NEW-TC-002
(2 rows)
```

老周說：「咖啡豆和茶包的前綴會變成 NEW，後面的地區和編號保持不變。」

```
SELECT overlay('TP001' PLACING '2026-' FROM 3 FOR 0) AS inserted,
 overlay('TP001' PLACING '2026-' FROM 3) AS replaced,
 overlay('台北茶葉' PLACING '台中' FROM 1 FOR 2) AS chinese;
```

淑芬說：「再看看把替換長度設為零、省略替換長度，以及處理中文的結果。」

```
  inserted  | replaced | chinese  
------------+----------+----------
 TP2026-001 | TP2026-  | 台中茶葉
(1 row)
```

阿哲說：「FOR 0 只插入文字，所以得到 TP2026-001。省略 FOR 時，原本要移除的長度等於放入文字的長度，這裡的 001 被移除，得到 TP2026-。中文也是依照字元計算，台北茶葉變成台中茶葉。」

```
UPDATE sku_demo
SET sku = overlay(sku PLACING 'NEW' FROM 1 FOR 3)
WHERE starts_with(sku,'OLD-')
RETURNING id, product, sku;
```

老周說：「確認預覽結果後，更新以 OLD- 開頭的商品編碼。」

```
 id | product |    sku     
----+---------+------------
  1 | 咖啡豆  | NEW-TP-001
  2 | 茶包    | NEW-TC-002
(2 rows)

UPDATE 2
```

淑芬說：「更新了咖啡豆和茶包兩筆。」

```
SELECT count(*) FILTER (WHERE starts_with(sku,'NEW-')) AS new_codes,
 count(*) FILTER (WHERE starts_with(sku,'OLD-')) AS old_codes,
 count(*) FILTER (WHERE sku = 'OLD_TP-004') AS underscore_codes,
 count(*) FILTER (WHERE sku IS NULL) AS missing_codes
FROM sku_demo;
```

阿哲說：「統計更新後各種編碼的數量。」

```
 new_codes | old_codes | underscore_codes | missing_codes 
-----------+-----------+------------------+---------------
         3 |         0 |                1 |             1
(1 row)
```

老周說：「以 NEW- 開頭的有三筆，以 OLD- 開頭的已經沒有了。使用底線的糖包和沒有編碼的商品各保留一筆。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.sku_demo') IS NULL AS demo_removed;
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

阿哲說：「先用 starts_with 選出要改的編碼，再預覽 overlay 的結果，就能放心更新。」

老周說：「如果只想插入文字，記得把 FOR 寫成 0，才不會移除原本的字元。」

淑芬說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十七篇終端機畫面：用 starts_with 找出舊商品編碼並以 overlay 更換](/images/posts/pg-161-starts-with-overlay/terminal.png)
