---
title: "用 CASE 把數量分成幾類"
date: 2026-12-28T22:18:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "CASE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想在進貨數量旁邊直接寫上多、中、少。阿哲用 CASE 依條件決定要寫哪一個字，再把分出來的類別拿來分組、排序，也用在供應商和檢視上。"
---

上一篇：[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)

# 用 CASE 把數量分成幾類

淑芬看著進貨的數量。

「有的多，有的少。」她說。「如果只照數字排，我還是要自己在心裡分成幾類。能不能直接在結果旁邊寫上多、中、少。」

老周說：「帳上我們也會這樣標。數量到了某個程度寫多，中間寫中，再少就寫少。查出來的時候旁邊有這個字，比較好對。」

阿哲說：「可以。`CASE` 就是依條件決定要寫哪一個字。條件從上往下看，第一個成立的就用那個結果，後面的不再看。」

```
psql -d island_light
```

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

阿哲說：「進貨還是這五筆。先在每一筆旁邊加上類別。」

```
SELECT item, qty, supplier, CASE WHEN qty >= 40 THEN '多' WHEN qty >= 28 THEN '中' ELSE '少' END AS qty_level FROM purchase ORDER BY item;
```

```
  item  | qty | supplier | qty_level 
--------+-----+----------+-----------
 咖啡豆 |  12 | 山嵐茶行 | 少
 攪拌棒 |  80 | 青山紙品 | 多
 糖包   |  30 | 青山紙品 | 中
 紙杯   |  40 | 青山紙品 | 多
 茶包   |  28 | 山嵐茶行 | 中
(5 rows)
```

淑芬說：「`CASE WHEN qty >= 40 THEN '多'` 是數量至少 40 就寫多。沒有到 40 的，再看 `WHEN qty >= 28 THEN '中'`，至少 28 就寫中。兩個都不成立，就用 `ELSE '少'`。`END` 表示這一段結束，`AS qty_level` 替這一欄取名字。」

老周說：「所以攪拌棒 80 和紙杯 40 是多，糖包 30 和茶包 28 是中，咖啡豆 12 是少。紙杯剛好 40，茶包剛好 28，都算在門檻那一邊。」

```
SELECT CASE WHEN qty >= 40 THEN '多' WHEN qty >= 28 THEN '中' ELSE '少' END AS qty_level, count(*) AS purchase_count, sum(qty) AS total_qty FROM purchase GROUP BY qty_level ORDER BY qty_level;
```

```
 qty_level | purchase_count | total_qty 
-----------+----------------+-----------
 中        |              2 |        58
 多        |              2 |       120
 少        |              1 |        12
(3 rows)
```

阿哲說：「`CASE` 算出來的名字也可以拿來分組。`GROUP BY qty_level` 把同一類放在一起。中有 2 筆，數量合計 58。多有 2 筆，合計 120。少有 1 筆，合計 12。」

淑芬說：「排在前面的是中，不是多。`ORDER BY qty_level` 是照字排，不是照多、中、少的意思排。」

```
SELECT item, qty, CASE WHEN qty >= 40 THEN '多' WHEN qty >= 28 THEN '中' ELSE '少' END AS qty_level FROM purchase ORDER BY CASE WHEN qty >= 40 THEN 1 WHEN qty >= 28 THEN 2 ELSE 3 END, item;
```

```
  item  | qty | qty_level 
--------+-----+-----------
 攪拌棒 |  80 | 多
 紙杯   |  40 | 多
 糖包   |  30 | 中
 茶包   |  28 | 中
 咖啡豆 |  12 | 少
(5 rows)
```

老周說：「如果要照多、中、少來排，可以在 `ORDER BY` 裡再寫一個 `CASE`，多給 1，中給 2，少給 3。同一個數字時再照品名排。結果就是攪拌棒、紙杯、糖包、茶包、咖啡豆。」

```
SELECT item, supplier, CASE supplier WHEN '青山紙品' THEN '紙品' WHEN '山嵐茶行' THEN '茶飲' ELSE '其他' END AS kind FROM purchase ORDER BY item;
```

```
  item  | supplier | kind 
--------+----------+------
 咖啡豆 | 山嵐茶行 | 茶飲
 攪拌棒 | 青山紙品 | 紙品
 糖包   | 青山紙品 | 紙品
 紙杯   | 青山紙品 | 紙品
 茶包   | 山嵐茶行 | 茶飲
(5 rows)
```

阿哲說：「`CASE` 還有另一種寫法。`CASE supplier WHEN '青山紙品'` 是拿供應商去對後面的值，相等就用那個結果。青山紙品寫成紙品，山嵐茶行寫成茶飲，都對不上就寫其他。這五筆裡沒有其他。」

```
SELECT name, city, purchase_count, CASE WHEN purchase_count = 0 THEN '還沒有進貨' ELSE '已有進貨' END AS status FROM vendor_purchase_count ORDER BY name;
```

```
   name   | city | purchase_count |   status   
----------+------+----------------+------------
 山嵐茶行 | 台中 |              2 | 已有進貨
 港口杯行 | 基隆 |              0 | 還沒有進貨
 青山紙品 | 台北 |              3 | 已有進貨
(3 rows)
```

淑芬說：「`CASE` 也可以用在檢視上。`vendor_purchase_count` 記著每家供應商的進貨筆數。筆數是 0 就寫還沒有進貨，不然就寫已有進貨。港口杯行在基隆，筆數是 0，所以是還沒有進貨。山嵐茶行 2 筆、青山紙品 3 筆，都是已有進貨。」

```
SELECT CASE WHEN purchase_count = 0 THEN '還沒有進貨' ELSE '已有進貨' END AS status, count(*) AS vendor_count FROM vendor_purchase_count GROUP BY status ORDER BY status;
```

```
   status   | vendor_count 
------------+--------------
 已有進貨   |            2
 還沒有進貨 |            1
(2 rows)
```

老周說：「這個類別也可以拿來數供應商。已有進貨的有 2 家，還沒有進貨的有 1 家。」

```
island_light=> WITH leveled AS (
island_light(> SELECT item, qty,
island_light(> CASE WHEN qty >= 40 THEN '多' WHEN qty >= 28 THEN '中' ELSE '少' END AS qty_level
island_light(> FROM purchase)
island_light-> SELECT qty_level, count(*) AS purchase_count, sum(qty) AS total_qty
island_light-> FROM leveled
island_light-> GROUP BY qty_level
island_light-> ORDER BY qty_level;
```

```
 qty_level | purchase_count | total_qty 
-----------+----------------+-----------
 中        |              2 |        58
 多        |              2 |       120
 少        |              1 |        12
(3 rows)
```

阿哲說：「上一篇的 `WITH` 也可以接上 `CASE`。先把加上類別的查詢取名為 `leveled`，後面再依 `qty_level` 分組。結果和剛才直接分組一樣，中 2 筆合計 58，多 2 筆合計 120，少 1 筆合計 12。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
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
\q
```

淑芬把這幾句寫在一起。「`CASE` 依條件決定要寫哪一個字。`WHEN` 從上往下看，第一個成立的就用，都不成立就用 `ELSE`。數量可以分成多、中、少，供應商可以對成紙品或茶飲，檢視上的筆數可以寫成已有進貨或還沒有進貨。分出來的類別可以拿來分組，也可以在 `ORDER BY` 裡換成數字，照自己要的順序排。」

老周說：「這些類別只出現在查詢結果裡，不會寫回資料表。這幾句都只是查，進貨仍然是五筆，茶包仍然是 28，兩個檢視也都還在。」

下面是實際在終端機跑過的畫面。

![第二十九篇終端機畫面：用 CASE 把數量分成幾類](/images/posts/pg-13-case/terminal.png)
