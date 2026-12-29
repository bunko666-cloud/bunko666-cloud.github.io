---
title: "綜合演練二：門市 JSON 銷售資料的日結"
date: 2026-12-29T09:20:30+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "JSON", "IS JSON", "normalize", "時區", "ON CONFLICT"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "從收到門市 JSON 銷售資料開始，檢查格式與缺漏欄位、統一商品文字、換算台北時間，再用 INSERT ... ON CONFLICT 寫入銷售表並輸出 JSON 日結報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練一：從供應商 XML 訂單匯入到採購報表](/posts/pg-171-integrated-xml-order-import/)

# 綜合演練二：門市 JSON 銷售資料的日結

淑芬說：「台北店和台中店傳來了 JSON 銷售資料，時間都用 UTC 記錄，商品名稱的寫法也不完全相同。我們來做一次 12 月 28 日的日結。」

阿哲說：「這次會先檢查格式和缺少的欄位，再統一商品文字，依台北時間挑出當天的銷售，最後合併並輸出報表。」

老周說：「這裡接收表的 id 就是門市傳來的銷售編號。整場演練放在同一個交易裡，最後會全部退回。」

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

## 第一階段：建立日結用的資料表

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
CREATE SCHEMA close_demo;
```

老周說：「建立獨立的 close_demo 結構描述，今天要結算 2026 年 12 月 28 日的台北時間銷售。」

```
CREATE SCHEMA
```

```
CREATE TABLE close_demo.incoming (
 id integer PRIMARY KEY,
 raw text NOT NULL
);
```

淑芬說：「建立接收表，先用文字保存門市傳來的原文。」

```
CREATE TABLE
```

```
CREATE TABLE close_demo.sales (
 id integer PRIMARY KEY,
 store text NOT NULL,
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty > 0),
 amount integer NOT NULL CHECK (amount >= 0),
 sold_at timestamptz NOT NULL,
 business_day date NOT NULL
);
```

阿哲說：「建立正式銷售表，以銷售編號為主鍵，數量必須大於零，金額不能是負數。」

```
CREATE TABLE
```

```
INSERT INTO close_demo.sales VALUES
 (1,'台北店','café',1,100,
  '2026-12-27T16:30:00Z','2026-12-28');
```

老周說：「正式銷售表原本已有第一筆，台北店出售一份 café，金額 100。」

```
INSERT 0 1
```

淑芬說：「回覆 INSERT 0 1。」

## 第二階段：接收 JSON 並檢查格式與缺漏欄位

相關文章：[用 IS JSON 檢查匯入的文字格式](/posts/pg-146-is-json/)、[把一筆資料寫成 JSON](/posts/pg-36-json/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[找出還沒填的空值](/posts/pg-17-null/)、[用 num_nonnulls 確保供應商至少有一種聯絡方式](/posts/pg-157-num-nonnulls/)、[把常看的查詢存成檢視](/posts/pg-10-view/)、[用 MATERIALIZED 決定 WITH 查詢要不要先存結果](/posts/pg-119-cte-materialized/)

```
INSERT INTO close_demo.incoming VALUES
 (1,'{"store":"台北店","item":"cafe\u0301"' ||
   ',"qty":2,"amount":200,"time":"2026-12-27T16:30:00Z"}'),
 (2,'{"store":"台中店","item":"\\8336\\5305"' ||
   ',"qty":3,"amount":90,"time":"2026-12-28T04:00:00Z"}'),
 (3,'{"store":"台北店","item":" café "' ||
   ',"qty":1,"amount":100,"time":"2026-12-28T15:30:00Z"}'),
 (4,'{"store":"台中店","item":"茶包"' ||
   ',"qty":2,"amount":60,"time":"2026-12-28T16:05:00Z"}');
```

阿哲說：「收到前四筆門市銷售資料，先存進接收表。」

```
INSERT 0 4
```

老周說：「回覆 INSERT 0 4。」

```
INSERT INTO close_demo.incoming VALUES
 (5,'{"store":"台北店",'),
 (6,'{"store":"台北店","item":"茶包"' ||
   ',"qty":1,"time":"2026-12-28T02:00:00Z"}'),
 (7,'{"store":"台中店","item":"茶包"' ||
   ',"qty":1,"amount":-30,"time":"2026-12-28T03:00:00Z"}'),
 (8,'{"store":"台中店","item":"茶包"' ||
   ',"qty":1,"amount":30,"time":"2026-12-28T08:00:00Z"}');
```

淑芬說：「再存入後四筆資料。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT id,
 raw IS JSON AS is_json,
 raw IS JSON OBJECT WITH UNIQUE KEYS AS unique_object
FROM close_demo.incoming
ORDER BY id;
```

老周說：「先檢查每筆文字是不是 JSON，以及是否為沒有重複欄位的 JSON 物件。」

```
 id | is_json | unique_object 
----+---------+---------------
  1 | t       | t
  2 | t       | t
  3 | t       | t
  4 | t       | t
  5 | f       | f
  6 | t       | t
  7 | t       | t
  8 | t       | t
(8 rows)
```

淑芬說：「只有第五筆格式錯誤，兩項檢查都是 f。其他七筆都是沒有重複欄位的 JSON 物件。」

```
CREATE VIEW close_demo.parsed AS
WITH valid AS MATERIALIZED (
 SELECT id, raw::jsonb AS doc
 FROM close_demo.incoming
 WHERE raw IS JSON OBJECT WITH UNIQUE KEYS
)
SELECT id,
 trim(doc ->> 'store') AS store,
 doc ->> 'item' AS item,
 doc ->> 'qty' AS qty,
 doc ->> 'amount' AS amount,
 doc ->> 'time' AS sold_time
FROM valid;
```

阿哲說：「把格式正確的 JSON 物件展開成檢視，方便後續讀取各個欄位。」

```
CREATE VIEW
```

老周說：「建立好了。第五筆不會進入這個檢視，但它的原文仍保留在接收表裡。」

```
SELECT id,
 num_nulls(NULLIF(store,''), NULLIF(trim(item),''),
           qty, amount, sold_time) AS missing
FROM close_demo.parsed
ORDER BY id;
```

淑芬說：「用 num_nulls 計算每筆缺少幾個必要欄位，空白的門市或商品名稱也算缺漏。」

```
 id | missing 
----+---------
  1 |       0
  2 |       0
  3 |       0
  4 |       0
  6 |       1
  7 |       0
  8 |       0
(7 rows)
```

阿哲說：「第六筆少了一個金額，所以這筆也不匯入，留給台北店補資料。」

## 第三階段：統一商品文字

相關文章：[用 unistr 和 normalize 統一匯入商品文字的編碼形式](/posts/pg-169-unistr-normalize/)

```
SELECT id, item AS original,
 normalize(unistr(trim(item)),NFC) AS product,
 unistr(trim(item)) IS NFC NORMALIZED AS already_nfc
FROM close_demo.parsed
WHERE id IN (1,2,3,8)
ORDER BY id;
```

老周說：「這批資料的商品名稱允許使用反斜線加編碼的寫法。先去掉前後空白，再用 unistr 解碼，最後用 NFC 統一形式。」

```
 id |  original  | product | already_nfc 
----+------------+---------+-------------
  1 | café       | café    | f
  2 | \8336\5305 | 茶包    | t
  3 |  café      | café    | t
  8 | 茶包       | 茶包    | t
(4 rows)
```

淑芬說：「第一筆原本是分解形式的 café，統一成 NFC 後和第三筆相同。第二筆解碼成茶包，第三筆去掉了前後空白。」

## 第四階段：換算台北時間並選出當天銷售

相關文章：[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)、[用 date_add 和 date_subtract 安排跨日光節約時間的送貨](/posts/pg-168-date-add-subtract-timezone/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)

```
SELECT id, sold_time,
 to_char(sold_time::timestamptz AT TIME ZONE 'Asia/Taipei',
         'YYYY-MM-DD HH24:MI') AS taipei_time
FROM close_demo.parsed
ORDER BY id;
```

阿哲說：「時間欄位結尾的 Z 表示 UTC。把時間轉成台北時間查看。」

```
 id |      sold_time       |   taipei_time    
----+----------------------+------------------
  1 | 2026-12-27T16:30:00Z | 2026-12-28 00:30
  2 | 2026-12-28T04:00:00Z | 2026-12-28 12:00
  3 | 2026-12-28T15:30:00Z | 2026-12-28 23:30
  4 | 2026-12-28T16:05:00Z | 2026-12-29 00:05
  6 | 2026-12-28T02:00:00Z | 2026-12-28 10:00
  7 | 2026-12-28T03:00:00Z | 2026-12-28 11:00
  8 | 2026-12-28T08:00:00Z | 2026-12-28 16:00
(7 rows)
```

老周說：「第一筆在 UTC 是 12 月 27 日，換成台北時間已經是 12 月 28 日 00:30。第四筆則是台北時間 12 月 29 日 00:05，留給下一天結算。」

## 第五階段：寫入暫存表並合併正式銷售

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)

```
CREATE TABLE close_demo.staging
 (LIKE close_demo.sales INCLUDING ALL);
```

淑芬說：「依照正式銷售表建立相同結構和限制條件的暫存表。」

```
CREATE TABLE
```

阿哲說：「暫存表也複製了主鍵和檢查條件，可以在進入正式銷售表之前先擋住錯誤。」

```
SAVEPOINT before_staging;
```

老周說：「設定儲存點，準備暫存當天資料。」

```
SAVEPOINT
```

```
INSERT INTO close_demo.staging
SELECT id, store,
 normalize(unistr(trim(item)),NFC),
 qty::integer, amount::integer,
 sold_time::timestamptz,
 (sold_time::timestamptz AT TIME ZONE 'Asia/Taipei')::date
FROM close_demo.parsed
WHERE num_nulls(NULLIF(store,''), NULLIF(trim(item),''),
                qty, amount, sold_time) = 0
 AND (sold_time::timestamptz AT TIME ZONE 'Asia/Taipei')::date
     = DATE '2026-12-28';
```

淑芬說：「只取欄位齊全、而且屬於台北時間 12 月 28 日的資料，轉換後寫入暫存表。」

```
ERROR:  new row for relation "staging" violates check constraint "sales_amount_check"
DETAIL:  Failing row contains (7, 台中店, 茶包, 1, -30, 2026-12-28 11:00:00+08, 2026-12-28).
```

阿哲說：「寫入失敗。第七筆台中店的茶包金額是負 30，違反了金額不能是負數的檢查條件。」

```
ROLLBACK TO SAVEPOINT before_staging;
```

老周說：「退回儲存點，取消這次暫存寫入。」

```
ROLLBACK
```

```
INSERT INTO close_demo.staging
SELECT id, store,
 normalize(unistr(trim(item)),NFC),
 qty::integer, amount::integer,
 sold_time::timestamptz,
 (sold_time::timestamptz AT TIME ZONE 'Asia/Taipei')::date
FROM close_demo.parsed
WHERE num_nulls(NULLIF(store,''), NULLIF(trim(item),''),
                qty, amount, sold_time) = 0
 AND (sold_time::timestamptz AT TIME ZONE 'Asia/Taipei')::date
     = DATE '2026-12-28'
 AND id <> 7;
```

淑芬說：「第七筆留給台中店修正，排除第七筆後重新寫入。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4，剩下四筆成功寫入暫存表。」

```
INSERT INTO close_demo.sales
SELECT * FROM close_demo.staging
ON CONFLICT (id) DO UPDATE
SET store = EXCLUDED.store,
    product = EXCLUDED.product,
    qty = EXCLUDED.qty,
    amount = EXCLUDED.amount,
    sold_at = EXCLUDED.sold_at,
    business_day = EXCLUDED.business_day;
```

老周說：「把暫存資料寫入正式銷售表。相同編號就更新，新的編號就新增。」

```
INSERT 0 4
```

淑芬說：「回覆 INSERT 0 4，包含一筆更新和三筆新增。」

```
SELECT id, store, product, qty, amount, business_day
FROM close_demo.sales
ORDER BY id;
```

阿哲說：「查看正式銷售表。」

```
 id | store  | product | qty | amount | business_day 
----+--------+---------+-----+--------+--------------
  1 | 台北店 | café    |   2 |    200 | 2026-12-28
  2 | 台中店 | 茶包    |   3 |     90 | 2026-12-28
  3 | 台北店 | café    |   1 |    100 | 2026-12-28
  8 | 台中店 | 茶包    |   1 |     30 | 2026-12-28
(4 rows)
```

老周說：「第一筆更新為兩份 café、金額 200。第二、第三和第八筆是新增資料，四筆的營業日都是 12 月 28 日。」

## 第六階段：產生日結報表與 JSON

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料](/posts/pg-166-json-arrayagg-objectagg/)

```
SELECT store,
 count(*) AS sales_count,
 sum(qty) AS qty,
 sum(amount) AS amount,
 sum(sum(amount)) OVER () AS grand_total
FROM close_demo.sales
WHERE business_day = DATE '2026-12-28'
GROUP BY store
ORDER BY store;
```

淑芬說：「依門市統計當天的銷售筆數、數量和金額，並計算所有門市的總額。」

```
 store  | sales_count | qty | amount | grand_total 
--------+-------------+-----+--------+-------------
 台中店 |           2 |   4 |    120 |         420
 台北店 |           2 |   3 |    300 |         420
(2 rows)
```

阿哲說：「台中店兩筆、四份，金額 120。台北店兩筆、三份，金額 300。當天總額是 420。」

```
SELECT product, sum(qty) AS qty, sum(amount) AS amount
FROM close_demo.sales
WHERE business_day = DATE '2026-12-28'
GROUP BY product
ORDER BY product;
```

老周說：「再依統一後的商品名稱統計。」

```
 product | qty | amount 
---------+-----+--------
 café    |   3 |    300
 茶包    |   4 |    120
(2 rows)
```

淑芬說：「café 共三份、300 元，茶包共四份、120 元。統一文字後，同一種商品就能合併計算。」

```
WITH by_product AS (
 SELECT store, product, sum(amount) AS amount
 FROM close_demo.sales
 WHERE business_day = DATE '2026-12-28'
 GROUP BY store, product
)
SELECT store,
 JSON_OBJECTAGG(product VALUE amount) AS amounts
FROM by_product
GROUP BY store
ORDER BY store;
```

阿哲說：「把每家門市的各商品金額組成 JSON，交給日結系統。」

```
 store  |     amounts      
--------+------------------
 台中店 | { "茶包" : 120 }
 台北店 | { "café" : 300 }
(2 rows)
```

老周說：「台中店的茶包是 120，台北店的 café 是 300，每家門市各輸出一個 JSON 物件。」

```
SELECT JSON_ARRAYAGG(
 jsonb_build_object('store',store,'amount',amount)
 ORDER BY store) AS daily_report
FROM (
 SELECT store, sum(amount) AS amount
 FROM close_demo.sales
 WHERE business_day = DATE '2026-12-28'
 GROUP BY store
) AS t;
```

淑芬說：「再用 JSON_ARRAYAGG 把兩家門市的總金額合成一份日結清單。」

```
                               daily_report                               
--------------------------------------------------------------------------
 [{"store": "台中店", "amount": 120}, {"store": "台北店", "amount": 300}]
(1 row)
```

阿哲說：「輸出一個 JSON 陣列，依序列出台中店 120 和台北店 300。」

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
SELECT to_regnamespace('close_demo') IS NULL AS demo_removed;
```

阿哲說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，close_demo 和裡面的資料表、檢視都已經不在了。」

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

淑芬說：「八筆收到的資料中，有四筆完成日結。第四筆留到隔天，第五、第六和第七筆則分別要修正格式、補上金額和修正負數金額。」

阿哲說：「這一批裡每個銷售編號只出現一次。門市之後重送同一筆時，可以依相同編號更新，不會重複增加一筆銷售。」

老周說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十八篇終端機畫面：綜合演練二：門市 JSON 銷售資料的日結](/images/posts/pg-172-integrated-json-daily-close/terminal.png)
