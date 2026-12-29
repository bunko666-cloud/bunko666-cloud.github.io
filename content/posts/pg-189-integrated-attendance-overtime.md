---
title: "綜合演練十九：門市員工出勤與加班結算"
date: 2026-12-29T10:32:49+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "出勤", "INTERVAL", "GROUPING SETS", "VIEW"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入員工打卡紀錄，找出漏打卡和跨夜班次，合併重疊時段並扣除休息時間，依營業日曆分類正常、加班與假日工時，再產生月報並核對薪資。演練結束後退回整個交易。"
---

上一篇：[綜合演練十八：配送訂單分派](/posts/pg-188-integrated-delivery-dispatch/)

# 綜合演練十九：門市員工出勤與加班結算

淑芬說：「月底要整理門市員工的出勤，夜班會跨過午夜，有時也會漏打卡，我們需要先檢查資料再計算薪資。」

阿哲說：「這次使用十一月和十二月的一小部分示範資料，從匯入打卡一路做到薪資核對。」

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

## 第一階段：匯入打卡紀錄與營業日曆

相關文章：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用產生欄位依其他欄位算出一欄](/posts/pg-47-generated/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
BEGIN;
```

阿哲說：「開始一個交易，這次出勤結算演練最後會全部退回。」

```
BEGIN
```

```
CREATE SCHEMA att;
```

老周說：「建立出勤演練用的 att 結構描述。」

```
CREATE SCHEMA
```

```
CREATE TABLE att.staff (
 emp text PRIMARY KEY,
 store text NOT NULL,
 hourly numeric(8,2) NOT NULL CHECK (hourly>0)
);
```

淑芬說：「建立員工資料，保存門市和每小時工資。」

```
CREATE TABLE
```

```
INSERT INTO att.staff VALUES
 ('E1','台北',200),('E2','台北',220),
 ('E3','台中',200);
```

阿哲說：「加入三位員工，E1、E2 在台北，E3 在台中。」

```
INSERT 0 3
```

```
CREATE TABLE att.calendar (
 day date PRIMARY KEY,
 kind text NOT NULL CHECK (kind IN ('工作日','假日'))
);
```

老周說：「建立營業日曆，明確標示工作日和假日。」

```
CREATE TABLE
```

```
INSERT INTO att.calendar VALUES
 ('2026-11-29','假日'),
 ('2026-11-30','工作日'),
 ('2026-12-01','工作日'),
 ('2026-12-02','假日');
```

淑芬說：「放入演練用的四天日期。12 月 2 日在這份示範日曆中列為門市假日。」

```
INSERT 0 4
```

```
CREATE TABLE att.punches (
 id integer PRIMARY KEY,
 emp text NOT NULL REFERENCES att.staff,
 clock_in timestamp,
 clock_out timestamp,
 break_min integer NOT NULL CHECK (break_min>=0),
 work_day date GENERATED ALWAYS AS (clock_in::date) STORED,
 CHECK (clock_out IS NULL OR clock_in IS NULL
        OR clock_out>clock_in)
);
```

阿哲說：「建立打卡表，時間使用台灣當地時間，工作日由上班打卡時間自動產生。」

```
CREATE TABLE
```

```
CREATE TEMP TABLE punch_in (
 id integer,
 emp text,
 clock_in timestamp,
 clock_out timestamp,
 break_min integer
);
```

老周說：「建立暫存表接收打卡檔。」

```
CREATE TABLE
```

```
\copy punch_in FROM '匯入/打卡.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入打卡檔，空白的打卡時間會存成 NULL。」

```
COPY 10
```

阿哲說：「匯入了 10 筆打卡紀錄。」

```
INSERT INTO att.punches
 (id,emp,clock_in,clock_out,break_min)
SELECT id,emp,clock_in,clock_out,break_min
FROM punch_in;
```

老周說：「把打卡資料轉入正式資料表，同時讓資料庫產生工作日。」

```
INSERT 0 10
```

## 第二階段：檢查漏打卡與跨夜班次

相關文章：[找出還沒填的空值](/posts/pg-17-null/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[用多重範圍把幾段不連續的範圍放在一起](/posts/pg-58-multirange/)、[用 range_intersect_agg 找出多份合約的共同期間](/posts/pg-140-range-intersect-agg/)

```
SELECT id,emp,
 to_char(clock_in,'MM-DD HH24:MI') AS clock_in,
 to_char(clock_out,'MM-DD HH24:MI') AS clock_out,
 CASE
  WHEN clock_in IS NULL THEN '缺少上班打卡'
  ELSE '缺少下班打卡'
 END AS issue
FROM att.punches
WHERE clock_in IS NULL OR clock_out IS NULL
ORDER BY id;
```

淑芬說：「找出缺少上班或下班打卡的紀錄。」

```
 id | emp |  clock_in   |  clock_out  |    issue     
----+-----+-------------+-------------+--------------
  5 | E2  | 12-01 12:00 |             | 缺少下班打卡
  7 | E3  |             | 12-01 18:00 | 缺少上班打卡
(2 rows)
```

阿哲說：「第 5 筆缺少下班打卡，第 7 筆缺少上班打卡。」

```
UPDATE att.punches
SET clock_out='2026-12-01 18:00'
WHERE id=5 AND clock_out IS NULL
RETURNING id,emp,clock_in,clock_out;
```

老周說：「依已確認的紀錄補上第 5 筆的下班時間。第 7 筆尚未確認，先保留缺漏。」

```
 id | emp |      clock_in       |      clock_out      
----+-----+---------------------+---------------------
  5 | E2  | 2026-12-01 12:00:00 | 2026-12-01 18:00:00
(1 row)

UPDATE 1
```

淑芬說：「E2 第 5 筆補上下班時間 12 月 1 日 18:00。」

```
SELECT id,emp,work_day,
 justify_hours(clock_out-clock_in) AS elapsed
FROM att.punches
WHERE clock_out::date>clock_in::date
ORDER BY id;
```

阿哲說：「找出跨過午夜的班次。這次演練把整個夜班歸在開始上班的日期和月份。」

```
 id | emp |  work_day  | elapsed  
----+-----+------------+----------
  4 | E2  | 2026-11-30 | 11:10:00
(1 row)
```

老周說：「E2 從 11 月 30 日 22:00 工作到隔天 09:10，共 11 小時 10 分鐘，歸在 11 月 30 日。」

```
SELECT id,emp,
 to_char(clock_in,'HH24:MI') AS start_at,
 to_char(clock_out,'HH24:MI') AS end_at
FROM att.punches
WHERE emp='E1' AND work_day='2026-11-30'
ORDER BY id;
```

淑芬說：「檢查 E1 在 11 月 30 日的打卡，找出重疊的時段。」

```
 id | emp | start_at | end_at 
----+-----+----------+--------
  2 | E1  | 09:00    | 18:05
 10 | E1  | 17:30    | 18:05
(2 rows)
```

阿哲說：「第 10 筆是 17:30 到 18:05，包含在第 2 筆的 09:00 到 18:05 之間，不能重複計算工時。」

```
CREATE TEMP TABLE merged AS
SELECT emp,work_day,
 range_agg(tsrange(clock_in,clock_out,'[)')) AS periods
FROM att.punches
WHERE clock_in IS NOT NULL
  AND clock_out IS NOT NULL
GROUP BY emp,work_day;
```

老周說：「依員工和工作日合併完整的打卡時段。重疊的時段只計算一次。」

```
SELECT 8
```

淑芬說：「完整的打卡紀錄合併成 8 個員工與工作日的組合，缺少上班打卡的第 7 筆沒有納入。」

```
SELECT emp,work_day,periods
FROM merged
WHERE emp='E1'
ORDER BY work_day;
```

阿哲說：「查看 E1 合併後的時段。」

```
 emp |  work_day  |                     periods                     
-----+------------+-------------------------------------------------
 E1  | 2026-11-29 | {["2026-11-29 10:00:00","2026-11-29 15:08:00")}
 E1  | 2026-11-30 | {["2026-11-30 09:00:00","2026-11-30 18:05:00")}
 E1  | 2026-12-01 | {["2026-12-01 08:00:00","2026-12-01 19:20:00")}
(3 rows)
```

老周說：「E1 在 11 月 30 日合併後只有 09:00 到 18:05 這一段。」

## 第三階段：計算每日工時與休息時間

相關文章：[用 age 和 INTERVAL 計算合約期間與月底日期](/posts/pg-129-interval-age/)、[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[比較 numeric 和浮點數的捨入與轉型結果](/posts/pg-130-numeric-rounding/)

```
CREATE TEMP TABLE daily AS
WITH elapsed AS (
 SELECT m.emp,m.work_day,
        sum(upper(p.r)-lower(p.r)) AS duration
 FROM merged AS m
 CROSS JOIN LATERAL unnest(m.periods) AS p(r)
 GROUP BY m.emp,m.work_day
), breaks AS (
 SELECT emp,work_day,sum(break_min) AS break_min
 FROM att.punches
 WHERE clock_in IS NOT NULL AND clock_out IS NOT NULL
 GROUP BY emp,work_day
), net AS (
 SELECT e.emp,e.work_day,e.duration,b.break_min,
        extract(epoch FROM e.duration)/60
          - b.break_min AS net_min
 FROM elapsed AS e
 JOIN breaks AS b USING (emp,work_day)
)
SELECT emp,work_day,duration,break_min,net_min,
 (round(net_min/15)*15)::numeric(8,2) AS paid_min
FROM net;
```

淑芬說：「扣除休息時間，再把每天的工時四捨五入到 15 分鐘。這是本篇演練的計算規則。」

```
SELECT 8
```

```
SELECT emp,
 to_char(work_day,'MM-DD') AS day,
 justify_hours(duration) AS elapsed,
 break_min,
 net_min::numeric(8,2) AS net_min,
 (paid_min/60)::numeric(6,2) AS paid_hours
FROM daily
ORDER BY emp,work_day;
```

阿哲說：「查看每位員工每天扣除休息前後的時間。」

```
 emp |  day  | elapsed  | break_min | net_min | paid_hours 
-----+-------+----------+-----------+---------+------------
 E1  | 11-29 | 05:08:00 |        30 |  278.00 |       4.75
 E1  | 11-30 | 09:05:00 |        60 |  485.00 |       8.00
 E1  | 12-01 | 11:20:00 |        60 |  620.00 |      10.25
 E2  | 11-30 | 11:10:00 |        60 |  610.00 |      10.25
 E2  | 12-01 | 06:00:00 |        60 |  300.00 |       5.00
 E2  | 12-02 | 05:20:00 |        30 |  290.00 |       4.75
 E3  | 11-30 | 09:07:00 |        60 |  487.00 |       8.00
 E3  | 12-02 | 04:07:00 |         0 |  247.00 |       4.00
(8 rows)
```

老周說：「例如 E1 在 12 月 1 日扣除休息後是 620 分鐘，四捨五入為 615 分鐘，也就是 10.25 小時。」

下面是實際在終端機跑過的畫面，第一部分是匯入打卡、檢查異常和計算每日工時。

![第二百零五篇終端機畫面：綜合演練十九：門市員工出勤與加班結算（第一至第三階段）](/images/posts/pg-189-integrated-attendance-overtime/terminal-1.png)

## 第四階段：依營業日曆分類正常、加班與假日工時

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)

```
CREATE TABLE att.classified AS
SELECT d.emp,
 to_char(d.work_day,'YYYY-MM') AS month,
 d.work_day,s.store,
 (CASE WHEN c.kind='工作日'
   THEN least(d.paid_min/60,8)
   ELSE 0 END)::numeric(6,2) AS regular_h,
 (CASE WHEN c.kind='工作日'
   THEN greatest(d.paid_min/60-8,0)
   ELSE 0 END)::numeric(6,2) AS overtime_h,
 (CASE WHEN c.kind='假日'
   THEN d.paid_min/60
   ELSE 0 END)::numeric(6,2) AS holiday_h,
 s.hourly,c.kind
FROM daily AS d
JOIN att.staff AS s USING (emp)
LEFT JOIN att.calendar AS c
 ON c.day=d.work_day;
```

淑芬說：「對照營業日曆分類工時。工作日前 8 小時算正常工時，超過的部分算加班；假日全部算假日工時。」

```
SELECT 8
```

```
SELECT count(*) AS unknown_calendar
FROM att.classified
WHERE kind IS NULL;
```

阿哲說：「確認每筆完整出勤的日期都在日曆中。」

```
 unknown_calendar 
------------------
                0
(1 row)
```

老周說：「結果是 0，沒有日期未登記在日曆中。」

```
SELECT emp,to_char(work_day,'MM-DD') AS day,
 regular_h,overtime_h,holiday_h
FROM att.classified
ORDER BY emp,work_day;
```

淑芬說：「列出每天的三類工時。」

```
 emp |  day  | regular_h | overtime_h | holiday_h 
-----+-------+-----------+------------+-----------
 E1  | 11-29 |      0.00 |       0.00 |      4.75
 E1  | 11-30 |      8.00 |       0.00 |      0.00
 E1  | 12-01 |      8.00 |       2.25 |      0.00
 E2  | 11-30 |      8.00 |       2.25 |      0.00
 E2  | 12-01 |      5.00 |       0.00 |      0.00
 E2  | 12-02 |      0.00 |       0.00 |      4.75
 E3  | 11-30 |      8.00 |       0.00 |      0.00
 E3  | 12-02 |      0.00 |       0.00 |      4.00
(8 rows)
```

阿哲說：「E1 的 12 月 1 日有 8 小時正常工時和 2.25 小時加班。E2 跨到 12 月的夜班，依開始日期歸在 11 月 30 日，整班按工作日計算。」

```
CREATE TEMP VIEW pay AS
SELECT *,
 round(hourly*(regular_h
       + overtime_h*1.5
       + holiday_h*2),2) AS amount
FROM att.classified;
```

老周說：「計算示範薪資：正常工時按原時薪，加班乘以 1.5，假日乘以 2。這些倍率只用來示範，實際計算要依適用的規定。」

```
CREATE VIEW
```

## 第五階段：產生月報並核對薪資

相關文章：[用 GROUPING SETS 指定要看的小計](/posts/pg-108-grouping-sets/)、[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)、[綜合演練四：月底供應商帳單對帳](/posts/pg-174-integrated-supplier-reconciliation/)、[比較 numeric 和浮點數的捨入與轉型結果](/posts/pg-130-numeric-rounding/)

```
SELECT
 CASE WHEN grouping(month)=1 THEN '全部'
      ELSE month END AS month,
 CASE WHEN grouping(emp)=1 THEN '合計'
      ELSE emp END AS emp,
 sum(regular_h) AS regular_h,
 sum(overtime_h) AS overtime_h,
 sum(holiday_h) AS holiday_h,
 sum(amount) AS amount
FROM pay
GROUP BY GROUPING SETS ((month,emp),(month),())
ORDER BY grouping(month),month,
         grouping(emp),emp;
```

淑芬說：「用 GROUPING SETS 同時產生每月每位員工的報表、每月小計和全部總計。」

```
  month  | emp  | regular_h | overtime_h | holiday_h |  amount  
---------+------+-----------+------------+-----------+----------
 2026-11 | E1   |      8.00 |       0.00 |      4.75 |  3500.00
 2026-11 | E2   |      8.00 |       2.25 |      0.00 |  2502.50
 2026-11 | E3   |      8.00 |       0.00 |      0.00 |  1600.00
 2026-11 | 合計 |     24.00 |       2.25 |      4.75 |  7602.50
 2026-12 | E1   |      8.00 |       2.25 |      0.00 |  2275.00
 2026-12 | E2   |      5.00 |       0.00 |      4.75 |  3190.00
 2026-12 | E3   |      0.00 |       0.00 |      4.00 |  1600.00
 2026-12 | 合計 |     13.00 |       2.25 |      8.75 |  7065.00
 全部    | 合計 |     37.00 |       4.50 |     13.50 | 14667.50
(9 rows)
```

阿哲說：「11 月合計 7602.50 元，12 月合計 7065.00 元，兩個月總計 14667.50 元。E2 的跨月夜班也計入 11 月。」

```
SELECT month,
 justify_hours(
   sum(regular_h+overtime_h+holiday_h)
   * interval '1 hour'
 ) AS total_time
FROM att.classified
GROUP BY month
ORDER BY month;
```

老周說：「把每月所有員工的計薪工時加總，用 justify_hours 將滿 24 小時的部分轉成天數。」

```
  month  |   total_time   
---------+----------------
 2026-11 | 1 day 07:00:00
 2026-12 | 1 day
(2 rows)
```

淑芬說：「11 月總工時是 1 天又 7 小時，也就是 31 小時；12 月總工時是 24 小時，顯示為 1 天。」

```
CREATE TABLE att.expected (
 month text NOT NULL,
 emp text NOT NULL REFERENCES att.staff,
 expected numeric(10,2) NOT NULL,
 PRIMARY KEY(month,emp)
);
```

阿哲說：「建立預期薪資表，接收會計提供的核對資料。」

```
CREATE TABLE
```

```
\copy att.expected FROM '匯入/預期.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入預期薪資。」

```
COPY 5
```

淑芬說：「匯入了 5 筆預期薪資。」

```
WITH actual AS (
 SELECT month,emp,sum(amount) AS amount
 FROM pay
 GROUP BY month,emp
)
SELECT month,
 emp,
 a.amount,e.expected,
 a.amount-e.expected AS diff,
 CASE
  WHEN a.emp IS NULL THEN '缺少出勤計算'
  WHEN e.emp IS NULL THEN '缺少預期薪資'
  WHEN a.amount!=e.expected THEN '金額不符'
  ELSE '相符'
 END AS result
FROM actual AS a
FULL JOIN att.expected AS e
 USING (month,emp)
ORDER BY 1,2;
```

阿哲說：「用 FULL JOIN 比對計算薪資和預期薪資，任何一邊缺少資料都會列出來。」

```
  month  | emp | amount  | expected | diff  |    result    
---------+-----+---------+----------+-------+--------------
 2026-11 | E1  | 3500.00 |  3500.00 |  0.00 | 相符
 2026-11 | E2  | 2502.50 |  2502.50 |  0.00 | 相符
 2026-11 | E3  | 1600.00 |  1600.00 |  0.00 | 相符
 2026-12 | E1  | 2275.00 |  2200.00 | 75.00 | 金額不符
 2026-12 | E2  | 3190.00 |  3190.00 |  0.00 | 相符
 2026-12 | E3  | 1600.00 |          |       | 缺少預期薪資
(6 rows)
```

老周說：「12 月 E1 算出 2275.00 元，比預期多 75.00 元。12 月 E3 缺少預期薪資，另外 4 筆相符。」

```
SELECT s.store,p.id,p.emp,
 CASE WHEN p.clock_in IS NULL
      THEN '缺少上班打卡'
      ELSE '缺少下班打卡'
 END AS pending
FROM att.punches AS p
JOIN att.staff AS s USING (emp)
WHERE p.clock_in IS NULL OR p.clock_out IS NULL
ORDER BY p.id;
```

淑芬說：「結算前再次列出尚未補齊的打卡，避免只看金額就核發薪資。」

```
 store | id | emp |   pending    
-------+----+-----+--------------
 台中  |  7 | E3  | 缺少上班打卡
(1 row)
```

阿哲說：「台中 E3 的第 7 筆仍缺少上班打卡，補齊後要重新計算，才能核發薪資。」

## 第六階段：提供門市工時檢視並退回演練

相關文章：[把常看的查詢存成檢視](/posts/pg-10-view/)、[用 security_barrier 讓檢視先套用自己的條件](/posts/pg-133-security-barrier/)、[用角色和權限限制誰能讀寫資料表](/posts/pg-64-privileges/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
CREATE VIEW att.taipei_attendance
WITH (security_barrier=true) AS
SELECT month,emp,
 sum(regular_h) AS regular_h,
 sum(overtime_h) AS overtime_h,
 sum(holiday_h) AS holiday_h
FROM att.classified
WHERE store='台北'
GROUP BY month,emp;
```

老周說：「建立台北門市的工時檢視，不顯示薪資，並啟用 security_barrier。」

```
CREATE VIEW
```

```
SELECT *
FROM att.taipei_attendance
ORDER BY month,emp;
```

淑芬說：「查看台北門市的工時檢視。實際交付使用時，只給門市這個檢視的讀取權限，不給底層資料表的權限。」

```
  month  | emp | regular_h | overtime_h | holiday_h 
---------+-----+-----------+------------+-----------
 2026-11 | E1  |      8.00 |       0.00 |      4.75
 2026-11 | E2  |      8.00 |       2.25 |      0.00
 2026-12 | E1  |      8.00 |       2.25 |      0.00
 2026-12 | E2  |      5.00 |       0.00 |      4.75
(4 rows)
```

阿哲說：「檢視只顯示台北門市 E1、E2 的工時，沒有台中員工，也沒有薪資。」

老周說：「security_barrier 會避免使用者另外加上的查詢條件，比檢視本身的條件更早被執行，減少資料經由條件洩漏的機會。」

```
ROLLBACK;
```

淑芬說：「演練結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('att') IS NULL AS demo_removed;
```

老周說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，att 已經移除。」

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

阿哲說：「漏打卡和重疊打卡都檢查過了，薪資核對也找出了 75 元的差異和缺少預期薪資的一筆。」

老周說：「示範資料中的休息、捨入和薪資倍率只是演練設定，套用到實際結算前要依門市採用的規定調整。」

淑芬說：「今天的演練資料已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是工時分類、月報、薪資核對和門市檢視。

![第二百零五篇終端機畫面：綜合演練十九：門市員工出勤與加班結算（第四至第六階段）](/images/posts/pg-189-integrated-attendance-overtime/terminal-2.png)
