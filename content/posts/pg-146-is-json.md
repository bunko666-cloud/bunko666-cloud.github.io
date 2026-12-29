---
title: "用 IS JSON 檢查匯入的文字格式"
date: 2026-12-29T08:02:06+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JSON", "IS JSON"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇比較複合外鍵的 MATCH FULL 和 MATCH SIMPLE，這一篇用 IS JSON 檢查供應商傳來的文字，分辨物件、陣列和單一值，找出重複的鍵，再保存通過檢查的資料。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[比較複合外鍵的 MATCH FULL 和 MATCH SIMPLE](/posts/pg-145-foreign-key-match-full/)

# 用 IS JSON 檢查匯入的文字格式

淑芬說：「供應商傳來一批以文字保存的進貨資料，我要先確認哪些是正確的 JSON，再匯入資料庫。」

阿哲說：「可以用 IS JSON，不必先轉換文字，就能檢查格式。」

老周說：「有些資料可能完全沒填，我們把幾種情況都放進來。」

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
CREATE TABLE import_demo (id integer PRIMARY KEY, payload text);
```

老周說：「建立匯入示範表 import_demo，用 text 保存原始文字。」

```
CREATE TABLE
```

```
INSERT INTO import_demo VALUES
 (1,'{"item":"咖啡豆","qty":12}'),
 (2,'["茶包","糖包"]'),
 (3,'42'),
 (4,'紙杯 12'),
 (5,'{"item":"茶包","item":"糖包"}'),
 (6,''),
 (7,NULL);
```

淑芬說：「放入七筆資料，包含物件、陣列、數字、一般文字、重複的鍵、空字串和空值。」

```
INSERT 0 7
```

阿哲說：「回覆 INSERT 0 7。」

```
SELECT id, payload,
 payload IS JSON AS is_json,
 payload IS JSON OBJECT AS is_object,
 payload IS JSON ARRAY AS is_array,
 payload IS JSON SCALAR AS is_scalar
FROM import_demo ORDER BY id;
```

老周說：「分別檢查是不是 JSON，以及屬於哪一種 JSON。」

```
 id |            payload            | is_json | is_object | is_array | is_scalar 
----+-------------------------------+---------+-----------+----------+-----------
  1 | {"item":"咖啡豆","qty":12}    | t       | t         | f        | f
  2 | ["茶包","糖包"]               | t       | f         | t        | f
  3 | 42                            | t       | f         | f        | t
  4 | 紙杯 12                       | f       | f         | f        | f
  5 | {"item":"茶包","item":"糖包"} | t       | t         | f        | f
  6 |                               | f       | f         | f        | f
  7 |                               |         |           |          | 
(7 rows)
```

淑芬說：「第一、二、三、五筆都是 JSON，分別是物件、陣列、單一值和物件。第四筆一般文字和第六筆空字串不是 JSON。第七筆是空值，檢查結果也是空值。」

```
SELECT id, payload,
 payload IS NOT JSON AS not_json
FROM import_demo
WHERE payload IS NOT JSON OR payload IS NULL
ORDER BY id;
```

阿哲說：「找出不是 JSON 的資料，也把空值一起列出。」

```
 id | payload | not_json 
----+---------+----------
  4 | 紙杯 12 | t
  6 |         | t
  7 |         | 
(3 rows)
```

老周說：「第四和第六筆的 IS NOT JSON 是 t。第七筆仍是空值，所以要另外加上 IS NULL 才能找得到。」

```
SELECT id, payload,
 payload IS JSON OBJECT AS any_object,
 payload IS JSON OBJECT WITH UNIQUE KEYS AS unique_object
FROM import_demo
WHERE id IN (1,5)
ORDER BY id;
```

淑芬說：「加上 WITH UNIQUE KEYS，檢查同一個物件裡的鍵有沒有重複。」

```
 id |            payload            | any_object | unique_object 
----+-------------------------------+------------+---------------
  1 | {"item":"咖啡豆","qty":12}    | t          | t
  5 | {"item":"茶包","item":"糖包"} | t          | f
(2 rows)
```

阿哲說：「第五筆有兩個 item，它是 JSON 物件，但沒有通過鍵不可重複的檢查。」

```
WITH valid AS MATERIALIZED (
 SELECT id, payload FROM import_demo
 WHERE payload IS JSON OBJECT WITH UNIQUE KEYS
)
SELECT id, CAST(payload AS jsonb) ->> 'item' AS item
FROM valid ORDER BY id;
```

老周說：「先篩選出沒有重複鍵的物件，再轉換成 jsonb，取出品項。」

```
 id |  item  
----+--------
  1 | 咖啡豆
(1 row)
```

淑芬說：「目前只有第一筆，取出的品項是咖啡豆。」

```
CREATE TABLE accepted_demo (
 id integer PRIMARY KEY,
 payload text NOT NULL
   CHECK (payload IS JSON OBJECT WITH UNIQUE KEYS)
);
```

阿哲說：「建立 accepted_demo，把同樣的檢查寫進 CHECK 條件，並要求內容不可為空值。」

```
CREATE TABLE
```

```
INSERT INTO accepted_demo
SELECT id, payload FROM import_demo
WHERE payload IS JSON OBJECT WITH UNIQUE KEYS
RETURNING id, payload;
```

老周說：「把通過檢查的資料放入 accepted_demo。」

```
 id |          payload           
----+----------------------------
  1 | {"item":"咖啡豆","qty":12}
(1 row)

INSERT 0 1
```

淑芬說：「寫入了第一筆。」

```
SAVEPOINT invalid_check;
```

阿哲說：「設定儲存點，測試格式不對的資料。」

```
SAVEPOINT
```

```
INSERT INTO accepted_demo VALUES (4,'紙杯 12');
```

老周說：「試著把第四筆的一般文字直接寫入。」

```
ERROR:  new row for relation "accepted_demo" violates check constraint "accepted_demo_payload_check"
DETAIL:  Failing row contains (4, 紙杯 12).
```

淑芬說：「CHECK 條件拒絕了這筆資料。」

```
ROLLBACK TO SAVEPOINT invalid_check;
```

阿哲說：「退回儲存點。」

```
ROLLBACK
```

```
UPDATE import_demo
SET payload = '{"item":"紙杯","qty":12}'
WHERE id = 4
RETURNING id, payload, payload IS JSON OBJECT AS is_object;
```

老周說：「把原始資料的第四筆改成正確的 JSON。」

```
 id |         payload          | is_object 
----+--------------------------+-----------
  4 | {"item":"紙杯","qty":12} | t
(1 row)

UPDATE 1
```

淑芬說：「第四筆現在是物件，品項是紙杯，數量是 12，檢查結果為 t。」

```
INSERT INTO accepted_demo
SELECT id, payload FROM import_demo
WHERE payload IS JSON OBJECT WITH UNIQUE KEYS
ON CONFLICT (id) DO NOTHING
RETURNING id, payload;
```

阿哲說：「重新匯入通過檢查的資料，已存在的編號就略過。」

```
 id |         payload          
----+--------------------------
  4 | {"item":"紙杯","qty":12}
(1 row)

INSERT 0 1
```

老周說：「這次只新增修正後的第四筆，第一筆沒有重複寫入。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.import_demo') IS NULL
   AND to_regclass('public.accepted_demo') IS NULL AS demo_removed;
```

老周說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，兩張示範資料表都已經不在了。」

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

阿哲說：「IS JSON 會接受物件、陣列和單一值。如果只收物件，就用 IS JSON OBJECT，需要時再加 WITH UNIQUE KEYS。」

老周說：「格式不對的資料和原本就是空值的資料，要分開找出來處理。」

淑芬說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十二篇終端機畫面：用 IS JSON 檢查匯入的文字格式](/images/posts/pg-146-is-json/terminal.png)
