---
title: "綜合演練二十一：門市商品評價與客訴整理"
date: 2026-12-29T10:39:55+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "客訴", "全文檢索", "TABLESAMPLE", "JSON"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入門市商品評價，以全文檢索分類客訴，產生歷史示範資料並用固定種子抽樣檢查，再產生每月客訴 JSON 報表並核對筆數。演練結束後退回整個交易。"
---

上一篇：[綜合演練二十：供應商報價比較與年度合約](/posts/pg-190-integrated-supplier-quotes-contracts/)

# 綜合演練二十一：門市商品評價與客訴整理

淑芬說：「門市每天收到很多商品評價，我想把低分客訴分成配送、包裝和品質，方便各門市追蹤。」

阿哲說：「我們把分類詞存在規則表中，用全文檢索自動分類，再抽樣檢查原文，最後做每月客訴報表。」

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

## 第一階段：匯入門市商品評價

相關文章：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用暫存表先放中間結果](/posts/pg-41-temp-table/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
BEGIN;
```

阿哲說：「開始一個交易，這次評價與客訴整理演練最後會全部退回。」

```
BEGIN
```

```
CREATE SCHEMA rv;
```

老周說：「建立這次評價整理用的 rv 結構描述。」

```
CREATE SCHEMA
```

```
CREATE TEMP TABLE review_in (
 id integer,
 store text,
 item text,
 review_day date,
 rating integer,
 body text
);
```

淑芬說：「建立暫存表接收評價。」

```
CREATE TABLE
```

```
\copy review_in FROM '匯入/評價.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入門市收到的英文評價，另外加入一筆中文評價來觀察全文檢索的限制。」

```
COPY 8
```

老周說：「匯入了 8 筆評價。」

```
SELECT id,rating,body
FROM review_in
WHERE rating IS NULL OR rating NOT BETWEEN 1 AND 5;
```

淑芬說：「找出評分不在 1 到 5 之間的資料。」

```
 id | rating |      body      
----+--------+----------------
  7 |      9 | Invalid rating
(1 row)
```

阿哲說：「第 7 筆評分是 9，不在允許範圍內。」

```
CREATE TABLE rv.reviews (
 id integer PRIMARY KEY,
 store text NOT NULL,
 item text NOT NULL,
 review_day date NOT NULL,
 rating integer NOT NULL CHECK (rating BETWEEN 1 AND 5),
 body text NOT NULL,
 search tsvector GENERATED ALWAYS AS (
   to_tsvector('english',body)
 ) STORED,
 category text
);
```

老周說：「建立正式評價表，自動把評價內容轉成英文全文檢索用的資料。」

```
CREATE TABLE
```

```
INSERT INTO rv.reviews
 (id,store,item,review_day,rating,body)
SELECT id,store,item,review_day,rating,body
FROM review_in
WHERE rating BETWEEN 1 AND 5;
```

淑芬說：「只轉入評分有效的評價。」

```
INSERT 0 7
```

阿哲說：「轉入了 7 筆有效評價。」

## 第二階段：用全文檢索分類客訴

相關文章：[用全文檢索找出文字裡的詞](/posts/pg-66-full-text/)、[用 GIN 索引加快全文檢索](/posts/pg-67-gin-full-text/)、[用產生欄位依其他欄位算出一欄](/posts/pg-47-generated/)

```
SELECT to_tsvector('english','Deliveries were late')
 AS english,
 to_tsvector('simple','包裝破損而且茶葉受潮')
 AS chinese;
```

老周說：「比較英文和中文經過全文檢索後的結果。」

```
        english        |         chinese          
-----------------------+--------------------------
 'deliveri':1 'late':3 | '包裝破損而且茶葉受潮':1
(1 row)
```

淑芬說：「英文會拆成詞並整理詞形，中文整句仍是一個詞。PostgreSQL 內建的全文檢索不會替中文斷詞，所以這次以英文評價示範；中文需要先斷詞，或改用其他查詢方式。」

```
CREATE TABLE rv.rules (
 priority integer PRIMARY KEY,
 category text NOT NULL,
 terms text NOT NULL
);
```

阿哲說：「建立分類規則表，數字小的優先。」

```
CREATE TABLE
```

```
INSERT INTO rv.rules VALUES
 (1,'配送','late | delay | delivery'),
 (2,'包裝','damaged | broken | leak'),
 (3,'品質','bitter | stale | sour');
```

老周說：「加入配送、包裝和品質三類搜尋詞。直線表示符合其中一個詞即可。」

```
INSERT 0 3
```

```
CREATE INDEX reviews_search_idx
ON rv.reviews USING gin(search);
```

淑芬說：「建立 GIN 索引，供全文檢索使用。」

```
CREATE INDEX
```

```
SELECT r.id,k.category,
 round(ts_rank(
   r.search,to_tsquery('english',k.terms)
 )::numeric,3) AS rank
FROM rv.reviews AS r
JOIN rv.rules AS k
 ON r.search @@ to_tsquery('english',k.terms)
WHERE r.rating<=3
ORDER BY r.id,k.priority;
```

阿哲說：「找出評分 3 分以下的評價和符合的分類，並顯示全文檢索的相關程度。」

```
 id | category | rank  
----+----------+-------
  1 | 配送     | 0.041
  2 | 包裝     | 0.020
  4 | 品質     | 0.020
  6 | 配送     | 0.020
  6 | 包裝     | 0.020
(5 rows)
```

老周說：「第 6 筆同時符合配送和包裝兩類，需要依優先順序決定採用哪一類。」

```
CREATE VIEW rv.pending AS
SELECT r.id,r.rating,
 CASE
  WHEN r.rating>3 THEN '正面評價'
  ELSE coalesce((
    SELECT k.category
    FROM rv.rules AS k
    WHERE r.search @@ to_tsquery('english',k.terms)
    ORDER BY k.priority
    LIMIT 1
  ),'待人工確認')
 END AS category
FROM rv.reviews AS r
WHERE r.category IS NULL;
```

淑芬說：「建立分類檢視。評分 4 到 5 分列為正面評價；其他評價採用優先順序最高的分類，沒有符合的詞就留給人工確認。」

```
CREATE VIEW
```

```
UPDATE rv.reviews AS r
SET category=p.category
FROM rv.pending AS p
WHERE r.id=p.id;
```

阿哲說：「把分類結果寫入評價表。」

```
UPDATE 7
```

```
SELECT id,rating,category
FROM rv.reviews
ORDER BY id;
```

老周說：「查看匯入評價的分類。」

```
 id | rating |  category  
----+--------+------------
  1 |      2 | 配送
  2 |      1 | 包裝
  3 |      5 | 正面評價
  4 |      2 | 品質
  5 |      2 | 待人工確認
  6 |      1 | 配送
  8 |      1 | 待人工確認
(7 rows)
```

淑芬說：「第 6 筆依優先順序歸為配送。第 3 筆是正面評價，第 5 筆和第 8 筆沒有符合分類規則，留待人工確認。」

```
UPDATE rv.reviews
SET category='包裝'
WHERE id=8 AND category='待人工確認'
RETURNING id,category;
```

阿哲說：「模擬人工閱讀第 8 筆中文評價後，將它歸類為包裝。第 5 筆繼續保留待確認。」

```
 id | category 
----+----------
  8 | 包裝
(1 row)

UPDATE 1
```

老周說：「第 8 筆已改為包裝。」

下面是實際在終端機跑過的畫面，第一部分是匯入評價和使用全文檢索分類客訴。

![第二百零七篇終端機畫面：綜合演練二十一：門市商品評價與客訴整理（第一至第二階段）](/images/posts/pg-191-integrated-store-reviews-complaints/terminal-1.png)

## 第三階段：產生歷史評價並抽樣檢查

相關文章：[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[用 TABLESAMPLE 從資料表隨機抽取樣本](/posts/pg-123-tablesample/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[用 ANALYZE 更新統計資料](/posts/pg-77-analyze/)

```
INSERT INTO rv.reviews
 (id,store,item,review_day,rating,body)
SELECT 100+g,
 CASE WHEN g%2=0 THEN '台北' ELSE '台中' END,
 '茶包',
 DATE '2026-11-01'+(g%60),
 CASE WHEN g%4=0 THEN 5 ELSE 2 END,
 CASE
  WHEN g%4=0 THEN 'Very good tea'
  WHEN (g/4)%4=0 THEN 'The parcel was late'
  WHEN (g/4)%4=1 THEN 'The box was damaged'
  WHEN (g/4)%4=2 THEN 'The tea tasted bitter'
  ELSE 'I would not buy this again'
 END
FROM generate_series(1,10000) AS g;
```

淑芬說：「另外產生 10000 筆示範歷史評價，讓抽樣有足夠的資料。」

```
INSERT 0 10000
```

阿哲說：「新增了 10000 筆示範歷史評價。」

```
UPDATE rv.reviews AS r
SET category=p.category
FROM rv.pending AS p
WHERE r.id=p.id;
```

老周說：「用相同規則分類新增的歷史評價。」

```
UPDATE 10000
```

淑芬說：「新增的 10000 筆也完成分類。」

```
ANALYZE rv.reviews;
```

阿哲說：「更新評價表的統計資訊。」

```
ANALYZE
```

```
CREATE TEMP TABLE spot AS
SELECT id,rating,category,body
FROM rv.reviews
TABLESAMPLE BERNOULLI (0.05) REPEATABLE (42);
```

老周說：「使用 BERNOULLI 逐列抽樣，每列有 0.05% 的機率被抽到，並以 REPEATABLE 固定抽樣種子。」

```
SELECT 3
```

```
SELECT id,rating,category,body
FROM spot
ORDER BY id;
```

淑芬說：「查看抽到的評價，供人工核對原文和分類。」

```
  id  | rating |  category  |            body            
------+--------+------------+----------------------------
 1150 |      2 | 品質       | The tea tasted bitter
 6810 |      2 | 包裝       | The box was damaged
 9554 |      2 | 待人工確認 | I would not buy this again
(3 rows)
```

阿哲說：「這次抽到 3 筆，分別是品質、包裝和待人工確認。TABLESAMPLE 不會保證抽到固定筆數，這個小樣本只用來人工查看評價原文和分類。」

```
WITH again AS (
 SELECT id
 FROM rv.reviews
 TABLESAMPLE BERNOULLI (0.05) REPEATABLE (42)
)
SELECT
 (SELECT count(*) FROM spot) AS first_count,
 (SELECT count(*) FROM again) AS second_count,
 NOT EXISTS (
   (SELECT id FROM spot EXCEPT SELECT id FROM again)
   UNION ALL
   (SELECT id FROM again EXCEPT SELECT id FROM spot)
 ) AS same_sample;
```

老周說：「用相同種子再抽一次，確認資料沒有改變時，抽到的是同一批資料。」

```
 first_count | second_count | same_sample 
-------------+--------------+-------------
           3 |            3 | t
(1 row)
```

淑芬說：「兩次都是 3 筆，結果為 t，代表兩次抽到的編號完全相同。若資料表內容改變，即使種子相同也不保證得到相同樣本。」

```
WITH big_sample AS (
 SELECT rating,category
 FROM rv.reviews
 TABLESAMPLE BERNOULLI (10) REPEATABLE (42)
)
SELECT count(*) AS sample_rows,
 round(100.0*count(*) FILTER (WHERE rating<=3)
       /count(*),1) AS sampled_pct
FROM big_sample;
```

阿哲說：「另抽約 10% 的資料，粗略估計低分評價的比例。抽樣結果只是近似值。」

```
 sample_rows | sampled_pct 
-------------+-------------
         951 |        75.8
(1 row)
```

老周說：「抽到 951 筆，其中低分評價約占 75.8%。」

```
SELECT count(*) AS all_rows,
 round(100.0*count(*) FILTER (WHERE rating<=3)
       /count(*),1) AS actual_pct
FROM rv.reviews;
```

淑芬說：「計算全部資料的實際比例，和抽樣估計相比。」

```
 all_rows | actual_pct 
----------+------------
    10007 |       75.0
(1 row)
```

阿哲說：「全部 10007 筆中，低分評價實際占 75.0%，和抽樣估計接近。」

## 第四階段：產生每月客訴 JSON 報表

相關文章：[把一筆資料寫成 JSON](/posts/pg-36-json/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[用 to_char 調整數字和日期時間的顯示格式](/posts/pg-134-to-char-formatting/)

```
CREATE TABLE rv.monthly AS
WITH counts AS (
 SELECT to_char(review_day,'YYYY-MM') AS month,
        category,count(*) AS n
 FROM rv.reviews
 WHERE rating<=3
 GROUP BY 1,2
)
SELECT month,
 jsonb_build_object(
   'complaints',sum(n),
   'categories',jsonb_object_agg(category,n)
 ) AS report
FROM counts
GROUP BY month;
```

老周說：「只統計 3 分以下的客訴，依月份和分類彙總成 JSON。」

```
SELECT 2
```

```
SELECT month,jsonb_pretty(report) AS report
FROM rv.monthly
ORDER BY month;
```

淑芬說：「把每月報表以容易閱讀的格式展開，查看客訴類別和筆數。」

```
  month  |          report           
---------+---------------------------
 2026-11 | {                        +
         |     "categories": {      +
         |         "包裝": 919,     +
         |         "品質": 919,     +
         |         "配送": 921,     +
         |         "待人工確認": 918+
         |     },                   +
         |     "complaints": 3677   +
         | }
 2026-12 | {                        +
         |     "categories": {      +
         |         "包裝": 958,     +
         |         "品質": 957,     +
         |         "配送": 956,     +
         |         "待人工確認": 958+
         |     },                   +
         |     "complaints": 3829   +
         | }
(2 rows)
```

阿哲說：「11 月有 3677 筆客訴，12 月有 3829 筆，每個月都列出各類客訴的筆數。」

```
SELECT month,
 (report->>'complaints')::integer AS json_total,
 (
   SELECT count(*)
   FROM rv.reviews AS r
   WHERE r.rating<=3
     AND to_char(r.review_day,'YYYY-MM')=m.month
 ) AS actual_total
FROM rv.monthly AS m
ORDER BY month;
```

老周說：「核對 JSON 報表中的客訴總數和原始評價表。」

```
  month  | json_total | actual_total 
---------+------------+--------------
 2026-11 |       3677 |         3677
 2026-12 |       3829 |         3829
(2 rows)
```

淑芬說：「兩個月的 JSON 總數都和原始評價表一致。」

```
SELECT store,count(*) AS pending
FROM rv.reviews
WHERE category='待人工確認'
GROUP BY store
ORDER BY store;
```

阿哲說：「依門市列出仍待人工確認的客訴。」

```
 store | pending 
-------+---------
 台中  |    1250
 台北  |     626
(2 rows)
```

老周說：「台中還有 1250 筆、台北還有 626 筆待人工確認，月報保留了這些資料，沒有把它們丟掉。」

## 第五階段：退回演練並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

淑芬說：「演練結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('rv') IS NULL AS demo_removed;
```

老周說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，rv 已經移除。」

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

## 演練回顧

阿哲說：「全文檢索可以先做初步分類，抽樣能幫助我們檢查分類結果，無法判斷的客訴仍保留給人工處理。」

老周說：「每月 JSON 報表使用全部資料計算，並和原始評價表核對過筆數。」

淑芬說：「今天的演練資料已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是歷史評價抽樣檢查和每月客訴報表。

![第二百零七篇終端機畫面：綜合演練二十一：門市商品評價與客訴整理（第三至第五階段）](/images/posts/pg-191-integrated-store-reviews-complaints/terminal-2.png)
