---
title: "綜合演練二十四：供應商 JSON 商品目錄整理"
date: 2026-12-29T10:51:48+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "供應商", "商品目錄", "JSON", "資料限制"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "展開多家供應商的 JSON 商品目錄，清理空值並套用更正，先以 NOT VALID 和 NOT ENFORCED 接收待整理資料，修正後驗證限制並產生正式目錄。演練結束後退回整個交易。"
---

上一篇：[綜合演練二十三：門市商品上架申請](/posts/pg-193-integrated-store-listing-requests/)

# 綜合演練二十四：供應商 JSON 商品目錄整理

淑芬說：「新年度的供應商商品目錄送來了，有些商品缺少售價和最低訂購量，還有一家供應商不在目前的核准名單中。」

阿哲說：「我們保留原始 JSON，逐步清理商品資料。先保留待整理的資料，修正後再讓所有商品都受到新規定的檢查。」

老周說：「整個演練都在同一個交易中進行，結束時退回交易。」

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

## 第一階段：接收並展開供應商商品目錄

相關文章：[用 jsonb_to_recordset 把 JSON 陣列轉成資料列](/posts/pg-136-jsonb-recordset/)、[用 NOT ENFORCED 先整理舊資料再啟用檢查條件](/posts/pg-154-not-enforced/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)

```
BEGIN;
```

阿哲說：「開始一個交易，這次供應商商品目錄整理最後會全部退回。」

```
BEGIN
```

```
CREATE SCHEMA sc;
```

```
CREATE SCHEMA
```

```
CREATE TABLE sc.suppliers (
 code text PRIMARY KEY,
 name text NOT NULL
);
```

老周說：「建立目前核准往來的供應商名單。」

```
CREATE TABLE
```

```
INSERT INTO sc.suppliers VALUES
 ('SL','山嵐茶行'),
 ('GK','港口杯行');
```

```
INSERT 0 2
```

```
CREATE TABLE sc.feed (
 batch integer PRIMARY KEY,
 supplier text NOT NULL,
 products jsonb NOT NULL
);
```

淑芬說：「接收表保存供應商傳來的原始 JSON。舊供應商海港茶行也傳來了一款商品，但它不在核准名單中。」

```
CREATE TABLE
```

```
INSERT INTO sc.feed VALUES
 (1,'SL','[
 {"sku":"T01","name":"阿里山烏龍茶",
  "price":280,"min_qty":6,
  "details":{"origin":"嘉義","note":null}},
 {"sku":"T02","name":"日月潭紅茶",
  "price":0,"min_qty":6,
  "details":{"origin":"南投","note":null}}
 ]'),
 (2,'GK','[
 {"sku":"C01","name":"玻璃杯",
  "price":120,"min_qty":0,
  "details":{"material":"玻璃","note":null}},
 {"sku":"C02","name":"陶瓷杯",
  "price":160,"min_qty":12,
  "details":{"material":"陶瓷"}}
 ]'),
 (3,'HG','[
 {"sku":"T03","name":"蜜香紅茶",
  "price":300,"min_qty":8,
  "details":{"origin":"花蓮","note":null}}
 ]');
```

阿哲說：「存入三家供應商的商品目錄。價格單位是元，min_qty 是最低訂購量。」

```
INSERT 0 3
```

老周說：「存入了三份商品目錄，原始 JSON 會一直保留到演練結束。」

```
CREATE TABLE sc.catalog (
 sku text PRIMARY KEY,
 supplier text NOT NULL,
 name text NOT NULL,
 price integer NOT NULL,
 min_qty integer NOT NULL,
 details jsonb NOT NULL,
 CONSTRAINT catalog_min_qty
   CHECK (min_qty > 0) NOT ENFORCED
);
```

淑芬說：「建立待整理的商品目錄。最低訂購量的條件先設為 NOT ENFORCED，讓供應商傳來的資料可以原樣進入，之後再整理。」

```
CREATE TABLE
```

```
INSERT INTO sc.catalog
SELECT x.sku,f.supplier,x.name,
 x.price,x.min_qty,x.details
FROM sc.feed AS f
CROSS JOIN LATERAL
 jsonb_to_recordset(f.products)
 AS x(sku text,name text,price integer,
      min_qty integer,details jsonb);
```

阿哲說：「用 jsonb_to_recordset 把各家的商品陣列展開，每款商品存成一列。」

```
INSERT 0 5
```

老周說：「展開並存入了 5 款商品。」

```
SELECT sku,supplier,name,price,min_qty
FROM sc.catalog
ORDER BY sku;
```

淑芬說：「查看展開後的商品。」

```
 sku | supplier |     name     | price | min_qty 
-----+----------+--------------+-------+---------
 C01 | GK       | 玻璃杯       |   120 |       0
 C02 | GK       | 陶瓷杯       |   160 |      12
 T01 | SL       | 阿里山烏龍茶 |   280 |       6
 T02 | SL       | 日月潭紅茶   |     0 |       6
 T03 | HG       | 蜜香紅茶     |   300 |       8
(5 rows)
```

阿哲說：「T02 的售價是 0，C01 的最低訂購量也是 0。這時最低訂購量的限制尚未啟用，所以資料能夠存入。」

## 第二階段：先限制新資料，再找出待整理商品

相關文章：[用 NOT VALID 先加上限制，再驗證舊資料](/posts/pg-112-not-valid/)、[用 NOT ENFORCED 先整理舊資料再啟用檢查條件](/posts/pg-154-not-enforced/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
ALTER TABLE sc.catalog
 ADD CONSTRAINT catalog_price
   CHECK (price > 0) NOT VALID,
 ADD CONSTRAINT catalog_supplier
   FOREIGN KEY (supplier)
   REFERENCES sc.suppliers(code) NOT VALID;
```

老周說：「替售價和供應商加上 NOT VALID 限制。舊資料暫時不檢查，但新增或修改的資料列必須符合條件。」

```
ALTER TABLE
```

```
SELECT conname,conenforced,convalidated
FROM pg_constraint
WHERE conrelid='sc.catalog'::regclass
 AND conname IN
 ('catalog_min_qty','catalog_price','catalog_supplier')
ORDER BY conname;
```

淑芬說：「查看三個限制的狀態。」

```
     conname      | conenforced | convalidated 
------------------+-------------+--------------
 catalog_min_qty  | f           | f
 catalog_price    | t           | f
 catalog_supplier | t           | f
(3 rows)
```

阿哲說：「catalog_min_qty 的 conenforced 和 convalidated 都是 f。另外兩個限制已啟用檢查，但 convalidated 是 f，表示尚未驗證既有資料。」

```
SAVEPOINT before_bad_insert;
```

老周說：「記一個位置，測試新商品的售價是否會受到限制。」

```
SAVEPOINT
```

```
INSERT INTO sc.catalog VALUES
 ('T04','SL','四季春茶',0,6,'{}');
```

淑芬說：「試著新增一款售價為 0 的商品。」

```
ERROR:  new row for relation "catalog" violates check constraint "catalog_price"
DETAIL:  Failing row contains (T04, SL, 四季春茶, 0, 6, {}).
```

阿哲說：「新增被 catalog_price 擋下了。NOT VALID 不會略過新資料的檢查。」

```
ROLLBACK TO SAVEPOINT before_bad_insert;
```

老周說：「退回失敗的新增，繼續整理原有資料。」

```
ROLLBACK
```

```
SELECT c.sku,c.name,c.price,c.min_qty,
 s.code IS NOT NULL AS approved_supplier
FROM sc.catalog AS c
LEFT JOIN sc.suppliers AS s ON s.code=c.supplier
WHERE c.price<=0 OR c.min_qty<=0 OR s.code IS NULL
ORDER BY c.sku;
```

淑芬說：「列出售價、最低訂購量或供應商不符合規定的商品，請採購人員向供應商確認。」

```
 sku |    name    | price | min_qty | approved_supplier 
-----+------------+-------+---------+-------------------
 C01 | 玻璃杯     |   120 |       0 | t
 T02 | 日月潭紅茶 |     0 |       6 | t
 T03 | 蜜香紅茶   |   300 |       8 | f
(3 rows)
```

阿哲說：「共有三款商品待確認。其中 T03 的供應商 HG 不在核准名單中。」

```
SAVEPOINT before_cleanup_check;
```

老周說：「再記一個位置，測試只修改有問題商品的屬性會發生什麼事。」

```
SAVEPOINT
```

```
UPDATE sc.catalog
SET details=jsonb_strip_nulls(details)
WHERE sku='T02';
```

淑芬說：「試著只清除 T02 的空值屬性，不修正售價。」

```
ERROR:  new row for relation "catalog" violates check constraint "catalog_price"
DETAIL:  Failing row contains (T02, SL, 日月潭紅茶, 0, 6, {"origin": "南投"}).
```

阿哲說：「整句被售價限制擋下。NOT VALID 雖然不在建立時檢查舊資料，但修改舊資料列時，仍會檢查修改後的那一列。」

```
ROLLBACK TO SAVEPOINT before_cleanup_check;
```

老周說：「退回這次修改。T02 必須同時修正售價，或先修正售價，才能繼續更新。」

```
ROLLBACK
```

淑芬說：「已退回這次修改。接下來會把 T02 的售價和其他更正一起修正。」

下面是實際在終端機跑過的畫面，第一部分是接收供應商商品目錄和設定初步限制。

![第二百一十篇終端機畫面：綜合演練二十四：供應商 JSON 商品目錄整理（第一至第二階段）](/images/posts/pg-194-integrated-supplier-json-catalog/terminal-1.png)

## 第三階段：套用更正並整理商品屬性

相關文章：[用 jsonb_set 修改 JSON 資料](/posts/pg-106-jsonb-set/)、[用 jsonb_set_lax 處理商品資料中的空值](/posts/pg-155-jsonb-set-lax/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)

```
CREATE TABLE sc.corrections (
 sku text PRIMARY KEY REFERENCES sc.catalog,
 supplier text NOT NULL,
 price integer NOT NULL,
 min_qty integer NOT NULL,
 origin text
);
```

阿哲說：「建立更正表，記錄採購人員確認後的結果。」

```
CREATE TABLE
```

```
INSERT INTO sc.corrections VALUES
 ('T02','SL',240,6,NULL),
 ('C01','GK',120,12,'新竹'),
 ('T03','SL',300,8,NULL);
```

老周說：「山嵐茶行補上日月潭紅茶的售價，港口杯行補上玻璃杯的最低訂購量和產地。蜜香紅茶改由核准的山嵐茶行供應。未提供產地的更正表示保留原產地。」

```
INSERT 0 3
```

```
UPDATE sc.catalog AS c
SET supplier=x.supplier,
 price=x.price,
 min_qty=x.min_qty,
 details=jsonb_set_lax(
   c.details,ARRAY['origin'],
   to_jsonb(x.origin),true,'return_target')
FROM sc.corrections AS x
WHERE c.sku=x.sku
RETURNING c.sku,c.supplier,c.price,c.min_qty;
```

淑芬說：「一次套用更正。origin 有新值時寫入 details；若更正資料是 SQL NULL，jsonb_set_lax 使用 return_target，保留原本的屬性。」

```
 sku | supplier | price | min_qty 
-----+----------+-------+---------
 T02 | SL       |   240 |       6
 C01 | GK       |   120 |      12
 T03 | SL       |   300 |       8
(3 rows)

UPDATE 3
```

阿哲說：「三筆更正都已套用，售價、最低訂購量和供應商都改成確認後的資料。T02 的售價也一起修正了，所以這次更新成功。」

```
UPDATE sc.catalog
SET details=jsonb_set(
 jsonb_strip_nulls(details),
 ARRAY['catalog_year'],'2027'::jsonb)
RETURNING sku,details;
```

老周說：「移除屬性中的 JSON null，再替全部商品標記 2027 年商品目錄。原始內容仍保留在接收表中。」

```
 sku |                           details                            
-----+--------------------------------------------------------------
 T01 | {"origin": "嘉義", "catalog_year": 2027}
 C02 | {"material": "陶瓷", "catalog_year": 2027}
 T02 | {"origin": "南投", "catalog_year": 2027}
 C01 | {"origin": "新竹", "material": "玻璃", "catalog_year": 2027}
 T03 | {"origin": "花蓮", "catalog_year": 2027}
(5 rows)

UPDATE 5
```

淑芬說：「商品屬性中的 note 空值都已移除。C01 補上新竹，T02 和 T03 保留原本的南投和花蓮，全部商品都標上 2027 年。」

## 第四階段：驗證既有資料並啟用限制

相關文章：[用 NOT VALID 先加上限制，再驗證舊資料](/posts/pg-112-not-valid/)、[用 NOT ENFORCED 先整理舊資料再啟用檢查條件](/posts/pg-154-not-enforced/)

```
ALTER TABLE sc.catalog
 VALIDATE CONSTRAINT catalog_price;
```

阿哲說：「商品已整理完成，驗證售價限制，確認所有既有資料都符合規定。」

```
ALTER TABLE
```

```
ALTER TABLE sc.catalog
 VALIDATE CONSTRAINT catalog_supplier;
```

老周說：「接著驗證供應商外鍵。」

```
ALTER TABLE
```

```
ALTER TABLE sc.catalog
 ALTER CONSTRAINT catalog_min_qty ENFORCED;
```

淑芬說：「把最低訂購量改成 ENFORCED，同時檢查既有資料。」

```
ALTER TABLE
```

```
SELECT conname,conenforced,convalidated
FROM pg_constraint
WHERE conrelid='sc.catalog'::regclass
 AND conname IN
 ('catalog_min_qty','catalog_price','catalog_supplier')
ORDER BY conname;
```

阿哲說：「再次查看三個限制。」

```
     conname      | conenforced | convalidated 
------------------+-------------+--------------
 catalog_min_qty  | t           | t
 catalog_price    | t           | t
 catalog_supplier | t           | t
(3 rows)
```

老周說：「三個限制的 conenforced 和 convalidated 現在都是 t。」

## 第五階段：產生正式供應商目錄與彙總

相關文章：[把常看的查詢存成檢視](/posts/pg-10-view/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)

```
CREATE VIEW sc.published AS
SELECT s.name AS supplier,c.sku,c.name,
 c.price,c.min_qty,c.details
FROM sc.catalog AS c
JOIN sc.suppliers AS s ON s.code=c.supplier;
```

淑芬說：「三個限制都通過後，建立提供給採購使用的正式目錄檢視。」

```
CREATE VIEW
```

```
SELECT supplier,count(*) AS products,
 min(price) AS min_price,
 max(price) AS max_price
FROM sc.published
GROUP BY supplier
ORDER BY supplier;
```

阿哲說：「依供應商統計商品數和售價範圍。」

```
 supplier | products | min_price | max_price 
----------+----------+-----------+-----------
 山嵐茶行 |        3 |       240 |       300
 港口杯行 |        2 |       120 |       160
(2 rows)
```

老周說：「山嵐茶行有三款商品，售價 240 到 300 元；港口杯行有兩款，售價 120 到 160 元。」

```
SELECT
 (SELECT count(*)
  FROM sc.feed AS f
  CROSS JOIN LATERAL
   jsonb_to_recordset(f.products)
   AS x(sku text)) AS received,
 (SELECT count(*) FROM sc.published)
   AS published;
```

淑芬說：「核對收到的商品數和正式目錄的商品數。」

```
 received | published 
----------+-----------
        5 |         5
(1 row)
```

阿哲說：「收到 5 款，正式目錄也是 5 款，沒有遺漏商品。」

```
COPY (
 SELECT supplier,sku,name,price,min_qty
 FROM sc.published
 ORDER BY supplier,sku
) TO STDOUT WITH (FORMAT csv, HEADER);
```

老周說：「匯出正式商品目錄，交給採購人員使用。」

```
supplier,sku,name,price,min_qty
山嵐茶行,T01,阿里山烏龍茶,280,6
山嵐茶行,T02,日月潭紅茶,240,6
山嵐茶行,T03,蜜香紅茶,300,8
港口杯行,C01,玻璃杯,120,12
港口杯行,C02,陶瓷杯,160,12
```

淑芬說：「匯出了 5 款整理完成的商品。」

## 第六階段：退回演練並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

阿哲說：「演練結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('sc') IS NULL AS demo_removed;
```

淑芬說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，sc 已經移除。」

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

## 演練回顧

老周說：「NOT VALID 會檢查新增和修改的資料，但要等 VALIDATE CONSTRAINT 驗證既有資料。NOT ENFORCED 則連新增和修改也不檢查，改成 ENFORCED 時才會檢查整張表。」

淑芬說：「正式目錄的 5 款商品都符合規定，三個限制也全部驗證完成。」

阿哲說：「今天的演練資料已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是整理商品資料、驗證限制、產生正式目錄和退回演練。

![第二百一十篇終端機畫面：綜合演練二十四：供應商 JSON 商品目錄整理（第三至第六階段）](/images/posts/pg-194-integrated-supplier-json-catalog/terminal-2.png)
