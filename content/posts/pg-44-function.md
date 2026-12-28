---
title: "把常做的查詢收成一個函式"
date: 2026-12-29T00:40:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "function", "CREATE FUNCTION"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 schema 把資料表分開放，這一篇把常做的查詢收成一個函式。阿哲先用 df 看到目前沒有自己建立的函式，再在交易裡用 CREATE FUNCTION 建立 supplier_total_qty，傳入供應商名稱，回傳這家供應商在 purchase 裡的數量合計。函式內容用單引號包起來，語言是 SQL。呼叫時分別得到山嵐茶行 40、青山紙品 150，沒有進貨的港口杯行則是空白的 NULL。接著用 df 和 df+ 看到這個函式，再用 CREATE OR REPLACE 改成用 coalesce 把 NULL 換成 0，港口杯行就變成 0。最後 ROLLBACK，函式消失，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 schema 把資料表分開放](/posts/pg-43-schema/)

# 把常做的查詢收成一個函式

淑芬說：「我常常要查某一家供應商的進貨數量合計。每次都要重新寫一次加總的查詢，條件也要換成那一家的名字。可以把它存起來，下次直接用嗎。」

阿哲說：「可以，把它收成一個函式。函式就是一段有名字的查詢，呼叫的時候把供應商名稱傳進去，它就回傳這家的合計。每次都用同一個函式，寫法就不會一次一個樣子，這也是把常用的查詢整理成一個可靠的小單位。」

老周說：「帳務這邊也會查各家的合計，如果能用名字呼叫，就不用每次重寫。」

阿哲說：「好。今天建立函式，放在一個交易裡，最後用 ROLLBACK 退回，資料庫會回到原來的樣子。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先用 \df 看看目前有沒有自己建立的函式。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

淑芬說：「清單是空的，寫著 0 rows，目前沒有自己建立的函式。」

阿哲說：「對。先開始交易，再建立函式。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「建立函式用 CREATE FUNCTION。函式名稱是 supplier_total_qty，括號裡的 supplier_name text 表示它接收一個文字，也就是供應商名稱。RETURNS bigint 表示它回傳一個整數。LANGUAGE sql 表示函式內容是用 SQL 寫的。內容放在 AS 後面，用單引號包起來，裡面是從 purchase 把這家供應商的 qty 加總。」

```
CREATE FUNCTION supplier_total_qty(supplier_name text) RETURNS bigint LANGUAGE sql AS 'SELECT sum(qty) FROM purchase WHERE supplier = supplier_name';
```

```
CREATE FUNCTION
```

老周說：「回應是 CREATE FUNCTION，建立好了。內容裡的 supplier_name，就是呼叫時傳進來的名稱嗎。」

阿哲說：「對，查詢條件寫 supplier = supplier_name，就是拿 purchase 裡的供應商，和傳進來的名稱比較。來呼叫看看，呼叫的寫法和一般函式一樣，在名稱後面的括號裡放要傳入的值。」

```
SELECT supplier_total_qty('山嵐茶行');
```

```
 supplier_total_qty 
--------------------
                 40
(1 row)
```

淑芬說：「山嵐茶行是 40，咖啡豆 12 加上茶包 28。」

```
SELECT supplier_total_qty('青山紙品');
```

```
 supplier_total_qty 
--------------------
                150
(1 row)
```

老周說：「青山紙品是 150，攪拌棒 80、糖包 30、紙杯 40。」

淑芬說：「港口杯行還沒有進貨，呼叫它會得到什麼。」

```
SELECT supplier_total_qty('港口杯行');
```

```
 supplier_total_qty 
--------------------
                   
(1 row)
```

淑芬說：「有一筆結果，可是格子是空白的。」

阿哲說：「這個空白是 NULL，表示沒有值。港口杯行在 purchase 裡沒有任何一筆，sum 加總不到東西，所以回傳 NULL，不是 0。」

老周說：「可以把三家一起列出來看嗎。」

阿哲說：「可以，從 vendor 取出每一家的名稱，再把名稱傳給函式。」

```
SELECT name, supplier_total_qty(name) AS total_qty FROM vendor ORDER BY name;
```

```
   name   | total_qty 
----------+-----------
 山嵐茶行 |        40
 港口杯行 |          
 青山紙品 |       150
(3 rows)
```

淑芬說：「三家都列出來了，港口杯行那一格也是空白。」

阿哲說：「再用 \df 看看函式清單。」

```
\df
```

```
                              List of functions
 Schema |        Name        | Result data type | Argument data types | Type 
--------+--------------------+------------------+---------------------+------
 public | supplier_total_qty | bigint           | supplier_name text  | func
(1 row)
```

老周說：「現在列出 supplier_total_qty，在 public 裡，回傳型別是 bigint，參數是 supplier_name text。」

阿哲說：「在 \df 後面加一個加號，可以看到更多資訊。」

```
\df+
```

```
                                                                                        List of functions
 Schema |        Name        | Result data type | Argument data types | Type | Volatility | Parallel | Owner | Security | Leakproof? | Access privileges | Language | Internal name | Description 
--------+--------------------+------------------+---------------------+------+------------+----------+-------+----------+------------+-------------------+----------+---------------+-------------
 public | supplier_total_qty | bigint           | supplier_name text  | func | volatile   | unsafe   | box   | invoker  | no         |                   | sql      |               | 
(1 row)
```

淑芬說：「多了好幾欄，其中 Language 那一欄寫的是 sql，和建立時寫的 LANGUAGE sql 一樣。」

老周說：「港口杯行回傳空白，帳務這邊比較希望看到 0。可以改嗎。」

阿哲說：「可以，用 CREATE OR REPLACE FUNCTION，名稱和參數都一樣，把內容改成用 coalesce。coalesce 會回傳第一個不是 NULL 的值，所以 sum 是 NULL 的時候，就改成 0。」

```
CREATE OR REPLACE FUNCTION supplier_total_qty(supplier_name text) RETURNS bigint LANGUAGE sql AS 'SELECT coalesce(sum(qty), 0) FROM purchase WHERE supplier = supplier_name';
```

```
CREATE FUNCTION
```

淑芬說：「寫的是 CREATE OR REPLACE，回應卻是 CREATE FUNCTION。」

阿哲說：「對，取代成功時，PostgreSQL 回應的也是 CREATE FUNCTION。再把三家一起查一次。」

```
SELECT name, supplier_total_qty(name) AS total_qty FROM vendor ORDER BY name;
```

```
   name   | total_qty 
----------+-----------
 山嵐茶行 |        40
 港口杯行 |         0
 青山紙品 |       150
(3 rows)
```

老周說：「港口杯行變成 0 了，山嵐茶行還是 40，青山紙品還是 150。」

淑芬說：「好，今天的修改都在交易裡，現在用 ROLLBACK 退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

老周說：「函式清單又是 0 rows，supplier_total_qty 已經退回了。」

阿哲說：「最後確認一下資料。」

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

```
\dm
```

```
Did not find any materialized views.
```

```
\ds
```

```
Did not find any sequences.
```

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
(1 row)
```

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

老周說：「進貨還是五筆，咖啡豆是 12，供應商還是三家。索引和檢視都和原來一樣，沒有實體化檢視，也沒有序號。schema 只有 public，資料表只有 purchase 和 vendor。」

淑芬說：「以後要查某一家的合計，就呼叫這個函式，把供應商名稱傳進去，不用每次重寫加總的查詢。」

阿哲說：「好。今天先學會把常做的查詢收成一個函式，也看到沒有符合資料時，sum 會回傳 NULL，可以用 coalesce 換成 0。」

下面是實際在終端機跑過的畫面。

![第六十篇終端機畫面：把常做的查詢收成一個函式](/images/posts/pg-44-function/terminal.png)
