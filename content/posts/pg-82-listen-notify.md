---
title: "用 LISTEN 和 NOTIFY 在連線之間傳通知"
date: 2026-12-29T03:36:07+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "LISTEN", "NOTIFY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用諮詢鎖協調同時進行的工作，這一篇用 LISTEN 和 NOTIFY 在連線之間傳通知。連線 A 用 LISTEN 聽 purchase_note 和 stock_note，再從 psql 另外執行一個 psql 當作連線 B 送出 NOTIFY。連線 A 保持連線，在下一句查詢做完之後顯示收到的非同步通知，裡面有頻道名稱、附上的內容和送出通知的連線編號。交易裡送出的通知在 COMMIT 之後才送到，ROLLBACK 之後不會送到。UNLISTEN 取消一個頻道之後，只收到仍在聽的頻道；UNLISTEN 加上星號取消全部頻道之後，後來的通知都沒有收到。最後 purchase 和 vendor 沒有改變。"
---

上一篇：[用諮詢鎖協調同時進行的工作](/posts/pg-81-advisory-lock/)

# 用 LISTEN 和 NOTIFY 在連線之間傳通知

淑芬說：「上一篇用諮詢鎖協調同時進行的工作。如果一個程式做完一件事，想告訴另一個連線的程式，例如進貨資料整理好了，可以怎麼做。」

阿哲說：「可以用 LISTEN 和 NOTIFY。想收到通知的連線先用 LISTEN 聽一個頻道，另一個連線用 NOTIFY 對這個頻道送出通知。通知只會送到正在聽這個頻道的連線。」

老周說：「通知可以附上內容嗎。」

阿哲說：「可以。NOTIFY 後面先寫頻道名稱，再接一個逗號和一段文字，這段文字就是附上的內容，也叫 payload。不附內容也可以。」

淑芬說：「不想聽了呢。」

阿哲說：「用 UNLISTEN 取消一個頻道，用 UNLISTEN 加上星號取消這個連線正在聽的所有頻道。今天也會看交易裡送出的通知，什麼時候才會送到。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。通知不會寫進資料表，我們只讀 purchase 和 vendor，看完再確認資料沒有改變。」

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

阿哲說：「先記下這個連線的處理程序編號，等一下對照通知是從哪個連線送來的。這個連線當作連線 A，負責聽。」

```
SELECT pg_backend_pid() AS session_a;
```

```
 session_a 
-----------
   1109367
(1 row)
```

老周說：「session_a 是 1109367。每次連線的編號不一定一樣，這次是這個數字。」

阿哲說：「連線 A 先用 LISTEN 聽 purchase_note 這個頻道。」

```
LISTEN purchase_note;
```

```
LISTEN
```

淑芬說：「回覆 LISTEN，表示已經開始聽了。」

阿哲說：「一個連線可以同時聽好幾個頻道。再聽一個 stock_note。」

```
LISTEN stock_note;
```

```
LISTEN
```

老周說：「也是回覆 LISTEN。」

阿哲說：「用 pg_listening_channels 看這個連線目前在聽哪些頻道。」

```
SELECT pg_listening_channels();
```

```
 pg_listening_channels 
-----------------------
 purchase_note
 stock_note
(2 rows)
```

淑芬說：「兩列，purchase_note 和 stock_note。連線 A 兩個頻道都在聽。」

阿哲說：「現在從 psql 裡用反斜線驚嘆號執行另一個 psql，它會另外連進 island_light，當作連線 B。連線 B 先印出自己的處理程序編號，再對 purchase_note 送出 NOTIFY，附上內容咖啡豆到貨。」

```
\! psql -d island_light -c "SELECT pg_backend_pid() AS session_b;" -c "NOTIFY purchase_note, '咖啡豆到貨';"
```

```
 session_b 
-----------
   1109390
(1 row)

NOTIFY
```

老周說：「session_b 是 1109390，和連線 A 的 1109367 不同，確實是另一個連線。下面回覆 NOTIFY，表示通知已經送出。連線 B 做完就離開了。」

阿哲說：「回到連線 A，這裡還沒有看到通知。通知是非同步送來的，psql 會在一句指令做完之後，把收到的通知顯示出來。所以連線 A 再執行一句簡單的 SELECT 1。」

```
SELECT 1 AS after_notify;
```

```
 after_notify 
--------------
            1
(1 row)

Asynchronous notification "purchase_note" with payload "咖啡豆到貨" received from server process with PID 1109390.
```

淑芬說：「SELECT 1 的結果之後，多了一行 Asynchronous notification，寫著 purchase_note，內容是咖啡豆到貨，來自處理程序 1109390，正是連線 B 的編號。」

阿哲說：「對，這一行就是連線 A 收到的通知。頻道名稱、附上的內容、送出通知的連線編號都在裡面。」

老周說：「NOTIFY 後面也可以不附內容。連線 B 再送一次 purchase_note，這次不附內容。」

```
\! psql -d island_light -c "NOTIFY purchase_note;"
```

```
NOTIFY
```

淑芬說：「回覆 NOTIFY。」

阿哲說：「連線 A 再執行 SELECT 2，讓收到的通知顯示出來。」

```
SELECT 2 AS after_notify;
```

```
 after_notify 
--------------
            2
(1 row)

Asynchronous notification "purchase_note" received from server process with PID 1109404.
```

老周說：「這次的通知寫著 purchase_note，沒有 with payload，表示這則通知沒有附內容。來源是處理程序 1109404，是這次的連線 B。」

阿哲說：「接著看交易。在交易裡送出的 NOTIFY，要等交易 COMMIT 之後才會送出去。」

```
\! psql -d island_light -c "BEGIN;" -c "NOTIFY purchase_note, '交易裡送出';" -c "COMMIT;"
```

```
BEGIN
NOTIFY
COMMIT
```

淑芬說：「連線 B 在同一個 psql 裡依序執行 BEGIN、NOTIFY purchase_note 附上交易裡送出、COMMIT。畫面依序顯示 BEGIN、NOTIFY、COMMIT。」

阿哲說：「連線 A 執行 SELECT 3 看看。」

```
SELECT 3 AS after_commit;
```

```
 after_commit 
--------------
            3
(1 row)

Asynchronous notification "purchase_note" with payload "交易裡送出" received from server process with PID 1109408.
```

老周說：「收到了，purchase_note，內容是交易裡送出，來自處理程序 1109408。連線 B 已經 COMMIT，所以通知送出來了。」

阿哲說：「如果交易最後是 ROLLBACK，通知就不會送出去。再試一次。」

```
\! psql -d island_light -c "BEGIN;" -c "NOTIFY purchase_note, '會撤回';" -c "ROLLBACK;"
```

```
BEGIN
NOTIFY
ROLLBACK
```

淑芬說：「連線 B 這次依序執行 BEGIN、NOTIFY purchase_note 附上會撤回、ROLLBACK。畫面依序顯示 BEGIN、NOTIFY、ROLLBACK。」

阿哲說：「連線 B 那邊雖然顯示了 NOTIFY，但交易撤回了。連線 A 執行 SELECT 4 看看。」

```
SELECT 4 AS after_rollback;
```

```
 after_rollback 
----------------
              4
(1 row)
```

淑芬說：「只有 SELECT 4 的結果，沒有出現通知。ROLLBACK 之後，交易裡送出的通知就取消了，內容會撤回沒有送到連線 A。」

老周說：「連線 A 也在聽 stock_note。換這個頻道送一次。」

```
\! psql -d island_light -c "NOTIFY stock_note, '紙杯剩不多';"
```

```
NOTIFY
```

淑芬說：「連線 B 對 stock_note 送出 NOTIFY，附上紙杯剩不多，回覆 NOTIFY。」

```
SELECT 5 AS after_notify;
```

```
 after_notify 
--------------
            5
(1 row)

Asynchronous notification "stock_note" with payload "紙杯剩不多" received from server process with PID 1109434.
```

老周說：「SELECT 5 之後收到通知，頻道是 stock_note，內容是紙杯剩不多，來自處理程序 1109434。兩個頻道的通知都收得到，而且看得出是哪一個頻道。」

阿哲說：「不想再聽某個頻道時，用 UNLISTEN。連線 A 取消聽 purchase_note。」

```
UNLISTEN purchase_note;
```

```
UNLISTEN
```

淑芬說：「回覆 UNLISTEN。」

阿哲說：「再看一次正在聽的頻道。」

```
SELECT pg_listening_channels();
```

```
 pg_listening_channels 
-----------------------
 stock_note
(1 row)
```

老周說：「只剩 stock_note 一列。purchase_note 已經不聽了。」

阿哲說：「連線 B 接著對兩個頻道各送一次通知，purchase_note 附上取消之後，stock_note 附上茶包到貨。」

```
\! psql -d island_light -c "NOTIFY purchase_note, '取消之後';" -c "NOTIFY stock_note, '茶包到貨';"
```

```
NOTIFY
NOTIFY
```

淑芬說：「兩個 NOTIFY 都回覆了。」

阿哲說：「連線 A 執行 SELECT 6。」

```
SELECT 6 AS after_unlisten;
```

```
 after_unlisten 
----------------
              6
(1 row)

Asynchronous notification "stock_note" with payload "茶包到貨" received from server process with PID 1109449.
```

老周說：「只收到 stock_note 的通知，內容是茶包到貨，來自處理程序 1109449。purchase_note 的取消之後沒有收到，因為連線 A 已經不聽這個頻道了。」

阿哲說：「如果要一次取消所有頻道，用 UNLISTEN 加上星號。」

```
UNLISTEN *;
```

```
UNLISTEN
```

淑芬說：「回覆 UNLISTEN。」

阿哲說：「再看正在聽的頻道。」

```
SELECT pg_listening_channels();
```

```
 pg_listening_channels 
-----------------------
(0 rows)
```

老周說：「沒有資料，0 rows。連線 A 已經沒有在聽任何頻道。」

阿哲說：「連線 B 再對 stock_note 送一次，附上全部取消之後。」

```
\! psql -d island_light -c "NOTIFY stock_note, '全部取消之後';"
```

```
NOTIFY
```

淑芬說：「回覆 NOTIFY。」

```
SELECT 7 AS after_unlisten_all;
```

```
 after_unlisten_all 
--------------------
                  7
(1 row)
```

阿哲說：「SELECT 7 之後只有查詢結果，沒有通知。連線 A 已經不聽 stock_note 了。聽的連線一直保持連線，才收得到通知；取消之後，後來的通知就不會收到。」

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

老周說：「今天看到用 LISTEN 和 NOTIFY 在連線之間傳通知。連線 A 聽了 purchase_note 和 stock_note。另外開的連線 B 對 purchase_note 送出通知，附上咖啡豆到貨，連線 A 在下一句查詢做完之後收到，通知裡有頻道、內容和連線 B 的編號。不附內容的通知也收得到。交易裡送出的通知，COMMIT 之後收到了，ROLLBACK 之後沒有收到。stock_note 的通知也收得到。UNLISTEN purchase_note 之後，只收到 stock_note 的通知。UNLISTEN 加上星號之後，後來的通知沒有收到。最後 purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第九十八篇終端機畫面：用 LISTEN 和 NOTIFY 在連線之間傳通知](/images/posts/pg-82-listen-notify/terminal.png)
