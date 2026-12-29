---
title: "綜合演練一：從供應商 XML 訂單匯入到採購報表"
date: 2026-12-29T09:16:39+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "XML", "XMLPARSE", "XMLTABLE", "MERGE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "從收到供應商 XML 訂單開始，檢查格式、展開到暫存表、處理限制條件錯誤，再用 MERGE 合併訂單並產生採購報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 XMLSERIALIZE、xmlcomment 和 IS DOCUMENT 輸出並檢查 XML](/posts/pg-170-xmlserialize-xmlcomment/)

# 綜合演練一：從供應商 XML 訂單匯入到採購報表

淑芬說：「今天供應商傳來了幾份 XML 訂單，我們從頭到尾做一次，看看哪些能匯入，最後再產生採購報表。」

阿哲說：「這次把前面學過的 XML、限制條件、交易、合併和報表串起來。正式訂單會更新已有的商品並新增其他商品，有問題的資料則留給採購處理。」

老周說：「整場演練都放在同一個交易裡，實際工作時要確認無誤才提交，今天最後會全部退回。」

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

## 第一階段：建立演練用的資料表

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
CREATE SCHEMA import_demo;
```

老周說：「建立獨立的 import_demo 結構描述，這次演練的資料表都放在這裡。」

```
CREATE SCHEMA
```

```
CREATE TABLE import_demo.suppliers (
 name text PRIMARY KEY
);
```

淑芬說：「先建立供應商清單。」

```
CREATE TABLE
```

```
CREATE TABLE import_demo.incoming (
 id integer PRIMARY KEY,
 supplier text NOT NULL,
 raw text NOT NULL
);
```

阿哲說：「再建立接收表，先用文字保存供應商傳來的原文，這樣格式錯誤的資料也能保留下來。」

```
CREATE TABLE
```

```
CREATE TABLE import_demo.staging (
 doc_id integer,
 line_no integer,
 supplier text NOT NULL REFERENCES import_demo.suppliers(name),
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty > 0),
 price integer NOT NULL CHECK (price >= 0),
 PRIMARY KEY (doc_id, line_no)
);
```

老周說：「建立暫存表，用外鍵確認供應商存在，用 CHECK 限制數量必須大於零、單價不能是負數。」

```
CREATE TABLE
```

```
CREATE TABLE import_demo.orders (
 supplier text NOT NULL REFERENCES import_demo.suppliers(name),
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty > 0),
 price integer NOT NULL CHECK (price >= 0),
 PRIMARY KEY (supplier, product)
);
```

淑芬說：「建立正式訂單表，同一家供應商的同一種商品只保留一筆。」

```
CREATE TABLE
```

```
INSERT INTO import_demo.suppliers VALUES
 ('山嵐茶行'),('青山紙品'),('港口杯行');
```

```
INSERT 0 3
```

阿哲說：「放入三家已登記的供應商。」

```
INSERT INTO import_demo.orders VALUES
 ('山嵐茶行','咖啡豆',12,50),
 ('港口杯行','糖包',30,2);
```

```
INSERT 0 2
```

老周說：「正式訂單裡原本有兩筆，山嵐茶行的咖啡豆 12 個，以及港口杯行的糖包 30 個。」

## 第二階段：接收並檢查供應商 XML

相關文章：[用 XMLSERIALIZE、xmlcomment 和 IS DOCUMENT 輸出並檢查 XML](/posts/pg-170-xmlserialize-xmlcomment/)

```
INSERT INTO import_demo.incoming VALUES
 (1,'山嵐茶行',
  '<order><item><name>咖啡豆</name><qty>15</qty><price>50</price></item>' ||
  '<item><name>茶包</name><qty>20</qty><price>20</price></item></order>'),
 (2,'青山紙品',
  '<order><item><name>紙杯</name><qty>10</qty><price>3</price></item></order>'),
 (3,'港口杯行','<order><item>'),
 (4,'港口杯行','<item>A</item><item>B</item>'),
 (5,'青山紙品',
  '<order><item><name>糖包</name><qty>0</qty><price>2</price></item></order>');
```

淑芬說：「把今天收到的五份供應商資料全部存進接收表。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT id, supplier,
 xml_is_well_formed(raw) AS well_formed,
 xml_is_well_formed_document(raw) AS is_document,
 xml_is_well_formed_content(raw) AS is_content
FROM import_demo.incoming ORDER BY id;
```

老周說：「解析之前，先用三個函式檢查每一份資料。」

```
 id | supplier | well_formed | is_document | is_content 
----+----------+-------------+-------------+------------
  1 | 山嵐茶行 | t           | t           | t
  2 | 青山紙品 | t           | t           | t
  3 | 港口杯行 | f           | f           | f
  4 | 港口杯行 | t           | f           | t
  5 | 青山紙品 | t           | t           | t
(5 rows)
```

淑芬說：「第一、第二和第五筆是完整文件。第三筆格式錯誤，三種檢查都是 f。第四筆的 xml_is_well_formed 和內容檢查是 t，但文件檢查是 f，因為它沒有單一的根元素。」

```
SELECT id, supplier, raw
FROM import_demo.incoming
WHERE NOT xml_is_well_formed_document(raw)
ORDER BY id;
```

阿哲說：「列出這次不匯入的文件，準備退回給供應商修正。」

```
 id | supplier |             raw              
----+----------+------------------------------
  3 | 港口杯行 | <order><item>
  4 | 港口杯行 | <item>A</item><item>B</item>
(2 rows)
```

老周說：「第三筆缺少結尾標籤，第四筆有兩個並列的 item。原文仍留在接收表，方便聯絡港口杯行。」

```
SELECT XMLPARSE(CONTENT raw) AS parsed_fragment
FROM import_demo.incoming
WHERE id = 4;
```

淑芬說：「第四筆雖然不是完整文件，可以另外用 XMLPARSE 的 CONTENT 模式讀取看看。」

```
       parsed_fragment        
------------------------------
 <item>A</item><item>B</item>
(1 row)
```

阿哲說：「CONTENT 模式讀出了兩個並列的 item 元素。這次採購匯入仍要求完整文件，所以第四筆還是要退回修正。」

```
SELECT id, supplier
FROM import_demo.incoming
WHERE CASE WHEN xml_is_well_formed_document(raw)
 THEN XMLEXISTS('/order/item[qty >= 15]'
   PASSING XMLPARSE(DOCUMENT raw))
 ELSE false END
ORDER BY id;
```

老周說：「順便用 XMLEXISTS 找出含有單項數量至少 15 的訂單，讓採購先看看哪些訂得多。」

```
 id | supplier 
----+----------
  1 | 山嵐茶行
(1 row)
```

淑芬說：「只有第一筆山嵐茶行。這裡用 CASE 先檢查文件，只有完整文件才交給 XMLPARSE 解析。」

## 第三階段：展開到暫存表並處理錯誤

相關文章：[用 XMLTABLE 把 XML 訂單展開成資料列](/posts/pg-163-xmltable-orders/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
SAVEPOINT before_bad_order;
```

阿哲說：「先設定儲存點，準備匯入所有完整文件。」

```
SAVEPOINT
```

```
INSERT INTO import_demo.staging
SELECT i.id, x.line_no, i.supplier, x.product, x.qty, x.price
FROM import_demo.incoming AS i,
 XMLTABLE('/order/item' PASSING XMLPARSE(DOCUMENT i.raw)
   COLUMNS
     line_no FOR ORDINALITY,
     product text PATH 'name',
     qty integer PATH 'qty',
     price integer PATH 'price') AS x
WHERE xml_is_well_formed_document(i.raw);
```

老周說：「用 XMLPARSE 的 DOCUMENT 模式解析完整文件，再用 XMLTABLE 展開並寫入暫存表。」

```
ERROR:  new row for relation "staging" violates check constraint "staging_qty_check"
DETAIL:  Failing row contains (5, 1, 青山紙品, 糖包, 0, 2).
```

淑芬說：「寫入失敗了。錯誤詳細內容指出，第五份文件的青山紙品糖包數量是零，違反了數量必須大於零的檢查條件。」

```
ROLLBACK TO SAVEPOINT before_bad_order;
```

阿哲說：「退回儲存點，取消這一整次寫入，接收表和原本建立的資料表都還在。」

```
ROLLBACK
```

```
SELECT i.id, x.line_no, i.supplier, x.product, x.qty, x.price
FROM import_demo.incoming AS i,
 XMLTABLE('/order/item' PASSING XMLPARSE(DOCUMENT i.raw)
   COLUMNS
     line_no FOR ORDINALITY,
     product text PATH 'name',
     qty integer PATH 'qty',
     price integer PATH 'price') AS x
WHERE xml_is_well_formed_document(i.raw)
ORDER BY i.id, x.line_no;
```

老周說：「把完整文件展開查看，確認哪些商品可以匯入。」

```
 id | line_no | supplier | product | qty | price 
----+---------+----------+---------+-----+-------
  1 |       1 | 山嵐茶行 | 咖啡豆  |  15 |    50
  1 |       2 | 山嵐茶行 | 茶包    |  20 |    20
  2 |       1 | 青山紙品 | 紙杯    |  10 |     3
  5 |       1 | 青山紙品 | 糖包    |   0 |     2
(4 rows)
```

淑芬說：「第一份和第二份的三筆商品正常，第五份先退回給青山紙品修正。XML 格式正確，不代表裡面的數值也符合採購規則。」

```
INSERT INTO import_demo.staging
SELECT i.id, x.line_no, i.supplier, x.product, x.qty, x.price
FROM import_demo.incoming AS i,
 XMLTABLE('/order/item' PASSING XMLPARSE(DOCUMENT i.raw)
   COLUMNS
     line_no FOR ORDINALITY,
     product text PATH 'name',
     qty integer PATH 'qty',
     price integer PATH 'price') AS x
WHERE i.id IN (1,2);
```

阿哲說：「確認後，只重新匯入第一份和第二份文件。」

```
INSERT 0 3
```

老周說：「回覆 INSERT 0 3。」

```
SAVEPOINT before_unknown_supplier;
```

淑芬說：「再設定一個儲存點，測試未登記的供應商能不能寫入。」

```
SAVEPOINT
```

```
INSERT INTO import_demo.staging VALUES
 (6,1,'新供應商','糖包',5,2);
```

阿哲說：「試著加入一筆新供應商的資料。」

```
ERROR:  insert or update on table "staging" violates foreign key constraint "staging_supplier_fkey"
DETAIL:  Key (supplier)=(新供應商) is not present in table "suppliers".
```

老周說：「外鍵拒絕了這筆資料，因為新供應商不在供應商清單裡。」

```
ROLLBACK TO SAVEPOINT before_unknown_supplier;
```

淑芬說：「再次退回剛才的儲存點。」

```
ROLLBACK
```

```
SELECT doc_id, line_no, supplier, product, qty, price
FROM import_demo.staging
ORDER BY doc_id, line_no;
```

阿哲說：「查看暫存表目前留下哪些資料。」

```
 doc_id | line_no | supplier | product | qty | price 
--------+---------+----------+---------+-----+-------
      1 |       1 | 山嵐茶行 | 咖啡豆  |  15 |    50
      1 |       2 | 山嵐茶行 | 茶包    |  20 |    20
      2 |       1 | 青山紙品 | 紙杯    |  10 |     3
(3 rows)
```

老周說：「留下三筆商品：咖啡豆 15、茶包 20、紙杯 10，沒有受到剛才的外鍵錯誤影響。」

## 第四階段：合併到正式訂單

相關文章：[用 MERGE 依來源決定新增或修改](/posts/pg-51-merge/)

```
MERGE INTO import_demo.orders AS o
USING import_demo.staging AS s
ON o.supplier = s.supplier AND o.product = s.product
WHEN MATCHED THEN
 UPDATE SET qty = s.qty, price = s.price
WHEN NOT MATCHED THEN
 INSERT (supplier, product, qty, price)
 VALUES (s.supplier, s.product, s.qty, s.price);
```

淑芬說：「用 MERGE 把暫存表合併到正式訂單。相同供應商和商品就改成新的數量與單價，不存在的就新增。」

```
MERGE 3
```

阿哲說：「回覆 MERGE 3。」

```
SELECT supplier, product, qty, price, qty * price AS amount
FROM import_demo.orders
ORDER BY supplier, product;
```

老周說：「查看合併後的正式訂單。」

```
 supplier | product | qty | price | amount 
----------+---------+-----+-------+--------
 山嵐茶行 | 咖啡豆  |  15 |    50 |    750
 山嵐茶行 | 茶包    |  20 |    20 |    400
 港口杯行 | 糖包    |  30 |     2 |     60
 青山紙品 | 紙杯    |  10 |     3 |     30
(4 rows)
```

淑芬說：「山嵐茶行的咖啡豆從 12 更新為 15，茶包和紙杯是新增的。港口杯行原本的糖包沒有改變，正式訂單現在共有四筆。」

## 第五階段：產生採購報表

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)

```
SELECT supplier,
 count(*) AS items,
 sum(qty) AS total_qty,
 sum(qty * price) AS amount
FROM import_demo.orders
GROUP BY supplier
ORDER BY supplier;
```

阿哲說：「依供應商統計商品項數、數量和金額。」

```
 supplier | items | total_qty | amount 
----------+-------+-----------+--------
 山嵐茶行 |     2 |        35 |   1150
 港口杯行 |     1 |        30 |     60
 青山紙品 |     1 |        10 |     30
(3 rows)
```

老周說：「山嵐茶行兩項、共 35 個，金額 1,150。港口杯行 60，青山紙品 30。」

```
SELECT supplier, product, amount,
 rank() OVER (PARTITION BY supplier ORDER BY amount DESC) AS supplier_rank,
 sum(amount) OVER () AS grand_total,
 round(100.0 * amount / sum(amount) OVER (), 1) AS percent
FROM (
 SELECT supplier, product, qty * price AS amount
 FROM import_demo.orders
) AS r
ORDER BY supplier, supplier_rank, product;
```

淑芬說：「再用視窗函式列出每家供應商內部的金額排名，以及每項商品占全部金額的比例。」

```
 supplier | product | amount | supplier_rank | grand_total | percent 
----------+---------+--------+---------------+-------------+---------
 山嵐茶行 | 咖啡豆  |    750 |             1 |        1240 |    60.5
 山嵐茶行 | 茶包    |    400 |             2 |        1240 |    32.3
 港口杯行 | 糖包    |     60 |             1 |        1240 |     4.8
 青山紙品 | 紙杯    |     30 |             1 |        1240 |     2.4
(4 rows)
```

阿哲說：「總金額是 1,240。山嵐茶行的咖啡豆第一名，占 60.5%，茶包第二名，占 32.3%。其他兩家各只有一項，所以也都是自家的第一名。」

## 第六階段：輸出正式訂單 XML

相關文章：[用 xmlelement 和 xmlagg 把訂單資料組成 XML](/posts/pg-164-xmlelement-xmlagg/)、[用 XMLSERIALIZE、xmlcomment 和 IS DOCUMENT 輸出並檢查 XML](/posts/pg-170-xmlserialize-xmlcomment/)

```
WITH exported AS (
 SELECT XMLSERIALIZE(CONTENT
   xmlroot(
     xmlelement(name orders,
       xmlpi(name supplier_check, 'status=checked'),
       xmlagg(xmlelement(name item, xmlforest(supplier, product, qty))
         ORDER BY supplier, product)),
     version '1.0', standalone yes)
   AS text) AS doc
 FROM import_demo.orders
)
SELECT unnest(string_to_array(
 regexp_replace(doc, '<(orders>|/orders>|item>|\?supplier_check)',
                chr(10) || '<\1', 'g'), E'\n')) AS export_xml
FROM exported;
```

老周說：「把正式訂單重新組成 XML。xmlroot 加上文件宣告，xmlpi 在 orders 裡面加上表示已檢查的處理指令，最後分行顯示，方便閱讀。」

```
                                    export_xml                                    
----------------------------------------------------------------------------------
 <?xml version="1.0" standalone="yes"?>
 <orders>
 <?supplier_check status=checked?>
 <item><supplier>山嵐茶行</supplier><product>咖啡豆</product><qty>15</qty></item>
 <item><supplier>山嵐茶行</supplier><product>茶包</product><qty>20</qty></item>
 <item><supplier>港口杯行</supplier><product>糖包</product><qty>30</qty></item>
 <item><supplier>青山紙品</supplier><product>紙杯</product><qty>10</qty></item>
 </orders>
(8 rows)
```

淑芬說：「第一行是 XML 1.0 的宣告，orders 裡面先出現 supplier_check 處理指令，接著是四筆正式訂單。分行只影響顯示，資料表裡的訂單沒有改變。」

## 第七階段：退回交易並確認原有資料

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
SELECT to_regnamespace('import_demo') IS NULL AS demo_removed;
```

淑芬說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，import_demo 和裡面的資料表已經不在了。」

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

老周說：「最後第三、第四和第五份文件要退回供應商修正，第一份和第二份成功合併。報表總金額是 1,240，下一份退件修正後，再照同樣的流程匯入就好。」

淑芬說：「先檢查 XML 格式，再用資料表的限制條件檢查內容，兩關都通過才合併，帳才不會混進錯誤的資料。」

阿哲說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十七篇終端機畫面：綜合演練一：從供應商 XML 訂單匯入到採購報表](/images/posts/pg-171-integrated-xml-order-import/terminal.png)
