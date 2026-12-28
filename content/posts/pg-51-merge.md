---
title: "用 MERGE 依來源決定新增或修改"
date: 2026-12-29T01:11:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "MERGE", "RETURNING"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 enum 限定欄位只能是列出的值，這一篇用 MERGE 依來源決定新增或修改。阿哲在交易裡從 purchase 複製出 purchase_merge 當作目標，另外建立來源 purchase_incoming，裡面有數量改成 18 的咖啡豆，和新的奶精。MERGE 對得上的咖啡豆改成 18，對不上的奶精新增，RETURNING 加上 merge_action 直接列出每一列是 UPDATE 還是 INSERT。接著換一份來源，糖包標成取消、茶包改成 35、杯套是新的。先設 SAVEPOINT，故意放兩筆茶包，MERGE 被擋下並出現 cannot affect row a second time，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。第二次 MERGE 加上 WHEN MATCHED AND 條件，取消的糖包刪除，茶包修改，杯套新增。最後 ROLLBACK，兩張新資料表都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 enum 限定欄位只能是列出的值](/posts/pg-50-enum/)

# 用 MERGE 依來源決定新增或修改

淑芬說：「供應商送來一份新的進貨清單。裡面有的品項我們帳上已經有，只是數量變了；有的是新的品項，帳上還沒有。我想一次處理完，已經有的就改數量，沒有的就新增。」

阿哲說：「可以用 MERGE。MERGE 會拿一份來源資料去對目標資料表，對得上的列可以修改，對不上的來源列可以新增，必要的時候也可以刪除。」

老周說：「第四十五篇用過 ON CONFLICT，那是寫入資料時，如果撞到唯一鍵或主鍵，就改成不寫入或改成修改。MERGE 的想法不太一樣，它是把來源和目標一列一列對起來，再依對上或沒對上，決定要做哪一種動作。」

淑芬說：「所以 MERGE 比較像是拿一整份清單來對帳。」

阿哲說：「可以這樣理解。今天在交易裡，從 purchase 複製一張 purchase_merge 當作目標，另外建立一張小的來源資料表 purchase_incoming，不動 purchase 和 vendor，最後再退回。」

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

淑芬說：「五筆，咖啡豆、攪拌棒、糖包、紙杯、茶包。」

阿哲說：「再看一次 purchase 的結構。」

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

老周說：「item、qty、supplier 三欄，supplier 有外鍵指向 vendor。」

阿哲說：「對。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「先從 purchase 複製一張目標資料表，名字叫 purchase_merge。用 CREATE TABLE 加上 AS SELECT，欄位和資料都會一起複製過來。」

```
CREATE TABLE purchase_merge AS SELECT item, qty, supplier FROM purchase;
```

```
SELECT 5
```

老周說：「顯示 SELECT 5，表示複製了五筆。」

```
SELECT item, qty, supplier FROM purchase_merge ORDER BY item;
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

淑芬說：「內容和 purchase 一樣，五筆。」

```
\d purchase_merge
```

```
            Table "public.purchase_merge"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
```

老周說：「三欄都在，不過索引和外鍵沒有一起複製過來。今天只是拿它來練習 MERGE，這樣就夠了。」

阿哲說：「接著建立來源資料表 purchase_incoming，除了 item、qty、supplier，多一欄 action，記這筆清單要做什麼。這一欄等一下第二次 MERGE 才會用到。」

```
CREATE TABLE purchase_incoming (item text, qty integer, supplier text, action text);
```

```
CREATE TABLE
```

阿哲說：「放兩筆來源。咖啡豆帳上已經有，數量從 12 改成 18；奶精是新的品項，數量 16。」

```
INSERT INTO purchase_incoming (item, qty, supplier, action) VALUES ('咖啡豆', 18, '山嵐茶行', '更新'), ('奶精', 16, '青山紙品', '更新');
```

```
INSERT 0 2
```

```
SELECT item, qty, supplier, action FROM purchase_incoming ORDER BY item;
```

```
  item  | qty | supplier | action 
--------+-----+----------+--------
 咖啡豆 |  18 | 山嵐茶行 | 更新
 奶精   |  16 | 青山紙品 | 更新
(2 rows)
```

淑芬說：「兩筆，一筆是已經有的咖啡豆，一筆是新的奶精。」

阿哲說：「現在寫 MERGE。MERGE INTO 後面寫目標 purchase_merge，取別名 t；USING 後面寫來源 purchase_incoming，取別名 s；ON 寫對照的條件，這裡是兩邊的 item 相同。」

阿哲說：「WHEN MATCHED THEN UPDATE 表示對得上的列要修改，把目標的 qty 和 supplier 改成來源的值。WHEN NOT MATCHED THEN INSERT 表示來源有、目標沒有的列要新增。最後加上 RETURNING，用 merge_action 看出每一列做了哪一種動作，再把目標的三欄列出來。」

阿哲說：「這一句比較長，我分成好幾行輸入。後面幾行前面的提示是 island_light-*>，表示這一句還沒結束，而且還在交易裡面。」

```
MERGE INTO purchase_merge AS t
USING purchase_incoming AS s
ON t.item = s.item
WHEN MATCHED THEN
    UPDATE SET qty = s.qty, supplier = s.supplier
WHEN NOT MATCHED THEN
    INSERT (item, qty, supplier) VALUES (s.item, s.qty, s.supplier)
RETURNING merge_action(), t.item, t.qty, t.supplier;
```

```
 merge_action |  item  | qty | supplier 
--------------+--------+-----+----------
 UPDATE       | 咖啡豆 |  18 | 山嵐茶行
 INSERT       | 奶精   |  16 | 青山紙品
(2 rows)

MERGE 2
```

老周說：「RETURNING 回來兩列。咖啡豆是 UPDATE，數量已經是 18；奶精是 INSERT，數量 16。最後的 MERGE 2 表示這次 MERGE 處理了兩列。」

淑芬說：「一次就把修改和新增都做完了，而且直接看到每一列做了什麼。」

阿哲說：「再查一次目標，確認結果。」

```
SELECT item, qty, supplier FROM purchase_merge ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  18 | 山嵐茶行
 奶精   |  16 | 青山紙品
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

老周說：「六筆。咖啡豆變成 18，多了奶精 16，其他四筆沒有變。」

淑芬說：「如果清單上有的品項要取消，MERGE 也能順便刪除嗎？」

阿哲說：「可以。WHEN MATCHED 後面可以加條件，條件成立時改成 DELETE。我們換一份來源來試。」

阿哲說：「先把來源清空，再放三筆。糖包標成取消；茶包數量改成 35；杯套是新的品項，供應商是港口杯行。」

```
DELETE FROM purchase_incoming;
```

```
DELETE 2
```

```
INSERT INTO purchase_incoming (item, qty, supplier, action) VALUES ('糖包', 0, '青山紙品', '取消'), ('茶包', 35, '山嵐茶行', '更新'), ('杯套', 24, '港口杯行', '更新');
```

```
INSERT 0 3
```

```
SELECT item, qty, supplier, action FROM purchase_incoming ORDER BY item;
```

```
 item | qty | supplier | action 
------+-----+----------+--------
 杯套 |  24 | 港口杯行 | 更新
 糖包 |   0 | 青山紙品 | 取消
 茶包 |  35 | 山嵐茶行 | 更新
(3 rows)
```

淑芬說：「三筆，糖包是取消，茶包和杯套是更新。」

老周說：「來源裡同一個品項最好只出現一次。如果同一個品項出現兩次，MERGE 會怎麼樣？」

阿哲說：「我們試一次。先設一個 SAVEPOINT，名字叫 before_dup，再故意多放一筆茶包，數量 40。」

```
SAVEPOINT before_dup;
```

```
SAVEPOINT
```

```
INSERT INTO purchase_incoming (item, qty, supplier, action) VALUES ('茶包', 40, '山嵐茶行', '更新');
```

```
INSERT 0 1
```

阿哲說：「現在跑一次 MERGE，對得上的就修改數量。」

```
MERGE INTO purchase_merge AS t USING purchase_incoming AS s ON t.item = s.item WHEN MATCHED THEN UPDATE SET qty = s.qty;
```

```
ERROR:  MERGE command cannot affect row a second time
HINT:  Ensure that not more than one source row matches any one target row.
```

老周說：「被擋下來了，錯誤訊息是 MERGE command cannot affect row a second time，提示是要確認不會有超過一列來源對到同一列目標。下面的 HINT 也是同樣的意思。」

淑芬說：「提示變成 island_light=!>，表示交易裡出了錯。」

阿哲說：「回到剛才的 SAVEPOINT。」

```
ROLLBACK TO SAVEPOINT before_dup;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*>，交易可以繼續。」

```
SELECT item, qty, supplier, action FROM purchase_incoming ORDER BY item;
```

```
 item | qty | supplier | action 
------+-----+----------+--------
 杯套 |  24 | 港口杯行 | 更新
 糖包 |   0 | 青山紙品 | 取消
 茶包 |  35 | 山嵐茶行 | 更新
(3 rows)
```

老周說：「多放的那筆茶包退掉了，來源又是三筆，每個品項只有一次。」

阿哲說：「現在寫第二次 MERGE。第一個 WHEN MATCHED 加上 AND s.action = '取消'，條件成立就 DELETE。第二個 WHEN MATCHED 沒有條件，處理其他對得上的列，照樣修改。WHEN NOT MATCHED 還是新增。」

```
MERGE INTO purchase_merge AS t
USING purchase_incoming AS s
ON t.item = s.item
WHEN MATCHED AND s.action = '取消' THEN
    DELETE
WHEN MATCHED THEN
    UPDATE SET qty = s.qty, supplier = s.supplier
WHEN NOT MATCHED THEN
    INSERT (item, qty, supplier) VALUES (s.item, s.qty, s.supplier)
RETURNING merge_action(), t.item, t.qty, t.supplier;
```

```
 merge_action | item | qty | supplier 
--------------+------+-----+----------
 DELETE       | 糖包 |  30 | 青山紙品
 UPDATE       | 茶包 |  35 | 山嵐茶行
 INSERT       | 杯套 |  24 | 港口杯行
(3 rows)

MERGE 3
```

淑芬說：「三列：糖包是 DELETE，茶包是 UPDATE，杯套是 INSERT。MERGE 3 表示處理了三列。」

老周說：「糖包那一列顯示的數量是 30，是刪除前原本的數量。刪除的列，RETURNING 回來的是刪掉之前的內容。」

阿哲說：「對。再查一次目標。」

```
SELECT item, qty, supplier FROM purchase_merge ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  18 | 山嵐茶行
 奶精   |  16 | 青山紙品
 攪拌棒 |  80 | 青山紙品
 杯套   |  24 | 港口杯行
 紙杯   |  40 | 青山紙品
 茶包   |  35 | 山嵐茶行
(6 rows)
```

老周說：「六筆。糖包不見了，茶包變成 35，多了杯套 24。咖啡豆 18 和奶精 16 是第一次 MERGE 的結果，攪拌棒和紙杯一直沒有被來源對到，所以沒有變。」

淑芬說：「來源沒有提到的品項，MERGE 不會去動它。」

阿哲說：「是的，除非另外寫 WHEN NOT MATCHED BY SOURCE，那是處理目標有、來源沒有的列。今天先不示範。現在退回交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，交易結束了。」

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

老周說：「只有 purchase 和 vendor，purchase_merge 和 purchase_incoming 都退回了。」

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

淑芬說：「purchase 還是五筆，咖啡豆還是 12，vendor 還是三家。」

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

老周說：「purchase 的結構也沒有變，兩個索引和外鍵都還在。」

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

阿哲說：「看看函式。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx、vendor_pkey，檢視是 purchase_with_city 和 vendor_purchase_count。沒有實體化檢視，沒有序號，沒有自己建立的函式，沒有觸發器，沒有 domain，也沒有自己建立的型別，schema 只有 public。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 MERGE 可以拿一份來源去對目標資料表，用 ON 寫對照條件，對得上的列用 WHEN MATCHED THEN UPDATE 修改，對不上的來源列用 WHEN NOT MATCHED THEN INSERT 新增。WHEN MATCHED 後面可以加 AND 條件，條件成立時改成 DELETE。加上 RETURNING 和 merge_action，可以直接看到每一列是 UPDATE、INSERT 還是 DELETE。來源裡同一個品項如果出現一次以上，而且對到同一列目標，MERGE 會擋下來。和第四十五篇的 ON CONFLICT 相比，ON CONFLICT 是寫入時撞到唯一鍵才處理，MERGE 則是把來源和目標對起來，一次決定每一列要新增、修改或刪除。」

下面是實際在終端機跑過的畫面。

![第六十七篇終端機畫面：用 MERGE 依來源決定新增或修改](/images/posts/pg-51-merge/terminal.png)
