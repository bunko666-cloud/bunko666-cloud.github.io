---
title: "用 transaction_timeout 限制一個交易的時間"
date: 2026-12-29T05:10:32+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "transaction_timeout", "交易", "逾時"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 idle_in_transaction_session_timeout 結束在交易裡閒置太久的連線，這一篇用 transaction_timeout 限制一個交易從開始算起可以持續多久，包括交易裡閒置的時間和句子正在執行的時間。這個設定在 PostgreSQL 19 上可以用，目前的值是 0，表示沒有限制。在連線裡設成 2s 之後，開始交易並讀出 purchase 的筆數，再閒置 4 秒，再送查詢時出現 FATAL terminating connection due to transaction timeout，psql 顯示 Attempting reset: Succeeded 並自己重新連上。重新連上後的後端程序編號和原本不同，設定也回到 0。再設成 2s，在交易裡執行 pg_sleep 4 秒，同樣出現 transaction timeout 並重新連上，表示正在執行的時間也算在限制裡。再設成 2s，交易在限制之前 COMMIT，沒有出現 FATAL，設定仍是 2s。最後 RESET 回到 0，purchase 和 vendor 沒有改變。"
---

上一篇：[用 idle_in_transaction_session_timeout 結束閒置的交易](/posts/pg-96-idle-transaction-timeout/)

# 用 transaction_timeout 限制一個交易的時間

淑芬說：「上一篇用 idle_in_transaction_session_timeout，結束在交易裡閒置太久的連線。如果交易沒有一直閒置，而是從開始到現在已經過了很久，中間有查詢、也有等待，能不能限制整個交易的時間。」

阿哲說：「可以設定 transaction_timeout。一個交易從開始算起，超過這個時間，就會被結束。這段時間包括交易裡閒置的時間，也包括句子正在執行的時間。今天只在這個連線裡用 SET，不改伺服器整體的設定，離開前再改回原本的值。」

老周說：「上一篇的限制，是交易開著卻沒有句子在跑、閒置太久。今天這個限制，看的是交易本身持續了多久。」

阿哲說：「對。今天先看這個設定在這台 PostgreSQL 19 上能不能用，再分別看交易裡閒置太久，以及交易裡一句查詢跑太久。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。只讀 purchase，另外用等待或 pg_sleep 讓交易超過限制，看實際出現什麼訊息。」

```
pwd
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「目錄對了。今天也用平常的方式連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「提示是 island_light=>，已經連進 island_light。」

阿哲說：「先記下這個連線的後端程序編號，等一下如果連線被結束又重新接上，可以比對編號有沒有變。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1191964
(1 row)
```

淑芬說：「pg_backend_pid 是 1191964。」

阿哲說：「記下了。接著看 transaction_timeout 目前的值。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 0
(1 row)
```

老周說：「transaction_timeout 是 0。」

阿哲說：「這個設定在這台 PostgreSQL 19 上可以用。0 表示沒有限制，交易持續多久都不會因為這個設定被結束。這是這台目前的預設值。接著把這個連線的 transaction_timeout 設成 2s，也就是 2 秒。」

```
SET transaction_timeout = '2s';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「再看一次 transaction_timeout，確認設定生效。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 2s
(1 row)
```

老周說：「transaction_timeout 變成 2s 了。」

阿哲說：「開始一個交易，先做一句短的查詢，再讓這個交易停著，等 4 秒，比 2 秒長。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示變成 island_light=*>，表示現在在交易裡。」

阿哲說：「先讀 purchase 的筆數。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

老周說：「count 是 5，提示還是交易裡的 island_light=*>。」

阿哲說：「查詢很快就回來了。接著什麼都不送，等 4 秒。」

```
SELECT count(*) FROM purchase;
```

```
FATAL:  terminating connection due to transaction timeout
server closed the connection unexpectedly
        This probably means the server terminated abnormally
        before or while processing the request.
The connection to the server was lost. Attempting reset: Succeeded.
```

淑芬說：「沒有回傳筆數，而是出現 FATAL:  terminating connection due to transaction timeout，接著是 server closed the connection unexpectedly，最後一行是 The connection to the server was lost. Attempting reset: Succeeded. 之後的提示是交易外的 island_light=>。」

阿哲說：「交易從開始算起超過 2 秒，而且這段時間是在交易裡閒置，伺服器就把這個連線結束了，原因寫的是 transaction timeout。等待的 4 秒裡，畫面上沒有出現訊息。訊息是在我們再送出 SELECT count(*) FROM purchase 的時候才出現，因為 psql 這時才發現伺服器已經關閉連線。psql 沒有離開，它自己重新連上，所以寫著 Attempting reset: Succeeded，提示回到交易外的樣子。剛才那個交易已經隨著連線一起結束了。」

老周說：「怎麼知道現在是重新連上的新連線。」

阿哲說：「再看一次後端程序編號。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1192029
(1 row)
```

淑芬說：「pg_backend_pid 是 1192029，和一開始的 1191964 不一樣。」

阿哲說：「編號不同，表示這是重新連上的新連線。看一下這個新連線的 transaction_timeout。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 0
(1 row)
```

老周說：「transaction_timeout 是 0。」

阿哲說：「剛才的 SET 只在原本那個連線裡有效。連線被結束、重新連上之後，就回到預設的 0。要繼續試，就在這個新連線再設一次 2s。」

```
SET transaction_timeout = '2s';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「看一下設定。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 2s
(1 row)
```

老周說：「transaction_timeout 又是 2s 了。」

阿哲說：「這次開始交易後，不閒置等待，而是送一句 SELECT pg_sleep(4)，讓這句查詢自己跑 4 秒，看交易裡正在執行的時間會不會算進限制。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示變成 island_light=*>。」

阿哲說：「送出 SELECT pg_sleep(4)。」

```
SELECT pg_sleep(4);
```

```
FATAL:  terminating connection due to transaction timeout
server closed the connection unexpectedly
        This probably means the server terminated abnormally
        before or while processing the request.
The connection to the server was lost. Attempting reset: Succeeded.
```

老周說：「pg_sleep 沒有正常結束，而是出現 FATAL:  terminating connection due to transaction timeout，接著是 server closed the connection unexpectedly，最後一行是 The connection to the server was lost. Attempting reset: Succeeded. 之後的提示是交易外的 island_light=>。」

阿哲說：「這次沒有閒置等下一句。交易裡的 pg_sleep 還在執行，交易持續超過 2 秒，伺服器就結束了這個連線，訊息也是 transaction timeout。所以這個限制不只算交易裡閒置的時間，也算交易裡句子正在執行的時間。psql 一樣自己重新連上。」

淑芬說：「再看後端程序編號。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1192081
(1 row)
```

老周說：「pg_backend_pid 是 1192081，和上一次的 1192029、一開始的 1191964 都不一樣。」

阿哲說：「又是重新連上的新連線。看一下設定。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 0
(1 row)
```

淑芬說：「transaction_timeout 又回到 0。」

阿哲說：「連線再次被結束後，SET 又沒有留下。再設一次 2s，這次讓交易在限制之前就結束。」

```
SET transaction_timeout = '2s';
```

```
SET
```

老周說：「回覆 SET。」

阿哲說：「看一下設定。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 2s
(1 row)
```

淑芬說：「transaction_timeout 又是 2s 了。」

阿哲說：「開始交易，讀一次 purchase 的筆數，然後馬上 COMMIT。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>。」

阿哲說：「讀 purchase 的筆數。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「count 是 5，提示還是交易裡的 island_light=*>。」

阿哲說：「查詢正常回來。接著 COMMIT。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回 island_light=>。」

阿哲說：「這個交易在 2 秒內就結束了，沒有出現 FATAL，連線也還在。看一下 transaction_timeout 還是不是 2s。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 2s
(1 row)
```

淑芬說：「transaction_timeout 還是 2s。」

阿哲說：「交易在限制之前 COMMIT，連線沒有被結束，所以剛才的 SET 還在。接著用 RESET 把設定改回原本的值。」

```
RESET transaction_timeout;
```

```
RESET
```

老周說：「回覆 RESET。」

阿哲說：「看一下 transaction_timeout。」

```
SHOW transaction_timeout;
```

```
 transaction_timeout 
---------------------
 0
(1 row)
```

淑芬說：「transaction_timeout 回到 0 了，和一開始一樣。」

老周說：「最後確認一下資料庫有沒有改變。先看資料表。」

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

阿哲說：「離開 psql，回到 shell。」

老周說：「今天用 transaction_timeout 限制一個交易的時間。一開始這個設定是 0，表示沒有限制，後端程序編號是 1191964。在連線裡設成 2s 之後，開始交易，讀出 purchase 的筆數 5，再閒置 4 秒。等待時畫面上沒有訊息。再送 SELECT count(*) FROM purchase，出現 FATAL:  terminating connection due to transaction timeout，接著 server closed the connection unexpectedly，最後是 The connection to the server was lost. Attempting reset: Succeeded.，提示回到交易外的 island_light=>。psql 沒有離開，而是自己重新連上。重新連上後的編號是 1192029，和原本不同，設定也回到 0。再設成 2s，在交易裡執行 SELECT pg_sleep(4)，同樣出現 transaction timeout，psql 再次自己重新連上，編號變成 1192081，設定又回到 0。這表示交易裡句子正在執行的時間，也算在這個限制裡。再設成 2s，開始交易、讀出筆數 5 之後馬上 COMMIT，沒有出現 FATAL，設定仍是 2s，表示在限制之前結束的交易可以正常提交。最後 RESET 回到 0。purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百一十三篇終端機畫面：用 transaction_timeout 限制一個交易的時間](/images/posts/pg-97-transaction-timeout/terminal.png)
