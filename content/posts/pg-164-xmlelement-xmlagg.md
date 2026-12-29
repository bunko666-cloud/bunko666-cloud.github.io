---
title: "用 xmlelement 和 xmlagg 把訂單資料組成 XML"
date: 2026-12-29T08:53:52+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "XML", "xmlelement", "xmlagg"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 XMLTABLE 把 XML 訂單展開成資料列，這一篇反過來用 xmlelement、xmlforest 和 xmlagg 把資料列組成 XML，並比較空值和特殊字元的處理方式。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 XMLTABLE 把 XML 訂單展開成資料列](/posts/pg-163-xmltable-orders/)

# 用 xmlelement 和 xmlagg 把訂單資料組成 XML

淑芬說：「上一篇是讀取供應商傳來的 XML，這次我想把我們的訂單組成 XML 傳出去。」

阿哲說：「xmlelement 可以建立一個 XML 元素，xmlagg 可以把多列資料合併起來。」

老周說：「我們用幾筆示範訂單試試看。」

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
CREATE TABLE export_demo (
 id integer PRIMARY KEY,
 supplier text,
 product text,
 qty integer,
 note text
);
```

老周說：「建立匯出訂單的示範表。」

```
CREATE TABLE
```

```
INSERT INTO export_demo VALUES
 (1,'山嵐茶行','咖啡豆',12,'上午送達'),
 (2,'青山紙品','紙杯',40,NULL),
 (3,'山嵐茶行','茶包',28,'冷藏 & 密封');
```

淑芬說：「放入三筆示範商品，紙杯沒有備註，茶包的備註裡有一個 & 符號。」

```
INSERT 0 3
```

```
SELECT xmlelement(name item,
 xmlattributes(id AS code),
 xmlforest(product, qty, note)
) AS item_xml
FROM export_demo ORDER BY id;
```

阿哲說：「每一列建立一個 item 元素，把編號放成屬性，再用 xmlforest 一次建立商品、數量和備註等子元素。」

```
                                        item_xml                                        
----------------------------------------------------------------------------------------
 <item code="1"><product>咖啡豆</product><qty>12</qty><note>上午送達</note></item>
 <item code="2"><product>紙杯</product><qty>40</qty></item>
 <item code="3"><product>茶包</product><qty>28</qty><note>冷藏 &amp; 密封</note></item>
(3 rows)
```

老周說：「每列都變成一個 XML 元素。紙杯沒有備註，所以沒有 note 元素。茶包備註中的 & 符號自動轉成 `&amp;`，避免被當成 XML 的特殊符號。」

```
SELECT xmlforest(note AS note) AS omitted,
 xmlelement(name note, note) AS included
FROM export_demo WHERE id = 2;
```

淑芬說：「比較兩種函式遇到空值備註時的結果。」

```
 omitted | included 
---------+----------
         | <note/>
(1 row)
```

阿哲說：「xmlforest 省略了空值，xmlelement 仍然建立一個空的 note 元素。」

```
SELECT supplier,
 xmlelement(name order,
   xmlagg(xmlelement(name item, product) ORDER BY id)
 ) AS order_xml
FROM export_demo
GROUP BY supplier
ORDER BY supplier;
```

老周說：「依供應商分組，用 xmlagg 依照編號合併同一家的商品。」

```
 supplier |                      order_xml                      
----------+-----------------------------------------------------
 山嵐茶行 | <order><item>咖啡豆</item><item>茶包</item></order>
 青山紙品 | <order><item>紙杯</item></order>
(2 rows)
```

淑芬說：「山嵐茶行的訂單包含咖啡豆和茶包，青山紙品的訂單只有紙杯。」

```
SELECT supplier, sum(qty) AS total_qty,
 xmlelement(name order,
   xmlattributes(sum(qty) AS total),
   xmlagg(xmlelement(name qty, qty) ORDER BY id)
 ) AS quantities
FROM export_demo
GROUP BY supplier
ORDER BY supplier;
```

阿哲說：「再把每家供應商的總數量放進訂單的屬性。」

```
 supplier | total_qty |                      quantities                      
----------+-----------+------------------------------------------------------
 山嵐茶行 |        40 | <order total="40"><qty>12</qty><qty>28</qty></order>
 青山紙品 |        40 | <order total="40"><qty>40</qty></order>
(2 rows)
```

老周說：「兩家的總數量都是 40。山嵐茶行是 12 加 28，青山紙品是單獨一筆 40。」

```
SELECT xmlelement(name items,
 xmlagg(xmlelement(name item, product))
) AS no_items,
xmlagg(xmlelement(name item, product)) IS NULL AS aggregate_is_null
FROM export_demo
WHERE qty > 100;
```

淑芬說：「試試篩選數量超過 100 的商品，看看沒有資料時會產生什麼。」

```
 no_items | aggregate_is_null 
----------+-------------------
 <items/> | t
(1 row)
```

阿哲說：「沒有符合的資料時，xmlagg 回傳空值，外層的 xmlelement 仍會建立一個空的 items 元素。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.export_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，示範資料表已經不在了。」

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

淑芬說：「依供應商分組後，一家的多項商品就能合成一份 XML 訂單。」

阿哲說：「匯出前先確認對方希望保留空的備註元素，還是直接省略，再選擇對應的函式。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十篇終端機畫面：用 xmlelement 和 xmlagg 把訂單資料組成 XML](/images/posts/pg-164-xmlelement-xmlagg/terminal.png)
