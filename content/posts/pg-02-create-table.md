---
title: "把本週進貨放進一張表"
date: 2026-12-28T14:57:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "psql", "CREATE TABLE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "老周問本週進貨要怎麼放進資料庫。阿哲在練習用的 island_light 建一張表，放進紙杯和茶包，再用 SELECT 看進去的內容。"
---

上一篇：[進到 PostgreSQL，先看連到哪裡](/posts/pg-01-connect/)

老周把本週進貨打開。

「上一篇已經進到資料庫，也看過連到哪裡。」他說。「這一份要怎麼放進去？」

阿哲說：「先建一張表，再把兩筆進貨放進去。上一篇連到的是 `postgres`。那裡現在不能建表，所以這次連到練習用的 `island_light`。」

```
pwd
```

```
/home/island/採購
```

```
psql -d island_light
```

```
island_light=> SELECT current_database();
```

```
 current_database 
------------------
 island_light
(1 row)
```

淑芬說：「這次連到的是 island_light。」

```
\dt
```

```
Did not find any tables.
```

「`\dt` 是看現在有哪些表。」阿哲說。「這裡還沒有表。」

```
CREATE TABLE purchase (item text, qty integer);
```

```
CREATE TABLE
```

老周說：「表建好了。item 放品名，qty 放數量。」

「對。」阿哲說。「`text` 是文字，`integer` 是整數。」

```
INSERT INTO purchase (item, qty) VALUES ('紙杯', 40), ('茶包', 25);
```

```
INSERT 0 2
```

淑芬說：「INSERT 0 2，是放進去兩筆。」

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

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
(1 row)
```

老周說：「表在了，兩筆也在。順序和原本的本週進貨一樣，紙杯在前，茶包在後。」

阿哲說：「這一篇先把資料放進表。照數量排，下一篇再用 `ORDER BY`。」

```
\q
```

淑芬把這句寫下來。「先建表，再把資料放進去，然後用 `SELECT` 看表裡有什麼。」

下面是實際在終端機跑過的畫面。文章裡用 `/home/island/採購` 當例子。這次實際練習的目錄比較長。

![第十八篇終端機畫面：把本週進貨放進一張表](/images/posts/pg-02-create-table/terminal.png)
