---
title: "用 jsonb_to_recordset 把 JSON 陣列轉成資料列"
date: 2026-12-29T07:33:37+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JSON", "jsonb"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇在 WITH 裡寫入資料並搬移已出貨的訂單，這一篇把供應商送來的 JSON 轉成資料列，加總數量、寫入資料表，最後再把資料列轉回 JSON。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)

# 用 jsonb_to_recordset 把 JSON 陣列轉成資料列

淑芬說：「供應商用 JSON 送來出貨明細，一份裡面有好幾個品項，我想把品項轉成一列一列來計算。」

阿哲說：「jsonb_to_record 可以把一個 JSON 物件轉成一列，jsonb_to_recordset 可以把 JSON 陣列轉成多列，並指定每一欄的型別。」

老周說：「那我們準備兩份出貨資料。」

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
CREATE TABLE delivery_json_demo (id integer, payload jsonb);
```

老周說：「建立 delivery_json_demo，存放 JSON 格式的出貨資料。」

```
CREATE TABLE
```

```
INSERT INTO delivery_json_demo VALUES
 (1,'{"supplier":"山嵐茶行","lines":[
   {"item":"咖啡豆","qty":12,"day":"2026-12-29"},
   {"item":"茶包","qty":28,"day":"2026-12-30"}]}'),
 (2,'{"supplier":"青山紙品","lines":[
   {"item":"紙杯","qty":40,"day":"2026-12-29","note":"加急"},
   {"item":"糖包","qty":30}]}');
```

淑芬說：「放入山嵐茶行和青山紙品的資料，每份各有兩個品項。」

```
INSERT 0 2
```

阿哲說：「回覆 INSERT 0 2。」

```
SELECT d.id, h.supplier
FROM delivery_json_demo d,
 jsonb_to_record(d.payload) AS h(supplier text)
ORDER BY d.id;
```

老周說：「先用 jsonb_to_record 取出每份資料的供應商。」

```
 id | supplier 
----+----------
  1 | 山嵐茶行
  2 | 青山紙品
(2 rows)
```

淑芬說：「第 1 份是山嵐茶行，第 2 份是青山紙品。」

```
SELECT d.id, x.item, x.qty, x.day
FROM delivery_json_demo d,
 jsonb_to_recordset(d.payload -> 'lines')
   AS x(item text, qty integer, day date)
ORDER BY d.id, x.item;
```

阿哲說：「用 jsonb_to_recordset 展開 lines 陣列。」

```
 id |  item  | qty |    day     
----+--------+-----+------------
  1 | 咖啡豆 |  12 | 2026-12-29
  1 | 茶包   |  28 | 2026-12-30
  2 | 糖包   |  30 | 
  2 | 紙杯   |  40 | 2026-12-29
(4 rows)
```

老周說：「展開成四列。糖包原本沒有 day，所以日期是空值。紙杯多了一個 note，但我們沒有列出這一欄，所以結果裡沒有它。」

```
SELECT d.id, d.payload ->> 'supplier' AS supplier,
 sum(x.qty) AS total_qty
FROM delivery_json_demo d,
 jsonb_to_recordset(d.payload -> 'lines') AS x(qty integer)
GROUP BY d.id, d.payload ->> 'supplier'
ORDER BY d.id;
```

淑芬說：「依每份出貨資料加總數量。」

```
 id | supplier | total_qty 
----+----------+-----------
  1 | 山嵐茶行 |        40
  2 | 青山紙品 |        70
(2 rows)
```

阿哲說：「山嵐茶行合計 40，青山紙品合計 70。qty 已經指定為 integer，可以直接用 sum 加總。」

```
CREATE TABLE delivery_line_demo (item text, qty integer, day date);
```

老周說：「建立另一張示範表，存放整理後的明細。」

```
CREATE TABLE
```

```
INSERT INTO delivery_line_demo
SELECT p.*
FROM delivery_json_demo d,
 jsonb_populate_recordset(NULL::delivery_line_demo, d.payload -> 'lines') AS p;
```

淑芬說：「用 jsonb_populate_recordset 寫入。它會依照指定資料表的欄位和型別轉換，不必再逐欄寫出定義。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT item, day, pg_typeof(qty) AS qty_type, pg_typeof(day) AS day_type
FROM delivery_line_demo ORDER BY item;
```

老周說：「看看寫入的資料和欄位型別。」

```
  item  |    day     | qty_type | day_type 
--------+------------+----------+----------
 咖啡豆 | 2026-12-29 | integer  | date
 糖包   |            | integer  | date
 紙杯   | 2026-12-29 | integer  | date
 茶包   | 2026-12-30 | integer  | date
(4 rows)
```

淑芬說：「qty 是 integer，day 是 date。糖包的日期仍然是空值。」

```
SAVEPOINT before_bad_json;
```

阿哲說：「設一個儲存點。」

```
SAVEPOINT
```

```
SELECT * FROM jsonb_to_recordset('[{"item":"杯蓋","qty":"六個"}]'::jsonb)
 AS x(item text, qty integer);
```

老周說：「試著轉換一筆數量寫成六個的資料。」

```
ERROR:  invalid input syntax for type integer: "六個"
```

淑芬說：「出現錯誤，六個無法轉成 integer。」

```
ROLLBACK TO SAVEPOINT before_bad_json;
```

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK
```

```
SELECT jsonb_agg(to_jsonb(l) ORDER BY l.item) AS lines
FROM delivery_line_demo l
WHERE l.day = DATE '2026-12-29';
```

老周說：「把 12 月 29 日的明細再轉回 JSON 陣列。」

```
                                                 lines                                                  
--------------------------------------------------------------------------------------------------------
 [{"day": "2026-12-29", "qty": 12, "item": "咖啡豆"}, {"day": "2026-12-29", "qty": 40, "item": "紙杯"}]
(1 row)
```

淑芬說：「結果包含咖啡豆 12 和紙杯 40。to_jsonb 把每一列轉成物件，jsonb_agg 再把這些物件合成陣列。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.delivery_json_demo') IS NULL AS json_removed,
 to_regclass('public.delivery_line_demo') IS NULL AS line_removed;
```

淑芬說：「確認兩張示範資料表。」

```
 json_removed | line_removed 
--------------+--------------
 t            | t
(1 row)
```

阿哲說：「兩個欄位都是 t，示範資料表已經不在了。」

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

老周說：「收到 JSON 陣列時，可以用 jsonb_to_recordset 指定欄位，轉成一般的資料列來查詢和計算。」

淑芬說：「這次兩份資料展開成四列，山嵐茶行和青山紙品分別是 40 和 70。」

阿哲說：「轉換前也要確認缺少或格式不對的欄位。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十二篇終端機畫面：用 jsonb_to_recordset 把 JSON 陣列轉成資料列](/images/posts/pg-136-jsonb-recordset/terminal.png)
