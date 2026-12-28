---
title: "用觸發器在寫入時自動做事"
date: 2026-12-29T00:43:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "trigger", "CREATE TRIGGER"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇把常做的查詢收成一個函式，這一篇用觸發器在寫入時自動做事。阿哲先查 information_schema.triggers，看到目前沒有觸發器，再用 d purchase 看到 purchase 還沒有觸發器。在交易裡先建立 purchase_log，再用單引號包住 plpgsql 的觸發器函式，建立 AFTER INSERT 的觸發器，新增一筆奶精 5 之後，purchase_log 自動多了同一筆。接著建立 BEFORE INSERT 的觸發器，數量小於或等於 0 就擋下。先設 SAVEPOINT，再新增數量 0 的奶精，出現錯誤，提示變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 回到交易裡，purchase_log 仍只有一筆。再新增數量 3 的奶精，就寫得進去，purchase_log 變成兩筆。用 d purchase 和 information_schema.triggers 看到兩個觸發器。最後 ROLLBACK，觸發器、函式、purchase_log 和新增的資料都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[把常做的查詢收成一個函式](/posts/pg-44-function/)

# 用觸發器在寫入時自動做事

淑芬說：「上一篇把查詢收成函式，要呼叫才會執行。如果我想在有人新增進貨的時候，資料庫自己做一件事，例如另外記一筆，或是擋下不合理的數量，可以嗎。」

阿哲說：「可以，用觸發器。觸發器掛在資料表上，指定在什麼時候、遇到哪一種寫入，就自動執行一個觸發器函式。寫入的人不用另外呼叫，資料庫會自己做。」

老周說：「帳務這邊也希望新增的資料有紀錄，如果靠每個人自己記得再寫一次，很容易漏掉。」

阿哲說：「對，交給觸發器，每次寫入都會照同一套規則做。今天做兩個觸發器，一個在新增之後把那一筆記到 purchase_log，一個在新增之前檢查數量，小於或等於 0 就擋下。全部放在一個交易裡，最後用 ROLLBACK 退回。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先查 information_schema.triggers，看看目前有沒有觸發器。」

```
SELECT event_object_table, trigger_name, action_timing, event_manipulation FROM information_schema.triggers;
```

```
 event_object_table | trigger_name | action_timing | event_manipulation 
--------------------+--------------+---------------+--------------------
(0 rows)
```

淑芬說：「結果是 0 rows，目前沒有觸發器。」

阿哲說：「再用 \d purchase 看 purchase 的結構。」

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

老周說：「下面列出兩個索引和一個外鍵，沒有 Triggers 這一段，purchase 目前沒有觸發器。」

阿哲說：「對。先開始交易。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「先建立一張 purchase_log，欄位和 purchase 一樣，用來放觸發器記下來的資料。」

```
CREATE TABLE purchase_log (item text, qty integer, supplier text);
```

```
CREATE TABLE
```

阿哲說：「接著建立觸發器函式 purchase_log_ins。觸發器函式的回傳型別要寫 trigger，而且不能有參數。這裡用 LANGUAGE plpgsql，內容一樣用單引號包起來。內容裡的 NEW 代表這次寫入的那一列，把 NEW 的 item、qty、supplier 寫進 purchase_log，最後 RETURN NEW。」

```
CREATE FUNCTION purchase_log_ins() RETURNS trigger LANGUAGE plpgsql AS 'BEGIN INSERT INTO purchase_log VALUES (NEW.item, NEW.qty, NEW.supplier); RETURN NEW; END;';
```

```
CREATE FUNCTION
```

淑芬說：「函式建立好了。這樣就會自動執行嗎。」

阿哲說：「還不會，要把函式掛到 purchase 上，這一步用 CREATE TRIGGER。」

```
CREATE TRIGGER purchase_log_trg AFTER INSERT ON purchase FOR EACH ROW EXECUTE FUNCTION purchase_log_ins();
```

```
CREATE TRIGGER
```

老周說：「這一句裡的 AFTER INSERT、FOR EACH ROW 是什麼意思。」

阿哲說：「AFTER INSERT 表示在新增完成之後才執行，FOR EACH ROW 表示每新增一列就執行一次。最後的 EXECUTE FUNCTION 指定要執行哪一個觸發器函式。來新增一筆看看。」

```
INSERT INTO purchase VALUES ('奶精', 5, '青山紙品');
```

```
INSERT 0 1
```

```
SELECT item, qty, supplier FROM purchase_log;
```

```
 item | qty | supplier 
------+-----+----------
 奶精 |   5 | 青山紙品
(1 row)
```

淑芬說：「我只新增了 purchase，沒有寫 purchase_log，可是 purchase_log 裡已經有奶精 5 青山紙品。」

阿哲說：「這就是觸發器做的。新增完成之後，purchase_log_trg 自動執行 purchase_log_ins，把那一列記了下來。」

老周說：「另一個擋下不合理數量的觸發器呢。」

阿哲說：「現在來建立。這次函式裡用 IF 判斷，NEW.qty 小於或等於 0 的時候，用 RAISE EXCEPTION 丟出錯誤。錯誤訊息本身要用單引號包住，因為整個內容已經放在單引號裡，所以裡面的單引號要寫兩次。」

```
CREATE FUNCTION purchase_qty_check() RETURNS trigger LANGUAGE plpgsql AS 'BEGIN IF NEW.qty <= 0 THEN RAISE EXCEPTION ''qty must be greater than 0, got %'', NEW.qty; END IF; RETURN NEW; END;';
```

```
CREATE FUNCTION
```

```
CREATE TRIGGER purchase_qty_check_trg BEFORE INSERT ON purchase FOR EACH ROW EXECUTE FUNCTION purchase_qty_check();
```

```
CREATE TRIGGER
```

淑芬說：「這次寫的是 BEFORE INSERT。」

阿哲說：「對，要擋下這一列，就要在寫入之前檢查。如果數量沒有問題，函式回傳 NEW，寫入就繼續。先設一個 SAVEPOINT，等一下如果出錯，可以回到這裡，不用把整個交易退掉。」

```
SAVEPOINT before_bad_insert;
```

```
SAVEPOINT
```

```
INSERT INTO purchase VALUES ('奶精', 0, '青山紙品');
```

```
ERROR:  qty must be greater than 0, got 0
CONTEXT:  PL/pgSQL function purchase_qty_check() line 1 at RAISE
```

老周說：「出現錯誤，寫著 qty must be greater than 0, got 0，下面一行說是 PL/pgSQL 函式 purchase_qty_check 丟出的。」

阿哲說：「對，數量是 0，觸發器就擋下了。出錯之後，提示從 island_light=*> 變成 island_light=!>，表示交易已經因為錯誤停住，要先回到 SAVEPOINT 才能繼續。」

```
ROLLBACK TO SAVEPOINT before_bad_insert;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*> 了。被擋下的那一筆，有沒有被記到 purchase_log。」

```
SELECT item, qty, supplier FROM purchase_log;
```

```
 item | qty | supplier 
------+-----+----------
 奶精 |   5 | 青山紙品
(1 row)
```

阿哲說：「purchase_log 還是只有奶精 5。數量 0 的那一筆在寫入之前就被擋下，沒有寫進 purchase，後面的記錄觸發器也就沒有執行。」

老周說：「那數量大於 0 的，還寫得進去嗎。」

```
INSERT INTO purchase VALUES ('奶精', 3, '青山紙品');
```

```
INSERT 0 1
```

```
SELECT item, qty, supplier FROM purchase_log;
```

```
 item | qty | supplier 
------+-----+----------
 奶精 |   5 | 青山紙品
 奶精 |   3 | 青山紙品
(2 rows)
```

淑芬說：「數量 3 寫進去了，purchase_log 也多了奶精 3，變成兩筆。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 奶精   |   5 | 青山紙品
 奶精   |   3 | 青山紙品
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(7 rows)
```

老周說：「purchase 現在有七筆，多了奶精 5 和奶精 3，沒有數量 0 的那一筆。」

阿哲說：「再用 \d purchase 看看觸發器。」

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
Triggers:
    purchase_log_trg AFTER INSERT ON purchase FOR EACH ROW EXECUTE FUNCTION purchase_log_ins()
    purchase_qty_check_trg BEFORE INSERT ON purchase FOR EACH ROW EXECUTE FUNCTION purchase_qty_check()
```

淑芬說：「下面多了 Triggers 這一段，列出兩個觸發器，一個是 AFTER INSERT，一個是 BEFORE INSERT。」

阿哲說：「也再查一次 information_schema.triggers。」

```
SELECT event_object_table, trigger_name, action_timing, event_manipulation, action_statement FROM information_schema.triggers ORDER BY trigger_name;
```

```
 event_object_table |      trigger_name      | action_timing | event_manipulation |           action_statement            
--------------------+------------------------+---------------+--------------------+---------------------------------------
 purchase           | purchase_log_trg       | AFTER         | INSERT             | EXECUTE FUNCTION purchase_log_ins()
 purchase           | purchase_qty_check_trg | BEFORE        | INSERT             | EXECUTE FUNCTION purchase_qty_check()
(2 rows)
```

老周說：「這裡也列出兩個，都在 purchase 上，事件都是 INSERT，最後一欄寫著各自要執行的函式。」

淑芬說：「好，今天的修改都在交易裡，現在用 ROLLBACK 退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

```
SELECT event_object_table, trigger_name, action_timing, event_manipulation FROM information_schema.triggers;
```

```
 event_object_table | trigger_name | action_timing | event_manipulation 
--------------------+--------------+---------------+--------------------
(0 rows)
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

阿哲說：「觸發器又是 0 rows，函式清單也是 0 rows，兩個觸發器和兩個觸發器函式都退回了。」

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

老周說：「進貨還是五筆，咖啡豆是 12，供應商還是三家。索引和檢視都和原來一樣，沒有實體化檢視，也沒有序號。schema 只有 public，資料表只有 purchase 和 vendor，purchase_log 也退回了。」

淑芬說：「以後要在寫入的時候自動記錄或檢查，就可以交給觸發器，不用靠每個人自己記得。」

阿哲說：「好。今天看到觸發器分成函式和掛上去的觸發器兩部分，AFTER 在寫入之後做事，BEFORE 可以在寫入之前擋下，出錯之後也可以用 SAVEPOINT 回到交易裡繼續。」

下面是實際在終端機跑過的畫面。

![第六十一篇終端機畫面：用觸發器在寫入時自動做事](/images/posts/pg-45-trigger/terminal.png)
