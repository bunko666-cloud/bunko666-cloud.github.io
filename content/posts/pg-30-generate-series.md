---
title: "用 generate_series 產生一串數字"
date: 2026-12-28T23:36:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "generate_series", "日期"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想要一串連續的數字，也想要一週的日期清單，不想一個一個手打。阿哲用 generate_series 示範，從 1 到 5、從 2 到 10 每次加 2，再把產生的結果當成一張表，替欄位取名字並算出平方。日期的部分從 2026-12-28 到 2027-01-03，每天一列，結果帶著時間，轉成 date 之後只剩日期，也可以一起列出星期幾。全程只讀取，最後確認資料沒有改變。"
---

上一篇：[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)

# 用 generate_series 產生一串數字

淑芬在紙上寫著 1、2、3、4、5，抬頭問阿哲。

「我想要一串連續的數字，之後也想要一份從這週一到下週日的日期清單。如果一個一個用手打，數字少還好，日期一多就容易漏掉或寫錯。」

阿哲說：「這種一串連續的值，可以交給 generate_series 來產生。給它起點和終點，它就會從起點一路數到終點，每一個值一列。」

老周說：「不用先準備一張表放這些數字嗎。」

阿哲說：「不用，generate_series 本身就會產生這些列，也不會去讀我們的資料表。今天全程只查詢，不寫入。先進到 `island_light`，先看一下進貨。」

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

淑芬說：「進貨有五筆，和平常一樣。」

阿哲說：「先產生 1 到 5。」

```
SELECT generate_series(1, 5);
```

```
 generate_series 
-----------------
               1
               2
               3
               4
               5
(5 rows)
```

老周說：「1、2、3、4、5，五列，起點和終點都有包含在裡面。」

淑芬說：「如果不是每次加 1，而是只要偶數呢。」

阿哲說：「可以給第三個數字，表示每次增加多少。從 2 到 10，每次加 2。」

```
SELECT generate_series(2, 10, 2);
```

```
 generate_series 
-----------------
               2
               4
               6
               8
              10
(5 rows)
```

淑芬說：「2、4、6、8、10，剛好都是偶數。」

阿哲說：「第三個數字就是間隔。沒有寫的時候，間隔是 1。」

老周說：「欄位名稱寫著 generate_series，如果後面要拿這些數字來計算，這樣不太好認。」

阿哲說：「可以把 generate_series 放在 FROM 後面，當成一張表來用，再替它和它的欄位取名字。寫成 AS g(n)，g 是這張表的名字，n 是欄位的名字。」

```
SELECT * FROM generate_series(1, 5) AS g(n);
```

```
 n 
---
 1
 2
 3
 4
 5
(5 rows)
```

淑芬說：「欄位名稱變成 n 了。」

阿哲說：「有了名字，就可以在 SELECT 裡用 n 來計算。例如算出每個數字的平方。」

```
SELECT n, n * n AS square FROM generate_series(1, 5) AS n;
```

```
 n | square 
---+--------
 1 |      1
 2 |      4
 3 |      9
 4 |     16
 5 |     25
(5 rows)
```

老周說：「1、4、9、16、25。這裡 AS n 只寫了一個名字，欄位也就叫 n。」

阿哲說：「對，只取一個名字時，這個名字同時當作表和欄位的名字。平方那一欄我取名為 square。」

淑芬說：「那日期呢。我想要 2026 年 12 月 28 日到 2027 年 1 月 3 日，每天一列。」

阿哲說：「日期也可以用 generate_series。起點和終點寫日期，第三個位置寫間隔，這裡是 interval '1 day'，也就是每天。」

```
SELECT generate_series(date '2026-12-28', date '2027-01-03', interval '1 day');
```

```
    generate_series     
------------------------
 2026-12-28 00:00:00+08
 2026-12-29 00:00:00+08
 2026-12-30 00:00:00+08
 2026-12-31 00:00:00+08
 2027-01-01 00:00:00+08
 2027-01-02 00:00:00+08
 2027-01-03 00:00:00+08
(7 rows)
```

老周說：「七天都在，從 12 月 28 日到 1 月 3 日，跨過了年底。不過每一列後面都多了 00:00:00+08。」

阿哲說：「我們寫的是 date，但這裡的結果是 timestamp with time zone，也就是帶時區的時間，所以後面多了時間和時區。只要日期的話，在後面加上 ::date，轉成日期。」

```
SELECT generate_series(date '2026-12-28', date '2027-01-03', interval '1 day')::date AS day;
```

```
    day     
------------
 2026-12-28
 2026-12-29
 2026-12-30
 2026-12-31
 2027-01-01
 2027-01-02
 2027-01-03
(7 rows)
```

淑芬說：「這樣就只剩日期了，看起來清爽多了。」

老周說：「如果每一天旁邊也想知道是星期幾呢。」

阿哲說：「把日期的 generate_series 放在 FROM 後面，取名為 d，再用 to_char 取出星期幾。格式 'ID' 會給 ISO 的星期編號，1 是星期一，7 是星期日。」

```
SELECT d::date AS day, to_char(d, 'ID') AS dow
FROM generate_series(date '2026-12-28', date '2027-01-03', interval '1 day') AS d;
```

```
    day     | dow 
------------+-----
 2026-12-28 | 1
 2026-12-29 | 2
 2026-12-30 | 3
 2026-12-31 | 4
 2027-01-01 | 5
 2027-01-02 | 6
 2027-01-03 | 7
(7 rows)
```

淑芬說：「12 月 28 日是 1，星期一，1 月 3 日是 7，星期日，正好是一整週。」

阿哲說：「這一句比較長，所以我分成兩行輸入。第二行前面的提示是 `island_light->`，表示這一句還沒結束，不是錯誤。」

老周說：「這些查詢有沒有動到進貨或供應商。」

阿哲說：「沒有，generate_series 只是產生值，不會寫入任何資料表。我們再確認一次。」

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
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「進貨還是五筆，供應商還是三家。」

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
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

```
\d vendor
```

```
             Table "public.vendor"
 Column | Type | Collation | Nullable | Default 
--------+------+-----------+----------+---------
 name   | text |           | not null | 
 city   | text |           |          | 
Indexes:
    "vendor_pkey" PRIMARY KEY, btree (name)
Referenced by:
    TABLE "purchase" CONSTRAINT "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

```
\q
```

老周說：「三個索引和兩個檢視都還在，兩張表的結構也一樣。」

阿哲把這幾句寫在一起。「`generate_series(1, 5)` 產生 1 到 5，起點和終點都包含在內。`generate_series(2, 10, 2)` 從 2 到 10，每次加 2。放在 FROM 後面時，可以寫成 `AS g(n)` 替欄位取名字，也可以只寫 `AS n`，再用 n 計算，例如 `n * n`。日期用 `generate_series(date '2026-12-28', date '2027-01-03', interval '1 day')`，結果是帶時區的時間，加上 `::date` 就只剩日期。搭配 `to_char(d, 'ID')` 可以列出星期幾，1 是星期一，7 是星期日。」

淑芬說：「以後要一串數字或一份日期清單，就不用一個一個手打了。」

下面是實際在終端機跑過的畫面。

![第四十六篇終端機畫面：用 generate_series 產生一串數字](/images/posts/pg-30-generate-series/terminal.png)
