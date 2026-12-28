---
title: "補上進貨，再挑出來看"
date: 2026-12-28T15:26:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "WHERE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬把後來進的咖啡豆、糖包和攪拌棒補進表裡。再用 WHERE 挑出要看的筆，用 count 和 sum 算筆數與加總，最後用 UPDATE 把茶包改成 28。"
---

上一篇：[用 ORDER BY 照數量排](/posts/pg-03-order-by/)

淑芬把這週新到的單子放在桌上。

「上次表裡只有紙杯和茶包。」她說。「後來又進了咖啡豆、糖包和攪拌棒。我想補進去，再只看數量比較多的，最後把茶包的數量改一下。」

阿哲說：「這幾件事可以放在同一次裡做。先補資料，再挑出來看，最後改一筆。」

```
psql -d island_light
```

```
SELECT * FROM purchase;
```

```
 item | qty 
------+-----
 紙杯 |  40
 茶包 |  25
(2 rows)
```

老周說：「現在還是這兩筆。」

```
INSERT INTO purchase (item, qty) VALUES ('咖啡豆', 12), ('糖包', 30), ('攪拌棒', 80);
```

```
INSERT 0 3
```

淑芬說：「`INSERT 0 3`，是加了三筆。」

```
SELECT * FROM purchase ORDER BY qty;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 茶包   |  25
 糖包   |  30
 紙杯   |  40
 攪拌棒 |  80
(5 rows)
```

阿哲說：「五筆都在了。照數量由小到大排，咖啡豆 12 在最前面，攪拌棒 80 在最後面。」

「如果我只想看品名呢？」淑芬問。

```
SELECT item FROM purchase;
```

```
  item  
--------
 紙杯
 茶包
 咖啡豆
 糖包
 攪拌棒
(5 rows)
```

老周說：「`SELECT` 後面寫 `item`，就只出現品名。`*` 才是兩欄都出來。」

淑芬說：「我想看數量到 30 以上的。」

```
SELECT * FROM purchase WHERE qty >= 30;
```

```
  item  | qty 
--------+-----
 紙杯   |  40
 糖包   |  30
 攪拌棒 |  80
(3 rows)
```

阿哲說：「`WHERE` 是條件。`qty >= 30` 表示數量大於或等於 30。所以留下紙杯、糖包和攪拌棒，咖啡豆和茶包沒有出來。」

「只看茶包這一筆呢？」老周問。

```
SELECT * FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  25
(1 row)
```

淑芬說：「文字要加單引號。只剩茶包 25。」

老周說：「我想知道一共有幾筆，數量加起來是多少。」

```
SELECT count(*), sum(qty) FROM purchase;
```

```
 count | sum 
-------+-----
     5 | 187
(1 row)
```

阿哲說：「`count(*)` 是幾筆，這裡是 5。`sum(qty)` 是數量加總，12 加 25 加 30 加 40 加 80，是 187。」

```
SELECT count(*), sum(qty) FROM purchase WHERE qty >= 30;
```

```
 count | sum 
-------+-----
     3 | 150
(1 row)
```

淑芬說：「加上 `WHERE`，只算數量到 30 以上的。3 筆，加起來是 150。」

老周看了一下單子。「茶包後來補了 3，應該是 28，不是 25。」

```
UPDATE purchase SET qty = 28 WHERE item = '茶包';
```

```
UPDATE 1
```

阿哲說：「`UPDATE` 是改已經在表裡的資料。`WHERE item = '茶包'` 限定只改茶包。`UPDATE 1` 表示改了一筆。」

```
SELECT * FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
```

```
SELECT * FROM purchase ORDER BY qty;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 茶包   |  28
 糖包   |  30
 紙杯   |  40
 攪拌棒 |  80
(5 rows)
```

淑芬說：「茶包變成 28 了。其他幾筆沒有動。」

阿哲說：「`ORDER BY` 只排這一次看出來的順序。`INSERT` 是加進去，`UPDATE` 才是改表裡的資料。改之前要先寫 `WHERE`，不然會改到不該改的筆。」

```
\q
```

淑芬把這幾句寫在一起。「補資料用 `INSERT`，只看要的欄用指定欄名，只看要的筆用 `WHERE`，算幾筆用 `count`，加總用 `sum`，改一筆用 `UPDATE`，並且加上 `WHERE`。」

下面是實際在終端機跑過的畫面。

![第二十篇終端機畫面：補上進貨，再挑出來看](/images/posts/pg-04-filter-count/terminal.png)
