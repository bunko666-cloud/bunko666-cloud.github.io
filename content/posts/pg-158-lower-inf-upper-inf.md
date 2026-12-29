---
title: "用 lower_inf 和 upper_inf 找出沒有起訖限制的優惠"
date: 2026-12-29T08:36:54+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "範圍型別", "lower_inf", "upper_inf"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 num_nonnulls 確保供應商至少有一種聯絡方式，這一篇用 lower_inf 和 upper_inf 找出沒有起始日或結束日的優惠期間，並比較空範圍、空值和明確寫入無限日期的差別。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 num_nonnulls 確保供應商至少有一種聯絡方式](/posts/pg-157-num-nonnulls/)

# 用 lower_inf 和 upper_inf 找出沒有起訖限制的優惠

淑芬說：「有些優惠很早就開始了，有些優惠還沒決定哪天結束，我想把這些找出來。」

阿哲說：「可以用 daterange 記錄優惠期間，再用 lower_inf 和 upper_inf 判斷哪一端沒有設定邊界。」

老周說：「我們用幾筆示範優惠試試看。」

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
CREATE TABLE promo_demo (
 id integer PRIMARY KEY,
 name text,
 period daterange
);
```

老周說：「建立優惠示範表，用 daterange 存放優惠期間。」

```
CREATE TABLE
```

```
INSERT INTO promo_demo VALUES
 (1,'舊客優惠',daterange(NULL,'2026-12-01')),
 (2,'十二月優惠',daterange('2026-12-01','2027-01-01')),
 (3,'會員優惠',daterange('2026-12-15',NULL)),
 (4,'基本優惠',daterange(NULL,NULL)),
 (5,'停用優惠','empty');
```

淑芬說：「放入五筆示範優惠，沒有邊界的那一端填 NULL，停用的優惠則用空範圍。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT id, name, period,
 lower_inf(period) AS no_start,
 upper_inf(period) AS no_end
FROM promo_demo ORDER BY id;
```

老周說：「檢查每個優惠期間的兩端。」

```
 id |    name    |         period          | no_start | no_end 
----+------------+-------------------------+----------+--------
  1 | 舊客優惠   | (,2026-12-01)           | t        | f
  2 | 十二月優惠 | [2026-12-01,2027-01-01) | f        | f
  3 | 會員優惠   | [2026-12-15,)           | f        | t
  4 | 基本優惠   | (,)                     | t        | t
  5 | 停用優惠   | empty                   | f        | f
(5 rows)
```

淑芬說：「舊客優惠沒有起始邊界，會員優惠沒有結束邊界，基本優惠兩端都沒有。十二月優惠和停用優惠的兩項結果都是 f。」

```
SELECT id, name, period
FROM promo_demo
WHERE lower_inf(period) OR upper_inf(period)
ORDER BY id;
```

阿哲說：「篩選出至少一端沒有邊界的優惠。」

```
 id |   name   |    period     
----+----------+---------------
  1 | 舊客優惠 | (,2026-12-01)
  3 | 會員優惠 | [2026-12-15,)
  4 | 基本優惠 | (,)
(3 rows)
```

老周說：「只有舊客優惠、會員優惠和基本優惠三筆。」

```
SELECT id, name, period
FROM promo_demo
WHERE period @> DATE '2027-01-01'
ORDER BY id;
```

淑芬說：「看看 2027 年 1 月 1 日有哪些優惠有效。」

```
 id |   name   |    period     
----+----------+---------------
  3 | 會員優惠 | [2026-12-15,)
  4 | 基本優惠 | (,)
(2 rows)
```

阿哲說：「只有會員優惠和基本優惠。十二月優惠的結束邊界就是這一天，不包含這一天。」

```
SELECT id, period,
 lower(period) AS start_day,
 upper(period) AS end_day,
 lower_inf(period) AS no_start,
 upper_inf(period) AS no_end,
 isempty(period) AS is_empty,
 period IS NULL AS is_null
FROM (VALUES
 (1,'empty'::daterange),
 (2,NULL::daterange),
 (3,daterange('2026-12-01','infinity'))
) AS s(id, period)
ORDER BY id;
```

老周說：「再比較空範圍、整個欄位是空值，以及上界明確寫成 infinity 的情況。」

```
 id |        period         | start_day  | end_day  | no_start | no_end | is_empty | is_null 
----+-----------------------+------------+----------+----------+--------+----------+---------
  1 | empty                 |            |          | f        | f      | t        | f
  2 |                       |            |          |          |        |          | t
  3 | [2026-12-01,infinity) | 2026-12-01 | infinity | f        | f      | f        | f
(3 rows)
```

淑芬說：「空範圍的上下界檢查都是 f，isempty 是 t。整個欄位是空值時，這些函式也回傳空值。上界寫成 infinity 時，upper 會取出 infinity，upper_inf 則是 f，因為這個範圍明確設定了上界。」

```
UPDATE promo_demo
SET period = daterange(lower(period),'2027-02-01')
WHERE id = 3
RETURNING id, name, period, upper_inf(period) AS no_end;
```

阿哲說：「替會員優惠補上結束邊界，保留原本的起始日。」

```
 id |   name   |         period          | no_end 
----+----------+-------------------------+--------
  3 | 會員優惠 | [2026-12-15,2027-02-01) | f
(1 row)

UPDATE 1
```

老周說：「會員優惠從 2026 年 12 月 15 日持續到 2027 年 2 月 1 日之前，upper_inf 變成 f。」

```
SELECT count(*) FILTER (WHERE lower_inf(period)) AS no_start,
 count(*) FILTER (WHERE upper_inf(period)) AS no_end,
 count(*) FILTER (WHERE isempty(period)) AS empty_ranges
FROM promo_demo;
```

淑芬說：「統計剩下還有多少優惠沒有起始或結束邊界。」

```
 no_start | no_end | empty_ranges 
----------+--------+--------------
        2 |      1 |            1
(1 row)
```

阿哲說：「沒有起始邊界的有兩筆，沒有結束邊界的剩一筆，另外有一筆空範圍。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.promo_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，示範資料表已經不在了。」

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

淑芬說：「要找沒有開始或沒有結束限制的優惠，直接用 lower_inf 和 upper_inf 篩選就很清楚。」

阿哲說：「停用優惠的空範圍兩項也都是 f，所以還要搭配 isempty，才能和有起訖日期的優惠分開。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十四篇終端機畫面：用 lower_inf 和 upper_inf 找出沒有起訖限制的優惠](/images/posts/pg-158-lower-inf-upper-inf/terminal.png)
