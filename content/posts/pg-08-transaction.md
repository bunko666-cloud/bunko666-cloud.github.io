---
title: "先改看看，再決定留下或撤回"
date: 2026-12-28T19:09:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想先改茶包的數量看看，不對再回到原來的數字。阿哲用 BEGIN 開始交易，用 ROLLBACK 撤回，用 COMMIT 留下。"
---

上一篇：[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)

淑芬看著茶包那一筆。

「數量現在是 28。」她說。「我想先改成別的數字看看，如果覺得不對，再回到原來的 28。」

老周說：「如果一改就寫進去，要退回就得自己記得原來是多少。」

阿哲說：「可以先開始一個交易。交易裡面的修改，可以整段撤回，也可以整段留下。」

```
psql -d island_light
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
BEGIN;
```

```
BEGIN
```

阿哲說：「`BEGIN` 是開始一個交易。提示字從 `island_light=>` 變成 `island_light=*>`，表示現在在交易裡面。」

```
UPDATE purchase SET qty = 35 WHERE item = '茶包';
```

```
UPDATE 1
```

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  35
(1 row)
```

淑芬說：「在這個交易裡，茶包已經是 35 了。」

```
ROLLBACK;
```

```
ROLLBACK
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

老周說：「`ROLLBACK` 是撤回。交易裡改過的 35 沒有留下，茶包回到 28。」

```
BEGIN;
```

```
BEGIN
```

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯蓋', 10, '港口杯行');
```

```
INSERT 0 1
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 杯蓋   |  10 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

淑芬說：「港口杯行本來還沒有進貨。這一次在交易裡補了一筆杯蓋，所以看得到六筆。」

```
ROLLBACK;
```

```
ROLLBACK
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

阿哲說：「撤回之後，杯蓋那一筆也不在了，進貨回到五筆。」

```
BEGIN;
```

```
BEGIN
```

```
INSERT INTO vendor (name, city) VALUES ('青山紙品', '台北');
```

```
ERROR:  duplicate key value violates unique constraint "vendor_pkey"
DETAIL:  Key (name)=(青山紙品) already exists.
```

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

老周說：「提示字變成 `island_light=!>`。交易裡出了錯，後面的句子就不再執行，要先結束這個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「出錯之後用 `ROLLBACK`，這個交易就結束了。提示字回到 `island_light=>`。」

```
BEGIN;
```

```
BEGIN
```

```
UPDATE purchase SET qty = 26 WHERE item = '茶包';
```

```
UPDATE 1
```

```
COMMIT;
```

```
COMMIT
```

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  26
(1 row)
```

淑芬說：「`COMMIT` 是留下。交易結束之後，茶包還是 26。」

「練習用的數字，我想回到原來的 28。」老周說。

```
BEGIN;
```

```
BEGIN
```

```
UPDATE purchase SET qty = 28 WHERE item = '茶包';
```

```
UPDATE 1
```

```
COMMIT;
```

```
COMMIT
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
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

阿哲說：「這一次也是 `COMMIT`，所以茶包留在 28。進貨仍然是五筆。」

```
\q
```

淑芬把這幾句寫在一起。「`BEGIN` 開始一個交易。`ROLLBACK` 撤回交易裡的修改。`COMMIT` 留下交易裡的修改。交易裡如果出了錯，後面的句子會被忽略，要先 `ROLLBACK`。」

下面是實際在終端機跑過的畫面。

![第二十四篇終端機畫面：先改看看，再決定留下或撤回](/images/posts/pg-08-transaction/terminal.png)
