---
title: "綜合演練二十八：供應商訂單的營業日交貨追蹤"
date: 2026-12-29T11:13:56+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "營業日", "藍鵲", "供應商訂單"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入並清理跨年的供應商訂單，比較直接加減日期與藍鵲計算的營業日交貨期限，再登錄到貨資料，計算逾期營業日並產生供應商交貨報表。"
---

上一篇：[綜合演練二十七：門市每日銷售的直轉橫統計](/posts/pg-197-integrated-store-daily-sales-pivot/)

# 綜合演練二十八：供應商訂單的營業日交貨追蹤

淑芬說：「年底供應商送來一批訂單，合約寫的是下單後幾個營業日內交貨。我想把訂單整理好，追蹤到貨情況，最後做出供應商交貨報表。」

阿哲說：「整條流程先匯入並清理訂單，再計算並保存交貨期限，接著匯入到貨資料計算逾期，最後用同一份追蹤資料產生供應商彙總和催貨清單。」

老周說：「這批訂單跨越 2026 年底和 2027 年初，週末和假日都會影響結果。整個演練在同一個交易中進行，結束時退回。」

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

老周說：「後面計算交貨期限時會用到一個擴充，平常連線的身分不能建立擴充，所以這次用 postgres 進入資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。」

## 第一階段：匯入並清理供應商訂單

相關文章：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[找出還沒填的空值](/posts/pg-17-null/)、[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
BEGIN;
```

阿哲說：「開始交易，最後會退回這次建立的資料。」

```
BEGIN
```

```
CREATE SCHEMA so;
```

```
CREATE SCHEMA
```

```
CREATE TEMP TABLE order_in (
 id text,supplier text,
 ordered text,lead_days text
);
```

老周說：「先把 CSV 匯入文字欄位的暫存表，原始內容保留下來檢查。」

```
CREATE TABLE
```

```
\copy order_in FROM '匯入/年底供應商訂單.csv' WITH (FORMAT csv, HEADER)
```

```
COPY 8
```

```
SELECT id,'['||supplier||']' AS supplier,
 ordered,lead_days
FROM order_in
ORDER BY id::integer,supplier;
```

淑芬說：「用方括號標出供應商名稱，方便看見前後的空白。」

```
 id |   supplier   |  ordered   | lead_days 
----+--------------+------------+-----------
 1  | [ 山嵐茶行 ] | 2026-12-21 | 2
 2  | [青山紙品]   | 2026-12-24 | 2
 2  | [青山紙品]   | 2026-12-24 | 2
 3  | [港口杯行]   | 2026-12-30 | 3
 4  | [山嵐茶行]   | 2026-12-26 | 2
 5  | [青山紙品]   | 2026-12-31 | 3
 6  | [港口杯行]   | 2027-01-04 | 3
 7  | [山嵐茶行]   |            | 2
(8 rows)
```

阿哲說：「共 8 列，訂單 2 重複傳了一次，訂單 1 的山嵐茶行前後有空白，訂單 7 沒有下單日期。這份訂單和後面的到貨資料都是示範資料。」

```
SELECT id,supplier,ordered
FROM order_in
WHERE ordered IS NULL
   OR btrim(ordered)='';
```

老周說：「把缺少下單日期的訂單找出來，留給採購人員補件，不放進正式計算。」

```
 id | supplier | ordered 
----+----------+---------
 7  | 山嵐茶行 | 
(1 row)
```

淑芬說：「訂單 7 留在暫存表，等補上下單日期再處理。」

```
CREATE TABLE so.orders (
 id integer PRIMARY KEY,
 supplier text NOT NULL,
 ordered date NOT NULL,
 lead_days integer NOT NULL CHECK (lead_days>0),
 due date,
 delivered date,
 CHECK (delivered IS NULL OR delivered>=ordered)
);
```

```
CREATE TABLE
```

```
INSERT INTO so.orders(id,supplier,ordered,lead_days)
SELECT DISTINCT id::integer,btrim(supplier),
 ordered::date,lead_days::integer
FROM order_in
WHERE ordered IS NOT NULL
  AND btrim(ordered)<>'';
```

阿哲說：「去掉供應商名稱前後的空白，轉換型別，再用 DISTINCT 去掉完全相同的重複訂單。」

```
INSERT 0 6
```

老周說：「寫入 6 筆訂單，加上暫存的 1 筆缺件和去掉的 1 筆重複，剛好是原本的 8 列。這次的重複資料內容完全相同，所以可以用 DISTINCT 去除。」

## 第二階段：先看直接加減日期的結果

相關文章：[看今天的日期，再算相差幾天](/posts/pg-21-date/)、[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)

```
SELECT id,ordered,lead_days,
 ordered+lead_days AS plus_days,
 (ARRAY['','一','二','三','四','五','六','日'])
 [extract(isodow FROM ordered+lead_days)::integer+1]
   AS weekday
FROM so.orders
ORDER BY id;
```

淑芬說：「合約約定從下單的隔天開始算營業日，跳過週末和假日，到期當天到貨算準時。先試試直接把交貨天數加到下單日期，看看那一天是星期幾。」

```
 id |  ordered   | lead_days | plus_days  | weekday 
----+------------+-----------+------------+---------
  1 | 2026-12-21 |         2 | 2026-12-23 | 三
  2 | 2026-12-24 |         2 | 2026-12-26 | 六
  3 | 2026-12-30 |         3 | 2027-01-02 | 六
  4 | 2026-12-26 |         2 | 2026-12-28 | 一
  5 | 2026-12-31 |         3 | 2027-01-03 | 日
  6 | 2027-01-04 |         3 | 2027-01-07 | 四
(6 rows)
```

阿哲說：「訂單 2 算成 12 月 26 日星期六，訂單 3 算成 2027 年 1 月 2 日星期六。訂單 5 則算成 1 月 3 日星期日。直接相加會把週末和假日一起算進去，不能當成營業日交貨期限。」

```
SELECT o.id,
 (SELECT min(x.dt)
  FROM (
   SELECT g::date AS dt,
    row_number() OVER (ORDER BY g) AS n
   FROM generate_series(o.ordered+1,
      o.ordered+30,INTERVAL '1 day') AS g
   WHERE extract(isodow FROM g)<6
  ) AS x
  WHERE x.n=o.lead_days
 ) AS weekday_due
FROM so.orders AS o
ORDER BY o.id;
```

老周說：「改用內建 SQL，逐日產生日期並排除週六、週日，再取第幾個平日。這裡先假設 30 天內一定找得到。」

```
 id | weekday_due 
----+-------------
  1 | 2026-12-23
  2 | 2026-12-28
  3 | 2027-01-04
  4 | 2026-12-29
  5 | 2027-01-05
  6 | 2027-01-07
(6 rows)
```

淑芬說：「訂單 2 變成 12 月 28 日，訂單 3 變成 2027 年 1 月 4 日，但仍然沒有排除假日。訂單 2 遇到 12 月 25 日行憲紀念日，訂單 3 遇到 1 月 1 日元旦。」

下面是實際在終端機跑過的畫面，記錄訂單的匯入、清理，以及使用內建 SQL 試算交貨日期的過程。

![第二百一十四篇終端機畫面：綜合演練二十八：供應商訂單的營業日交貨追蹤（前半段）](/images/posts/pg-198-integrated-supplier-business-day-delivery/terminal-1.png)

## 第三階段：用藍鵲計算並保存交貨期限

相關文章：[台灣藍鵲（lanque）× PG 19 實戰（一）：為什麼 SQL 寫營業日與 SLA 工時總是又慢又錯？](/posts/lanque01-pg19-business-calendar-sla-overview/)、[台灣藍鵲（lanque）× PG 19 實戰（二）：台灣連假、週六補班日與 O(1) 營業日曆設計](/posts/lanque02-pg19-tw-business-calendar/)、[把多個值放進一個陣列](/posts/pg-35-array/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)

```
CREATE EXTENSION lanque VERSION '0.2.0';
```

阿哲說：「每張報表都要自己列出日期、決定搜尋範圍、排除週末和假日，多份查詢很容易寫得不一致。藍鵲（lanque）就是為了把這些營業日曆規則做成共用函式而開發的，還能處理台灣的週六補班日。這次使用公開發布的 0.2.0 版。」

```
CREATE EXTENSION
```

```
CREATE TABLE so.calendar AS
SELECT
 lanque_tw_holidays(2026)
   || lanque_tw_holidays(2027) AS holidays,
 lanque_tw_makeup_days(2026)
   || lanque_tw_makeup_days(2027) AS makeups;
```

老周說：「藍鵲的營業日函式不會自動套用台灣假日，要明確傳入假日和補班日陣列；省略時分別視為空陣列。這批訂單跨年，所以合併 2026 和 2027 兩年。」

```
SELECT 1
```

```
SELECT h AS holiday
FROM so.calendar AS c,
 unnest(c.holidays) AS h
WHERE h BETWEEN DATE '2026-12-21'
            AND DATE '2027-01-07'
ORDER BY h;
```

```
  holiday   
------------
 2026-12-25
 2027-01-01
(2 rows)
```

淑芬說：「這段期間有兩個內建假日：2026 年 12 月 25 日行憲紀念日，以及 2027 年 1 月 1 日元旦。兩天都是台灣政府行政機關辦公日曆上的實際假日，不是為示範虛構的；2026 和 2027 年的內建補班日都是空的。」

```
UPDATE so.orders AS o
SET due=lanque_add_business_days(
 o.ordered,o.lead_days,c.holidays,c.makeups)
FROM so.calendar AS c;
```

阿哲說：「用藍鵲算好每張訂單的交貨期限並保存。後來登錄到貨和製作報表時，都使用同一個期限。」

```
UPDATE 6
```

```
SELECT o.id,o.ordered,
 o.ordered+o.lead_days AS plus_days,
 o.due,
 o.due=(
  SELECT min(x.dt)
  FROM (
   SELECT g::date AS dt,
    row_number() OVER (ORDER BY g) AS n
   FROM generate_series(o.ordered+1,
      o.ordered+30,INTERVAL '1 day') AS g
   WHERE extract(isodow FROM g)<6
     AND g::date<>ALL(c.holidays)
  ) AS x
  WHERE x.n=o.lead_days
 ) AS same
FROM so.orders AS o
CROSS JOIN so.calendar AS c
ORDER BY o.id;
```

老周說：「對照直接加日期的結果，並用內建 SQL 補上假日條件，逐筆核對藍鵲的結果。這次的期間沒有補班日，所以內建 SQL 只需排除週末和假日。」

```
 id |  ordered   | plus_days  |    due     | same 
----+------------+------------+------------+------
  1 | 2026-12-21 | 2026-12-23 | 2026-12-23 | t
  2 | 2026-12-24 | 2026-12-26 | 2026-12-29 | t
  3 | 2026-12-30 | 2027-01-02 | 2027-01-05 | t
  4 | 2026-12-26 | 2026-12-28 | 2026-12-29 | t
  5 | 2026-12-31 | 2027-01-03 | 2027-01-06 | t
  6 | 2027-01-04 | 2027-01-07 | 2027-01-07 | t
(6 rows)
```

淑芬說：「六筆訂單的 same 都是 t。訂單 2 的期限是 12 月 29 日，訂單 3 是 2027 年 1 月 5 日。補齊條件的內建 SQL 也能算對，只是藍鵲把同一套規則收成一個函式，後面計算逾期時也能沿用。」

## 第四階段：匯入到貨資料並計算逾期

相關文章：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[台灣藍鵲（lanque）× PG 19 實戰（二）：台灣連假、週六補班日與 O(1) 營業日曆設計](/posts/lanque02-pg19-tw-business-calendar/)

```
CREATE TEMP TABLE delivery_in (
 id integer PRIMARY KEY,
 delivered date NOT NULL
);
```

阿哲說：「期限保存後，再匯入倉庫回報的到貨資料。」

```
CREATE TABLE
```

```
\copy delivery_in FROM '匯入/年底供應商到貨.csv' WITH (FORMAT csv, HEADER)
```

```
COPY 4
```

```
UPDATE so.orders AS o
SET delivered=d.delivered
FROM delivery_in AS d
WHERE o.id=d.id
RETURNING o.id,o.due,o.delivered;
```

```
 id |    due     | delivered  
----+------------+------------
  1 | 2026-12-23 | 2026-12-23
  2 | 2026-12-29 | 2026-12-29
  3 | 2027-01-05 | 2027-01-07
  4 | 2026-12-29 | 2027-01-05
(4 rows)

UPDATE 4
```

老周說：「更新了 4 筆到貨紀錄。訂單 5 和 6 沒有到貨資料，delivered 仍是 NULL。」

```
CREATE VIEW so.tracking AS
SELECT o.id,o.supplier,o.due,o.delivered,
 greatest(coalesce(o.delivered,
   DATE '2027-01-07')-o.due,0) AS late_days,
 CASE
  WHEN coalesce(o.delivered,DATE '2027-01-07')
       >o.due
  THEN lanque_business_days_between(
   o.due+1,
   coalesce(o.delivered,DATE '2027-01-07'),
   c.holidays,c.makeups)
  ELSE 0
 END AS late_biz,
 CASE
  WHEN o.delivered IS NOT NULL
   AND o.delivered<=o.due THEN '準時到貨'
  WHEN o.delivered IS NOT NULL THEN '逾期到貨'
  WHEN o.due<DATE '2027-01-07' THEN '逾期未到'
  ELSE '待到貨'
 END AS status
FROM so.orders AS o
CROSS JOIN so.calendar AS c;
```

淑芬說：「建立追蹤檢視，以示範的結算日 2027 年 1 月 7 日檢查尚未到貨的訂單。」

```
CREATE VIEW
```

```
SELECT lanque_business_days_between(
 DATE '2026-12-29',DATE '2027-01-05',
 holidays,makeups) AS including_due,
 lanque_business_days_between(
 DATE '2026-12-30',DATE '2027-01-05',
 holidays,makeups) AS after_due
FROM so.calendar;
```

阿哲說：「用訂單 4 確認逾期天數的算法：期限是 12 月 29 日，到貨是 1 月 5 日。」

```
 including_due | after_due 
---------------+-----------
             5 |         4
(1 row)
```

老周說：「從 12 月 29 日算到 1 月 5 日是 5 個營業日，因為 lanque_business_days_between 在這個版本中會把起訖兩天都算進去。從期限的隔天 12 月 30 日開始算，得到 4 個營業日，也就是 12 月 30 日、12 月 31 日、1 月 4 日和 1 月 5 日，追蹤檢視用的就是後一種算法。」

```
SELECT id,late_days,late_biz,status
FROM so.tracking
ORDER BY id;
```

```
 id | late_days | late_biz |  status  
----+-----------+----------+----------
  1 |         0 |        0 | 準時到貨
  2 |         0 |        0 | 準時到貨
  3 |         2 |        2 | 逾期到貨
  4 |         7 |        4 | 逾期到貨
  5 |         1 |        1 | 逾期未到
  6 |         0 |        0 | 待到貨
(6 rows)
```

淑芬說：「訂單 4 相差 7 個日曆天，實際逾期是 4 個營業日。訂單 2 在期限當天到貨，所以是準時；訂單 5 尚未到貨，截至結算日已逾期 1 個營業日。訂單 6 在結算日當天到期，仍列為待到貨。」

## 第五階段：產生供應商交貨報表

相關文章：[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)、[把常看的查詢存成檢視](/posts/pg-10-view/)

```
SELECT coalesce(supplier,'合計') AS supplier,
 count(*) AS orders,
 count(*) FILTER (WHERE status='準時到貨')
   AS on_time,
 count(*) FILTER (WHERE status IN
   ('逾期到貨','逾期未到'))
   AS late,
 sum(late_biz) AS late_biz
FROM so.tracking
GROUP BY ROLLUP (supplier)
ORDER BY grouping(supplier),supplier;
```

阿哲說：「最後依供應商彙總，並用 ROLLUP 加上合計。」

```
 supplier | orders | on_time | late | late_biz 
----------+--------+---------+------+----------
 山嵐茶行 |      2 |       1 |    1 |        4
 港口杯行 |      2 |       0 |    1 |        2
 青山紙品 |      2 |       1 |    1 |        1
 合計     |      6 |       2 |    3 |        7
(4 rows)
```

老周說：「六筆訂單中，兩筆準時到貨、三筆逾期，剩下一筆是港口杯行的待到貨訂單。山嵐茶行累計逾期 4 個營業日，是三家供應商中最多的。」

```
SELECT id,supplier,due,late_biz
FROM so.tracking
WHERE status='逾期未到'
ORDER BY due,id;
```

淑芬說：「再列出現在要催貨的訂單，已到貨的逾期訂單留給結算檢討。」

```
 id | supplier |    due     | late_biz 
----+----------+------------+----------
  5 | 青山紙品 | 2027-01-06 |        1
(1 row)
```

阿哲說：「只有訂單 5 需要催貨，青山紙品應在 2027 年 1 月 6 日交貨，目前逾期 1 個營業日。」

## 第六階段：退回演練並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

老周說：「演練結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「訂單、追蹤檢視、暫存表和這次啟用的藍鵲都已退回。」

```
SELECT
 to_regnamespace('so') IS NULL AS schema_removed,
 (SELECT count(*) FROM pg_extension
  WHERE extname='lanque') AS demo_extensions;
```

阿哲說：「確認示範結構描述和藍鵲擴充都已移除。」

```
 schema_removed | demo_extensions 
----------------+-----------------
 t              |               0
(1 row)
```

老周說：「schema_removed 是 t，demo_extensions 是 0。」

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

淑芬說：「訂單先清理再計算，缺件留在暫存表處理，重複的訂單不會重複計入報表。」

阿哲說：「交貨期限和逾期天數都使用藍鵲與同一份日曆，跨過週末、假日和年份時，計算規則保持一致。」

老周說：「同一份追蹤檢視同時提供供應商彙總和催貨清單。今天的示範資料已經退回，purchase 和 vendor 沒有改變。」

下面接著記錄使用藍鵲計算交貨期限、登錄到貨、產生報表和退回演練的過程。

![第二百一十四篇終端機畫面：綜合演練二十八：供應商訂單的營業日交貨追蹤（後半段）](/images/posts/pg-198-integrated-supplier-business-day-delivery/terminal-2.png)
