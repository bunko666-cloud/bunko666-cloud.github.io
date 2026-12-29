---
title: "用 jsonb_set_lax 處理商品資料中的空值"
date: 2026-12-29T08:27:42+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JSON", "jsonb_set_lax", "jsonb_set"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 NOT ENFORCED 先整理舊資料再啟用檢查條件，這一篇比較 jsonb_set 和 jsonb_set_lax，示範新值為空值時保留原資料、寫入 JSON 的 null 或刪除鍵，並依提供的資料更新商品。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 NOT ENFORCED 先整理舊資料再啟用檢查條件](/posts/pg-154-not-enforced/)

# 用 jsonb_set_lax 處理商品資料中的空值

淑芬說：「我要更新商品的 JSON 資料，但有些新資料沒有填城市，不想讓整筆商品資料都變成空值。」

阿哲說：「可以用 jsonb_set_lax，指定遇到空值時要怎麼處理。」

老周說：「每種處理方式都試試看，再決定用哪一種。」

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
CREATE TABLE product_demo (id integer PRIMARY KEY, details jsonb);
```

老周說：「建立商品示範表 product_demo。」

```
CREATE TABLE
```

```
INSERT INTO product_demo VALUES
 (1,'{"item":"咖啡豆","city":"台中"}'),
 (2,'{"item":"茶包"}');
```

淑芬說：「放入兩筆商品。咖啡豆有城市，茶包沒有城市這個鍵。」

```
INSERT 0 2
```

阿哲說：「回覆 INSERT 0 2。」

```
SELECT * FROM product_demo ORDER BY id;
```

老周說：「先看原始資料。」

```
 id |              details               
----+------------------------------------
  1 | {"city": "台中", "item": "咖啡豆"}
  2 | {"item": "茶包"}
(2 rows)
```

淑芬說：「咖啡豆的城市是台中，茶包只有品項名稱。」

```
SELECT id,
 jsonb_set(details, ARRAY['city'], NULL) AS normal_set,
 jsonb_set_lax(details, ARRAY['city'], NULL) AS default_lax
FROM product_demo ORDER BY id;
```

阿哲說：「把新值設為空值，比較 jsonb_set 和預設的 jsonb_set_lax。」

```
 id | normal_set |           default_lax            
----+------------+----------------------------------
  1 |            | {"city": null, "item": "咖啡豆"}
  2 |            | {"city": null, "item": "茶包"}
(2 rows)
```

老周說：「jsonb_set 讓整筆結果都是空值。jsonb_set_lax 預設保留其他內容，只把 city 設成 JSON 裡的 null。」

```
SAVEPOINT reject_null;
```

淑芬說：「設定儲存點，測試不允許空值的方式。」

```
SAVEPOINT
```

```
SELECT jsonb_set_lax(details, ARRAY['city'], NULL, true,
                       'raise_exception')
FROM product_demo WHERE id = 1;
```

阿哲說：「使用 raise_exception，要求遇到空值時回報錯誤。」

```
ERROR:  JSON value must not be null
DETAIL:  Exception was raised because null_value_treatment is "raise_exception".
HINT:  To avoid, either change the null_value_treatment argument or ensure that an SQL NULL is not passed.
```

老周說：「資料庫回報錯誤，表示 JSON 的值不可以是空值。」

```
ROLLBACK TO SAVEPOINT reject_null;
```

淑芬說：「退回儲存點。」

```
ROLLBACK
```

```
SELECT id,
 jsonb_set_lax(details, ARRAY['city'], NULL, true, 'return_target') AS keep_original,
 jsonb_set_lax(details, ARRAY['city'], NULL, true, 'use_json_null') AS json_null,
 jsonb_set_lax(details, ARRAY['city'], NULL, true, 'delete_key') AS delete_key
FROM product_demo ORDER BY id;
```

阿哲說：「比較另外三種處理方式：保留原資料、寫入 JSON 的 null，以及刪除這個鍵。」

```
 id |           keep_original            |            json_null             |     delete_key     
----+------------------------------------+----------------------------------+--------------------
  1 | {"city": "台中", "item": "咖啡豆"} | {"city": null, "item": "咖啡豆"} | {"item": "咖啡豆"}
  2 | {"item": "茶包"}                   | {"city": null, "item": "茶包"}   | {"item": "茶包"}
(2 rows)
```

老周說：「return_target 保留原本的內容。use_json_null 建立或改寫 city，把它設成 null。delete_key 則刪除 city。」

```
SELECT id,
 jsonb_set_lax(details, ARRAY['status'], '"待配送"') AS with_create,
 jsonb_set_lax(details, ARRAY['status'], '"待配送"', false) AS without_create
FROM product_demo ORDER BY id;
```

淑芬說：「新值不是空值時，試試看新增原本不存在的 status。」

```
 id |                      with_create                       |           without_create           
----+--------------------------------------------------------+------------------------------------
  1 | {"city": "台中", "item": "咖啡豆", "status": "待配送"} | {"city": "台中", "item": "咖啡豆"}
  2 | {"item": "茶包", "status": "待配送"}                   | {"item": "茶包"}
(2 rows)
```

阿哲說：「create_if_missing 預設是 true，所以兩筆都新增了 status。設為 false 時，原本不存在的鍵就不會新增。」

```
UPDATE product_demo AS p
SET details = jsonb_set_lax(
 p.details, ARRAY['city'], to_jsonb(changes.city), true, 'delete_key')
FROM (VALUES (1,CAST(NULL AS text)),(2,'基隆')) AS changes(id, city)
WHERE p.id = changes.id
RETURNING p.id, p.details;
```

老周說：「依提供的資料更新兩筆商品：第一筆給空值並刪除鍵，第二筆給基隆。」

```
 id |             details              
----+----------------------------------
  1 | {"item": "咖啡豆"}
  2 | {"city": "基隆", "item": "茶包"}
(2 rows)

UPDATE 2
```

淑芬說：「咖啡豆的 city 已被刪除，茶包新增了城市基隆。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.product_demo') IS NULL AS demo_removed;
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

老周說：「jsonb_set_lax 可以在同一個更新中處理有值和沒有值的資料。」

淑芬說：「如果希望兩個商品都保留這個鍵，可以用 use_json_null；不需要的話，就用 delete_key。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十一篇終端機畫面：用 jsonb_set_lax 處理商品資料中的空值](/images/posts/pg-155-jsonb-set-lax/terminal.png)
