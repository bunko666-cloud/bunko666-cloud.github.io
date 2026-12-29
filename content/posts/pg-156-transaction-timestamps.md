---
title: "比較交易開始、語句開始與當下時間"
date: 2026-12-29T08:30:36+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "時間", "transaction_timestamp", "clock_timestamp"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 jsonb_set_lax 處理商品資料中的空值，這一篇比較 transaction_timestamp、statement_timestamp 和 clock_timestamp，看看同一次交易中不同時間點記錄下來的時間有何差異。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 jsonb_set_lax 處理商品資料中的空值](/posts/pg-155-jsonb-set-lax/)

# 比較交易開始、語句開始與當下時間

淑芬說：「我要記錄每批進貨的時間。同一批資料應該記成相同時間，還是依每一步各自記錄？」

阿哲說：「PostgreSQL 有三種常用的時間函式，分別取得交易開始、語句開始和當下的時間。」

老周說：「我們在同一個交易裡分幾次寫入資料來比較。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

```
psql -d island_light
```

老周說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。」

```
BEGIN;
```

阿哲說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE time_demo (
 id integer PRIMARY KEY,
 tx_time timestamptz NOT NULL DEFAULT transaction_timestamp(),
 stmt_time timestamptz NOT NULL DEFAULT statement_timestamp(),
 clock_time timestamptz NOT NULL DEFAULT clock_timestamp()
);
```

老周說：「建立時間示範表 time_demo，三個欄位分別記錄這三種時間。」

```
CREATE TABLE
```

```
INSERT INTO time_demo (id) VALUES (1);
```

淑芬說：「先寫入第一筆。」

```
INSERT 0 1
```

阿哲說：「回覆 INSERT 0 1。」

```
SELECT pg_sleep(0.1);
```

老周說：「等 0.1 秒，讓前後的時間明顯分開。」

```
 pg_sleep 
----------
 
(1 row)
```

```
INSERT INTO time_demo (id) VALUES (2),(3);
```

淑芬說：「用同一個 INSERT 寫入第二筆和第三筆。」

```
INSERT 0 2
```

阿哲說：「回覆 INSERT 0 2。」

```
SELECT a.id AS first_id, b.id AS second_id,
 a.tx_time = b.tx_time AS same_transaction_time,
 a.stmt_time < b.stmt_time AS later_statement,
 a.clock_time <= b.clock_time AS clock_not_earlier
FROM time_demo a
JOIN time_demo b ON b.id = a.id + 1
ORDER BY a.id;
```

老周說：「比較相鄰兩筆記錄的時間。」

```
 first_id | second_id | same_transaction_time | later_statement | clock_not_earlier 
----------+-----------+-----------------------+-----------------+-------------------
        1 |         2 | t                     | t               | t
        2 |         3 | t                     | f               | t
(2 rows)
```

淑芬說：「三筆的交易時間都相同。第二筆的語句時間比第一筆晚；第二筆和第三筆是同一個語句，所以 later_statement 是 f。」

```
SELECT now() = transaction_timestamp() AS now_is_transaction,
 transaction_timestamp() < statement_timestamp() AS statement_after_start,
 statement_timestamp() <= clock_timestamp() AS clock_after_statement;
```

阿哲說：「看看常用的 now 和哪一個時間相同。」

```
 now_is_transaction | statement_after_start | clock_after_statement 
--------------------+-----------------------+-----------------------
 t                  | t                     | t
(1 row)
```

老周說：「now 和 transaction_timestamp 相同。這個語句開始得比交易晚，當下時間則不會早於這個語句的開始時間。」

```
WITH waited AS MATERIALIZED (
 SELECT pg_sleep(0.1)
)
SELECT
 (SELECT statement_timestamp() FROM waited) = statement_timestamp() AS same_statement,
 clock_timestamp() - statement_timestamp() >= INTERVAL '0.1 seconds' AS clock_advanced
FROM waited;
```

淑芬說：「在同一個查詢中等待 0.1 秒，比較語句時間和當下時間。」

```
 same_statement | clock_advanced 
----------------+----------------
 t              | t
(1 row)
```

阿哲說：「同一個查詢中，statement_timestamp 保持不變。clock_timestamp 會繼續前進，這次至少比語句開始時間晚了 0.1 秒。」

```
SELECT count(*) AS rows,
 count(DISTINCT tx_time) AS transaction_times,
 count(DISTINCT stmt_time) AS statement_times
FROM time_demo;
```

老周說：「統計資料表中總共記錄了幾種不同的時間。」

```
 rows | transaction_times | statement_times 
------+-------------------+-----------------
    3 |                 1 |               2
(1 row)
```

淑芬說：「共有三筆資料，交易時間只有一種，語句時間有兩種。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.time_demo') IS NULL AS demo_removed;
```

淑芬說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，示範資料表已經不在了。」

```
\dt
```

老周說：「看看現在有哪些資料表。」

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

阿哲說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

老周說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

淑芬說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

阿哲說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

老周說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

阿哲說：「看一下進貨。」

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

淑芬說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

阿哲說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

老周說：「同一批資料要記成相同時間，可以用 transaction_timestamp；每個步驟要分開記錄，可以用 statement_timestamp。」

淑芬說：「需要記錄實際呼叫函式那一刻的時間，就用 clock_timestamp。」

阿哲說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百七十二篇終端機畫面：比較交易開始、語句開始與當下時間](/images/posts/pg-156-transaction-timestamps/terminal.png)
