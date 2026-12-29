---
title: "用 XMLTABLE 把 XML 訂單展開成資料列"
date: 2026-12-29T08:51:14+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "XML", "XMLTABLE", "XPath"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 quote_ident 和 parse_ident 處理含空白與大寫的資料表名稱，這一篇用 XMLTABLE 把 XML 訂單展開成資料列，讀取屬性、替缺少的價格設定預設值，並統計每家供應商的訂購數量。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 quote_ident 和 parse_ident 處理含空白與大寫的資料表名稱](/posts/pg-162-quote-ident-parse-ident/)

# 用 XMLTABLE 把 XML 訂單展開成資料列

淑芬說：「有幾家供應商用 XML 傳訂單過來，一份訂單裡有好幾項商品，可以把每項商品拆成一列嗎。」

阿哲說：「可以用 XMLTABLE，指定要取出哪些元素，再把屬性和子元素轉成欄位。」

老周說：「我們用幾份示範訂單試試看。」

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
CREATE TABLE xml_demo (
 id integer PRIMARY KEY,
 supplier text,
 doc xml
);
```

老周說：「建立示範表，用 xml 欄位存放訂單文件。」

```
CREATE TABLE
```

```
INSERT INTO xml_demo VALUES
 (1,'山嵐茶行',
  ('<order><item code="A1"><name>咖啡豆</name><qty>12</qty><price>50</price></item>' ||
   '<item code="A2"><name>茶包</name><qty>28</qty></item></order>')::xml),
 (2,'青山紙品',
  '<order><item code="B1"><name>紙杯</name><qty>40</qty><price>3</price></item></order>'),
 (3,'港口杯行','<order></order>');
```

淑芬說：「放入三家供應商的訂單，山嵐茶行有兩項商品，港口杯行的訂單沒有商品。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3。」

```
SELECT d.supplier, x.*
FROM xml_demo AS d,
 XMLTABLE('/order/item' PASSING d.doc
   COLUMNS
     seq FOR ORDINALITY,
     code text PATH '@code',
     name text PATH 'name',
     qty integer PATH 'qty',
     price integer PATH 'price') AS x
ORDER BY d.id, x.seq;
```

老周說：「用 XMLTABLE 找出每個 item 元素。PATH 中的 @ 用來讀取屬性，FOR ORDINALITY 會替每份文件裡的商品編號。」

```
 supplier | seq | code |  name  | qty | price 
----------+-----+------+--------+-----+-------
 山嵐茶行 |   1 | A1   | 咖啡豆 |  12 |    50
 山嵐茶行 |   2 | A2   | 茶包   |  28 |      
 青山紙品 |   1 | B1   | 紙杯   |  40 |     3
(3 rows)
```

淑芬說：「展開後得到三列。山嵐茶行的兩項商品編號是 1 和 2，青山紙品又從 1 開始。茶包沒有寫價格，所以價格是空值。」

```
SELECT d.supplier, x.name, x.qty, x.price,
 x.qty * x.price AS amount
FROM xml_demo AS d,
 XMLTABLE('/order/item' PASSING d.doc
   COLUMNS
     name text PATH 'name',
     qty integer PATH 'qty',
     price integer PATH 'price' DEFAULT 20) AS x
ORDER BY d.id;
```

阿哲說：「這次替缺少價格的商品設定預設價格 20，並計算金額。」

```
 supplier |  name  | qty | price | amount 
----------+--------+-----+-------+--------
 山嵐茶行 | 咖啡豆 |  12 |    50 |    600
 山嵐茶行 | 茶包   |  28 |    20 |    560
 青山紙品 | 紙杯   |  40 |     3 |    120
(3 rows)
```

老周說：「茶包使用預設價格 20，金額是 560。咖啡豆是 600，紙杯是 120。」

```
SELECT d.id, d.supplier,
 count(x.seq) AS items,
 coalesce(sum(x.qty),0) AS total_qty
FROM xml_demo AS d
LEFT JOIN LATERAL
 XMLTABLE('/order/item' PASSING d.doc
   COLUMNS
     seq FOR ORDINALITY,
     qty integer PATH 'qty') AS x ON true
GROUP BY d.id, d.supplier
ORDER BY d.id;
```

淑芬說：「用 LEFT JOIN LATERAL 保留所有供應商，統計各家的商品項數和總數量。」

```
 id | supplier | items | total_qty 
----+----------+-------+-----------
  1 | 山嵐茶行 |     2 |        40
  2 | 青山紙品 |     1 |        40
  3 | 港口杯行 |     0 |         0
(3 rows)
```

阿哲說：「山嵐茶行和青山紙品的總數量都是 40，港口杯行仍保留在結果中，項數和數量都是 0。」

```
SELECT x.name, x.qty
FROM xml_demo AS d,
 XMLTABLE('/order/item[qty >= 20]' PASSING d.doc
   COLUMNS
     name text PATH 'name',
     qty integer PATH 'qty') AS x
ORDER BY x.qty;
```

老周說：「在 XPath 裡直接篩選數量大於或等於 20 的商品。」

```
 name | qty 
------+-----
 茶包 |  28
 紙杯 |  40
(2 rows)
```

淑芬說：「找到茶包 28 和紙杯 40。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.xml_demo') IS NULL AS demo_removed;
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

老周說：「把 XML 拆成一般的資料列之後，計算金額和統計數量都很方便。」

淑芬說：「如果只是假設缺少的價格，還是要再跟供應商確認實際價格。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十九篇終端機畫面：用 XMLTABLE 把 XML 訂單展開成資料列](/images/posts/pg-163-xmltable-orders/terminal.png)
