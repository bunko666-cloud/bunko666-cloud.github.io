---
title: "綜合演練二十五：門市查詢變慢的索引檢查"
date: 2026-12-29T10:56:20+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "索引", "EXPLAIN ANALYZE", "資料庫維護"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "建立十五萬筆門市示範訂單，用 EXPLAIN ANALYZE 比較運算式索引和 INCLUDE 覆蓋索引建立前後的查詢，再檢查索引使用次數與空間，移除重複索引，最後刪除示範資料。"
---

上一篇：[綜合演練二十四：供應商 JSON 商品目錄整理](/posts/pg-194-integrated-supplier-json-catalog/)

# 綜合演練二十五：門市查詢變慢的索引檢查

淑芬說：「客服說輸入會員代碼查訂單有點慢，門市的每日營業報表也要改善，我們來檢查訂單表上的索引。」

阿哲說：「我們先看實際的執行計畫，再針對這兩種查詢增加索引，最後檢查有沒有重複的索引。這次不更改規劃器的設定，讓 PostgreSQL 自己選擇執行方式。」

老周說：「這次使用獨立的示範結構描述並提交資料，演練結束時刪除它。」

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

## 第一階段：建立門市訂單與既有索引

相關文章：[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用 ANALYZE 更新統計資料](/posts/pg-77-analyze/)、[替常查的欄位加上索引](/posts/pg-15-index/)、[用 VACUUM 清掉已刪除的資料列](/posts/pg-87-vacuum/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
BEGIN;
```

阿哲說：「開始建立這次專用的示範資料表。這次需要在交易之外執行 VACUUM，所以會先提交，最後再刪除整個示範結構描述。」

```
BEGIN
```

```
CREATE SCHEMA qx;
```

```
CREATE SCHEMA
```

老周說：「建立這次專用的 qx 結構描述。」

```
CREATE TABLE qx.orders (
 id integer PRIMARY KEY,
 store text NOT NULL,
 sale_day date NOT NULL,
 member_code text NOT NULL,
 amount integer NOT NULL,
 note text NOT NULL
);
```

淑芬說：「每列是一筆門市訂單，金額單位是元。會員代碼由系統以大寫保存。」

```
CREATE TABLE
```

```
INSERT INTO qx.orders
SELECT n,
 (ARRAY['台北','台中','高雄','台南','新竹'])
   [1+n%5],
 DATE '2026-09-01' + ((n-1)/15000),
 'TEA' || lpad((n%20000)::text,5,'0'),
 80+(n%12)*20,
 '門市現場購買'
FROM generate_series(1,150000) AS n;
```

阿哲說：「產生五家門市從 9 月 1 日到 9 月 10 日的示範訂單，每天 15000 筆。」

```
INSERT 0 150000
```

老周說：「產生了 150000 筆訂單。」

```
CREATE INDEX orders_member_idx
 ON qx.orders(member_code);
```

淑芬說：「建立原本用完整會員代碼查詢的索引。」

```
CREATE INDEX
```

```
CREATE INDEX orders_member_dup_idx
 ON qx.orders(member_code);
```

阿哲說：「再建一個定義相同的索引，模擬日後重複建立索引的情況。」

```
CREATE INDEX
```

```
CREATE INDEX orders_day_idx
 ON qx.orders(sale_day);
```

老周說：「建立按日期查詢的索引，營運人員查某一天全部門市的訂單時會用到。」

```
CREATE INDEX
```

```
COMMIT;
```

淑芬說：「提交示範資料，讓接下來的 VACUUM 可以執行。」

```
COMMIT
```

```
VACUUM (ANALYZE) qx.orders;
```

阿哲說：「在交易之外執行 VACUUM 和 ANALYZE，更新可見性資訊與統計資料，讓後面的執行計畫有目前的資料可依據。」

```
VACUUM
```

## 第二階段：改善不分大小寫的會員查詢

相關文章：[用 EXPLAIN ANALYZE 看查詢實際執行的時間](/posts/pg-94-explain-analyze/)、[用 EXPLAIN 看查詢怎麼執行](/posts/pg-40-explain/)、[用運算式索引替算出來的值建索引](/posts/pg-53-expression-index/)

```
SELECT id,store,member_code,amount
FROM qx.orders
WHERE lower(member_code)=lower('tea01234')
ORDER BY id
LIMIT 3;
```

老周說：「客服輸入會員代碼時可能打成小寫，所以查詢會把代碼轉成小寫再比對。先看這位會員的前三筆訂單。」

```
  id   | store | member_code | amount 
-------+-------+-------------+--------
  1234 | 新竹  | TEA01234    |    280
 21234 | 新竹  | TEA01234    |    200
 41234 | 新竹  | TEA01234    |    120
(3 rows)
```

淑芬說：「輸入小寫的 tea01234，也能找到會員 TEA01234 的訂單。」

```
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY ON)
SELECT id,store,amount
FROM qx.orders
WHERE lower(member_code)=lower('tea01234');
```

阿哲說：「查看目前的執行計畫。這裡隱藏估計成本和各步驟的個別時間，保留總執行時間。」

```
                    QUERY PLAN                     
---------------------------------------------------
 Seq Scan on orders (actual rows=8.00 loops=1)
   Filter: (lower(member_code) = 'tea01234'::text)
   Rows Removed by Filter: 149992
   Buffers: shared hit=1547
 Planning Time: 0.110 ms
 Execution Time: 31.398 ms
(6 rows)
```

老周說：「原本的會員索引存的是 member_code，沒有幫助到 lower(member_code) 的查詢。這次掃描整張表，排除了 149992 列，只找到 8 列，執行時間是 31.398 毫秒。」

```
CREATE INDEX orders_member_lower_idx
 ON qx.orders(lower(member_code));
```

淑芬說：「替 lower(member_code) 建立運算式索引，讓索引和查詢使用相同的運算式。」

```
CREATE INDEX
```

```
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY ON)
SELECT id,store,amount
FROM qx.orders
WHERE lower(member_code)=lower('tea01234');
```

阿哲說：「用同一句查詢再看一次執行計畫。」

```
                                  QUERY PLAN                                   
-------------------------------------------------------------------------------
 Bitmap Heap Scan on orders (actual rows=8.00 loops=1)
   Recheck Cond: (lower(member_code) = 'tea01234'::text)
   Heap Blocks: exact=8
   Buffers: shared hit=8 read=3
   ->  Bitmap Index Scan on orders_member_lower_idx (actual rows=8.00 loops=1)
         Index Cond: (lower(member_code) = 'tea01234'::text)
         Index Searches: 1
         Buffers: shared read=3
 Planning:
   Buffers: shared hit=17 read=1
 Planning Time: 0.343 ms
 Execution Time: 0.098 ms
(12 rows)
```

老周說：「改用 orders_member_lower_idx，仍找到 8 列。執行時間降到 0.098 毫秒，資料頁的存取次數也從 1547 次降到 11 次。」

## 第三階段：改善門市每日營業報表

相關文章：[用 EXPLAIN ANALYZE 看查詢實際執行的時間](/posts/pg-94-explain-analyze/)、[用多欄索引配合多個條件](/posts/pg-71-multicolumn-index/)、[用 INCLUDE 把查詢要用的欄位放進索引](/posts/pg-54-covering-index/)

```
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY ON)
SELECT sum(amount) AS total,count(*) AS orders
FROM qx.orders
WHERE store='台中'
 AND sale_day=DATE '2026-09-05';
```

淑芬說：「接著看台中店 9 月 5 日的營業報表，這句查詢只需要日期、門市和金額。」

```
                                  QUERY PLAN                                   
-------------------------------------------------------------------------------
 Aggregate (actual rows=1.00 loops=1)
   Buffers: shared hit=156 read=15
   ->  Index Scan using orders_day_idx on orders (actual rows=3000.00 loops=1)
         Index Cond: (sale_day = '2026-09-05'::date)
         Filter: (store = '台中'::text)
         Rows Removed by Filter: 12000
         Index Searches: 1
         Buffers: shared hit=156 read=15
 Planning:
   Buffers: shared hit=12
 Planning Time: 0.211 ms
 Execution Time: 2.586 ms
(12 rows)
```

阿哲說：「這次使用日期索引，讀到當天 15000 筆訂單，再排除其他門市的 12000 筆，留下台中店的 3000 筆，執行時間是 2.586 毫秒。」

```
CREATE INDEX cover_idx
 ON qx.orders(store,sale_day)
 INCLUDE (amount);
```

老周說：「建立以門市和日期為搜尋鍵的索引，並用 INCLUDE 把金額放在索引中。」

```
CREATE INDEX
```

```
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY ON)
SELECT sum(amount) AS total,count(*) AS orders
FROM qx.orders
WHERE store='台中'
 AND sale_day=DATE '2026-09-05';
```

淑芬說：「再執行同一句日報查詢。」

```
                                    QUERY PLAN                                    
----------------------------------------------------------------------------------
 Aggregate (actual rows=1.00 loops=1)
   Buffers: shared hit=1 read=15
   ->  Index Only Scan using cover_idx on orders (actual rows=3000.00 loops=1)
         Index Cond: ((store = '台中'::text) AND (sale_day = '2026-09-05'::date))
         Heap Fetches: 0
         Index Searches: 1
         Buffers: shared hit=1 read=15
 Planning:
   Buffers: shared hit=21 read=1
 Planning Time: 0.264 ms
 Execution Time: 0.438 ms
(11 rows)
```

阿哲說：「改成只掃描 cover_idx，沒有再到資料表讀取資料列，Heap Fetches 是 0。同樣取得 3000 筆，執行時間是 0.438 毫秒。這是各執行一次的結果，實際時間也會受到快取影響。」

```
SELECT sum(amount) AS total,count(*) AS orders
FROM qx.orders
WHERE store='台中'
 AND sale_day=DATE '2026-09-05';
```

老周說：「取得台中店 9 月 5 日的報表結果。」

```
 total  | orders 
--------+--------
 570000 |   3000
(1 row)
```

淑芬說：「台中店 9 月 5 日有 3000 筆訂單，總金額是 570000 元。」

下面是實際在終端機跑過的畫面，第一部分是建立訂單，以及增加運算式索引和覆蓋索引前後的查詢。

![第二百一十一篇終端機畫面：綜合演練二十五：門市查詢變慢的索引檢查（第一至第三階段）](/images/posts/pg-195-integrated-store-query-index-check/terminal-1.png)

## 第四階段：檢查索引使用次數與空間

相關文章：[用 pg_stat_user_indexes 找出沒有用到的索引](/posts/pg-114-index-usage/)、[分開查看資料表、索引和 TOAST 佔用的空間](/posts/pg-131-relation-sizes/)

```
SELECT id,store,amount
FROM qx.orders
WHERE member_code='TEA01234'
ORDER BY id;
```

阿哲說：「再用完整的大寫會員代碼查詢，模擬掃描會員條碼的情況。」

```
   id   | store | amount 
--------+-------+--------
   1234 | 新竹  |    280
  21234 | 新竹  |    200
  41234 | 新竹  |    120
  61234 | 新竹  |    280
  81234 | 新竹  |    200
 101234 | 新竹  |    120
 121234 | 新竹  |    280
 141234 | 新竹  |    200
(8 rows)
```

老周說：「完整代碼查到同一位會員的 8 筆訂單，所以支援完整代碼的索引還要保留。」

```
SELECT pg_stat_force_next_flush();
```

淑芬說：「讓目前連線在下一次有機會時送出累積的統計資料。」

```
 pg_stat_force_next_flush 
--------------------------
 
(1 row)
```

```
SELECT indexrelname,idx_scan,
 pg_relation_size(indexrelid) AS bytes
FROM pg_stat_user_indexes
WHERE schemaname='qx'
ORDER BY indexrelname;
```

阿哲說：「查看各索引被掃描的次數和占用的位元組數。」

```
      indexrelname       | idx_scan |  bytes  
-------------------------+----------+---------
 cover_idx               |        2 | 4759552
 orders_day_idx          |        1 | 1056768
 orders_member_dup_idx   |        1 | 1728512
 orders_member_idx       |        0 | 1728512
 orders_member_lower_idx |        1 | 1728512
 orders_pkey             |        1 | 3391488
(6 rows)
```

老周說：「cover_idx 使用了 2 次，占用 4759552 位元組，是這裡最大的索引。新增索引能改善查詢，但也會占用空間，寫入資料時還要維護索引。只有 orders_member_idx 的 idx_scan 是 0。」

```
SELECT indexname,
 regexp_replace(indexdef,'^.* USING ','')
   AS definition
FROM pg_indexes
WHERE schemaname='qx'
ORDER BY indexname;
```

淑芬說：「查看各索引的定義，確認哪些索引的內容重複。」

```
        indexname        |                definition                
-------------------------+------------------------------------------
 cover_idx               | btree (store, sale_day) INCLUDE (amount)
 orders_day_idx          | btree (sale_day)
 orders_member_dup_idx   | btree (member_code)
 orders_member_idx       | btree (member_code)
 orders_member_lower_idx | btree (lower(member_code))
 orders_pkey             | btree (id)
(6 rows)
```

阿哲說：「orders_member_idx 和 orders_member_dup_idx 都是 member_code 上的一般索引。這次完整代碼查詢使用了後者，另一個雖然沒有被使用，保留其中一個就夠了。」

```
SELECT indexrelname,indisprimary,indisunique
FROM pg_stat_user_indexes AS s
JOIN pg_index AS i
 ON i.indexrelid=s.indexrelid
WHERE s.schemaname='qx' AND s.idx_scan=0
ORDER BY indexrelname;
```

老周說：「刪除前再確認未使用的索引，是不是主鍵或唯一索引。」

```
   indexrelname    | indisprimary | indisunique 
-------------------+--------------+-------------
 orders_member_idx | f            | f
(1 row)
```

淑芬說：「orders_member_idx 不是主鍵，也不是唯一索引。正式環境要觀察一段能代表平常工作的期間，例如包含月底結帳的完整週期，再判斷 idx_scan 為 0 的索引是否可以刪除。」

## 第五階段：移除重複索引並再次查詢

相關文章：[用唯一索引避免重複的值](/posts/pg-73-unique-index/)、[用 pg_stat_user_indexes 找出沒有用到的索引](/posts/pg-114-index-usage/)、[分開查看資料表、索引和 TOAST 佔用的空間](/posts/pg-131-relation-sizes/)、[用 EXPLAIN ANALYZE 看查詢實際執行的時間](/posts/pg-94-explain-analyze/)

```
SELECT pg_indexes_size('qx.orders')
 AS index_bytes_before;
```

阿哲說：「記錄清理前所有索引占用的空間。」

```
 index_bytes_before 
--------------------
           14393344
(1 row)
```

```
DROP INDEX qx.orders_member_idx;
```

老周說：「刪除使用次數為 0 的 orders_member_idx。它和 orders_member_dup_idx 的定義完全相同，刪除後仍保留一份會員代碼索引。」

```
DROP INDEX
```

```
SELECT pg_indexes_size('qx.orders')
 AS index_bytes_after;
```

淑芬說：「查看清理後所有索引占用的空間。」

```
 index_bytes_after 
-------------------
          12664832
(1 row)
```

阿哲說：「全部索引從 14393344 位元組降到 12664832 位元組，減少了 1728512 位元組。」

```
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY ON)
SELECT id,store,amount
FROM qx.orders
WHERE lower(member_code)=lower('tea01234');
```

老周說：「刪除後再執行會員查詢，確認運算式索引仍在使用。」

```
                                  QUERY PLAN                                   
-------------------------------------------------------------------------------
 Bitmap Heap Scan on orders (actual rows=8.00 loops=1)
   Recheck Cond: (lower(member_code) = 'tea01234'::text)
   Heap Blocks: exact=8
   Buffers: shared hit=11
   ->  Bitmap Index Scan on orders_member_lower_idx (actual rows=8.00 loops=1)
         Index Cond: (lower(member_code) = 'tea01234'::text)
         Index Searches: 1
         Buffers: shared hit=3
 Planning:
   Buffers: shared hit=1
 Planning Time: 0.187 ms
 Execution Time: 0.069 ms
(12 rows)
```

淑芬說：「刪除後，不分大小寫的會員查詢仍使用 orders_member_lower_idx，找到 8 列，執行時間是 0.069 毫秒。」

```
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY ON)
SELECT id,store,amount
FROM qx.orders
WHERE member_code='TEA01234';
```

阿哲說：「再執行完整會員代碼的查詢，確認保留下來的索引能繼續處理。」

```
                                 QUERY PLAN                                  
-----------------------------------------------------------------------------
 Bitmap Heap Scan on orders (actual rows=8.00 loops=1)
   Recheck Cond: (member_code = 'TEA01234'::text)
   Heap Blocks: exact=8
   Buffers: shared hit=11
   ->  Bitmap Index Scan on orders_member_dup_idx (actual rows=8.00 loops=1)
         Index Cond: (member_code = 'TEA01234'::text)
         Index Searches: 1
         Buffers: shared hit=3
 Planning Time: 0.119 ms
 Execution Time: 0.104 ms
(10 rows)
```

老周說：「完整會員代碼的查詢使用保留下來的 orders_member_dup_idx，也找到 8 列。」

## 第六階段：移除示範資料並確認原有資料

相關文章：[綜合演練十八：配送訂單分派](/posts/pg-188-integrated-delivery-dispatch/)

```
DROP SCHEMA qx CASCADE;
```

淑芬說：「演練結束，刪除這次提交過的示範結構描述和其中的資料。」

```
NOTICE:  drop cascades to table qx.orders
DROP SCHEMA
```

阿哲說：「qx 和其中的訂單表都已刪除。」

```
SELECT to_regnamespace('qx') IS NULL AS demo_removed;
```

老周說：「確認示範用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，qx 已經移除。」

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

阿哲說：「會員查詢使用的 lower(member_code) 需要對應的運算式索引，日報則用覆蓋索引直接取得需要的欄位。」

老周說：「清理索引時，要一起看使用次數、占用空間、索引定義，以及它是否負責主鍵或唯一性。」

淑芬說：「今天的示範結構描述已經刪除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是檢查索引使用情況、移除重複索引和清理示範資料。

![第二百一十一篇終端機畫面：綜合演練二十五：門市查詢變慢的索引檢查（第四至第六階段）](/images/posts/pg-195-integrated-store-query-index-check/terminal-2.png)
