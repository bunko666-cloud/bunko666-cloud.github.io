---
title: "用預存程序把一段操作收起來"
date: 2026-12-29T01:27:26+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "procedure", "CREATE PROCEDURE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 INCLUDE 把查詢要用的欄位放進索引，這一篇用預存程序把一段操作收起來。阿哲在交易裡先把 purchase 複製成 purchase_copy，再用 CREATE PROCEDURE 建立 add_copy_qty，傳入品項和要加上的數量，把這個品項在 purchase_copy 裡的 qty 加上去。程序內容用 plpgsql 寫，放在單引號裡。用 CALL 呼叫兩次，糖包從 30 變成 35，咖啡豆從 12 變成 15。用 df 看到 add_copy_qty 的 Type 是 proc，df+ 的 Language 是 plpgsql。接著建立會新增一筆的 add_copy_row，呼叫後 purchase_copy 多了奶精 6。為了對照，建立函式 copy_qty，用 SELECT 得到 35。把程序放進 SELECT、用 CALL 呼叫函式、呼叫時少給一個參數，都會出現錯誤，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，程序、函式和 purchase_copy 都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 INCLUDE 把查詢要用的欄位放進索引](/posts/pg-54-covering-index/)

# 用預存程序把一段操作收起來

淑芬說：「第六十篇把常做的查詢收成一個函式，之後在 SELECT 裡寫函式名稱就能用。如果是一段操作，例如把某個品項的數量加上去，也能這樣收起來嗎。」

老周說：「UPDATE 本身就是一句操作。每次要改的品項和數量不同，句子卻差不多，每次重寫一次，容易寫錯。」

阿哲說：「可以。PostgreSQL 除了函式，還有預存程序，用 CREATE PROCEDURE 建立。程序把一段操作收起來，之後用 CALL 呼叫它，把這次的品項和數量傳進去就好。函式是放在 SELECT 裡用，會回傳一個值；程序是用 CALL 來執行，重點是把事情做完。」

淑芬說：「那今天改到的資料會留著嗎。」

阿哲說：「不會。我們在交易裡先把 purchase 複製成 purchase_copy，程序只改這張複本。看完之後 ROLLBACK，複本和程序都會退回，purchase 和 vendor 都不會被改到。」
阿哲說：「先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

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

阿哲說：「先看一次 purchase，確認現在的資料。」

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

淑芬說：「五筆。咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

老周說：「也看一次 vendor。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「看看目前有哪些資料表。」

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

阿哲說：「再用 \df 看看目前有沒有自己建立的函式或程序。\df 會把函式和程序一起列出來。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

老周說：「0 rows，目前沒有。」

阿哲說：「好。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「先建立複本。CREATE TABLE purchase_copy AS SELECT * FROM purchase，會建立一張新表 purchase_copy，並把 purchase 查出來的資料放進去。」

```
CREATE TABLE purchase_copy AS SELECT * FROM purchase;
```

```
SELECT 5
```

老周說：「回應是 SELECT 5，表示放進去五筆。」

阿哲說：「看一下 purchase_copy。」

```
SELECT item, qty, supplier FROM purchase_copy ORDER BY item;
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

淑芬說：「和 purchase 一樣，五筆都在。」

阿哲說：「建立第一個程序。CREATE PROCEDURE 後面寫程序名稱 add_copy_qty，括號裡寫兩個參數：p_item text 是品項，p_add integer 是要加上的數量。LANGUAGE plpgsql 表示內容用 plpgsql 寫。內容放在 AS 後面，用單引號包起來。BEGIN 和 END 之間是要做的事，這裡是 UPDATE purchase_copy，把 item 等於 p_item 的那一筆，qty 改成 qty 加上 p_add。」

```
CREATE PROCEDURE add_copy_qty(p_item text, p_add integer) LANGUAGE plpgsql AS 'BEGIN UPDATE purchase_copy SET qty = qty + p_add WHERE item = p_item; END;';
```

```
CREATE PROCEDURE
```

老周說：「回應是 CREATE PROCEDURE，建立好了。」

阿哲說：「用 CALL 呼叫它。CALL 後面寫程序名稱，括號裡依序放入品項和要加上的數量。先把糖包加上 5。」

```
CALL add_copy_qty('糖包', 5);
```

```
CALL
```

淑芬說：「回應只有 CALL，沒有列出資料。」

阿哲說：「對，程序是把操作做完，不會像 SELECT 那樣回傳結果。要看結果，就自己查一次 purchase_copy。」

```
SELECT item, qty, supplier FROM purchase_copy ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  35 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(5 rows)
```

老周說：「糖包從 30 變成 35，其他四筆沒有變。」

阿哲說：「同一個程序可以再呼叫，換成品項和數量就好。這次把咖啡豆加上 3。」

```
CALL add_copy_qty('咖啡豆', 3);
```

```
CALL
```

```
SELECT item, qty, supplier FROM purchase_copy ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  15 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  35 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(5 rows)
```

淑芬說：「咖啡豆從 12 變成 15，糖包還是 35。」

阿哲說：「用 \df 看看這個程序。」

```
\df
```

```
                                 List of functions
 Schema |     Name     | Result data type |       Argument data types        | Type 
--------+--------------+------------------+----------------------------------+------
 public | add_copy_qty |                  | IN p_item text, IN p_add integer | proc
(1 row)
```

老周說：「列出 add_copy_qty。Result data type 是空的，Argument data types 寫著 IN p_item text, IN p_add integer，Type 那一欄寫的是 proc。」

阿哲說：「proc 就是 procedure，程序。參數前面的 IN 表示這是傳進去的參數。再用 \df+ 看多一點資訊。」

```
\df+
```

```
                                                                                            List of functions
 Schema |     Name     | Result data type |       Argument data types        | Type | Volatility | Parallel | Owner | Security | Leakproof? | Access privileges | Language | Internal name | Description 
--------+--------------+------------------+----------------------------------+------+------------+----------+-------+----------+------------+-------------------+----------+---------------+-------------
 public | add_copy_qty |                  | IN p_item text, IN p_add integer | proc | volatile   | unsafe   | box   | invoker  | no         |                   | plpgsql  |               | 
(1 row)
```

淑芬說：「多了好幾欄，其中 Language 那一欄寫的是 plpgsql，和建立時寫的 LANGUAGE plpgsql 一樣。」

阿哲說：「程序裡也可以放別的操作。再建立一個 add_copy_row，這次收起來的是 INSERT，把傳進來的品項、數量和供應商新增到 purchase_copy。」

```
CREATE PROCEDURE add_copy_row(p_item text, p_qty integer, p_supplier text) LANGUAGE plpgsql AS 'BEGIN INSERT INTO purchase_copy (item, qty, supplier) VALUES (p_item, p_qty, p_supplier); END;';
```

```
CREATE PROCEDURE
```

老周說：「也是 CREATE PROCEDURE。」

阿哲說：「呼叫它，新增一筆奶精 6，供應商是青山紙品。」

```
CALL add_copy_row('奶精', 6, '青山紙品');
```

```
CALL
```

```
SELECT item, qty, supplier FROM purchase_copy ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  15 | 山嵐茶行
 奶精   |   6 | 青山紙品
 攪拌棒 |  80 | 青山紙品
 糖包   |  35 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

淑芬說：「purchase_copy 變成六筆，多了奶精 6 青山紙品。」

阿哲說：「接著對照函式。建立一個函式 copy_qty，傳入品項，回傳這個品項在 purchase_copy 裡的 qty。函式的寫法和第六十篇一樣，這裡只拿來比較呼叫的方式。」

```
CREATE FUNCTION copy_qty(p_item text) RETURNS integer LANGUAGE sql AS 'SELECT qty FROM purchase_copy WHERE item = p_item';
```

```
CREATE FUNCTION
```

老周說：「回應是 CREATE FUNCTION。」

阿哲說：「函式放在 SELECT 裡用。」

```
SELECT copy_qty('糖包');
```

```
 copy_qty 
----------
       35
(1 row)
```

淑芬說：「得到 35，就是糖包現在的數量。」

阿哲說：「再用 \df 把現在的程序和函式一起看。」

```
\df
```

```
                                           List of functions
 Schema |     Name     | Result data type |                 Argument data types                  | Type 
--------+--------------+------------------+------------------------------------------------------+------
 public | add_copy_qty |                  | IN p_item text, IN p_add integer                     | proc
 public | add_copy_row |                  | IN p_item text, IN p_qty integer, IN p_supplier text | proc
 public | copy_qty     | integer          | p_item text                                          | func
(3 rows)
```

老周說：「三個。add_copy_qty 和 add_copy_row 的 Type 是 proc，Result data type 是空的；copy_qty 的 Type 是 func，Result data type 是 integer。」

淑芬說：「如果把程序放進 SELECT，會怎樣。」

阿哲說：「先設一個儲存點 before_select_proc，出錯之後可以回到這裡。」

```
SAVEPOINT before_select_proc;
```

```
SAVEPOINT
```

```
SELECT add_copy_qty('糖包', 5);
```

```
ERROR:  add_copy_qty(unknown, integer) is a procedure
LINE 1: SELECT add_copy_qty('糖包', 5);
               ^
HINT:  To call a procedure, use CALL.
```

老周說：「出現錯誤，說 add_copy_qty 是一個 procedure，提示也說要呼叫程序請用 CALL。提示從 island_light=*> 變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_select_proc;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*>。」

阿哲說：「反過來，用 CALL 呼叫函式 copy_qty 看看。先設儲存點 before_call_func。」

```
SAVEPOINT before_call_func;
```

```
SAVEPOINT
```

```
CALL copy_qty('糖包');
```

```
ERROR:  copy_qty(unknown) is not a procedure
LINE 1: CALL copy_qty('糖包');
             ^
HINT:  To call a function, use SELECT.
```

老周說：「這次說 copy_qty 不是 procedure，提示說要呼叫函式請用 SELECT。提示又變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_call_func;
```

```
ROLLBACK
```

淑芬說：「又回到 island_light=*>。所以程序用 CALL，函式用 SELECT，兩邊不能對調。」

阿哲說：「再試一次參數給錯的情況。add_copy_qty 需要兩個參數，這次只給品項糖包。先設儲存點 before_missing。」

```
SAVEPOINT before_missing;
```

```
SAVEPOINT
```

```
CALL add_copy_qty('糖包');
```

```
ERROR:  procedure add_copy_qty(unknown) does not exist
LINE 1: CALL add_copy_qty('糖包');
             ^
DETAIL:  No procedure of that name accepts the given number of arguments.
```

老周說：「錯誤說 procedure add_copy_qty 不存在，下面一行說明沒有這個名稱的程序接受這麼多個參數。提示變成 island_light=!>。」

阿哲說：「回到儲存點。」

```
ROLLBACK TO SAVEPOINT before_missing;
```

```
ROLLBACK
```

淑芬說：「回到 island_light=*>。」

阿哲說：「看完了，退回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，已經不在交易裡了。」

阿哲說：「看看程序和函式還在不在。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

老周說：「0 rows，兩個程序和一個函式都退回了。」

阿哲說：「看看資料表。」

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

淑芬說：「只有 purchase 和 vendor，purchase_copy 也退回了。」

阿哲說：「再看一次 purchase。」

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

老周說：「還是五筆，糖包 30、咖啡豆 12，都是原來的數量。」

阿哲說：「再看一次 vendor。」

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

淑芬說：「還是三家。」

阿哲說：「看看 purchase 的結構。」

```
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「欄位和索引都和開始時一樣。」

阿哲說：「看看索引。」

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

阿哲說：「看看檢視。」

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

阿哲說：「看看實體化檢視。」

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「看看序號。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「看看觸發器。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

老周說：「看看 domain。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

老周說：「看看自己建立的型別。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「最後看看 schema。」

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

老周說：「沒有實體化檢視，沒有序號，沒有觸發器，沒有 domain，也沒有自己建立的型別，schema 只有 public。前面 \df 也看到沒有程序和函式。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 CREATE PROCEDURE 可以把一段操作收起來，內容用 plpgsql 寫，放在單引號裡。呼叫程序用 CALL，回應只有 CALL，結果要另外查。程序改的是 purchase_copy，所以糖包和咖啡豆的數量只在複本上變了。\df 會把程序和函式一起列出來，程序的 Type 是 proc，函式的 Type 是 func。把程序放進 SELECT、用 CALL 呼叫函式，或是呼叫時少給參數，都會出現錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十一篇終端機畫面：用預存程序把一段操作收起來](/images/posts/pg-55-procedure/terminal.png)
