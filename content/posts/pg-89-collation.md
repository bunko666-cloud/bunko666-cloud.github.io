---
title: "用排序規則決定文字的排列順序"
date: 2026-12-29T04:24:40+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "排序規則", "collation", "ORDER BY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 CLUSTER 依索引順序重寫資料表，這一篇用排序規則決定文字的排列順序。island_light 的 datcollate 是 C.UTF-8，purchase 的 item 用的是 default。用反斜線 dOS 看到 C、default、C.utf8 和 zh 開頭的 ICU 排序規則。示範資料表寫進 Apple、apple、Banana、banana、cherry、Cherry 和五個中文品名。預設排序規則和 C 排出來的順序相同，大寫在小寫前面。en-US-x-icu 改成小寫在大寫前面。zh-Hant-TW-x-icu 把中文排到英文前面，中文之間的順序也不同。比較 apple 和 Banana 時，預設是不小於，en-US-x-icu 是小於。自己建立的 ci_demo 不分大小寫，apple 等於 Apple，找出等於 APPLE 的有 Apple 和 apple。欄位可以指定排序規則。不存在的排序規則名稱出現 does not exist。最後刪除示範資料表和 ci_demo，purchase 和 vendor 沒有改變。"
---

上一篇：[用 CLUSTER 依索引順序重寫資料表](/posts/pg-88-cluster/)

# 用排序規則決定文字的排列順序

淑芬說：「上一篇用 CLUSTER 依索引順序重寫資料表。文字用 ORDER BY 排序的時候，順序是怎麼決定的。」

阿哲說：「由排序規則決定。排序規則是 collation，決定文字怎麼比較大小，也決定 ORDER BY 排出來的順序。」

老周說：「同一批文字，換一種排序規則，順序會不一樣嗎。」

阿哲說：「有可能。今天先看這個資料庫有哪些排序規則，再用示範資料表比較幾種排序規則排出來的順序。」

淑芬說：「會改 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表和自己建立的排序規則，最後都會刪掉。資料庫本身的排序規則設定也不改。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，已經連進 island_light。」

阿哲說：「先看 island_light 這個資料庫本身用的是哪一種排序規則。」

```
SELECT datname, datcollate, datctype FROM pg_database WHERE datname = current_database();
```

```
   datname    | datcollate | datctype 
--------------+------------+----------
 island_light | C.UTF-8    | C.UTF-8
(1 row)
```

老周說：「datcollate 和 datctype 都是 C.UTF-8。這是建立資料庫時定下的排序規則和字元分類。」

阿哲說：「再看 purchase 的 item 欄位用的是哪一個排序規則。」

```
SELECT pg_collation_for(item) AS item_collation FROM purchase LIMIT 1;
```

```
 item_collation 
----------------
 "default"
(1 row)
```

淑芬說：「item_collation 是 "default"。default 表示沿用資料庫的預設排序規則。」

阿哲說：「用反斜線 d 看 purchase 的定義，看 Collation 這一欄。」

```
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「item 和 supplier 是 text，Collation 這一欄是空的。沒有另外指定時，欄位用的就是資料庫的預設排序規則，定義裡不另外寫出名稱。」

阿哲說：「用反斜線 dOS 看這個資料庫裡有哪些排序規則。全部列出來很長，先看名稱是 C 的那一個。名稱裡有大寫字母時，要加上雙引號。」

```
\dOS "C"
```

```
                                  List of collations
   Schema   | Name | Provider | Collate | Ctype | Locale | ICU Rules | Deterministic? 
------------+------+----------+---------+-------+--------+-----------+----------------
 pg_catalog | C    | libc     | C       | C     |        |           | yes
(1 row)
```

淑芬說：「C 的 Provider 是 libc，Collate 和 Ctype 都是 C，Deterministic 是 yes。」

阿哲說：「再看 default。」

```
\dOS default
```

```
                                   List of collations
   Schema   |  Name   | Provider | Collate | Ctype | Locale | ICU Rules | Deterministic? 
------------+---------+----------+---------+-------+--------+-----------+----------------
 pg_catalog | default | default  |         |       |        |           | yes
(1 row)
```

老周說：「default 的 Provider 是 default，Deterministic 是 yes。」

阿哲說：「再看 C.utf8。」

```
\dOS "C.utf8"
```

```
                                   List of collations
   Schema   |  Name  | Provider | Collate | Ctype  | Locale | ICU Rules | Deterministic? 
------------+--------+----------+---------+--------+--------+-----------+----------------
 pg_catalog | C.utf8 | libc     | C.utf8  | C.utf8 |        |           | yes
(1 row)
```

淑芬說：「C.utf8 的 Provider 是 libc，Collate 和 Ctype 都是 C.utf8。」

阿哲說：「再看名稱以 zh 開頭的排序規則。」

```
\dOS zh*
```

```
                                          List of collations
   Schema   |       Name       | Provider | Collate | Ctype |   Locale   | ICU Rules | Deterministic? 
------------+------------------+----------+---------+-------+------------+-----------+----------------
 pg_catalog | zh-Hans-CN-x-icu | icu      |         |       | zh-Hans-CN |           | yes
 pg_catalog | zh-Hans-HK-x-icu | icu      |         |       | zh-Hans-HK |           | yes
 pg_catalog | zh-Hans-MO-x-icu | icu      |         |       | zh-Hans-MO |           | yes
 pg_catalog | zh-Hans-MY-x-icu | icu      |         |       | zh-Hans-MY |           | yes
 pg_catalog | zh-Hans-SG-x-icu | icu      |         |       | zh-Hans-SG |           | yes
 pg_catalog | zh-Hans-x-icu    | icu      |         |       | zh-Hans    |           | yes
 pg_catalog | zh-Hant-HK-x-icu | icu      |         |       | zh-Hant-HK |           | yes
 pg_catalog | zh-Hant-MO-x-icu | icu      |         |       | zh-Hant-MO |           | yes
 pg_catalog | zh-Hant-MY-x-icu | icu      |         |       | zh-Hant-MY |           | yes
 pg_catalog | zh-Hant-TW-x-icu | icu      |         |       | zh-Hant-TW |           | yes
 pg_catalog | zh-Hant-x-icu    | icu      |         |       | zh-Hant    |           | yes
 pg_catalog | zh-x-icu         | icu      |         |       | zh         |           | yes
(12 rows)
```

老周說：「列出 12 個，Provider 都是 icu，Deterministic 都是 yes。裡面有 zh-Hant-TW-x-icu，Locale 是 zh-Hant-TW。」

阿哲說：「建立示範資料表 collation_demo，只有 name 一欄。」

```
CREATE TABLE collation_demo (name text);
```

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

阿哲說：「寫進十一筆：Apple、apple、Banana、banana、cherry、Cherry，以及咖啡豆、茶包、糖包、紙杯、攪拌棒。」

```
INSERT INTO collation_demo VALUES ('Apple'), ('apple'), ('Banana'), ('banana'), ('cherry'), ('Cherry'), ('咖啡豆'), ('茶包'), ('糖包'), ('紙杯'), ('攪拌棒');
```

```
INSERT 0 11
```

老周說：「INSERT 0 11，寫進了十一筆。」

阿哲說：「先用預設排序規則，依 name 排序。」

```
SELECT name FROM collation_demo ORDER BY name;
```

```
  name  
--------
 Apple
 Banana
 Cherry
 apple
 banana
 cherry
 咖啡豆
 攪拌棒
 糖包
 紙杯
 茶包
(11 rows)
```

淑芬說：「排出來是 Apple、Banana、Cherry、apple、banana、cherry，接著咖啡豆、攪拌棒、糖包、紙杯、茶包。大寫字母排在小寫字母前面，中文排在英文後面。」

阿哲說：「同一句查詢，在 name 後面加上 COLLATE "C"，改用 C 排序規則。」

```
SELECT name FROM collation_demo ORDER BY name COLLATE "C";
```

```
  name  
--------
 Apple
 Banana
 Cherry
 apple
 banana
 cherry
 咖啡豆
 攪拌棒
 糖包
 紙杯
 茶包
(11 rows)
```

老周說：「順序和預設排序規則一樣，仍是 Apple、Banana、Cherry、apple、banana、cherry，接著咖啡豆、攪拌棒、糖包、紙杯、茶包。這組資料在這兩種排序規則下，排出來的順序相同。」

阿哲說：「再改用 en-US-x-icu。」

```
SELECT name FROM collation_demo ORDER BY name COLLATE "en-US-x-icu";
```

```
  name  
--------
 apple
 Apple
 banana
 Banana
 cherry
 Cherry
 咖啡豆
 攪拌棒
 糖包
 紙杯
 茶包
(11 rows)
```

淑芬說：「排出來是 apple、Apple、banana、Banana、cherry、Cherry，接著咖啡豆、攪拌棒、糖包、紙杯、茶包。同一個英文字，小寫排在大寫前面，和預設排序規則相反。中文仍排在英文後面，中文之間的順序也和預設一樣。」

阿哲說：「再改用 zh-Hant-TW-x-icu。」

```
SELECT name FROM collation_demo ORDER BY name COLLATE "zh-Hant-TW-x-icu";
```

```
  name  
--------
 咖啡豆
 紙杯
 茶包
 糖包
 攪拌棒
 apple
 Apple
 banana
 Banana
 cherry
 Cherry
(11 rows)
```

老周說：「排出來是咖啡豆、紙杯、茶包、糖包、攪拌棒，接著 apple、Apple、banana、Banana、cherry、Cherry。中文排到英文前面，中文之間的順序也和預設不同。英文部分則是小寫在大寫前面。」

阿哲說：「排序規則也會影響比較的結果。比較 apple 和 Banana 誰比較小。」

```
SELECT 'apple' < 'Banana' AS default_lt, 'apple' < 'Banana' COLLATE "en-US-x-icu" AS icu_lt;
```

```
 default_lt | icu_lt 
------------+--------
 f          | t
(1 row)
```

淑芬說：「default_lt 是 f，icu_lt 是 t。用預設排序規則時，apple 不小於 Banana。用 en-US-x-icu 時，apple 小於 Banana。」

阿哲說：「再比較 apple 和 Apple 是否相等。」

```
SELECT 'apple' = 'Apple' AS default_eq, 'apple' = 'Apple' COLLATE "en-US-x-icu" AS icu_eq;
```

```
 default_eq | icu_eq 
------------+--------
 f          | f
(1 row)
```

老周說：「default_eq 是 f，icu_eq 也是 f。en-US-x-icu 會改變大小寫的排列先後，但 apple 和 Apple 仍然不相等。」

阿哲說：「如果希望比較時不分大小寫，可以建立一個不分大小寫的排序規則。建立 ci_demo，provider 用 icu，locale 用 und-u-ks-level2，deterministic 設成 false。」

```
CREATE COLLATION ci_demo (provider = icu, locale = 'und-u-ks-level2', deterministic = false);
```

```
CREATE COLLATION
```

淑芬說：「回覆 CREATE COLLATION。」

阿哲說：「用反斜線 dOS 看 ci_demo。」

```
\dOS ci_demo
```

```
                                      List of collations
 Schema |  Name   | Provider | Collate | Ctype |     Locale      | ICU Rules | Deterministic? 
--------+---------+----------+---------+-------+-----------------+-----------+----------------
 public | ci_demo | icu      |         |       | und-u-ks-level2 |           | no
(1 row)
```

老周說：「ci_demo 在 public，Provider 是 icu，Locale 是 und-u-ks-level2，Deterministic 是 no。」

阿哲說：「用 ci_demo 比較 apple 和 Apple，以及 apple 和 APPLE。」

```
SELECT 'apple' = 'Apple' COLLATE ci_demo AS ci_eq, 'apple' = 'APPLE' COLLATE ci_demo AS ci_eq_upper;
```

```
 ci_eq | ci_eq_upper 
-------+-------------
 t     | t
(1 row)
```

淑芬說：「ci_eq 是 t，ci_eq_upper 也是 t。用這個排序規則時，apple 和 Apple 相等，apple 和 APPLE 也相等。」

阿哲說：「在 WHERE 裡用 ci_demo，找出等於 APPLE 的 name。」

```
SELECT name FROM collation_demo WHERE name = 'APPLE' COLLATE ci_demo;
```

```
 name  
-------
 Apple
 apple
(2 rows)
```

老周說：「找到 Apple 和 apple 兩筆。比較不分大小寫，所以這兩筆都符合。」

阿哲說：「再用 ci_demo 依 name 排序。」

```
SELECT name FROM collation_demo ORDER BY name COLLATE ci_demo;
```

```
  name  
--------
 apple
 Apple
 Banana
 banana
 Cherry
 cherry
 咖啡豆
 攪拌棒
 糖包
 紙杯
 茶包
(11 rows)
```

淑芬說：「排出來是 apple、Apple、Banana、banana、Cherry、cherry，接著咖啡豆、攪拌棒、糖包、紙杯、茶包。只差大小寫的字排在一起。中文之間的順序和預設排序規則一樣。」

阿哲說：「欄位也可以在建立資料表時指定排序規則。建立 collation_col，name 指定 zh-Hant-TW-x-icu，code 指定 C。」

```
CREATE TABLE collation_col (name text COLLATE "zh-Hant-TW-x-icu", code text COLLATE "C");
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

阿哲說：「看 collation_col 的定義。」

```
\d collation_col
```

```
             Table "public.collation_col"
 Column | Type |    Collation     | Nullable | Default 
--------+------+------------------+----------+---------
 name   | text | zh-Hant-TW-x-icu |          | 
 code   | text | C                |          | 
```

淑芬說：「name 的 Collation 是 zh-Hant-TW-x-icu，code 的 Collation 是 C。欄位指定了排序規則，定義裡就會寫出來。」

阿哲說：「寫進五筆。」

```
INSERT INTO collation_col VALUES ('咖啡豆', 'Apple'), ('紙杯', 'apple'), ('茶包', 'Banana'), ('糖包', 'banana'), ('攪拌棒', 'cherry');
```

```
INSERT 0 5
```

老周說：「INSERT 0 5。」

阿哲說：「依 name 排序，不另外寫 COLLATE。」

```
SELECT name FROM collation_col ORDER BY name;
```

```
  name  
--------
 咖啡豆
 紙杯
 茶包
 糖包
 攪拌棒
(5 rows)
```

淑芬說：「排出來是咖啡豆、紙杯、茶包、糖包、攪拌棒，和前面用 COLLATE "zh-Hant-TW-x-icu" 排出來的中文順序一樣。欄位自己的排序規則會用在這個排序上。」

阿哲說：「依 code 排序。」

```
SELECT code FROM collation_col ORDER BY code;
```

```
  code  
--------
 Apple
 Banana
 apple
 banana
 cherry
(5 rows)
```

老周說：「排出來是 Apple、Banana、apple、banana、cherry。code 指定了 C，大寫排在小寫前面。」

阿哲說：「如果寫了一個不存在的排序規則名稱，看看會怎麼樣。」

```
SELECT name FROM collation_demo ORDER BY name COLLATE "no_such_collation";
```

```
ERROR:  collation "no_such_collation" for encoding "UTF8" does not exist
LINE 1: SELECT name FROM collation_demo ORDER BY name COLLATE "no_su...
                                                      ^
```

淑芬說：「出現 ERROR: collation "no_such_collation" for encoding "UTF8" does not exist。提示仍是 island_light=>，因為這一句不在交易裡。」

阿哲說：「示範用的物件可以刪掉了。先刪 collation_col。」

```
DROP TABLE collation_col;
```

```
DROP TABLE
```

老周說：「回覆 DROP TABLE。」

阿哲說：「再刪 collation_demo。」

```
DROP TABLE collation_demo;
```

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

阿哲說：「最後刪掉自己建立的 ci_demo。」

```
DROP COLLATION ci_demo;
```

```
DROP COLLATION
```

老周說：「回覆 DROP COLLATION。」

阿哲說：「再看一次 ci_demo 還在不在。」

```
\dOS ci_demo
```

```
                                List of collations
 Schema | Name | Provider | Collate | Ctype | Locale | ICU Rules | Deterministic? 
--------+------+----------+---------+-------+--------+-----------+----------------
(0 rows)
```

淑芬說：「列出 0 rows，ci_demo 已經不在了。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor，collation_demo 和 collation_col 都已經不在了。」

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「擴充仍只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。依 item 排出來的順序，和前面預設排序規則排出來的中文順序一樣。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「今天用排序規則決定文字的排列順序。island_light 的 datcollate 是 C.UTF-8，purchase 的 item 用的是 default。示範資料表寫進大小寫不同的英文和五個中文品名。預設排序規則和 C 排出來的順序相同，大寫在小寫前面，中文在英文後面。en-US-x-icu 改成小寫在大寫前面。zh-Hant-TW-x-icu 把中文排到英文前面，中文之間的順序也不同。比較 apple 和 Banana 時，預設是不小於，en-US-x-icu 是小於；apple 和 Apple 在這兩種排序規則下都不相等。自己建立的 ci_demo 不分大小寫，apple 等於 Apple，找出等於 APPLE 的有 Apple 和 apple。欄位指定排序規則之後，定義裡會寫出名稱，排序時就用欄位自己的排序規則。不存在的排序規則名稱出現 does not exist。最後刪除示範資料表和 ci_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零五篇終端機畫面：用排序規則決定文字的排列順序](/images/posts/pg-89-collation/terminal.png)
