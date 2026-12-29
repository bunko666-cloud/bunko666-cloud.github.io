---
title: "綜合演練七：倉庫盤點與差異處理"
date: 2026-12-29T09:38:52+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "盤點", "庫存", "LATERAL", "諮詢鎖", "產生欄位"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入各儲位盤點結果，取出最新盤點並與帳面庫存比對，鎖定後調整庫存並記錄異動，建立複盤工作，再產生各倉庫與儲位的盤點報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練六：茶葉會員每月補貨安排](/posts/pg-176-integrated-member-restock/)

# 綜合演練七：倉庫盤點與差異處理

淑芬說：「北倉和南倉剛交來盤點結果，有些儲位盤了兩次，有些還沒盤。我們來整理差異，決定哪些可以直接調整庫存。」

阿哲說：「這次每個儲位放一種商品，以最新一次盤點為準。差異太大或還沒盤點的儲位，先安排複盤。」

老周說：「這裡示範用的成本是每單位成本。整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：準備帳面庫存並匯入盤點結果

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA count_demo;
```

老周說：「建立獨立的 count_demo 結構描述，進行北倉和南倉的盤點。」

```
CREATE SCHEMA
```

```
CREATE TABLE count_demo.stock (
 wh text NOT NULL,
 bin text NOT NULL,
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty >= 0),
 cost integer NOT NULL CHECK (cost >= 0),
 PRIMARY KEY (wh,bin,product)
);
```

淑芬說：「建立帳面庫存表，以倉庫、儲位和商品作為主鍵。」

```
CREATE TABLE
```

```
INSERT INTO count_demo.stock VALUES
 ('北倉','A01','茶包',20,30),
 ('北倉','A02','綠茶',10,50),
 ('南倉','B01','茶包',15,30),
 ('南倉','B02','紅茶',8,40),
 ('南倉','B03','咖啡豆',5,100);
```

阿哲說：「放入五個儲位的帳面庫存和每單位成本。」

```
INSERT 0 5
```

老周說：「回覆 INSERT 0 5。」

```
CREATE TABLE count_demo.counts (
 id integer PRIMARY KEY,
 wh text NOT NULL,
 bin text NOT NULL,
 product text NOT NULL,
 counted integer NOT NULL CHECK (counted >= 0),
 cost integer NOT NULL CHECK (cost >= 0)
);
```

淑芬說：「建立盤點紀錄表，保留每次盤點，包括之後的複盤。」

```
CREATE TABLE
```

```
\copy count_demo.counts FROM '匯入/倉庫盤點.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入這次盤點的 CSV 檔。」

```
COPY 6
```

老周說：「回覆 COPY 6，共匯入六次盤點紀錄。」

## 第二階段：取得鎖並比對最新盤點結果

相關文章：[用諮詢鎖協調同時進行的工作](/posts/pg-81-advisory-lock/)、[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[綜合演練四：月底供應商帳單對帳](/posts/pg-174-integrated-supplier-reconciliation/)

```
SELECT pg_try_advisory_xact_lock(7001) AS acquired;
```

淑芬說：「開始比對前，先取得這次盤點的交易諮詢鎖。其他盤點作業也要先取得同一把鎖，就不會同時調整同一批庫存。」

```
 acquired 
----------
 t
(1 row)
```

阿哲說：「結果是 t，這次交易取得了諮詢鎖。這個鎖會在交易結束時自動釋放。」

```
SELECT wh,bin,product,qty
FROM count_demo.stock
ORDER BY wh,bin,product
FOR UPDATE;
```

老周說：「再鎖定現有的庫存列。」

```
  wh  | bin | product | qty 
------+-----+---------+-----
 北倉 | A01 | 茶包    |  20
 北倉 | A02 | 綠茶    |  10
 南倉 | B01 | 茶包    |  15
 南倉 | B02 | 紅茶    |   8
 南倉 | B03 | 咖啡豆  |   5
(5 rows)
```

淑芬說：「五個既有儲位都已鎖定。盤點期間若要新增其他儲位，則要靠前面的共同諮詢鎖來協調。」

```
CREATE TABLE count_demo.snapshot AS
WITH locations AS (
 SELECT DISTINCT wh,bin,product
 FROM count_demo.counts
), latest AS (
 SELECT l.wh,l.bin,l.product,c.counted,c.cost
 FROM locations AS l
 JOIN LATERAL (
   SELECT counted,cost
   FROM count_demo.counts AS c
   WHERE c.wh=l.wh AND c.bin=l.bin AND c.product=l.product
   ORDER BY c.id DESC
   LIMIT 1
 ) AS c ON true
)
SELECT coalesce(s.wh,l.wh) AS wh,
 coalesce(s.bin,l.bin) AS bin,
 coalesce(s.product,l.product) AS product,
 s.qty AS book,
 l.counted,
 coalesce(s.cost,l.cost) AS cost
FROM count_demo.stock AS s
FULL OUTER JOIN latest AS l
 ON s.wh=l.wh AND s.bin=l.bin AND s.product=l.product;
```

阿哲說：「用 LATERAL 取出每個儲位最新一次盤點，再和帳面庫存做 FULL OUTER JOIN，保存調整前的比對結果。」

```
SELECT 6
```

老周說：「保存了六個儲位的比對結果，包括原本帳上沒有的北倉 A03。」

```
SELECT wh,bin,product,book,counted,
 CASE
  WHEN counted IS NULL THEN '未盤點'
  WHEN book IS NULL THEN '新發現'
  WHEN book=counted THEN '相符'
  ELSE '有差異'
 END AS status
FROM count_demo.snapshot
ORDER BY wh,bin;
```

淑芬說：「查看比對結果。」

```
  wh  | bin | product | book | counted | status 
------+-----+---------+------+---------+--------
 北倉 | A01 | 茶包    |   20 |      18 | 有差異
 北倉 | A02 | 綠茶    |   10 |      10 | 相符
 北倉 | A03 | 紅茶    |      |       3 | 新發現
 南倉 | B01 | 茶包    |   15 |      16 | 有差異
 南倉 | B02 | 紅茶    |    8 |         | 未盤點
 南倉 | B03 | 咖啡豆  |    5 |      30 | 有差異
(6 rows)
```

阿哲說：「北倉 A01 採用第二次盤點的 18 包，比帳面少 2 包。北倉 A03 新發現 3 包紅茶，南倉 B02 沒有盤點，南倉 B03 則多出 25 個咖啡豆。」

## 第三階段：調整庫存並記錄異動

相關文章：[用產生欄位依其他欄位算出一欄](/posts/pg-47-generated/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
CREATE TABLE count_demo.movements (
 wh text NOT NULL,
 bin text NOT NULL,
 product text NOT NULL,
 before_qty integer NOT NULL,
 after_qty integer NOT NULL,
 cost integer NOT NULL,
 delta integer GENERATED ALWAYS AS (after_qty-before_qty) STORED,
 impact integer GENERATED ALWAYS AS
   ((after_qty-before_qty)*cost) STORED,
 CHECK (delta <> 0),
 CHECK (abs(delta) <= 20)
);
```

老周說：「建立異動表，自動算出差異數量和差異成本。這次規定單筆差異超過 20 個單位時，不能直接調整，必須先複盤。」

```
CREATE TABLE
```

```
SAVEPOINT before_adjust;
```

淑芬說：「先設定儲存點，試著調整所有已盤點且有差異的既有庫存。」

```
SAVEPOINT
```

```
WITH changed AS (
 UPDATE count_demo.stock AS s
 SET qty=d.counted
 FROM count_demo.snapshot AS d
 WHERE s.wh=d.wh AND s.bin=d.bin AND s.product=d.product
  AND d.counted IS NOT NULL
  AND d.counted <> s.qty
 RETURNING s.wh,s.bin,s.product,
           old.qty AS before_qty,new.qty AS after_qty,s.cost
)
INSERT INTO count_demo.movements
 (wh,bin,product,before_qty,after_qty,cost)
SELECT * FROM changed
RETURNING wh,bin,before_qty,after_qty,delta,impact;
```

阿哲說：「將帳面庫存改成最新盤點數量，並在同一句查詢裡寫入異動紀錄。」

```
ERROR:  new row for relation "movements" violates check constraint "movements_delta_check1"
DETAIL:  Failing row contains (南倉, B03, 咖啡豆, 5, 30, 100, 25, 2500).
```

老周說：「調整失敗了。南倉 B03 從 5 變成 30，差異是 25，超過這次允許直接調整的 20 個單位。」

```
ROLLBACK TO SAVEPOINT before_adjust;
```

淑芬說：「退回儲存點，取消這一整次調整。」

```
ROLLBACK
```

```
WITH changed AS (
 UPDATE count_demo.stock AS s
 SET qty=d.counted
 FROM count_demo.snapshot AS d
 WHERE s.wh=d.wh AND s.bin=d.bin AND s.product=d.product
  AND d.counted IS NOT NULL
  AND d.counted <> s.qty
  AND abs(d.counted-s.qty) <= 20
 RETURNING s.wh,s.bin,s.product,
           old.qty AS before_qty,new.qty AS after_qty,s.cost
)
INSERT INTO count_demo.movements
 (wh,bin,product,before_qty,after_qty,cost)
SELECT * FROM changed
RETURNING wh,bin,before_qty,after_qty,delta,impact;
```

阿哲說：「只調整差異在 20 個單位以內的庫存，南倉 B03 留待複盤。」

```
  wh  | bin | before_qty | after_qty | delta | impact 
------+-----+------------+-----------+-------+--------
 北倉 | A01 |         20 |        18 |    -2 |    -60
 南倉 | B01 |         15 |        16 |     1 |     30
(2 rows)

INSERT 0 2
```

老周說：「完成兩筆調整。北倉 A01 減少 2 包，成本減少 60 元；南倉 B01 增加 1 包，成本增加 30 元。」

```
WITH added AS (
 INSERT INTO count_demo.stock(wh,bin,product,qty,cost)
 SELECT wh,bin,product,counted,cost
 FROM count_demo.snapshot
 WHERE book IS NULL AND counted > 0
 RETURNING wh,bin,product,qty,cost
)
INSERT INTO count_demo.movements
 (wh,bin,product,before_qty,after_qty,cost)
SELECT wh,bin,product,0,qty,cost
FROM added
RETURNING wh,bin,product,before_qty,after_qty,impact;
```

淑芬說：「把新發現的商品登錄到庫存，異動紀錄的調整前數量記為零。」

```
  wh  | bin | product | before_qty | after_qty | impact 
------+-----+---------+------------+-----------+--------
 北倉 | A03 | 紅茶    |          0 |         3 |    120
(1 row)

INSERT 0 1
```

阿哲說：「北倉 A03 登錄了 3 包紅茶，成本增加 120 元。」

## 第四階段：建立複盤工作並避免重複

相關文章：[用部分索引只替符合條件的資料列建索引](/posts/pg-52-partial-index/)、[用 identity 欄位自動編號](/posts/pg-48-identity/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)

```
CREATE TABLE count_demo.recounts (
 id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 wh text NOT NULL,
 bin text NOT NULL,
 product text NOT NULL,
 reason text NOT NULL,
 status text NOT NULL CHECK (status IN ('open','done'))
);
```

老周說：「建立複盤工作表，記錄需要再盤點的儲位。」

```
CREATE TABLE
```

```
CREATE UNIQUE INDEX recounts_one_open
ON count_demo.recounts(wh,bin,product)
WHERE status='open';
```

淑芬說：「建立部分唯一索引，同一個儲位和商品只能有一筆尚未完成的複盤工作。」

```
CREATE INDEX
```

```
INSERT INTO count_demo.recounts(wh,bin,product,reason,status)
SELECT wh,bin,product,
 CASE WHEN counted IS NULL THEN '未盤點' ELSE '差異過大' END,
 'open'
FROM count_demo.snapshot
WHERE counted IS NULL
 OR (book IS NOT NULL AND abs(counted-book)>20)
ORDER BY wh,bin
RETURNING id,wh,bin,reason;
```

阿哲說：「替未盤點和差異過大的儲位建立複盤工作。」

```
 id |  wh  | bin |  reason  
----+------+-----+----------
  1 | 南倉 | B02 | 未盤點
  2 | 南倉 | B03 | 差異過大
(2 rows)

INSERT 0 2
```

老周說：「建立了兩筆複盤工作：南倉 B02 未盤點，南倉 B03 差異過大。這兩個儲位的帳面庫存都沒有改動。」

```
INSERT INTO count_demo.recounts(wh,bin,product,reason,status)
VALUES ('南倉','B02','紅茶','未盤點','open')
ON CONFLICT (wh,bin,product) WHERE status='open'
DO NOTHING;
```

淑芬說：「再試一次替南倉 B02 建立複盤工作。」

```
INSERT 0 0
```

阿哲說：「回覆 INSERT 0 0。南倉 B02 已有尚未完成的複盤工作，所以略過了這次新增。」

## 第五階段：產生倉庫盤點報表

相關文章：[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)、[用 GROUPING SETS 指定要看的小計](/posts/pg-108-grouping-sets/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[找出還沒填的空值](/posts/pg-17-null/)、[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)

```
SELECT
 CASE WHEN GROUPING(wh)=1 THEN '全部倉庫' ELSE wh END AS wh,
 CASE WHEN GROUPING(bin)=1 THEN '小計' ELSE bin END AS bin,
 count(*) AS bins,
 count(*) FILTER (WHERE counted IS NOT NULL) AS checked,
 count(*) FILTER (
   WHERE counted IS NOT NULL
    AND book IS DISTINCT FROM counted
 ) AS different,
 round(100.0 * count(*) FILTER (
   WHERE counted IS NOT NULL
    AND book IS DISTINCT FROM counted
 ) / nullif(count(*) FILTER (WHERE counted IS NOT NULL),0),1)
   AS rate
FROM count_demo.snapshot
GROUP BY ROLLUP(wh,bin)
ORDER BY GROUPING(wh),wh,GROUPING(bin),bin;
```

老周說：「用 ROLLUP 列出各儲位、各倉庫和全部倉庫的盤點結果。差異率以已盤點的儲位數為分母，未盤點的儲位另外保留給複盤。」

```
    wh    | bin  | bins | checked | different | rate  
----------+------+------+---------+-----------+-------
 北倉     | A01  |    1 |       1 |         1 | 100.0
 北倉     | A02  |    1 |       1 |         0 |   0.0
 北倉     | A03  |    1 |       1 |         1 | 100.0
 北倉     | 小計 |    3 |       3 |         2 |  66.7
 南倉     | B01  |    1 |       1 |         1 | 100.0
 南倉     | B02  |    1 |       0 |         0 |      
 南倉     | B03  |    1 |       1 |         1 | 100.0
 南倉     | 小計 |    3 |       2 |         2 | 100.0
 全部倉庫 | 小計 |    6 |       5 |         4 |  80.0
(9 rows)
```

淑芬說：「全部六個儲位中，已盤點五個，其中四個有差異，差異率是 80.0%。南倉 B02 未盤點，差異率留空，避免被當成相符。查詢中的 IS DISTINCT FROM 會把帳面沒有資料、實際卻盤到商品的情況也算成差異。」

```
SELECT w.wh,t.bin,t.product,t.delta,t.impact
FROM (SELECT DISTINCT wh FROM count_demo.stock) AS w
LEFT JOIN LATERAL (
 SELECT bin,product,delta,impact
 FROM count_demo.movements AS m
 WHERE m.wh=w.wh
 ORDER BY abs(m.impact) DESC,m.bin
 LIMIT 1
) AS t ON true
ORDER BY w.wh;
```

阿哲說：「再用 LATERAL 找出每個倉庫已調整項目中，差異成本絕對值最大的一筆。」

```
  wh  | bin | product | delta | impact 
------+-----+---------+-------+--------
 北倉 | A03 | 紅茶    |     3 |    120
 南倉 | B01 | 茶包    |     1 |     30
(2 rows)
```

老周說：「在已調整的項目中，北倉以新發現的 A03 紅茶影響最大，增加 120 元；南倉是 B01 茶包，增加 30 元。尚未處理的 B03 不包括在這兩筆調整裡。」

```
SELECT
 CASE WHEN GROUPING(wh)=1 THEN '全部倉庫' ELSE wh END AS wh,
 sum(impact) AS net_impact,
 count(*) FILTER (WHERE delta<0) AS shortages,
 count(*) FILTER (WHERE delta>0) AS surpluses
FROM count_demo.movements
GROUP BY ROLLUP(wh)
ORDER BY GROUPING(wh),wh;
```

淑芬說：「最後彙總已完成調整的淨差異成本，以及盤虧和盤盈的筆數。」

```
    wh    | net_impact | shortages | surpluses 
----------+------------+-----------+-----------
 北倉     |         60 |         1 |         1
 南倉     |         30 |         0 |         1
 全部倉庫 |         90 |         1 |         2
(3 rows)
```

阿哲說：「已完成的調整共有一筆盤虧、兩筆盤盈，淨成本增加 90 元。等南倉 B02 和 B03 複盤完成，才能得到全倉庫的最終結果。」

## 第六階段：退回交易並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用諮詢鎖協調同時進行的工作](/posts/pg-81-advisory-lock/)

```
ROLLBACK;
```

老周說：「演練結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('count_demo') IS NULL AS demo_removed;
```

阿哲說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，count_demo 和裡面的資料表、索引都已經不在了。」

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

## 演練回顧

淑芬說：「六個儲位中，一個相符，三個已調整，另外兩個等待複盤。完成複盤後，還要再核對這兩個儲位。」

阿哲說：「保存調整前的比對結果很有用，調整完庫存後，仍然能回來看原本的差異。」

老周說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十三篇終端機畫面：綜合演練七：倉庫盤點與差異處理](/images/posts/pg-177-integrated-warehouse-stocktake/terminal.png)
