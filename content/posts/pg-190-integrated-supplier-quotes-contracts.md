---
title: "綜合演練二十：供應商報價比較與年度合約"
date: 2026-12-29T10:36:32+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "採購", "視窗函式", "int4range", "CUBE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入多家供應商的分級報價，計算含運費總成本，用視窗函式比較並保留同價結果，建立年度合約，再依門市庫存產生採購建議。演練結束後退回整個交易。"
---

上一篇：[綜合演練十九：門市員工出勤與加班結算](/posts/pg-189-integrated-attendance-overtime/)

# 綜合演練二十：供應商報價比較與年度合約

淑芬說：「明年要和幾家供應商簽年度合約，各家的價格會隨採購數量改變，運費也不一樣，我們要把貨款和運費一起比較。」

阿哲說：「之前的供應商價格調整，重點是保存價格變更的歷史。這次先比較多家報價，再決定合約，最後依庫存提出採購建議。」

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

## 第一階段：匯入多家供應商的分級報價

相關文章：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用暫存表先放中間結果](/posts/pg-41-temp-table/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[綜合演練八：供應商價格調整與成本比較](/posts/pg-178-integrated-supplier-price-changes/)

```
BEGIN;
```

阿哲說：「開始一個交易，整場報價比較演練最後會退回。」

```
BEGIN
```

```
CREATE SCHEMA qc;
```

老周說：「建立這次報價比較用的 qc 結構描述。」

```
CREATE SCHEMA
```

```
CREATE TABLE qc.suppliers (
 supplier text PRIMARY KEY,
 name text NOT NULL
);
```

淑芬說：「建立供應商代號對照表。」

```
CREATE TABLE
```

```
INSERT INTO qc.suppliers VALUES
 ('S1','山嵐茶行'),('S2','港口杯行'),
 ('S3','青山紙品');
```

阿哲說：「S1 是山嵐茶行，S2 是港口杯行，S3 是青山紙品。」

```
INSERT 0 3
```

```
CREATE TEMP TABLE quote_in (
 supplier text,
 item text,
 min_qty integer,
 max_qty integer,
 price numeric(8,2),
 shipping numeric(8,2),
 days integer
);
```

老周說：「建立暫存表，接收各供應商的數量分級、單價、運費和交貨天數。」

```
CREATE TABLE
```

```
\copy quote_in FROM '匯入/報價甲.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入第一份報價檔。」

```
COPY 9
```

阿哲說：「匯入了 9 筆報價。」

```
\copy quote_in FROM '匯入/報價乙.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入第二份報價檔。」

```
COPY 6
```

淑芬說：「匯入了 6 筆報價。」

## 第二階段：檢查報價並換算含運費總成本

相關文章：[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[用產生欄位依其他欄位算出一欄](/posts/pg-47-generated/)、[把常做的查詢收成一個函式](/posts/pg-44-function/)、[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)

```
SELECT supplier,item,min_qty,price,shipping
FROM quote_in
WHERE price IS NULL OR price<=0
   OR shipping IS NULL OR shipping<0;
```

阿哲說：「找出單價或運費不合理的報價。」

```
 supplier | item | min_qty | price | shipping 
----------+------+---------+-------+----------
 S3       | 茶包 |      50 | -1.00 |     0.00
(1 row)
```

老周說：「S3 的一筆茶包報價是負 1 元，這筆不會轉入正式報價表。」

```
CREATE TABLE qc.quotes (
 id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 supplier text NOT NULL REFERENCES qc.suppliers,
 item text NOT NULL,
 min_qty integer NOT NULL CHECK (min_qty>0),
 max_qty integer,
 price numeric(8,2) NOT NULL CHECK (price>0),
 shipping numeric(8,2) NOT NULL,
 days integer NOT NULL,
 qty_range int4range GENERATED ALWAYS AS (
   int4range(min_qty,max_qty,'[]')
 ) STORED,
 CHECK (max_qty IS NULL OR max_qty>=min_qty)
);
```

淑芬說：「建立正式報價表，用 int4range 保存適用數量。CSV 中的上下限都包含在範圍內，上限空白表示沒有上限。」

```
CREATE TABLE
```

```
INSERT INTO qc.quotes
 (supplier,item,min_qty,max_qty,price,shipping,days)
SELECT supplier,item,min_qty,max_qty,price,shipping,days
FROM quote_in
WHERE price>0 AND shipping>=0;
```

阿哲說：「只轉入有效報價。」

```
INSERT 0 14
```

老周說：「轉入了 14 筆有效報價。」

```
CREATE TABLE qc.needs (
 item text PRIMARY KEY,
 qty integer NOT NULL CHECK (qty>0)
);
```

淑芬說：「建立預計採購數量表，作為比較報價的基準。」

```
CREATE TABLE
```

```
INSERT INTO qc.needs VALUES
 ('茶包',50),('咖啡豆',20),('糖包',100);
```

阿哲說：「預計一次採購茶包 50 包、咖啡豆 20 包、糖包 100 包。」

```
INSERT 0 3
```

```
CREATE FUNCTION qc.landed(
 qty integer, price numeric, shipping numeric
) RETURNS numeric
LANGUAGE sql IMMUTABLE
BEGIN ATOMIC
 SELECT round(qty*price+shipping,2);
END;
```

老周說：「建立計算含運費總成本的 SQL 函式，貨款加上運費。」

```
CREATE FUNCTION
```

```
CREATE TABLE qc.costs AS
SELECT n.item,n.qty,q.id AS quote_id,
 q.supplier,q.price,q.shipping,q.days,
 qc.landed(n.qty,q.price,q.shipping) AS total
FROM qc.needs AS n
JOIN qc.quotes AS q
 ON q.item=n.item AND q.qty_range @> n.qty;
```

淑芬說：「依採購數量找出適用的價格分級，整批都使用該分級的單價，再加上該筆報價的運費。」

```
SELECT 8
```

```
SELECT item,supplier,qty,price,shipping,
 total::numeric(10,2) AS total
FROM qc.costs
ORDER BY item,total,supplier;
```

阿哲說：「查看各供應商的含運費總成本。」

```
  item  | supplier | qty | price  | shipping |  total  
--------+----------+-----+--------+----------+---------
 咖啡豆 | S3       |  20 |  98.00 |    80.00 | 2040.00
 咖啡豆 | S1       |  20 | 100.00 |   100.00 | 2100.00
 咖啡豆 | S2       |  20 |  95.00 |   200.00 | 2100.00
 糖包   | S1       | 100 |   3.50 |   100.00 |  450.00
 糖包   | S2       | 100 |   5.00 |     0.00 |  500.00
 茶包   | S1       |  50 |  28.00 |   200.00 | 1600.00
 茶包   | S2       |  50 |  30.00 |   100.00 | 1600.00
 茶包   | S3       |  50 |  31.00 |   150.00 | 1700.00
(8 rows)
```

老周說：「咖啡豆 20 包中，S2 單價最低，是 95 元，但加上 200 元運費後共 2100 元；S3 含運費只要 2040 元。」

```
SELECT n.item,s.supplier
FROM qc.needs AS n
CROSS JOIN qc.suppliers AS s
WHERE NOT EXISTS (
 SELECT 1 FROM qc.costs AS c
 WHERE c.item=n.item AND c.supplier=s.supplier
)
ORDER BY n.item,s.supplier;
```

淑芬說：「找出沒有適用報價的供應商和商品。」

```
 item | supplier 
------+----------
 糖包 | S3
(1 row)
```

阿哲說：「S3 的糖包要 120 包以上才有報價，所以這次 100 包沒有適用報價。」

## 第三階段：比較報價並保留同價結果

相關文章：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)、[用 FETCH FIRST WITH TIES 一起取出並列的資料](/posts/pg-125-fetch-with-ties/)、[只取出前面幾筆，再從後面接著看](/posts/pg-20-limit/)

```
CREATE TABLE qc.ranked AS
SELECT c.*,
 dense_rank() OVER (
   PARTITION BY item ORDER BY total
 ) AS rank,
 first_value(total) OVER (
   PARTITION BY item ORDER BY total
 ) AS best_total
FROM qc.costs AS c;
```

老周說：「依商品分別排名，成本相同就是同一名次，並用 FIRST_VALUE 取得最低成本。」

```
SELECT 8
```

```
SELECT item,supplier,
 total::numeric(10,2) AS total,
 rank,
 (total-best_total)::numeric(10,2) AS extra
FROM qc.ranked
ORDER BY item,rank,supplier;
```

淑芬說：「列出排名，以及比最低成本多出的金額。」

```
  item  | supplier |  total  | rank | extra  
--------+----------+---------+------+--------
 咖啡豆 | S3       | 2040.00 |    1 |   0.00
 咖啡豆 | S1       | 2100.00 |    2 |  60.00
 咖啡豆 | S2       | 2100.00 |    2 |  60.00
 糖包   | S1       |  450.00 |    1 |   0.00
 糖包   | S2       |  500.00 |    2 |  50.00
 茶包   | S1       | 1600.00 |    1 |   0.00
 茶包   | S2       | 1600.00 |    1 |   0.00
 茶包   | S3       | 1700.00 |    2 | 100.00
(8 rows)
```

阿哲說：「茶包的 S1、S2 都是 1600 元，並列第一名；咖啡豆的 S1、S2 並列第二名。」

```
SELECT supplier,total::numeric(10,2) AS total
FROM qc.costs
WHERE item='茶包'
ORDER BY total
FETCH FIRST 1 ROW WITH TIES;
```

老周說：「取茶包成本最低的第一名，相同成本的供應商一起保留。」

```
 supplier |  total  
----------+---------
 S1       | 1600.00
 S2       | 1600.00
(2 rows)
```

淑芬說：「WITH TIES 保留了茶包兩家同為 1600 元的供應商。」

```
SELECT n.item,t.supplier,t.total::numeric(10,2) AS total
FROM qc.needs AS n
CROSS JOIN LATERAL (
 SELECT c.supplier,c.total
 FROM qc.costs AS c
 WHERE c.item=n.item
 ORDER BY c.total
 FETCH FIRST 1 ROW WITH TIES
) AS t
ORDER BY n.item,t.supplier;
```

阿哲說：「對每一種商品取出所有成本最低的報價。」

```
  item  | supplier |  total  
--------+----------+---------
 咖啡豆 | S3       | 2040.00
 糖包   | S1       |  450.00
 茶包   | S1       | 1600.00
 茶包   | S2       | 1600.00
(4 rows)
```

老周說：「三種商品共取得 4 筆最低成本報價。」

下面是實際在終端機跑過的畫面，第一部分是匯入報價、計算含運費成本和比較排名。

![第二百零六篇終端機畫面：綜合演練二十：供應商報價比較與年度合約（第一至第三階段）](/images/posts/pg-190-integrated-supplier-quotes-contracts/terminal-1.png)

## 第四階段：建立 2027 年度合約

相關文章：[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)

```
CREATE TABLE qc.contracts (
 item text NOT NULL,
 supplier text NOT NULL REFERENCES qc.suppliers,
 role text NOT NULL CHECK (role IN ('主約','備選')),
 qty_range int4range NOT NULL,
 price numeric(8,2) NOT NULL,
 shipping numeric(8,2) NOT NULL,
 valid daterange NOT NULL,
 PRIMARY KEY(item,supplier,qty_range)
);
```

淑芬說：「建立年度合約明細，保存各供應商適用的數量分級、價格和合約期間。」

```
CREATE TABLE
```

```
WITH winners AS (
 SELECT item,supplier,
   CASE WHEN row_number() OVER (
     PARTITION BY item ORDER BY days,supplier
   )=1 THEN '主約' ELSE '備選' END AS role
 FROM qc.ranked
 WHERE rank=1
)
INSERT INTO qc.contracts
 (item,supplier,role,qty_range,price,shipping,valid)
SELECT w.item,w.supplier,w.role,q.qty_range,
 q.price,q.shipping,
 daterange('2027-01-01','2028-01-01','[)')
FROM winners AS w
JOIN qc.quotes AS q USING (item,supplier);
```

阿哲說：「與所有最低成本的供應商簽訂 2027 年合約，保存這些供應商該商品的全部分級。同價時以交貨天數較短者作為主約，另一家作為備選。」

```
INSERT 0 7
```

老周說：「建立了 7 筆合約分級。」

```
SELECT item,supplier,role,qty_range,price,shipping
FROM qc.contracts
ORDER BY item,role DESC,supplier,qty_range;
```

淑芬說：「查看已建立的合約明細。」

```
  item  | supplier | role | qty_range | price | shipping 
--------+----------+------+-----------+-------+----------
 咖啡豆 | S3       | 主約 | [1,)      | 98.00 |    80.00
 糖包   | S1       | 主約 | [1,100)   |  4.00 |   100.00
 糖包   | S1       | 主約 | [100,)    |  3.50 |   100.00
 茶包   | S1       | 備選 | [1,50)    | 32.00 |   100.00
 茶包   | S1       | 備選 | [50,)     | 28.00 |   200.00
 茶包   | S2       | 主約 | [1,100)   | 30.00 |   100.00
 茶包   | S2       | 主約 | [100,)    | 27.00 |     0.00
(7 rows)
```

阿哲說：「茶包的 S2 交貨需要 2 天，設為主約；S1 需要 3 天，設為備選。資料庫顯示範圍時會轉成包含下限、不包含上限的形式，例如 [1,50) 就是 1 到 49。」

## 第五階段：依合約產生採購建議

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[找出還沒填的空值](/posts/pg-17-null/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)

```
CREATE TABLE qc.stock (
 store text NOT NULL,
 item text NOT NULL,
 on_hand integer NOT NULL,
 target integer NOT NULL,
 PRIMARY KEY(store,item)
);
```

老周說：「建立門市庫存和目標庫存表。」

```
CREATE TABLE
```

```
INSERT INTO qc.stock VALUES
 ('台北','茶包',10,50),
 ('台中','茶包',20,50),
 ('台北','咖啡豆',15,25),
 ('台中','咖啡豆',12,20),
 ('台北','糖包',35,100),
 ('台中','糖包',50,100);
```

淑芬說：「放入兩家門市的庫存和目標庫存。」

```
INSERT 0 6
```

```
CREATE TABLE qc.orders AS
SELECT item,
 sum(greatest(target-on_hand,0))::integer AS qty
FROM qc.stock
GROUP BY item;
```

阿哲說：「合併兩家門市需要補足的數量，庫存已達目標的門市不增加採購量。」

```
SELECT 3
```

```
WITH candidates AS (
 SELECT o.item,o.qty,c.supplier,c.role,
   qc.landed(o.qty,c.price,c.shipping) AS total
 FROM qc.orders AS o
 JOIN qc.contracts AS c
   ON c.item=o.item AND c.qty_range @> o.qty
 WHERE c.valid @> DATE '2027-01-10'
   AND o.qty>0
), chosen AS (
 SELECT DISTINCT ON (item) *
 FROM candidates
 ORDER BY item,
   total,
   CASE WHEN role='主約' THEN 1 ELSE 2 END,
   supplier
)
SELECT o.item,o.qty,c.supplier,c.role,
 c.total::numeric(10,2) AS total,
 CASE WHEN c.supplier IS NULL
      THEN '需重新詢價' ELSE '可採購' END AS result
FROM qc.orders AS o
LEFT JOIN chosen AS c USING (item)
ORDER BY o.item;
```

老周說：「以 2027 年 1 月 10 日為採購日，從適用的有效合約中選總成本最低者；同價時優先使用主約，沒有適用合約就標示需重新詢價。」

```
  item  | qty | supplier | role |  total  | result 
--------+-----+----------+------+---------+--------
 咖啡豆 |  18 | S3       | 主約 | 1844.00 | 可採購
 糖包   | 115 | S1       | 主約 |  502.50 | 可採購
 茶包   |  70 | S1       | 備選 | 2160.00 | 可採購
(3 rows)
```

淑芬說：「建議向 S3 買 18 包咖啡豆，向 S1 買 115 包糖包和 70 包茶包。茶包這次選的是備選合約。」

```
WITH candidates AS (
 SELECT o.item,o.qty,c.supplier,c.role,
   qc.landed(o.qty,c.price,c.shipping) AS total
 FROM qc.orders AS o
 JOIN qc.contracts AS c
   ON c.item=o.item AND c.qty_range @> o.qty
 WHERE c.valid @> DATE '2027-01-10'
   AND o.qty>0
)
SELECT item,supplier,role,
 total::numeric(10,2) AS total
FROM candidates
ORDER BY item,total,supplier;
```

阿哲說：「再列出這次補貨數量下所有適用的合約，比較主約和備選合約的成本。」

```
  item  | supplier | role |  total  
--------+----------+------+---------
 咖啡豆 | S3       | 主約 | 1844.00
 糖包   | S1       | 主約 |  502.50
 茶包   | S1       | 備選 | 2160.00
 茶包   | S2       | 主約 | 2200.00
(4 rows)
```

老周說：「茶包 70 包時，S1 是 2160 元，主約 S2 是 2200 元，比 S1 多 40 元。採購數量改變後，最低成本的供應商也可能改變。」

## 第六階段：彙整合約並退回演練

相關文章：[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)、[用 GROUPING SETS 指定要看的小計](/posts/pg-108-grouping-sets/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
SELECT
 CASE WHEN grouping(supplier)=1 THEN '全部'
      ELSE supplier END AS supplier,
 CASE WHEN grouping(item)=1 THEN '全部'
      ELSE item END AS item,
 count(*) AS tiers
FROM qc.contracts
GROUP BY CUBE (supplier,item)
ORDER BY grouping(supplier),supplier,
         grouping(item),item;
```

淑芬說：「用 CUBE 統計合約分級筆數，同時列出供應商與商品、各供應商、各商品以及全部總計。」

```
 supplier |  item  | tiers 
----------+--------+-------
 S1       | 糖包   |     2
 S1       | 茶包   |     2
 S1       | 全部   |     4
 S2       | 茶包   |     2
 S2       | 全部   |     2
 S3       | 咖啡豆 |     1
 S3       | 全部   |     1
 全部     | 咖啡豆 |     1
 全部     | 糖包   |     2
 全部     | 茶包   |     4
 全部     | 全部   |     7
(11 rows)
```

阿哲說：「S1 有 4 筆分級，S2 有 2 筆，S3 有 1 筆，所有合約共 7 筆分級。」

```
SELECT count(*) AS applicable_2028
FROM qc.contracts
WHERE valid @> DATE '2028-01-10';
```

老周說：「確認這些年度合約不會被用在 2028 年的採購。」

```
 applicable_2028 
-----------------
               0
(1 row)
```

淑芬說：「結果是 0，2028 年 1 月 10 日沒有適用的合約。」

```
ROLLBACK;
```

阿哲說：「演練結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('qc') IS NULL AS demo_removed;
```

淑芬說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，qc 已經移除。」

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

老周說：「比較時保留了茶包的兩家同價供應商，年度合約也同時保存主約和備選合約。」

淑芬說：「實際補貨數量和當初估價的數量不同，所以每次採購都要依當次數量，重新計算有效合約的含運費成本。」

阿哲說：「今天的演練資料已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是建立年度合約、產生採購建議和彙整合約。

![第二百零六篇終端機畫面：綜合演練二十：供應商報價比較與年度合約（第四至第六階段）](/images/posts/pg-190-integrated-supplier-quotes-contracts/terminal-2.png)
