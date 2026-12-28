---
title: "用 schema 把資料表分開放"
date: 2026-12-29T00:35:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "schema", "search_path"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇把查詢結果存成實體化檢視，這一篇用 schema 把資料表分開放。阿哲先用 dn 和 dt 看目前的 schema 和資料表，再在交易裡用 CREATE SCHEMA 建立名為帳務的 schema，因為名稱是中文，所以加上雙引號。接著在帳務裡用 CREATE TABLE AS SELECT 從 purchase 算出每個供應商的筆數和數量合計，存成 supplier_total，再用 INSERT 從 vendor 補上沒有進貨的港口杯行，查詢時在表名前面寫上帳務和一個點。然後用 SHOW search_path 看到搜尋路徑裡沒有帳務，所以不寫 schema 名稱直接查 supplier_total 會出現 relation does not exist，再用 dn 和 dt 帳務.* 看到新的 schema 和裡面的資料表。最後 ROLLBACK，帳務和 supplier_total 都消失，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[把查詢結果存成實體化檢視](/posts/pg-42-materialized-view/)

# 用 schema 把資料表分開放

老周說：「帳務這邊整理出來的合計表，和採購每天在用的進貨表放在一起，清單會愈來愈長。可以把它們分開放嗎。」

阿哲說：「可以，用 schema。schema 就像資料庫裡的一個分類，資料表、檢視這些物件都放在某一個 schema 裡面。之前我們建立的 purchase 和 vendor，都放在預設的 public 這個 schema 裡。另外建立一個 schema，把帳務用的資料表放進去，清單就會分開。」

淑芬說：「那今天就來建立一個帳務的 schema，看看資料表怎麼放進去。」

阿哲說：「好。今天建立 schema 和資料表，都放在同一個交易裡，最後用 ROLLBACK 退回，資料庫會回到原來的樣子。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先用 \dn 看看目前有哪些 schema。」

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
(1 row)
```

淑芬說：「只有 public 一個。」

阿哲說：「對。再用 \dt 看看目前的資料表。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「清單的第一欄是 Schema，purchase 和 vendor 都在 public 裡。」

阿哲說：「對，平常寫 purchase，其實就是 public 裡的 purchase。先開始交易，再建立新的 schema。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「建立 schema 用 CREATE SCHEMA。這次的名稱是中文的帳務，中文名稱要加上雙引號。」

```
CREATE SCHEMA "帳務";
```

```
CREATE SCHEMA
```

淑芬說：「回應是 CREATE SCHEMA，建立好了。」

阿哲說：「接著在帳務這個 schema 裡建立資料表。在表名前面寫上 schema 名稱和一個點，就是 "帳務".supplier_total。內容從 purchase 算出來，每個供應商的筆數和數量合計。」

```
CREATE TABLE "帳務".supplier_total AS SELECT supplier, count(*) AS n, sum(qty) AS total_qty FROM purchase GROUP BY supplier;
```

```
SELECT 2
```

老周說：「回應是 SELECT 2，表示從 purchase 算出 2 筆，放進新的資料表。」

阿哲說：「查詢這張表的時候，也在表名前面寫上 "帳務".。」

```
SELECT supplier, n, total_qty FROM "帳務".supplier_total ORDER BY supplier;
```

```
 supplier | n | total_qty 
----------+---+-----------
 山嵐茶行 | 2 |        40
 青山紙品 | 3 |       150
(2 rows)
```

淑芬說：「山嵐茶行 2 筆，合計 40。青山紙品 3 筆，合計 150。」

老周說：「港口杯行沒有進貨，所以沒有出現。帳務這邊想把每一家供應商都列出來，可以補上港口杯行嗎。」

阿哲說：「可以，從 vendor 選出港口杯行，筆數和合計都寫 0，INSERT 進 "帳務".supplier_total。」

```
INSERT INTO "帳務".supplier_total (supplier, n, total_qty) SELECT name, 0, 0 FROM vendor WHERE name = '港口杯行';
```

```
INSERT 0 1
```

```
SELECT supplier, n, total_qty FROM "帳務".supplier_total ORDER BY supplier;
```

```
 supplier | n | total_qty 
----------+---+-----------
 山嵐茶行 | 2 |        40
 港口杯行 | 0 |         0
 青山紙品 | 3 |       150
(3 rows)
```

淑芬說：「港口杯行補上了，筆數和合計都是 0，現在是三家。」

老周說：「剛才查詢都要在前面寫帳務，如果不寫，直接查 supplier_total 呢。」

阿哲說：「這和 search_path 有關。只寫表名、沒有寫 schema 名稱的時候，PostgreSQL 會照 search_path 列出的 schema，一個一個去找。先用 SHOW search_path 看看目前的搜尋路徑。」

```
SHOW search_path;
```

阿哲說：「結果是兩個項目，第一個代表目前登入的使用者名稱，第二個是 public，裡面沒有帳務。畫面裡的結果可以在文章最後的終端機截圖看到。」

阿哲說：「再用 \dn 看看目前有哪些 schema。」

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
 帳務   | box
(2 rows)
```

老周說：「現在有 public 和帳務兩個 schema 了。」

阿哲說：「要看某一個 schema 裡的資料表，在 \dt 後面寫上 schema 名稱、一個點和星號。」

```
\dt "帳務".*
```

```
             List of tables
 Schema |      Name      | Type  | Owner 
--------+----------------+-------+-------
 帳務   | supplier_total | table | box
(1 row)
```

淑芬說：「這裡列出帳務裡的 supplier_total，Schema 那一欄寫的是帳務。」

老周說：「那就來試試看不寫 schema 名稱。」

```
SELECT supplier, n, total_qty FROM supplier_total ORDER BY supplier;
```

```
ERROR:  relation "supplier_total" does not exist
LINE 1: SELECT supplier, n, total_qty FROM supplier_total ORDER BY s...
                                           ^
```

老周說：「出現 relation "supplier_total" does not exist，找不到這張表。」

阿哲說：「對，因為搜尋路徑只找使用者和 public，不會去帳務裡找，所以要寫上 "帳務". 才找得到。LINE 那一行最後是 s...，是 psql 把比較長的那一行後面省略掉了。另外，在交易裡出現錯誤以後，提示的結尾會從星號變成驚嘆號，表示這個交易已經因為錯誤而中止，要等 ROLLBACK 以後才能繼續。」

淑芬說：「好，今天的修改都在交易裡，現在用 ROLLBACK 退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
(1 row)
```

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「帳務不見了，資料表也只剩 public 裡的 purchase 和 vendor。」

```
SELECT supplier, n, total_qty FROM "帳務".supplier_total ORDER BY supplier;
```

```
ERROR:  relation "帳務.supplier_total" does not exist
LINE 1: SELECT supplier, n, total_qty FROM "帳務".supplier_total ORD...
                                           ^
```

淑芬說：「用 "帳務".supplier_total 去查，也出現 relation does not exist，表示這張表也一起退回了。」

阿哲說：「最後確認一下資料。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

```
\dm
```

```
Did not find any materialized views.
```

```
\ds
```

```
Did not find any sequences.
```

老周說：「進貨還是五筆，咖啡豆是 12，供應商還是三家。索引和檢視都和原來一樣，沒有實體化檢視，也沒有序號。」

淑芬說：「以後不同用途的資料表，就可以分開放在不同的 schema 裡，查詢的時候在表名前面寫上 schema 名稱。」

阿哲說：「好。今天先學會用 schema 把資料表分開放，也看到搜尋路徑裡沒有的 schema，不寫名稱就找不到裡面的資料表。」

下面是實際在終端機跑過的畫面。

![第五十九篇終端機畫面：用 schema 把資料表分開放](/images/posts/pg-43-schema/terminal.png)
