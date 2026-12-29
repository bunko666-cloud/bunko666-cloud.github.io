---
title: "用 XMLSERIALIZE、xmlcomment 和 IS DOCUMENT 輸出並檢查 XML"
date: 2026-12-29T09:11:39+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "XML", "XMLSERIALIZE", "xmlcomment", "IS DOCUMENT"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 unistr 和 normalize 統一匯入商品文字的編碼形式，這一篇用 XMLSERIALIZE 輸出 XML 文字、用 xmlcomment 加上註解，並用 IS DOCUMENT 檢查是否為完整文件。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 unistr 和 normalize 統一匯入商品文字的編碼形式](/posts/pg-169-unistr-normalize/)

# 用 XMLSERIALIZE、xmlcomment 和 IS DOCUMENT 輸出並檢查 XML

淑芬說：「要把訂單 XML 傳給合作廠商之前，我想先確認內容是完整文件，也想加上一點說明。」

阿哲說：「IS DOCUMENT 可以檢查文件，XMLSERIALIZE 可以把 XML 輸出成文字，xmlcomment 則用來建立註解。」

老周說：「我們用幾筆示範資料試試看。」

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
CREATE TABLE xmlout_demo (
 id integer PRIMARY KEY,
 label text,
 doc xml
);
```

老周說：「建立示範表，存放幾種 XML 資料。」

```
CREATE TABLE
```

```
INSERT INTO xmlout_demo VALUES
 (1,'完整訂單','<order><item>TEA</item><item>CUP</item></order>'),
 (2,'兩個項目','<item>TEA</item><item>CUP</item>'),
 (3,'中文訂單','<order><item>茶包</item></order>'),
 (4,'尚未提供',NULL);
```

淑芬說：「放入完整訂單、兩個並列項目、中文訂單，以及一筆尚未提供的資料。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT id, label,
 doc IS DOCUMENT AS is_document
FROM xmlout_demo ORDER BY id;
```

老周說：「用 IS DOCUMENT 檢查哪些是完整的 XML 文件。」

```
 id |  label   | is_document 
----+----------+-------------
  1 | 完整訂單 | t
  2 | 兩個項目 | f
  3 | 中文訂單 | t
  4 | 尚未提供 | 
(4 rows)
```

淑芬說：「第一筆和第三筆都有單一的根元素，所以是 t。第二筆有兩個並列的項目，是 f。空值的檢查結果仍是空值。」

```
SELECT XMLSERIALIZE(CONTENT doc AS text NO INDENT) AS compact
FROM xmlout_demo WHERE id = 1;
```

阿哲說：「用 XMLSERIALIZE 把第一筆轉成不縮排的文字。」

```
                     compact                     
-------------------------------------------------
 <order><item>TEA</item><item>CUP</item></order>
(1 row)
```

老周說：「結果保留在同一行，適合直接傳送。」

```
SELECT XMLSERIALIZE(DOCUMENT doc AS text INDENT) AS formatted
FROM xmlout_demo WHERE id = 1;
```

淑芬說：「同一份文件改用 INDENT 輸出。」

```
     formatted      
--------------------
 <order>           +
   <item>TEA</item>+
   <item>CUP</item>+
 </order>
(1 row)
```

阿哲說：「加上縮排和換行後，比較容易閱讀。顯示結果右邊的加號表示這是同一個欄位內的換行。」

```
SELECT XMLSERIALIZE(CONTENT doc AS text INDENT) AS chinese,
 pg_typeof(XMLSERIALIZE(CONTENT doc AS text)) AS output_type
FROM xmlout_demo WHERE id = 3;
```

老周說：「看看中文訂單縮排後的輸出，以及輸出結果的型別。」

```
             chinese             | output_type 
---------------------------------+-------------
 <order>                        +| text
   <item>&#x8336;&#x5305;</item>+| 
 </order>                        | 
(1 row)
```

淑芬說：「輸出型別是 text。這次縮排輸出把中文寫成 XML 的字元參照，例如 `&#x8336;` 代表茶，XML 讀取程式會還原成原來的中文。」

```
SELECT id,
 xmlcomment('待包裝'),
 xmlconcat(xmlcomment('待包裝'),
   xmlelement(name orders, doc)) IS DOCUMENT AS is_document
FROM xmlout_demo
WHERE id = 2
ORDER BY id;
```

阿哲說：「用 xmlcomment 建立註解，並預覽替第二筆加上共同的根元素。」

```
 id |  xmlcomment   | is_document 
----+---------------+-------------
  2 | <!--待包裝--> | t
(1 row)
```

老周說：「建立的註解是 `<!--待包裝-->`。替原本的兩個項目加上 orders 根元素後，檢查結果是 t。」

```
UPDATE xmlout_demo
SET doc = xmlelement(name orders, doc)
WHERE id = 2
RETURNING id,
 xmlconcat(xmlcomment('已整理'), doc) AS updated_doc,
 xmlconcat(xmlcomment('已整理'), doc) IS DOCUMENT AS is_document;
```

淑芬說：「更新第二筆資料，並在回傳時加上已整理的註解。」

```
 id |                          updated_doc                           | is_document 
----+----------------------------------------------------------------+-------------
  2 | <!--已整理--><orders><item>TEA</item><item>CUP</item></orders> | t
(1 row)

UPDATE 1
```

阿哲說：「這次更新把兩個項目包進 orders，回傳的內容前面加上了已整理的註解。」

```
SELECT count(*) FILTER (WHERE doc IS DOCUMENT) AS documents,
 count(*) FILTER (WHERE doc IS NULL) AS missing
FROM xmlout_demo;
```

老周說：「統計完整文件和尚未提供的資料。」

```
 documents | missing 
-----------+---------
         3 |       1
(1 row)
```

淑芬說：「完整文件有三筆，尚未提供的有一筆。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.xmlout_demo') IS NULL AS demo_removed;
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

老周說：「檢查時用縮排輸出很方便，實際傳輸時用不縮排的文字比較精簡。」

淑芬說：「回傳的註解只是這次查詢組合出來的內容，這次更新沒有把註解本身存進資料表。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十六篇終端機畫面：用 XMLSERIALIZE、xmlcomment 和 IS DOCUMENT 輸出並檢查 XML](/images/posts/pg-170-xmlserialize-xmlcomment/terminal.png)
