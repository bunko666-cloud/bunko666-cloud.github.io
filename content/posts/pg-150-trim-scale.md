---
title: "用 trim_scale 去掉小數末尾多餘的零"
date: 2026-12-29T08:13:11+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "數字", "trim_scale", "numeric"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 regexp_count 和 regexp_instr 統計並定位訂單編號，這一篇用 trim_scale 去掉小數末尾多餘的零，比較 scale 和 min_scale，並檢查四捨五入及存入固定小數位數欄位後的結果。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 regexp_count 和 regexp_instr 統計並定位訂單編號](/posts/pg-149-regexp-count/)

# 用 trim_scale 去掉小數末尾多餘的零

淑芬說：「庫存調整表上有很多像 12.5000 這樣的數字，後面的零讓數字不容易讀，但不想因此改變原本的數值。」

阿哲說：「可以用 trim_scale，它只會去掉小數部分末尾的零。」

老周說：「我們也看看它和四捨五入有什麼不同。」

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
CREATE TABLE weight_demo (id integer PRIMARY KEY, item text, weight numeric);
```

老周說：「建立庫存調整示範表 weight_demo，使用沒有固定小數位數的 numeric。」

```
CREATE TABLE
```

```
INSERT INTO weight_demo VALUES
 (1,'咖啡豆',12.5000),
 (2,'茶包',28.0000),
 (3,'糖包',0.01230),
 (4,'紙杯',1200),
 (5,'攪拌棒',-3.2500),
 (6,'紙袋',NULL);
```

淑芬說：「放入六筆資料。攪拌棒的負數代表減少，紙袋則沒有記錄。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6。」

```
SELECT * FROM weight_demo ORDER BY id;
```

老周說：「先看原始資料。」

```
 id |  item  | weight  
----+--------+---------
  1 | 咖啡豆 | 12.5000
  2 | 茶包   | 28.0000
  3 | 糖包   | 0.01230
  4 | 紙杯   |    1200
  5 | 攪拌棒 | -3.2500
  6 | 紙袋   |        
(6 rows)
```

淑芬說：「有整數、小數、負數和空值。」

```
SELECT id, item, weight,
 trim_scale(weight) AS trimmed
FROM weight_demo ORDER BY id;
```

阿哲說：「用 trim_scale 整理這些數字。」

```
 id |  item  | weight  | trimmed 
----+--------+---------+---------
  1 | 咖啡豆 | 12.5000 |    12.5
  2 | 茶包   | 28.0000 |      28
  3 | 糖包   | 0.01230 |  0.0123
  4 | 紙杯   |    1200 |    1200
  5 | 攪拌棒 | -3.2500 |   -3.25
  6 | 紙袋   |         |        
(6 rows)
```

老周說：「12.5000 變成 12.5，28.0000 變成 28。0.01230 變成 0.0123，中間的零保留下來。1200 是整數，後面的零也保留下來。」

```
SELECT id, weight,
 scale(weight) AS original_scale,
 min_scale(weight) AS minimum_scale,
 scale(trim_scale(weight)) AS trimmed_scale
FROM weight_demo ORDER BY id;
```

淑芬說：「用 scale 查看原本有幾位小數，再用 min_scale 查看最少需要幾位。」

```
 id | weight  | original_scale | minimum_scale | trimmed_scale 
----+---------+----------------+---------------+---------------
  1 | 12.5000 |              4 |             1 |             1
  2 | 28.0000 |              4 |             0 |             0
  3 | 0.01230 |              5 |             4 |             4
  4 |    1200 |              0 |             0 |             0
  5 | -3.2500 |              4 |             2 |             2
  6 |         |                |               |              
(6 rows)
```

阿哲說：「糖包原本有 5 位小數，最少需要 4 位。整理後的小數位數都和 min_scale 相同。」

```
SELECT id, weight,
 round(weight, 2) AS rounded,
 trim_scale(round(weight, 2)) AS rounded_trimmed
FROM weight_demo ORDER BY id;
```

老周說：「先四捨五入到小數第 2 位，再去掉末尾的零。」

```
 id | weight  | rounded | rounded_trimmed 
----+---------+---------+-----------------
  1 | 12.5000 |   12.50 |            12.5
  2 | 28.0000 |   28.00 |              28
  3 | 0.01230 |    0.01 |            0.01
  4 |    1200 | 1200.00 |            1200
  5 | -3.2500 |   -3.25 |           -3.25
  6 |         |         |                
(6 rows)
```

淑芬說：「咖啡豆四捨五入後是 12.50，整理後是 12.5。糖包四捨五入後從 0.01230 變成 0.01，這一步改變了數值。」

```
SELECT count(*) AS rows_compared,
 count(*) FILTER (WHERE weight = trim_scale(weight)) AS same_values,
 count(*) FILTER (
   WHERE CAST(weight AS text) <> CAST(trim_scale(weight) AS text)
 ) AS different_text
FROM weight_demo;
```

阿哲說：「比較只用 trim_scale 時，數值和顯示的文字有哪些不同。」

```
 rows_compared | same_values | different_text 
---------------+-------------+----------------
             6 |           5 |              4
(1 row)
```

老周說：「六筆中有五筆有數值，這五筆整理前後的數值都相同，其中四筆顯示的文字不同。」

```
CREATE TABLE fixed_weight_demo (id integer PRIMARY KEY, weight numeric(10,3));
```

淑芬說：「建立一張固定保存三位小數的資料表。」

```
CREATE TABLE
```

```
INSERT INTO fixed_weight_demo
SELECT id, trim_scale(weight) FROM weight_demo
WHERE id IN (1,2)
RETURNING id, weight, scale(weight) AS stored_scale;
```

阿哲說：「把整理好的前兩筆資料存進去。」

```
 id | weight | stored_scale 
----+--------+--------------
  1 | 12.500 |            3
  2 | 28.000 |            3
(2 rows)

INSERT 0 2
```

老周說：「存進去後又變成 12.500 和 28.000，因為固定欄位會依自己的設定保存小數位數。」

```
UPDATE weight_demo
SET weight = trim_scale(weight)
WHERE weight IS NOT NULL
RETURNING id, item, weight;
```

淑芬說：「更新原本沒有限制小數位數的資料表。」

```
 id |  item  | weight 
----+--------+--------
  1 | 咖啡豆 |   12.5
  2 | 茶包   |     28
  3 | 糖包   | 0.0123
  4 | 紙杯   |   1200
  5 | 攪拌棒 |  -3.25
(5 rows)

UPDATE 5
```

阿哲說：「更新了五筆，咖啡豆保存為 12.5，茶包保存為 28。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.weight_demo') IS NULL
   AND to_regclass('public.fixed_weight_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，兩張示範資料表都已經不在了。」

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

淑芬說：「trim_scale 適合在不改變數值的情況下，讓整數和小數都顯示得簡潔一點。」

阿哲說：「如果資料存在固定小數位數的欄位，取出資料顯示時再使用 trim_scale 就可以了。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十六篇終端機畫面：用 trim_scale 去掉小數末尾多餘的零](/images/posts/pg-150-trim-scale/terminal.png)
