---
title: "用 lock_timeout 限制等待鎖的時間"
date: 2026-12-29T05:23:51+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "lock_timeout", "鎖", "逾時"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 idle_session_timeout 結束閒置的連線，這一篇用 lock_timeout 限制一句指令等待鎖的時間。這個設定在 PostgreSQL 19 上可以用，預設是 0，表示沒有限制。建立示範資料表 lockwait_demo 之後，連線 A 在交易裡更新其中一列並停著。連線 B 把 lock_timeout 設成 2s，再更新同一列，約 2 秒後出現 ERROR canceling statement due to lock timeout。交易外出現這個錯誤時，連線仍可以直接下指令。沒有在等鎖的 SELECT pg_sleep(3) 執行約 3 秒，不會被取消。在交易裡出現同樣的錯誤之後，整個交易進入錯誤狀態，接下來的指令都會被拒絕，要 ROLLBACK 才能繼續。連線 A 放開那一列之後，連線 B 再送同一句 UPDATE，立刻成功。最後 RESET 回到 0，刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 idle_session_timeout 結束閒置的連線](/posts/pg-98-idle-session-timeout/)

# 用 lock_timeout 限制等待鎖的時間

老周說：「這幾篇一直在講各種時間限制。我想到另一種情況：我在改一筆帳，還沒改完，淑芬又要改同一筆。她那邊會不會一直等下去。」

阿哲說：「有可能。如果兩邊要的是同一列資料，後到的那一邊會等先到的那一邊結束交易。lock_timeout 就是用來限制這種等鎖的時間，等超過了，那一句指令就會被取消。」

淑芬說：「lock_timeout 我好像見過。」

阿哲說：「在[用 pg_locks 看目前的鎖](/posts/pg-92-pg-locks/)那一篇用過一次。當時設成 8 秒，是為了趁等待的時候觀察 pg_locks。今天把它當成主角，看它原本的值、逾時之後的狀態，還有不需要一直等的情況。」

老周說：「所以今天會有兩個人同時改資料。」

阿哲說：「對。我會開兩個連線，一個叫連線 A，一個叫連線 B，在同一張示範資料表上試。purchase 和 vendor 只在最後讀一次，不會改。設定也只在連線裡用 SET，不改伺服器整體的設定。」

```
pwd
```

老周說：「先確認目前在哪個目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「照平常的方式連進 island_light。這個連線先當作連線 A。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
SHOW lock_timeout;
```

老周說：「先看看 lock_timeout 現在是多少。」

```
 lock_timeout 
--------------
 0
(1 row)
```

阿哲說：「是 0。這是預設值，表示不限制等鎖的時間，等不到就會繼續等。」

淑芬說：「那得先有一張拿來搶的資料表。」

```
CREATE TABLE lockwait_demo (id integer PRIMARY KEY, item text, qty integer);
```

```
CREATE TABLE
```

老周說：「示範資料表 lockwait_demo 建好了。」

```
INSERT INTO lockwait_demo VALUES (1, '咖啡豆', 12), (2, '紙杯', 40);
```

```
INSERT 0 2
```

淑芬說：「放進兩筆。」

```
SELECT id, item, qty FROM lockwait_demo ORDER BY id;
```

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 紙杯   |  40
(2 rows)
```

老周說：「id 1 是咖啡豆 12，id 2 是紙杯 40。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1202655
(1 row)
```

阿哲說：「連線 A 的後端程序編號是 1202655。等一下兩個連線來回切換，就靠這個編號認人。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示多了星號，連線 A 進入交易了。」

```
UPDATE lockwait_demo SET qty = 13 WHERE id = 1;
```

```
UPDATE 1
```

阿哲說：「連線 A 把咖啡豆改成 13，但先不結束交易。這時候咖啡豆那一列被連線 A 占著。我按 Ctrl-Z 把這個 psql 暫停。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

老周說：「[1]+ Stopped。暫停的只是畫面上的 psql，交易還在吧。」

阿哲說：「還在，占著的那一列也還在。接著開第二個連線，當作連線 B。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1202681
(1 row)
```

淑芬說：「連線 B 的編號是 1202681，和連線 A 不一樣。」

```
SELECT id, item, qty FROM lockwait_demo ORDER BY id;
```

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 紙杯   |  40
(2 rows)
```

老周說：「奇怪，連線 A 明明改成 13 了，這裡看到的咖啡豆還是 12。」

阿哲說：「因為連線 A 還沒提交，連線 B 看到的是改之前的資料。一般的讀取也不用等連線 A，所以馬上就回來了。現在在連線 B 設定等待上限。」

```
SET lock_timeout = '2s';
```

```
SET
```

淑芬說：「回覆 SET。」

```
SHOW lock_timeout;
```

```
 lock_timeout 
--------------
 2s
(1 row)
```

老周說：「lock_timeout 是 2s，也就是最多等 2 秒。」

```
\timing on
```

阿哲說：「打開計時，等一下每一句花了多久都會寫在結果下面。」

```
Timing is on.
```

```
UPDATE lockwait_demo SET qty = 14 WHERE id = 1;
```

淑芬說：「連線 B 也要改咖啡豆，這次先不開交易。」

```
ERROR:  canceling statement due to lock timeout
CONTEXT:  waiting for ShareLock on transaction 11447
while updating tuple (0,1) in relation "lockwait_demo"
Time: 2001.190 ms (00:02.001)
```

老周說：「ERROR:  canceling statement due to lock timeout。花了 2001.190 ms，差不多就是 2 秒。」

阿哲說：「下面的 CONTEXT 寫著 waiting for ShareLock on transaction 11447，while updating tuple (0,1) in relation lockwait_demo。它在等另一個交易結束，等了 2 秒就取消這句指令。之後的提示還是 island_light=>。」

淑芬說：「不像前面幾篇那樣把連線斷掉。」

阿哲說：「對，這裡是 ERROR，連線還在。剛才是在交易外送的，被取消的只有這一句，接下來可以直接下別的指令。那如果一句指令本身要跑 3 秒，比 2 秒長呢。」

```
SELECT pg_sleep(3);
```

```
 pg_sleep 
----------
 
(1 row)

Time: 3003.664 ms (00:03.004)
```

老周說：「pg_sleep 跑了 3003.664 ms，正常完成，沒有被取消。」

阿哲說：「因為它不是在等鎖。lock_timeout 只管等鎖的時間，不管指令本身執行多久。要限制整句指令的執行時間，是前面講過的 statement_timeout。」

```
BEGIN;
```

淑芬說：「那在交易裡面逾時，結果會一樣嗎。」

阿哲說：「開一個交易來看看。先改另一列紙杯。」

```
BEGIN
Time: 0.158 ms
```

```
UPDATE lockwait_demo SET qty = 41 WHERE id = 2;
```

```
UPDATE 1
Time: 0.539 ms
```

老周說：「UPDATE 1，只花 0.539 ms。」

阿哲說：「紙杯那一列沒有人占著，所以連線 B 很快就改好了。接著改咖啡豆。」

```
UPDATE lockwait_demo SET qty = 14 WHERE id = 1;
```

```
ERROR:  canceling statement due to lock timeout
CONTEXT:  waiting for ShareLock on transaction 11447
while updating tuple (0,1) in relation "lockwait_demo"
Time: 2000.683 ms (00:02.001)
```

淑芬說：「又是 canceling statement due to lock timeout，CONTEXT 也一樣，花了 2000.683 ms。」

阿哲說：「這次提示的星號換成了表示出錯的符號。整個交易進入錯誤狀態了，不能只當作這一句沒做。」

```
SELECT id, item, qty FROM lockwait_demo ORDER BY id;
```

老周說：「我只是讀一下也不行嗎。」

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
Time: 0.261 ms
```

阿哲說：「不行。current transaction is aborted, commands ignored until end of transaction block，意思是這個交易已經中止，結束之前的指令都會被忽略。」

淑芬說：「那剛才改好的紙杯呢。」

阿哲說：「先 ROLLBACK 結束這個交易，再看。」

```
ROLLBACK;
```

```
ROLLBACK
Time: 0.192 ms
```

老周說：「提示回到 island_light=>。」

```
SELECT id, item, qty FROM lockwait_demo ORDER BY id;
```

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 紙杯   |  40
(2 rows)

Time: 0.391 ms
```

淑芬說：「紙杯是 40，咖啡豆是 12。」

阿哲說：「同一個交易裡改紙杯的那一句也一起撤銷了。所以在交易裡遇到 lock timeout，前面做過的修改也得重新來過。」

```
SHOW lock_timeout;
```

```
 lock_timeout 
--------------
 2s
(1 row)

Time: 0.226 ms
```

老周說：「lock_timeout 還是 2s。」

阿哲說：「SET 是在開始交易之前做的，不會跟著這次 ROLLBACK 消失。接下來要讓連線 A 放開咖啡豆。」

```
^Z
```

```
[2]+  Stopped                 psql -d island_light
```

淑芬說：「[2]+ Stopped，連線 B 暫停了。」

```
fg %1
```

```
psql -d island_light
```

老周說：「fg %1 叫回了 psql -d island_light。按一次 Enter 之後，提示是 island_light=*>。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1202655
(1 row)
```

阿哲說：「編號是 1202655，確實是連線 A。」

```
SHOW lock_timeout;
```

```
 lock_timeout 
--------------
 0
(1 row)
```

淑芬說：「這裡的 lock_timeout 是 0。我以為剛才設過了。」

阿哲說：「剛才是在連線 B 設的。SET 只對那個連線有效，連線 A 維持原本的 0。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「連線 A 也 ROLLBACK 了，咖啡豆那一列就放開了。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

阿哲說：「把連線 A 暫停，回到連線 B。」

```
fg %2
```

```
psql -d island_light
```

淑芬說：「按一次 Enter，提示是 island_light=>。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1202681
(1 row)

Time: 0.405 ms
```

老周說：「編號 1202681，是連線 B。」

```
BEGIN;
```

```
BEGIN
Time: 0.207 ms
```

阿哲說：「再開一次交易，送剛才逾時的同一句 UPDATE。lock_timeout 仍然是 2s。」

```
UPDATE lockwait_demo SET qty = 14 WHERE id = 1;
```

```
UPDATE 1
Time: 0.453 ms
```

淑芬說：「這次立刻就是 UPDATE 1，只花 0.453 ms。」

阿哲說：「連線 A 已經放開，這一句不用等，所以在上限之前就拿到了。」

```
SELECT id, item, qty FROM lockwait_demo ORDER BY id;
```

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  14
  2 | 紙杯   |  40
(2 rows)

Time: 0.433 ms
```

老周說：「咖啡豆變成 14，紙杯是 40。」

阿哲說：「這只是示範，一樣撤銷。」

```
ROLLBACK;
```

```
ROLLBACK
Time: 0.247 ms
```

淑芬說：「交易結束了。」

```
\timing off
```

```
Timing is off.
```

老周說：「計時也關了。」

```
RESET lock_timeout;
```

```
RESET
```

阿哲說：「用 RESET 把 lock_timeout 改回原本的值。」

```
SHOW lock_timeout;
```

```
 lock_timeout 
--------------
 0
(1 row)
```

淑芬說：「回到 0 了。連線 B 可以離開 psql 了。」

阿哲說：「離開之後回到 shell，再把連線 A 叫回來。」

```
fg %1
```

```
psql -d island_light
```

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1202655
(1 row)
```

老周說：「1202655，是連線 A。」

```
DROP TABLE lockwait_demo;
```

```
DROP TABLE
```

阿哲說：「示範資料表刪掉了。最後檢查資料庫。」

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

淑芬說：「資料表只剩 purchase 和 vendor。」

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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

阿哲說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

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

淑芬說：「擴充只有 plpgsql。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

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

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「連線 A 也離開 psql，再用 jobs 看有沒有留下暫停的工作。」

```
jobs
```

老周說：「jobs 什麼都沒列出來，兩個連線都結束了。」

阿哲說：「想避免一句指令一直等鎖，可以在需要的連線裡設 lock_timeout。逾時之後，要分清楚是在交易外還是交易裡，交易裡要先 ROLLBACK。」

淑芬說：「今天用 lock_timeout 限制等鎖的時間。預設是 0，表示不限制。連線 A 在交易裡占著咖啡豆那一列，連線 B 設成 2s 之後去改同一列，約 2 秒出現 canceling statement due to lock timeout。交易外出錯，只有那一句被取消。不在等鎖的 pg_sleep(3) 跑了約 3 秒也沒事。交易裡出錯，後面的指令都會被拒絕，要 ROLLBACK，同一交易裡先改的紙杯也一起撤銷。連線 A 放開之後，同一句 UPDATE 立刻成功。最後 RESET 回到 0，示範資料表也刪掉了。」

老周說：「我也記住了，要改資料就早點結束交易，別讓別人一直等。」

下面是實際在終端機跑過的畫面。

![第一百一十五篇終端機畫面：用 lock_timeout 限制等待鎖的時間](/images/posts/pg-99-lock-timeout/terminal.png)
