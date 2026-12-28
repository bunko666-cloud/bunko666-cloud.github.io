---
title: "用規則改寫對資料表的操作"
date: 2026-12-29T05:29:46+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "CREATE RULE", "規則"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 lock_timeout 限制等待鎖的時間，這一篇用 CREATE RULE 改寫對資料表的操作。先建立示範資料表 rule_item_demo 和記錄新增的 rule_log_demo。建立 ON INSERT 的規則，寫 DO ALSO，新增一筆咖啡豆和兩筆紙杯、糖包之後，rule_log_demo 也多了三筆。用反斜線 d 看資料表時，這條規則列在 Rules 下面，寫成 DO，沒有 ALSO。再建立 ON DELETE 的規則，寫 DO INSTEAD，把刪除改成把 removed 設成 true。刪除 id 2 時回覆 DELETE 0，紙杯那一列還在，removed 變成 t。DROP RULE 拿掉這條規則之後，同一句 DELETE 回覆 DELETE 1，紙杯那一列才真的被刪掉。最後拿掉另一條規則，刪除兩張示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 lock_timeout 限制等待鎖的時間](/posts/pg-99-lock-timeout/)

# 用規則改寫對資料表的操作

淑芬說：「我有時候會不小心刪掉一筆資料，事後才發現還要用。能不能讓刪除不要真的刪掉，只做個記號。」

阿哲說：「可以。PostgreSQL 有規則，用 CREATE RULE 建在資料表上。有人對這張表做 INSERT、UPDATE 或 DELETE 時，規則可以把這個操作改寫成別的指令，或者在原本的操作之外再多做一件事。」

老周說：「聽起來和之前講過的觸發器有點像。」

阿哲說：「[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)那一篇，是在寫入發生時執行一個函式。規則不一樣，它是在指令真正執行之前，先把指令改寫掉。今天只看規則。」

淑芬說：「那今天怎麼試。」

阿哲說：「準備兩張示範資料表。rule_item_demo 放品項，rule_log_demo 記錄新增過哪些品項。先做一條新增時順便記錄的規則，再做一條把刪除改成做記號的規則。purchase 和 vendor 只在最後讀一次，不會改。」

```
pwd
```

老周說：「先確認目前在哪個目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「照平常的方式連進 island_light。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
CREATE TABLE rule_item_demo (id integer PRIMARY KEY, item text, qty integer, removed boolean NOT NULL DEFAULT false);
```

老周說：「先建放品項的資料表。」

```
CREATE TABLE
```

阿哲說：「除了 id、item、qty，還多一個 removed，預設是 false。等一下用它來記哪一筆被做了刪除的記號。」

```
CREATE TABLE rule_log_demo (log_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY, action text, item text, qty integer, logged_at timestamp NOT NULL DEFAULT now());
```

淑芬說：「再建記錄用的資料表。」

```
CREATE TABLE
```

老周說：「log_id 會自己編號，logged_at 會自動填入時間。」

```
\d rule_item_demo
```

阿哲說：「先看一下 rule_item_demo 現在的樣子。」

```
           Table "public.rule_item_demo"
 Column  |  Type   | Collation | Nullable | Default 
---------+---------+-----------+----------+---------
 id      | integer |           | not null | 
 item    | text    |           |          | 
 qty     | integer |           |          | 
 removed | boolean |           | not null | false
Indexes:
    "rule_item_demo_pkey" PRIMARY KEY, btree (id)
```

淑芬說：「欄位和主鍵索引都列出來了，下面沒有規則。」

```
CREATE RULE rule_item_insert_log AS ON INSERT TO rule_item_demo DO ALSO INSERT INTO rule_log_demo (action, item, qty) VALUES ('INSERT', NEW.item, NEW.qty);
```

阿哲說：「建立第一條規則。ON INSERT TO rule_item_demo 表示對這張表新增時套用，DO ALSO 表示原本的新增照做，另外再做後面那一句，把動作、品項和數量寫進 rule_log_demo。」

```
CREATE RULE
```

老周說：「回覆 CREATE RULE，規則建好了。」

```
\d rule_item_demo
```

淑芬說：「再看一次這張表。」

```
           Table "public.rule_item_demo"
 Column  |  Type   | Collation | Nullable | Default 
---------+---------+-----------+----------+---------
 id      | integer |           | not null | 
 item    | text    |           |          | 
 qty     | integer |           |          | 
 removed | boolean |           | not null | false
Indexes:
    "rule_item_demo_pkey" PRIMARY KEY, btree (id)
Rules:
    rule_item_insert_log AS
    ON INSERT TO rule_item_demo DO  INSERT INTO rule_log_demo (action, item, qty)
  VALUES ('INSERT'::text, new.item, new.qty)
```

老周說：「下面多了 Rules，列出 rule_item_insert_log。」

阿哲說：「注意這裡寫的是 DO，後面直接接 INSERT，沒有寫 ALSO。我們建立時寫了 DO ALSO，列出來時省略了，因為沒有寫 INSTEAD 的時候，預設就是另外多做。」

```
INSERT INTO rule_item_demo (id, item, qty) VALUES (1, '咖啡豆', 12);
```

淑芬說：「新增一筆咖啡豆 12。」

```
INSERT 0 1
```

阿哲說：「回覆 INSERT 0 1，和一般的新增一樣。」

```
INSERT INTO rule_item_demo (id, item, qty) VALUES (2, '紙杯', 40), (3, '糖包', 30);
```

老周說：「再一次新增兩筆，紙杯 40 和糖包 30。」

```
INSERT 0 2
```

淑芬說：「回覆 INSERT 0 2。」

```
SELECT id, item, qty, removed FROM rule_item_demo ORDER BY id;
```

阿哲說：「先看品項。」

```
 id |  item  | qty | removed 
----+--------+-----+---------
  1 | 咖啡豆 |  12 | f
  2 | 紙杯   |  40 | f
  3 | 糖包   |  30 | f
(3 rows)
```

老周說：「三筆都在，id 1 咖啡豆 12、id 2 紙杯 40、id 3 糖包 30，removed 都是 f。」

```
SELECT log_id, action, item, qty FROM rule_log_demo ORDER BY log_id;
```

淑芬說：「那記錄那邊呢。」

```
 log_id | action |  item  | qty 
--------+--------+--------+-----
      1 | INSERT | 咖啡豆 |  12
      2 | INSERT | 紙杯   |  40
      3 | INSERT | 糖包   |  30
(3 rows)
```

阿哲說：「rule_log_demo 也有三筆，log_id 1 到 3，action 都是 INSERT，品項和數量和剛才新增的一樣。我們沒有另外寫入這張表，是規則在每次新增時多做的。」

老周說：「一次新增兩筆，記錄也多了兩筆。」

```
CREATE RULE rule_item_soft_delete AS ON DELETE TO rule_item_demo DO INSTEAD UPDATE rule_item_demo SET removed = true WHERE id = OLD.id;
```

淑芬說：「接下來處理刪除。」

阿哲說：「這條規則是 ON DELETE，寫 DO INSTEAD，表示不要做原本的刪除，改做後面那一句 UPDATE，把同一筆的 removed 設成 true。」

```
CREATE RULE
```

老周說：「回覆 CREATE RULE。」

```
\d rule_item_demo
```

淑芬說：「看看兩條規則是不是都在。」

```
           Table "public.rule_item_demo"
 Column  |  Type   | Collation | Nullable | Default 
---------+---------+-----------+----------+---------
 id      | integer |           | not null | 
 item    | text    |           |          | 
 qty     | integer |           |          | 
 removed | boolean |           | not null | false
Indexes:
    "rule_item_demo_pkey" PRIMARY KEY, btree (id)
Rules:
    rule_item_insert_log AS
    ON INSERT TO rule_item_demo DO  INSERT INTO rule_log_demo (action, item, qty)
  VALUES ('INSERT'::text, new.item, new.qty)
    rule_item_soft_delete AS
    ON DELETE TO rule_item_demo DO INSTEAD  UPDATE rule_item_demo SET removed = true
  WHERE rule_item_demo.id = old.id
```

老周說：「Rules 下面有兩條。rule_item_soft_delete 寫著 ON DELETE TO rule_item_demo DO INSTEAD UPDATE，條件是 id 等於 old.id，也就是被刪除的那一筆。」

```
DELETE FROM rule_item_demo WHERE id = 2;
```

阿哲說：「刪除 id 2，也就是紙杯。」

```
DELETE 0
```

淑芬說：「回覆 DELETE 0。明明有這一筆，怎麼是 0。」

阿哲說：「因為原本的刪除被換掉了，真正執行的是規則裡的 UPDATE。回覆的數字算的是刪除了幾筆，所以是 0。要知道結果，得看資料。」

```
SELECT id, item, qty, removed FROM rule_item_demo ORDER BY id;
```

老周說：「看一下品項。」

```
 id |  item  | qty | removed 
----+--------+-----+---------
  1 | 咖啡豆 |  12 | f
  2 | 紙杯   |  40 | t
  3 | 糖包   |  30 | f
(3 rows)
```

淑芬說：「三筆都還在，紙杯也在，不過它的 removed 變成 t，另外兩筆還是 f。」

阿哲說：「這就是做記號的刪除。資料沒有消失，只是標成已經移除。之後查詢時可以加上 removed 是 false 的條件，就看不到它。」

```
SELECT log_id, action, item, qty FROM rule_log_demo ORDER BY log_id;
```

老周說：「記錄那邊會不會也有變化。」

```
 log_id | action |  item  | qty 
--------+--------+--------+-----
      1 | INSERT | 咖啡豆 |  12
      2 | INSERT | 紙杯   |  40
      3 | INSERT | 糖包   |  30
(3 rows)
```

阿哲說：「還是原本那三筆。刪除的規則沒有寫入記錄，新增的規則也只在新增時才會動作。」

```
DROP RULE rule_item_soft_delete ON rule_item_demo;
```

淑芬說：「如果真的要把紙杯刪掉呢。」

阿哲說：「先用 DROP RULE 拿掉 rule_item_soft_delete。」

```
DROP RULE
```

老周說：「回覆 DROP RULE。」

```
\d rule_item_demo
```

淑芬說：「再看一次規則。」

```
           Table "public.rule_item_demo"
 Column  |  Type   | Collation | Nullable | Default 
---------+---------+-----------+----------+---------
 id      | integer |           | not null | 
 item    | text    |           |          | 
 qty     | integer |           |          | 
 removed | boolean |           | not null | false
Indexes:
    "rule_item_demo_pkey" PRIMARY KEY, btree (id)
Rules:
    rule_item_insert_log AS
    ON INSERT TO rule_item_demo DO  INSERT INTO rule_log_demo (action, item, qty)
  VALUES ('INSERT'::text, new.item, new.qty)
```

老周說：「Rules 下面只剩 rule_item_insert_log。」

```
DELETE FROM rule_item_demo WHERE id = 2;
```

阿哲說：「再送一次同一句 DELETE，刪除 id 2。」

```
DELETE 1
```

淑芬說：「這次是 DELETE 1。」

```
SELECT id, item, qty, removed FROM rule_item_demo ORDER BY id;
```

老周說：「看結果。」

```
 id |  item  | qty | removed 
----+--------+-----+---------
  1 | 咖啡豆 |  12 | f
  3 | 糖包   |  30 | f
(2 rows)
```

阿哲說：「只剩 id 1 咖啡豆和 id 3 糖包，紙杯真的被刪掉了。規則拿掉之後，DELETE 就照原本的方式執行。」

```
DROP RULE rule_item_insert_log ON rule_item_demo;
```

淑芬說：「另一條規則也拿掉吧。」

```
DROP RULE
```

老周說：「回覆 DROP RULE。」

```
DROP TABLE rule_log_demo;
```

阿哲說：「刪除記錄用的資料表。」

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

```
DROP TABLE rule_item_demo;
```

老周說：「再刪除品項的資料表。」

```
DROP TABLE
```

阿哲說：「兩張示範資料表都刪掉了。最後檢查資料庫。」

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

淑芬說：「資料表只剩 purchase 和 vendor。」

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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

阿哲說：「檢視還是 purchase_with_city 和 vendor_purchase_count。檢視在內部也是靠規則運作的，不過那是系統自己的規則，不會列在 pg_rules 裡。」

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

淑芬說：「擴充只有 plpgsql。」

```
SELECT rulename, tablename FROM pg_rules WHERE schemaname = 'public';
```

老周說：「查一下 public 裡還有沒有規則。」

```
 rulename | tablename 
----------+-----------
(0 rows)
```

阿哲說：「一筆都沒有，示範用的規則都清掉了。」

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

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「想在寫入時順便記錄，可以用 DO ALSO 的規則。想把刪除換成做記號，可以用 DO INSTEAD 的規則。規則拿掉之後，操作就回到原本的樣子。」

淑芬說：「今天用 CREATE RULE 改寫對資料表的操作。新增的規則寫 DO ALSO，新增咖啡豆、紙杯、糖包之後，rule_log_demo 也多了三筆。刪除的規則寫 DO INSTEAD，刪除紙杯時回覆 DELETE 0，紙杯還在，removed 變成 t。DROP RULE 之後，同一句 DELETE 回覆 DELETE 1，紙杯才真的被刪掉。最後規則和示範資料表都清掉了。」

老周說：「我也記住了，看到 DELETE 0 不一定是沒找到資料，可能是規則把刪除換掉了。」

下面是實際在終端機跑過的畫面。

![第一百一十六篇終端機畫面：用規則改寫對資料表的操作](/images/posts/pg-100-rules/terminal.png)
