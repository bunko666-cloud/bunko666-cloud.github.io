---
title: "綜合演練六：茶葉會員每月補貨安排"
date: 2026-12-29T09:35:30+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "會員", "DISTINCT ON", "date_bin", "string_agg", "JSON"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "清理會員訂閱資料、去除重複訂閱，依上次購買日期安排補貨，再整理各週補貨名單、每月統計與各地區 JSON。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練五：門市退貨與庫存調整](/posts/pg-175-integrated-store-returns/)

# 綜合演練六：茶葉會員每月補貨安排

淑芬說：「新年快到了，我們要替訂閱茶葉的會員安排接下來一季的補貨。有些會員改過訂閱內容，所以資料裡有重複的會員編號。」

阿哲說：「先清理資料，保留每位會員最新的訂閱，再從上次購買日期往後計算補貨日。」

老周說：「這次先假設補貨會依照原本的固定週期繼續安排。整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：接收會員訂閱並清理文字

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[把文字接起來，再看長度和擷取](/posts/pg-18-string/)、[用 unistr 和 normalize 統一匯入商品文字的編碼形式](/posts/pg-169-unistr-normalize/)、[把常看的查詢存成檢視](/posts/pg-10-view/)

```
CREATE SCHEMA member_demo;
```

老周說：「建立獨立的 member_demo 結構描述，安排 2027 年第一季的會員補貨。」

```
CREATE SCHEMA
```

```
CREATE TABLE member_demo.raw (
 rec integer PRIMARY KEY,
 code text NOT NULL,
 name text NOT NULL,
 product text NOT NULL,
 region text NOT NULL,
 last_day date,
 months integer,
 qty integer,
 active boolean NOT NULL,
 updated date NOT NULL
);
```

淑芬說：「建立接收表，保留會員訂閱的原始資料。這次整理時，每位會員只採用最新的一份訂閱。」

```
CREATE TABLE
```

```
INSERT INTO member_demo.raw VALUES
 (1,' m01 ','林小姐','綠茶','北區','2026-12-05',1,2,true,'2026-12-05'),
 (2,'M01','林小姐','烏龍茶','北區','2026-12-05',1,3,true,'2026-12-20'),
 (3,'m02','陳先生','紅茶','中區','2026-11-18',1,2,true,'2026-11-18'),
 (4,' M02','陳先生','紅茶','中區','2026-11-18',1,2,false,'2026-12-15'),
 (5,'m03','王小姐',' 綠茶 ','北區','2026-12-05',1,1,true,'2026-12-05'),
 (6,'M04','張先生','紅茶','中區','2026-11-15',2,4,true,'2026-11-15'),
 (7,'M05','李小姐','綠茶','南區',NULL,1,1,true,'2026-12-10'),
 (8,'M06','黃先生','烏龍茶','南區','2026-10-28',3,2,true,'2026-10-28');
```

阿哲說：「收到八筆訂閱紀錄，包括同一位會員的舊資料和新資料。」

```
INSERT 0 8
```

老周說：「回覆 INSERT 0 8。」

```
CREATE VIEW member_demo.cleaned AS
SELECT rec,
 upper(trim(normalize(code,NFKC))) AS code,
 trim(normalize(name,NFC)) AS name,
 trim(normalize(product,NFC)) AS product,
 region,last_day,months,qty,active,updated
FROM member_demo.raw;
```

淑芬說：「建立清理後的檢視，統一會員編號的大小寫、去掉前後空白，並統一文字形式。」

```
CREATE VIEW
```

## 第二階段：去除重複並檢查訂閱

相關文章：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[每個供應商只留數量最大的那一筆](/posts/pg-25-distinct-on/)、[找出還沒填的空值](/posts/pg-17-null/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
SELECT rec,code,name,product,
 row_number() OVER (
   PARTITION BY code
   ORDER BY updated DESC,rec DESC
 ) AS rn
FROM member_demo.cleaned
ORDER BY code,rn;
```

阿哲說：「用 ROW_NUMBER 替每位會員的紀錄排序，最近更新的排第一。」

```
 rec | code |  name  | product | rn 
-----+------+--------+---------+----
   2 | M01  | 林小姐 | 烏龍茶  |  1
   1 | M01  | 林小姐 | 綠茶    |  2
   4 | M02  | 陳先生 | 紅茶    |  1
   3 | M02  | 陳先生 | 紅茶    |  2
   5 | M03  | 王小姐 | 綠茶    |  1
   6 | M04  | 張先生 | 紅茶    |  1
   7 | M05  | 李小姐 | 綠茶    |  1
   8 | M06  | 黃先生 | 烏龍茶  |  1
(8 rows)
```

老周說：「清理後，林小姐和陳先生各自的兩筆資料都歸在同一個會員編號下。林小姐最新的紀錄是烏龍茶，陳先生最新的紀錄也排在第一。」

```
SELECT DISTINCT ON (code)
 code,name,product,months,qty,active
FROM member_demo.cleaned
ORDER BY code,updated DESC,rec DESC;
```

淑芬說：「改用 DISTINCT ON，只列出每位會員最新的一筆。」

```
 code |  name  | product | months | qty | active 
------+--------+---------+--------+-----+--------
 M01  | 林小姐 | 烏龍茶  |      1 |   3 | t
 M02  | 陳先生 | 紅茶    |      1 |   2 | f
 M03  | 王小姐 | 綠茶    |      1 |   1 | t
 M04  | 張先生 | 紅茶    |      2 |   4 | t
 M05  | 李小姐 | 綠茶    |      1 |   1 | t
 M06  | 黃先生 | 烏龍茶  |      3 |   2 | t
(6 rows)
```

阿哲說：「去重後剩六位會員。林小姐改訂三包烏龍茶，陳先生最新的狀態是停止訂閱。」

```
CREATE TABLE member_demo.subscriptions (
 code text PRIMARY KEY,
 name text NOT NULL,
 product text NOT NULL,
 region text NOT NULL,
 last_day date NOT NULL,
 months integer NOT NULL CHECK (months > 0),
 qty integer NOT NULL CHECK (qty > 0),
 active boolean NOT NULL
);
```

老周說：「建立正式訂閱表，每位會員只有一筆，而且必須有上次購買日期。」

```
CREATE TABLE
```

```
SELECT code,name
FROM member_demo.cleaned
WHERE last_day IS NULL
ORDER BY code;
```

淑芬說：「寫入前先找出缺少上次購買日期的會員。」

```
 code |  name  
------+--------
 M05  | 李小姐
(1 row)
```

阿哲說：「只有李小姐 M05 缺少上次購買日期。」

```
SAVEPOINT before_subscriptions;
```

老周說：「寫入正式訂閱表前，先設定儲存點。」

```
SAVEPOINT
```

```
INSERT INTO member_demo.subscriptions
SELECT DISTINCT ON (code)
 code,name,product,region,last_day,months,qty,active
FROM member_demo.cleaned
ORDER BY code,updated DESC,rec DESC;
```

淑芬說：「試著把每位會員最新的一筆寫入正式訂閱表。」

```
ERROR:  null value in column "last_day" of relation "subscriptions" violates not-null constraint
DETAIL:  Failing row contains (M05, 李小姐, 綠茶, 南區, null, 1, 1, t).
```

阿哲說：「整次寫入失敗了，因為李小姐的上次購買日期是空值。」

```
ROLLBACK TO SAVEPOINT before_subscriptions;
```

老周說：「退回儲存點。」

```
ROLLBACK
```

```
INSERT INTO member_demo.subscriptions
SELECT DISTINCT ON (code)
 code,name,product,region,last_day,months,qty,active
FROM member_demo.cleaned
WHERE code <> 'M05'
ORDER BY code,updated DESC,rec DESC;
```

淑芬說：「M05 留給門市補上日期，其他會員的最新訂閱先寫入。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5，寫入其他五位會員，其中也保留陳先生停止訂閱的狀態。」

## 第三階段：計算補貨日期並分週

相關文章：[看今天的日期，再算相差幾天](/posts/pg-21-date/)、[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[用 date_bin 依固定時段統計銷售數量](/posts/pg-142-date-bin/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)

```
CREATE TABLE member_demo.schedule (
 code text NOT NULL REFERENCES member_demo.subscriptions(code),
 due_day date NOT NULL,
 week_start date NOT NULL,
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty > 0),
 PRIMARY KEY (code,due_day)
);
```

老周說：「建立補貨排程表，同一位會員同一天只能安排一次補貨。」

```
CREATE TABLE
```

```
INSERT INTO member_demo.schedule
WITH dates AS (
 SELECT s.code,s.product,s.qty,
 (s.last_day + (g.n*s.months)*INTERVAL '1 month')::date
   AS due_day
 FROM member_demo.subscriptions AS s
 CROSS JOIN generate_series(1,12) AS g(n)
 WHERE s.active
)
SELECT code,due_day,
 date_bin(INTERVAL '7 days',due_day::timestamp,
          TIMESTAMP '2026-12-28')::date,
 product,qty
FROM dates
WHERE due_day >= DATE '2027-01-01'
 AND due_day < DATE '2027-04-01'
ORDER BY due_day,code;
```

淑芬說：「只替有效訂閱計算接下來十二個週期，留下 2027 年 1 月到 3 月的日期，並把每次補貨歸入從星期一開始的那一週。」

```
INSERT 0 9
```

阿哲說：「回覆 INSERT 0 9，產生九次補貨安排。」

```
SELECT code,due_day,week_start,product,qty
FROM member_demo.schedule
ORDER BY due_day,code;
```

老周說：「查看完整的補貨排程。」

```
 code |  due_day   | week_start | product | qty 
------+------------+------------+---------+-----
 M01  | 2027-01-05 | 2027-01-04 | 烏龍茶  |   3
 M03  | 2027-01-05 | 2027-01-04 | 綠茶    |   1
 M04  | 2027-01-15 | 2027-01-11 | 紅茶    |   4
 M06  | 2027-01-28 | 2027-01-25 | 烏龍茶  |   2
 M01  | 2027-02-05 | 2027-02-01 | 烏龍茶  |   3
 M03  | 2027-02-05 | 2027-02-01 | 綠茶    |   1
 M01  | 2027-03-05 | 2027-03-01 | 烏龍茶  |   3
 M03  | 2027-03-05 | 2027-03-01 | 綠茶    |   1
 M04  | 2027-03-15 | 2027-03-15 | 紅茶    |   4
(9 rows)
```

淑芬說：「林小姐和王小姐每月補貨，張先生每兩個月補貨，黃先生在 1 月 28 日補貨一次。停止訂閱的陳先生沒有出現在排程裡。」

```
SAVEPOINT before_repeat;
```

阿哲說：「設定儲存點，測試重複產生同一筆排程。」

```
SAVEPOINT
```

```
INSERT INTO member_demo.schedule
SELECT * FROM member_demo.schedule
WHERE code='M01' AND due_day=DATE '2027-01-05';
```

老周說：「試著再次加入林小姐 1 月 5 日的補貨。」

```
ERROR:  duplicate key value violates unique constraint "schedule_pkey"
DETAIL:  Key (code, due_day)=(M01, 2027-01-05) already exists.
```

淑芬說：「主鍵擋下了重複排程，因為林小姐在 1 月 5 日已經有一筆補貨。」

```
ROLLBACK TO SAVEPOINT before_repeat;
```

阿哲說：「退回儲存點。」

```
ROLLBACK
```

```
INSERT INTO member_demo.schedule
SELECT * FROM member_demo.schedule
WHERE code='M01'
ON CONFLICT (code,due_day) DO NOTHING;
```

老周說：「如果重新產生已有的排程，可以用 ON CONFLICT 略過已存在的資料。」

```
INSERT 0 0
```

淑芬說：「回覆 INSERT 0 0，林小姐原本的三次補貨都已存在，所以沒有新增資料。」

## 第四階段：整理補貨名單

相關文章：[把同一組的品名接成一串](/posts/pg-27-string-agg/)、[把多個值放進一個陣列](/posts/pg-35-array/)、[用 GROUPING SETS 指定要看的小計](/posts/pg-108-grouping-sets/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)

```
SELECT due_day,
 array_agg(s.code ORDER BY s.code) AS members,
 sum(s.qty) AS total_qty
FROM member_demo.schedule AS s
WHERE due_day < DATE '2027-02-01'
GROUP BY due_day
ORDER BY due_day;
```

阿哲說：「先列出一月各補貨日的會員編號和數量。」

```
  due_day   |  members  | total_qty 
------------+-----------+-----------
 2027-01-05 | {M01,M03} |         4
 2027-01-15 | {M04}     |         4
 2027-01-28 | {M06}     |         2
(3 rows)
```

老周說：「一月有三個補貨日。1 月 5 日是 M01 和 M03，共 4 包；1 月 15 日是 M04，4 包；1 月 28 日是 M06，2 包。」

```
SELECT s.week_start,
 string_agg(m.name,'、' ORDER BY m.code) AS members,
 sum(s.qty) AS total_qty
FROM member_demo.schedule AS s
JOIN member_demo.subscriptions AS m USING(code)
WHERE s.due_day < DATE '2027-02-01'
GROUP BY s.week_start
ORDER BY s.week_start;
```

淑芬說：「再把一月補貨依週整理，將同一週要補貨的會員姓名接成一串。」

```
 week_start |    members     | total_qty 
------------+----------------+-----------
 2027-01-04 | 林小姐、王小姐 |         4
 2027-01-11 | 張先生         |         4
 2027-01-25 | 黃先生         |         2
(3 rows)
```

阿哲說：「1 月 4 日開始的那一週有林小姐和王小姐，共 4 包。另外兩週分別是張先生 4 包和黃先生 2 包。」

```
SELECT
 to_char(due_day,'YYYY-MM') AS month,
 CASE WHEN GROUPING(product)=1 THEN '全部商品'
      ELSE product END AS product,
 count(*) AS deliveries,
 sum(qty) AS total_qty
FROM member_demo.schedule
GROUP BY GROUPING SETS (
 (to_char(due_day,'YYYY-MM'),product),
 (to_char(due_day,'YYYY-MM'))
)
ORDER BY 1,GROUPING(product),2;
```

老周說：「用 GROUPING SETS 同時產生每個月各商品的數量和每月合計。」

```
  month  | product  | deliveries | total_qty 
---------+----------+------------+-----------
 2027-01 | 烏龍茶   |          2 |         5
 2027-01 | 紅茶     |          1 |         4
 2027-01 | 綠茶     |          1 |         1
 2027-01 | 全部商品 |          4 |        10
 2027-02 | 烏龍茶   |          1 |         3
 2027-02 | 綠茶     |          1 |         1
 2027-02 | 全部商品 |          2 |         4
 2027-03 | 烏龍茶   |          1 |         3
 2027-03 | 紅茶     |          1 |         4
 2027-03 | 綠茶     |          1 |         1
 2027-03 | 全部商品 |          3 |         8
(11 rows)
```

淑芬說：「一月共 10 包，二月共 4 包，三月共 8 包。表中同時列出各商品數量和每月全部商品的合計。」

## 第五階段：輸出各地區 JSON

相關文章：[用 JSON_SCALAR、JSON_ARRAYAGG 和 JSON_OBJECTAGG 組合商品資料](/posts/pg-166-json-arrayagg-objectagg/)、[把一筆資料寫成 JSON](/posts/pg-36-json/)

```
SELECT m.region,s.product,
 JSON_ARRAYAGG(
   jsonb_build_object('code',m.code,'qty',s.qty)
   ORDER BY s.due_day,m.code
 ) AS deliveries
FROM member_demo.schedule AS s
JOIN member_demo.subscriptions AS m USING(code)
WHERE s.due_day < DATE '2027-02-01'
GROUP BY m.region,s.product
ORDER BY m.region,s.product;
```

阿哲說：「最後把一月份的補貨依地區和商品組成 JSON，交給各區門市。」

```
 region | product |         deliveries          
--------+---------+-----------------------------
 中區   | 紅茶    | [{"qty": 4, "code": "M04"}]
 北區   | 烏龍茶  | [{"qty": 3, "code": "M01"}]
 北區   | 綠茶    | [{"qty": 1, "code": "M03"}]
 南區   | 烏龍茶  | [{"qty": 2, "code": "M06"}]
(4 rows)
```

老周說：「JSON 分成四組，每組有地區、商品、會員編號和數量，一月合計仍是 10 包。」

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
SELECT to_regnamespace('member_demo') IS NULL AS demo_removed;
```

老周說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，member_demo 和裡面的資料表、檢視都已經不在了。」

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

阿哲說：「最後替四位有效訂閱的會員安排了九次補貨。陳先生已停止訂閱，李小姐則等門市補上上次購買日期後再安排。」

老周說：「保留原始資料，再把去重後的訂閱寫入正式資料表，之後就能查清楚保留的是哪一次更新。」

淑芬說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十二篇終端機畫面：綜合演練六：茶葉會員每月補貨安排](/images/posts/pg-176-integrated-member-restock/terminal.png)
