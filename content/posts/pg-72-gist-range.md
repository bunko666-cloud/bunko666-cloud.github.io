---
title: "用 GiST 索引支援範圍查詢"
date: 2026-12-29T02:45:56+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "GiST 索引", "範圍查詢", "索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用多欄索引配合多個條件，這一篇用 GiST 索引支援範圍查詢。阿哲在交易裡建立示範資料表 promo_period，qty_span 這一欄是 int4range，寫入 5000 筆。還沒有索引時，查包含 200 的範圍是 Seq Scan。在 qty_span 上建立 B-tree 索引後，相等比對用了 Index Scan，包含查詢仍然是 Seq Scan。刪掉 B-tree 後用 USING gist 建立索引，列出索引的詳細資料時顯示 Access method 是 gist，查看資料表時顯示 gist (qty_span)。包含 @>、重疊 &&、被包含 <@ 的查詢，預設計畫都用了 Bitmap Index Scan on promo_period_qty_span_gist。重疊範圍放寬到 [100,300) 時符合 2662 筆，預設計畫是 Seq Scan；把 enable_seqscan 設成 off 後才看到索引可以用，之後設回 on。在 text 欄位上建立 GiST 索引會出錯，回到儲存點後繼續。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用多欄索引配合多個條件](/posts/pg-71-multicolumn-index/)

# 用 GiST 索引支援範圍查詢

淑芬說：「上一篇用多欄索引配合多個條件。之前我們看過範圍型別，也看過用排除條件避免範圍互相重疊。如果資料表裡存了很多段數量範圍，我想找出包含某個數量的那幾段，資料多了以後，可以建索引嗎。」

阿哲說：「可以。範圍欄位可以建立 GiST 索引。GiST 是一種索引方法，適合處理包含、重疊這類條件。建立時寫上 USING gist。」

老周說：「範圍欄位不是也可以建立一般的 B-tree 索引嗎，兩者有什麼不同。」

阿哲說：「今天就先看沒有索引時的計畫，再在同一個範圍欄位上建立 B-tree 索引比較，然後改成 GiST 索引，分別用包含、重疊和被包含的條件查詢，看每一種的計畫。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。示範資料表和索引都在交易裡建立，看完之後 ROLLBACK。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「提示是 island_light=>，最後是大於號。」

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

淑芬說：「五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「開始交易了，提示變成 island_light=*>。」

```
CREATE TABLE promo_period (period_id integer, supplier text, item text, qty_span int4range);
```

```
CREATE TABLE
```

阿哲說：「建立示範資料表 promo_period，有流水號 period_id、供應商 supplier、品項 item，還有數量範圍 qty_span。qty_span 的型別是 int4range，一筆就可以放一段數量，例如某個品項的促銷數量區間。」

```
INSERT INTO promo_period SELECT g, CASE WHEN g % 5 = 2 THEN '港口杯行' WHEN g % 5 IN (0, 3) THEN '山嵐茶行' ELSE '青山紙品' END,
  CASE g % 7 WHEN 0 THEN '咖啡豆' WHEN 1 THEN '攪拌棒' WHEN 2 THEN '糖包' WHEN 3 THEN '紙杯' WHEN 4 THEN '茶包' WHEN 5 THEN '濾紙' ELSE '奶精' END,
  int4range(1 + (g * 37) % 400, 1 + (g * 37) % 400 + 5 + g % 20) FROM generate_series(1, 5000) g;
```

```
INSERT 0 5000
```

阿哲說：「寫入 5000 筆。這一句分成三行輸入，後面兩行前面的提示是 island_light-*>，表示這一句還沒結束。範圍的下界是 1 加上 g 乘以 37 再除以 400 的餘數，長度是 5 加上 g 除以 20 的餘數，所以上界是下界加上這個長度。右括號是圓括號，表示不包含上界。」

```
SELECT count(*) AS rows, min(lower(qty_span)) AS min_lower, max(upper(qty_span)) AS max_upper FROM promo_period;
```

```
 rows | min_lower | max_upper 
------+-----------+-----------
 5000 |         1 |       418
(1 row)
```

老周說：「5000 筆，最小的下界是 1，最大的上界是 418。」

```
SELECT period_id, supplier, item, qty_span FROM promo_period ORDER BY period_id LIMIT 5;
```

```
 period_id | supplier |  item  | qty_span  
-----------+----------+--------+-----------
         1 | 青山紙品 | 攪拌棒 | [38,44)
         2 | 港口杯行 | 糖包   | [75,82)
         3 | 山嵐茶行 | 紙杯   | [112,120)
         4 | 青山紙品 | 茶包   | [149,158)
         5 | 山嵐茶行 | 濾紙   | [186,196)
(5 rows)
```

淑芬說：「前 5 筆的範圍是 [38,44)、[75,82)、[112,120)、[149,158)、[186,196)，長度從 6 到 10 不等。」

```
ANALYZE promo_period;
```

```
ANALYZE
```

阿哲說：「先對 promo_period 執行 ANALYZE，更新統計資訊。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span @> 200;
```

```
                           QUERY PLAN                            
-----------------------------------------------------------------
 Seq Scan on promo_period  (cost=0.00..106.50 rows=175 width=38)
   Filter: (qty_span @> 200)
(2 rows)
```

老周說：「還沒有建索引，計畫是 Seq Scan on promo_period，用 Filter 逐筆檢查 qty_span @> 200，估計 rows=175。」

```
CREATE INDEX promo_period_qty_span_btree ON promo_period (qty_span);
```

```
CREATE INDEX
```

阿哲說：「先在 qty_span 上建立一個沒有寫 USING 的索引，也就是預設的 B-tree。」

```
ANALYZE promo_period;
```

```
ANALYZE
```

阿哲說：「再建好索引之後，重新執行 ANALYZE。」

```
\d promo_period
```

```
              Table "public.promo_period"
  Column   |   Type    | Collation | Nullable | Default 
-----------+-----------+-----------+----------+---------
 period_id | integer   |           |          | 
 supplier  | text      |           |          | 
 item      | text      |           |          | 
 qty_span  | int4range |           |          | 
Indexes:
    "promo_period_qty_span_btree" btree (qty_span)
```

淑芬說：「\d promo_period 底下的 Indexes 寫著 promo_period_qty_span_btree 是 btree (qty_span)。範圍欄位也可以建立 B-tree 索引。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span = '[10,20)';
```

```
                                           QUERY PLAN                                            
-------------------------------------------------------------------------------------------------
 Index Scan using promo_period_qty_span_btree on promo_period  (cost=0.28..8.30 rows=1 width=38)
   Index Cond: (qty_span = '[10,20)'::int4range)
(2 rows)
```

老周說：「查 qty_span 等於 [10,20) 的資料，計畫是 Index Scan using promo_period_qty_span_btree on promo_period。範圍的相等比對，B-tree 用得上。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span @> 200;
```

```
                           QUERY PLAN                            
-----------------------------------------------------------------
 Seq Scan on promo_period  (cost=0.00..106.50 rows=175 width=38)
   Filter: (qty_span @> 200)
(2 rows)
```

淑芬說：「可是查包含 200 的範圍，計畫還是 Seq Scan on promo_period，和沒有索引時一樣。」

阿哲說：「B-tree 把範圍當成一個整體來排序，適合相等或大小比較。@> 問的是範圍裡有沒有包含某個值，這種條件 B-tree 沒有辦法用來找索引。」

```
DROP INDEX promo_period_qty_span_btree;
```

```
DROP INDEX
```

阿哲說：「把這個 B-tree 索引刪掉，改建立 GiST 索引。」

```
CREATE INDEX promo_period_qty_span_gist ON promo_period USING gist (qty_span);
```

```
CREATE INDEX
```

阿哲說：「建立索引 promo_period_qty_span_gist，寫上 USING gist，括號裡是 qty_span。」

```
ANALYZE promo_period;
```

```
ANALYZE
```

阿哲說：「再執行一次 ANALYZE。」

```
\di
```

```
                          List of indexes
 Schema |            Name            | Type  | Owner |    Table     
--------+----------------------------+-------+-------+--------------
 public | promo_period_qty_span_gist | index | box   | promo_period
 public | purchase_qty_idx           | index | box   | purchase
 public | purchase_supplier_idx      | index | box   | purchase
 public | vendor_pkey                | index | box   | vendor
(4 rows)
```

淑芬說：「四個索引。除了原本的三個，多了 promo_period 的 promo_period_qty_span_gist。」

```
\di+
```

```
                                                     List of indexes
 Schema |            Name            | Type  | Owner |    Table     | Persistence | Access method |  Size  | Description 
--------+----------------------------+-------+-------+--------------+-------------+---------------+--------+-------------
 public | promo_period_qty_span_gist | index | box   | promo_period | permanent   | gist          | 200 kB | 
 public | purchase_qty_idx           | index | box   | purchase     | permanent   | btree         | 16 kB  | 
 public | purchase_supplier_idx      | index | box   | purchase     | permanent   | btree         | 16 kB  | 
 public | vendor_pkey                | index | box   | vendor       | permanent   | btree         | 16 kB  | 
(4 rows)
```

老周說：「\di+ 多列出 Access method 和 Size。promo_period_qty_span_gist 的 Access method 是 gist，大小 200 kB。原本三個索引的 Access method 是 btree。」

```
\d promo_period
```

```
              Table "public.promo_period"
  Column   |   Type    | Collation | Nullable | Default 
-----------+-----------+-----------+----------+---------
 period_id | integer   |           |          | 
 supplier  | text      |           |          | 
 item      | text      |           |          | 
 qty_span  | int4range |           |          | 
Indexes:
    "promo_period_qty_span_gist" gist (qty_span)
```

阿哲說：「\d promo_period 底下的 Indexes 寫著 promo_period_qty_span_gist 是 gist (qty_span)。」

```
SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span @> 200 ORDER BY period_id LIMIT 5;
```

```
 period_id | supplier |  item  | qty_span  
-----------+----------+--------+-----------
        16 | 青山紙品 | 糖包   | [193,214)
        27 | 港口杯行 | 奶精   | [200,212)
        59 | 青山紙品 | 紙杯   | [184,208)
        70 | 山嵐茶行 | 咖啡豆 | [191,206)
        81 | 青山紙品 | 茶包   | [198,204)
(5 rows)
```

淑芬說：「先查包含 200 的範圍。前 5 筆是 [193,214)、[200,212)、[184,208)、[191,206)、[198,204)，每一段都包含 200。」

```
SELECT count(*) FROM promo_period WHERE qty_span @> 200;
```

```
 count 
-------
   176
(1 row)
```

老周說：「包含 200 的範圍一共 176 筆。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span @> 200;
```

```
                                        QUERY PLAN                                         
-------------------------------------------------------------------------------------------
 Bitmap Heap Scan on promo_period  (cost=5.50..51.69 rows=175 width=38)
   Recheck Cond: (qty_span @> 200)
   ->  Bitmap Index Scan on promo_period_qty_span_gist  (cost=0.00..5.46 rows=175 width=0)
         Index Cond: (qty_span @> 200)
(4 rows)
```

淑芬說：「預設的計畫是 Bitmap Heap Scan on promo_period，底下是 Bitmap Index Scan on promo_period_qty_span_gist，Index Cond 是 qty_span @> 200。」

阿哲說：「這一次沒有調整任何設定，這是預設的計畫。剛才 B-tree 做不到的包含查詢，GiST 索引可以用上。估計的 rows=175，和實際的 176 筆很接近。」

```
SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span && '[100,110)' ORDER BY period_id LIMIT 5;
```

```
 period_id | supplier |  item  | qty_span  
-----------+----------+--------+-----------
        35 | 山嵐茶行 | 咖啡豆 | [96,116)
        46 | 青山紙品 | 茶包   | [103,114)
        78 | 山嵐茶行 | 攪拌棒 | [87,110)
        89 | 青山紙品 | 濾紙   | [94,108)
       100 | 山嵐茶行 | 糖包   | [101,106)
(5 rows)
```

淑芬說：「再查和 [100,110) 重疊的範圍。前 5 筆是 [96,116)、[103,114)、[87,110)、[94,108)、[101,106)。」

老周說：「[87,110) 的上界是 110，右括號不包含 110，不過它和 [100,110) 在 100 到 109 之間有共同的數量，所以還是重疊。」

```
SELECT count(*) FROM promo_period WHERE qty_span && '[100,110)';
```

```
 count 
-------
   286
(1 row)
```

老周說：「和 [100,110) 重疊的範圍一共 286 筆。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span && '[100,110)';
```

```
                                         QUERY PLAN                                         
--------------------------------------------------------------------------------------------
 Bitmap Heap Scan on promo_period  (cost=10.47..58.22 rows=300 width=38)
   Recheck Cond: (qty_span && '[100,110)'::int4range)
   ->  Bitmap Index Scan on promo_period_qty_span_gist  (cost=0.00..10.40 rows=300 width=0)
         Index Cond: (qty_span && '[100,110)'::int4range)
(4 rows)
```

淑芬說：「計畫也是 Bitmap Heap Scan on promo_period，底下是 Bitmap Index Scan on promo_period_qty_span_gist，Index Cond 是 qty_span && '[100,110)'::int4range。這也是預設的計畫。」

```
SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span <@ '[50,60)' ORDER BY period_id LIMIT 5;
```

```
 period_id | supplier | item | qty_span 
-----------+----------+------+----------
        23 | 山嵐茶行 | 糖包 | [52,60)
       423 | 山嵐茶行 | 紙杯 | [52,60)
       823 | 山嵐茶行 | 茶包 | [52,60)
      1223 | 山嵐茶行 | 濾紙 | [52,60)
      1623 | 山嵐茶行 | 奶精 | [52,60)
(5 rows)
```

淑芬說：「再換一個方向，查整個落在 [50,60) 裡面的範圍。前 5 筆都是 [52,60)。」

```
SELECT count(*) FROM promo_period WHERE qty_span <@ '[50,60)';
```

```
 count 
-------
    13
(1 row)
```

老周說：「整個落在 [50,60) 裡面的範圍一共 13 筆。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span <@ '[50,60)';
```

```
                                       QUERY PLAN                                        
-----------------------------------------------------------------------------------------
 Bitmap Heap Scan on promo_period  (cost=4.22..28.12 rows=9 width=38)
   Recheck Cond: (qty_span <@ '[50,60)'::int4range)
   ->  Bitmap Index Scan on promo_period_qty_span_gist  (cost=0.00..4.21 rows=9 width=0)
         Index Cond: (qty_span <@ '[50,60)'::int4range)
(4 rows)
```

阿哲說：「計畫同樣是 Bitmap Heap Scan on promo_period，底下是 Bitmap Index Scan on promo_period_qty_span_gist，Index Cond 是 qty_span <@ '[50,60)'::int4range。包含、重疊、被包含，這三種範圍條件都可以用這個 GiST 索引。」

```
EXPLAIN (ANALYZE, BUFFERS) SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span @> 200;
```

```
                                                                QUERY PLAN                                                                
------------------------------------------------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on promo_period  (cost=5.50..51.69 rows=175 width=38) (actual time=0.085..0.162 rows=176.00 loops=1)
   Recheck Cond: (qty_span @> 200)
   Heap Blocks: exact=44
   Buffers: shared hit=47
   ->  Bitmap Index Scan on promo_period_qty_span_gist  (cost=0.00..5.46 rows=175 width=0) (actual time=0.066..0.066 rows=176.00 loops=1)
         Index Cond: (qty_span @> 200)
         Index Searches: 1
         Buffers: shared hit=3
 Planning Time: 0.115 ms
 Execution Time: 0.204 ms
(10 rows)
```

淑芬說：「用 EXPLAIN ANALYZE 實際執行包含 200 的查詢，Bitmap Index Scan 實際找到 176 筆，Index Searches 是 1，Buffers 是 shared hit=3。上面的 Bitmap Heap Scan 讀了 44 個 Heap Blocks，實際也是 176 筆。」

```
SELECT count(*) FROM promo_period WHERE qty_span && '[100,300)';
```

```
 count 
-------
  2662
(1 row)
```

老周說：「如果把重疊的範圍放寬到 [100,300)，符合的有 2662 筆，超過 5000 筆的一半。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span && '[100,300)';
```

```
                            QUERY PLAN                            
------------------------------------------------------------------
 Seq Scan on promo_period  (cost=0.00..106.50 rows=2675 width=38)
   Filter: (qty_span && '[100,300)'::int4range)
(2 rows)
```

淑芬說：「這一次預設的計畫是 Seq Scan on promo_period，用 Filter 檢查 qty_span && '[100,300)'::int4range，沒有用到 GiST 索引。」

阿哲說：「符合的資料太多時，先查索引再回到資料表，反而比直接逐筆掃描貴，所以規劃器選了循序掃描。有索引不代表每一次都會用索引。」

```
SET enable_seqscan = off;
```

```
SET
```

阿哲說：「把 enable_seqscan 設成 off，看看這個 GiST 索引能不能用在這個查詢上。這只是為了確認，不是平常的設定。」

```
EXPLAIN SELECT period_id, supplier, item, qty_span FROM promo_period WHERE qty_span && '[100,300)';
```

```
                                         QUERY PLAN                                          
---------------------------------------------------------------------------------------------
 Bitmap Heap Scan on promo_period  (cost=76.88..154.32 rows=2675 width=38)
   Recheck Cond: (qty_span && '[100,300)'::int4range)
   ->  Bitmap Index Scan on promo_period_qty_span_gist  (cost=0.00..76.21 rows=2675 width=0)
         Index Cond: (qty_span && '[100,300)'::int4range)
(4 rows)
```

老周說：「計畫變成 Bitmap Heap Scan on promo_period，底下是 Bitmap Index Scan on promo_period_qty_span_gist。索引可以用，只是成本比較高，cost 到 154.32，比剛才循序掃描的 106.50 高。」

阿哲說：「這個計畫是關掉循序掃描之後才出現的，不是預設的計畫。」

```
RESET enable_seqscan;
```

```
RESET
```

阿哲說：「用 RESET 把 enable_seqscan 設回原本的值。」

```
SHOW enable_seqscan;
```

```
 enable_seqscan 
----------------
 on
(1 row)
```

淑芬說：「enable_seqscan 是 on，已經回到預設。」

```
SAVEPOINT before_text_gist;
```

```
SAVEPOINT
```

阿哲說：「先設一個儲存點，再試著用 USING gist 在 text 欄位 supplier 上建立索引。」

```
CREATE INDEX promo_period_supplier_gist ON promo_period USING gist (supplier);
```

```
ERROR:  data type text has no default operator class for access method "gist"
HINT:  You must specify an operator class for the index or define a default operator class for the data type.
```

淑芬說：「出現錯誤，說 data type text has no default operator class for access method gist，下面的 HINT 說要指定運算子類別，或是為這個型別定義預設的運算子類別。」

老周說：「交易進入錯誤狀態，提示變成 island_light=!>。」

```
ROLLBACK TO SAVEPOINT before_text_gist;
```

```
ROLLBACK
```

老周說：「回到儲存點之後，提示又變回 island_light=*>，可以繼續。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「ROLLBACK，promo_period 和索引都退回。」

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

老周說：「只剩 purchase 和 vendor。」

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

淑芬說：「進貨仍是五筆。」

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

老周說：「供應商仍是三家。」

```
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

阿哲說：「purchase 的欄位沒有變，索引仍是 purchase_qty_idx 和 purchase_supplier_idx，外鍵仍指向 vendor。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「沒有實體化檢視。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「沒有序號。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「沒有函式和程序。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

阿哲說：「沒有觸發器。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

老周說：「沒有 domain。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「沒有自己建立的資料型別。」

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

阿哲說：「schema 只有 public。」

```
\dx
```

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「擴充仍只有 plpgsql。」

```
\du
```

```
                             List of roles
 Role name |                         Attributes                         
-----------+------------------------------------------------------------
 box       | 
 bunko     | 
 postgres  | Superuser, Create role, Create DB, Replication, Bypass RLS
 yuan      | 
```

老周說：「角色仍是 box、bunko、postgres 和 yuan。」

阿哲說：「好。今天看到用 GiST 索引支援範圍查詢。範圍欄位上的 B-tree 索引可以用在相等比對，但包含 200 的查詢仍然是 Seq Scan。改成 USING gist 之後，\di+ 顯示 Access method 是 gist，\d promo_period 顯示 gist (qty_span)。包含 @>、重疊 &&、被包含 <@ 的查詢，預設計畫都用了 Bitmap Index Scan on promo_period_qty_span_gist。重疊範圍放寬到 [100,300) 時，符合 2662 筆，預設計畫改成 Seq Scan；關掉循序掃描後才看到索引可以用，之後已經設回 on。在 text 欄位上建立 GiST 索引會出錯，回到儲存點就能繼續。」

下面是實際在終端機跑過的畫面。

![第八十八篇終端機畫面：用 GiST 索引支援範圍查詢](/images/posts/pg-72-gist-range/terminal.png)
