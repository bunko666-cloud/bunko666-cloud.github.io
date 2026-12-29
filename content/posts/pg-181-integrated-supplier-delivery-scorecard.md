---
title: "綜合演練十一：供應商交貨績效評比"
date: 2026-12-29T09:53:46+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "供應商", "enum", "percentile", "ntile"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入供應商到貨紀錄，配對採購單與分批交貨，計算工作天延遲、準時率和交貨滿足率，分析延遲分布後寫回評級，並匯出排名報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十：茶葉禮盒的原料需求](/posts/pg-180-integrated-gift-box-materials/)

# 綜合演練十一：供應商交貨績效評比

淑芬說：「跨年前後有幾張採購單分批到貨，我想比較四家供應商交貨是否準時、數量是否足夠。」

阿哲說：「我們先配對到貨紀錄和採購單，延遲以工作天計算，再把準時率和交貨滿足率合成評級。」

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

## 第一階段：建立採購單並匯入到貨紀錄

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用 enum 限定欄位只能是列出的值](/posts/pg-50-enum/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA delivery_demo;
```

老周說：「建立獨立的 delivery_demo 結構描述，評比到 2027 年 1 月 8 日為止的供應商交貨績效。」

```
CREATE SCHEMA
```

```
CREATE TYPE delivery_demo.grade AS
 ENUM ('A','B','C','D');
```

淑芬說：「建立評級用的列舉型別，只允許 A、B、C、D 四種等級。」

```
CREATE TYPE
```

```
CREATE TABLE delivery_demo.suppliers (
 supplier text PRIMARY KEY,
 on_time_pct numeric,
 fill_pct numeric,
 score numeric,
 grade delivery_demo.grade
);
```

阿哲說：「建立供應商評比表，計算完成後再填入各項結果。」

```
CREATE TABLE
```

```
INSERT INTO delivery_demo.suppliers(supplier) VALUES
 ('山嵐茶行'),('青山紙品'),('港口杯行'),('海風茶行');
```

老周說：「登錄四家供應商。」

```
INSERT 0 4
```

```
CREATE TABLE delivery_demo.orders (
 po text PRIMARY KEY,
 supplier text NOT NULL
   REFERENCES delivery_demo.suppliers(supplier),
 qty integer NOT NULL CHECK (qty>0),
 due date NOT NULL
);
```

淑芬說：「建立採購單，記錄訂購數量和約定交貨日。」

```
CREATE TABLE
```

```
INSERT INTO delivery_demo.orders VALUES
 ('P01','山嵐茶行',100,'2026-12-29'),
 ('P02','山嵐茶行',100,'2026-12-31'),
 ('P03','青山紙品',100,'2026-12-31'),
 ('P04','青山紙品',100,'2027-01-04'),
 ('P05','港口杯行',100,'2026-12-29'),
 ('P06','港口杯行',100,'2027-01-05'),
 ('P07','海風茶行',200,'2026-12-30'),
 ('P08','海風茶行',100,'2026-12-31');
```

阿哲說：「放入八張採購單，每家供應商各兩張。」

```
INSERT 0 8
```

```
CREATE TABLE delivery_demo.incoming (
 arrival_id integer PRIMARY KEY,
 po text NOT NULL,
 arrived date NOT NULL,
 qty integer NOT NULL CHECK (qty>0)
);
```

老周說：「建立匯入用的資料表，先收下到貨檔，再檢查採購單是否存在。」

```
CREATE TABLE
```

```
\copy delivery_demo.incoming FROM '匯入/供應商到貨.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入到貨紀錄，同一張採購單可以分批到貨。」

```
COPY 11
```

阿哲說：「匯入了 11 筆到貨紀錄。」

## 第二階段：核對到貨並合併分批交貨

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)

```
SELECT i.arrival_id,i.po,i.arrived,i.qty
FROM delivery_demo.incoming AS i
LEFT JOIN delivery_demo.orders AS o USING (po)
WHERE o.po IS NULL
ORDER BY i.arrival_id;
```

老周說：「找出對不到採購單的到貨紀錄。」

```
 arrival_id | po  |  arrived   | qty 
------------+-----+------------+-----
         11 | P99 | 2027-01-07 |  20
(1 row)
```

淑芬說：「第 11 筆到貨寫的是 P99，但沒有這張採購單，先保留下來確認。」

```
CREATE TABLE delivery_demo.arrivals (
 arrival_id integer PRIMARY KEY,
 po text NOT NULL REFERENCES delivery_demo.orders(po),
 arrived date NOT NULL,
 qty integer NOT NULL CHECK (qty>0)
);
```

阿哲說：「建立正式到貨表，每一筆都必須對應到存在的採購單。」

```
CREATE TABLE
```

```
INSERT INTO delivery_demo.arrivals
SELECT i.*
FROM delivery_demo.incoming AS i
JOIN delivery_demo.orders AS o USING (po);
```

老周說：「只把對得上的到貨紀錄放入正式表，對不到的那一筆留在匯入表等待確認。」

```
INSERT 0 10
```

淑芬說：「其餘 10 筆到貨紀錄已寫入正式表。」

```
WITH running AS (
 SELECT a.po,a.arrival_id,a.arrived,a.qty,
 sum(a.qty) OVER (
  PARTITION BY a.po ORDER BY a.arrived,a.arrival_id
  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
 ) AS accumulated
 FROM delivery_demo.arrivals AS a
)
SELECT * FROM running
WHERE po IN ('P01','P03','P05')
ORDER BY po,arrived,arrival_id;
```

阿哲說：「依到貨日期累計分批交貨的數量，先看三張分批到貨的採購單。」

```
 po  | arrival_id |  arrived   | qty | accumulated 
-----+------------+------------+-----+-------------
 P01 |          1 | 2026-12-28 |  60 |          60
 P01 |          2 | 2026-12-29 |  40 |         100
 P03 |          4 | 2026-12-30 |  50 |          50
 P03 |          5 | 2027-01-04 |  50 |         100
 P05 |          7 | 2026-12-29 |  40 |          40
 P05 |          8 | 2027-01-05 |  60 |         100
(6 rows)
```

老周說：「P01 在 12 月 29 日分兩批收齊 100 個；P03 和 P05 也都是分兩批才收齊。」

## 第三階段：計算日曆天與工作天的延遲

相關文章：[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[用 generate_series 產生一串數字](/posts/pg-30-generate-series/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[綜合演練三：茶葉包裝、扣庫存與出貨安排](/posts/pg-173-integrated-tea-packaging-shipping/)

```
CREATE TABLE delivery_demo.results AS
WITH received AS (
 SELECT po,sum(qty)::integer AS qty,max(arrived) AS last_day
 FROM delivery_demo.arrivals
 GROUP BY po
), matched AS (
 SELECT o.po,o.supplier,o.qty AS ordered,o.due,
 coalesce(r.qty,0) AS received,
 CASE WHEN coalesce(r.qty,0)>=o.qty
      THEN r.last_day END AS completed
 FROM delivery_demo.orders AS o
 LEFT JOIN received AS r USING (po)
)
SELECT m.*,
 greatest(0,coalesce(m.completed,DATE '2027-01-08')-m.due)
   AS calendar_delay,
 (SELECT count(*)::integer
  FROM generate_series(
   m.due + 1,
   coalesce(m.completed,DATE '2027-01-08'),
   INTERVAL '1 day') AS g(d)
  WHERE extract(isodow FROM g.d) BETWEEN 1 AND 5
   AND g.d::date <> DATE '2027-01-01'
 ) AS business_delay
FROM matched AS m;
```

淑芬說：「先彙總各採購單的到貨，再用左連接保留完全沒到貨的 P08。收齊才算完成；到期日後到完成日之間，計算排除週末和元旦的延遲工作天。尚未收齊的訂單算到 1 月 8 日。」

```
SELECT 8
```

```
SELECT po,supplier,received,completed,
 calendar_delay,business_delay
FROM delivery_demo.results
ORDER BY po;
```

阿哲說：「查看每張採購單的到貨和延遲情況。」

```
 po  | supplier | received | completed  | calendar_delay | business_delay 
-----+----------+----------+------------+----------------+----------------
 P01 | 山嵐茶行 |      100 | 2026-12-29 |              0 |              0
 P02 | 山嵐茶行 |      100 | 2026-12-31 |              0 |              0
 P03 | 青山紙品 |      100 | 2027-01-04 |              4 |              1
 P04 | 青山紙品 |      100 | 2027-01-04 |              0 |              0
 P05 | 港口杯行 |      100 | 2027-01-05 |              7 |              4
 P06 | 港口杯行 |      100 | 2027-01-06 |              1 |              1
 P07 | 海風茶行 |       50 |            |              9 |              6
 P08 | 海風茶行 |        0 |            |              8 |              5
(8 rows)
```

老周說：「P03 從 12 月 31 日延到 1 月 4 日，日曆天是 4 天，排除元旦和週末後只有 1 個工作天。海風茶行的 P07 還沒收齊，P08 完全沒到貨，兩張都算到 1 月 8 日。」

## 第四階段：計算準時率、滿足率與延遲分布

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[用 percentile_cont 和 mode 計算中位數和眾數](/posts/pg-110-percentile/)、[綜合演練九：門市營業額週報](/posts/pg-179-integrated-weekly-store-sales/)

```
WITH stats AS (
 SELECT supplier,
 round(100.0*count(*) FILTER (
   WHERE completed IS NOT NULL AND completed<=due
 ) / count(*),1) AS on_time_pct,
 round(100.0*sum(received)/sum(ordered),1) AS fill_pct,
 percentile_cont(0.5) WITHIN GROUP (
   ORDER BY business_delay) AS median_delay,
 percentile_disc(0.5) WITHIN GROUP (
   ORDER BY business_delay) AS disc_delay,
 round(stddev_pop(business_delay),1) AS delay_sd
 FROM delivery_demo.results
 GROUP BY supplier
)
SELECT * FROM stats ORDER BY supplier;
```

淑芬說：「計算每家供應商的準時率和交貨滿足率，以及延遲工作天的中位數與標準差。」

```
 supplier | on_time_pct | fill_pct | median_delay | disc_delay | delay_sd 
----------+-------------+----------+--------------+------------+----------
 山嵐茶行 |       100.0 |    100.0 |            0 |          0 |      0.0
 海風茶行 |         0.0 |     16.7 |          5.5 |          5 |      0.5
 港口杯行 |         0.0 |    100.0 |          2.5 |          1 |      1.5
 青山紙品 |        50.0 |    100.0 |          0.5 |          0 |      0.5
(4 rows)
```

阿哲說：「港口杯行的兩張訂單延遲 1 和 4 個工作天，percentile_cont 算出 2.5，percentile_disc 取實際資料中的 1。海風茶行共訂了 300 個，只收到 50 個，滿足率是 16.7%。」

```
SELECT count(*) AS orders,
 percentile_cont(0.9) WITHIN GROUP (
   ORDER BY business_delay) AS p90_cont,
 percentile_disc(0.9) WITHIN GROUP (
   ORDER BY business_delay) AS p90_disc,
 mode() WITHIN GROUP (
   ORDER BY business_delay) AS most_common_delay
FROM delivery_demo.results;
```

老周說：「再看全部八張採購單延遲工作天的第 90 百分位數和最常出現的天數。」

```
 orders | p90_cont | p90_disc | most_common_delay 
--------+----------+----------+-------------------
      8 |      5.3 |        6 |                 0
(1 row)
```

淑芬說：「全部訂單中，最常出現的延遲是 0 個工作天。第 90 百分位數用插值計算是 5.3 天，取實際資料則是 6 天。」

## 第五階段：評定等級並寫回評比表

相關文章：[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[用 enum 限定欄位只能是列出的值](/posts/pg-50-enum/)

```
WITH metrics AS (
 SELECT supplier,
 round(100.0*count(*) FILTER (
   WHERE completed IS NOT NULL AND completed<=due
 ) / count(*),1) AS on_time_pct,
 round(100.0*sum(received)/sum(ordered),1) AS fill_pct
 FROM delivery_demo.results
 GROUP BY supplier
), scored AS (
 SELECT *,round((on_time_pct+fill_pct)/2,1) AS score
 FROM metrics
)
UPDATE delivery_demo.suppliers AS s
SET on_time_pct=x.on_time_pct,
 fill_pct=x.fill_pct,
 score=x.score,
 grade=(CASE
   WHEN x.score>=90 THEN 'A'
   WHEN x.score>=70 THEN 'B'
   WHEN x.score>=40 THEN 'C'
   ELSE 'D'
 END)::delivery_demo.grade
FROM scored AS x
WHERE s.supplier=x.supplier
RETURNING s.supplier,s.score,s.grade;
```

阿哲說：「這次以準時率和交貨滿足率各占一半計算分數，依分數評定等級後，用 UPDATE FROM 寫回供應商評比表。」

```
 supplier | score | grade 
----------+-------+-------
 山嵐茶行 | 100.0 | A
 青山紙品 |  75.0 | B
 港口杯行 |  50.0 | C
 海風茶行 |   8.4 | D
(4 rows)

UPDATE 4
```

老周說：「分數是準時率與滿足率的平均：90 分以上為 A，70 分以上未滿 90 為 B，40 分以上未滿 70 為 C，其餘為 D。四家分別得到 A、B、C、D。」

## 第六階段：產生並匯出排名報表

相關文章：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用 ORDER BY 照數量排](/posts/pg-03-order-by/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[綜合演練十：茶葉禮盒的原料需求](/posts/pg-180-integrated-gift-box-materials/)

```
SELECT rank() OVER (ORDER BY score DESC) AS ranking,
 supplier,on_time_pct,fill_pct,score,grade,
 ntile(2) OVER (ORDER BY score DESC,supplier) AS half
FROM delivery_demo.suppliers
ORDER BY ranking,supplier;
```

淑芬說：「產生供應商排名表，並依分數由高到低分成兩組。」

```
 ranking | supplier | on_time_pct | fill_pct | score | grade | half 
---------+----------+-------------+----------+-------+-------+------
       1 | 山嵐茶行 |       100.0 |    100.0 | 100.0 | A     |    1
       2 | 青山紙品 |        50.0 |    100.0 |  75.0 | B     |    1
       3 | 港口杯行 |         0.0 |    100.0 |  50.0 | C     |    2
       4 | 海風茶行 |         0.0 |     16.7 |   8.4 | D     |    2
(4 rows)
```

阿哲說：「山嵐茶行第一，青山紙品第二，這兩家在前半組；港口杯行和海風茶行在後半組。ntile 依排序分成家數相近的兩組。」

```
COPY (
 SELECT rank() OVER (ORDER BY score DESC) AS ranking,
 supplier,on_time_pct,fill_pct,score,grade
 FROM delivery_demo.suppliers
 ORDER BY ranking,supplier
) TO STDOUT WITH (FORMAT csv, HEADER);
```

老周說：「把排名報表匯出成 CSV。」

```
ranking,supplier,on_time_pct,fill_pct,score,grade
1,山嵐茶行,100.0,100.0,100.0,A
2,青山紙品,50.0,100.0,75.0,B
3,港口杯行,0.0,100.0,50.0,C
4,海風茶行,0.0,16.7,8.4,D
```

淑芬說：「CSV 匯出了四家供應商的排名、準時率、滿足率、分數和等級。」

## 第七階段：退回交易並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

阿哲說：「演練結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('delivery_demo') IS NULL AS demo_removed;
```

淑芬說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，delivery_demo 和裡面的資料及列舉型別都已經不在了。」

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

老周說：「這次山嵐茶行排名第一。港口杯行雖然交齊了數量，兩張訂單卻都延遲；海風茶行還有兩張訂單沒有交齊。P99 的到貨紀錄也還需要確認。」

淑芬說：「配對到貨紀錄後，要把同一張採購單的分批到貨合併計算，完全沒有到貨的採購單也要保留，評比才不會漏掉最需要追蹤的訂單。」

阿哲說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十七篇終端機畫面：綜合演練十一：供應商交貨績效評比](/images/posts/pg-181-integrated-supplier-delivery-scorecard/terminal.png)
