---
title: "用暫存表先放中間結果"
date: 2026-12-29T00:28:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "暫存表", "TEMP TABLE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 EXPLAIN 看查詢怎麼執行，這一篇用暫存表先放中間結果。阿哲在同一個 psql 連線裡，用 CREATE TEMP TABLE AS SELECT 把 purchase 裡數量大於等於 30 的進貨放進暫存表 big_purchase，再把依供應商算出的筆數和數量合計放進暫存表 supplier_total。接著查詢暫存表，把 supplier_total 接回 vendor 帶出城市，並修改 big_purchase 裡的一筆，確認 purchase 原本的資料沒有改變。然後用 dt 看到暫存表列在 pg_temp_37 這個 schema，用 dt pg_temp 星號點星號只列出暫存表，再用 d big_purchase 看暫存表的欄位。最後離開 psql 再重新連線，暫存表已經不在了，並確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 EXPLAIN 看查詢怎麼執行](/posts/pg-40-explain/)

# 用暫存表先放中間結果

淑芬拿著一張草稿，問：「我想先把數量比較多的進貨挑出來，再依供應商算筆數和合計，最後才和供應商的城市放在一起看。中間算出來的結果，可以先放在一個地方嗎。」

阿哲說：「可以，用暫存表。暫存表是只屬於目前這個連線的資料表，建立的時候在 CREATE TABLE 前面加上 TEMP，就可以了。放在暫存表裡的中間結果，可以像一般的資料表一樣查詢、接起來，也可以修改。」

老周說：「那暫存表會不會一直留在資料庫裡，和 purchase、vendor 混在一起。」

阿哲說：「不會。離開這個連線以後，暫存表就會自動消失，不會留下永久的資料表。今天只建立暫存表，不改 purchase 和 vendor 的資料。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先用 \dt 看看目前有哪些資料表。」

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

淑芬說：「只有 purchase 和 vendor 兩張表。」

阿哲說：「對。先把數量大於等於 30 的進貨挑出來，放進暫存表 big_purchase。用 CREATE TEMP TABLE 加上 AS SELECT，就會建立暫存表，並把查詢的結果放進去。」

```
CREATE TEMP TABLE big_purchase AS SELECT item, qty, supplier FROM purchase WHERE qty >= 30;
```

```
SELECT 3
```

老周說：「回應是 SELECT 3，表示放進去 3 筆。」

阿哲說：「對。來查詢這張暫存表。」

```
SELECT item, qty, supplier FROM big_purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

淑芬說：「攪拌棒、糖包和紙杯，數量都大於等於 30，咖啡豆和茶包沒有放進來。」

阿哲說：「對。接著依供應商算筆數和數量合計，放進另一張暫存表 supplier_total。」

```
CREATE TEMP TABLE supplier_total AS SELECT supplier, count(*) AS n, sum(qty) AS total_qty FROM purchase GROUP BY supplier;
```

```
SELECT 2
```

```
SELECT supplier, n, total_qty FROM supplier_total ORDER BY supplier;
```

```
 supplier | n | total_qty 
----------+---+-----------
 山嵐茶行 | 2 |        40
 青山紙品 | 3 |       150
(2 rows)
```

老周說：「山嵐茶行 2 筆，合計 40。青山紙品 3 筆，合計 150。」

淑芬說：「我想把城市也放在旁邊，可以把暫存表和 vendor 接起來嗎。」

阿哲說：「可以，暫存表可以像一般的資料表一樣 JOIN。」

```
SELECT s.supplier, v.city, s.n, s.total_qty FROM supplier_total s JOIN vendor v ON s.supplier = v.name ORDER BY s.supplier;
```

```
 supplier | city | n | total_qty 
----------+------+---+-----------
 山嵐茶行 | 台中 | 2 |        40
 青山紙品 | 台北 | 3 |       150
(2 rows)
```

老周說：「山嵐茶行旁邊是台中，青山紙品旁邊是台北。港口杯行沒有進貨，所以沒有出現。」

淑芬說：「如果我想在中間結果上改一個數字，會不會改到原本的進貨。」

阿哲說：「不會，暫存表裡的資料是另外放的一份。把 big_purchase 裡糖包的數量改成 35 看看。」

```
UPDATE big_purchase SET qty = 35 WHERE item = '糖包';
```

```
UPDATE 1
```

```
SELECT item, qty, supplier FROM big_purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  35 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

淑芬說：「暫存表裡的糖包變成 35 了。原本的 purchase 呢。」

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

老周說：「purchase 裡的糖包還是 30，沒有被改到。」

阿哲說：「對。現在再用 \dt 看看資料表。」

```
\dt
```

```
               List of tables
   Schema   |      Name      | Type  | Owner 
------------+----------------+-------+-------
 pg_temp_37 | big_purchase   | table | box
 pg_temp_37 | supplier_total | table | box
 public     | purchase       | table | box
 public     | vendor         | table | box
(4 rows)
```

淑芬說：「這一次 \dt 列出四張表，多了 big_purchase 和 supplier_total，它們的 Schema 是 pg_temp_37，不是 public。」

阿哲說：「對，在這個版本裡，同一個連線建立的暫存表，\dt 也會列出來。暫存表放在一個專門給暫存表用的 schema，名字是 pg_temp 加上一個數字，這裡是 pg_temp_37。這個數字每次連線可能不一樣。」

老周說：「如果只想看暫存表呢。」

阿哲說：「可以在 \dt 後面加上 pg_temp_*.*，只列出 schema 名字符合 pg_temp_ 開頭的資料表。」

```
\dt pg_temp_*.*
```

```
               List of tables
   Schema   |      Name      | Type  | Owner 
------------+----------------+-------+-------
 pg_temp_37 | big_purchase   | table | box
 pg_temp_37 | supplier_total | table | box
(2 rows)
```

淑芬說：「只剩兩張暫存表了。」

阿哲說：「再用 \d 看 big_purchase 的欄位。」

```
\d big_purchase
```

```
           Table "pg_temp_37.big_purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
```

老周說：「第一行寫著 Table "pg_temp_37.big_purchase"，欄位是 item、qty 和 supplier，和從 purchase 挑出來的欄位一樣。」

阿哲說：「對。接下來離開 psql，再重新連線，看看暫存表還在不在。」

```
\q
```

```
psql -d island_light
```

```
SELECT item, qty, supplier FROM big_purchase ORDER BY item;
```

```
ERROR:  relation "big_purchase" does not exist
LINE 1: SELECT item, qty, supplier FROM big_purchase ORDER BY item;
                                        ^
```

```
SELECT supplier, n, total_qty FROM supplier_total ORDER BY supplier;
```

```
ERROR:  relation "supplier_total" does not exist
LINE 1: SELECT supplier, n, total_qty FROM supplier_total ORDER BY s...
                                           ^
```

淑芬說：「兩張暫存表都出現 relation does not exist，表示找不到這張表。」

阿哲說：「對，上一個連線結束以後，那兩張暫存表就跟著消失了。第二個錯誤的 LINE 那一行最後是 s...，是 psql 把比較長的那一行後面省略掉了。」

```
\dt pg_temp_*.*
```

```
Did not find any tables named "pg_temp_*.*".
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

老周說：「新的連線裡沒有暫存表，\dt 又只剩 purchase 和 vendor。」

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

老周說：「進貨還是五筆，供應商還是三家。索引和檢視都和原來一樣，沒有序號，資料表也只有 purchase 和 vendor 兩張。」

淑芬說：「以後要分好幾步算的時候，就可以先把中間結果放進暫存表，算完離開就好，不用另外整理。」

阿哲說：「好。今天先學會用暫存表放中間結果，也看到暫存表只屬於建立它的那個連線。」

下面是實際在終端機跑過的畫面。

![第五十七篇終端機畫面：用暫存表先放中間結果](/images/posts/pg-41-temp-table/terminal.png)
