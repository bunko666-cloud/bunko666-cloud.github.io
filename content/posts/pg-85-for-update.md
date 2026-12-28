---
title: "用 SELECT FOR UPDATE 鎖住查到的資料列"
date: 2026-12-29T03:53:23+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "SELECT FOR UPDATE", "資料列鎖", "SKIP LOCKED"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 LOCK TABLE 鎖住資料表，這一篇用 SELECT FOR UPDATE 鎖住查到的資料列。LOCK TABLE 鎖的是整張資料表，FOR UPDATE 鎖的是查詢選到的資料列。在同一個終端機用 Ctrl-Z 暫停 psql，再用 fg 叫回，讓兩個連線各自保持開著的交易。連線 A 在交易裡對咖啡豆執行 FOR UPDATE，pg_locks 顯示這張資料表上的 RowShareLock 已經拿到。連線 B 對同一筆加上 NOWAIT 再查，出現 could not obtain lock on row 錯誤，用 ROLLBACK 結束。連線 B 接著把糖包改成 31，修改成功。連線 B 再用 SKIP LOCKED 查詢，只拿到糖包和紙杯，跳過仍被鎖住的咖啡豆。連線 A 提交之後，連線 B 再對咖啡豆執行 FOR UPDATE NOWAIT 就成功，並把咖啡豆改成 13。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 LOCK TABLE 鎖住資料表](/posts/pg-84-lock-table/)

# 用 SELECT FOR UPDATE 鎖住查到的資料列

淑芬說：「上一篇用 LOCK TABLE 鎖住整張資料表。如果只想改其中一筆，不想讓別的連線同時改同一筆，卻也不想擋住其他筆，要怎麼做。」

阿哲說：「可以用 SELECT FOR UPDATE。它鎖住這次查到的資料列。沒有被查到的資料列，別的連線仍然可以改。」

老周說：「和鎖住整張資料表差在哪裡。」

阿哲說：「LOCK TABLE 的範圍是整張資料表。FOR UPDATE 的範圍是查詢選到的資料列。今天用兩個連線看同一筆被鎖住時，另一筆還能不能改。」

淑芬說：「兩個連線還是放在同一個終端機嗎。」

阿哲說：「是。在 psql 裡按 Ctrl-Z 暫停，回到 shell 再開一個 psql。之後用 fg 加上工作編號叫回暫停的連線。暫停期間，連線和開著的交易都還在。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 row_lock_demo，鎖定和修改都只在這張資料表上做，最後把它刪掉。」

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
   1125820
(1 row)
```

老周說：「session_a 是 1125820。每次連線的編號不一定一樣，這次是這個數字。」

阿哲說：「今天只用不碰 purchase 和 vendor 的示範資料表 row_lock_demo。先建立它，欄位是品項 item 和數量 qty。」

```
CREATE TABLE row_lock_demo (item text, qty integer);
```

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
INSERT INTO row_lock_demo VALUES ('咖啡豆', 12), ('糖包', 30), ('紙杯', 40);
```

```
INSERT 0 3
```

老周說：「INSERT 0 3，放進三筆。」

```
SELECT item, qty FROM row_lock_demo ORDER BY item;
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

阿哲說：「連線 A 用 BEGIN 開始一個交易。FOR UPDATE 拿到的資料列鎖，要等交易結束才會釋放。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，中間多了星號，表示正在交易裡。」

```
SELECT item, qty FROM row_lock_demo WHERE item = '咖啡豆' FOR UPDATE;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
(1 row)
```

淑芬說：「查到一筆，咖啡豆 12。這一句在最後加上 FOR UPDATE，查到的這一筆就被連線 A 鎖住了。」

阿哲說：「資料列鎖本身不會一筆一筆列在 pg_locks 裡。不過 FOR UPDATE 會先在資料表上拿一個 RowShareLock，可以從 pg_locks 看到。」

```
SELECT pid, locktype, mode, granted FROM pg_locks WHERE relation = 'row_lock_demo'::regclass ORDER BY pid, mode;
```

```
   pid   | locktype |     mode     | granted 
---------+----------+--------------+---------
 1125820 | relation | RowShareLock | t
(1 row)
```

老周說：「一列。pid 1125820 就是連線 A，locktype 是 relation，mode 是 RowShareLock，granted 是 t。」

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
   1125861
(1 row)
```

淑芬說：「session_b 是 1125861，和連線 A 的 1125820 不同，確實是另一個連線。」

阿哲說：「連線 B 也開始交易，然後對咖啡豆做同樣的 SELECT FOR UPDATE。後面加上 NOWAIT，這一筆如果已經被別人鎖住，就不要等，直接回報錯誤。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，連線 B 的提示也變成 island_light=*>。」

```
SELECT item, qty FROM row_lock_demo WHERE item = '咖啡豆' FOR UPDATE NOWAIT;
```

```
ERROR:  could not obtain lock on row in relation "row_lock_demo"
```

淑芬說：「出現 ERROR: could not obtain lock on row in relation "row_lock_demo"。提示的結尾從星號變成驚嘆號，表示這個交易出錯了。」

阿哲說：「咖啡豆已經被連線 A 鎖住，連線 B 拿不到這一筆的鎖。錯誤訊息說的是 row，也就是資料列，不是整張資料表。因為加了 NOWAIT，它沒有一直等。如果沒有 NOWAIT，連線 B 會等到連線 A 結束交易才繼續。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「用 ROLLBACK 結束這個出錯的交易，回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「連線 A 還鎖著咖啡豆。連線 B 現在改另一筆，把糖包的數量改成 31。」

```
UPDATE row_lock_demo SET qty = 31 WHERE item = '糖包';
```

```
UPDATE 1
```

淑芬說：「UPDATE 1，修改成功。咖啡豆被鎖住，糖包照樣可以改。」

```
SELECT item, qty FROM row_lock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  31
 紙杯   |  40
(3 rows)
```

老周說：「糖包變成 31，咖啡豆 12、紙杯 40 沒有變。」

阿哲說：「再看 SKIP LOCKED。連線 B 開始交易，查全部資料列並加上 FOR UPDATE SKIP LOCKED。已經被別人鎖住的資料列會直接跳過，不會等，也不會報錯。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN。」

```
SELECT item, qty FROM row_lock_demo ORDER BY item FOR UPDATE SKIP LOCKED;
```

```
 item | qty 
------+-----
 糖包 |  31
 紙杯 |  40
(2 rows)
```

老周說：「只有兩筆，糖包 31 和紙杯 40，沒有咖啡豆。咖啡豆還被連線 A 鎖著，所以被跳過了。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「連線 B 提交，剛才 SKIP LOCKED 鎖住的糖包和紙杯也一起釋放。」

阿哲說：「暫停連線 B，用 fg %1 把連線 A 叫回前景。叫回來之後，提示不會馬上重新顯示，按一次 Enter 就會出現。」

```
^Z
```

```
[2]+  Stopped                 psql -d island_light
```

老周說：「[2]+ Stopped，第二個 psql 也暫停了。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「畫面顯示 psql -d island_light，下面空一行，再下面是 island_light=*>，星號還在，連線 A 仍在交易裡。」

阿哲說：「連線 A 提交交易，釋放咖啡豆的資料列鎖。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。交易結束，咖啡豆的鎖也一起釋放了。」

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
```

老周說：「回到連線 B，提示是 island_light=>。」

阿哲說：「連線 B 開始交易，再對咖啡豆做一次 SELECT FOR UPDATE NOWAIT。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN。」

```
SELECT item, qty FROM row_lock_demo WHERE item = '咖啡豆' FOR UPDATE NOWAIT;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
(1 row)
```

老周說：「這次沒有錯誤，查到咖啡豆 12。連線 A 已經釋放鎖，連線 B 拿到了。」

阿哲說：「連線 B 接著把咖啡豆的數量改成 13。」

```
UPDATE row_lock_demo SET qty = 13 WHERE item = '咖啡豆';
```

```
UPDATE 1
```

淑芬說：「UPDATE 1，修改成功。」

```
COMMIT;
```

```
COMMIT
```

老周說：「連線 B 提交了。」

```
SELECT item, qty FROM row_lock_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  13
 糖包   |  31
 紙杯   |  40
(3 rows)
```

淑芬說：「咖啡豆變成 13，糖包 31、紙杯 40。糖包是剛才連線 A 還鎖著咖啡豆時改的。」

阿哲說：「示範資料表可以刪掉了。」

```
DROP TABLE row_lock_demo;
```

```
DROP TABLE
```

老周說：「回覆 DROP TABLE。」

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

淑芬說：「只有 purchase 和 vendor，row_lock_demo 已經不在了。」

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

淑芬說：「jobs 沒有列出任何工作，兩個 psql 都已經離開，沒有留下開著的連線，也沒有留下資料列鎖。」

老周說：「今天看到用 SELECT FOR UPDATE 鎖住查到的資料列。連線 A 在交易裡對咖啡豆執行 FOR UPDATE，pg_locks 顯示 RowShareLock，granted 是 t。連線 B 對咖啡豆加上 NOWAIT 再查，出現 could not obtain lock on row 錯誤，ROLLBACK 之後交易結束。連線 A 還鎖著咖啡豆時，連線 B 把糖包改成 31，修改成功。連線 B 用 SKIP LOCKED 查詢，只拿到糖包和紙杯。連線 A 提交之後，連線 B 再對咖啡豆執行 FOR UPDATE NOWAIT 就成功，並把咖啡豆改成 13。最後刪除 row_lock_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零一篇終端機畫面：用 SELECT FOR UPDATE 鎖住查到的資料列](/images/posts/pg-85-for-update/terminal.png)
