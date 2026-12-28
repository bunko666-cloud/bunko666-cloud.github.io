---
title: "用 idle_in_transaction_session_timeout 結束閒置的交易"
date: 2026-12-29T05:02:13+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "idle_in_transaction_session_timeout", "交易", "閒置連線"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 statement_timeout 限制一句查詢的時間，這一篇用 idle_in_transaction_session_timeout 結束在交易裡閒置太久的連線。這個設定目前的值是 0，表示沒有限制。在連線裡設成 2s 之後，開始交易並閒置 4 秒，再送查詢時出現 FATAL terminating connection due to idle-in-transaction timeout，psql 顯示 Attempting reset: Succeeded 並自己重新連上，提示回到交易外。重新連上後的後端程序編號和原本不同，設定也回到 0。再設成 2s，在交易外面閒置 4 秒，設定仍是 2s，查詢也正常，表示交易外的閒置不會觸發這個限制。最後 RESET 回到 0，在交易裡閒置 4 秒後查詢正常，purchase 和 vendor 沒有改變。"
---

上一篇：[用 statement_timeout 限制一句查詢的時間](/posts/pg-95-statement-timeout/)

# 用 idle_in_transaction_session_timeout 結束閒置的交易

淑芬說：「上一篇用 statement_timeout 限制一句查詢的時間。如果有人開始了交易，卻停在那裡一直不送下一句，交易一直開著，能不能讓這種閒置的交易自動結束。」

阿哲說：「可以設定 idle_in_transaction_session_timeout。連線在交易裡閒置超過這個時間，PostgreSQL 就會結束這個連線。今天只在這個連線裡用 SET，不改伺服器整體的設定，離開前再改回原本的值。」

老周說：「第一百零七篇用 pg_stat_activity 看連線時，看過 idle in transaction 這個狀態。」

阿哲說：「對，idle in transaction 就是交易已經開始，正在等下一個指令。今天看的是這種狀態持續太久時，怎樣讓它結束。statement_timeout 管的是一句句子執行太久，這個設定管的是交易裡沒有句子在執行、一直等下去。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。只讀 purchase，另外在交易裡或交易外面等幾秒，看閒置超過限制時會怎樣。」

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
        1184214
(1 row)
```

淑芬說：「pg_backend_pid 是 1184214。」

阿哲說：「記下了。接著看 idle_in_transaction_session_timeout 目前的值。」

```
SHOW idle_in_transaction_session_timeout;
```

```
 idle_in_transaction_session_timeout 
-------------------------------------
 0
(1 row)
```

老周說：「idle_in_transaction_session_timeout 是 0。」

阿哲說：「0 表示沒有限制。交易開著、卻一直沒有送下一句的連線，不管等多久，都不會因為這個設定被結束。這是這台目前的預設值。接著把這個連線的 idle_in_transaction_session_timeout 設成 2s，也就是 2 秒。」

```
SET idle_in_transaction_session_timeout = '2s';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「再看一次 idle_in_transaction_session_timeout，確認設定生效。」

```
SHOW idle_in_transaction_session_timeout;
```

```
 idle_in_transaction_session_timeout 
-------------------------------------
 2s
(1 row)
```

老周說：「idle_in_transaction_session_timeout 變成 2s 了。」

阿哲說：「開始一個交易，然後什麼都不送，等 4 秒，比 2 秒長。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回覆 BEGIN，提示變成 island_light=*>，表示現在在交易裡。」

阿哲說：「等了 4 秒。等待的時候畫面上沒有出現任何訊息。接著送一句 SELECT count(*) FROM purchase，看看這個連線現在怎樣。」

```
SELECT count(*) FROM purchase;
```

```
FATAL:  terminating connection due to idle-in-transaction timeout
server closed the connection unexpectedly
        This probably means the server terminated abnormally
        before or while processing the request.
The connection to the server was lost. Attempting reset: Succeeded.
```

老周說：「沒有回傳筆數，而是出現 FATAL:  terminating connection due to idle-in-transaction timeout，接著是 server closed the connection unexpectedly，最後一行是 The connection to the server was lost. Attempting reset: Succeeded. 之後的提示是交易外的 island_light=>。」

阿哲說：「交易開著閒置超過 2 秒，伺服器就把這個連線結束了，原因寫的是 idle-in-transaction timeout。訊息是在我們送出下一句的時候才出現，因為 psql 這時才發現伺服器已經關閉連線。psql 沒有離開，它自己重新連上，所以寫著 Attempting reset: Succeeded，提示回到交易外的樣子。剛才那個交易已經隨著連線一起結束了。」

淑芬說：「怎麼知道現在是重新連上的新連線。」

阿哲說：「再看一次後端程序編號。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1184272
(1 row)
```

老周說：「pg_backend_pid 是 1184272，和一開始的 1184214 不一樣。」

阿哲說：「編號不同，表示這是重新連上的新連線。看一下這個新連線的 idle_in_transaction_session_timeout。」

```
SHOW idle_in_transaction_session_timeout;
```

```
 idle_in_transaction_session_timeout 
-------------------------------------
 0
(1 row)
```

淑芬說：「idle_in_transaction_session_timeout 是 0。」

阿哲說：「剛才的 SET 只在原本那個連線裡有效。連線被結束、重新連上之後，就回到預設的 0。要繼續試，就在這個新連線再設一次 2s。」

```
SET idle_in_transaction_session_timeout = '2s';
```

```
SET
```

老周說：「回覆 SET。」

阿哲說：「看一下設定。」

```
SHOW idle_in_transaction_session_timeout;
```

```
 idle_in_transaction_session_timeout 
-------------------------------------
 2s
(1 row)
```

淑芬說：「idle_in_transaction_session_timeout 又是 2s 了。」

阿哲說：「這次不開始交易，就在交易外面什麼都不送，一樣等 4 秒，再看設定。」

```
SHOW idle_in_transaction_session_timeout;
```

```
 idle_in_transaction_session_timeout 
-------------------------------------
 2s
(1 row)
```

老周說：「等了 4 秒之後，idle_in_transaction_session_timeout 還是 2s，沒有出現 FATAL，提示也一直是交易外的 island_light=>。」

阿哲說：「在交易外面閒置，不會觸發這個限制。再讀一次 purchase，確認連線還能正常查詢。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「五筆都讀出來了，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。連線還在，查詢正常。」

阿哲說：「同樣等 4 秒，在交易裡閒置會被結束連線，在交易外面閒置則不會。這就是這個設定名稱裡 in transaction 的意思。接著用 RESET 把設定改回原本的值。」

```
RESET idle_in_transaction_session_timeout;
```

```
RESET
```

老周說：「回覆 RESET。」

阿哲說：「看一下 idle_in_transaction_session_timeout。」

```
SHOW idle_in_transaction_session_timeout;
```

```
 idle_in_transaction_session_timeout 
-------------------------------------
 0
(1 row)
```

淑芬說：「idle_in_transaction_session_timeout 回到 0 了，和一開始一樣。」

阿哲說：「回到 0 之後，在交易裡閒置超過 4 秒，應該不會被結束。開始一個交易，再等 4 秒看看。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示又變成 island_light=*>。」

阿哲說：「等了 4 秒，再送 SELECT count(*) FROM purchase。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「五筆正常讀出來了，沒有出現 FATAL，提示還是交易裡的 island_light=*>。」

阿哲說：「設定回到 0 之後，交易裡閒置 4 秒也不會被結束，交易還開著，可以繼續查詢。用 ROLLBACK 結束這個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

淑芬說：「最後確認一下資料庫有沒有改變。先看資料表。」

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

老周說：「今天用 idle_in_transaction_session_timeout 結束在交易裡閒置太久的連線。一開始這個設定是 0，表示沒有限制，後端程序編號是 1184214。在連線裡設成 2s 之後，開始交易並閒置 4 秒，等待時畫面上沒有訊息。再送 SELECT count(*) FROM purchase，出現 FATAL:  terminating connection due to idle-in-transaction timeout，接著 server closed the connection unexpectedly，最後是 The connection to the server was lost. Attempting reset: Succeeded.，提示回到交易外的 island_light=>。psql 沒有離開，而是自己重新連上。重新連上後的編號是 1184272，和原本不同，設定也回到 0。再設成 2s，在交易外面閒置 4 秒，設定仍是 2s，purchase 也正常讀出五筆，表示交易外的閒置不會觸發這個限制。最後 RESET 回到 0，在交易裡閒置 4 秒後，查詢正常讀出五筆，交易還開著，用 ROLLBACK 結束。purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百一十二篇終端機畫面：用 idle_in_transaction_session_timeout 結束閒置的交易](/images/posts/pg-96-idle-transaction-timeout/terminal.png)
