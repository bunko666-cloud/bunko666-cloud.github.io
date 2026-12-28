---
title: "用 statement_timeout 限制一句查詢的時間"
date: 2026-12-29T04:56:15+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "statement_timeout", "SET LOCAL", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 EXPLAIN ANALYZE 看查詢實際執行的時間，這一篇用 statement_timeout 限制一句查詢的時間。statement_timeout 目前的值是 0，表示沒有限制。在連線裡設成 200ms 之後，很快完成的 purchase 查詢正常回傳五筆，故意等 2 秒的 pg_sleep 則出現 canceling statement due to statement timeout。在交易外面出錯後，提示不變，可以繼續下一句。在交易裡超過時間之後，交易變成中止狀態，再送的查詢出現 current transaction is aborted，要用 ROLLBACK 結束交易。交易裡用 SET LOCAL 設成 1s，pg_sleep 一樣被取消，ROLLBACK 之後 statement_timeout 回到 200ms，表示 SET LOCAL 只在那個交易裡有效。最後 RESET 回到 0，pg_sleep 等完 2 秒正常結束，purchase 和 vendor 沒有改變。"
---

上一篇：[用 EXPLAIN ANALYZE 看查詢實際執行的時間](/posts/pg-94-explain-analyze/)

# 用 statement_timeout 限制一句查詢的時間

淑芬說：「上一篇用 EXPLAIN ANALYZE 看查詢實際執行的時間。如果一句查詢跑太久，一直占著連線，能不能限制它最多跑多久。」

阿哲說：「可以設定 statement_timeout。一句句子執行超過這個時間，PostgreSQL 就會取消它。今天只在這個連線裡用 SET，不改伺服器整體的設定，離開前再改回原本的值。」

老周說：「這和之前看過的 lock_timeout 一樣嗎。」

阿哲說：「不一樣。lock_timeout 限制的是等鎖的時間，第一百零八篇看過。statement_timeout 限制的是一句句子從開始到結束的時間，不管它是不是在等鎖。今天看 statement_timeout。」

淑芬說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。只讀 purchase，另外用 pg_sleep 故意等幾秒，看超過限制時會怎樣。」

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

阿哲說：「先看 statement_timeout 目前的值。」

```
SHOW statement_timeout;
```

```
 statement_timeout 
-------------------
 0
(1 row)
```

老周說：「statement_timeout 是 0。」

阿哲說：「0 表示沒有限制，一句句子不管跑多久，都不會因為時間被取消。這是這台目前的預設值。接著把這個連線的 statement_timeout 設成 200ms，也就是 0.2 秒。」

```
SET statement_timeout = '200ms';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「再看一次 statement_timeout，確認設定生效。」

```
SHOW statement_timeout;
```

```
 statement_timeout 
-------------------
 200ms
(1 row)
```

老周說：「statement_timeout 變成 200ms 了。」

阿哲說：「先跑一句很快就完成的查詢。讀出 purchase 的 item、qty、supplier，照 item 排序。」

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

淑芬說：「五筆都讀出來了，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。這句查詢沒有被取消。」

阿哲說：「purchase 只有五筆，這句查詢遠不到 0.2 秒就完成，所以在限制之內，正常回傳結果。接著用 pg_sleep 故意等 2 秒，這比 200ms 長很多。」

```
SELECT pg_sleep(2);
```

```
ERROR:  canceling statement due to statement timeout
```

老周說：「出現 ERROR:  canceling statement due to statement timeout。提示仍然是交易外的 island_light=>。」

阿哲說：「pg_sleep(2) 要等 2 秒，超過了 200ms，PostgreSQL 就取消這句句子，回報因為 statement timeout 而取消。在交易外面，一句句子出錯之後，連線還是可以繼續下一句，提示也沒有變。」

淑芬說：「如果是在交易裡面超過時間，會怎樣。」

阿哲說：「開始一個交易看看。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，表示現在在交易裡。」

阿哲說：「先在交易裡再讀一次 purchase。」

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

淑芬說：「五筆一樣讀出來了，交易裡很快完成的查詢也正常。」

阿哲說：「在交易裡再跑一次 pg_sleep(2)。」

```
SELECT pg_sleep(2);
```

```
ERROR:  canceling statement due to statement timeout
```

老周說：「一樣出現 ERROR:  canceling statement due to statement timeout。這次提示變成交易出錯後的樣子，中間是一個驚嘆號。」

阿哲說：「在交易裡，一句句子出錯之後，整個交易就變成中止的狀態，後面的句子都不能再執行，只能結束交易。再送一句 SELECT count(*) FROM purchase 看看。」

```
SELECT count(*) FROM purchase;
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

淑芬說：「出現 ERROR:  current transaction is aborted, commands ignored until end of transaction block。提示還是交易出錯後的樣子。」

阿哲說：「這句 count 本身沒有問題，但是交易已經中止，所以被忽略。要結束這個交易，用 ROLLBACK。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「ROLLBACK 之後離開了交易。看一下 statement_timeout 現在是多少。」

```
SHOW statement_timeout;
```

```
 statement_timeout 
-------------------
 200ms
(1 row)
```

淑芬說：「statement_timeout 還是 200ms。」

阿哲說：「剛才的 SET 是在交易外面做的，ROLLBACK 不會把它取消，所以還是 200ms。」

老周說：「如果只想在某一個交易裡用比較短的限制，交易結束後回到原本的值，可以嗎。」

阿哲說：「可以，在交易裡用 SET LOCAL。先開始一個新的交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示又變成 island_light=*>。」

阿哲說：「在交易裡用 SET LOCAL 把 statement_timeout 設成 1s。」

```
SET LOCAL statement_timeout = '1s';
```

```
SET
```

淑芬說：「回覆 SET。」

阿哲說：「看一下交易裡的 statement_timeout。」

```
SHOW statement_timeout;
```

```
 statement_timeout 
-------------------
 1s
(1 row)
```

老周說：「statement_timeout 變成 1s 了。」

阿哲說：「交易裡現在用的是 1 秒的限制。再跑一次 pg_sleep(2)，2 秒比 1 秒長。」

```
SELECT pg_sleep(2);
```

```
ERROR:  canceling statement due to statement timeout
```

淑芬說：「出現 ERROR:  canceling statement due to statement timeout，提示又變成交易出錯後的樣子。」

阿哲說：「1 秒的限制也生效了，pg_sleep(2) 被取消，交易也中止了。用 ROLLBACK 結束交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，提示變回 island_light=>。」

阿哲說：「再看 statement_timeout。」

```
SHOW statement_timeout;
```

```
 statement_timeout 
-------------------
 200ms
(1 row)
```

淑芬說：「statement_timeout 是 200ms，不是 1s。」

阿哲說：「SET LOCAL 只在那個交易裡有效。交易結束之後，就回到交易外面設定的 200ms。接著用 RESET 把 statement_timeout 改回原本的值。」

```
RESET statement_timeout;
```

```
RESET
```

老周說：「回覆 RESET。」

阿哲說：「看一下 statement_timeout。」

```
SHOW statement_timeout;
```

```
 statement_timeout 
-------------------
 0
(1 row)
```

淑芬說：「statement_timeout 回到 0 了，和一開始一樣。」

阿哲說：「再跑一次 pg_sleep(2)，看沒有限制的時候能不能等完 2 秒。」

```
SELECT pg_sleep(2);
```

```
 pg_sleep 
----------
 
(1 row)
```

老周說：「等完了，回傳一列，pg_sleep 那一欄是空的，最後是 (1 row)。沒有出現錯誤。」

阿哲說：「statement_timeout 回到 0 之後，沒有時間限制，pg_sleep(2) 等完 2 秒就正常結束。pg_sleep 本身不回傳有意義的內容，所以那一欄是空的。」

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

老周說：「只有 purchase 和 vendor。」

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

淑芬說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

老周說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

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

淑芬說：「擴充仍只有 plpgsql。」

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

老周說：「今天用 statement_timeout 限制一句查詢的時間。一開始 statement_timeout 是 0，表示沒有限制。在連線裡設成 200ms 之後，很快完成的 purchase 查詢正常回傳五筆，故意等 2 秒的 pg_sleep(2) 出現 ERROR:  canceling statement due to statement timeout。在交易外面出錯，提示不變，可以繼續下一句。在交易裡超過時間，交易變成中止狀態，再送的 SELECT count(*) FROM purchase 出現 ERROR:  current transaction is aborted, commands ignored until end of transaction block，要用 ROLLBACK 結束交易。ROLLBACK 之後 statement_timeout 還是 200ms。交易裡用 SET LOCAL 設成 1s，pg_sleep(2) 一樣被取消，ROLLBACK 之後 statement_timeout 回到 200ms，表示 SET LOCAL 只在那個交易裡有效。最後 RESET statement_timeout 回到 0，pg_sleep(2) 等完 2 秒正常結束。purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百一十一篇終端機畫面：用 statement_timeout 限制一句查詢的時間](/images/posts/pg-95-statement-timeout/terminal.png)
