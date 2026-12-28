---
title: "交易裡先記一個位置，出錯只退回那一段"
date: 2026-12-28T19:45:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "交易", "保存點"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬發現交易裡出了錯，前面寫好的也會一起撤回。阿哲用 SAVEPOINT 先記一個位置，再用 ROLLBACK TO SAVEPOINT 只退回那一段。"
---

上一篇：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

淑芬看著上一篇留下的那一句。

「交易裡出了錯，後面的句子就被忽略，只能把整個交易撤回。」她說。「如果前面已經寫好一筆，後面才出錯，前面那一筆也會一起沒了。」

老周說：「能不能只退回出錯的那一段，前面寫好的先留著？」

阿哲說：「可以。在交易裡先記一個位置，這個位置叫保存點。」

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

淑芬說：「港口杯行的杯蓋先寫進去了。接下來我想記一個位置。」

```
SAVEPOINT after_lid;
```

```
SAVEPOINT
```

阿哲說：「`SAVEPOINT after_lid` 是在交易裡記一個名叫 `after_lid` 的位置。這時杯蓋已經寫進去了。」

```
INSERT INTO vendor (name, city) VALUES ('青山紙品', '台北');
```

```
ERROR:  duplicate key value violates unique constraint "vendor_pkey"
DETAIL:  Key (name)=(青山紙品) already exists.
```

```
SELECT count(*) FROM purchase;
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

老周說：「又是重複的青山紙品。提示字變成 `island_light=!>`，後面的句子被忽略了。」

```
ROLLBACK TO SAVEPOINT after_lid;
```

```
ROLLBACK
```

阿哲說：「`ROLLBACK TO SAVEPOINT after_lid` 只退回到剛才記下的位置。整個交易沒有結束，提示字回到 `island_light=*>`。」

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

淑芬說：「杯蓋還在，一共六筆。出錯的那一句沒有留下，前面寫好的杯蓋也沒有被一起撤回。」

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯套', 6, '港口杯行');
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
 杯套   |   6 | 港口杯行
 杯蓋   |  10 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(7 rows)
```

老周說：「退回保存點之後，這個交易還能繼續寫。杯套也寫進去了，一共七筆。」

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

阿哲說：「這一次最後用 `ROLLBACK` 撤回整個交易。杯蓋和杯套都沒有留下，進貨回到五筆。」

「保存點也可以用在沒有出錯的修改上。」老周說。

```
BEGIN;
```

```
BEGIN
```

```
UPDATE purchase SET qty = 35 WHERE item = '茶包';
```

```
UPDATE 1
```

```
SAVEPOINT tea_changed;
```

```
SAVEPOINT
```

```
UPDATE purchase SET qty = 40 WHERE item = '茶包';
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
 茶包 |  40
(1 row)
```

淑芬說：「茶包先改成 35，記下位置之後，又改成 40。」

```
ROLLBACK TO SAVEPOINT tea_changed;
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
 茶包 |  35
(1 row)
```

老周說：「退回 `tea_changed` 之後，40 沒有了，茶包回到記下位置時的 35。」

```
RELEASE SAVEPOINT tea_changed;
```

```
RELEASE
```

阿哲說：「`RELEASE SAVEPOINT tea_changed` 是拿掉這個保存點。拿掉之後，交易還在，35 也還在。」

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

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「最後把整個交易撤回，茶包回到 28，進貨仍然是五筆。」

```
\q
```

老周把這幾句寫在一起。「`SAVEPOINT` 在交易裡記一個位置。`ROLLBACK TO SAVEPOINT` 只退回到那個位置，交易還能繼續。`RELEASE SAVEPOINT` 拿掉這個保存點。`ROLLBACK` 仍然是撤回整個交易。」

下面是實際在終端機跑過的畫面。

![第二十五篇終端機畫面：交易裡先記一個位置，出錯只退回那一段](/images/posts/pg-09-savepoint/terminal.png)
