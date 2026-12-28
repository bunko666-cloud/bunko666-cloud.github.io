---
title: "加上供應商，再分組來看"
date: 2026-12-28T15:58:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "GROUP BY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "老周想知道每筆進貨是哪一家供應的。阿哲用 ALTER TABLE 加上供應商，再用 DISTINCT、GROUP BY 和 HAVING 按供應商來看，最後用 LIKE 找出品名結尾是包的。"
---

上一篇：[補上進貨，再挑出來看](/posts/pg-04-filter-count/)

老周把兩張進貨單並在一起。

「表裡現在有品名和數量。」他說。「我想再加上是哪一家供應的，然後按供應商分開算。」

淑芬說：「紙杯、糖包和攪拌棒是青山紙品送來的。茶包和咖啡豆是山嵐茶行送來的。」

阿哲說：「表已經建好了，可以再加一欄，不必重做一張表。」

```
psql -d island_light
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

```
ALTER TABLE purchase ADD COLUMN supplier text;
```

```
ALTER TABLE
```

淑芬說：「`ALTER TABLE` 是改這張表的結構。`ADD COLUMN supplier text` 是加上供應商這一欄。」

```
UPDATE purchase SET supplier = '青山紙品' WHERE item IN ('紙杯', '糖包', '攪拌棒');
```

```
UPDATE 3
```

```
UPDATE purchase SET supplier = '山嵐茶行' WHERE item IN ('茶包', '咖啡豆');
```

```
UPDATE 2
```

老周說：「`IN` 可以一次寫幾個品名。第一次改了 3 筆，第二次改了 2 筆。」

```
SELECT * FROM purchase ORDER BY supplier, item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(5 rows)
```

阿哲說：「`ORDER BY supplier, item` 先照供應商排，同一家裡面再照品名排。」

「供應商一共有哪幾家？」淑芬問。

```
SELECT DISTINCT supplier FROM purchase ORDER BY supplier;
```

```
 supplier 
----------
 山嵐茶行
 青山紙品
(2 rows)
```

老周說：「`DISTINCT` 是去掉重複。五筆裡供應商只出現兩家。」

```
SELECT supplier, count(*) AS 筆數, sum(qty) AS 數量 FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier | 筆數 | 數量 
----------+------+------
 山嵐茶行 |    2 |   40
 青山紙品 |    3 |  150
(2 rows)
```

阿哲說：「`GROUP BY supplier` 是按供應商分成兩組。山嵐茶行 2 筆，數量 12 加 28，是 40。青山紙品 3 筆，數量 80 加 30 加 40，是 150。」

淑芬說：「`AS 筆數` 和 `AS 數量` 是給算出來的欄取名字，比較好讀。」

「只看數量加起來到 50 以上的供應商呢？」老周問。

```
SELECT supplier, sum(qty) AS 數量 FROM purchase GROUP BY supplier HAVING sum(qty) >= 50 ORDER BY supplier;
```

```
 supplier | 數量 
----------+------
 青山紙品 |  150
(1 row)
```

阿哲說：「`WHERE` 是在分組之前挑資料。分組之後要挑組，用 `HAVING`。山嵐茶行加起來是 40，沒有到 50，所以只留下青山紙品。」

淑芬又問：「品名最後一個字是包的，有哪些？」

```
SELECT item, qty FROM purchase WHERE item LIKE '%包' ORDER BY item;
```

```
 item | qty 
------+-----
 糖包 |  30
 茶包 |  28
(2 rows)
```

老周說：「`LIKE` 是照樣子找。`%` 代表前面可以是任何字。所以糖包和茶包出來了，紙杯沒有出來。」

```
\q
```

淑芬把這幾句寫在一起。「加一欄用 `ALTER TABLE`。一次改幾筆，條件可以用 `IN`。去掉重複用 `DISTINCT`。按供應商分組用 `GROUP BY`，分組之後再挑組用 `HAVING`。照樣子找品名用 `LIKE`。」

下面是實際在終端機跑過的畫面。

![第二十一篇終端機畫面：加上供應商，再分組來看](/images/posts/pg-05-group-by/terminal.png)
