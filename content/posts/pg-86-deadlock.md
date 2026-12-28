---
title: "用死結看兩個交易互相等待"
date: 2026-12-29T04:02:11+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "死結", "deadlock", "SELECT FOR UPDATE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 SELECT FOR UPDATE 鎖住查到的資料列，這一篇看兩個交易互相等待的死結。在同一個終端機用 Ctrl-Z 暫停 psql，再用 fg 叫回，讓兩個連線各自保持開著的交易。連線 A 鎖住咖啡豆，連線 B 鎖住糖包。連線 B 再要咖啡豆，沒有加 NOWAIT，所以停在那裡等待。連線 A 再要糖包，兩邊互相等待。大約 1 秒之後，連線 A 出現 deadlock detected 錯誤，DETAIL 列出兩個程序互相等待對方的交易。連線 A 用 ROLLBACK 結束後，連線 B 等到的咖啡豆拿到了。接著兩邊都先鎖咖啡豆再鎖糖包，連線 B 只是等待，沒有出現死結。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)

# 用死結看兩個交易互相等待

淑芬說：「上一篇用 SELECT FOR UPDATE 鎖住查到的資料列。另一個連線要同一筆時，加上 NOWAIT 就直接回報錯誤。如果沒有加 NOWAIT，而且兩邊各自拿著對方要的資料列，會怎麼樣。」

阿哲說：「兩邊會互相等待。一個交易拿著咖啡豆，要糖包；另一個交易拿著糖包，要咖啡豆。誰都不能先結束，這就是死結。」

老周說：「那會一直等下去嗎。」

阿哲說：「不會。PostgreSQL 會檢查互相等待的圈。等鎖超過 deadlock_timeout 之後檢查，發現死結就中止其中一個交易，另一個就能繼續。」

淑芬說：「兩個連線還是放在同一個終端機嗎。」

阿哲說：「是。在 psql 裡按 Ctrl-Z 暫停，回到 shell 再用 fg 加上工作編號叫回暫停的連線。暫停期間，連線和開著的交易都還在。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 deadlock_demo，鎖定只在這張資料表上做，最後把它刪掉。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，這個連線當作連線 A。」

```
SELECT pg_backend_pid() AS session_a;
```

```
 session_a 
-----------
   1132656
(1 row)
```

老周說：「session_a 是 1132656。每次連線的編號不一定一樣，這次是這個數字。」

阿哲說：「今天建立示範資料表 deadlock_demo，只放咖啡豆和糖包兩筆。鎖定只在這張資料表上做，不碰 purchase 和 vendor。」

```
CREATE TABLE deadlock_demo (item text, qty integer);
```

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO deadlock_demo VALUES ('咖啡豆', 12), ('糖包', 30);
```

```
INSERT 0 2
```

老周說：「INSERT 0 2，放進兩筆。」

```
SELECT item, qty FROM deadlock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
(2 rows)
```

淑芬說：「兩筆，照品項排序是咖啡豆 12、糖包 30。」

阿哲說：「先看 deadlock_timeout。一個交易等鎖等到這個時間，PostgreSQL 就會檢查是不是形成了互相等待的圈。」

```
SHOW deadlock_timeout;
```

```
 deadlock_timeout 
------------------
 1s
(1 row)
```

老周說：「deadlock_timeout 是 1s，也就是 1 秒。」

阿哲說：「連線 A 用 BEGIN 開始交易，再對咖啡豆執行 SELECT FOR UPDATE，鎖住咖啡豆。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示變成 island_light=*>，表示正在交易裡。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '咖啡豆' FOR UPDATE;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
(1 row)
```

老周說：「查到咖啡豆 12，這一筆被連線 A 鎖住了。」

阿哲說：「按 Ctrl-Z 暫停連線 A，回到 shell。暫停的只是 psql 這個程式，連線和交易都還在。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

淑芬說：「畫面出現 [1]+ Stopped psql -d island_light，接著出現 shell 提示。」

阿哲說：「再開一個 psql，當作連線 B。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「又出現一次 psql 的開頭訊息，這是新的連線。」

```
SELECT pg_backend_pid() AS session_b;
```

```
 session_b 
-----------
   1132690
(1 row)
```

淑芬說：「session_b 是 1132690，和連線 A 的 1132656 不同。」

阿哲說：「連線 B 開始交易，對糖包執行 SELECT FOR UPDATE，鎖住糖包。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '糖包' FOR UPDATE;
```

```
 item | qty 
------+-----
 糖包 |  30
(1 row)
```

淑芬說：「查到糖包 30，這一筆被連線 B 鎖住了。現在連線 A 拿著咖啡豆，連線 B 拿著糖包。」

阿哲說：「連線 B 接著要咖啡豆。這一句不加 NOWAIT，所以拿不到鎖時會一直等，不會直接報錯。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '咖啡豆' FOR UPDATE;
```

```
^Z
[2]+  Stopped                 psql -d island_light
```

老周說：「這一句送出之後，沒有出現結果，也沒有回到提示。咖啡豆被連線 A 鎖著，連線 B 在等。」

阿哲說：「連線 B 還在等的時候，按 Ctrl-Z 把它暫停。等待是在資料庫那邊進行的，暫停 psql 不會取消這個等待。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「用 fg %1 把連線 A 叫回前景。叫回來之後按一次 Enter，提示就出現了。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '糖包' FOR UPDATE;
```

```
ERROR:  deadlock detected
DETAIL:  Process 1132656 waits for ShareLock on transaction 11135; blocked by process 1132690.
Process 1132690 waits for ShareLock on transaction 11134; blocked by process 1132656.
HINT:  See server log for query details.
CONTEXT:  while locking tuple (0,2) in relation "deadlock_demo"
```

老周說：「回到連線 A，提示仍是 island_light=*>，交易還開著。」

阿哲說：「連線 A 現在要糖包。糖包被連線 B 鎖著，所以連線 A 也會等。連線 B 等連線 A 的咖啡豆，連線 A 等連線 B 的糖包，兩邊互相等待，這就是死結。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「大約 1 秒之後，出現 ERROR: deadlock detected。提示的結尾從星號變成驚嘆號，表示這個交易出錯了。」

阿哲說：「DETAIL 寫出互相等待的情形。Process 1132656 是連線 A，它在等交易 11135，被 process 1132690 擋住。Process 1132690 是連線 B，它在等交易 11134，被 process 1132656 擋住。兩邊各自等對方的交易結束。」

老周說：「HINT 說可以看伺服器紀錄裡的查詢細節。CONTEXT 說是在 deadlock_demo 裡鎖 tuple (0,2) 的時候。PostgreSQL 發現這個圈之後，中止了其中一個交易，這裡中止的是連線 A。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

淑芬說：「連線 A 用 ROLLBACK 結束這個已經中止的交易，提示變回 island_light=>。連線 A 原本鎖住的咖啡豆也釋放了。」

阿哲說：「暫停連線 A，用 fg %2 回到連線 B，看它剛才等待的那一句怎麼了。」

```
fg %2
```

```
psql -d island_light
  item  | qty 
--------+-----
 咖啡豆 |  12
(1 row)
```

老周說：「[1]+ Stopped，連線 A 暫停了。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「回到連線 B，下面直接出現咖啡豆 12 的查詢結果，然後是 island_light=*>。連線 A 結束之後，連線 B 等到的咖啡豆拿到了，剛才那一句完成了。」

阿哲說：「連線 B 提交交易，釋放它鎖住的資料列。」

```
SELECT item, qty FROM deadlock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
(2 rows)
```

老周說：「回覆 COMMIT。」

```
^Z
```

```
[2]+  Stopped                 psql -d island_light
```

淑芬說：「兩筆仍是咖啡豆 12、糖包 30，數量都沒有改。」

阿哲說：「再看一次照相同順序鎖資料列的情形。兩邊都先鎖咖啡豆，再鎖糖包。」

```
fg %1
```

```
psql -d island_light
```

老周說：「[2]+ Stopped，連線 B 暫停了。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回到連線 A，提示是 island_light=>。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '咖啡豆' FOR UPDATE;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
(1 row)
```

老周說：「連線 A 開始交易。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

淑芬說：「連線 A 鎖住咖啡豆。」

阿哲說：「暫停連線 A，回到連線 B。」

```
fg %2
```

```
psql -d island_light
```

老周說：「[1]+ Stopped。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回到連線 B。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '咖啡豆' FOR UPDATE;
```

```
^Z
[2]+  Stopped                 psql -d island_light
```

老周說：「連線 B 開始交易。」

阿哲說：「連線 B 也先要咖啡豆。咖啡豆被連線 A 鎖著，所以連線 B 在等。這一句一樣不加 NOWAIT。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「連線 B 送出之後沒有結果，也沒有回到提示，它在等咖啡豆。按 Ctrl-Z 暫停連線 B。」

阿哲說：「回到連線 A。連線 A 接著要糖包。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '糖包' FOR UPDATE;
```

```
 item | qty 
------+-----
 糖包 |  30
(1 row)
```

老周說：「回到連線 A。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「查到糖包 30，沒有等待。糖包沒有被別人鎖住，連線 B 也沒有拿著糖包，所以連線 A 不用等連線 B。」

阿哲說：「兩邊要資料列的順序相同，就不會形成互相等待的圈。連線 A 提交，釋放咖啡豆和糖包。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

老周說：「回覆 COMMIT。」

阿哲說：「暫停連線 A，回到連線 B。」

```
fg %2
```

```
psql -d island_light
  item  | qty 
--------+-----
 咖啡豆 |  12
(1 row)
```

淑芬說：「[1]+ Stopped。」

```
SELECT item, qty FROM deadlock_demo WHERE item = '糖包' FOR UPDATE;
```

```
 item | qty 
------+-----
 糖包 |  30
(1 row)
```

老周說：「回到連線 B，出現咖啡豆 12。連線 A 提交之後，連線 B 等到的咖啡豆拿到了。」

阿哲說：「連線 B 接著要糖包。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「查到糖包 30。連線 B 現在也照咖啡豆、糖包的順序鎖住了兩筆。」

```
SELECT item, qty FROM deadlock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
(2 rows)
```

老周說：「連線 B 提交了。」

```
DROP TABLE deadlock_demo;
```

```
DROP TABLE
```

淑芬說：「兩筆仍是咖啡豆 12、糖包 30。」

阿哲說：「示範資料表可以刪掉了。」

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

老周說：「回覆 DROP TABLE。」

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

淑芬說：「只有 purchase 和 vendor，deadlock_demo 已經不在了。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dx
```

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「擴充仍只有 plpgsql。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「連線 B 離開 psql。連線 A 還暫停在背景，用 fg %1 叫回來。」

```
jobs
```

老周說：「今天看到兩個交易互相等待的死結。連線 A 鎖住咖啡豆，連線 B 鎖住糖包。連線 B 再要咖啡豆，沒有加 NOWAIT，停在那裡等待。連線 A 再要糖包，兩邊互相等待。大約 1 秒之後，連線 A 出現 deadlock detected 錯誤，DETAIL 列出兩個程序互相等待對方的交易。連線 A 用 ROLLBACK 結束後，連線 B 等到的咖啡豆拿到了，再提交。接著兩邊都先鎖咖啡豆再鎖糖包，連線 B 等連線 A 提交之後拿到咖啡豆，也鎖住糖包，沒有出現死結。最後刪除 deadlock_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零二篇終端機畫面：用死結看兩個交易互相等待](/images/posts/pg-86-deadlock/terminal.png)
