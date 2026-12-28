---
title: "用 SERIALIZABLE 看交易互相衝突"
date: 2026-12-29T04:30:21+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "交易隔離層級", "SERIALIZABLE", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用排序規則決定文字的排列順序，這一篇用 SERIALIZABLE 看交易互相衝突。第九十九篇看過 READ COMMITTED 和 REPEATABLE READ，這一篇接著看 SERIALIZABLE。示範資料表記錄門市早班和門市晚班都在值班，規定至少要留一班在值班。在 BEGIN ISOLATION LEVEL SERIALIZABLE 裡，transaction_isolation 是 serializable。在同一個終端機用 Ctrl-Z 暫停 psql，再用 fg 叫回，讓兩個連線各自保持開著的交易。兩個交易都看到兩班在值班，各自把不同的一班改成不在值班，兩句 UPDATE 都成功。連線 A 提交成功，連線 B 在 COMMIT 時出現序列化錯誤，錯誤之後提示直接回到交易外，ROLLBACK 出現沒有交易進行中的警告。之後門市早班不在值班，門市晚班仍在值班。連線 B 重新開始 SERIALIZABLE 交易，看到只剩一班在值班，不做修改並提交成功。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用排序規則決定文字的排列順序](/posts/pg-89-collation/)

# 用 SERIALIZABLE 看交易互相衝突

淑芬說：「第九十九篇用交易隔離層級看同時進行的交易看到什麼，看的是 READ COMMITTED 和 REPEATABLE READ。還有一種 SERIALIZABLE，是做什麼的。」

阿哲說：「SERIALIZABLE 是最嚴格的隔離層級。它要讓同時進行的交易，結果和這些交易一個接一個執行的結果一樣。如果同時進行的結果做不到這一點，PostgreSQL 會讓其中一個交易出錯。」

老周說：「REPEATABLE READ 不是也會出現序列化錯誤嗎。」

阿哲說：「會。第九十九篇看過，在 REPEATABLE READ 裡，更新對方已經改過並提交的同一列，會出現序列化錯誤。可是兩個交易各自讀同一個條件，再各自修改不同的列，REPEATABLE READ 不一定會擋下來。今天就看這種情形。」

淑芬說：「一個終端機怎麼同時保留兩個連線。」

阿哲說：「和第九十九篇一樣，在 psql 裡按 Ctrl-Z，會把 psql 暫停，回到 shell。暫停的程式不會結束，連線和開著的交易都還在。再用 fg 加上工作編號，把暫停的 psql 叫回前景。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天另外建立示範資料表 duty_demo，所有新增和修改都只在 duty_demo 上做，最後把它刪掉。」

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

淑芬說：「提示是 island_light=>，已經連進 island_light。」

阿哲說：「先看這個連線的 process 編號，等一下用來分辨兩個連線。」

```
SELECT pg_backend_pid() AS session_a;
```

```
 session_a 
-----------
   1156599
(1 row)
```

老周說：「session_a 是 1156599。這個連線當作連線 A。」

阿哲說：「再看預設的交易隔離層級。」

```
SHOW default_transaction_isolation;
```

```
 default_transaction_isolation 
-------------------------------
 read committed
(1 row)
```

淑芬說：「default_transaction_isolation 是 read committed。沒有另外指定時，交易用的就是 READ COMMITTED。」

阿哲說：「建立示範資料表 duty_demo，記錄門市早班和門市晚班有沒有在值班。shift 是班別，設成主鍵，on_duty 是有沒有在值班。」

```
CREATE TABLE duty_demo (shift text PRIMARY KEY, on_duty boolean NOT NULL);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

阿哲說：「寫進兩筆，門市早班和門市晚班，on_duty 都是 true。」

```
INSERT INTO duty_demo VALUES ('門市早班', true), ('門市晚班', true);
```

```
INSERT 0 2
```

淑芬說：「INSERT 0 2，寫進了兩筆。」

阿哲說：「看一下 duty_demo。」

```
SELECT shift, on_duty FROM duty_demo ORDER BY shift;
```

```
  shift   | on_duty 
----------+---------
 門市早班 | t
 門市晚班 | t
(2 rows)
```

老周說：「門市早班和門市晚班的 on_duty 都是 t，兩班都在值班。」

淑芬說：「這裡有一個規定：門市至少要留一班在值班，不能兩班都不在。」

阿哲說：「這個規定沒有寫成資料表的條件，是由程式在修改之前先檢查。每個交易先看兩班是不是都在值班，如果都在，就可以把自己負責的那一班改成不在值班。」

```
BEGIN ISOLATION LEVEL SERIALIZABLE;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，星號表示在交易裡。」

阿哲說：「在這個交易裡看 transaction_isolation。」

```
SHOW transaction_isolation;
```

```
 transaction_isolation 
-----------------------
 serializable
(1 row)
```

淑芬說：「transaction_isolation 是 serializable。BEGIN 後面寫了 ISOLATION LEVEL SERIALIZABLE，這個交易就用 SERIALIZABLE。」

阿哲說：「先提交這個交易。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。」

阿哲說：「現在開始看兩個交易互相衝突的情形。連線 A 開始一個 SERIALIZABLE 交易。」

```
BEGIN ISOLATION LEVEL SERIALIZABLE;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN。」

阿哲說：「連線 A 看兩班有沒有在值班。」

```
SELECT shift, on_duty FROM duty_demo ORDER BY shift;
```

```
  shift   | on_duty 
----------+---------
 門市早班 | t
 門市晚班 | t
(2 rows)
```

老周說：「兩班的 on_duty 都是 t。照規定，連線 A 可以把自己負責的門市早班改成不在值班。先不要改。」

阿哲說：「要換到另一個連線，而且連線 A 的交易要保持開著。在終端機按 Ctrl-Z，畫面顯示 ^Z，會把 psql 暫停，回到 shell。暫停的只是 psql 這個程式，它和資料庫的連線還在，交易也還開著。」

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
   1156638
(1 row)
```

淑芬說：「session_b 是 1156638，和連線 A 的 1156599 不同，確實是另一個連線。」

阿哲說：「連線 B 也開始一個 SERIALIZABLE 交易。」

```
BEGIN ISOLATION LEVEL SERIALIZABLE;
```

```
BEGIN
```

老周說：「回覆 BEGIN。」

阿哲說：「連線 B 也看兩班有沒有在值班。」

```
SELECT shift, on_duty FROM duty_demo ORDER BY shift;
```

```
  shift   | on_duty 
----------+---------
 門市早班 | t
 門市晚班 | t
(2 rows)
```

淑芬說：「連線 B 看到的也是兩班都在值班。照規定，連線 B 可以把自己負責的門市晚班改成不在值班。」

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

阿哲說：「連線 A 把值班的門市早班改成不在值班。」

```
UPDATE duty_demo SET on_duty = false WHERE shift = '門市早班';
```

```
UPDATE 1
```

老周說：「UPDATE 1。連線 A 改的是門市早班這一列，還沒有提交。」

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

老周說：「回到連線 B，提示仍是 island_light=*>。」

阿哲說：「連線 B 把值班的門市晚班改成不在值班。」

```
UPDATE duty_demo SET on_duty = false WHERE shift = '門市晚班';
```

```
UPDATE 1
```

淑芬說：「UPDATE 1，這一句沒有等待，也沒有出錯。連線 B 改的是門市晚班，和連線 A 改的門市早班不是同一列，所以沒有互相卡住。」

老周說：「如果兩個交易都提交，兩班都會變成不在值班，就違反至少留一班的規定了。」

阿哲說：「先暫停連線 B，回到連線 A，讓連線 A 提交。」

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

老周說：「回到連線 A，提示仍是 island_light=*>。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「回覆 COMMIT，提示變回 island_light=>。連線 A 提交成功，門市早班已經改成不在值班。」

阿哲說：「暫停連線 A，回到連線 B，讓連線 B 也提交。」

```
^Z
```

```
[1]+  Stopped                 psql -d island_light
```

老周說：「[1]+ Stopped，連線 A 暫停了。」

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
ERROR:  could not serialize access due to read/write dependencies among transactions
DETAIL:  Reason code: Canceled on identification as a pivot, during commit attempt.
HINT:  The transaction might succeed if retried.
```

老周說：「連線 B 的 COMMIT 沒有成功。出現 ERROR: could not serialize access due to read/write dependencies among transactions。錯誤是在 COMMIT 的時候出現的，不是在前面 UPDATE 的時候。」

阿哲說：「DETAIL 寫 Reason code: Canceled on identification as a pivot, during commit attempt。SERIALIZABLE 會記錄交易讀了哪些資料、改了哪些資料。連線 B 讀到門市早班還在值班，可是連線 A 已經把門市早班改掉並提交了。如果連線 B 也提交，結果就和兩個交易一個接一個執行的結果不同，所以 PostgreSQL 取消了連線 B 的提交。」

淑芬說：「HINT 寫 The transaction might succeed if retried，表示這個交易重新做一次，有可能成功。」

老周說：「錯誤之後，提示直接變回 island_light=>，沒有停在交易裡。」

```
ROLLBACK;
```

```
WARNING:  there is no transaction in progress
ROLLBACK
```

淑芬說：「執行 ROLLBACK，出現 WARNING: there is no transaction in progress，接著回覆 ROLLBACK。提交失敗的時候，這個交易已經結束了，所以這裡沒有交易可以撤回。」

阿哲說：「看一下 duty_demo 現在的內容。」

```
SELECT shift, on_duty FROM duty_demo ORDER BY shift;
```

```
  shift   | on_duty 
----------+---------
 門市早班 | f
 門市晚班 | t
(2 rows)
```

老周說：「門市早班是 f，門市晚班是 t。只有連線 A 的修改留下來，連線 B 的修改沒有寫進去。門市晚班還在值班，規定沒有被違反。」

淑芬說：「如果這兩個交易用的是 REPEATABLE READ，會怎麼樣。」

阿哲說：「REPEATABLE READ 會擋下兩個交易修改同一列的情形，第九十九篇看過那個序列化錯誤。可是這裡兩個交易改的是不同的列，REPEATABLE READ 不一定會擋下，兩個交易都可能提交成功，結果兩班都不在值班。SERIALIZABLE 還會檢查交易讀過的資料有沒有被別的交易改掉，所以這次在 COMMIT 時擋下了連線 B。」

```
BEGIN ISOLATION LEVEL SERIALIZABLE;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN。」

阿哲說：「連線 B 重新做一次，一樣用 SERIALIZABLE，先再看一次兩班的情形。」

```
SELECT shift, on_duty FROM duty_demo ORDER BY shift;
```

```
  shift   | on_duty 
----------+---------
 門市早班 | f
 門市晚班 | t
(2 rows)
```

老周說：「門市早班是 f，門市晚班是 t。現在不是兩班都在值班了。」

阿哲說：「數一下還有幾班在值班。」

```
SELECT count(*) AS on_duty_count FROM duty_demo WHERE on_duty;
```

```
 on_duty_count 
---------------
             1
(1 row)
```

淑芬說：「on_duty_count 是 1，只剩門市晚班在值班。照規定，這一次不能再把門市晚班改成不在值班，所以重新做的時候不做修改。」

阿哲說：「提交這個重新做的交易。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，這一次提交成功。」

```
SELECT shift, on_duty FROM duty_demo ORDER BY shift;
```

```
  shift   | on_duty 
----------+---------
 門市早班 | f
 門市晚班 | t
(2 rows)
```

淑芬說：「門市早班是 f，門市晚班是 t，和重新做之前一樣。」

阿哲說：「示範結束，刪掉 duty_demo。」

```
DROP TABLE duty_demo;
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

淑芬說：「只有 purchase 和 vendor，duty_demo 已經不在了。」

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

阿哲說：「連線 B 離開 psql 之後，用 fg %1 把暫停的連線 A 叫回前景。」

```
fg %1
```

```
psql -d island_light
```

淑芬說：「畫面顯示 psql -d island_light，下面是 island_light=>。連線 A 也離開 psql。」

```
jobs
```

老周說：「jobs 沒有列出任何工作，兩個 psql 都已經結束了。」

淑芬說：「今天用 SERIALIZABLE 看交易互相衝突。示範資料表 duty_demo 裡，門市早班和門市晚班都在值班，規定至少要留一班在值班。在 BEGIN ISOLATION LEVEL SERIALIZABLE 裡，transaction_isolation 是 serializable。兩個 SERIALIZABLE 交易都看到兩班在值班，連線 A 把門市早班改成不在值班，連線 B 把門市晚班改成不在值班，兩句 UPDATE 都成功。連線 A 提交成功，連線 B 在 COMMIT 時出現 could not serialize access due to read/write dependencies among transactions，錯誤之後提示直接回到交易外，再執行 ROLLBACK 出現 there is no transaction in progress 的警告。之後門市早班是 f，門市晚班是 t，規定沒有被違反。連線 B 重新開始 SERIALIZABLE 交易，看到只剩一班在值班，不做修改，提交成功。最後刪除 duty_demo，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零六篇終端機畫面：用 SERIALIZABLE 看交易互相衝突](/images/posts/pg-90-serializable/terminal.png)
