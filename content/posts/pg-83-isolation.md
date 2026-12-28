---
title: "用交易隔離層級看同時進行的交易看到什麼"
date: 2026-12-29T03:44:17+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "交易隔離層級", "READ COMMITTED", "REPEATABLE READ"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 LISTEN 和 NOTIFY 在連線之間傳通知，這一篇用交易隔離層級看同時進行的交易看到什麼。在同一個終端機用 Ctrl-Z 暫停 psql，再用 fg 叫回，讓兩個連線各自保持開著的交易。預設隔離層級是 read committed。在 READ COMMITTED 裡，另一個連線還沒提交時看不到它的修改，提交之後再讀就看到了。在 REPEATABLE READ 裡，另一個連線提交修改之後，交易再讀仍是原本的快照；接著更新對方已經改過並提交的資料列，出現序列化錯誤，交易中止，用 ROLLBACK 結束後才看到對方提交的資料。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 LISTEN 和 NOTIFY 在連線之間傳通知](/posts/pg-82-listen-notify/)

# 用交易隔離層級看同時進行的交易看到什麼

淑芬說：「之前看過交易，也看過儲存點。兩個連線同時在各自的交易裡工作時，一個交易看得到另一個交易剛提交的修改嗎。」

阿哲說：「要看交易的隔離層級。今天看兩種，READ COMMITTED 和 REPEATABLE READ。同樣是一個交易開著的時候，另一個連線提交了修改，這兩種層級再讀一次看到的結果不一樣。」

老周說：「怎麼知道目前是哪一種。」

阿哲說：「用 SHOW transaction_isolation。要指定層級，可以在 BEGIN 後面寫 ISOLATION LEVEL REPEATABLE READ。」

淑芬說：「一個終端機怎麼同時保留兩個連線。」

阿哲說：「在 psql 裡按 Ctrl-Z，會把 psql 暫停，回到 shell。暫停的程式不會結束，連線和開著的交易都還在。在 shell 再開一個 psql，就是第二個連線。之後用 fg 加上工作編號，例如 fg %1、fg %2，把暫停的 psql 叫回前景，就能在兩個連線之間來回切換。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 iso_demo，所有新增和修改都只在 iso_demo 上做，最後把它刪掉。」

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
   1117195
(1 row)
```

老周說：「session_a 是 1117195。每次連線的編號不一定一樣，這次是這個數字。」

阿哲說：「先看預設的交易隔離層級，用 SHOW transaction_isolation。」

```
SHOW transaction_isolation;
```

```
 transaction_isolation 
-----------------------
 read committed
(1 row)
```

淑芬說：「read committed，讀已提交。這是預設的隔離層級。」

阿哲說：「今天只用不碰 purchase 和 vendor 的示範資料表 iso_demo。先建立它，欄位是品項 item 和數量 qty。」

```
CREATE TABLE iso_demo (item text, qty integer);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

阿哲說：「放三筆進去，咖啡豆 12、糖包 30、紙杯 40。這裡沒有另外開交易，自動提交是開著的，寫入後就已經提交，另一個連線也看得到。」

```
INSERT INTO iso_demo VALUES ('咖啡豆', 12), ('糖包', 30), ('紙杯', 40);
```

```
INSERT 0 3
```

淑芬說：「INSERT 0 3，放進三筆。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
 紙杯   |  40
(3 rows)
```

老周說：「三筆，照品項排序是咖啡豆 12、糖包 30、紙杯 40。」

阿哲說：「先看 READ COMMITTED。連線 A 用 BEGIN 開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示變成 island_light=*>，中間多了星號，表示正在交易裡。」

```
SHOW transaction_isolation;
```

```
 transaction_isolation 
-----------------------
 read committed
(1 row)
```

老周說：「交易裡也是 read committed。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
 紙杯   |  40
(3 rows)
```

淑芬說：「連線 A 在交易裡讀到三筆，和剛才一樣。」

阿哲說：「現在要換到另一個連線，而且連線 A 的交易要保持開著。在終端機按 Ctrl-Z，畫面顯示 ^Z，會把 psql 暫停，回到 shell。暫停的只是 psql 這個程式，它和資料庫的連線還在，交易也還開著。」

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

```
SELECT pg_backend_pid() AS session_b;
```

```
 session_b 
-----------
   1117242
(1 row)
```

老周說：「session_b 是 1117242，和連線 A 的 1117195 不同，確實是另一個連線。」

阿哲說：「連線 B 開始交易，新增茶包 28，再把咖啡豆改成 15。先不要提交。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示也變成 island_light=*>。」

```
INSERT INTO iso_demo VALUES ('茶包', 28);
```

```
INSERT 0 1
```

老周說：「INSERT 0 1。」

```
UPDATE iso_demo SET qty = 15 WHERE item = '咖啡豆';
```

```
UPDATE 1
```

淑芬說：「UPDATE 1。連線 B 的交易還沒有 COMMIT。」

阿哲說：「再按 Ctrl-Z，把連線 B 也暫停，回到 shell。」

```
^Z
```

```
[2]+  Stopped                 psql -d island_light
```

老周說：「[2]+ Stopped，第二個 psql 也暫停了。」

阿哲說：「用 fg %1 把第一個 psql，也就是連線 A，叫回前景。叫回來之後，提示不會馬上重新顯示，按一次 Enter 就會出現。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「畫面顯示 psql -d island_light，下面空一行，再下面是 island_light=*>，星號還在，連線 A 仍在交易裡。」

阿哲說：「連線 A 在自己的交易裡再讀一次 iso_demo。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  12
 糖包   |  30
 紙杯   |  40
(3 rows)
```

老周說：「還是三筆，咖啡豆仍是 12，沒有茶包。連線 B 的修改還沒有提交，連線 A 看不到。」

阿哲說：「再暫停連線 A，用 fg %2 回到連線 B，讓連線 B 提交。」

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

淑芬說：「回到連線 B，提示仍是 island_light=*>。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 糖包   |  30
 紙杯   |  40
 茶包   |  28
(4 rows)
```

淑芬說：「連線 B 現在看到四筆，咖啡豆 15，多了茶包 28。」

阿哲說：「暫停連線 B，回到連線 A，連線 A 的交易仍然開著，再讀一次。」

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

老周說：「回到連線 A，提示是 island_light=*>。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 糖包   |  30
 紙杯   |  40
 茶包   |  28
(4 rows)
```

淑芬說：「這次是四筆，咖啡豆變成 15，也出現茶包 28。在 READ COMMITTED 裡，同一個交易中的每一次查詢，都會看到查詢當下已經提交的資料。連線 B 提交之後，連線 A 再讀就看到了。」

阿哲說：「連線 A 提交這個交易。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT。」

阿哲說：「接著看 REPEATABLE READ，可重複讀。連線 A 用 BEGIN ISOLATION LEVEL REPEATABLE READ 開始交易。」

```
BEGIN ISOLATION LEVEL REPEATABLE READ;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示變成 island_light=*>。」

```
SHOW transaction_isolation;
```

```
 transaction_isolation 
-----------------------
 repeatable read
(1 row)
```

老周說：「repeatable read。這個交易的隔離層級已經是可重複讀。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 糖包   |  30
 紙杯   |  40
 茶包   |  28
(4 rows)
```

淑芬說：「四筆，咖啡豆 15、糖包 30、紙杯 40、茶包 28。」

阿哲說：「暫停連線 A，回到連線 B，讓連線 B 再改一次並提交。」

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

```
BEGIN;
```

```
BEGIN
```

淑芬說：「連線 B 開始交易。」

阿哲說：「把糖包改成 50，再新增攪拌棒 80。」

```
UPDATE iso_demo SET qty = 50 WHERE item = '糖包';
```

```
UPDATE 1
```

老周說：「UPDATE 1。」

```
INSERT INTO iso_demo VALUES ('攪拌棒', 80);
```

```
INSERT 0 1
```

淑芬說：「INSERT 0 1。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 攪拌棒 |  80
 糖包   |  50
 紙杯   |  40
 茶包   |  28
(5 rows)
```

老周說：「連線 B 看到五筆，攪拌棒 80 排在咖啡豆後面，糖包是 50。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「連線 B 提交了。」

阿哲說：「暫停連線 B，回到連線 A。連線 A 的 REPEATABLE READ 交易從剛才讀取之後一直開著，再讀一次看看。」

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

老周說：「回到連線 A，提示是 island_light=*>。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 糖包   |  30
 紙杯   |  40
 茶包   |  28
(4 rows)
```

淑芬說：「還是四筆，糖包仍是 30，沒有攪拌棒。連線 B 已經提交的修改，連線 A 在這個交易裡看不到。REPEATABLE READ 會讓交易裡的查詢一直看到交易中第一次讀取時的快照。」

阿哲說：「如果連線 A 在這個交易裡去修改糖包，而糖包已經被連線 B 改過並提交，會怎麼樣。」

```
UPDATE iso_demo SET qty = qty + 1 WHERE item = '糖包';
```

```
ERROR:  could not serialize access due to concurrent update
```

老周說：「出現 ERROR: could not serialize access due to concurrent update。提示的結尾從星號變成驚嘆號，表示交易出錯了。」

阿哲說：「REPEATABLE READ 不讓交易根據舊快照去改別人已經提交的新資料，所以這次更新被拒絕。再讀一次看看。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

淑芬說：「出現 ERROR: current transaction is aborted, commands ignored until end of transaction block。交易出錯之後，後面的指令不會執行，要結束這個交易才行。」

阿哲說：「用 ROLLBACK 結束這個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「交易結束後，連線 A 再讀一次。」

```
SELECT item, qty FROM iso_demo ORDER BY item;
```

```
  item  | qty 
--------+-----
 咖啡豆 |  15
 攪拌棒 |  80
 糖包   |  50
 紙杯   |  40
 茶包   |  28
(5 rows)
```

淑芬說：「五筆，攪拌棒 80，糖包 50。交易結束之後，連線 A 就看到連線 B 已經提交的資料了。」

阿哲說：「示範資料表是在交易外建立並提交的，現在刪掉它。」

```
DROP TABLE iso_demo;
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

淑芬說：「只有 purchase 和 vendor，iso_demo 已經不在了。」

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

阿哲說：「連線 A 離開 psql。連線 B 還暫停在背景，用 fg %2 叫回來。」

```
fg %2
```

```
psql -d island_light
```

老周說：「回到連線 B，提示是 island_light=>，連線 B 沒有開著的交易。連線 B 也離開。」

阿哲說：「回到 shell 後用 jobs 看還有沒有暫停的工作。」

```
jobs
```

淑芬說：「jobs 沒有列出任何工作，兩個 psql 都已經離開，沒有留下開著的連線。」

老周說：「今天看到用交易隔離層級看同時進行的交易看到什麼。預設隔離層級是 read committed。用 Ctrl-Z 暫停 psql、用 fg 叫回，兩個連線各自保持開著的交易。在 READ COMMITTED 裡，連線 B 還沒提交時，連線 A 再讀仍是原來的三筆；連線 B 提交之後，連線 A 再讀看到咖啡豆 15 和新增的茶包。在 REPEATABLE READ 裡，連線 B 提交糖包 50 和新增的攪拌棒之後，連線 A 再讀仍是四筆，糖包仍是 30。連線 A 接著更新糖包，出現序列化錯誤，交易中止，ROLLBACK 之後再讀，才看到五筆和新的糖包 50。最後刪除 iso_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十九篇終端機畫面：用交易隔離層級看同時進行的交易看到什麼](/images/posts/pg-83-isolation/terminal.png)
