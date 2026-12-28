---
title: "看今天的日期，再算相差幾天"
date: 2026-12-28T22:50:33+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "日期", "時間"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "老周想知道從十二月一日到今天過了幾天，再過七天是哪一天。阿哲先看 current_date 和 now()，再用固定寫下的日期相減算天數，加上整數或 INTERVAL 往後推，用 EXTRACT 和 date_part 取出年月日和星期幾，用 to_char 換顯示格式，最後用 date_trunc 找到月初。"
---

上一篇：[只取出前面幾筆，再從後面接著看](/posts/pg-20-limit/)

# 看今天的日期，再算相差幾天

老周把十二月的帳冊合上，抬頭看了看牆上的月曆。

「月底快到了，我想知道從十二月一日到今天過了幾天，也想知道再過七天是哪一天。」他說。「帳上每一筆都有數量，可是沒有寫日期，這樣算得出來嗎。」

淑芬說：「進貨單上的日期是另外寫在紙上的。資料庫裡如果沒有日期欄位，是不是就要先加一欄。」

阿哲說：「先不用加。PostgreSQL 可以直接寫出一個日期，也可以問它今天是哪一天，再拿兩個日期相減、往後加幾天。我們先進到 `island_light`，先看看 `purchase` 現在有哪些欄位。」

```
psql -d island_light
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

淑芬說：「`purchase` 只有 `item`、`qty`、`supplier` 三欄，真的沒有日期。」

阿哲說：「對，這張表沒有日期欄位。這一篇不改這張表，只用日期的寫法和固定寫下的日期來算。先問資料庫今天是哪一天。」

```
SELECT current_date;
```

```
 current_date 
--------------
 2026-12-28
(1 row)
```

老周說：「今天是 2026-12-28。」

阿哲說：「`current_date` 是今天的日期，只到日，沒有時間。這個值是這次擷取畫面時的日期，也就是 2026 年 12 月 28 日。換一天再跑，就會換成那一天。想連時間一起看，可以用 `now()`。」

```
SELECT now(), current_timestamp;
```

```
              now              |       current_timestamp       
-------------------------------+-------------------------------
 2026-12-28 22:49:41.096674+08 | 2026-12-28 22:49:41.096674+08
(1 row)
```

淑芬說：「兩個欄位一模一樣，都是 2026-12-28 22:49:41.096674+08。」

阿哲說：「`now()` 和 `current_timestamp` 都是目前的日期和時間，後面的 `+08` 是臺北時間的時區。這兩個值也是這次擷取畫面時的時間，下一次再跑，秒數就會不同。所以接下來要算的例子，我改用固定寫下的日期，這樣不管哪一天來看，結果都一樣。」

```
SELECT DATE '2026-12-28' AS fixed_day;
```

```
 fixed_day  
------------
 2026-12-28
(1 row)
```

老周說：「寫出來的就是 2026-12-28。」

阿哲說：「`DATE '2026-12-28'` 是一個日期常數，前面的 `DATE` 告訴資料庫，引號裡的文字要當成日期。年、月、日中間用減號分開。這個值是我們自己寫的，不會跟著時鐘變。」

老周說：「那從十二月一日到十二月二十八日，相差幾天。」

```
SELECT DATE '2026-12-28' - DATE '2026-12-01' AS days_between;
```

```
 days_between 
--------------
           27
(1 row)
```

淑芬說：「答案是 27。我原本以為會是 28。」

阿哲說：「兩個日期相減，得到的是中間相差的天數，是一個整數。從一日到二十八日，中間隔了 27 天。如果把一日也算進去，才會是 28 天。要算經過幾天，用相減的結果就好。」

老周說：「如果前後對調，會怎樣。」

```
SELECT DATE '2026-12-01' - DATE '2026-12-28' AS days_between;
```

```
 days_between 
--------------
          -27
(1 row)
```

阿哲說：「結果是 -27。前面的日期比較早，相減就得到負數。負號表示後面那個日期比較晚，相差的天數還是 27 天。」

淑芬說：「再過七天是哪一天，要怎麼算。」

```
SELECT DATE '2026-12-28' + 7 AS plus_7_days, DATE '2026-12-28' - 7 AS minus_7_days;
```

```
 plus_7_days | minus_7_days 
-------------+--------------
 2027-01-04  | 2026-12-21
(1 row)
```

老周說：「加 7 是 2027-01-04，減 7 是 2026-12-21。加 7 已經跨到明年一月了。」

阿哲說：「日期加上一個整數，就是往後幾天。十二月二十八日往後七天，經過二十九日、三十日、三十一日，再進入一月，所以是一月四日。減去一個整數，就是往前幾天。」

淑芬說：「我看過有人寫 `INTERVAL`，那是不是一樣。」

```
SELECT DATE '2026-12-28' + INTERVAL '7 days' AS plus_7_days;
```

```
     plus_7_days     
---------------------
 2027-01-04 00:00:00
(1 row)
```

阿哲說：「`INTERVAL '7 days'` 是一段七天的時間。加出來也是一月四日，不過後面多了 `00:00:00`。日期加上 `INTERVAL`，結果會變成時間戳記，所以帶著時間。只想看日期的話，直接加整數比較單純，或者在最後轉回日期。」

老周說：「那加一個月呢。」

```
SELECT (DATE '2026-12-28' + INTERVAL '1 month')::date AS plus_1_month;
```

```
 plus_1_month 
--------------
 2027-01-28
(1 row)
```

淑芬說：「是 2027-01-28，同一個日子，只是換到下個月，而且這次沒有時間。」

阿哲說：「`INTERVAL '1 month'` 是往後一個月，不是固定的天數，因為每個月的天數不一樣。最後的 `::date` 把時間戳記轉回日期，所以畫面只剩 2027-01-28。」

老周說：「如果只想拿出年份，或只拿出月份，可以嗎。」

```
SELECT EXTRACT(YEAR FROM DATE '2026-12-28') AS year,
       EXTRACT(MONTH FROM DATE '2026-12-28') AS month,
       EXTRACT(DAY FROM DATE '2026-12-28') AS day;
```

```
 year | month | day 
------+-------+-----
 2026 |    12 |  28
(1 row)
```

阿哲說：「`EXTRACT` 從日期裡取出指定的部分。`YEAR` 取出年，`MONTH` 取出月，`DAY` 取出日，結果分別是 2026、12、28。這句比較長，我分成三行寫，後面兩行前面的提示變成 `island_light->`，表示這句還沒寫完。」

淑芬說：「星期幾也能取出來嗎。」

```
SELECT date_part('dow', DATE '2026-12-28') AS dow;
```

```
 dow 
-----
   1
(1 row)
```

老周說：「結果是 1。星期一是 1 嗎。」

阿哲說：「`date_part` 和 `EXTRACT` 做的是同一件事，只是寫法不同，要取的部分寫成文字放在前面。`dow` 是星期幾，星期日是 0，星期一是 1，一直到星期六是 6。這裡是 1，所以 2026 年 12 月 28 日是星期一。」

淑芬說：「日期顯示的樣子可以換嗎，例如改成斜線，或寫成年月日。」

```
SELECT to_char(DATE '2026-12-28', 'YYYY/MM/DD') AS slash_day,
       to_char(DATE '2026-12-28', 'YYYY年MM月DD日') AS chinese_day;
```

```
 slash_day  |  chinese_day   
------------+----------------
 2026/12/28 | 2026年12月28日
(1 row)
```

阿哲說：「`to_char` 把日期照第二個參數寫的格式轉成文字。`YYYY` 是四位數的年，`MM` 是月，`DD` 是日。斜線和年月日這幾個字照原樣放進去，所以得到 2026/12/28 和 2026年12月28日。轉成文字之後，就不能再直接拿來相減算天數了。」

老周說：「我想知道這個月是從哪一天開始。」

```
SELECT date_trunc('month', DATE '2026-12-28')::date AS month_start;
```

```
 month_start 
-------------
 2026-12-01
(1 row)
```

淑芬說：「是 2026-12-01，就是老周剛才說的十二月一日。」

阿哲說：「`date_trunc` 把日期截到指定的單位。截到 `month`，就是回到那個月的第一天。後面加上 `::date`，結果就只顯示日期。這樣就能從月初開始算，剛才相減得到的 27，就是從這個月初到十二月二十八日經過的天數。」

老周說：「算了這麼多，資料有沒有被改到。」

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
\q
```

淑芬說：「進貨仍然是五筆，茶包仍然是 28，供應商仍然是三家。三個索引和兩個檢視也都還在，`purchase` 也沒有多出日期欄位。」

老周把這幾句寫在一起。「`current_date` 是今天的日期，`now()` 和 `current_timestamp` 是目前的日期和時間，這幾個值會跟著擷取的時間變。`DATE '2026-12-28'` 是固定寫下的日期。兩個日期相減，得到相差的天數，前後對調會得到負數。日期加上或減去整數，就是往後或往前幾天。加上 `INTERVAL` 會得到帶時間的結果，可以用 `::date` 轉回日期。`EXTRACT` 和 `date_part` 取出年、月、日或星期幾。`to_char` 把日期照格式轉成文字。`date_trunc` 截到月初。」

下面是實際在終端機跑過的畫面。

![第三十七篇終端機畫面：看今天的日期，再算相差幾天](/images/posts/pg-21-date/terminal.png)
