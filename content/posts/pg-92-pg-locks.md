---
title: "用 pg_locks 看目前的鎖"
date: 2026-12-29T04:42:51+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "pg_locks", "鎖", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 pg_stat_activity 看目前的連線，這一篇用 pg_locks 看目前的鎖。建立示範資料表 locks_demo，連線 A 在交易裡用 SHARE 模式鎖住它。pg_locks 接上 pg_class 之後，可以看到 locks_demo 上的 ShareLock，granted 是 t，也會看到查詢自己讀取系統資料表時拿到的 AccessShareLock。用 Ctrl-Z 暫停 psql，再開第二個連線。連線 B 用 NOWAIT 要 ACCESS EXCLUSIVE，出現 could not obtain lock 錯誤，ROLLBACK 之後沒有留下等待中的鎖。連線 B 設定 lock_timeout 為 8 秒，再要不加 NOWAIT 的 ACCESS EXCLUSIVE，停在那裡等待。從連線 A 查 pg_locks，看到連線 B 的 AccessExclusiveLock，granted 是 f。8 秒過後那一列消失，連線 B 出現 lock timeout 錯誤。pg_locks 在交易裡也看到目前的鎖，不必清統計資訊快照。連線 A 提交之後，locks_demo 上沒有鎖了。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 pg_stat_activity 看目前的連線](/posts/pg-91-activity/)

# 用 pg_locks 看目前的鎖

淑芬說：「上一篇用 pg_stat_activity 看目前的連線。如果想知道現在有哪些鎖被拿著，或者有誰在等鎖，要看哪裡。」

阿哲說：「可以看 pg_locks。每一列是一個已經拿到或正在等待的鎖，可以看到是哪一個 pid、鎖的種類 locktype、鎖的模式 mode，以及 granted 是不是已經拿到。」

老周說：「前面用 LOCK TABLE、SELECT FOR UPDATE 和死結那幾篇，也查過 pg_locks。」

阿哲說：「那幾篇是用 pg_locks 確認某一個鎖有沒有拿到。今天換個角度，看 pg_locks 本身列出什麼，怎麼只看某一張資料表，以及 granted 是 t 和 f 的差別。」

淑芬說：「一個終端機怎麼同時保留兩個連線。」

阿哲說：「和前面幾篇一樣，在 psql 裡按 Ctrl-Z，會把 psql 暫停，回到 shell。暫停的程式不會結束，連線、開著的交易和鎖都還在。再用 fg 加上工作編號，把暫停的 psql 叫回前景。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 locks_demo，鎖只在這張資料表上做，最後把它刪掉。也不會結束或取消任何其他連線。」

```
pwd
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，已經連進 island_light。」

阿哲說：「今天不改 purchase 和 vendor，另外建立一張小的示範資料表 locks_demo，有 id、item、qty 三欄，id 是主鍵。」

```
CREATE TABLE locks_demo (id integer PRIMARY KEY, item text, qty integer);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

阿哲說：「放進三筆資料，咖啡豆 12、糖包 30、紙杯 40。」

```
INSERT INTO locks_demo VALUES (1, '咖啡豆', 12), (2, '糖包', 30), (3, '紙杯', 40);
```

```
INSERT 0 3
```

淑芬說：「回覆 INSERT 0 3，放進了三筆。」

阿哲說：「查一下這三筆。」

```
SELECT id, item, qty FROM locks_demo ORDER BY id;
```

```
 id |  item  | qty 
----+--------+-----
  1 | 咖啡豆 |  12
  2 | 糖包   |  30
  3 | 紙杯   |  40
(3 rows)
```

老周說：「三筆都在，id 是 1、2、3。」

阿哲說：「先看這個連線的 pid，等一下在 pg_locks 裡用 pid 分辨是哪一個連線。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1167465
(1 row)
```

淑芬說：「pg_backend_pid 是 1167465。這個連線當作連線 A。」

阿哲說：「連線 A 開始一個交易，用 LOCK TABLE 以 SHARE 模式鎖住 locks_demo。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，星號表示在交易裡。」

```
LOCK TABLE locks_demo IN SHARE MODE;
```

```
LOCK TABLE
```

淑芬說：「回覆 LOCK TABLE，鎖已經拿到了。」

阿哲說：「用 pg_locks 看連線 A 自己持有的鎖。pg_locks 的 relation 欄位是 oid，不容易直接看出是哪一張資料表，所以用 LEFT JOIN 接上 pg_class，把 relname 一起列出來。條件是 l.pid = pg_backend_pid()，只看自己這個連線。」

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE l.pid = pg_backend_pid() ORDER BY l.locktype, l.mode, c.relname;
```

```
   pid   |  locktype  |      mode       | granted |              relname              
---------+------------+-----------------+---------+-----------------------------------
 1167465 | relation   | AccessShareLock | t       | pg_class
 1167465 | relation   | AccessShareLock | t       | pg_class_oid_index
 1167465 | relation   | AccessShareLock | t       | pg_class_relname_nsp_index
 1167465 | relation   | AccessShareLock | t       | pg_class_tblspc_relfilenode_index
 1167465 | relation   | AccessShareLock | t       | pg_locks
 1167465 | relation   | ShareLock       | t       | locks_demo
 1167465 | virtualxid | ExclusiveLock   | t       | 
(7 rows)
```

老周說：「一共 7 列，pid 都是 1167465，granted 都是 t。」

淑芬說：「其中一列 locktype 是 relation，mode 是 ShareLock，relname 是 locks_demo。這就是剛才 LOCK TABLE 拿到的鎖。」

阿哲說：「另外五列 relation 的 AccessShareLock，relname 是 pg_class、pg_class 的三個索引和 pg_locks。這是這一句查詢自己讀取 pg_locks 和 pg_class 時拿到的鎖，查詢結束就會釋放。最後一列 locktype 是 virtualxid，mode 是 ExclusiveLock，relname 是空的，這是交易自己的虛擬交易編號，不是資料表的鎖。所以看 pg_locks 時，常常要加上條件，只看關心的那張資料表。」

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE c.relname = 'locks_demo' ORDER BY l.pid, l.mode;
```

```
   pid   | locktype |   mode    | granted |  relname   
---------+----------+-----------+---------+------------
 1167465 | relation | ShareLock | t       | locks_demo
(1 row)
```

淑芬說：「這一次把條件改成 c.relname = 'locks_demo'，只看 locks_demo 上的鎖。」

老周說：「只剩 1 列，pid 1167465，locktype 是 relation，mode 是 ShareLock，granted 是 t，relname 是 locks_demo。」

阿哲說：「granted 是 t，表示這個鎖已經拿到。在終端機按 Ctrl-Z，畫面顯示 ^Z，會把 psql 暫停，回到 shell。暫停的只是 psql 這個程式，它和資料庫的連線還在，交易和鎖也都還在。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

老周說：「畫面出現 [1]+ Stopped psql -d island_light，表示第一個 psql 被暫停了，接著出現 shell 提示。」

阿哲說：「在 shell 再執行一次 psql -d island_light，開第二個連線，當作連線 B。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「又出現一次 psql 的開頭訊息，這是新的連線。」

阿哲說：「看連線 B 的 pid。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1167499
(1 row)
```

老周說：「pg_backend_pid 是 1167499，和連線 A 的 1167465 不同，確實是另一個連線。」

阿哲說：「從連線 B 查 locks_demo 上的鎖。」

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE c.relname = 'locks_demo' ORDER BY l.pid, l.mode;
```

```
   pid   | locktype |   mode    | granted |  relname   
---------+----------+-----------+---------+------------
 1167465 | relation | ShareLock | t       | locks_demo
(1 row)
```

淑芬說：「1 列，pid 1167465 是連線 A，mode 是 ShareLock，granted 是 t。連線 B 不在交易裡，也看得到連線 A 持有的鎖。」

阿哲說：「連線 B 開始一個交易，用 ACCESS EXCLUSIVE 模式鎖 locks_demo，並加上 NOWAIT。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，連線 B 的提示也變成 island_light=*>。」

```
LOCK TABLE locks_demo IN ACCESS EXCLUSIVE MODE NOWAIT;
```

```
ERROR:  could not obtain lock on relation "locks_demo"
```

淑芬說：「出現 ERROR: could not obtain lock on relation "locks_demo"，提示變成 island_light=!>，驚嘆號表示交易裡出了錯。」

阿哲說：「SHARE 和 ACCESS EXCLUSIVE 互相衝突。連線 A 拿著 ShareLock，連線 B 要 AccessExclusiveLock 拿不到。加了 NOWAIT，所以不會停在那裡等，直接回報錯誤。交易出錯之後，要先結束這個交易才能繼續。」

老周說：「那就 ROLLBACK。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「再從連線 B 查一次 locks_demo 上的鎖。」

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE c.relname = 'locks_demo' ORDER BY l.pid, l.mode;
```

```
   pid   | locktype |   mode    | granted |  relname   
---------+----------+-----------+---------+------------
 1167465 | relation | ShareLock | t       | locks_demo
(1 row)
```

老周說：「還是 1 列，只有連線 A 的 ShareLock，granted 是 t。NOWAIT 失敗之後不會留下等待中的鎖，所以這裡看不到 granted 是 f 的列。」

淑芬說：「那要怎麼看到等待中的鎖。」

阿哲說：「讓連線 B 真的等一下，但不要一直等。先設定 lock_timeout 為 8s，等鎖超過 8 秒就會自己取消，擷取畫面不會卡住。」

```
SET lock_timeout = '8s';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「連線 B 再開始一個交易，這一次用 ACCESS EXCLUSIVE 鎖 locks_demo，不加 NOWAIT。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示又變成 island_light=*>。」

```
LOCK TABLE locks_demo IN ACCESS EXCLUSIVE MODE;
```

```
^Z
[2]+  Stopped                 psql -d island_light
```

淑芬說：「這一句沒有馬上回覆，停在那裡等待。趁它在等，按 Ctrl-Z，畫面顯示 ^Z，下面是 [2]+ Stopped psql -d island_light，連線 B 被暫停了，但它的後端仍在等鎖。」

阿哲說：「用 fg %1 把第一個 psql，也就是連線 A，叫回前景。叫回來之後，提示不會馬上重新顯示，按一次 Enter 就會出現。」

```
fg %1
```

```
psql -d island_light
```

老周說：「畫面顯示 psql -d island_light，下面空一行，再下面是 island_light=*>，星號還在，連線 A 仍在交易裡。」

阿哲說：「從連線 A 查 locks_demo 上的鎖。」

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE c.relname = 'locks_demo' ORDER BY l.pid, l.mode;
```

```
   pid   | locktype |        mode         | granted |  relname   
---------+----------+---------------------+---------+------------
 1167465 | relation | ShareLock           | t       | locks_demo
 1167499 | relation | AccessExclusiveLock | f       | locks_demo
(2 rows)
```

淑芬說：「現在有 2 列。第一列 pid 1167465，是連線 A，mode 是 ShareLock，granted 是 t。第二列 pid 1167499，是連線 B，mode 是 AccessExclusiveLock，granted 是 f。」

阿哲說：「granted 是 f，表示這一列是正在等待、還沒拿到的鎖。連線 B 在等連線 A 放開 ShareLock。這裡按了一次 Enter，讓提示重新出現，同時等 lock_timeout 的 8 秒過去。」

老周說：「等過了之後再查一次。」

```

```

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE c.relname = 'locks_demo' ORDER BY l.pid, l.mode;
```

```
   pid   | locktype |   mode    | granted |  relname   
---------+----------+-----------+---------+------------
 1167465 | relation | ShareLock | t       | locks_demo
(1 row)
```

淑芬說：「只剩 1 列，連線 A 的 ShareLock，granted 是 t。連線 B 等待的那一列不見了。」

阿哲說：「上一篇在交易裡查 pg_stat_activity，會看到先前取的統計資訊快照。pg_locks 不一樣。連線 A 在這個交易裡，早在連線 B 開始等待之前就查過 pg_locks，這一次仍然看到連線 B 的等待，等待結束後再查，那一列也消失了，不必執行 pg_stat_clear_snapshot()。」

老周說：「那就回到連線 B，看看它那邊發生什麼事。」

阿哲說：「暫停連線 A，用 fg %2 回到連線 B。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

淑芬說：「[1]+ Stopped，連線 A 暫停了。」

```
fg %2
```

```
psql -d island_light
ERROR:  canceling statement due to lock timeout
CONTEXT:  waiting for AccessExclusiveLock on relation 22671 of database 19121
```

老周說：「回到連線 B，畫面先顯示 psql -d island_light，接著是 ERROR: canceling statement due to lock timeout，下面一行 CONTEXT: waiting for AccessExclusiveLock on relation 22671 of database 19121。」

阿哲說：「連線 B 等鎖超過 8 秒，這一句被取消了。CONTEXT 說明它當時在等 locks_demo 上的 AccessExclusiveLock。提示變成 island_light=!>。」

淑芬說：「按一次 Enter，讓提示重新出現，然後 ROLLBACK。」

```

```

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「連線 B 離開 psql，回到 shell，用 fg %1 把暫停的連線 A 叫回前景。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「回到連線 A，提示仍是 island_light=*>。」

阿哲說：「提交連線 A 的交易，放開 ShareLock。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。」

阿哲說：「再查一次 locks_demo 上的鎖。」

```
SELECT l.pid, l.locktype, l.mode, l.granted, c.relname FROM pg_locks l LEFT JOIN pg_class c ON c.oid = l.relation WHERE c.relname = 'locks_demo' ORDER BY l.pid, l.mode;
```

```
 pid | locktype | mode | granted | relname 
-----+----------+------+---------+---------
(0 rows)
```

淑芬說：「0 rows，locks_demo 上已經沒有鎖了。交易結束時，交易裡拿到的鎖都會一起釋放。」

阿哲說：「刪除示範資料表 locks_demo。」

```
DROP TABLE locks_demo;
```

```
DROP TABLE
```

老周說：「回覆 DROP TABLE。」

阿哲說：「最後確認資料庫沒有改變。」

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

淑芬說：「只有 purchase 和 vendor。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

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

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「連線 A 離開 psql，回到 shell 看 jobs。」

```
jobs
```

淑芬說：「jobs 沒有列出任何工作，兩個 psql 都已經結束了。」

老周說：「今天用 pg_locks 看目前的鎖。連線 A 在交易裡用 SHARE 模式鎖住 locks_demo，pg_locks 接上 pg_class 之後，看到連線 A 自己有 7 列鎖，其中 locks_demo 上的是 ShareLock，granted 是 t，其他是查詢自己讀取系統資料表的 AccessShareLock，以及交易自己的 virtualxid。加上 relname 條件之後，只剩 locks_demo 那一列。連線 B 看得到連線 A 的 ShareLock。連線 B 用 NOWAIT 要 ACCESS EXCLUSIVE，出現 could not obtain lock 錯誤，ROLLBACK 之後仍只有連線 A 的 ShareLock。連線 B 設定 lock_timeout 為 8 秒，再要不加 NOWAIT 的 ACCESS EXCLUSIVE，停在那裡等待。從連線 A 看到 2 列，連線 B 的 AccessExclusiveLock 的 granted 是 f。8 秒過後再查，只剩連線 A 的 ShareLock，連線 B 回到前景時出現 lock timeout 錯誤。pg_locks 在交易裡也看到目前的鎖，不必清統計資訊快照。連線 A 提交之後，locks_demo 上是 0 rows。最後刪除 locks_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零八篇終端機畫面：用 pg_locks 看目前的鎖](/images/posts/pg-92-pg-locks/terminal.png)
