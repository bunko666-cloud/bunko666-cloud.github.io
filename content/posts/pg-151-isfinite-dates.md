---
title: "用 isfinite 區分有期限與無期限的合約"
date: 2026-12-29T08:15:56+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "日期", "isfinite", "infinity"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 trim_scale 去掉小數末尾多餘的零，這一篇用 infinity 記錄無期限合約，再用 isfinite 找出一般日期，分類合約狀態並更新合約。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 trim_scale 去掉小數末尾多餘的零](/posts/pg-150-trim-scale/)

# 用 isfinite 區分有期限與無期限的合約

淑芬說：「有些供應合約沒有期限，有些則是還沒登記結束日期，這兩種情況要怎麼分開記錄？」

阿哲說：「無期限可以記成 infinity，還沒登記就保留空值，再用 isfinite 分辨一般日期。」

老周說：「我們準備幾份不同狀態的合約。」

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
CREATE TABLE contract_end_demo (
 id integer PRIMARY KEY,
 supplier text,
 end_date date
);
```

老周說：「建立合約結束日期示範表 contract_end_demo。」

```
CREATE TABLE
```

```
INSERT INTO contract_end_demo VALUES
 (1,'山嵐茶行','2027-02-28'),
 (2,'青山紙品','infinity'),
 (3,'港口杯行','2026-12-31'),
 (4,'未知供應商',NULL),
 (5,'舊供應商','-infinity');
```

淑芬說：「放入五份合約，包含一般日期、infinity、空值，以及 -infinity。這裡用 -infinity 示範比所有一般日期都早的值。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT * FROM contract_end_demo ORDER BY end_date NULLS LAST, id;
```

老周說：「依結束日期由早到晚排序，空值放在最後。」

```
 id |  supplier  |  end_date  
----+------------+------------
  5 | 舊供應商   | -infinity
  3 | 港口杯行   | 2026-12-31
  1 | 山嵐茶行   | 2027-02-28
  2 | 青山紙品   | infinity
  4 | 未知供應商 | 
(5 rows)
```

淑芬說：「最早的是 -infinity，接著是兩個一般日期，然後是 infinity，最後是空值。」

```
SELECT id, supplier, end_date,
 isfinite(end_date) AS finite_date
FROM contract_end_demo ORDER BY id;
```

阿哲說：「用 isfinite 檢查每一個日期。」

```
 id |  supplier  |  end_date  | finite_date 
----+------------+------------+-------------
  1 | 山嵐茶行   | 2027-02-28 | t
  2 | 青山紙品   | infinity   | f
  3 | 港口杯行   | 2026-12-31 | t
  4 | 未知供應商 |            | 
  5 | 舊供應商   | -infinity  | f
(5 rows)
```

老周說：「山嵐茶行和港口杯行是 t。infinity 和 -infinity 都是 f，空值的檢查結果仍是空值。」

```
SELECT id, supplier, end_date,
 end_date - DATE '2027-01-01' AS days_left
FROM contract_end_demo
WHERE isfinite(end_date)
ORDER BY id;
```

淑芬說：「只取一般日期，計算距離 2027 年 1 月 1 日還有幾天。」

```
 id | supplier |  end_date  | days_left 
----+----------+------------+-----------
  1 | 山嵐茶行 | 2027-02-28 |        58
  3 | 港口杯行 | 2026-12-31 |        -1
(2 rows)
```

阿哲說：「山嵐茶行還有 58 天。港口杯行是 -1，表示前一天就已經結束。」

```
SELECT id, supplier, end_date,
 end_date + 1 AS next_day
FROM contract_end_demo
ORDER BY id;
```

老周說：「替每個結束日期加一天。」

```
 id |  supplier  |  end_date  |  next_day  
----+------------+------------+------------
  1 | 山嵐茶行   | 2027-02-28 | 2027-03-01
  2 | 青山紙品   | infinity   | infinity
  3 | 港口杯行   | 2026-12-31 | 2027-01-01
  4 | 未知供應商 |            | 
  5 | 舊供應商   | -infinity  | -infinity
(5 rows)
```

淑芬說：「山嵐茶行從 2 月 28 日變成 3 月 1 日，infinity 和 -infinity 加一天後仍維持原值。」

```
SELECT id, supplier,
 CASE
   WHEN end_date IS NULL THEN '未登記'
   WHEN end_date = DATE 'infinity' THEN '無期限'
   WHEN end_date = DATE '-infinity' THEN '早已結束'
   WHEN end_date >= DATE '2027-01-01' THEN '仍有效'
   ELSE '已結束'
 END AS status
FROM contract_end_demo
ORDER BY id;
```

阿哲說：「以 2027 年 1 月 1 日為準，把合約分成不同狀態。」

```
 id |  supplier  |  status  
----+------------+----------
  1 | 山嵐茶行   | 仍有效
  2 | 青山紙品   | 無期限
  3 | 港口杯行   | 已結束
  4 | 未知供應商 | 未登記
  5 | 舊供應商   | 早已結束
(5 rows)
```

老周說：「山嵐茶行仍有效，青山紙品無期限，港口杯行已結束，未知供應商未登記，舊供應商早已結束。」

```
UPDATE contract_end_demo
SET end_date = DATE '2027-06-30'
WHERE id = 2
RETURNING id, supplier, end_date, isfinite(end_date) AS finite_date;
```

淑芬說：「青山紙品決定改成有期限的合約，把結束日期改為 2027 年 6 月 30 日。」

```
 id | supplier |  end_date  | finite_date 
----+----------+------------+-------------
  2 | 青山紙品 | 2027-06-30 | t
(1 row)

UPDATE 1
```

阿哲說：「青山紙品的新日期是 2027 年 6 月 30 日，isfinite 現在是 t。」

```
SELECT count(*) FILTER (WHERE isfinite(end_date)) AS finite_dates,
 count(*) FILTER (WHERE NOT isfinite(end_date)) AS infinite_dates,
 count(*) FILTER (WHERE end_date IS NULL) AS missing_dates
FROM contract_end_demo;
```

老周說：「統計修改後各類日期的數量。」

```
 finite_dates | infinite_dates | missing_dates 
--------------+----------------+---------------
            3 |              1 |             1
(1 row)
```

淑芬說：「一般日期 3 筆，無限的日期 1 筆，空值 1 筆。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.contract_end_demo') IS NULL AS demo_removed;
```

淑芬說：「確認示範資料表。」

```
 demo_removed 
--------------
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

老周說：「用 infinity 表示無期限，就能和還沒登記的空值區分開來。」

淑芬說：「要計算剩餘天數時，先用 isfinite 篩選出一般日期，比較容易處理。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十七篇終端機畫面：用 isfinite 區分有期限與無期限的合約](/images/posts/pg-151-isfinite-dates/terminal.png)
