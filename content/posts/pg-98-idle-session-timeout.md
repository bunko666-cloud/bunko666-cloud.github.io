---
title: "用 idle_session_timeout 結束閒置的連線"
date: 2026-12-29T05:15:50+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "idle_session_timeout", "連線", "逾時"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "前面幾篇分別用 statement_timeout、idle_in_transaction_session_timeout 和 transaction_timeout 限制查詢和交易的時間，這一篇用 idle_session_timeout 結束在交易外閒置太久的連線。這個設定在 PostgreSQL 19 上可以用，目前的值是 0，表示沒有限制。在連線裡設成 2s 之後，馬上讀 purchase 的筆數，正常回傳 5。接著在交易外閒置 4 秒，再送查詢時出現 FATAL terminating connection due to idle-session timeout，psql 顯示 Attempting reset: Succeeded 並自己重新連上。重新連上後的後端程序編號和原本不同，設定也回到 0。再設成 2s，開始交易後在交易裡閒置 4 秒，查詢正常回傳 5，COMMIT 之後設定仍是 2s，表示交易裡的閒置沒有被這個設定結束。最後 RESET 回到 0，purchase 和 vendor 沒有改變。"
---

上一篇：[用 transaction_timeout 限制一個交易的時間](/posts/pg-97-transaction-timeout/)

# 用 idle_session_timeout 結束閒置的連線

淑芬說：「前面幾篇看過 statement_timeout 限制一句查詢，idle_in_transaction_session_timeout 結束在交易裡閒置太久的連線，上一篇的 transaction_timeout 限制一個交易持續的時間。如果沒有開交易，連線只是停在那裡沒人用，能不能也讓它在閒置太久之後結束。」

阿哲說：「可以設定 idle_session_timeout。一個連線在交易外閒置，也就是等著用戶端送下一句查詢，閒置超過這個時間，就會被結束。今天只在這個連線裡用 SET，不改伺服器整體的設定，離開前再改回原本的值。」

老周說：「上一篇看的是交易持續了多久。今天看的是沒有交易的時候，連線閒置了多久。」

阿哲說：「對。今天先看這個設定在這台 PostgreSQL 19 上能不能用，再看交易外閒置太久會怎樣，也順便看交易裡閒置同樣久會怎樣。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。只讀 purchase，另外用等待讓連線閒置超過限制，看實際出現什麼訊息。」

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

老周說：「提示是交易外的樣子，已經連進 island_light。」

阿哲說：「先記下這個連線的後端程序編號，等一下如果連線被結束又重新接上，可以比對編號有沒有變。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1196819
(1 row)
```

淑芬說：「pg_backend_pid 是 1196819。」

阿哲說：「記下了。接著看 idle_session_timeout 目前的值。」

```
SHOW idle_session_timeout;
```

```
 idle_session_timeout 
----------------------
 0
(1 row)
```

老周說：「idle_session_timeout 是 0。」

阿哲說：「這個設定在這台 PostgreSQL 19 上可以用。0 表示沒有限制，連線在交易外閒置多久都不會因為這個設定被結束。這是這台目前的預設值。接著把這個連線的 idle_session_timeout 設成 2s，也就是 2 秒。」

```
SET idle_session_timeout = '2s';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「再看一次 idle_session_timeout，確認設定生效。」

```
SHOW idle_session_timeout;
```

```
 idle_session_timeout 
----------------------
 2s
(1 row)
```

老周說：「idle_session_timeout 變成 2s 了。」

阿哲說：「先不等，馬上讀一次 purchase 的筆數，看在限制之前送出的查詢會不會正常。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「count 是 5，沒有出現錯誤，提示還是交易外的樣子。」

阿哲說：「從上一句到這一句之間，閒置沒有超過 2 秒，所以查詢正常回來。接著什麼都不送，在交易外等 4 秒，比 2 秒長。」

```
SELECT count(*) FROM purchase;
```

```
FATAL:  terminating connection due to idle-session timeout
server closed the connection unexpectedly
        This probably means the server terminated abnormally
        before or while processing the request.
The connection to the server was lost. Attempting reset: Succeeded.
```

老周說：「沒有回傳筆數，而是出現 FATAL:  terminating connection due to idle-session timeout，接著是 server closed the connection unexpectedly，最後一行是 The connection to the server was lost. Attempting reset: Succeeded. 之後的提示還是交易外的樣子。」

阿哲說：「連線在交易外閒置超過 2 秒，伺服器就把這個連線結束了，原因寫的是 idle-session timeout。等待的 4 秒裡，畫面上沒有出現訊息。訊息是在我們再送出 SELECT count(*) FROM purchase 的時候才出現，因為 psql 這時才發現伺服器已經關閉連線。psql 沒有離開，它自己重新連上，所以寫著 Attempting reset: Succeeded。」

淑芬說：「怎麼知道現在是重新連上的新連線。」

阿哲說：「再看一次後端程序編號。」

```
SELECT pg_backend_pid();
```

```
 pg_backend_pid 
----------------
        1196882
(1 row)
```

老周說：「pg_backend_pid 是 1196882，和一開始的 1196819 不一樣。」

阿哲說：「編號不同，表示這是重新連上的新連線。看一下這個新連線的 idle_session_timeout。」

```
SHOW idle_session_timeout;
```

```
 idle_session_timeout 
----------------------
 0
(1 row)
```

淑芬說：「idle_session_timeout 是 0。」

阿哲說：「剛才的 SET 只在原本那個連線裡有效。連線被結束、重新連上之後，就回到預設的 0。要繼續試，就在這個新連線再設一次 2s。」

```
SET idle_session_timeout = '2s';
```

```
SET
```

老周說：「回覆 SET。」

阿哲說：「看一下設定。」

```
SHOW idle_session_timeout;
```

```
 idle_session_timeout 
----------------------
 2s
(1 row)
```

淑芬說：「idle_session_timeout 又是 2s 了。」

阿哲說：「這次開始一個交易，然後在交易裡什麼都不送，一樣等 4 秒，看交易裡的閒置會不會被這個設定結束。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成交易裡的樣子。」

阿哲說：「等 4 秒之後，讀 purchase 的筆數。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

淑芬說：「count 是 5，沒有出現 FATAL，提示還是交易裡的樣子。」

阿哲說：「交易裡閒置了 4 秒，超過 2 秒，但查詢正常回來，連線沒有被結束。這次看到的是，idle_session_timeout 沒有結束在交易裡閒置的連線。接著 COMMIT。」

```
COMMIT;
```

```
COMMIT
```

老周說：「回覆 COMMIT，提示變回交易外的樣子。」

阿哲說：「看一下 idle_session_timeout 還是不是 2s。」

```
SHOW idle_session_timeout;
```

```
 idle_session_timeout 
----------------------
 2s
(1 row)
```

淑芬說：「idle_session_timeout 還是 2s。」

阿哲說：「連線一直都在，所以剛才的 SET 還在。接著用 RESET 把設定改回原本的值。」

```
RESET idle_session_timeout;
```

```
RESET
```

老周說：「回覆 RESET。」

阿哲說：「看一下 idle_session_timeout。」

```
SHOW idle_session_timeout;
```

```
 idle_session_timeout 
----------------------
 0
(1 row)
```

淑芬說：「idle_session_timeout 回到 0 了，和一開始一樣。」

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

老周說：「今天用 idle_session_timeout 結束在交易外閒置太久的連線。一開始這個設定是 0，表示沒有限制，後端程序編號是 1196819。在連線裡設成 2s 之後，馬上讀 purchase 的筆數，正常回傳 5。接著在交易外閒置 4 秒，等待時畫面上沒有訊息。再送 SELECT count(*) FROM purchase，出現 FATAL:  terminating connection due to idle-session timeout，接著 server closed the connection unexpectedly，最後是 The connection to the server was lost. Attempting reset: Succeeded. psql 沒有離開，而是自己重新連上。重新連上後的編號是 1196882，和原本不同，設定也回到 0。再設成 2s，開始交易，在交易裡閒置 4 秒，再讀 purchase 的筆數，正常回傳 5，COMMIT 之後設定仍是 2s，表示這次交易裡的閒置沒有被這個設定結束。最後 RESET 回到 0。purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百一十四篇終端機畫面：用 idle_session_timeout 結束閒置的連線](/images/posts/pg-98-idle-session-timeout/terminal.png)
