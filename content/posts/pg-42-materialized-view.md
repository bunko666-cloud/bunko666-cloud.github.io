---
title: "把查詢結果存成實體化檢視"
date: 2026-12-29T00:32:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "實體化檢視", "MATERIALIZED VIEW"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用暫存表先放中間結果，這一篇把查詢結果存成實體化檢視。阿哲先用 dv 和 dm 看目前的檢視和實體化檢視，再在交易裡用 CREATE MATERIALIZED VIEW AS SELECT 把 purchase 接上 vendor 依供應商算出的筆數和數量合計，存成 supplier_total_mv。接著查詢實體化檢視，用 dm 看到它列在實體化檢視的清單裡，用 d 看它的欄位。然後在同一個交易裡把咖啡豆的數量從 12 改成 20，一般檢視 purchase_with_city 立刻看到 20，實體化檢視裡山嵐茶行的合計仍是 40，執行 REFRESH MATERIALIZED VIEW 以後才變成 48。最後 ROLLBACK，實體化檢視消失，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用暫存表先放中間結果](/posts/pg-41-temp-table/)

# 把查詢結果存成實體化檢視

老周拿著一張依供應商整理的合計表，問：「這張合計表每次打開都要重新算一次嗎。如果來源的資料很多，算一次要等比較久，可以先把算好的結果存起來嗎。」

阿哲說：「可以，用實體化檢視。之前〈把常看的查詢存成檢視〉那一篇的一般檢視，只存查詢的寫法，每次查詢檢視的時候，都會重新去讀來源的資料表。實體化檢視不一樣，它會把查詢的結果真的存起來，之後查詢的時候直接讀存好的結果。來源的資料改變以後，存好的結果不會跟著變，要執行 REFRESH，重新算一次，才會換成新的結果。」

淑芬說：「那今天就來看看，來源改了以後，實體化檢視是不是真的還停在舊的結果。」

阿哲說：「好。今天建立實體化檢視和修改資料，都放在同一個交易裡，最後用 ROLLBACK 退回，purchase 和 vendor 會回到原來的樣子。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先用 \dv 看看目前有哪些一般檢視。」

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「有 purchase_with_city 和 vendor_purchase_count 兩個一般檢視。」

阿哲說：「對。實體化檢視不會出現在 \dv 的清單裡，要看實體化檢視，用 \dm。」

```
\dm
```

```
Did not find any materialized views.
```

老周說：「目前還沒有實體化檢視。」

阿哲說：「對。先開始交易，再建立實體化檢視。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「把 purchase 接上 vendor，依供應商和城市算出筆數和數量合計，存成實體化檢視 supplier_total_mv。寫法和建立一般檢視很像，只是在 CREATE 後面多了 MATERIALIZED。」

```
CREATE MATERIALIZED VIEW supplier_total_mv AS SELECT p.supplier, v.city, count(*) AS n, sum(p.qty) AS total_qty FROM purchase p JOIN vendor v ON p.supplier = v.name GROUP BY p.supplier, v.city;
```

```
SELECT 2
```

淑芬說：「回應是 SELECT 2，表示存進去 2 筆結果。」

阿哲說：「對，建立的時候就會先算一次，把結果存起來。來查詢這個實體化檢視。」

```
SELECT supplier, city, n, total_qty FROM supplier_total_mv ORDER BY supplier;
```

```
 supplier | city | n | total_qty 
----------+------+---+-----------
 山嵐茶行 | 台中 | 2 |        40
 青山紙品 | 台北 | 3 |       150
(2 rows)
```

老周說：「山嵐茶行在台中，2 筆，合計 40。青山紙品在台北，3 筆，合計 150。港口杯行沒有進貨，所以沒有出現。」

阿哲說：「再用 \dm 看看。」

```
\dm
```

```
               List of materialized views
 Schema |       Name        |       Type        | Owner 
--------+-------------------+-------------------+-------
 public | supplier_total_mv | materialized view | box
(1 row)
```

淑芬說：「清單的標題是 List of materialized views，列出 supplier_total_mv，Type 是 materialized view。」

阿哲說：「再用 \d 看它的欄位。」

```
\d supplier_total_mv
```

```
    Materialized view "public.supplier_total_mv"
  Column   |  Type  | Collation | Nullable | Default 
-----------+--------+-----------+----------+---------
 supplier  | text   |           |          | 
 city      | text   |           |          | 
 n         | bigint |           |          | 
 total_qty | bigint |           |          | 
```

老周說：「第一行寫著 Materialized view "public.supplier_total_mv"，欄位是 supplier、city、n 和 total_qty。」

淑芬說：「現在來改一下來源的資料，看看實體化檢視會不會跟著變。」

阿哲說：「好，在同一個交易裡，把 purchase 裡咖啡豆的數量從 12 改成 20。」

```
UPDATE purchase SET qty = 20 WHERE item = '咖啡豆';
```

```
UPDATE 1
```

阿哲說：「先查一般檢視 purchase_with_city。」

```
SELECT item, qty, supplier, city FROM purchase_with_city ORDER BY item;
```

```
  item  | qty | supplier | city 
--------+-----+----------+------
 咖啡豆 |  20 | 山嵐茶行 | 台中
 攪拌棒 |  80 | 青山紙品 | 台北
 糖包   |  30 | 青山紙品 | 台北
 紙杯   |  40 | 青山紙品 | 台北
 茶包   |  28 | 山嵐茶行 | 台中
(5 rows)
```

淑芬說：「一般檢視裡的咖啡豆已經是 20 了。」

阿哲說：「對，一般檢視每次查詢都會重新讀 purchase，所以馬上看到改過的數量。再查實體化檢視。」

```
SELECT supplier, city, n, total_qty FROM supplier_total_mv ORDER BY supplier;
```

```
 supplier | city | n | total_qty 
----------+------+---+-----------
 山嵐茶行 | 台中 | 2 |        40
 青山紙品 | 台北 | 3 |       150
(2 rows)
```

老周說：「山嵐茶行的合計還是 40，沒有變成 48。」

阿哲說：「對，實體化檢視讀的是之前存起來的結果，來源改了，存好的結果也不會自己跟著變。要換成新的結果，執行 REFRESH MATERIALIZED VIEW。」

```
REFRESH MATERIALIZED VIEW supplier_total_mv;
```

```
REFRESH MATERIALIZED VIEW
```

```
SELECT supplier, city, n, total_qty FROM supplier_total_mv ORDER BY supplier;
```

```
 supplier | city | n | total_qty 
----------+------+---+-----------
 山嵐茶行 | 台中 | 2 |        48
 青山紙品 | 台北 | 3 |       150
(2 rows)
```

淑芬說：「這一次山嵐茶行的合計變成 48 了，就是 20 加上茶包的 28。」

老周說：「所以實體化檢視看到的，是上一次建立或 REFRESH 的時候算出來的結果。」

阿哲說：「對，這就是它和一般檢視最大的不同。今天的修改都在交易裡，現在用 ROLLBACK 退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

```
\dm
```

```
Did not find any materialized views.
```

淑芬說：「又回到沒有實體化檢視的狀態了。」

```
SELECT supplier, city, n, total_qty FROM supplier_total_mv ORDER BY supplier;
```

```
ERROR:  relation "supplier_total_mv" does not exist
LINE 1: SELECT supplier, city, n, total_qty FROM supplier_total_mv O...
                                                 ^
```

老周說：「查詢 supplier_total_mv 出現 relation does not exist，表示找不到它。LINE 那一行最後是 O...，是 psql 把比較長的那一行後面省略掉了。」

淑芬說：「最後確認一下資料。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

```
\ds
```

```
Did not find any sequences.
```

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「咖啡豆回到 12，進貨還是五筆，供應商還是三家。索引和一般檢視都和原來一樣，沒有序號，資料表也只有 purchase 和 vendor 兩張。」

淑芬說：「以後常看、又不需要每次都看到最新數字的合計，就可以先存成實體化檢視，需要新的結果時再 REFRESH。」

阿哲說：「好。今天先學會把查詢結果存成實體化檢視，也看到它要 REFRESH 以後才會換成新的結果。」

下面是實際在終端機跑過的畫面。

![第五十八篇終端機畫面：把查詢結果存成實體化檢視](/images/posts/pg-42-materialized-view/terminal.png)
