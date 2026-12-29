---
title: "綜合演練九：門市營業額週報"
date: 2026-12-29T09:46:33+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "週報", "視窗函式", "materialized view", "ISO week"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入三家門市的每日營業額，補齊跨年兩週的日期，用實體化檢視保存週彙總，計算累計、移動平均、每週變化和排名，再匯出 CSV。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練八：供應商價格調整與成本比較](/posts/pg-178-integrated-supplier-price-changes/)

# 綜合演練九：門市營業額週報

淑芬說：「我想先準備跨年兩週的營業額週報，看看台北店、台中店和高雄店的變化，有些天可能沒有營業紀錄。」

阿哲說：「這次先匯入示範資料，補齊日期後再依 ISO 週計算，每週從星期一開始，到星期日結束。」

老周說：「整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：匯入每日營業額

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA weekly_demo;
```

老周說：「建立獨立的 weekly_demo 結構描述，整理三家門市跨年的兩週營業額。」

```
CREATE SCHEMA
```

```
CREATE TABLE weekly_demo.stores (
 store text PRIMARY KEY
);
```

淑芬說：「建立門市清單，確保沒有營業資料的門市也會出現在報表中。」

```
CREATE TABLE
```

```
INSERT INTO weekly_demo.stores VALUES
 ('台北店'),('台中店'),('高雄店');
```

阿哲說：「放入三家門市。」

```
INSERT 0 3
```

```
CREATE TABLE weekly_demo.sales (
 store text NOT NULL REFERENCES weekly_demo.stores(store),
 day date NOT NULL,
 amount integer NOT NULL CHECK (amount >= 0),
 PRIMARY KEY (store,day)
);
```

老周說：「建立每日營業額表，每家門市每天最多一筆，營業額不能是負數。」

```
CREATE TABLE
```

```
\copy weekly_demo.sales FROM '匯入/門市兩週營業額.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入 2026 年 12 月 28 日到 2027 年 1 月 10 日的營業資料。」

```
COPY 37
```

阿哲說：「匯入了 37 筆。三家門市兩週共有 42 個門市日，表示有 5 個門市日沒有營業紀錄。」

```
SELECT store,count(*) AS reported_days,
 sum(amount) AS total
FROM weekly_demo.sales
GROUP BY store
ORDER BY store;
```

老周說：「檢查各門市匯入的天數和總額。」

```
 store  | reported_days | total 
--------+---------------+-------
 台中店 |            12 |  1130
 台北店 |            12 |  1840
 高雄店 |            13 |  1300
(3 rows)
```

淑芬說：「台中店和台北店各回報 12 天，高雄店回報 13 天。」

## 第二階段：補齊沒有營業紀錄的日期

相關文章：[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[找出還沒填的空值](/posts/pg-17-null/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)、[把常看的查詢存成檢視](/posts/pg-10-view/)

```
CREATE VIEW weekly_demo.daily AS
SELECT s.store,g.d::date AS day,
 date_trunc('week',g.d)::date AS week_start,
 coalesce(v.amount,0) AS amount,
 v.day IS NOT NULL AS reported
FROM weekly_demo.stores AS s
CROSS JOIN generate_series(
 TIMESTAMP '2026-12-28',TIMESTAMP '2027-01-10',
 INTERVAL '1 day') AS g(d)
LEFT JOIN weekly_demo.sales AS v
 ON v.store=s.store AND v.day=g.d::date;
```

阿哲說：「產生完整的十四天，和每家門市配對。這次約定沒有紀錄就是沒有營業，營業額補成零，同時保留是否有回報的標記。」

```
CREATE VIEW
```

```
SELECT store,day,week_start,amount,reported
FROM weekly_demo.daily
WHERE store='台北店'
 AND day < DATE '2027-01-04'
ORDER BY day;
```

老周說：「先看台北店第一週補齊後的資料。」

```
 store  |    day     | week_start | amount | reported 
--------+------------+------------+--------+----------
 台北店 | 2026-12-28 | 2026-12-28 |    100 | t
 台北店 | 2026-12-29 | 2026-12-28 |    120 | t
 台北店 | 2026-12-30 | 2026-12-28 |      0 | f
 台北店 | 2026-12-31 | 2026-12-28 |    150 | t
 台北店 | 2027-01-01 | 2026-12-28 |    130 | t
 台北店 | 2027-01-02 | 2026-12-28 |    200 | t
 台北店 | 2027-01-03 | 2026-12-28 |    180 | t
(7 rows)
```

淑芬說：「台北店 12 月 30 日沒有回報，營業額補成 0，reported 是 f，所以還能和有回報的日子區分。跨年到 1 月 3 日，week_start 都還是 12 月 28 日星期一。」

## 第三階段：建立每週彙總

相關文章：[把查詢結果存成實體化檢視](/posts/pg-42-materialized-view/)、[用 percentile_cont 和 mode 計算中位數和眾數](/posts/pg-110-percentile/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[用 to_char 調整數字和日期時間的顯示格式](/posts/pg-134-to-char-formatting/)

```
CREATE MATERIALIZED VIEW weekly_demo.weekly AS
SELECT store,week_start,
 to_char(week_start,'IYYY-"W"IW') AS iso_week,
 sum(amount)::integer AS total,
 count(*) FILTER (WHERE NOT reported) AS missing_days,
 percentile_cont(0.5) WITHIN GROUP (
   ORDER BY amount
 ) AS median_day
FROM weekly_demo.daily
GROUP BY store,week_start;
```

阿哲說：「建立實體化檢視，保存每家門市每週的總額、未回報天數和每日營業額中位數。」

```
SELECT 6
```

老周說：「實體化檢視建立時就保存了六列結果，也就是三家門市各兩週的彙總。」

```
SELECT store,week_start,iso_week,total,missing_days,median_day
FROM weekly_demo.weekly
ORDER BY week_start,store;
```

淑芬說：「查看第一版週報。」

```
 store  | week_start | iso_week | total | missing_days | median_day 
--------+------------+----------+-------+--------------+------------
 台中店 | 2026-12-28 | 2026-W53 |   600 |            1 |        100
 台北店 | 2026-12-28 | 2026-W53 |   880 |            1 |        130
 高雄店 | 2026-12-28 | 2026-W53 |   500 |            1 |         80
 台中店 | 2027-01-04 | 2027-W01 |   530 |            1 |         80
 台北店 | 2027-01-04 | 2027-W01 |   960 |            1 |        150
 高雄店 | 2027-01-04 | 2027-W01 |   800 |            0 |        110
(6 rows)
```

阿哲說：「第一週是 ISO 的 2026-W53，第二週是 2027-W01。中位數把補零的日子也算進去，例如台北店第一週為 130 元。」

## 第四階段：補送資料並重新整理週報

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[把查詢結果存成實體化檢視](/posts/pg-42-materialized-view/)

```
INSERT INTO weekly_demo.sales VALUES
 ('台北店','2027-01-10',180);
```

老周說：「台北店補送了 1 月 10 日的營業額，加入 180 元。」

```
INSERT 0 1
```

```
SAVEPOINT before_duplicate;
```

淑芬說：「先設定儲存點，再確認重複補送會不會寫入。」

```
SAVEPOINT
```

```
INSERT INTO weekly_demo.sales VALUES
 ('台北店','2027-01-10',180);
```

阿哲說：「試著重複加入同一天的資料。」

```
ERROR:  duplicate key value violates unique constraint "sales_pkey"
DETAIL:  Key (store, day)=(台北店, 2027-01-10) already exists.
```

老周說：「主鍵擋下了重複的台北店 1 月 10 日資料。」

```
ROLLBACK TO SAVEPOINT before_duplicate;
```

淑芬說：「退回儲存點，保留第一次補送的資料。」

```
ROLLBACK
```

阿哲說：「這次重複補送已取消，第一次補入的資料仍留在交易中。」

```
SELECT store,total,missing_days
FROM weekly_demo.weekly
WHERE store='台北店' AND week_start=DATE '2027-01-04';
```

老周說：「先查看實體化檢視中的台北店第二週。」

```
 store  | total | missing_days 
--------+-------+--------------
 台北店 |   960 |            1
(1 row)
```

淑芬說：「台北店第二週仍然是 960 元，還顯示一天未回報。實體化檢視保存的是先前計算的結果。」

```
REFRESH MATERIALIZED VIEW weekly_demo.weekly;
```

阿哲說：「重新整理實體化檢視，讓週報納入補送的資料。」

```
REFRESH MATERIALIZED VIEW
```

```
SELECT store,total,missing_days,median_day
FROM weekly_demo.weekly
WHERE store='台北店' AND week_start=DATE '2027-01-04';
```

老周說：「再查一次台北店第二週，確認重新整理後的結果。」

```
 store  | total | missing_days | median_day 
--------+-------+--------------+------------
 台北店 |  1140 |            0 |        160
(1 row)
```

淑芬說：「重新整理後，台北店第二週變成 1140 元，未回報天數是 0，中位數是 160 元。」

## 第五階段：計算累計與移動平均

相關文章：[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)

```
WITH calculated AS (
 SELECT day,amount,
 sum(amount) OVER (
  PARTITION BY week_start ORDER BY day
  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
 ) AS week_running,
 round(avg(amount) OVER (
  ORDER BY day
  RANGE BETWEEN INTERVAL '2 days' PRECEDING AND CURRENT ROW
 ),1) AS avg_3days
 FROM weekly_demo.daily
 WHERE store='台北店'
)
SELECT *
FROM calculated
WHERE day BETWEEN DATE '2027-01-02' AND DATE '2027-01-06'
ORDER BY day;
```

阿哲說：「計算台北店每週累計，以及包含當天和前兩天的三日平均。顯示 1 月 2 日到 6 日，方便看跨週時的變化。」

```
    day     | amount | week_running | avg_3days 
------------+--------+--------------+-----------
 2027-01-02 |    200 |          700 |     160.0
 2027-01-03 |    180 |          880 |     170.0
 2027-01-04 |    120 |          120 |     166.7
 2027-01-05 |    140 |          260 |     146.7
 2027-01-06 |    160 |          420 |     140.0
(5 rows)
```

老周說：「累計到 1 月 3 日是 880 元，1 月 4 日開始新的一週，累計從當天的 120 元重新計算。三日平均則跨越兩週：1 月 4 日是 200、180、120 元的平均，約 166.7 元。」

```
WITH original AS (
 SELECT day,
 avg(amount) OVER (
  ORDER BY day
  ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
 ) AS last_3_rows,
 avg(amount) OVER (
  ORDER BY day
  RANGE BETWEEN INTERVAL '2 days' PRECEDING AND CURRENT ROW
 ) AS last_3_days
 FROM weekly_demo.sales
 WHERE store='台北店'
), filled AS (
 SELECT day,
 avg(amount) OVER (
  ORDER BY day
  RANGE BETWEEN INTERVAL '2 days' PRECEDING AND CURRENT ROW
 ) AS avg_filled
 FROM weekly_demo.daily
 WHERE store='台北店'
)
SELECT day,round(last_3_rows,1) AS last_3_rows,
 round(last_3_days,1) AS last_3_days,
 round(avg_filled,1) AS avg_filled
FROM original JOIN filled USING (day)
WHERE day=DATE '2026-12-31';
```

淑芬說：「用 12 月 31 日比較三種平均：直接從匯入資料取最近三筆、取最近三天已有的資料，以及使用補零後的最近三天。」

```
    day     | last_3_rows | last_3_days | avg_filled 
------------+-------------+-------------+------------
 2026-12-31 |       123.3 |       135.0 |       90.0
(1 row)
```

阿哲說：「最近三筆包含 12 月 28、29、31 日，平均 123.3 元。最近三天只找到 29 日和 31 日兩筆，平均 135 元。把 30 日補成零之後，平均是 90 元。這個演練的每日資料都先補齊日期，再計算累計和移動平均。」

## 第六階段：比較前後週並排名

相關文章：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[綜合演練八：供應商價格調整與成本比較](/posts/pg-178-integrated-supplier-price-changes/)、[找出還沒填的空值](/posts/pg-17-null/)

```
SELECT week_start,store,total,
 lag(total) OVER (
   PARTITION BY store ORDER BY week_start
 ) AS previous_total,
 round(100.0 * (
   total-lag(total) OVER (PARTITION BY store ORDER BY week_start)
 ) / nullif(lag(total) OVER (
   PARTITION BY store ORDER BY week_start),0),1) AS change_pct,
 rank() OVER (PARTITION BY week_start ORDER BY total DESC) AS rank
FROM weekly_demo.weekly
ORDER BY week_start,rank;
```

老周說：「用 LAG 比較每家門市和前一週的營業額，並計算每週門市排名。」

```
 week_start | store  | total | previous_total | change_pct | rank 
------------+--------+-------+----------------+------------+------
 2026-12-28 | 台北店 |   880 |                |            |    1
 2026-12-28 | 台中店 |   600 |                |            |    2
 2026-12-28 | 高雄店 |   500 |                |            |    3
 2027-01-04 | 台北店 |  1140 |            880 |       29.5 |    1
 2027-01-04 | 高雄店 |   800 |            500 |       60.0 |    2
 2027-01-04 | 台中店 |   530 |            600 |      -11.7 |    3
(6 rows)
```

淑芬說：「第一週沒有前一週資料，所以前週營業額和變化率是空值。第二週台北店增加 29.5%，高雄店增加 60.0%，從第三名升到第二名；台中店減少 11.7%。」

## 第七階段：轉成橫向週報並匯出

相關文章：[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)

```
COPY (
 SELECT store,
 sum(total) FILTER (WHERE week_start=DATE '2026-12-28')
   AS week_2026_53,
 sum(total) FILTER (WHERE week_start=DATE '2027-01-04')
   AS week_2027_01,
 sum(total) AS two_week_total
 FROM weekly_demo.weekly
 GROUP BY store
 ORDER BY two_week_total DESC,store
) TO STDOUT WITH (FORMAT csv, HEADER);
```

阿哲說：「把兩週營業額轉成每家門市一列，並以 CSV 匯出。」

```
store,week_2026_53,week_2027_01,two_week_total
台北店,880,1140,2020
高雄店,500,800,1300
台中店,600,530,1130
```

老周說：「CSV 每家門市一列，依兩週總額排序。台北店 2020 元、高雄店 1300 元、台中店 1130 元。」

## 第八階段：退回交易並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

淑芬說：「演練結束，退回整個交易。」

```
ROLLBACK
```

```
SELECT to_regnamespace('weekly_demo') IS NULL AS demo_removed;
```

阿哲說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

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

## 演練回顧

老周說：「這次匯出的週報已經納入台北店補送的 180 元。第二週高雄店成長最多，台中店則比前一週下降。」

淑芬說：「補齊日期後，每天都有一列，也保留了哪些日子沒有回報。修改原始資料後，要重新整理實體化檢視，週報才會更新。」

阿哲說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十五篇終端機畫面：綜合演練九：門市營業額週報](/images/posts/pg-179-integrated-weekly-store-sales/terminal.png)
