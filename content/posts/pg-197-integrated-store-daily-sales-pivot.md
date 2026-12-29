---
title: "綜合演練二十七：門市每日銷售的直轉橫統計"
date: 2026-12-29T11:09:16+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "陣列", "直轉橫", "石虎", "hstore"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "將門市每日銷售彙總成每家門市一個陣列，比較一年資料的儲存空間，用石虎計算陣列內的中位數與波動，再轉成 JSON 和 hstore，透過動態暫存表展開成每日欄位。"
---

上一篇：[綜合演練二十六：門市報表的唯讀權限](/posts/pg-196-integrated-store-report-read-access/)

# 綜合演練二十七：門市每日銷售的直轉橫統計

淑芬說：「我想每週看三家門市的每日銷售額，一列一家門市，每天各一欄。銷售明細會持續寫入，我不想每次看報表都重新計算。」

阿哲說：「我們先把各門市每天的銷售額算好，每家門市存成一個陣列。之後的統計和橫向報表都從這份陣列產生，日期由陣列的位置決定。」

老周說：「整條流程是收集明細、補齊日期、彙總並保存陣列、分析陣列，最後轉成 JSON 或 hstore 交給店長看。整個演練結束時會退回交易。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

```
sudo -u postgres psql -d island_light
```

老周說：「這次需要啟用石虎和 hstore，平常連線的身分不能建立擴充，所以用 postgres 進入資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。」

## 第一階段：整理門市銷售明細

相關文章：[把本週進貨放進一張表](/posts/pg-02-create-table/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
BEGIN;
```

阿哲說：「開始交易，這次的示範資料和啟用的擴充最後都會退回。」

```
BEGIN
```

```
CREATE SCHEMA sp;
```

```
CREATE SCHEMA
```

```
CREATE TABLE sp.stores (
 store text PRIMARY KEY
);
```

老周說：「先建立門市清單，三家門市都會出現在報表中。」

```
CREATE TABLE
```

```
INSERT INTO sp.stores VALUES
 ('台北車站店'),('台中公園店'),('高雄港口店');
```

```
INSERT 0 3
```

```
CREATE TABLE sp.sales (
 store text NOT NULL REFERENCES sp.stores(store),
 dt date NOT NULL,
 amount integer NOT NULL CHECK (amount >= 0)
);
```

淑芬說：「銷售明細保存每一筆紀錄，同一家門市同一天可以有多筆。金額單位都是元。」

```
CREATE TABLE
```

```
INSERT INTO sp.sales(store,dt,amount)
SELECT '台北車站店',DATE '2026-12-01'+v.n,v.amount
FROM (VALUES (0,1200),(1,1300),(2,1100),(3,1400),
 (4,1500),(4,7500),(5,1200),(6,1300)) AS v(n,amount);
```

```
INSERT 0 8
```

```
INSERT INTO sp.sales(store,dt,amount)
SELECT '台中公園店',DATE '2026-12-01'+v.n,v.amount
FROM (VALUES (0,800),(2,900),(3,850),
 (4,1000),(5,950),(6,900)) AS v(n,amount);
```

阿哲說：「日期用距離 12 月 1 日的天數來寫入示範資料。」

```
INSERT 0 6
```

```
INSERT INTO sp.sales(store,dt,amount)
SELECT '高雄港口店',DATE '2026-12-01'+v.n,v.amount
FROM (VALUES (0,1500),(1,1600),(2,1400),
 (4,1550),(5,1500),(6,1450)) AS v(n,amount);
```

```
INSERT 0 6
```

老周說：「共寫入 20 筆明細。台北車站店在 12 月 5 日有兩筆，其中一筆 7500 元是團體訂購。」

## 第二階段：補齊日期，每家門市只存一個陣列

相關文章：[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[把多個值放進一個陣列](/posts/pg-35-array/)、[用 to_char 調整數字和日期時間的顯示格式](/posts/pg-134-to-char-formatting/)

```
CREATE TABLE sp.calendar AS
SELECT d::date AS dt,
 'd' || to_char(d,'MMDD') AS col
FROM generate_series(DATE '2026-12-01',
 DATE '2026-12-07',INTERVAL '1 day') AS d;
```

淑芬說：「先建立一份共用的日期表，包含 12 月 1 日到 7 日，每一天只存一次。」

```
SELECT 7
```

```
SELECT store,count(DISTINCT dt) AS days
FROM sp.sales
GROUP BY store
ORDER BY store;
```

```
   store    | days 
------------+------
 台中公園店 |    6
 台北車站店 |    7
 高雄港口店 |    6
(3 rows)
```

阿哲說：「台中公園店和高雄港口店各只有 6 天有銷售紀錄。如果直接聚合成陣列，後面的日期會往前移，各門市同一個位置就不一定是同一天。」

```
CREATE TABLE sp.weekly (
 store text PRIMARY KEY,
 start_dt date NOT NULL,
 daily integer[] NOT NULL
);
```

```
CREATE TABLE
```

```
INSERT INTO sp.weekly(store,start_dt,daily)
WITH per_day AS (
 SELECT store,dt,sum(amount)::integer AS amount
 FROM sp.sales
 GROUP BY store,dt
)
SELECT s.store,DATE '2026-12-01',
 array_agg(coalesce(p.amount,0) ORDER BY c.dt)
FROM sp.stores AS s
CROSS JOIN sp.calendar AS c
LEFT JOIN per_day AS p
 ON p.store=s.store AND p.dt=c.dt
GROUP BY s.store;
```

老周說：「先算每天的銷售額，再用日期表補齊每一天。結果存成每家門市一列，之後分析報表就讀這份結果，不必反覆讀取銷售明細。」

```
INSERT 0 3
```

```
SELECT store,start_dt,daily
FROM sp.weekly
ORDER BY store;
```

```
   store    |  start_dt  |                daily                 
------------+------------+--------------------------------------
 台中公園店 | 2026-12-01 | {800,0,900,850,1000,950,900}
 台北車站店 | 2026-12-01 | {1200,1300,1100,1400,9000,1200,1300}
 高雄港口店 | 2026-12-01 | {1500,1600,1400,0,1550,1500,1450}
(3 rows)
```

淑芬說：「每家門市都有 7 個值，第一個是 12 月 1 日，第七個是 12 月 7 日。這份示範的銷售紀錄是完整的，所以沒有紀錄的日期補 0；台中公園店 12 月 2 日和高雄港口店 12 月 4 日就是這樣。如果缺的是尚未傳來的資料，應該保留 NULL，不能當成 0。」

## 第三階段：比較一年資料的三種儲存方式

相關文章：[分開查看資料表、索引和 TOAST 佔用的空間](/posts/pg-131-relation-sizes/)、[用 TOAST 存放較大的欄位值](/posts/pg-101-toast/)、[把多個值放進一個陣列](/posts/pg-35-array/)

```
CREATE TABLE sp.year_rows AS
SELECT s.store,DATE '2026-01-01'+g AS dt,
 800+s.n*300+mod(g*7919+s.n*104729,5003) AS amount
FROM (VALUES (1,'台北車站店'),(2,'台中公園店'),
 (3,'高雄港口店')) AS s(n,store)
CROSS JOIN generate_series(0,364) AS g;
```

阿哲說：「七天的資料太少，不容易看出差異，另外產生三家門市一整年的示範銷售資料來比較空間。」

```
SELECT 1095
```

```
CREATE TABLE sp.year_json AS
SELECT store,DATE '2026-01-01' AS start_dt,
 jsonb_object_agg('d'||to_char(dt,'MMDD'),amount
   ORDER BY dt) AS daily
FROM sp.year_rows
GROUP BY store;
```

老周說：「把相同的金額存成每家門市一個 JSONB 物件，每個鍵是日期名稱。」

```
SELECT 3
```

```
CREATE TABLE sp.year_array AS
SELECT store,DATE '2026-01-01' AS start_dt,
 array_agg(amount ORDER BY dt) AS daily
FROM sp.year_rows
GROUP BY store;
```

淑芬說：「再存成每家門市一個陣列，只記錄起始日期和依日期排列的金額。」

```
SELECT 3
```

```
SELECT count(*) AS all_values,
 count(*) FILTER (
  WHERE r.amount=a.daily[r.dt-a.start_dt+1]
   AND r.amount=(j.daily->>
    ('d'||to_char(r.dt,'MMDD')))::integer
 ) AS same_values
FROM sp.year_rows AS r
JOIN sp.year_array AS a USING (store)
JOIN sp.year_json AS j USING (store);
```

阿哲說：「比較空間前，先逐日核對三種格式保存的金額是否相同。」

```
 all_values | same_values 
------------+-------------
       1095 |        1095
(1 row)
```

老周說：「三家門市全年共 1095 個金額，all_values 和 same_values 都是 1095，三種格式的每一個值都相同。」

```
SELECT '每天一列' AS format,count(*) AS rows,
 sum(pg_column_size(t)) AS row_bytes,
 pg_table_size('sp.year_rows') AS table_bytes
FROM sp.year_rows AS t
UNION ALL
SELECT '每店一個 JSONB',count(*),
 sum(pg_column_size(t)),pg_table_size('sp.year_json')
FROM sp.year_json AS t
UNION ALL
SELECT '每店一個陣列',count(*),
 sum(pg_column_size(t)),pg_table_size('sp.year_array')
FROM sp.year_array AS t;
```

淑芬說：「測量整列資料的大小，包含門市和日期等其他欄位，再量整張資料表的大小。三張比較用的表都沒有索引。pg_table_size 會把 TOAST 空間算進去。」

```
     format     | rows | row_bytes | table_bytes 
----------------+------+-----------+-------------
 每天一列       | 1095 |     52557 |       73728
 每店一個 JSONB |    3 |      9495 |       40960
 每店一個陣列   |    3 |      4584 |       16384
(3 rows)
```

阿哲說：「整列合計，每天一列是 52557 位元組，JSONB 是 9495 位元組，陣列是 4584 位元組。陣列比較小，是因為日期由起始日期和位置推得，不必每天重複保存；一家門市一整年只有一列，省去大量逐列的紀錄標頭；也不像 JSONB 那樣，每個金額都要再存一次日期鍵。這裡的 JSONB 已經由 PostgreSQL 自動壓縮，仍然比陣列大。整張資料表包含 TOAST，三種格式分別是 73728、40960 和 16384 位元組，資料表以 8 KB 的資料頁配置空間。如果需要經常修改單一天的明細，原本逐筆的資料表仍然適合保留；陣列適合保存算好、供分析使用的結果。」

下面是實際在終端機跑過的畫面，記錄整理銷售明細、保存陣列和比較儲存空間的過程。

![第二百一十三篇終端機畫面：綜合演練二十七：門市每日銷售的直轉橫統計（前半段）](/images/posts/pg-197-integrated-store-daily-sales-pivot/terminal-1.png)

## 第四階段：用石虎直接計算陣列內的統計

相關文章：[用 percentile_cont 和 mode 計算中位數和眾數](/posts/pg-110-percentile/)、[把另一句查詢的結果拿來當條件](/posts/pg-11-subquery/)、[石虎 × PG 19（一）：告別 LATERAL unnest() 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（shihu）？](/posts/shihu01-pg19-zero-unnest-array-stats/)、[石虎 × PG 19（二）：一趟掃描、十項指標——shihu_summary 與基礎統計如何守住 NaN / NULL 邊界](/posts/shihu02-pg19-summary-dispersion-nan-guard/)、[石虎 × PG 19（三）：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布](/posts/shihu03-pg19-median-percentiles-histogram/)

```
SELECT w.store,
 (SELECT percentile_cont(0.5)
    WITHIN GROUP (ORDER BY v)
  FROM unnest(w.daily) AS u(v)) AS median
FROM sp.weekly AS w
ORDER BY w.store;
```

老周說：「陣列已經保存好了，接下來要看每家門市一般一天賣多少。先看中位數：內建的 percentile_cont 是聚合函式，所以子查詢要先用 unnest 把那家門市的陣列展開，再取 0.5 的位置。」

```
   store    | median 
------------+--------
 台中公園店 |    900
 台北車站店 |   1300
 高雄港口店 |   1500
(3 rows)
```

淑芬說：「台中公園店的中位數是 900 元，台北車站店是 1300 元，高雄港口店是 1500 元。我還想知道總額、平均值和每天的波動，每算一項都要把陣列展開嗎。」

```
CREATE EXTENSION shihu VERSION '0.1.0';
```

阿哲說：「可以不必。以陣列為中心保存資料時，我們需要能直接計算陣列內統計的工具，石虎（shihu）就是為此開發的。這次啟用伺服器上已安裝的 0.1.0 版。」

```
CREATE EXTENSION
```

老周說：「石虎已在這個交易中啟用。」

```
SELECT store,shihu_median(daily) AS median,
 shihu_median(daily) =
 (SELECT percentile_cont(0.5)
    WITHIN GROUP (ORDER BY v)
  FROM unnest(w.daily) AS u(v)) AS same
FROM sp.weekly AS w
ORDER BY store;
```

淑芬說：「現在換成石虎的 shihu_median，並保留原本的寫法來核對。」

```
   store    | median | same 
------------+--------+------
 台中公園店 |    900 | t
 台北車站店 |   1300 | t
 高雄港口店 |   1500 | t
(3 rows)
```

阿哲說：「三家門市的 shihu_median 仍是 900、1300 和 1500 元，same 全部是 t。石虎直接接收陣列，偶數個值時也和 percentile_cont 一樣，取中間兩個值的平均。」

```
SELECT store,shihu_sum(daily) AS total,
 round(shihu_mean(daily)::numeric,1) AS mean,
 shihu_median(daily) AS median,
 round(shihu_stddev_samp(daily)::numeric,1)
   AS stddev
FROM sp.weekly AS w
ORDER BY store;
```

老周說：「再一起列出總額、平均值、中位數和樣本標準差。這些計算都只在每家門市自己的陣列內進行。」

```
   store    | total |  mean  | median | stddev 
------------+-------+--------+--------+--------
 台中公園店 |  5400 |  771.4 |    900 |  346.2
 台北車站店 | 16500 | 2357.1 |   1300 | 2930.8
 高雄港口店 |  9000 | 1285.7 |   1500 |  570.6
(3 rows)
```

淑芬說：「台北車站店的平均值是 2357.1 元，比中位數 1300 元高出很多，因為 12 月 5 日有一筆 7500 元的團體訂購，當天合計 9000 元。它的樣本標準差也最大，是 2930.8 元。台中公園店和高雄港口店則受到沒有銷售的那一天影響，平均值低於中位數。」

## 第五階段：轉成 JSON，動態展開成每日欄位

相關文章：[用暫存表先放中間結果](/posts/pg-41-temp-table/)、[把同一組的品名接成一串](/posts/pg-27-string-agg/)、[用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料](/posts/pg-166-json-arrayagg-objectagg/)、[用 jsonb_to_recordset 把 JSON 陣列轉成資料列](/posts/pg-136-jsonb-recordset/)

```
SELECT format(
 'CREATE TEMP TABLE json_report AS SELECT NULL::text AS store, %s',
 string_agg(format('NULL::integer AS %I',col), ','||chr(10) ORDER BY dt)
) AS ddl
FROM sp.calendar;
```

阿哲說：「週報要交給店長，店長習慣一列看一家門市、每一天各一欄。先依日期表產生建立暫存表的 SQL。」

```
                                         ddl                                          
--------------------------------------------------------------------------------------
 CREATE TEMP TABLE json_report AS SELECT NULL::text AS store, NULL::integer AS d1201,+
 NULL::integer AS d1202,                                                             +
 NULL::integer AS d1203,                                                             +
 NULL::integer AS d1204,                                                             +
 NULL::integer AS d1205,                                                             +
 NULL::integer AS d1206,                                                             +
 NULL::integer AS d1207
(1 row)
```

老周說：「產生的 SQL 會建立一張空的暫存表 json_report，欄位是 store，以及 d1201 到 d1207。日期範圍改變時，只要改日期表，欄位就會跟著改變。format 的 %I 會正確處理欄位名稱。」

```
SELECT format(
 'CREATE TEMP TABLE json_report AS SELECT NULL::text AS store, %s',
 string_agg(format('NULL::integer AS %I',col), ','||chr(10) ORDER BY dt)
) AS ddl
FROM sp.calendar
\gexec
```

淑芬說：「確認產生的 SQL 後，用 \gexec 執行它。這張暫存表只用來定義結果的欄位。」

```
SELECT 1
```

阿哲說：「暫存模板建立好了，接下來只使用它定義的欄位。」

```
CREATE VIEW sp.as_json AS
SELECT w.store,
 jsonb_build_object('store',w.store) ||
 (SELECT jsonb_object_agg(
   'd'||to_char(w.start_dt+u.n::integer-1,'MMDD'),
   u.amount)
  FROM unnest(w.daily) WITH ORDINALITY
   AS u(amount,n)) AS doc
FROM sp.weekly AS w;
```

老周說：「建立檢視，把保存的陣列轉成 JSON。WITH ORDINALITY 給出每個值的位置，起始日期加上位置就能還原日期。檢視只保存查詢的定義，資料仍以陣列為準。」

```
CREATE VIEW
```

```
SELECT jsonb_pretty(doc) AS daily_json
FROM sp.as_json
WHERE store='台中公園店';
```

```
        daily_json         
---------------------------
 {                        +
     "d1201": 800,        +
     "d1202": 0,          +
     "d1203": 900,        +
     "d1204": 850,        +
     "d1205": 1000,       +
     "d1206": 950,        +
     "d1207": 900,        +
     "store": "台中公園店"+
 }
(1 row)
```

淑芬說：「JSON 的鍵和剛才暫存表的欄位相同，台中公園店 12 月 2 日的 d1202 仍是 0。」

```
CREATE TABLE sp.json_expanded AS
SELECT (jsonb_populate_record(
 NULL::json_report,doc)).*
FROM sp.as_json;
```

阿哲說：「jsonb_populate_record 會依照暫存表的欄位名稱，把 JSON 裡同名的值填進去，成為一家門市一列。」

```
SELECT 3
```

```
SELECT * FROM sp.json_expanded
ORDER BY store;
```

```
   store    | d1201 | d1202 | d1203 | d1204 | d1205 | d1206 | d1207 
------------+-------+-------+-------+-------+-------+-------+-------
 台中公園店 |   800 |     0 |   900 |   850 |  1000 |   950 |   900
 台北車站店 |  1200 |  1300 |  1100 |  1400 |  9000 |  1200 |  1300
 高雄港口店 |  1500 |  1600 |  1400 |     0 |  1550 |  1500 |  1450
(3 rows)
```

老周說：「JSON 版已經展開，一家門市一列，每天一欄，台北車站店 12 月 5 日仍是 9000 元。」

## 第六階段：轉成 hstore 展開，並核對兩種報表

相關文章：[用暫存表先放中間結果](/posts/pg-41-temp-table/)、[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)、[用 WITH ORDINALITY 保留展開資料的順序](/posts/pg-124-with-ordinality/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)

```
CREATE EXTENSION hstore;
```

淑芬說：「同一份陣列也可以轉成 hstore，每次都從保存的陣列轉換，不需要再讀銷售明細。」

```
CREATE EXTENSION
```

```
SELECT format(
 'CREATE TEMP TABLE hs_report AS SELECT NULL::text AS store, %s',
 string_agg(format('NULL::integer AS %I',col), ','||chr(10) ORDER BY dt)
) AS ddl
FROM sp.calendar
\gexec
```

阿哲說：「用同樣的方式產生並執行 SQL，建立 hs_report 暫存表作為 hstore 展開的模板。」

```
SELECT 1
```

```
CREATE VIEW sp.as_hs AS
SELECT w.store,
 hstore('store',w.store) ||
 hstore(
  ARRAY(SELECT 'd'||to_char(
     w.start_dt+i-1,'MMDD')
   FROM generate_series(1,cardinality(w.daily)) AS i
   ORDER BY i),
  w.daily::text[]
 ) AS doc
FROM sp.weekly AS w;
```

老周說：「hstore 可以用一組鍵和一組值組成。hstore 的值是文字，所以先把金額陣列轉成文字陣列。」

```
CREATE VIEW
```

```
SELECT replace(doc::text,', ',', '||chr(10))
 AS daily_hs
FROM sp.as_hs
WHERE store='高雄港口店';
```

淑芬說：「為了方便閱讀，顯示時在每組鍵值之間換行。」

```
       daily_hs        
-----------------------
 "d1201"=>"1500",     +
 "d1202"=>"1600",     +
 "d1203"=>"1400",     +
 "d1204"=>"0",        +
 "d1205"=>"1550",     +
 "d1206"=>"1500",     +
 "d1207"=>"1450",     +
 "store"=>"高雄港口店"
(1 row)
```

阿哲說：「高雄港口店的 hstore 一樣有門市名稱和七天的金額，金額目前是文字。」

```
CREATE TABLE sp.hs_expanded AS
SELECT (populate_record(NULL::hs_report,doc)).*
FROM sp.as_hs;
```

老周說：「populate_record 依照欄位定義，把文字值轉回整數，門市名稱也一起填入。」

```
SELECT 3
```

```
SELECT * FROM sp.hs_expanded
ORDER BY store;
```

```
   store    | d1201 | d1202 | d1203 | d1204 | d1205 | d1206 | d1207 
------------+-------+-------+-------+-------+-------+-------+-------
 台中公園店 |   800 |     0 |   900 |   850 |  1000 |   950 |   900
 台北車站店 |  1200 |  1300 |  1100 |  1400 |  9000 |  1200 |  1300
 高雄港口店 |  1500 |  1600 |  1400 |     0 |  1550 |  1500 |  1450
(3 rows)
```

淑芬說：「hstore 版的三家門市也展開成相同的每日欄位。」

```
SELECT count(*) AS differences
FROM (
 (SELECT * FROM sp.json_expanded
  EXCEPT ALL
  SELECT * FROM sp.hs_expanded)
 UNION ALL
 (SELECT * FROM sp.hs_expanded
  EXCEPT ALL
  SELECT * FROM sp.json_expanded)
) AS d;
```

阿哲說：「兩個方向都比對一次，避免只檢查其中一邊而漏掉資料。」

```
 differences 
-------------
           0
(1 row)
```

老周說：「differences 是 0，兩種橫向報表完全相同。」

```
SELECT count(*) AS matched_stores
FROM sp.weekly AS w
JOIN sp.json_expanded AS j USING (store)
WHERE w.daily=ARRAY[j.d1201,j.d1202,j.d1203,
 j.d1204,j.d1205,j.d1206,j.d1207];
```

淑芬說：「最後把橫向報表和原本保存的陣列對照，確認每個位置都沒有錯位。」

```
 matched_stores 
----------------
              3
(1 row)
```

阿哲說：「三家門市的橫向報表都和保存的陣列一致。」

## 第七階段：退回演練並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

老周說：「演練結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「示範資料、暫存表和這次啟用的兩個擴充都已退回。」

```
SELECT
 to_regnamespace('sp') IS NULL AS schema_removed,
 (SELECT count(*) FROM pg_extension
  WHERE extname IN ('shihu','hstore'))
   AS demo_extensions;
```

阿哲說：「確認示範結構描述和兩個擴充都已移除。」

```
 schema_removed | demo_extensions 
----------------+-----------------
 t              |               0
(1 row)
```

老周說：「schema_removed 是 t，demo_extensions 是 0，示範結構描述和兩個擴充都已移除。」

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

淑芬說：「先把每日統計存成陣列，統計結果只需要計算一次。日期和位置對齊之後，保存的資料也比較精簡。」

阿哲說：「石虎直接在每家門市的陣列內計算總額、平均值、中位數和標準差，讓以陣列為中心保存的資料可以直接用來分析。」

老周說：「需要給店長看橫向報表時，再把陣列轉成 JSON 或 hstore，配合動態產生的暫存表展開。今天兩種報表的結果相同，演練資料也已經退回。」

## 參考文章

- [PostgreSQL 直轉橫統計 一些方式的探討](https://hackmd.io/@pgsql-tw/SkiQHEhEp)
- [PostgreSQL 動態產生欄位並使用 JSON 做 pivot 功能](https://hackmd.io/@pgsql-tw/rJ0jk894T)
- [PostgreSQL 使用 Hstore 來做 pivot](https://hackmd.io/@pgsql-tw/B13CK7oVp)

下面接著記錄用石虎計算統計、以 JSON 和 hstore 展開報表，以及退回演練的過程。

![第二百一十三篇終端機畫面：綜合演練二十七：門市每日銷售的直轉橫統計（後半段）](/images/posts/pg-197-integrated-store-daily-sales-pivot/terminal-2.png)
