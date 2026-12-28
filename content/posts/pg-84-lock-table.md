---
title: "用 LOCK TABLE 鎖住資料表"
date: 2026-12-29T03:49:06+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "LOCK TABLE", "資料表鎖", "NOWAIT"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用交易隔離層級看同時進行的交易看到什麼，這一篇用 LOCK TABLE 鎖住資料表。諮詢鎖是應用程式用數字約定的鎖，LOCK TABLE 鎖的是資料表本身。在同一個終端機用 Ctrl-Z 暫停 psql，再用 fg 叫回，讓兩個連線各自保持開著的交易。連線 A 在交易裡用 ACCESS EXCLUSIVE 模式鎖住示範資料表，pg_locks 顯示 AccessExclusiveLock 已經拿到。連線 B 用 NOWAIT 再鎖同一張資料表，出現 could not obtain lock 錯誤，用 ROLLBACK 結束。連線 A 提交之後，連線 B 再鎖就成功，並把咖啡豆改成 15。接著兩個連線同時拿到 ACCESS SHARE，這時再要 ACCESS EXCLUSIVE 仍然拿不到。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用交易隔離層級看同時進行的交易看到什麼](/posts/pg-83-isolation/)

# 用 LOCK TABLE 鎖住資料表

淑芬說：「之前用諮詢鎖協調同時進行的工作。如果要鎖的是一張資料表本身，例如整理資料時不希望別的連線同時改它，要怎麼做。」

阿哲說：「可以用 LOCK TABLE。諮詢鎖是應用程式自己約定的鎖，用一個數字來識別。LOCK TABLE 鎖的是資料表本身，鎖住之後，別的連線對這張資料表能做的事，要看鎖的模式。」

老周說：「鎖有強弱之分嗎。」

阿哲說：「有。今天先看最強的 ACCESS EXCLUSIVE，再看比較弱的 ACCESS SHARE，對照兩者能不能同時被不同連線拿著。」

淑芬說：「一個終端機怎麼同時保留兩個連線。」

阿哲說：「做法和上一篇一樣。在 psql 裡按 Ctrl-Z，會把 psql 暫停，回到 shell。暫停的程式不會結束，連線和開著的交易都還在。在 shell 再開一個 psql，就是第二個連線。之後用 fg 加上工作編號，例如 fg %1、fg %2，把暫停的 psql 叫回前景。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 lock_demo，所有鎖定、新增和修改都只在 lock_demo 上做，最後把它刪掉。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，最後是大於號。這個連線當作連線 A。」

```
SELECT pg_backend_pid() AS session_a;
```

```
 session_a 
-----------
   1121896
(1 row)
```

老周說：「session_a 是 1121896。每次連線的編號不一定一樣，這次是這個數字。」

阿哲說：「今天只用不碰 purchase 和 vendor 的示範資料表 lock_demo。先建立它，欄位是品項 item 和數量 qty。」

```
CREATE TABLE lock_demo (item text, qty integer);
```

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO lock_demo VALUES ('咖啡豆', 12), ('糖包', 30), ('紙杯', 40);
```

```
INSERT 0 3
```

老周說：「INSERT 0 3，放進三筆。」

```
SELECT item, qty FROM lock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
 紙杯   |  40
(3 rows)
```

淑芬說：「三筆，照品項排序是咖啡豆 12、糖包 30、紙杯 40。」

阿哲說：「連線 A 用 BEGIN 開始一個交易。資料表鎖要在交易裡拿，交易結束時就會一起釋放。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，中間多了星號，表示正在交易裡。」

```
LOCK TABLE lock_demo IN ACCESS EXCLUSIVE MODE;
```

```
LOCK TABLE
```

淑芬說：「回覆 LOCK TABLE。連線 A 已經用 ACCESS EXCLUSIVE 模式鎖住 lock_demo。」

阿哲說：「ACCESS EXCLUSIVE 是最強的資料表鎖。拿著它的時候，別的連線不能讀、不能改，也不能再鎖這張資料表。用 pg_locks 看這張資料表上的鎖。」

```
SELECT pid, mode, granted FROM pg_locks WHERE relation = 'lock_demo'::regclass ORDER BY pid;
```

```
   pid   |        mode         | granted 
---------+---------------------+---------
 1121896 | AccessExclusiveLock | t
(1 row)
```

老周說：「一列。pid 1121896 就是連線 A，mode 是 AccessExclusiveLock，granted 是 t，表示鎖已經拿到了。」

阿哲說：「現在要換到另一個連線，而且連線 A 的交易要保持開著。在終端機按 Ctrl-Z，畫面顯示 ^Z，會把 psql 暫停，回到 shell。暫停的只是 psql 這個程式，它和資料庫的連線還在，交易也還開著。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

淑芬說：「畫面出現 [1]+ Stopped psql -d island_light，表示第一個 psql 被暫停了，接著出現 shell 提示。」

阿哲說：「在 shell 再執行一次 psql -d island_light，開第二個連線，當作連線 B。」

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
   1121930
(1 row)
```

淑芬說：「session_b 是 1121930，和連線 A 的 1121896 不同，確實是另一個連線。」

阿哲說：「連線 B 也開始交易，然後試著用 ACCESS EXCLUSIVE 模式鎖 lock_demo。後面加上 NOWAIT，拿不到鎖時不要等，直接回報錯誤。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN。」

```
LOCK TABLE lock_demo IN ACCESS EXCLUSIVE MODE NOWAIT;
```

```
ERROR:  could not obtain lock on relation "lock_demo"
```

淑芬說：「出現 ERROR: could not obtain lock on relation "lock_demo"。提示的結尾從星號變成驚嘆號，表示這個交易出錯了。」

阿哲說：「lock_demo 已經被連線 A 用 ACCESS EXCLUSIVE 鎖住，連線 B 拿不到同樣的鎖。因為加了 NOWAIT，它沒有一直等，馬上回報錯誤。如果沒有 NOWAIT，連線 B 會等到連線 A 結束交易才繼續，畫面就會停在那裡。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「用 ROLLBACK 結束這個出錯的交易，回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「暫停連線 B，用 fg %1 把連線 A 叫回前景。叫回來之後，提示不會馬上重新顯示，按一次 Enter 就會出現。」

```
^Z
```

```
[2]+  Stopped                 psql -d island_light
```

淑芬說：「[2]+ Stopped，第二個 psql 也暫停了。」

```
fg %1
```

```
psql -d island_light
```

老周說：「畫面顯示 psql -d island_light，下面空一行，再下面是 island_light=*>，星號還在，連線 A 仍在交易裡。」

阿哲說：「連線 A 提交交易，釋放剛才拿到的資料表鎖。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「回覆 COMMIT，提示變回 island_light=>。交易結束，ACCESS EXCLUSIVE 鎖也一起釋放了。」

阿哲說：「暫停連線 A，用 fg %2 回到連線 B。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

```
fg %2
```

```
psql -d island_light
```

老周說：「回到連線 B，提示是 island_light=>。」

阿哲說：「連線 B 再開始交易，再試一次同樣的 LOCK TABLE，一樣加上 NOWAIT。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN。」

```
LOCK TABLE lock_demo IN ACCESS EXCLUSIVE MODE NOWAIT;
```

```
LOCK TABLE
```

老周說：「這次回覆 LOCK TABLE，沒有錯誤。連線 A 已經釋放鎖，連線 B 拿到了。」

阿哲說：「連線 B 接著把咖啡豆的數量改成 15。」

```
UPDATE lock_demo SET qty = 15 WHERE item = '咖啡豆';
```

```
UPDATE 1
```

淑芬說：「UPDATE 1，修改成功。」

```
SELECT item, qty FROM lock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 糖包   |  30
 紙杯   |  40
(3 rows)
```

老周說：「咖啡豆變成 15，糖包 30、紙杯 40 沒有變。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「連線 B 提交了。」

阿哲說：「再看比較弱的鎖。連線 B 開始交易，用 ACCESS SHARE 模式鎖 lock_demo。一般的 SELECT 讀資料表時，拿的就是 ACCESS SHARE。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN。」

```
LOCK TABLE lock_demo IN ACCESS SHARE MODE;
```

```
LOCK TABLE
```

淑芬說：「回覆 LOCK TABLE。」

```
SELECT pid, mode, granted FROM pg_locks WHERE relation = 'lock_demo'::regclass ORDER BY pid, mode;
```

```
   pid   |      mode       | granted 
---------+-----------------+---------
 1121930 | AccessShareLock | t
(1 row)
```

老周說：「一列，pid 1121930 是連線 B，mode 是 AccessShareLock，granted 是 t。」

阿哲說：「暫停連線 B，回到連線 A，看連線 A 能不能也拿 ACCESS SHARE。」

```
^Z
```

```
[2]+  Stopped                 psql -d island_light
```

```
fg %1
```

```
psql -d island_light
```

淑芬說：「回到連線 A，提示是 island_light=>。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN。」

```
LOCK TABLE lock_demo IN ACCESS SHARE MODE;
```

```
LOCK TABLE
```

淑芬說：「回覆 LOCK TABLE。連線 A 也拿到了 ACCESS SHARE。」

```
SELECT pid, mode, granted FROM pg_locks WHERE relation = 'lock_demo'::regclass ORDER BY pid, mode;
```

```
   pid   |      mode       | granted 
---------+-----------------+---------
 1121896 | AccessShareLock | t
 1121930 | AccessShareLock | t
(2 rows)
```

老周說：「兩列，連線 A 的 1121896 和連線 B 的 1121930 都是 AccessShareLock，granted 都是 t。兩個連線可以同時拿著 ACCESS SHARE。」

阿哲說：「連線 A 在同一個交易裡，再試著用 ACCESS EXCLUSIVE 模式鎖 lock_demo，加上 NOWAIT。」

```
LOCK TABLE lock_demo IN ACCESS EXCLUSIVE MODE NOWAIT;
```

```
ERROR:  could not obtain lock on relation "lock_demo"
```

淑芬說：「出現 ERROR: could not obtain lock on relation "lock_demo"。連線 B 還拿著 ACCESS SHARE，連線 A 就不能把這張資料表升級成 ACCESS EXCLUSIVE。」

阿哲說：「ACCESS SHARE 彼此相容，可是和 ACCESS EXCLUSIVE 不相容。用 ROLLBACK 結束連線 A 這個出錯的交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「暫停連線 A，回到連線 B，讓連線 B 提交。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

```
fg %2
```

```
psql -d island_light
```

淑芬說：「回到連線 B，提示是 island_light=*>，連線 B 的交易還開著。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT。連線 B 的 ACCESS SHARE 也釋放了。」

阿哲說：「示範資料表可以刪掉了。」

```
DROP TABLE lock_demo;
```

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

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

老周說：「只有 purchase 和 vendor，lock_demo 已經不在了。」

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

淑芬說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

老周說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「擴充仍只有 plpgsql。」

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

阿哲說：「連線 B 離開 psql。連線 A 還暫停在背景，用 fg %1 叫回來。」

```
fg %1
```

```
psql -d island_light
```

老周說：「回到連線 A，提示是 island_light=>，連線 A 沒有開著的交易。連線 A 也離開。」

阿哲說：「回到 shell 後用 jobs 看還有沒有暫停的工作。」

```
jobs
```

淑芬說：「jobs 沒有列出任何工作，兩個 psql 都已經離開，沒有留下開著的連線，也沒有留下資料表鎖。」

老周說：「今天看到用 LOCK TABLE 鎖住資料表。連線 A 在交易裡用 ACCESS EXCLUSIVE 鎖住 lock_demo，pg_locks 顯示 AccessExclusiveLock，granted 是 t。連線 B 用 NOWAIT 再鎖，出現 could not obtain lock 錯誤，ROLLBACK 之後交易結束。連線 A 提交並釋放鎖之後，連線 B 再鎖就成功，並把咖啡豆改成 15。後來兩個連線同時拿到 ACCESS SHARE，granted 都是 t，這時連線 A 再要 ACCESS EXCLUSIVE，仍然出現同樣的錯誤。最後刪除 lock_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百篇終端機畫面：用 LOCK TABLE 鎖住資料表](/images/posts/pg-84-lock-table/terminal.png)
