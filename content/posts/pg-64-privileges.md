---
title: "用角色和權限限制誰能讀寫資料表"
date: 2026-12-29T02:06:18+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "角色", "權限", "GRANT", "REVOKE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 ATTACH 和 DETACH 接上或卸下分割區，這一篇用角色和權限限制誰能讀寫資料表。阿哲以可以建立角色的身分進入 island_light，在交易裡建立不能登入的示範角色 island_reader，並把 purchase 的五筆複製到新的資料表 purchase_priv，不動 purchase 本身的權限。用 GRANT SELECT 讓 island_reader 只能讀取，再用 SET ROLE 切換成 island_reader，確認 SELECT 可以，INSERT 和 UPDATE 則出現 permission denied，先設儲存點，再用 ROLLBACK TO SAVEPOINT 回到交易裡。接著 GRANT INSERT，island_reader 就能寫入一筆，再用 REVOKE INSERT 收回，寫入又被拒絕。過程中用反斜線 du 看角色，用反斜線 dp 看資料表的權限。最後 RESET ROLE 並 ROLLBACK，示範角色和複製的資料表都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 ATTACH 和 DETACH 接上或卸下分割區](/posts/pg-63-attach-detach/)

# 用角色和權限限制誰能讀寫資料表

淑芬說：「進貨的資料大家都在用。如果有人只是要看，卻不小心改到數量，帳就對不起來了。能不能讓某些人只能讀，不能寫。」

阿哲說：「可以。PostgreSQL 用角色來代表使用者或一群使用者，再用 GRANT 把權限給角色。例如只給 SELECT，這個角色就能讀取資料表，但不能寫入或修改。之後不想讓它寫了，再用 REVOKE 把權限收回。」

老周說：「我只需要核對進貨的數量，不需要改資料。如果我用的角色只能讀，就不會不小心動到。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立一個示範角色，另外把 purchase 複製成一張新的資料表，權限只給在這張新的資料表上，不動 purchase 本身。看完之後 ROLLBACK，全部退回。」

阿哲說：「先看一下目前所在的目錄。平常連進 island_light 的身分沒有建立角色的權限，所以今天用可以建立角色的 postgres 身分進入，指令前面加上 sudo -u postgres。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
sudo -u postgres psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「提示是 island_light=#，最後是井字號，表示目前是超級使用者的身分。」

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

淑芬說：「五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。港口杯行目前沒有進貨。」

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

淑芬說：「只有 purchase 和 vendor，擁有者都是 box。」

阿哲說：「用反斜線 du 看看目前有哪些角色。」

```
\du
```

```
                             List of roles
 Role name |                         Attributes                         
-----------+------------------------------------------------------------
 box       | 
 bunko     | 
 postgres  | Superuser, Create role, Create DB, Replication, Bypass RLS
 yuan      | 
```

淑芬說：「有 box、bunko、postgres 和 yuan。postgres 那一列寫著 Superuser，表示它是超級使用者。」

阿哲說：「用反斜線 dp 看看資料表和檢視目前的權限。」

```
\dp
```

```
                                     Access privileges
 Schema |         Name          | Type  | Access privileges | Column privileges | Policies 
--------+-----------------------+-------+-------------------+-------------------+----------
 public | purchase              | table |                   |                   | 
 public | purchase_with_city    | view  |                   |                   | 
 public | vendor                | table |                   |                   | 
 public | vendor_purchase_count | view  |                   |                   | 
(4 rows)
```

老周說：「purchase、vendor 和兩個檢視都列出來了，Access privileges 那一欄是空的。空的表示還沒有另外給過權限，這時候只有擁有者和超級使用者能用。」

阿哲說：「開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「回應是 BEGIN，提示變成 island_light=*#。」

阿哲說：「建立示範角色 island_reader。只寫 CREATE ROLE 和角色名稱，不設定密碼。」

```
CREATE ROLE island_reader;
```

```
CREATE ROLE
```

老周說：「回應是 CREATE ROLE。」

阿哲說：「再看一次角色。」

```
\du
```

```
                               List of roles
   Role name   |                         Attributes                         
---------------+------------------------------------------------------------
 box           | 
 bunko         | 
 island_reader | Cannot login
 postgres      | Superuser, Create role, Create DB, Replication, Bypass RLS
 yuan          | 
```

淑芬說：「多了 island_reader，屬性寫著 Cannot login，表示這個角色不能自己登入。我們等一下用 SET ROLE 在這個連線裡切換成它，所以不需要登入，也不需要密碼。」

阿哲說：「把 purchase 的資料複製到新的資料表 purchase_priv，欄位和資料都一樣。」

```
CREATE TABLE purchase_priv AS SELECT item, qty, supplier FROM purchase;
```

```
SELECT 5
```

老周說：「回應是 SELECT 5，複製了五筆。」

阿哲說：「看看 purchase_priv 的內容。」

```
SELECT item, qty, supplier FROM purchase_priv ORDER BY item;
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

淑芬說：「五筆，和 purchase 一樣。」

阿哲說：「看看 purchase_priv 目前的權限。」

```
\dp purchase_priv
```

```
                                 Access privileges
 Schema |     Name      | Type  | Access privileges | Column privileges | Policies 
--------+---------------+-------+-------------------+-------------------+----------
 public | purchase_priv | table |                   |                   | 
(1 row)
```

老周說：「Access privileges 也是空的，還沒有給任何角色權限。」

阿哲說：「用 GRANT SELECT ON purchase_priv TO island_reader，讓 island_reader 可以讀取 purchase_priv。」

```
GRANT SELECT ON purchase_priv TO island_reader;
```

```
GRANT
```

淑芬說：「回應是 GRANT。」

阿哲說：「再看一次 purchase_priv 的權限。」

```
\dp purchase_priv
```

```
                                     Access privileges
 Schema |     Name      | Type  |     Access privileges      | Column privileges | Policies 
--------+---------------+-------+----------------------------+-------------------+----------
 public | purchase_priv | table | postgres=arwdDxtm/postgres+|                   | 
        |               |       | island_reader=r/postgres   |                   | 
(1 row)
```

淑芬說：「Access privileges 出現兩行。第一行是 postgres 等於 arwdDxtm，斜線後面是 postgres，表示擁有者 postgres 有全部的權限。第二行是 island_reader 等於 r，斜線後面是 postgres，表示 island_reader 從 postgres 那裡得到了 r，也就是 SELECT 的權限。」

老周說：「r 是讀取，那 a 是什麼。」

阿哲說：「a 是 INSERT，w 是 UPDATE，d 是 DELETE。其他幾個字母是比較少用的權限，今天先記住 r 和 a 就好。」

阿哲說：「用 SET ROLE island_reader，把目前的身分切換成 island_reader。」

```
SET ROLE island_reader;
```

```
SET
```

老周說：「回應是 SET，提示變成 island_light=*>，最後從井字號變成大於號，表示現在不是超級使用者了。」

阿哲說：「看看目前的使用者和原本連線的使用者。」

```
SELECT current_user, session_user;
```

```
 current_user  | session_user 
---------------+--------------
 island_reader | postgres
(1 row)
```

淑芬說：「current_user 是 island_reader，session_user 是 postgres。現在檢查權限時，是以 island_reader 的身分來檢查。」

阿哲說：「以 island_reader 的身分讀取 purchase_priv。」

```
SELECT item, qty, supplier FROM purchase_priv ORDER BY item;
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

老周說：「五筆都讀得到。SELECT 的權限有作用。」

阿哲說：「接著試著寫入。寫入如果失敗，交易會進入錯誤狀態，所以先設一個儲存點 before_insert。」

```
SAVEPOINT before_insert;
```

```
SAVEPOINT
```

淑芬說：「回應是 SAVEPOINT。」

阿哲說：「試著寫入一筆杯蓋 10，供應商是港口杯行。」

```
INSERT INTO purchase_priv VALUES ('杯蓋', 10, '港口杯行');
```

```
ERROR:  permission denied for table purchase_priv
```

淑芬說：「出現錯誤，permission denied for table purchase_priv，提示變成 island_light=!>。island_reader 只有讀取的權限，所以不能寫入。」

阿哲說：「回到儲存點 before_insert。」

```
ROLLBACK TO SAVEPOINT before_insert;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK，提示回到 island_light=*>，可以繼續下指令。」

阿哲說：「再試著修改。先設儲存點 before_update。」

```
SAVEPOINT before_update;
```

```
SAVEPOINT
```

淑芬說：「回應是 SAVEPOINT。」

阿哲說：「試著把咖啡豆的數量改成 13。」

```
UPDATE purchase_priv SET qty = 13 WHERE item = '咖啡豆';
```

```
ERROR:  permission denied for table purchase_priv
```

老周說：「一樣出現 permission denied for table purchase_priv。island_reader 也不能修改。」

阿哲說：「回到儲存點 before_update。」

```
ROLLBACK TO SAVEPOINT before_update;
```

```
ROLLBACK
```

淑芬說：「回應是 ROLLBACK。」

阿哲說：「用 RESET ROLE 回到原本的身分。」

```
RESET ROLE;
```

```
RESET
```

老周說：「回應是 RESET，提示回到 island_light=*#，又是超級使用者的身分了。」

阿哲說：「如果希望 island_reader 也能寫入，就再用 GRANT 給它 INSERT 的權限。」

```
GRANT INSERT ON purchase_priv TO island_reader;
```

```
GRANT
```

淑芬說：「回應是 GRANT。」

阿哲說：「看看權限有什麼變化。」

```
\dp purchase_priv
```

```
                                     Access privileges
 Schema |     Name      | Type  |     Access privileges      | Column privileges | Policies 
--------+---------------+-------+----------------------------+-------------------+----------
 public | purchase_priv | table | postgres=arwdDxtm/postgres+|                   | 
        |               |       | island_reader=ar/postgres  |                   | 
(1 row)
```

淑芬說：「第二行變成 island_reader 等於 ar。除了 r，多了 a，表示現在可以寫入了。」

阿哲說：「再切換成 island_reader。」

```
SET ROLE island_reader;
```

```
SET
```

老周說：「回應是 SET。」

阿哲說：「再寫入一次杯蓋 10。」

```
INSERT INTO purchase_priv VALUES ('杯蓋', 10, '港口杯行');
```

```
INSERT 0 1
```

老周說：「INSERT 0 1，這次寫入成功了。」

阿哲說：「看看 purchase_priv。」

```
SELECT item, qty, supplier FROM purchase_priv ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 杯蓋   |  10 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

淑芬說：「變成六筆，多了杯蓋 10，供應商是港口杯行。」

阿哲說：「回到原本的身分。」

```
RESET ROLE;
```

```
RESET
```

老周說：「回應是 RESET。」

阿哲說：「如果之後又不希望 island_reader 寫入，用 REVOKE INSERT ON purchase_priv FROM island_reader，把 INSERT 的權限收回。」

```
REVOKE INSERT ON purchase_priv FROM island_reader;
```

```
REVOKE
```

淑芬說：「回應是 REVOKE。」

阿哲說：「看看權限。」

```
\dp purchase_priv
```

```
                                     Access privileges
 Schema |     Name      | Type  |     Access privileges      | Column privileges | Policies 
--------+---------------+-------+----------------------------+-------------------+----------
 public | purchase_priv | table | postgres=arwdDxtm/postgres+|                   | 
        |               |       | island_reader=r/postgres   |                   | 
(1 row)
```

淑芬說：「第二行回到 island_reader 等於 r，a 不見了，只剩讀取的權限。」

阿哲說：「再切換成 island_reader，確認寫入又被拒絕。」

```
SET ROLE island_reader;
```

```
SET
```

老周說：「回應是 SET。」

阿哲說：「先設儲存點 before_insert_again。」

```
SAVEPOINT before_insert_again;
```

```
SAVEPOINT
```

淑芬說：「回應是 SAVEPOINT。」

阿哲說：「再寫入一次杯蓋 10。」

```
INSERT INTO purchase_priv VALUES ('杯蓋', 10, '港口杯行');
```

```
ERROR:  permission denied for table purchase_priv
```

淑芬說：「又出現 permission denied for table purchase_priv。收回之後，就不能再寫入了。」

阿哲說：「回到儲存點 before_insert_again。」

```
ROLLBACK TO SAVEPOINT before_insert_again;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK。」

阿哲說：「看看 purchase_priv。」

```
SELECT item, qty, supplier FROM purchase_priv ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 杯蓋   |  10 | 港口杯行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

老周說：「還是六筆。收回 INSERT 的權限，只是之後不能再寫入，先前已經寫入的杯蓋還在。」

阿哲說：「回到原本的身分。」

```
RESET ROLE;
```

```
RESET
```

淑芬說：「回應是 RESET。」

阿哲說：「確認目前的使用者。」

```
SELECT current_user;
```

```
 current_user 
--------------
 postgres
(1 row)
```

淑芬說：「postgres。」

阿哲說：「看完了，ROLLBACK，把交易裡做的事情全部退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK，提示回到 island_light=#。」

阿哲說：「看看角色。」

```
\du
```

```
                             List of roles
 Role name |                         Attributes                         
-----------+------------------------------------------------------------
 box       | 
 bunko     | 
 postgres  | Superuser, Create role, Create DB, Replication, Bypass RLS
 yuan      | 
```

淑芬說：「只剩 box、bunko、postgres 和 yuan，island_reader 已經不在了。」

阿哲說：「看看權限。」

```
\dp
```

```
                                     Access privileges
 Schema |         Name          | Type  | Access privileges | Column privileges | Policies 
--------+-----------------------+-------+-------------------+-------------------+----------
 public | purchase              | table |                   |                   | 
 public | purchase_with_city    | view  |                   |                   | 
 public | vendor                | table |                   |                   | 
 public | vendor_purchase_count | view  |                   |                   | 
(4 rows)
```

淑芬說：「只有 purchase、vendor 和兩個檢視，Access privileges 都是空的，和一開始一樣。purchase_priv 也已經退回了。」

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

淑芬說：「只有 purchase 和 vendor。」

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

老周說：「還是五筆，數量和供應商都沒有變。」

淑芬說：「再看一次 vendor。」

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

老周說：「三個欄位，item、qty、supplier，兩個索引，還有指向 vendor 的外鍵，都和原本一樣。」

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

阿哲說：「看看函式和程序。」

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

阿哲說：「看看自己建立的資料型別。」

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

老周說：「沒有實體化檢視，沒有序號，沒有函式和程序，沒有觸發器，沒有 domain，沒有自己建立的型別，schema 只有 public。」

阿哲說：「看看目前安裝了哪些擴充。」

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

淑芬說：「只有 plpgsql。purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到用角色和權限，可以限制誰能讀寫資料表。用 CREATE ROLE 建立角色，用 GRANT 權限 ON 資料表 TO 角色，把權限給角色，用 REVOKE 權限 ON 資料表 FROM 角色，把權限收回。用反斜線 du 可以看角色，用反斜線 dp 可以看資料表的權限，權限那一欄裡的 r 是 SELECT，a 是 INSERT。用 SET ROLE 可以在同一個連線裡切換成另一個角色，看看它實際能做什麼，看完用 RESET ROLE 回到原本的身分。只給 SELECT 的時候，讀取可以，寫入和修改會出現 permission denied，提示會變成 island_light=!>，先設好儲存點，再用 ROLLBACK TO SAVEPOINT 回到先前的位置。給了 INSERT 之後就能寫入，收回之後又不能寫入，但先前已經寫入的資料不會因此消失。」

下面是實際在終端機跑過的畫面。

![第八十篇終端機畫面：用角色和權限限制誰能讀寫資料表](/images/posts/pg-64-privileges/terminal.png)
