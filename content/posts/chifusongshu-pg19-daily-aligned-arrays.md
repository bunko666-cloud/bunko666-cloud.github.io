---
title: "赤腹松鼠 chifusongshu 0.2.0：把每日明細對齊成陣列，在 PostgreSQL 19 裡交給石虎與黑熊"
date: 2026-12-29T13:28:00+08:00
lastmod: 2026-12-29T14:02:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "陣列", "直轉橫", "JSONB", "赤腹松鼠", "chifusongshu", "石虎", "台灣黑熊"]
categories: ["台灣野生動物系列"]
cover:
  image: "/images/chifusongshu/chifusongshu-hero.jpg"
  alt: "赤腹松鼠 chifusongshu：PostgreSQL 19 每日對齊陣列"
description: "台灣野生動物系列第 35 號赤腹松鼠（chifusongshu 0.2.0），用一個聚合把每日明細整理成依日期對齊的陣列，再依日期切片、轉成 JSONB，配合 jsonb_populate_record 與 jsonb_populate_recordset 做直轉橫；統計交給石虎和台灣黑熊，全部在 PostgreSQL 19 裡完成。"
---

赤腹松鼠（`chifusongshu`）是台灣野生動物 PostgreSQL 19 擴充系列的第 35 號，目前版本 0.2.0。它把每天的明細整理成依日期對齊的陣列，也能依日期切出一段，或在陣列和以日期標籤為鍵的 JSONB 之間轉換。不需要其他擴充。

![赤腹松鼠 chifusongshu Logo](/images/chifusongshu/chifusongshu-logo.png)

松鼠會把撿到的食物一顆顆收好、照順序存放。赤腹松鼠做的是統計流程的前後兩端：先把明細收成陣列保存，之後再切片或轉成給人看的報表。統計量本身交給石虎（`shihu`）和台灣黑熊（`heixiong`），赤腹松鼠不重複實作。

## 為什麼要做這隻動物

[綜合演練二十七：門市每日銷售的直轉橫統計](/posts/pg-197-integrated-store-daily-sales-pivot/)要把三家門市一週的銷售明細整理成每店一個陣列，再交給石虎計算，最後依模板展開成每天一欄。

那篇演練全部用內建 SQL 完成，可行，但有幾個地方每次都要重寫：

- 先建一張日期表，再用 `CROSS JOIN` 加 `LEFT JOIN` 補齊沒有銷售的日子，否則陣列的位置會往前移，同一個位置不再是同一天。
- 同一天有兩筆要先 `GROUP BY` 加總。
- 轉 JSON 時要用 `WITH ORDINALITY` 把位置換回日期，再用 `to_char` 組出鍵名；建立直轉橫模板時又要用 `format` 和 `string_agg` 組一次欄名。鍵名和欄名的規則寫在兩個地方，要自己保持一致。

赤腹松鼠把這些固定的步驟做成函式。展開本身交給內建的 populate_record 這一族函式，所以 0.2.0 拿掉了 0.1.0 的 hstore 轉換：hstore 只是演練裡的其中一種技巧，用 `jsonb_populate_record`、`jsonb_populate_recordset` 就夠了。

下面的 SQL 和結果都是在 PostgreSQL 19.0 私有叢集的拋棄式資料庫裡，用 0.2.0 實際執行的。

## 準備資料

和綜合演練二十七相同：三家門市，20 筆明細。台北車站店 12 月 5 日有兩筆（1500 和 7500），台中公園店 12 月 2 日、高雄港口店 12 月 4 日沒有銷售。

```sql
CREATE EXTENSION chifusongshu;
CREATE EXTENSION shihu;
CREATE EXTENSION heixiong;
CREATE SCHEMA sp;
CREATE TABLE sp.stores (store text PRIMARY KEY);
INSERT INTO sp.stores VALUES ('台北車站店'),('台中公園店'),('高雄港口店');
CREATE TABLE sp.sales (store text NOT NULL REFERENCES sp.stores(store), dt date NOT NULL, amount integer NOT NULL);
INSERT INTO sp.sales(store,dt,amount)
SELECT '台北車站店',DATE '2026-12-01'+v.n,v.amount
FROM (VALUES (0,1200),(1,1300),(2,1100),(3,1400),(4,1500),(4,7500),(5,1200),(6,1300)) AS v(n,amount);
INSERT INTO sp.sales(store,dt,amount)
SELECT '台中公園店',DATE '2026-12-01'+v.n,v.amount
FROM (VALUES (0,800),(2,900),(3,850),(4,1000),(5,950),(6,900)) AS v(n,amount);
INSERT INTO sp.sales(store,dt,amount)
SELECT '高雄港口店',DATE '2026-12-01'+v.n,v.amount
FROM (VALUES (0,1500),(1,1600),(2,1400),(4,1550),(5,1500),(6,1450)) AS v(n,amount);
SELECT count(*) AS rows, sum(amount) AS total FROM sp.sales;
```

```
 rows | total 
------+-------
   20 | 30900
(1 row)
```

## 之前：日期表加 CROSS JOIN

這是綜合演練二十七第二階段的寫法：

```sql
CREATE TABLE sp.calendar AS
SELECT d::date AS dt, 'd' || to_char(d,'MMDD') AS col
FROM generate_series(DATE '2026-12-01', DATE '2026-12-07', INTERVAL '1 day') AS d;

CREATE TABLE sp.weekly_old AS
WITH per_day AS (
  SELECT store, dt, sum(amount)::integer AS amount
  FROM sp.sales
  GROUP BY store, dt
)
SELECT s.store, DATE '2026-12-01' AS start_dt,
       array_agg(coalesce(p.amount,0) ORDER BY c.dt) AS daily
FROM sp.stores AS s
CROSS JOIN sp.calendar AS c
LEFT JOIN per_day AS p ON p.store=s.store AND p.dt=c.dt
GROUP BY s.store;

SELECT * FROM sp.weekly_old ORDER BY store;
```

```
SELECT 7
SELECT 3
   store    |  start_dt  |                daily                 
------------+------------+--------------------------------------
 台中公園店 | 2026-12-01 | {800,0,900,850,1000,950,900}
 台北車站店 | 2026-12-01 | {1200,1300,1100,1400,9000,1200,1300}
 高雄港口店 | 2026-12-01 | {1500,1600,1400,0,1550,1500,1450}
(3 rows)
```

## 之後：一個聚合

```sql
CREATE TABLE sp.weekly AS
SELECT s.store, DATE '2026-12-01' AS start_dt,
       cfs_align_agg(p.dt, p.amount, DATE '2026-12-01', DATE '2026-12-07', 0) AS daily
FROM sp.stores AS s
LEFT JOIN sp.sales AS p ON p.store=s.store
GROUP BY s.store;

SELECT * FROM sp.weekly ORDER BY store;
```

```
SELECT 3
   store    |  start_dt  |                daily                 
------------+------------+--------------------------------------
 台中公園店 | 2026-12-01 | {800,0,900,850,1000,950,900}
 台北車站店 | 2026-12-01 | {1200,1300,1100,1400,9000,1200,1300}
 高雄港口店 | 2026-12-01 | {1500,1600,1400,0,1550,1500,1450}
(3 rows)
```

`cfs_align_agg(dt, val, start_dt, end_dt, fill)` 依日期把值放到對應的位置，同一天多筆就加總，沒有值的日子補 fill。從門市清單 `LEFT JOIN` 明細，所以就算某家門市整週都沒有銷售，也會得到一整列補值。兩種寫法的結果逐列比對：

```sql
SELECT count(*) AS stores,
       count(*) FILTER (WHERE o.daily = n.daily) AS same
FROM sp.weekly_old AS o
FULL JOIN sp.weekly AS n USING (store);
```

```
 stores | same 
--------+------
      3 |    3
(1 row)
```

## 缺日預設補 NULL

只給 4 個參數時，缺日補 NULL。資料還沒傳來的日子不應該當成 0；銷售這種「沒有紀錄就是沒有交易」的資料，才明確傳 0。

```sql
SELECT s.store,
       cfs_align_agg(p.dt, p.amount, DATE '2026-12-01', DATE '2026-12-07') AS daily
FROM sp.stores AS s
LEFT JOIN sp.sales AS p ON p.store=s.store
GROUP BY s.store
ORDER BY s.store;
```

```
   store    |                daily                 
------------+--------------------------------------
 台中公園店 | {800,NULL,900,850,1000,950,900}
 台北車站店 | {1200,1300,1100,1400,9000,1200,1300}
 高雄港口店 | {1500,1600,1400,NULL,1550,1500,1450}
(3 rows)
```

## 交給石虎

陣列直接傳給石虎。補 0 和補 NULL 的平均不同：石虎會略過 NULL，只算有值的日子。

```sql
WITH null_fill AS (
  SELECT s.store,
         cfs_align_agg(p.dt, p.amount, DATE '2026-12-01', DATE '2026-12-07') AS daily
  FROM sp.stores AS s
  LEFT JOIN sp.sales AS p ON p.store=s.store
  GROUP BY s.store
)
SELECT w.store,
       shihu_sum(w.daily) AS total,
       round(shihu_mean(w.daily)::numeric,1) AS mean_fill0,
       round(shihu_mean(n.daily)::numeric,1) AS mean_null,
       shihu_median(w.daily) AS median_fill0,
       shihu_median(n.daily) AS median_null,
       round(shihu_stddev_samp(w.daily)::numeric,1) AS stddev_fill0
FROM sp.weekly AS w
JOIN null_fill AS n USING (store)
ORDER BY w.store;
```

```
   store    | total | mean_fill0 | mean_null | median_fill0 | median_null | stddev_fill0 
------------+-------+------------+-----------+--------------+-------------+--------------
 台中公園店 |  5400 |      771.4 |     900.0 |          900 |         900 |        346.2
 台北車站店 | 16500 |     2357.1 |    2357.1 |         1300 |        1300 |       2930.8
 高雄港口店 |  9000 |     1285.7 |    1500.0 |         1500 |        1500 |        570.6
(3 rows)
```

![赤腹松鼠對齊後的每日陣列與石虎平均](/images/chifusongshu/chifusongshu-daily-arrays.png)

左圖是 `cfs_align_agg` 產生的三個陣列，同一個位置就是同一天，所以三家門市可以直接並排；12 月 5 日的 9000 是同日兩筆加總。右圖是石虎對補 0 和補 NULL 兩種陣列算出的平均，台北車站店每天都有銷售，兩者相同。

## 交給台灣黑熊

位置對齊之後，兩家門市的陣列就能交給黑熊計算兩者的關係。黑熊吃 `numeric[]`，轉型即可：

```sql
SELECT round(heixiong_corr(a.daily::numeric[], b.daily::numeric[])::numeric, 4) AS taipei_kaohsiung,
       round(heixiong_corr(a.daily::numeric[], c.daily::numeric[])::numeric, 4) AS taipei_taichung,
       round(heixiong_corr(b.daily::numeric[], c.daily::numeric[])::numeric, 4) AS kaohsiung_taichung
FROM sp.weekly AS a, sp.weekly AS b, sp.weekly AS c
WHERE a.store='台北車站店' AND b.store='高雄港口店' AND c.store='台中公園店';
```

```
 taipei_kaohsiung | taipei_taichung | kaohsiung_taichung 
------------------+-----------------+--------------------
           0.1834 |          0.2827 |            -0.1711
(1 row)
```

台北車站店和高雄港口店的 0.1834，和內建 `corr` 用 `unnest` 展開後算出的結果相同（回歸測試第 5 項）。

## 依日期切片

`cfs_slice` 用日期而不是位置取出一段，切出來的陣列可以再交給石虎：

```sql
SELECT store,
       cfs_slice(daily, start_dt, DATE '2026-12-03', DATE '2026-12-05') AS dec03_05,
       shihu_sum(cfs_slice(daily, start_dt, DATE '2026-12-03', DATE '2026-12-05')) AS total_03_05
FROM sp.weekly
ORDER BY store;
```

```
   store    |     dec03_05     | total_03_05 
------------+------------------+-------------
 台中公園店 | {900,850,1000}   |        2750
 台北車站店 | {1100,1400,9000} |       11500
 高雄港口店 | {1400,0,1550}    |        2950
(3 rows)
```

## 轉成 JSONB

綜合演練二十七的鍵是 `d1201`，所以 style 用 `'md'`。預設的 `'ymd'` 是 `d20261201`，跨年也不會重複。numeric 的精度和小數位數原樣保留，NULL 是 JSON `null`。

```sql
SELECT store, cfs_to_jsonb(daily, start_dt, 'md') AS doc
FROM sp.weekly
WHERE store='台中公園店';

SELECT cfs_to_jsonb(ARRAY[1.50, NULL, 3]::numeric[], DATE '2026-12-01') AS doc;
```

```
   store    |                                                doc                                                
------------+---------------------------------------------------------------------------------------------------
 台中公園店 | {"d1201": 800, "d1202": 0, "d1203": 900, "d1204": 850, "d1205": 1000, "d1206": 950, "d1207": 900}
(1 row)

                          doc                           
--------------------------------------------------------
 {"d20261201": 1.50, "d20261202": null, "d20261203": 3}
(1 row)
```

標籤由 Rust 直接組成，不呼叫 `to_char`，不受 `lc_time`、`DateStyle` 影響。

## 直轉橫

SQL 函式回傳的欄位在規劃查詢時就固定了，沒有函式能依資料決定欄數。所以做法和演練相同，分兩步：先產生建立模板的 SQL，再用內建的 populate_record 函式展開。差別是欄名和 JSON 的鍵來自同一套標籤規則。

```sql
SELECT cfs_pivot_ddl('json_report', 'store', 'text', DATE '2026-12-01', 7, 'md', 'integer') AS ddl;
```

```
                                                                                                                          ddl                                                                                                                          
-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
 CREATE TEMP TABLE "json_report" AS SELECT NULL::text AS "store", NULL::integer AS "d1201", NULL::integer AS "d1202", NULL::integer AS "d1203", NULL::integer AS "d1204", NULL::integer AS "d1205", NULL::integer AS "d1206", NULL::integer AS "d1207"
(1 row)
```

用 psql 的 `\gexec` 執行後，每家門市一個 JSON 物件，用 `jsonb_populate_record` 展開：

```sql
SELECT cfs_pivot_ddl('json_report', 'store', 'text', DATE '2026-12-01', 7, 'md', 'integer')
\gexec

SELECT (jsonb_populate_record(NULL::json_report,
          jsonb_build_object('store', store) || cfs_to_jsonb(daily, start_dt, 'md'))).*
FROM sp.weekly
ORDER BY store;
```

```
SELECT 1
   store    | d1201 | d1202 | d1203 | d1204 | d1205 | d1206 | d1207 
------------+-------+-------+-------+-------+-------+-------+-------
 台中公園店 |   800 |     0 |   900 |   850 |  1000 |   950 |   900
 台北車站店 |  1200 |  1300 |  1100 |  1400 |  9000 |  1200 |  1300
 高雄港口店 |  1500 |  1600 |  1400 |     0 |  1550 |  1500 |  1450
(3 rows)
```

也可以把整份報表聚合成一個 JSON 陣列，用 `jsonb_populate_recordset` 一次展開，結果相同：

```sql
SELECT r.*
FROM (SELECT jsonb_agg(jsonb_build_object('store', store) || cfs_to_jsonb(daily, start_dt, 'md') ORDER BY store) AS docs
      FROM sp.weekly) AS a,
     jsonb_populate_recordset(NULL::json_report, a.docs) AS r;
```

```
   store    | d1201 | d1202 | d1203 | d1204 | d1205 | d1206 | d1207 
------------+-------+-------+-------+-------+-------+-------+-------
 台中公園店 |   800 |     0 |   900 |   850 |  1000 |   950 |   900
 台北車站店 |  1200 |  1300 |  1100 |  1400 |  9000 |  1200 |  1300
 高雄港口店 |  1500 |  1600 |  1400 |     0 |  1550 |  1500 |  1450
(3 rows)
```

轉出去再轉回來，和原本的陣列相同：

```sql
SELECT store,
       cfs_from_jsonb(cfs_to_jsonb(daily, start_dt), start_dt, 7)::integer[] = daily AS jsonb_back
FROM sp.weekly
ORDER BY store;
```

```
   store    | jsonb_back 
------------+------------
 台中公園店 | t
 台北車站店 | t
 高雄港口店 | t
(3 rows)
```

## numeric 不失真

integer 和 bigint 在聚合裡用 128 位元整數累加，結束時超出範圍就報錯 22003。numeric 用 PostgreSQL 自己的 numeric 加法，結果和內建 `sum` 一樣，不經過浮點數：

```sql
WITH t(dt, v) AS (
  VALUES (DATE '2026-12-01', 1e40::numeric),
         (DATE '2026-12-01', 1),
         (DATE '2026-12-01', -1e40),
         (DATE '2026-12-02', 0.10),
         (DATE '2026-12-02', 0.20)
)
SELECT (SELECT cfs_align_agg(dt, v, DATE '2026-12-01', DATE '2026-12-03') FROM t) AS daily,
       (SELECT array_agg(s ORDER BY dt) FROM (SELECT dt, sum(v) AS s FROM t GROUP BY dt) AS x) AS builtin_sum_by_day;
```

```
     daily     | builtin_sum_by_day 
---------------+--------------------
 {1,0.30,NULL} | {1,0.30}
(1 row)
```

12 月 1 日是 1e40 + 1 − 1e40，結果是 1；12 月 3 日沒有資料，補 NULL。

## 平行聚合

`cfs_align_agg` 有 combine、serial、deserial，可以讓多個 worker 各算一部分再合併。下面用 40 家門市一年 20 萬筆資料，先不平行算一次存起來，再強制平行算一次比對。這裡只確認結果正確，不比速度。

```sql
CREATE TABLE sp.year_sales AS
SELECT 'S' || lpad(((i / 365) % 40)::text, 2, '0') AS store,
       DATE '2026-01-01' + (i % 365) AS dt,
       ((i * 7919) % 5003)::integer AS amount
FROM generate_series(1, 200000) AS i;
ALTER TABLE sp.year_sales SET (parallel_workers = 4);
ANALYZE sp.year_sales;

SET max_parallel_workers_per_gather = 0;
CREATE TABLE sp.year_serial AS
SELECT store, cfs_align_agg(dt, amount, DATE '2026-01-01', DATE '2026-12-31', 0) AS daily
FROM sp.year_sales GROUP BY store;

SET parallel_setup_cost = 0;
SET parallel_tuple_cost = 0;
SET min_parallel_table_scan_size = 0;
SET max_parallel_workers_per_gather = 4;

EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY OFF, BUFFERS OFF)
SELECT store, cfs_align_agg(dt, amount, DATE '2026-01-01', DATE '2026-12-31', 0)
FROM sp.year_sales GROUP BY store;

SELECT count(*) AS stores,
       count(*) FILTER (WHERE p.daily = s.daily) AS same_as_serial
FROM (SELECT store, cfs_align_agg(dt, amount, DATE '2026-01-01', DATE '2026-12-31', 0) AS daily
      FROM sp.year_sales GROUP BY store) AS p
JOIN sp.year_serial AS s USING (store);
```

```
QUERY PLAN                                       
----------------------------------------------------------------------------------------
 Finalize GroupAggregate (actual rows=40.00 loops=1)
   Group Key: store
   ->  Gather Merge (actual rows=200.00 loops=1)
         Workers Planned: 4
         Workers Launched: 4
         ->  Sort (actual rows=40.00 loops=5)
               Sort Key: store
               Sort Method: quicksort  Memory: 269kB
               Worker 0:  Sort Method: quicksort  Memory: 253kB
               Worker 1:  Sort Method: quicksort  Memory: 215kB
               Worker 2:  Sort Method: quicksort  Memory: 252kB
               Worker 3:  Sort Method: quicksort  Memory: 257kB
               ->  Partial HashAggregate (actual rows=40.00 loops=5)
                     Group Key: store
                     Batches: 1  Memory Usage: 32kB
                     Worker 0:  Batches: 1  Memory Usage: 32kB
                     Worker 1:  Batches: 1  Memory Usage: 32kB
                     Worker 2:  Batches: 1  Memory Usage: 32kB
                     Worker 3:  Batches: 1  Memory Usage: 32kB
                     ->  Parallel Seq Scan on year_sales (actual rows=40000.00 loops=5)
(20 rows)

 stores | same_as_serial 
--------+----------------
     40 |             40
(1 row)
```

4 個 worker 都啟動了。Gather Merge 收到 200 列部分結果（5 個程序各 40 家門市），合併成 40 列，代表 combine 真的把多份部分狀態加在一起。40 家門市的結果和不平行時完全相同。

## 資料留在資料庫裡

![赤腹松鼠在 PostgreSQL 19 裡的流程](/images/chifusongshu/chifusongshu-flow.png)

整條流程都在 PostgreSQL 裡：明細表、對齊、保存陣列、統計、切片、轉成報表。赤腹松鼠、石虎、黑熊都是 IMMUTABLE、PARALLEL SAFE 的函式，輸入相同結果就相同，不讀外部狀態，所以能放進 view、CTE 和平行查詢裡，資料不必先搬到應用程式。這是整個台灣野生動物系列的共同做法：讓純函式在資料旁邊計算，每隻動物只做好一件事，再用 SQL 把牠們接起來。

## 函式

6 個名稱、15 個簽章，T 是 `integer`、`bigint` 或 `numeric`：

| 函式 | 說明 |
|---|---|
| `cfs_align_agg(dt, val, start_dt, end_dt [, fill])` | 聚合，依日期對齊成陣列，同日加總，缺日補 NULL 或 fill |
| `cfs_slice(vals, start_dt, from_dt, to_dt)` | 依日期區間切片 |
| `cfs_labels(start_dt, n, style)` | 日期標籤 |
| `cfs_to_jsonb(vals, start_dt, style)` | 陣列轉成以日期標籤為鍵的 JSONB |
| `cfs_from_jsonb(doc, start_dt, n, style, fill)` | 依日曆順序還原成 `numeric[]` |
| `cfs_pivot_ddl(...)` | 產生直轉橫模板的 `CREATE TEMP TABLE` 文字 |

安裝後的物件數（含 12 個聚合支援函式）與對其他擴充的相依：

```sql
SELECT extversion,
       (SELECT count(*) FROM pg_depend d
         WHERE d.refclassid = 'pg_extension'::regclass AND d.deptype = 'e' AND d.refobjid = e.oid) AS objects,
       (SELECT count(*) FROM pg_depend d
         WHERE d.classid = 'pg_extension'::regclass AND d.objid = e.oid AND d.refclassid = 'pg_extension'::regclass) AS requires
FROM pg_extension AS e
WHERE extname = 'chifusongshu';
```

```
 extversion | objects | requires 
------------+---------+----------
 0.2.0      |      27 |        0
(1 row)
```

一個陣列最多 36600 天；目前只處理每日的 `date`。完整的行為和錯誤碼見 [README](https://github.com/bunko666-cloud/chifusongshu#readme)。

## 驗證與安裝

- 功能回歸測試 11 個檔案全部通過：安裝接口、綜合演練二十七重現、補值、石虎、黑熊、切片、轉換來回與展開到 numeric 欄位、直轉橫（jsonb_populate_record 與 jsonb_populate_recordset）、邊界與錯誤碼、平行聚合。CI 另外用已發布的 0.1.0 套件測試升級到 0.2.0。
- `chifusongshu.so`：Release 附件（CI 建置）783,080 位元組，本機建置 782,560 位元組；`ldd` 只連結 libc 和 libgcc_s，沒有 OpenSSL。
- 純 Rust，pgrx 0.19.5，只支援 PostgreSQL 19。

```sql
CREATE EXTENSION chifusongshu;
```

從 0.1.0 升級：`ALTER EXTENSION chifusongshu UPDATE TO '0.2.0';`，注意事項見 README。

- GitHub：[bunko666-cloud/chifusongshu](https://github.com/bunko666-cloud/chifusongshu)
- Release：[v0.2.0](https://github.com/bunko666-cloud/chifusongshu/releases/tag/v0.2.0)
- 相關：[綜合演練二十七](/posts/pg-197-integrated-store-daily-sales-pivot/)、[石虎五分鐘小範例](/posts/shihu07-pg19-five-minute-mini-example/)、[台灣黑熊五分鐘小範例](/posts/heixiong07-pg19-five-minute-mini-example/)
