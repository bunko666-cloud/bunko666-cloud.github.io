---
title: "用 pg_stat_activity 看目前的連線"
date: 2026-12-29T04:36:37+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "pg_stat_activity", "連線", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 SERIALIZABLE 看交易互相衝突，這一篇用 pg_stat_activity 看目前的連線。不加條件時列出 8 列，背景程序那幾列只有 pid，其他欄位是空的。加上條件只看目前資料庫之後，只剩自己這個連線，state 是 active，query 是這一句自己的前 50 個字元，pid 和 pg_backend_pid 相同。在交易裡從自己這個連線查，state 仍是 active。用 Ctrl-Z 暫停 psql，再開第二個連線，從第二個連線看到第一個連線是 idle in transaction。第一個連線在交易裡再查，卻只看到自己，因為交易裡讀到的是先前取的統計資訊快照。執行 pg_stat_clear_snapshot 之後，看到第二個連線是 idle in transaction，query 是 BEGIN。第二個連線離開後，第一個連線仍先看到舊快照，再清一次快照，第二個連線就不在了。最後 purchase 和 vendor 沒有改變。"
---

上一篇：[用 SERIALIZABLE 看交易互相衝突](/posts/pg-90-serializable/)

# 用 pg_stat_activity 看目前的連線

淑芬說：「上一篇看了 SERIALIZABLE 交易互相衝突。如果想知道現在有哪些連線連到資料庫，各自在做什麼，要看哪裡。」

阿哲說：「可以看 pg_stat_activity。每一列是一個後端程序，可以看到 pid、使用者、應用程式名稱、狀態，以及正在執行或最近執行過的查詢。」

老周說：「state 會有哪些值。」

阿哲說：「常見的有 active，表示正在執行查詢；idle，表示沒有在交易裡，正在等下一個指令；idle in transaction，表示交易已經開始，正在等下一個指令。」

淑芬說：「一個終端機怎麼同時保留兩個連線。」

阿哲說：「和前面幾篇一樣，在 psql 裡按 Ctrl-Z，會把 psql 暫停，回到 shell。暫停的程式不會結束，連線和開著的交易都還在。再用 fg 加上工作編號，把暫停的 psql 叫回前景。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。今天只查詢，不建立資料表，也不結束或取消任何連線。」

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

阿哲說：「先不加條件，看 pg_stat_activity 的 pid、datname、backend_type 和 state。」

```
SELECT pid, datname, backend_type, state FROM pg_stat_activity ORDER BY pid;
```

```
   pid   |   datname    |  backend_type  | state  
---------+--------------+----------------+--------
   52254 |              |                | 
   52255 |              |                | 
   52256 |              |                | 
   52257 |              |                | 
   52259 |              |                | 
   52260 |              |                | 
   52261 |              |                | 
 1161620 | island_light | client backend | active
(8 rows)
```

老周說：「一共 8 列。最後一列的 pid 是 1161620，datname 是 island_light，backend_type 是 client backend，state 是 active。」

淑芬說：「前面 7 列只有 pid，其他欄位都是空的。」

阿哲說：「前面 7 列是背景程序，例如 checkpointer、background writer。box 不是超級使用者，也沒有被授予讀取其他使用者連線資訊的角色，所以這些列只看得到 pid，其他欄位是空的。今天只看 island_light 的用戶端連線，加上 WHERE datname = current_database()，背景程序的 datname 是空的，就不會列出來。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

淑芬說：「選出 pid、usename、application_name、state，query 用 left(query, 50) 只取前 50 個字元，避免太長。」

```
   pid   | usename | application_name | state  |                       query                        
---------+---------+------------------+--------+----------------------------------------------------
 1161620 | box     | psql             | active | SELECT pid, usename, application_name, state, left
(1 row)
```

老周說：「只剩 1 列，pid 是 1161620，usename 是 box，application_name 是 psql，state 是 active。」

淑芬說：「query 是 SELECT pid, usename, application_name, state, left，正好是現在這一句，只顯示前 50 個字元。」

阿哲說：「查 pg_stat_activity 的時候，這一句本身正在執行，所以自己這一列的 state 是 active，query 是這一句自己。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1161620
(1 row)
```

淑芬說：「pg_backend_pid 是 1161620，和剛才那一列的 pid 相同。這個連線當作連線 A。」

阿哲說：「連線 A 開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，星號表示在交易裡。」

阿哲說：「在交易裡再查一次 pg_stat_activity。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name | state  |                       query                        
---------+---------+------------------+--------+----------------------------------------------------
 1161620 | box     | psql             | active | SELECT pid, usename, application_name, state, left
(1 row)
```

淑芬說：「state 還是 active，query 還是這一句自己。」

阿哲說：「交易已經開始，可是查詢的當下這一句正在執行，所以看到的是 active。要看到 idle in transaction，要從另一個連線來看這個連線在等待下一個指令的樣子。」

老周說：「那就再開一個連線。」

阿哲說：「在終端機按 Ctrl-Z，畫面顯示 ^Z，會把 psql 暫停，回到 shell。暫停的只是 psql 這個程式，它和資料庫的連線還在，交易也還開著。」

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
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1161653
(1 row)
```

淑芬說：「pg_backend_pid 是 1161653，和連線 A 的 1161620 不同，確實是另一個連線。」

阿哲說：「從連線 B 查 pg_stat_activity。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name |        state        |                       query                        
---------+---------+------------------+---------------------+----------------------------------------------------
 1161620 | box     | psql             | idle in transaction | SELECT pid, usename, application_name, state, left
 1161653 | box     | psql             | active              | SELECT pid, usename, application_name, state, left
(2 rows)
```

老周說：「現在有 2 列。1161620 是連線 A，state 是 idle in transaction，query 是它上一次執行的那一句。1161653 是連線 B，state 是 active，query 是這一句自己。」

淑芬說：「連線 A 的交易還開著，正在等下一個指令，所以從連線 B 看過去，它是 idle in transaction。」

阿哲說：「連線 B 也開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，連線 B 的提示也變成 island_light=*>。」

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

阿哲說：「從連線 A 查 pg_stat_activity。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name | state  |                       query                        
---------+---------+------------------+--------+----------------------------------------------------
 1161620 | box     | psql             | active | SELECT pid, usename, application_name, state, left
(1 row)
```

老周說：「只有 1 列，只有連線 A 自己，沒有看到連線 B。」

阿哲說：「連線 B 明明還開著。原因是統計資訊的快照。在一個交易裡第一次讀取統計資訊時，PostgreSQL 會取一份快照，這個交易之後再讀，看到的都是同一份快照。連線 A 在這個交易裡，早在連線 B 連進來之前就讀過 pg_stat_activity，所以還看到當時的內容。」

淑芬說：「那要怎麼看到新的內容。」

阿哲說：「在交易裡執行 pg_stat_clear_snapshot()，丟掉這一份快照，下一次讀取就會重新取一份。」

```
SELECT pg_stat_clear_snapshot();
```

```
 pg_stat_clear_snapshot 
------------------------
 
(1 row)
```

老周說：「pg_stat_clear_snapshot 的結果是空的，這個函數沒有回傳值。」

阿哲說：「再查一次 pg_stat_activity。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name |        state        |                       query                        
---------+---------+------------------+---------------------+----------------------------------------------------
 1161620 | box     | psql             | active              | SELECT pid, usename, application_name, state, left
 1161653 | box     | psql             | idle in transaction | BEGIN;
(2 rows)
```

淑芬說：「現在有 2 列了。1161620 是連線 A，state 是 active。1161653 是連線 B，state 是 idle in transaction，query 是 BEGIN;。」

老周說：「連線 B 上一次執行的是 BEGIN，交易開著，正在等下一個指令，所以是 idle in transaction。」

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

阿哲說：「從連線 B 再查一次 pg_stat_activity。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name |        state        |                       query                        
---------+---------+------------------+---------------------+----------------------------------------------------
 1161620 | box     | psql             | idle in transaction | SELECT pid, usename, application_name, state, left
 1161653 | box     | psql             | active              | SELECT pid, usename, application_name, state, left
(2 rows)
```

淑芬說：「2 列。1161620 連線 A 是 idle in transaction，1161653 連線 B 是 active。」

阿哲說：「連線 B 提交交易，然後離開 psql。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。」

```
fg %1
```

淑芬說：「連線 B 離開之後回到 shell，用 fg %1 把暫停的連線 A 叫回前景。」

```
psql -d island_light
```

老周說：「回到連線 A，提示仍是 island_light=*>。」

阿哲說：「從連線 A 查 pg_stat_activity，看連線 B 還在不在。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name |        state        |                       query                        
---------+---------+------------------+---------------------+----------------------------------------------------
 1161620 | box     | psql             | active              | SELECT pid, usename, application_name, state, left
 1161653 | box     | psql             | idle in transaction | BEGIN;
(2 rows)
```

淑芬說：「還是 2 列，1161653 連線 B 仍然列出來，state 是 idle in transaction，query 是 BEGIN;。」

阿哲說：「連線 B 已經離開了，這裡看到的仍是剛才那一份快照。再執行一次 pg_stat_clear_snapshot()。」

```
SELECT pg_stat_clear_snapshot();
```

```
 pg_stat_clear_snapshot 
------------------------
 
(1 row)
```

老周說：「結果又是空的。」

阿哲說：「再查一次。」

```
SELECT pid, usename, application_name, state, left(query, 50) AS query FROM pg_stat_activity WHERE datname = current_database() ORDER BY pid;
```

```
   pid   | usename | application_name | state  |                       query                        
---------+---------+------------------+--------+----------------------------------------------------
 1161620 | box     | psql             | active | SELECT pid, usename, application_name, state, left
(1 row)
```

淑芬說：「只剩 1 列，pid 1161620，是連線 A 自己，state 是 active。連線 B 已經不在 pg_stat_activity 裡了。」

阿哲說：「提交連線 A 的交易。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。」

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

老周說：「今天用 pg_stat_activity 看目前的連線。不加條件時列出 8 列，背景程序那 7 列只有 pid，其他欄位是空的。加上 WHERE datname = current_database() 之後，只剩自己這個連線，state 是 active，query 是這一句自己的前 50 個字元，pid 1161620 和 pg_backend_pid 相同。在交易裡從自己這個連線查，state 仍是 active。開了第二個連線之後，從第二個連線看到第一個連線是 idle in transaction。第一個連線在交易裡再查，只看到自己，因為交易裡讀到的是先前取的統計資訊快照。執行 pg_stat_clear_snapshot() 之後，看到第二個連線 1161653 是 idle in transaction，query 是 BEGIN;。第二個連線離開後，第一個連線仍先看到舊快照裡的第二個連線，再清一次快照，就只剩第一個連線自己。最後 purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零七篇終端機畫面：用 pg_stat_activity 看目前的連線](/images/posts/pg-91-activity/terminal.png)
