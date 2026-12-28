---
title: "進到 PostgreSQL，先看連到哪裡"
date: 2026-12-28T14:50:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "psql"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬問資料庫要從哪裡進去。阿哲用 psql 連進 PostgreSQL，先看自己連到哪一個資料庫，再離開。"
---

上一篇：[把排好的結果存成另一份](/posts/linux-16-save-sort/)

淑芬看著舊單裡那份照數量排好的進貨。

「檔案這樣看，現在夠用。」她說。「後面如果放到資料庫，要從哪裡進去？」

阿哲說：「從終端機進 PostgreSQL，用 `psql`。進去以後，提示字會換成 `postgres=>`。看到這個，就表示已經在資料庫裡面了。」

```
pwd
```

```
/home/island/採購
```

```
psql -d postgres
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.

postgres=>
```

老周說：「前面是 postgres，後面有一個箭頭。」

「對。」阿哲說。「前面那個 `postgres`，是現在連到的資料庫名字。`-d postgres` 就是指定連到這個資料庫。」

```
SELECT current_database();
```

```
 current_database 
------------------
 postgres
(1 row)
```

淑芬說：「查出來也是 postgres。」

「這句是問現在連到哪一個資料庫。」阿哲說。「句子後面要有分號。」

```
SELECT current_user;
```

```
 current_user 
--------------
 box
(1 row)
```

老周說：「這是現在用哪一個身分連進去。」

「對。」阿哲說。「這次實際練習的身分是 box。」

```
SHOW server_version;
```

```
        server_version         
-------------------------------
 19.0 (Debian 19.0-2.pgdg13+1)
(1 row)
```

淑芬說：「版本是 19.0。」

阿哲說：「要離開，輸入 `\q`。提示字會回到原本的 `$`。」

```
\q
```

老周說：「進去以後，先看自己連到哪一個資料庫。這和第一篇先看自己在哪個目錄，是同一件事。」

淑芬把這句寫下來。「進 PostgreSQL 用 `psql`。先看連到哪裡，再做後面的事。」

下面是實際在終端機跑過的畫面。文章裡用 `/home/island/採購` 當例子。這次實際練習的目錄比較長。

![第十七篇終端機畫面：進到 PostgreSQL，先看連到哪裡](/images/posts/pg-01-connect/terminal.png)
