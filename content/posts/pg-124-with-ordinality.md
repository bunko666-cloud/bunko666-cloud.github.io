---
title: "用 WITH ORDINALITY 保留展開資料的順序"
date: 2026-12-29T06:56:43+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "WITH ORDINALITY", "陣列"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 TABLESAMPLE 從資料表隨機抽取樣本，這一篇用 WITH ORDINALITY 在展開陣列時加上位置編號。示範保留每家供應商品項的原本順序、取出第一個品項、用 LEFT JOIN LATERAL 保留空陣列的供應商，也用在拆開文字、同時展開兩個陣列和反向組合陣列。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 TABLESAMPLE 從資料表隨機抽取樣本](/posts/pg-123-tablesample/)

# 用 WITH ORDINALITY 保留展開資料的順序

淑芬說：「供應商的品項放在陣列裡，原本的排列有先後順序。展開成一列一列之後，還能保留這個順序嗎。」

阿哲說：「可以在 FROM 裡的函式後面加上 WITH ORDINALITY，它會多給一個位置編號。」

老周說：「那我們用幾家供應商試試看。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「還是示範用的採購目錄。」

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
CREATE TABLE ordinal_demo (supplier text, items text[]);
```

老周說：「建立示範資料表 ordinal_demo，items 用文字陣列記錄每家供應商的品項。」

```
CREATE TABLE
```

```
INSERT INTO ordinal_demo VALUES
 ('山嵐茶行', ARRAY['咖啡豆','茶包','紅茶']),
 ('青山紙品', ARRAY['紙杯','杯蓋']),
 ('港口杯行', ARRAY[]::text[]);
```

淑芬說：「放入三家供應商，港口杯行的陣列是空的。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3。」

```
SELECT supplier, items FROM ordinal_demo ORDER BY supplier;
```

老周說：「看看原本的資料。」

```
 supplier |       items        
----------+--------------------
 山嵐茶行 | {咖啡豆,茶包,紅茶}
 港口杯行 | {}
 青山紙品 | {紙杯,杯蓋}
(3 rows)
```

淑芬說：「山嵐茶行依序是咖啡豆、茶包、紅茶，青山紙品是紙杯、杯蓋，港口杯行沒有品項。」

```
SELECT supplier, unnest(items) AS item
FROM ordinal_demo ORDER BY supplier, item;
```

阿哲說：「先用 unnest 把陣列展開，再依品名排序。」

```
 supplier |  item  
----------+--------
 山嵐茶行 | 咖啡豆
 山嵐茶行 | 紅茶
 山嵐茶行 | 茶包
 青山紙品 | 杯蓋
 青山紙品 | 紙杯
(5 rows)
```

老周說：「山嵐茶行變成咖啡豆、紅茶、茶包。這樣就看不出原本陣列裡的順序了。」

```
SELECT o.supplier, u.item, u.pos
FROM ordinal_demo o
CROSS JOIN LATERAL unnest(o.items) WITH ORDINALITY AS u(item, pos)
ORDER BY o.supplier, u.pos;
```

淑芬說：「在 unnest 後面加上 WITH ORDINALITY，多產生一個從 1 開始的位置欄位 pos。」

```
 supplier |  item  | pos 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |   1
 山嵐茶行 | 茶包   |   2
 山嵐茶行 | 紅茶   |   3
 青山紙品 | 紙杯   |   1
 青山紙品 | 杯蓋   |   2
(5 rows)
```

阿哲說：「山嵐茶行的咖啡豆、茶包、紅茶分別是 1、2、3。青山紙品又從 1 開始，紙杯是 1，杯蓋是 2。」

```
SELECT o.supplier, u.item, u.pos
FROM ordinal_demo o
CROSS JOIN LATERAL unnest(o.items) WITH ORDINALITY AS u(item, pos)
WHERE u.pos = 1
ORDER BY o.supplier;
```

老周說：「只取每家供應商的第一個品項。」

```
 supplier |  item  | pos 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |   1
 青山紙品 | 紙杯   |   1
(2 rows)
```

淑芬說：「山嵐茶行是咖啡豆，青山紙品是紙杯。」

```
SELECT o.supplier, u.item, u.pos
FROM ordinal_demo o
LEFT JOIN LATERAL unnest(o.items) WITH ORDINALITY AS u(item, pos) ON true
ORDER BY o.supplier, u.pos;
```

阿哲說：「前面的結果都沒有港口杯行，改用 LEFT JOIN LATERAL，保留沒有品項的供應商。」

```
 supplier |  item  | pos 
----------+--------+-----
 山嵐茶行 | 咖啡豆 |   1
 山嵐茶行 | 茶包   |   2
 山嵐茶行 | 紅茶   |   3
 港口杯行 |        |    
 青山紙品 | 紙杯   |   1
 青山紙品 | 杯蓋   |   2
(6 rows)
```

老周說：「港口杯行出現了，item 和 pos 都是空的。」

```
SELECT s.part, s.pos
FROM regexp_split_to_table('咖啡豆,茶包,咖啡豆,杯蓋', ',') WITH ORDINALITY AS s(part, pos)
ORDER BY s.pos;
```

淑芬說：「WITH ORDINALITY 也可以用在其他回傳多列的函式。這裡用逗號拆開一段文字。」

```
  part  | pos 
--------+-----
 咖啡豆 |   1
 茶包   |   2
 咖啡豆 |   3
 杯蓋   |   4
(4 rows)
```

阿哲說：「咖啡豆出現兩次，分別在第 1 和第 3 個位置，重複的內容也能用位置區分。」

```
SELECT x.item, x.qty, x.pos
FROM ROWS FROM (
  unnest(ARRAY['咖啡豆','茶包','杯蓋']),
  unnest(ARRAY[12,28,6])
) WITH ORDINALITY AS x(item, qty, pos)
ORDER BY x.pos;
```

老周說：「用 ROWS FROM 同時展開品項和數量兩個陣列。」

```
  item  | qty | pos 
--------+-----+-----
 咖啡豆 |  12 |   1
 茶包   |  28 |   2
 杯蓋   |   6 |   3
(3 rows)
```

淑芬說：「咖啡豆 12、茶包 28、杯蓋 6，依相同位置配成三列，pos 是 1、2、3。」

```
SELECT o.supplier,
       array_agg(u.item ORDER BY u.pos DESC) AS reversed_items
FROM ordinal_demo o
CROSS JOIN LATERAL unnest(o.items) WITH ORDINALITY AS u(item, pos)
GROUP BY o.supplier
ORDER BY o.supplier;
```

阿哲說：「最後依位置反向排列，再用 array_agg 組回陣列。」

```
 supplier |   reversed_items   
----------+--------------------
 山嵐茶行 | {紅茶,茶包,咖啡豆}
 青山紙品 | {杯蓋,紙杯}
(2 rows)
```

老周說：「山嵐茶行變成紅茶、茶包、咖啡豆，青山紙品變成杯蓋、紙杯。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.ordinal_demo') IS NULL AS demo_removed;
```

老周說：「確認示範資料表。」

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

阿哲說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor。」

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

阿哲說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「再看檢視。」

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

阿哲說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

老周說：「只有 plpgsql。」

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

阿哲說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

老周說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「WITH ORDINALITY 會替展開的每一列加上從 1 開始的位置，每家供應商各自重新編號。」

老周說：「有了位置，就能保留原本的順序、取出第一個品項，或是反向組合回陣列。」

淑芬說：「以後展開有順序的清單，我會記得加上 WITH ORDINALITY。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十篇終端機畫面：用 WITH ORDINALITY 保留展開資料的順序](/images/posts/pg-124-with-ordinality/terminal.png)
