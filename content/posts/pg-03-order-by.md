---
title: "用 ORDER BY 照數量排"
date: 2026-12-28T15:04:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "ORDER BY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想讓表裡數量少的進貨排前面。阿哲用 ORDER BY qty 由小到大排，再用 DESC 由大到小排。表裡原本的順序沒有被改掉。"
---

上一篇：[把本週進貨放進一張表](/posts/pg-02-create-table/)

淑芬看著表裡的兩筆進貨。

「紙杯在前，茶包在後。」她說。「在檔案裡，我們用 `sort` 讓數量少的排前面。表裡也可以這樣排嗎？」

阿哲說：「可以。在 `SELECT` 後面加上 `ORDER BY qty`。`qty` 是數量那一欄。」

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

老周說：「現在還是紙杯 40 在前面。」

```
SELECT * FROM purchase ORDER BY qty;
```

```
 item | qty 
------+-----
 茶包 |  25
 紙杯 |  40
(2 rows)
```

淑芬說：「茶包 25 排到前面了。」

「對。」阿哲說。「`ORDER BY qty` 是照數量由小到大排。這和檔案裡的 `sort -k 2 -n` 是同一件事。」

```
SELECT * FROM purchase ORDER BY qty DESC;
```

```
 item | qty 
------+-----
 紙杯 |  40
 茶包 |  25
(2 rows)
```

老周說：「加上 `DESC`，數量大的就排到前面了。」

「`DESC` 是由大到小。」阿哲說。「沒有寫 `DESC` 的時候，是由小到大。」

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

淑芬說：「再看一次，表裡還是原本的順序。」

阿哲說：「對。`ORDER BY` 只改變這一次查出來的順序，表裡原本的資料沒有被改掉。」

```
\q
```

淑芬把這句寫下來。「檔案用 `sort` 排，表用 `ORDER BY` 排。排出來的順序，和原本放著的順序，是兩件事。」

下面是實際在終端機跑過的畫面。

![第十九篇終端機畫面：用 ORDER BY 照數量排](/images/posts/pg-03-order-by/terminal.png)
