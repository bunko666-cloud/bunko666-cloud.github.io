---
title: "用 range_intersect_agg 找出多份合約的共同期間"
date: 2026-12-29T07:44:15+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "範圍", "range_intersect_agg"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 RETURNING 同時取得修改前後的資料，這一篇用 range_intersect_agg 找出多份供應合約共同有效的期間，再用 range_agg 合併期間並找出沒有涵蓋的日期。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)

# 用 range_intersect_agg 找出多份合約的共同期間

淑芬說：「我想找一段時間，讓幾份供應合約同時有效，方便安排推出新的商品。」

阿哲說：「可以用 range_intersect_agg，它會算出多個範圍共同的部分。若想把期間合併起來，則可以用 range_agg。」

老周說：「那我們準備幾份期間不同的合約。」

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

```
CREATE TABLE supply_period_demo (supplier text, contract text, period daterange);
```

老周說：「建立供貨期間示範表 supply_period_demo。」

```
CREATE TABLE
```

```
INSERT INTO supply_period_demo VALUES
 ('山嵐茶行','咖啡豆','[2027-01-01,2027-03-01)'),
 ('山嵐茶行','茶包','[2027-02-01,2027-04-01)'),
 ('青山紙品','紙杯','[2027-01-10,2027-02-10)'),
 ('青山紙品','糖包','[2027-02-10,2027-03-10)'),
 ('港口杯行','杯蓋','[2027-01-15,2027-04-15)');
```

淑芬說：「放入五份合約。期間包含開始日，不包含結束日。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT * FROM supply_period_demo ORDER BY supplier, period;
```

老周說：「看看這些合約。」

```
 supplier | contract |         period          
----------+----------+-------------------------
 山嵐茶行 | 咖啡豆   | [2027-01-01,2027-03-01)
 山嵐茶行 | 茶包     | [2027-02-01,2027-04-01)
 港口杯行 | 杯蓋     | [2027-01-15,2027-04-15)
 青山紙品 | 紙杯     | [2027-01-10,2027-02-10)
 青山紙品 | 糖包     | [2027-02-10,2027-03-10)
(5 rows)
```

淑芬說：「山嵐茶行和青山紙品各有兩份，港口杯行有一份。」

```
SELECT range_intersect_agg(period) AS common_period
FROM supply_period_demo
WHERE supplier IN ('山嵐茶行','港口杯行');
```

阿哲說：「找出山嵐茶行和港口杯行共同有效的期間。」

```
      common_period      
-------------------------
 [2027-02-01,2027-03-01)
(1 row)
```

老周說：「共同期間是 2027 年 2 月 1 日到 3 月 1 日，不包含 3 月 1 日。」

```
SELECT supplier, range_intersect_agg(period) AS common_period
FROM supply_period_demo
GROUP BY supplier ORDER BY supplier;
```

淑芬說：「依供應商分別計算。」

```
 supplier |      common_period      
----------+-------------------------
 山嵐茶行 | [2027-02-01,2027-03-01)
 港口杯行 | [2027-01-15,2027-04-15)
 青山紙品 | empty
(3 rows)
```

阿哲說：「山嵐茶行是整個 2 月，港口杯行只有一份合約，所以就是它自己的期間。青山紙品是 empty，因為它的兩份合約在 2 月 10 日銜接，沒有共同的一天。」

```
SELECT range_intersect_agg(period) AS common_period,
 isempty(range_intersect_agg(period)) AS no_common_day
FROM supply_period_demo;
```

老周說：「把全部合約一起計算。」

```
 common_period | no_common_day 
---------------+---------------
 empty         | t
(1 row)
```

淑芬說：「結果是 empty，isempty 是 t，表示沒有任何一天讓五份合約同時有效。」

```
SELECT supplier,
 range_agg(period) AS combined_periods,
 '[2027-01-01,2027-05-01)'::daterange::datemultirange
   - range_agg(period) AS uncovered_periods
FROM supply_period_demo
GROUP BY supplier ORDER BY supplier;
```

阿哲說：「用 range_agg 合併每家供應商的期間，再找出 1 月到 4 月之間沒有涵蓋的日期。」

```
 supplier |     combined_periods      |                 uncovered_periods                 
----------+---------------------------+---------------------------------------------------
 山嵐茶行 | {[2027-01-01,2027-04-01)} | {[2027-04-01,2027-05-01)}
 港口杯行 | {[2027-01-15,2027-04-15)} | {[2027-01-01,2027-01-15),[2027-04-15,2027-05-01)}
 青山紙品 | {[2027-01-10,2027-03-10)} | {[2027-01-01,2027-01-10),[2027-03-10,2027-05-01)}
(3 rows)
```

老周說：「山嵐茶行的兩份合約合併成 1 月 1 日到 4 月 1 日。青山紙品合併成 1 月 10 日到 3 月 10 日。港口杯行在 1 月 15 日之前和 4 月 15 日之後沒有合約。相減時兩邊都要是多重範圍，所以先轉換了前面的日期範圍。」

```
SELECT range_intersect_agg(period) AS common_period,
 upper(range_intersect_agg(period))
   - lower(range_intersect_agg(period)) AS days
FROM supply_period_demo
WHERE supplier IN ('山嵐茶行','港口杯行')
   OR (supplier = '青山紙品' AND contract = '糖包');
```

淑芬說：「只用青山紙品的糖包合約，加上另外兩家供應商，計算共同期間有幾天。」

```
      common_period      | days 
-------------------------+------
 [2027-02-10,2027-03-01) |   19
(1 row)
```

阿哲說：「共同期間從 2 月 10 日到 3 月 1 日，共 19 天。」

```
SELECT range_intersect_agg(period) AS common_period
FROM supply_period_demo WHERE supplier = '不存在';
```

老周說：「看看查不到任何合約時會得到什麼。」

```
 common_period 
---------------
 
(1 row)
```

淑芬說：「結果是空值，和有資料但沒有共同期間時得到的 empty 不同。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.supply_period_demo') IS NULL AS removed;
```

淑芬說：「確認示範資料表。」

```
 removed 
---------
 t
(1 row)
```

阿哲說：「結果是 t，示範資料表已經不在了。」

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

老周說：「要找所有期間都重疊的部分，可以用 range_intersect_agg；要把重疊或相接的期間合起來，可以用 range_agg。」

淑芬說：「這次山嵐茶行和港口杯行的共同期間是整個 2 月，加上糖包合約後剩 19 天。」

阿哲說：「也要分清楚 empty 和空值，前者代表範圍沒有交集，後者出現在這次沒有任何資料的查詢。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十六篇終端機畫面：用 range_intersect_agg 找出多份合約的共同期間](/images/posts/pg-140-range-intersect-agg/terminal.png)
