---
title: "綜合演練三：茶葉包裝、扣庫存與出貨安排"
date: 2026-12-29T09:24:46+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "gcd", "lcm", "FOR UPDATE", "工作天", "庫存"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "從收到茶葉出貨需求開始，計算包裝與禮盒、鎖定並扣減庫存、處理庫存不足，再依工作天計算出貨與到貨日期並產生報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練二：門市 JSON 銷售資料的日結](/posts/pg-172-integrated-json-daily-close/)

# 綜合演練三：茶葉包裝、扣庫存與出貨安排

淑芬說：「四家門市送來茶葉出貨需求，這些茶要裝成綠茶和紅茶搭配的禮盒。我們示範在 12 月 31 日安排跨年後的出貨。」

阿哲說：「這次先算好包裝數量，再扣減庫存。庫存不足的需求整筆保留，其餘需求安排在下一個工作天出貨。」

老周說：「這裡先假設門市同意把不足一個包裝單位的數量補足。整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：建立庫存並接收出貨需求

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)

```
CREATE SCHEMA ship_demo;
```

老周說：「建立獨立的 ship_demo 結構描述，安排這次茶葉出貨。」

```
CREATE SCHEMA
```

```
CREATE TABLE ship_demo.stock (
 supplier text NOT NULL,
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty >= 0),
 pack_a integer NOT NULL CHECK (pack_a > 0),
 pack_b integer NOT NULL CHECK (pack_b > 0),
 PRIMARY KEY (supplier, product)
);
```

淑芬說：「建立庫存表，CHECK 確保庫存不會變成負數。另外記錄兩種包裝每組的包數。」

```
CREATE TABLE
```

```
INSERT INTO ship_demo.stock VALUES
 ('山嵐茶行','綠茶',36,4,6),
 ('山嵐茶行','紅茶',40,3,6),
 ('溪谷茶行','綠茶',30,4,6),
 ('溪谷茶行','紅茶',24,3,6);
```

阿哲說：「放入兩家供應商的綠茶和紅茶庫存。綠茶要能分成每組 4 包或 6 包，紅茶要能分成每組 3 包或 6 包。」

```
INSERT 0 4
```

老周說：「回覆 INSERT 0 4。」

```
CREATE TABLE ship_demo.requests (
 id integer PRIMARY KEY,
 supplier text NOT NULL,
 store text NOT NULL,
 green integer NOT NULL CHECK (green > 0),
 black integer NOT NULL CHECK (black > 0),
 transit integer NOT NULL CHECK (transit > 0)
);
```

淑芬說：「建立出貨需求表，每筆是一家門市要訂的綠茶和紅茶，以及配送所需的工作天數。」

```
CREATE TABLE
```

```
INSERT INTO ship_demo.requests VALUES
 (1,'山嵐茶行','台北店',10,16,2),
 (2,'溪谷茶行','台中店',12,12,5),
 (3,'山嵐茶行','高雄店',12,30,2),
 (4,'山嵐茶行','台南店',6,12,1);
```

阿哲說：「收到四筆出貨需求。」

```
INSERT 0 4
```

老周說：「回覆 INSERT 0 4。」

## 第二階段：計算包裝與禮盒

相關文章：[用 gcd 和 lcm 計算禮包份數與包裝批量](/posts/pg-167-gcd-lcm-packaging/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)

```
CREATE TABLE ship_demo.packed AS
WITH lines AS (
 SELECT id, supplier, '綠茶'::text AS product, green AS requested
 FROM ship_demo.requests
 UNION ALL
 SELECT id, supplier, '紅茶', black
 FROM ship_demo.requests
), units AS (
 SELECT l.*, lcm(s.pack_a,s.pack_b) AS unit
 FROM lines l
 JOIN ship_demo.stock s USING (supplier, product)
)
SELECT id, supplier, product, requested, unit,
 ((requested + unit - 1) / unit) * unit AS shipped
FROM units;
```

淑芬說：「先把需求拆成兩種茶，再用 lcm 算出同時符合兩種包裝的最小單位，把需求量向上補成這個單位的倍數。」

```
SELECT 8
```

阿哲說：「四筆需求拆成八列，分別計算綠茶和紅茶。綠茶每 12 包、紅茶每 6 包是一個完整包裝單位。」

```
SELECT id, supplier, product, requested, unit, shipped
FROM ship_demo.packed
ORDER BY id, product;
```

老周說：「查看每筆需求轉換後的出貨量。」

```
 id | supplier | product | requested | unit | shipped 
----+----------+---------+-----------+------+---------
  1 | 山嵐茶行 | 紅茶    |        16 |    6 |      18
  1 | 山嵐茶行 | 綠茶    |        10 |   12 |      12
  2 | 溪谷茶行 | 紅茶    |        12 |    6 |      12
  2 | 溪谷茶行 | 綠茶    |        12 |   12 |      12
  3 | 山嵐茶行 | 紅茶    |        30 |    6 |      30
  3 | 山嵐茶行 | 綠茶    |        12 |   12 |      12
  4 | 山嵐茶行 | 紅茶    |        12 |    6 |      12
  4 | 山嵐茶行 | 綠茶    |         6 |   12 |      12
(8 rows)
```

淑芬說：「台北店的綠茶從 10 補到 12、紅茶從 16 補到 18，台南店的綠茶從 6 補到 12。其他數量原本就符合包裝單位。」

```
SELECT id,
 gcd(sum(shipped) FILTER (WHERE product='綠茶')::integer,
     sum(shipped) FILTER (WHERE product='紅茶')::integer)
   AS gift_sets
FROM ship_demo.packed
GROUP BY id
ORDER BY id;
```

阿哲說：「兩種茶一起裝成相同內容的禮盒，用 gcd 計算每筆最多能分成幾份。」

```
 id | gift_sets 
----+-----------
  1 |         6
  2 |        12
  3 |         6
  4 |        12
(4 rows)
```

老周說：「第一到第四筆最多可分別裝成六、十二、六、十二份禮盒。例如台北店的每份禮盒有 2 包綠茶和 3 包紅茶。」

## 第三階段：鎖定庫存並扣減

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
CREATE TABLE ship_demo.shipments (
 id integer PRIMARY KEY REFERENCES ship_demo.requests(id),
 ship_day date,
 arrival_day date
);
```

淑芬說：「建立出貨紀錄表，只記錄成功安排出貨的需求。」

```
CREATE TABLE
```

```
SELECT supplier, product, qty
FROM ship_demo.stock
ORDER BY supplier, product
FOR UPDATE;
```

阿哲說：「扣庫存前先鎖住這些庫存列，避免其他交易同時更改。」

```
 supplier | product | qty 
----------+---------+-----
 山嵐茶行 | 紅茶    |  40
 山嵐茶行 | 綠茶    |  36
 溪谷茶行 | 紅茶    |  24
 溪谷茶行 | 綠茶    |  30
(4 rows)
```

老周說：「四列庫存都已鎖定，其他交易要修改這些列時，需要等這個交易結束。」

```
INSERT INTO ship_demo.shipments(id)
VALUES (1),(2);
```

淑芬說：「先記錄第一筆和第二筆出貨。」

```
INSERT 0 2
```

阿哲說：「回覆 INSERT 0 2。」

```
UPDATE ship_demo.stock AS s
SET qty = s.qty - p.shipped
FROM ship_demo.packed AS p
WHERE p.id IN (1,2)
 AND s.supplier=p.supplier AND s.product=p.product
RETURNING s.supplier, s.product, s.qty;
```

老周說：「依包裝結果扣減台北店和台中店的茶葉庫存。」

```
 supplier | product | qty 
----------+---------+-----
 山嵐茶行 | 綠茶    |  24
 山嵐茶行 | 紅茶    |  22
 溪谷茶行 | 綠茶    |  18
 溪谷茶行 | 紅茶    |  12
(4 rows)

UPDATE 4
```

淑芬說：「台北店和台中店都扣減成功。山嵐茶行剩綠茶 24、紅茶 22，溪谷茶行剩綠茶 18、紅茶 12。這兩筆需求來自不同供應商，所以每一列庫存只會對應到一筆扣減資料。」

```
SAVEPOINT before_request3;
```

阿哲說：「處理第三筆高雄店的需求前，先設定儲存點。」

```
SAVEPOINT
```

```
INSERT INTO ship_demo.shipments(id) VALUES (3);
```

老周說：「寫入第三筆的出貨紀錄。」

```
INSERT 0 1
```

淑芬說：「回覆 INSERT 0 1。」

```
UPDATE ship_demo.stock AS s
SET qty = s.qty - p.shipped
FROM ship_demo.packed AS p
WHERE p.id=3 AND p.product='綠茶'
 AND s.supplier=p.supplier AND s.product=p.product
RETURNING s.supplier, s.product, s.qty;
```

阿哲說：「先扣第三筆需要的綠茶。」

```
 supplier | product | qty 
----------+---------+-----
 山嵐茶行 | 綠茶    |  12
(1 row)

UPDATE 1
```

老周說：「高雄店的綠茶 12 包先扣掉了，山嵐茶行的綠茶剩 12 包。」

```
UPDATE ship_demo.stock AS s
SET qty = s.qty - p.shipped
FROM ship_demo.packed AS p
WHERE p.id=3 AND p.product='紅茶'
 AND s.supplier=p.supplier AND s.product=p.product
RETURNING s.supplier, s.product, s.qty;
```

淑芬說：「再扣第三筆需要的紅茶。」

```
ERROR:  new row for relation "stock" violates check constraint "stock_qty_check"
DETAIL:  Failing row contains (山嵐茶行, 紅茶, -8, 3, 6).
```

阿哲說：「扣紅茶失敗了，因為山嵐茶行只有 22 包紅茶，扣 30 包會變成負 8，被庫存不能小於零的檢查條件擋下。」

```
ROLLBACK TO SAVEPOINT before_request3;
```

老周說：「退回儲存點，整筆取消高雄店的出貨。」

```
ROLLBACK
```

```
INSERT INTO ship_demo.shipments(id) VALUES (4);
```

淑芬說：「高雄店先等待補貨，接著記錄第四筆台南店的出貨。」

```
INSERT 0 1
```

阿哲說：「回覆 INSERT 0 1。」

```
UPDATE ship_demo.stock AS s
SET qty = s.qty - p.shipped
FROM ship_demo.packed AS p
WHERE p.id=4
 AND s.supplier=p.supplier AND s.product=p.product
RETURNING s.supplier, s.product, s.qty;
```

老周說：「扣減台南店需要的兩種茶。」

```
 supplier | product | qty 
----------+---------+-----
 山嵐茶行 | 綠茶    |  12
 山嵐茶行 | 紅茶    |  10
(2 rows)

UPDATE 2
```

淑芬說：「台南店出貨後，山嵐茶行剩綠茶 12、紅茶 10。與扣減前的綠茶 24、紅茶 22 相比，表示高雄店那一筆先前扣掉的綠茶也已還原。」

## 第四階段：計算出貨日與到貨日

相關文章：[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用 date_add 和 date_subtract 安排跨日光節約時間的送貨](/posts/pg-168-date-add-subtract-timezone/)

```
CREATE TABLE ship_demo.business_days AS
SELECT row_number() OVER (ORDER BY d) AS n,
       d::date AS day
FROM generate_series(
 DATE '2026-12-31', DATE '2027-01-15',
 INTERVAL '1 day') AS d
WHERE date_part('isodow',d) BETWEEN 1 AND 5
 AND d::date <> DATE '2027-01-01';
```

阿哲說：「從 12 月 31 日星期四開始列出工作天，排除週六、週日，以及 1 月 1 日元旦。」

```
SELECT 11
```

老周說：「產生了十一個工作天，編號從 12 月 31 日開始。」

```
SELECT n, day, date_part('isodow',day)::integer AS weekday
FROM ship_demo.business_days
WHERE n <= 6
ORDER BY n;
```

淑芬說：「查看前六個工作天。」

```
 n |    day     | weekday 
---+------------+---------
 1 | 2026-12-31 |       4
 2 | 2027-01-04 |       1
 3 | 2027-01-05 |       2
 4 | 2027-01-06 |       3
 5 | 2027-01-07 |       4
 6 | 2027-01-08 |       5
(6 rows)
```

阿哲說：「12 月 31 日是星期四，下一個工作天跳過元旦和週末，直接到 2027 年 1 月 4 日星期一。這裡星期一是 1，星期五是 5。」

```
UPDATE ship_demo.shipments AS h
SET ship_day = sd.day,
    arrival_day = ad.day
FROM ship_demo.requests AS r
JOIN ship_demo.business_days AS sd ON sd.n=2
JOIN ship_demo.business_days AS ad ON ad.n=2+r.transit
WHERE h.id=r.id;
```

老周說：「安排在下一個工作天出貨，再依各門市配送所需的工作天數計算到貨日。」

```
UPDATE 3
```

淑芬說：「三筆已安排的出貨都寫入了日期，回覆 UPDATE 3。」

```
SELECT h.id, r.store, h.ship_day, h.arrival_day,
 r.transit,
 (date_add(h.ship_day::timestamp AT TIME ZONE 'Asia/Taipei',
   r.transit * INTERVAL '1 day','Asia/Taipei')
   AT TIME ZONE 'Asia/Taipei')::date AS calendar_arrival
FROM ship_demo.shipments AS h
JOIN ship_demo.requests AS r USING(id)
ORDER BY h.id;
```

阿哲說：「查看實際安排，並和直接加上相同日曆天數的日期比較。」

```
 id | store  |  ship_day  | arrival_day | transit | calendar_arrival 
----+--------+------------+-------------+---------+------------------
  1 | 台北店 | 2027-01-04 | 2027-01-06  |       2 | 2027-01-06
  2 | 台中店 | 2027-01-04 | 2027-01-11  |       5 | 2027-01-09
  4 | 台南店 | 2027-01-04 | 2027-01-05  |       1 | 2027-01-05
(3 rows)
```

老周說：「三家門市都在 1 月 4 日出貨。台中店配送要五個工作天，跨越週末後在 1 月 11 日到貨；若直接加五個日曆天，則會算成 1 月 9 日星期六。」

## 第五階段：產生供應商與商品出貨報表

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)

```
SELECT r.id, r.store, h.ship_day, h.arrival_day,
 CASE WHEN h.id IS NULL THEN '待補貨' ELSE '已安排' END AS status
FROM ship_demo.requests AS r
LEFT JOIN ship_demo.shipments AS h USING(id)
ORDER BY r.id;
```

淑芬說：「列出全部需求的處理狀態。」

```
 id | store  |  ship_day  | arrival_day | status 
----+--------+------------+-------------+--------
  1 | 台北店 | 2027-01-04 | 2027-01-06  | 已安排
  2 | 台中店 | 2027-01-04 | 2027-01-11  | 已安排
  3 | 高雄店 |            |             | 待補貨
  4 | 台南店 | 2027-01-04 | 2027-01-05  | 已安排
(4 rows)
```

阿哲說：「台北店、台中店和台南店已安排出貨，高雄店沒有出貨紀錄，顯示待補貨。」

```
SELECT p.supplier, p.product,
 count(*) AS shipments,
 sum(p.requested) AS requested,
 sum(p.shipped) AS shipped,
 sum(p.shipped-p.requested) AS extra
FROM ship_demo.packed AS p
JOIN ship_demo.shipments AS h USING(id)
GROUP BY p.supplier,p.product
ORDER BY p.supplier,p.product;
```

老周說：「只統計已安排出貨的需求，依供應商和商品計算需求量、出貨量，以及為了整包裝而多出的數量。」

```
 supplier | product | shipments | requested | shipped | extra 
----------+---------+-----------+-----------+---------+-------
 山嵐茶行 | 紅茶    |         2 |        28 |      30 |     2
 山嵐茶行 | 綠茶    |         2 |        16 |      24 |     8
 溪谷茶行 | 紅茶    |         1 |        12 |      12 |     0
 溪谷茶行 | 綠茶    |         1 |        12 |      12 |     0
(4 rows)
```

淑芬說：「山嵐茶行出紅茶 30 包、綠茶 24 包，溪谷茶行兩種茶各出 12 包。因為補足包裝單位，山嵐茶行共多出 10 包茶。」

```
SELECT supplier, product, qty,
 sum(qty) OVER (PARTITION BY supplier) AS supplier_total
FROM ship_demo.stock
ORDER BY supplier,product;
```

阿哲說：「最後查看剩餘庫存和每家供應商的庫存合計。」

```
 supplier | product | qty | supplier_total 
----------+---------+-----+----------------
 山嵐茶行 | 紅茶    |  10 |             22
 山嵐茶行 | 綠茶    |  12 |             22
 溪谷茶行 | 紅茶    |  12 |             30
 溪谷茶行 | 綠茶    |  18 |             30
(4 rows)
```

老周說：「山嵐茶行剩 22 包，溪谷茶行剩 30 包。」

## 第六階段：退回交易並確認原有資料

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
SELECT to_regnamespace('ship_demo') IS NULL AS demo_removed;
```

老周說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，ship_demo 和裡面的資料表已經不在了。」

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

阿哲說：「四筆需求中，有三筆安排在 1 月 4 日出貨，共出貨 78 包茶。高雄店的需求留到補貨後再處理。」

老周說：「先鎖定庫存，處理可能不足的需求前再設定儲存點，遇到庫存不足就能整筆撤回，不會只扣掉其中一種茶。」

淑芬說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十九篇終端機畫面：綜合演練三：茶葉包裝、扣庫存與出貨安排](/images/posts/pg-173-integrated-tea-packaging-shipping/terminal.png)
