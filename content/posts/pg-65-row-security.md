---
title: "用資料列層級安全性限制角色只能看到部分資料"
date: 2026-12-29T02:10:20+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "資料列層級安全性", "ROW LEVEL SECURITY", "CREATE POLICY"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用角色和權限限制誰能讀寫資料表，這一篇用資料列層級安全性限制角色只能看到部分資料。阿哲以可以建立角色的身分進入 island_light，在交易裡建立不能登入的示範角色 island_reader，並把 purchase 的五筆複製到新的資料表 purchase_rls，不在 purchase 本身開啟資料列層級安全性。GRANT SELECT 之後，用 ENABLE ROW LEVEL SECURITY 開啟資料列層級安全性。還沒有政策時，切換成 island_reader 查詢會看到零筆。建立政策 shanlan_only，條件是 supplier 等於山嵐茶行之後，island_reader 只看到咖啡豆和茶包兩筆。超級使用者 postgres 仍然看到全部，就算加上 FORCE ROW LEVEL SECURITY 也一樣，因為超級使用者會略過資料列層級安全性。另外建立寫入政策 shanlan_insert，island_reader 寫入港口杯行的杯蓋會被拒絕，先設儲存點再回到交易裡，寫入山嵐茶行的紅茶則可以。最後 ROLLBACK，示範角色、複製的資料表和政策都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用角色和權限限制誰能讀寫資料表](/posts/pg-64-privileges/)

# 用資料列層級安全性限制角色只能看到部分資料

淑芬說：「上一篇讓 island_reader 只能讀，不能寫。可是它一讀，五筆都看得到。如果有人只負責山嵐茶行，能不能讓它只看到山嵐茶行的進貨。」

阿哲說：「可以。權限決定能不能讀這張資料表，資料列層級安全性再決定讀的時候看得到哪些資料列。做法是先對資料表開啟資料列層級安全性，再用 CREATE POLICY 寫政策，說明哪個角色、在什麼條件下，可以看見哪些資料列。」

老周說：「這樣同一張資料表，不同角色看到的筆數可以不一樣。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立示範角色，把 purchase 複製成新的資料表 purchase_rls，資料列層級安全性只開在這張複製的資料表上，不開在 purchase 本身。看完之後 ROLLBACK，全部退回。」

阿哲說：「先看一下目前所在的目錄。平常連進 island_light 的身分沒有建立角色的權限，所以今天一樣用可以建立角色的 postgres 身分進入，指令前面加上 sudo -u postgres。」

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

淑芬說：「有 box、bunko、postgres 和 yuan。postgres 那一列除了 Superuser，還寫著 Bypass RLS。RLS 就是資料列層級安全性，Bypass RLS 表示這個角色會略過它。」

阿哲說：「用反斜線 dp 看看資料表和檢視目前的權限和政策。」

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

老周說：「四個物件都列出來了，Access privileges 和 Policies 都是空的。Policies 這一欄就是等一下要放政策的地方。」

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

淑芬說：「多了 island_reader，屬性寫著 Cannot login。我們等一下用 SET ROLE 在這個連線裡切換成它，所以不需要登入，也不需要密碼。」

阿哲說：「把 purchase 的資料複製到新的資料表 purchase_rls。」

```
CREATE TABLE purchase_rls AS SELECT item, qty, supplier FROM purchase;
```

```
SELECT 5
```

老周說：「回應是 SELECT 5，複製了五筆。」

阿哲說：「看看 purchase_rls 的內容。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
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

阿哲說：「用反斜線 d 看看 purchase_rls 的結構。」

```
\d purchase_rls
```

```
             Table "public.purchase_rls"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
```

老周說：「三個欄位，item、qty 和 supplier。下面還沒有政策，也沒有寫資料列層級安全性。」

阿哲說：「先用 GRANT SELECT，讓 island_reader 可以讀取 purchase_rls。資料列層級安全性是在已經有讀取權限之後，再限制看得到哪些資料列。」

```
GRANT SELECT ON purchase_rls TO island_reader;
```

```
GRANT
```

淑芬說：「回應是 GRANT。」

阿哲說：「用 ALTER TABLE purchase_rls ENABLE ROW LEVEL SECURITY，對這張複製的資料表開啟資料列層級安全性。」

```
ALTER TABLE purchase_rls ENABLE ROW LEVEL SECURITY;
```

```
ALTER TABLE
```

老周說：「回應是 ALTER TABLE。」

阿哲說：「再看一次 purchase_rls。」

```
\d purchase_rls
```

```
             Table "public.purchase_rls"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Policies (row security enabled): (none)
```

淑芬說：「下面多了一行，Policies (row security enabled): (none)。表示資料列層級安全性已經開啟，但還沒有任何政策。」

阿哲說：「現在還是 postgres 的身分，先查一次 purchase_rls。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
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

老周說：「還是五筆。postgres 是超級使用者，也是這張複製資料表的擁有者，這兩種身分預設都會略過資料列層級安全性。」

阿哲說：「切換成 island_reader。」

```
SET ROLE island_reader;
```

```
SET
```

淑芬說：「回應是 SET，提示變成 island_light=*>。」

阿哲說：「看看目前的角色。」

```
SELECT current_user, session_user;
```

```
 current_user  | session_user 
---------------+--------------
 island_reader | postgres
(1 row)
```

老周說：「current_user 是 island_reader，session_user 仍是 postgres。現在是用 island_reader 的身分在查。」

阿哲說：「用 island_reader 查詢 purchase_rls。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
```

```
 item | qty | supplier 
------+-----+----------
(0 rows)
```

淑芬說：「零筆。資料列層級安全性開了，卻還沒有政策，island_reader 一筆都看不到。這不是錯誤，是預設不給看。」

阿哲說：「回到 postgres，準備寫政策。」

```
RESET ROLE;
```

```
RESET
```

老周說：「回應是 RESET，提示回到 island_light=*#。」

阿哲說：「建立政策 shanlan_only。FOR SELECT 表示這條政策用在讀取，TO island_reader 表示只給這個角色，USING 後面的條件是 supplier 等於山嵐茶行。」

```
CREATE POLICY shanlan_only ON purchase_rls FOR SELECT TO island_reader USING (supplier = '山嵐茶行');
```

```
CREATE POLICY
```

淑芬說：「回應是 CREATE POLICY。」

阿哲說：「看看 purchase_rls 的政策。」

```
\d purchase_rls
```

```
             Table "public.purchase_rls"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Policies:
    POLICY "shanlan_only" FOR SELECT
      TO island_reader
      USING ((supplier = '山嵐茶行'::text))
```

老周說：「下面列出 POLICY shanlan_only FOR SELECT，TO island_reader，USING 的條件是 supplier 等於山嵐茶行。」

阿哲說：「用反斜線 dp 也可以看到政策。」

```
\dp purchase_rls
```

```
                                                   Access privileges
 Schema |     Name     | Type  |     Access privileges      | Column privileges |               Policies               
--------+--------------+-------+----------------------------+-------------------+--------------------------------------
 public | purchase_rls | table | postgres=arwdDxtm/postgres+|                   | shanlan_only (r):                   +
        |              |       | island_reader=r/postgres   |                   |   (u): (supplier = '山嵐茶行'::text)+
        |              |       |                            |                   |   to: island_reader
(1 row)
```

淑芬說：「Policies 那一欄出現 shanlan_only，並寫著只給 island_reader，條件是 supplier 等於山嵐茶行。Access privileges 那一欄則是 island_reader 有 r，也就是 SELECT。」

阿哲說：「現在是 postgres，再查一次 purchase_rls。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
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

老周說：「仍然是五筆。政策已經在了，超級使用者還是看得到全部。」

阿哲說：「再切換成 island_reader，查一次。」

```
SET ROLE island_reader;
```

```
SET
```

淑芬說：「回應是 SET。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
(2 rows)
```

老周說：「兩筆。咖啡豆 12 和茶包 28，供應商都是山嵐茶行。青山紙品的三筆沒有出現。」

淑芬說：「這樣只負責山嵐茶行的人，就只會看到這兩筆。」

阿哲說：「回到 postgres。」

```
RESET ROLE;
```

```
RESET
```

老周說：「回應是 RESET。」

阿哲說：「讀取看完了，接著看寫入。先給 island_reader INSERT 的權限。」

```
GRANT INSERT ON purchase_rls TO island_reader;
```

```
GRANT
```

淑芬說：「回應是 GRANT。」

阿哲說：「再建立一條寫入政策 shanlan_insert。FOR INSERT 表示用在寫入，WITH CHECK 的條件也是 supplier 等於山嵐茶行。寫進去的資料列如果不符合這個條件，就會被拒絕。」

```
CREATE POLICY shanlan_insert ON purchase_rls FOR INSERT TO island_reader WITH CHECK (supplier = '山嵐茶行');
```

```
CREATE POLICY
```

老周說：「回應是 CREATE POLICY。」

阿哲說：「看看現在的政策。」

```
\d purchase_rls
```

```
             Table "public.purchase_rls"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Policies:
    POLICY "shanlan_insert" FOR INSERT
      TO island_reader
      WITH CHECK ((supplier = '山嵐茶行'::text))
    POLICY "shanlan_only" FOR SELECT
      TO island_reader
      USING ((supplier = '山嵐茶行'::text))
```

淑芬說：「兩條政策。shanlan_insert 是 FOR INSERT，用 WITH CHECK；shanlan_only 是 FOR SELECT，用 USING。」

阿哲說：「切換成 island_reader。」

```
SET ROLE island_reader;
```

```
SET
```

老周說：「回應是 SET。」

阿哲說：「先設一個儲存點，名稱是 before_bad_insert。」

```
SAVEPOINT before_bad_insert;
```

```
SAVEPOINT
```

淑芬說：「回應是 SAVEPOINT。」

阿哲說：「試著寫入一筆港口杯行的杯蓋。」

```
INSERT INTO purchase_rls VALUES ('杯蓋', 10, '港口杯行');
```

```
ERROR:  new row violates row-level security policy for table "purchase_rls"
```

老周說：「出現錯誤，new row violates row-level security policy for table purchase_rls。港口杯行不符合山嵐茶行這個條件，所以這筆寫不進去。提示變成 island_light=!>。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_bad_insert;
```

```
ROLLBACK
```

淑芬說：「回應是 ROLLBACK，交易還在，可以繼續。」

阿哲說：「改寫入一筆山嵐茶行的紅茶，數量 5。」

```
INSERT INTO purchase_rls VALUES ('紅茶', 5, '山嵐茶行');
```

```
INSERT 0 1
```

老周說：「回應是 INSERT 0 1，這一筆符合條件，寫進去了。」

阿哲說：「用 island_reader 再查一次。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 紅茶   |   5 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
(3 rows)
```

淑芬說：「三筆。咖啡豆、紅茶和茶包，都是山嵐茶行。剛剛被拒絕的杯蓋不在裡面。」

阿哲說：「回到 postgres，看看整張資料表。」

```
RESET ROLE;
```

```
RESET
```

老周說：「回應是 RESET。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紅茶   |   5 | 山嵐茶行
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

淑芬說：「六筆。原本五筆都在，加上紅茶 5 山嵐茶行。青山紙品的三筆對 postgres 仍然看得到。」

阿哲說：「資料表的擁有者平常也會略過資料列層級安全性。如果希望擁有者也受到限制，可以用 FORCE ROW LEVEL SECURITY。不過 postgres 同時是超級使用者，超級使用者就算強制開啟，也還是會略過。我們實際看一次。」

```
ALTER TABLE purchase_rls FORCE ROW LEVEL SECURITY;
```

```
ALTER TABLE
```

老周說：「回應是 ALTER TABLE。」

阿哲說：「強制開啟之後，再用 postgres 查詢。」

```
SELECT item, qty, supplier FROM purchase_rls ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紅茶   |   5 | 山嵐茶行
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(6 rows)
```

淑芬說：「還是六筆。超級使用者沒有被政策擋住。」

阿哲說：「再看一次 purchase_rls。」

```
\d purchase_rls
```

```
             Table "public.purchase_rls"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Policies (forced row security enabled):
    POLICY "shanlan_insert" FOR INSERT
      TO island_reader
      WITH CHECK ((supplier = '山嵐茶行'::text))
    POLICY "shanlan_only" FOR SELECT
      TO island_reader
      USING ((supplier = '山嵐茶行'::text))
```

老周說：「下面寫著 Policies (forced row security enabled)，兩條政策都還在。強制開啟有記下來，但超級使用者仍然看到全部。」

阿哲說：「示範結束，ROLLBACK。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「回應是 ROLLBACK，提示回到 island_light=#。」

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

老周說：「又只剩 box、bunko、postgres 和 yuan。island_reader 已經退回了。」

阿哲說：「看看權限和政策。」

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

淑芬說：「又是原本四個物件，Access privileges 和 Policies 都是空的。」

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

老周說：「只有 purchase 和 vendor。purchase_rls 已經退回了。」

阿哲說：「看看資料庫裡還有沒有政策。」

```
SELECT count(*) FROM pg_policy;
```

```
 count 
-------
     0
(1 row)
```

淑芬說：「數量是 0，政策也都退回了。」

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

老周說：「五筆，和開始時一樣。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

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

淑芬說：「三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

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

阿哲說：「好。今天看到用資料列層級安全性，可以限制角色只能看到部分資料。先用 GRANT 給讀取權限，再用 ALTER TABLE 資料表 ENABLE ROW LEVEL SECURITY 開啟。開啟之後如果還沒有政策，一般角色查詢會看到零筆。用 CREATE POLICY 政策名稱 ON 資料表 FOR SELECT TO 角色 USING (條件)，角色就只看得到符合條件的資料列。寫入可以另外建立 FOR INSERT 的政策，用 WITH CHECK 檢查新的資料列，不符合就出現 new row violates row-level security policy，先設好儲存點，再用 ROLLBACK TO SAVEPOINT 回到先前的位置。資料表的擁有者和超級使用者預設會略過資料列層級安全性。擁有者可以用 FORCE ROW LEVEL SECURITY 改成也受限制，但超級使用者就算強制開啟，也還是會略過。用反斜線 d 和反斜線 dp 都可以看到政策。」

下面是實際在終端機跑過的畫面。

![第八十一篇終端機畫面：用資料列層級安全性限制角色只能看到部分資料](/images/posts/pg-65-row-security/terminal.png)

