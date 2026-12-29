---
title: "綜合演練四：月底供應商帳單對帳"
date: 2026-12-29T09:27:54+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "對帳", "FULL OUTER JOIN", "EXCEPT", "ROLLUP", "COPY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入供應商帳單 CSV，清理文字後與內部訂單比對，修正缺少、多出及金額不同的資料，再產生月報並匯出 CSV 與 JSON。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練三：茶葉包裝、扣庫存與出貨安排](/posts/pg-173-integrated-tea-packaging-shipping/)

# 綜合演練四：月底供應商帳單對帳

淑芬說：「月底了，供應商傳來十二月帳單，我們要和內部訂單核對，確認有沒有漏記或金額不同。」

阿哲說：「先保留原始帳單，再整理另一份資料來比對。確認差異原因後，才修正要入帳的資料。」

老周說：「這份帳單檔只包含十二月。整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：建立內部訂單並匯入供應商帳單

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA recon_demo;
```

老周說：「建立獨立的 recon_demo 結構描述，進行 2026 年 12 月的供應商對帳。」

```
CREATE SCHEMA
```

```
CREATE TABLE recon_demo.internal_orders (
 order_no text PRIMARY KEY,
 supplier text NOT NULL,
 product text NOT NULL,
 amount integer NOT NULL CHECK (amount >= 0),
 order_day date NOT NULL
);
```

淑芬說：「建立內部訂單表，每筆訂單用訂單編號識別，金額不能是負數。」

```
CREATE TABLE
```

```
INSERT INTO recon_demo.internal_orders VALUES
 ('A01','山嵐茶行','茶包',120,'2026-12-03'),
 ('A02','山嵐茶行','咖啡豆',300,'2026-12-08'),
 ('A03','青山紙品','紙杯',200,'2026-12-12'),
 ('A04','青山紙品','糖包',80,'2026-12-18'),
 ('A00','山嵐茶行','茶包',50,'2026-11-20');
```

阿哲說：「放入四筆十二月訂單，以及一筆十一月訂單，用來確認對帳只取十二月的資料。」

```
INSERT 0 5
```

老周說：「回覆 INSERT 0 5。」

```
CREATE TABLE recon_demo.raw_invoices (
 line_id integer PRIMARY KEY,
 order_no text NOT NULL,
 supplier text NOT NULL,
 amount integer NOT NULL
);
```

淑芬說：「建立原始帳單表，保留供應商傳來的原始文字。」

```
CREATE TABLE
```

```
\copy recon_demo.raw_invoices FROM '匯入/十二月供應商帳單.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入供應商提供的十二月帳單 CSV 檔。」

```
COPY 4
```

老周說：「回覆 COPY 4，匯入了四筆帳單。」

## 第二階段：清理帳單文字

相關文章：[把文字接起來，再看長度和擷取](/posts/pg-18-string/)、[用 unistr 和 normalize 統一匯入商品文字的編碼形式](/posts/pg-169-unistr-normalize/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)

```
CREATE TABLE recon_demo.invoices (
 line_id integer PRIMARY KEY,
 order_no text NOT NULL UNIQUE,
 supplier text NOT NULL,
 amount integer NOT NULL CHECK (amount >= 0)
);
```

淑芬說：「建立整理後的帳單表，同一個訂單編號只能有一筆帳單，金額不能是負數。」

```
CREATE TABLE
```

```
INSERT INTO recon_demo.invoices
SELECT line_id,
 upper(trim(normalize(order_no,NFKC))),
 trim(normalize(supplier,NFC)),
 amount
FROM recon_demo.raw_invoices;
```

阿哲說：「用 NFKC 把全形的訂單編號轉成半形，再去掉前後空白並轉成大寫。供應商名稱則用 NFC 統一並去掉前後空白。」

```
INSERT 0 4
```

老周說：「回覆 INSERT 0 4。」

```
SELECT r.line_id,
 '[' || r.order_no || ']' AS original,
 i.order_no AS cleaned,
 i.supplier, i.amount
FROM recon_demo.raw_invoices AS r
JOIN recon_demo.invoices AS i USING(line_id)
ORDER BY r.line_id;
```

淑芬說：「對照清理前後的帳單，方括號用來看出原本的空白。」

```
 line_id | original | cleaned | supplier | amount 
---------+----------+---------+----------+--------
       1 | [ a01 ]  | A01     | 山嵐茶行 |    120
       2 | [Ａ０２] | A02     | 山嵐茶行 |    330
       3 | [a03]    | A03     | 青山紙品 |    200
       4 | [ a05 ]  | A05     | 港口杯行 |    150
(4 rows)
```

阿哲說：「四筆訂單編號都整理好了，分別是 A01、A02、A03、A05，供應商名稱前後的空白也去掉了。原始帳單表仍保留原來的文字。」

## 第三階段：找出帳單與內部訂單的差異

相關文章：[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[找出還沒填的空值](/posts/pg-17-null/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[把常看的查詢存成檢視](/posts/pg-10-view/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)

```
SELECT upper(trim(normalize(order_no,NFKC))) AS order_no
FROM recon_demo.raw_invoices
EXCEPT
SELECT order_no FROM recon_demo.internal_orders
WHERE order_day >= DATE '2026-12-01'
 AND order_day < DATE '2027-01-01'
ORDER BY order_no;
```

老周說：「先用 EXCEPT 找出帳單有、但內部十二月訂單沒有的編號。」

```
 order_no 
----------
 A05
(1 row)
```

淑芬說：「A05 只出現在供應商帳單裡。」

```
SELECT order_no FROM recon_demo.internal_orders
WHERE order_day >= DATE '2026-12-01'
 AND order_day < DATE '2027-01-01'
EXCEPT
SELECT order_no FROM recon_demo.invoices
ORDER BY order_no;
```

阿哲說：「反過來找出內部十二月訂單有、但帳單沒有的編號。」

```
 order_no 
----------
 A04
(1 row)
```

老周說：「A04 只出現在內部訂單裡。十一月的 A00 沒有列進來，因為這裡只比對十二月。」

```
CREATE VIEW recon_demo.comparison AS
SELECT coalesce(o.order_no,i.order_no) AS order_no,
 coalesce(o.supplier,i.supplier) AS supplier,
 o.amount AS internal_amount,
 i.amount AS invoice_amount,
 CASE
  WHEN o.order_no IS NULL THEN '只有帳單'
  WHEN i.order_no IS NULL THEN '只有內部訂單'
  WHEN o.supplier <> i.supplier THEN '供應商不同'
  WHEN o.amount <> i.amount THEN '金額不同'
  ELSE '一致'
 END AS status
FROM (
 SELECT * FROM recon_demo.internal_orders
 WHERE order_day >= DATE '2026-12-01'
  AND order_day < DATE '2027-01-01'
) AS o
FULL OUTER JOIN recon_demo.invoices AS i
 ON o.order_no=i.order_no;
```

淑芬說：「建立對照檢視。FULL OUTER JOIN 會保留兩邊所有的訂單，任何一邊缺少另一邊的資料也看得到。」

```
CREATE VIEW
```

```
SELECT order_no, supplier, internal_amount, invoice_amount, status
FROM recon_demo.comparison
ORDER BY order_no;
```

阿哲說：「查看完整的對照結果。」

```
 order_no | supplier | internal_amount | invoice_amount |    status    
----------+----------+-----------------+----------------+--------------
 A01      | 山嵐茶行 |             120 |            120 | 一致
 A02      | 山嵐茶行 |             300 |            330 | 金額不同
 A03      | 青山紙品 |             200 |            200 | 一致
 A04      | 青山紙品 |              80 |                | 只有內部訂單
 A05      | 港口杯行 |                 |            150 | 只有帳單
(5 rows)
```

老周說：「A01 和 A03 一致。A02 的內部金額是 300，帳單是 330。A04 只有內部訂單，A05 只有帳單。」

## 第四階段：在交易內修正差異

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[在交易裡刪掉資料，再撤回](/posts/pg-14-delete/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)

```
SAVEPOINT before_corrections;
```

淑芬說：「先設定儲存點，再開始修正差異。」

```
SAVEPOINT
```

```
UPDATE recon_demo.internal_orders AS o
SET amount = i.amount
FROM recon_demo.invoices AS i
WHERE o.order_no=i.order_no AND o.order_no='A02'
RETURNING o.order_no,o.amount;
```

阿哲說：「確認 A02 原本漏記了 30 元運費，先把內部訂單改成帳單金額。」

```
 order_no | amount 
----------+--------
 A02      |    330
(1 row)

UPDATE 1
```

老周說：「A02 的內部金額改成 330。」

```
INSERT INTO recon_demo.invoices VALUES
 (5,'A04','青山紙品',-80);
```

淑芬說：「試著補入 A04 帳單，但這次誤把金額寫成負數。」

```
ERROR:  new row for relation "invoices" violates check constraint "invoices_amount_check"
DETAIL:  Failing row contains (5, A04, 青山紙品, -80).
```

阿哲說：「資料庫拒絕了負 80 元，因為違反帳單金額不能是負數的檢查條件。」

```
ROLLBACK TO SAVEPOINT before_corrections;
```

老周說：「這次示範把這組修正一起退回儲存點，再重新處理。」

```
ROLLBACK
```

淑芬說：「儲存點之前的接收資料和原始帳單都還在，A02 的修正也一起撤回了，接下來重新做這組修正。」

```
UPDATE recon_demo.internal_orders AS o
SET amount = i.amount
FROM recon_demo.invoices AS i
WHERE o.order_no=i.order_no AND o.order_no='A02'
RETURNING o.order_no,o.amount;
```

阿哲說：「重新修正 A02，將內部金額補上運費。」

```
 order_no | amount 
----------+--------
 A02      |    330
(1 row)

UPDATE 1
```

老周說：「A02 再次改成 330，包含原本漏記的 30 元運費。」

```
INSERT INTO recon_demo.invoices VALUES
 (5,'A04','青山紙品',80)
RETURNING order_no,amount;
```

淑芬說：「青山紙品確認 A04 是漏開的帳單，補入正確金額 80 元。」

```
 order_no | amount 
----------+--------
 A04      |     80
(1 row)

INSERT 0 1
```

阿哲說：「A04 已補入，金額是 80 元。」

```
DELETE FROM recon_demo.invoices
WHERE order_no='A05'
RETURNING order_no,supplier,amount;
```

老周說：「港口杯行確認 A05 是誤開的帳單，從這次對帳的帳單中移除。」

```
 order_no | supplier | amount 
----------+----------+--------
 A05      | 港口杯行 |    150
(1 row)

DELETE 1
```

淑芬說：「移除了港口杯行誤開的 A05，金額 150 元。原本傳來的內容仍留在原始帳單表，之後可以查回。」

```
SELECT count(*) AS orders,
 count(*) FILTER (WHERE status='一致') AS matched,
 count(*) FILTER (WHERE status<>'一致') AS unmatched
FROM recon_demo.comparison;
```

阿哲說：「再次檢查對照結果。」

```
 orders | matched | unmatched 
--------+---------+-----------
      4 |       4 |         0
(1 row)
```

老周說：「現在共有四筆，四筆全部一致，沒有尚未處理的差異。」

## 第五階段：產生月報

相關文章：[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)、[用 GROUPING SETS 指定要看的小計](/posts/pg-108-grouping-sets/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)

```
SELECT
 CASE WHEN GROUPING(supplier)=1 THEN '全部合計'
      ELSE supplier END AS supplier,
 CASE WHEN GROUPING(product)=1 THEN '小計'
      ELSE product END AS product,
 count(*) AS orders,
 sum(amount) AS amount
FROM recon_demo.internal_orders
WHERE order_day >= DATE '2026-12-01'
 AND order_day < DATE '2027-01-01'
GROUP BY ROLLUP(supplier,product)
ORDER BY GROUPING(supplier),supplier,
 GROUPING(product),product;
```

淑芬說：「用 ROLLUP 產生十二月月報，列出各商品、每家供應商的小計和全部合計。」

```
 supplier | product | orders | amount 
----------+---------+--------+--------
 山嵐茶行 | 咖啡豆  |      1 |    330
 山嵐茶行 | 茶包    |      1 |    120
 山嵐茶行 | 小計    |      2 |    450
 青山紙品 | 糖包    |      1 |     80
 青山紙品 | 紙杯    |      1 |    200
 青山紙品 | 小計    |      2 |    280
 全部合計 | 小計    |      4 |    730
(7 rows)
```

阿哲說：「山嵐茶行小計 450，青山紙品小計 280，十二月全部合計 730。」

```
SELECT order_no, supplier, amount,
 sum(amount) OVER (
   PARTITION BY supplier ORDER BY order_no
 ) AS supplier_running,
 round(100.0*amount / sum(amount) OVER (),1) AS percent
FROM recon_demo.internal_orders
WHERE order_day >= DATE '2026-12-01'
 AND order_day < DATE '2027-01-01'
ORDER BY supplier,order_no;
```

老周說：「再用視窗函式計算每家供應商依訂單編號的累計金額，以及每筆訂單占全月金額的比例。」

```
 order_no | supplier | amount | supplier_running | percent 
----------+----------+--------+------------------+---------
 A01      | 山嵐茶行 |    120 |              120 |    16.4
 A02      | 山嵐茶行 |    330 |              450 |    45.2
 A03      | 青山紙品 |    200 |              200 |    27.4
 A04      | 青山紙品 |     80 |              280 |    11.0
(4 rows)
```

淑芬說：「山嵐茶行累計到 A02 是 450，青山紙品累計到 A04 是 280。A02 占全月 45.2%，是單筆比例最高的一筆。」

## 第六階段：匯出對帳結果

相關文章：[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料](/posts/pg-166-json-arrayagg-objectagg/)

```
COPY (
 SELECT order_no,supplier,internal_amount,invoice_amount,status
 FROM recon_demo.comparison
 ORDER BY order_no
) TO STDOUT WITH (FORMAT csv, HEADER);
```

阿哲說：「把修正後的對帳結果以 CSV 輸出到終端機。」

```
order_no,supplier,internal_amount,invoice_amount,status
A01,山嵐茶行,120,120,一致
A02,山嵐茶行,330,330,一致
A03,青山紙品,200,200,一致
A04,青山紙品,80,80,一致
```

老周說：「CSV 輸出一列標題和四筆對帳結果，四筆都標示一致。」

```
SELECT JSON_OBJECTAGG(supplier VALUE amount) AS monthly_json
FROM (
 SELECT supplier,sum(amount) AS amount
 FROM recon_demo.invoices
 GROUP BY supplier
) AS t;
```

淑芬說：「再把整理後的帳單依供應商彙總，輸出成 JSON。」

```
              monthly_json              
----------------------------------------
 { "青山紙品" : 280, "山嵐茶行" : 450 }
(1 row)
```

阿哲說：「JSON 顯示青山紙品 280、山嵐茶行 450，和月報的供應商小計相同。」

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
SELECT to_regnamespace('recon_demo') IS NULL AS demo_removed;
```

阿哲說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，recon_demo 和裡面的資料表、檢視都已經不在了。」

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

淑芬說：「修正後十二月共四筆，供應商帳單和內部訂單都是 730 元。A02 補上運費，A04 補入帳單，A05 則是誤開的帳單。」

阿哲說：「實際工作時，等會計確認這三項修正和月報後就可以提交交易。保留原始帳單，能讓之後追查每一筆修正。」

老周說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十篇終端機畫面：綜合演練四：月底供應商帳單對帳](/images/posts/pg-174-integrated-supplier-reconciliation/terminal.png)
