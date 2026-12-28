---
title: "用 jsonb_set 修改 JSON 資料"
date: 2026-12-29T05:55:46+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JSON", "jsonb"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用大型物件存放二進位資料，這一篇修改 jsonb 裡的內容。在交易裡建立示範資料表 order_json_demo，放入一筆杯套的採購資料。用 jsonb_set 把數量從 60 改成 72，修改內層的送貨城市，並比較欄位不存在時的兩種寫法。再用 jsonb_insert 在陣列裡加入標籤，用兩個直線合併欄位，接著移除空值欄位和外層、內層的欄位。最後撤回整個交易，示範資料表不在了，purchase 和 vendor 沒有改變。"
---

上一篇：[用大型物件存放二進位資料](/posts/pg-105-large-object/)

# 用 jsonb_set 修改 JSON 資料

淑芬說：「供應商傳來的採購資料，有些是用 JSON 存的。數量或送貨地點改了，要整份重寫嗎。」

阿哲說：「不用。PostgreSQL 可以只改 jsonb 裡指定的欄位。第五十二篇[把一筆資料寫成 JSON](/posts/pg-36-json/)談過怎麼建立 JSON、取出欄位，今天接著看怎麼修改和移除。」

老周說：「改之前能先看看改完的樣子嗎。我習慣先核對再寫入。」

阿哲說：「可以先用 SELECT 看結果，確認後再用 UPDATE 寫回。今天全部放在一個交易裡，最後撤回。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
BEGIN;
```

淑芬說：「先開始一個交易。」

```
BEGIN
```

阿哲說：「回覆 BEGIN。提示從等號大於變成等號星號大於，表示現在在交易裡。」

```
CREATE TABLE order_json_demo (id integer, doc jsonb);
```

老周說：「建立一張示範資料表 order_json_demo，id 記編號，doc 用 jsonb 存整份資料。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO order_json_demo VALUES (1, '{"item":"杯套","qty":60,"delivery":{"city":"台中"},"tags":["新貨"]}');
```

阿哲說：「放入一筆杯套的資料，數量 60，送到台中，標籤是新貨。」

```
INSERT 0 1
```

老周說：「回覆 INSERT 0 1，寫入了一筆。」

```
SELECT id, doc FROM order_json_demo;
```

淑芬說：「看看存進去的內容。」

```
 id |                                     doc                                     
----+-----------------------------------------------------------------------------
  1 | {"qty": 60, "item": "杯套", "tags": ["新貨"], "delivery": {"city": "台中"}}
(1 row)
```

阿哲說：「只有一筆，id 是 1。qty 是 60，item 是杯套，tags 裡有新貨，delivery 裡的 city 是台中。」

```
SELECT jsonb_set(doc, '{qty}', '72') AS changed FROM order_json_demo;
```

老周說：「杯套改訂 72 個。先用 jsonb_set 看看改完的樣子。第一個參數是原本的 doc，第二個參數 {qty} 指出要改哪個欄位，第三個參數 72 是新的 JSON 值。」

```
                                   changed                                   
-----------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "tags": ["新貨"], "delivery": {"city": "台中"}}
(1 row)
```

淑芬說：「結果裡的 qty 是 72，其他欄位和原本一樣。」

```
SELECT id, doc FROM order_json_demo;
```

阿哲說：「那資料表裡存的呢。」

```
 id |                                     doc                                     
----+-----------------------------------------------------------------------------
  1 | {"qty": 60, "item": "杯套", "tags": ["新貨"], "delivery": {"city": "台中"}}
(1 row)
```

老周說：「資料表裡的 qty 還是 60。剛才只是查詢，沒有寫回去。」

```
UPDATE order_json_demo SET doc = jsonb_set(doc, '{qty}', '72') WHERE id = 1 RETURNING doc;
```

淑芬說：「核對好了，就用 UPDATE 把新的內容寫回 doc，加上 RETURNING 直接看寫入後的結果。」

```
                                     doc                                     
-----------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "tags": ["新貨"], "delivery": {"city": "台中"}}
(1 row)

UPDATE 1
```

阿哲說：「回覆 UPDATE 1，這筆的 qty 現在是 72。」

```
UPDATE order_json_demo SET doc = jsonb_set(doc, '{delivery,city}', '"台北"') WHERE id = 1 RETURNING doc;
```

淑芬說：「送貨地點也要改成台北。delivery 裡面還有一層 city，只改裡面那一層。」

```
                                     doc                                     
-----------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "tags": ["新貨"], "delivery": {"city": "台北"}}
(1 row)

UPDATE 1
```

老周說：「delivery 裡的 city 從台中變成台北，回覆 UPDATE 1。」

```
SELECT jsonb_set(doc, '{note}', '"急件"', false) AS unchanged FROM order_json_demo;
```

阿哲說：「剛才的路徑寫成 {delivery,city}，用逗號分開每一層。新的值是文字，所以台北外面加了雙引號，表示它是 JSON 的文字。如果要改的欄位原本不存在，可以決定要不要新增。先把第四個參數設成 false，試著設定 note。」

```
                                  unchanged                                  
-----------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "tags": ["新貨"], "delivery": {"city": "台北"}}
(1 row)
```

淑芬說：「結果沒有多出 note，內容和剛才一樣。」

```
SELECT jsonb_set(doc, '{note}', '"急件"') AS added FROM order_json_demo;
```

老周說：「不寫第四個參數呢。」

```
                                            added                                            
---------------------------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "note": "急件", "tags": ["新貨"], "delivery": {"city": "台北"}}
(1 row)
```

阿哲說：「這次多了 note，值是急件。第四個參數預設是 true，欄位不存在時會新增。這兩次都是 SELECT，沒有寫回資料表。」

```
UPDATE order_json_demo SET doc = jsonb_insert(doc, '{tags,0}', '"補貨"') WHERE id = 1 RETURNING doc;
```

淑芬說：「標籤也想多加一個補貨，原本的新貨要留著。」

```
                                         doc                                         
-------------------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "tags": ["補貨", "新貨"], "delivery": {"city": "台北"}}
(1 row)

UPDATE 1
```

阿哲說：「用 jsonb_insert 可以在陣列裡插入。路徑 {tags,0} 的 0 是第一個位置。現在 tags 裡先是補貨，再來是新貨，回覆 UPDATE 1。」

```
UPDATE order_json_demo SET doc = doc || '{"supplier":"青山紙品","note":null}'::jsonb WHERE id = 1 RETURNING doc;
```

老周說：「我想一次補上供應商和備註。用兩個直線可以把另一個 jsonb 物件合併進來。」

```
                                                            doc                                                            
---------------------------------------------------------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "note": null, "tags": ["補貨", "新貨"], "delivery": {"city": "台北"}, "supplier": "青山紙品"}
(1 row)

UPDATE 1
```

淑芬說：「多了 supplier，值是青山紙品，也多了 note，值是 null。回覆 UPDATE 1。」

```
UPDATE order_json_demo SET doc = jsonb_strip_nulls(doc) WHERE id = 1 RETURNING doc;
```

阿哲說：「合併時，如果外層有同名的欄位，右邊的值會蓋掉左邊的值。現在 note 是 null，可以用 jsonb_strip_nulls 移除物件裡值為 null 的欄位。」

```
                                                     doc                                                     
-------------------------------------------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "tags": ["補貨", "新貨"], "delivery": {"city": "台北"}, "supplier": "青山紙品"}
(1 row)

UPDATE 1
```

老周說：「note 不見了，supplier 還是青山紙品，其他欄位也都在。」

```
UPDATE order_json_demo SET doc = doc - 'tags' WHERE id = 1 RETURNING doc;
```

淑芬說：「這份資料先不用標籤了，把整個 tags 拿掉。」

```
                                        doc                                        
-----------------------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "delivery": {"city": "台北"}, "supplier": "青山紙品"}
(1 row)

UPDATE 1
```

阿哲說：「用減號後面寫欄位名稱，可以移除最外層的欄位。現在 tags 整個不在了，回覆 UPDATE 1。」

```
UPDATE order_json_demo SET doc = doc #- '{delivery,city}' WHERE id = 1 RETURNING doc;
```

老周說：「如果只要移除內層的城市呢。」

```
                                 doc                                 
---------------------------------------------------------------------
 {"qty": 72, "item": "杯套", "delivery": {}, "supplier": "青山紙品"}
(1 row)

UPDATE 1
```

阿哲說：「用井字號加減號，後面寫路徑 {delivery,city}。現在 delivery 還在，但裡面變成空的物件，qty 72、item 杯套和 supplier 青山紙品都留著。」

```
ROLLBACK;
```

淑芬說：「示範到這裡，把整個交易撤回。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.order_json_demo') IS NULL AS demo_removed;
```

阿哲說：「確認一下示範資料表。to_regclass 找不到這個名稱時會回傳空值。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「demo_removed 是 t，示範資料表已經不在了。」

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

阿哲說：「只有 purchase 和 vendor。」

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

老周說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

淑芬說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「只有 plpgsql。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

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

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

老周說：「jsonb_set 會算出修改後的內容，要用 UPDATE 才會寫回資料表。路徑可以指到內層的欄位，欄位不存在時，預設會新增。」

阿哲說：「今天把杯套的數量從 60 改成 72，送貨城市從台中改成台北，又在標籤裡加入補貨、合併供應商，最後移除了幾個欄位。整個交易撤回後，order_json_demo 不在了，purchase 和 vendor 沒有改變。」

淑芬說：「以後供應商改了其中一項，我可以先查詢看結果，核對好再寫回去。」

下面是實際在終端機跑過的畫面。

![第一百二十二篇終端機畫面：用 jsonb_set 修改 JSON 資料](/images/posts/pg-106-jsonb-set/terminal.png)
