---
title: "用諮詢鎖協調同時進行的工作"
date: 2026-12-29T03:29:59+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "諮詢鎖", "advisory lock"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用資料表繼承讓子資料表沿用父資料表的欄位，這一篇用諮詢鎖協調同時進行的工作。諮詢鎖是應用程式自己約定的鎖，用一個數字來識別，本身不會鎖住資料表的資料列。連線 A 用 pg_advisory_lock 拿下編號 1001，再從 psql 另外執行一個 psql 當作連線 B，連線 B 呼叫 pg_try_advisory_lock 得到 f。連線 A 釋放之後，連線 B 再試得到 t，並自己釋放。釋放沒有拿著的鎖時出現警告，回傳 f。交易層級的 pg_advisory_xact_lock 在 COMMIT 或 ROLLBACK 之後自動釋放，連線層級的鎖在 COMMIT 之後仍留著，連線結束時才釋放。最後 pg_locks 沒有留下諮詢鎖，purchase 和 vendor 沒有改變。"
---

上一篇：[用資料表繼承讓子資料表沿用父資料表的欄位](/posts/pg-80-inheritance/)

# 用諮詢鎖協調同時進行的工作

淑芬說：「上一篇用資料表繼承讓子資料表沿用父資料表的欄位。如果有兩個程式同時要做同一件工作，例如同時整理同一批進貨資料，要怎麼讓它們不要同時動手。」

阿哲說：「可以用諮詢鎖。諮詢鎖是應用程式自己約定的鎖，用一個數字來識別。PostgreSQL 只負責記住這個數字現在由誰拿著，本身不會鎖住資料表的資料列。程式之間約定好，做這件工作之前先拿某個編號的鎖，就能協調同時進行的工作。」

老周說：「拿不到的時候會怎樣。」

阿哲說：「pg_advisory_lock 會一直等到拿到為止。pg_try_advisory_lock 不會等，拿得到回傳 t，拿不到立刻回傳 f。用完之後用 pg_advisory_unlock 釋放。另外還有交易層級的 pg_advisory_xact_lock，交易結束時自動釋放。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。諮詢鎖不需要改資料，我們只讀 purchase 和 vendor，看完再確認資料沒有改變。」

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

淑芬說：「提示是 island_light=>，最後是大於號。」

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

老周說：「五筆。照品項排序，依序是咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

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

淑芬說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「先記下這個連線的處理程序編號，等一下對照諮詢鎖是誰拿著的。這個連線當作連線 A。」

```
SELECT pg_backend_pid() AS session_a;
```

```
 session_a 
-----------
   1105982
(1 row)
```

老周說：「session_a 是 1105982。每次連線的編號不一定一樣，這次是這個數字。」

阿哲說：「連線 A 呼叫 pg_advisory_lock(1001)，拿下編號 1001 的諮詢鎖。」

```
SELECT pg_advisory_lock(1001);
```

```
 pg_advisory_lock 
------------------
 
(1 row)
```

淑芬說：「結果是一列空白。pg_advisory_lock 會一直等到拿到鎖為止，拿到之後回傳的型別沒有內容，所以看起來是空白。」

阿哲說：「到 pg_locks 看一下，只看 locktype 是 advisory 的鎖。」

```
SELECT locktype, objid, pid = pg_backend_pid() AS held_by_session_a, mode, granted FROM pg_locks WHERE locktype = 'advisory';
```

```
 locktype | objid | held_by_session_a |     mode      | granted 
----------+-------+-------------------+---------------+---------
 advisory |  1001 | t                 | ExclusiveLock | t
(1 row)
```

老周說：「一筆。locktype 是 advisory，objid 是 1001，held_by_session_a 是 t，表示這個鎖是連線 A 拿著的。mode 是 ExclusiveLock，granted 是 t，表示已經拿到。」

阿哲說：「現在從 psql 裡用反斜線驚嘆號執行另一個 psql，它會另外連進 island_light，當作連線 B。連線 B 先印出自己的處理程序編號，再呼叫 pg_try_advisory_lock(1001)。」

```
\! psql -d island_light -c "SELECT pg_backend_pid() AS session_b;" -c "SELECT pg_try_advisory_lock(1001) AS got_lock;"
```

```
 session_b 
-----------
   1106005
(1 row)

 got_lock 
----------
 f
(1 row)
```

淑芬說：「session_b 是 1106005，和連線 A 的 1105982 不同，確實是另一個連線。got_lock 是 f，連線 B 沒有拿到 1001。」

阿哲說：「pg_try_advisory_lock 不會等。拿得到就回傳 t，拿不到就立刻回傳 f。連線 B 做完就離開了。」

```
SELECT locktype, objid, pid = pg_backend_pid() AS held_by_session_a, mode, granted FROM pg_locks WHERE locktype = 'advisory';
```

```
 locktype | objid | held_by_session_a |     mode      | granted 
----------+-------+-------------------+---------------+---------
 advisory |  1001 | t                 | ExclusiveLock | t
(1 row)
```

老周說：「還是只有一筆，1001 仍由連線 A 拿著。」

阿哲說：「連線 A 用完了，呼叫 pg_advisory_unlock(1001) 釋放。」

```
SELECT pg_advisory_unlock(1001);
```

```
 pg_advisory_unlock 
--------------------
 t
(1 row)
```

淑芬說：「回傳 t，表示釋放成功。」

阿哲說：「再另外開一個連線 B，再試一次 pg_try_advisory_lock(1001)，拿到之後由連線 B 自己呼叫 pg_advisory_unlock(1001)。」

```
\! psql -d island_light -c "SELECT pg_try_advisory_lock(1001) AS got_lock;" -c "SELECT pg_advisory_unlock(1001) AS unlocked;"
```

```
 got_lock 
----------
 t
(1 row)

 unlocked 
----------
 t
(1 row)
```

老周說：「got_lock 是 t，這次連線 B 拿到了。unlocked 也是 t，連線 B 已經釋放。」

阿哲說：「如果釋放一個自己沒有拿著的鎖，會怎樣。連線 A 再呼叫一次 pg_advisory_unlock(1001)。」

```
SELECT pg_advisory_unlock(1001);
```

```
WARNING:  you don't own a lock of type ExclusiveLock
 pg_advisory_unlock 
--------------------
 f
(1 row)
```

淑芬說：「出現 WARNING，寫著 you don't own a lock of type ExclusiveLock，意思是你沒有拿著這個獨占鎖。下面回傳 f，不是錯誤，連線也沒有中斷。」

阿哲說：「所以釋放之後要看回傳值。回傳 f 就表示這個連線本來沒有拿著這個鎖。接著看交易層級的諮詢鎖。」

```
BEGIN;
```

```
BEGIN
```

老周說：「顯示 BEGIN。提示變成 island_light=*>，多了一個星號，表示現在在交易裡。」

```
SELECT pg_advisory_xact_lock(2002);
```

```
 pg_advisory_xact_lock 
-----------------------
 
(1 row)
```

淑芬說：「也是一列空白。pg_advisory_xact_lock(2002) 拿到了編號 2002 的交易層級諮詢鎖。」

```
SELECT locktype, objid, mode, granted FROM pg_locks WHERE locktype = 'advisory';
```

```
 locktype | objid |     mode      | granted 
----------+-------+---------------+---------
 advisory |  2002 | ExclusiveLock | t
(1 row)
```

老周說：「一筆。objid 是 2002，mode 是 ExclusiveLock，granted 是 t。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「顯示 COMMIT。」

```
SELECT locktype, objid, mode, granted FROM pg_locks WHERE locktype = 'advisory';
```

```
 locktype | objid | mode | granted 
----------+-------+------+---------
(0 rows)
```

阿哲說：「沒有資料。COMMIT 之後，交易層級的諮詢鎖 2002 已經自動釋放了。」

```
BEGIN;
```

```
BEGIN
```

老周說：「再開始一個交易。」

```
SELECT pg_advisory_xact_lock(2002);
```

```
 pg_advisory_xact_lock 
-----------------------
 
(1 row)
```

淑芬說：「又拿到 2002。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「這次 ROLLBACK。」

```
SELECT count(*) AS advisory_locks FROM pg_locks WHERE locktype = 'advisory';
```

```
 advisory_locks 
----------------
              0
(1 row)
```

老周說：「advisory_locks 是 0。ROLLBACK 也會釋放交易層級的諮詢鎖。」

阿哲說：「對照一下連線層級的鎖。連線 A 在交易外面拿下 pg_advisory_lock(3003)，然後開始交易再 COMMIT。」

```
SELECT pg_advisory_lock(3003);
```

```
 pg_advisory_lock 
------------------
 
(1 row)
```

淑芬說：「一列空白，拿到了 3003。」

```
BEGIN;
```

```
BEGIN
```

老周說：「顯示 BEGIN。」

```
COMMIT;
```

```
COMMIT
```

淑芬說：「顯示 COMMIT。」

```
SELECT locktype, objid, mode, granted FROM pg_locks WHERE locktype = 'advisory';
```

```
 locktype | objid |     mode      | granted 
----------+-------+---------------+---------
 advisory |  3003 | ExclusiveLock | t
(1 row)
```

阿哲說：「還有一筆，objid 是 3003。連線層級的諮詢鎖不會因為 COMMIT 而釋放，要自己呼叫 pg_advisory_unlock，或者等到連線結束。」

```
SELECT pg_advisory_unlock(3003);
```

```
 pg_advisory_unlock 
--------------------
 t
(1 row)
```

老周說：「回傳 t，3003 釋放了。」

阿哲說：「連線結束會釋放連線層級的鎖，這一點也實際看一次。再開一個連線 B，讓它拿下 pg_advisory_lock(4004)，並在同一個連線裡看 pg_locks。」

```
\! psql -d island_light -c "SELECT pg_advisory_lock(4004);" -c "SELECT locktype, objid FROM pg_locks WHERE locktype = 'advisory' AND pid = pg_backend_pid();"
```

```
 pg_advisory_lock 
------------------
 
(1 row)

 locktype | objid 
----------+-------
 advisory |  4004
(1 row)
```

淑芬說：「連線 B 拿到了 4004，它自己看到一筆 advisory，objid 是 4004。接著這個連線 B 就結束了。」

```
SELECT locktype, objid, mode, granted FROM pg_locks WHERE locktype = 'advisory';
```

```
 locktype | objid | mode | granted 
----------+-------+------+---------
(0 rows)
```

阿哲說：「回到連線 A 再看，沒有資料。連線 B 結束時，它拿著的 4004 已經釋放了。目前這些連線都沒有留下諮詢鎖。」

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

老周說：「進貨仍是五筆，順序和內容都和開始時一樣。」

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

淑芬說：「供應商仍是三家。」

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

阿哲說：「只有 purchase 和 vendor。」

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

老周說：「今天看到用諮詢鎖協調同時進行的工作。連線 A 用 pg_advisory_lock 拿下編號 1001，pg_locks 裡看得到 advisory 的 1001 由連線 A 拿著。另外開的連線 B 呼叫 pg_try_advisory_lock(1001) 得到 f；連線 A 釋放之後，連線 B 再試得到 t，並自己釋放。連線 A 再釋放一次沒有拿著的 1001，出現警告，回傳 f。交易層級的 pg_advisory_xact_lock(2002) 在 COMMIT 之後釋放，另一次在 ROLLBACK 之後也釋放。連線層級的 3003 在 COMMIT 之後仍留著，要呼叫 pg_advisory_unlock 才釋放。連線 B 拿著的 4004，在連線 B 結束之後也釋放了。最後沒有留下諮詢鎖，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十七篇終端機畫面：用諮詢鎖協調同時進行的工作](/images/posts/pg-81-advisory-lock/terminal.png)
