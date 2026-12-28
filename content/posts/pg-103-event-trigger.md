---
title: "用事件觸發器在 DDL 發生時做事"
date: 2026-12-29T05:43:36+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "事件觸發器", "DDL"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 DEFERRABLE 把限制檢查延到提交時，這一篇用事件觸發器在 DDL 發生時做事。建立事件觸發器需要超級使用者，所以用 sudo -u postgres 連進 island_light。先建立紀錄表 ddl_log_demo，再建立回傳 event_trigger 的 plpgsql 函式 log_ddl_demo，把每次 DDL 的指令種類、物件種類和物件名稱寫進紀錄表。接著建立事件觸發器 ddl_log_demo_trigger，掛在 ddl_command_end，用反斜線 dy 看到它是 enabled。建立 cup_demo 後，紀錄表多了一筆 CREATE TABLE。替 cup_demo 加上 note 欄位後，又多了一筆 ALTER TABLE。用 ALTER EVENT TRIGGER 停用之後，再建立 lid_demo，紀錄表仍然只有兩筆。最後刪掉事件觸發器、函式和示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 DEFERRABLE 把限制檢查延到提交時](/posts/pg-102-deferrable/)

# 用事件觸發器在 DDL 發生時做事

淑芬說：「資料庫裡的資料表如果被新增或修改，我想知道發生過哪些變動。有沒有辦法在這種時候自動記一筆。」

阿哲說：「有。先前[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)那一篇，觸發器是在資料寫入時執行。事件觸發器不一樣，它是在 DDL 發生時做事，例如 CREATE TABLE、ALTER TABLE 這類改變結構的指令。」

老周說：「DDL 就是定義資料結構的指令，像是建立資料表、修改資料表。」

阿哲說：「對。今天建立一個事件觸發器，在 DDL 指令結束的時候，把指令種類和物件名稱寫進一張示範紀錄表。」

淑芬說：「這會改到 purchase 或 vendor 嗎。」

阿哲說：「不會。示範用的紀錄表、函式和事件觸發器最後都會刪掉。建立事件觸發器需要超級使用者，所以這次用 sudo -u postgres 連進 island_light。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
sudo -u postgres psql -d island_light
```

阿哲說：「用超級使用者的身分連進 island_light。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
CREATE TABLE ddl_log_demo (log_id integer GENERATED ALWAYS AS IDENTITY,
command_tag text, object_type text, object_identity text);
```

淑芬說：「提示最後是井字號，表示現在是超級使用者。」

阿哲說：「先建立紀錄表 ddl_log_demo。log_id 用 GENERATED ALWAYS AS IDENTITY 自動編號，另外三欄分別記指令種類、物件種類和物件名稱。」

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

```
CREATE FUNCTION log_ddl_demo() RETURNS event_trigger
LANGUAGE plpgsql
AS 'BEGIN
  INSERT INTO ddl_log_demo (command_tag, object_type, object_identity)
  SELECT command_tag, object_type, object_identity FROM pg_event_trigger_ddl_commands();
END';
```

淑芬說：「接著建立事件觸發器要呼叫的函式。」

阿哲說：「函式叫 log_ddl_demo，回傳型別是 event_trigger，語言用 plpgsql。函式內容用單引號包起來，從 pg_event_trigger_ddl_commands() 讀出這次 DDL 的 command_tag、object_type 和 object_identity，寫進 ddl_log_demo。」

```
CREATE FUNCTION
```

老周說：「回覆 CREATE FUNCTION。」

```
CREATE EVENT TRIGGER ddl_log_demo_trigger ON ddl_command_end EXECUTE FUNCTION log_ddl_demo();
```

淑芬說：「函式建好了，它會自己執行嗎。」

阿哲說：「還不會，要用 CREATE EVENT TRIGGER 把它掛到事件上。ddl_log_demo_trigger 掛在 ddl_command_end，也就是 DDL 指令做完的時候，執行 log_ddl_demo。」

```
CREATE EVENT TRIGGER
```

老周說：「回覆 CREATE EVENT TRIGGER。」

```
\dy
```

淑芬說：「用反斜線 dy 列出事件觸發器。」

```
                              List of event triggers
         Name         |      Event      |  Owner   | Enabled |   Function   | Tags 
----------------------+-----------------+----------+---------+--------------+------
 ddl_log_demo_trigger | ddl_command_end | postgres | enabled | log_ddl_demo | 
(1 row)
```

阿哲說：「列出 ddl_log_demo_trigger，事件是 ddl_command_end，擁有者是 postgres，Enabled 是 enabled，函式是 log_ddl_demo。」

```
CREATE TABLE cup_demo (cup_id integer, cup_name text);
```

老周說：「建立一張示範資料表 cup_demo。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。」

```
SELECT log_id, command_tag, object_type, object_identity FROM ddl_log_demo ORDER BY log_id;
```

阿哲說：「看看紀錄表有沒有寫進去。」

```
 log_id | command_tag  | object_type | object_identity 
--------+--------------+-------------+-----------------
      1 | CREATE TABLE | table       | public.cup_demo
(1 row)
```

老周說：「有一筆，log_id 是 1，command_tag 是 CREATE TABLE，object_type 是 table，object_identity 是 public.cup_demo。」

```
ALTER TABLE cup_demo ADD COLUMN note text;
```

淑芬說：「再替 cup_demo 加上一個 note 欄位。」

```
ALTER TABLE
```

阿哲說：「回覆 ALTER TABLE。」

```
SELECT log_id, command_tag, object_type, object_identity FROM ddl_log_demo ORDER BY log_id;
```

老周說：「再看一次紀錄。」

```
 log_id | command_tag  | object_type | object_identity 
--------+--------------+-------------+-----------------
      1 | CREATE TABLE | table       | public.cup_demo
      2 | ALTER TABLE  | table       | public.cup_demo
(2 rows)
```

淑芬說：「多了第二筆，command_tag 是 ALTER TABLE，物件仍然是 public.cup_demo。」

```
ALTER EVENT TRIGGER ddl_log_demo_trigger DISABLE;
```

阿哲說：「如果暫時不想記錄，可以把事件觸發器停用，不必刪掉。這裡用 ALTER EVENT TRIGGER ddl_log_demo_trigger DISABLE。」

```
ALTER EVENT TRIGGER
```

老周說：「回覆 ALTER EVENT TRIGGER。」

```
\dy
```

淑芬說：「再列一次事件觸發器。」

```
                               List of event triggers
         Name         |      Event      |  Owner   | Enabled  |   Function   | Tags 
----------------------+-----------------+----------+----------+--------------+------
 ddl_log_demo_trigger | ddl_command_end | postgres | disabled | log_ddl_demo | 
(1 row)
```

阿哲說：「ddl_log_demo_trigger 還在，Enabled 這一欄變成 disabled。」

```
CREATE TABLE lid_demo (lid_id integer);
```

老周說：「停用之後，再建立一張 lid_demo。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE，lid_demo 建立成功了。」

```
SELECT log_id, command_tag, object_type, object_identity FROM ddl_log_demo ORDER BY log_id;
```

阿哲說：「看看這次有沒有被記下來。」

```
 log_id | command_tag  | object_type | object_identity 
--------+--------------+-------------+-----------------
      1 | CREATE TABLE | table       | public.cup_demo
      2 | ALTER TABLE  | table       | public.cup_demo
(2 rows)
```

老周說：「還是只有兩筆，沒有 lid_demo。事件觸發器停用之後，後來的 DDL 不會寫進紀錄表。」

```
DROP EVENT TRIGGER ddl_log_demo_trigger;
```

淑芬說：「示範結束了，先刪掉事件觸發器。」

```
DROP EVENT TRIGGER
```

阿哲說：「回覆 DROP EVENT TRIGGER。」

```
DROP FUNCTION log_ddl_demo();
```

老周說：「再刪掉函式 log_ddl_demo。」

```
DROP FUNCTION
```

淑芬說：「回覆 DROP FUNCTION。」

```
DROP TABLE cup_demo, lid_demo, ddl_log_demo;
```

阿哲說：「把 cup_demo、lid_demo 和 ddl_log_demo 一起刪掉。」

```
DROP TABLE
```

老周說：「回覆 DROP TABLE。」

```
\dt
```

淑芬說：「看看剩下的資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只剩 purchase 和 vendor。」

```
\dy
```

老周說：「事件觸發器呢。」

```
              List of event triggers
 Name | Event | Owner | Enabled | Function | Tags 
------+-------+-------+---------+----------+------
(0 rows)
```

淑芬說：「清單是空的，沒有留下事件觸發器。」

```
\df
```

阿哲說：「函式呢。」

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

老周說：「函式清單也是空的。」

```
\di
```

淑芬說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

阿哲說：「是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「檢視呢。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

阿哲說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

老周說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

淑芬說：「看一下進貨。」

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

阿哲說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

老周說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「事件觸發器看的是整個資料庫裡的 DDL，不是某一張表的資料變動。這次掛在 ddl_command_end，所以是在指令成功做完之後才記錄。」

老周說：「今天用超級使用者建立了紀錄表、log_ddl_demo 函式和 ddl_log_demo_trigger。建立 cup_demo 和替它加上 note 欄位，都被記了下來。停用事件觸發器之後，建立 lid_demo 沒有被記錄。最後事件觸發器、函式和示範資料表都刪掉了。」

淑芬說：「以後想知道資料庫結構什麼時候被改過，我就知道可以讓事件觸發器幫忙記下來。」

下面是實際在終端機跑過的畫面。

![第一百一十九篇終端機畫面：用事件觸發器在 DDL 發生時做事](/images/posts/pg-103-event-trigger/terminal.png)
