---
title: "用 DEFERRABLE 把限制檢查延到提交時"
date: 2026-12-29T05:39:15+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "DEFERRABLE", "限制"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 TOAST 存放較大的欄位值，這一篇用 DEFERRABLE 把限制檢查延到提交時。建立示範資料表 shelf_demo，slot 欄位加上 UNIQUE 限制 shelf_slot_key，宣告成 DEFERRABLE INITIALLY IMMEDIATE。咖啡豆放在 1 號，茶包放在 2 號。直接把咖啡豆改到 2 號會立刻出現重複鍵的錯誤。在交易裡用 SET CONSTRAINTS shelf_slot_key DEFERRED 延後檢查後，同樣的修改成功，兩筆暫時都在 2 號。再把茶包改到 1 號，COMMIT 成功，兩筆互換位置。下一個交易用 SET CONSTRAINTS ALL DEFERRED，讓兩筆都停在 2 號就 COMMIT，提交時出現錯誤，整個交易被退回。最後在交易中改用 SET CONSTRAINTS shelf_slot_key IMMEDIATE 提前檢查，也立刻發現重複，再用 ROLLBACK 結束。示範資料表刪除後，purchase 和 vendor 沒有改變。"
---

上一篇：[用 TOAST 存放較大的欄位值](/posts/pg-101-toast/)

# 用 DEFERRABLE 把限制檢查延到提交時

淑芬說：「倉庫貨架的位置要調整，我想把兩個品項互換位置。每個位置只能放一個品項，先把其中一個搬過去，不就會撞在一起嗎。」

阿哲說：「對，如果立刻檢查，第一步就會被擋下來。PostgreSQL 可以讓這個限制晚一點再檢查，等整個交易要提交的時候才看最後的結果。」

老周說：「就像記帳的時候，做到一半借貸可能暫時不平，等全部記完再核對。」

阿哲說：「差不多是這個意思。把限制宣告成 DEFERRABLE，再用 SET CONSTRAINTS 決定這個交易裡什麼時候檢查。」

淑芬說：「這會改到 purchase 或 vendor 嗎。」

阿哲說：「不會。今天另外建立 shelf_demo，purchase 原本的外鍵也不動。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
psql -d island_light
```

阿哲說：「連進 island_light。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
CREATE TABLE shelf_demo (item text PRIMARY KEY, slot integer NOT NULL,
CONSTRAINT shelf_slot_key UNIQUE (slot) DEFERRABLE INITIALLY IMMEDIATE);
```

阿哲說：「shelf_demo 記品項和貨架位置。item 是主鍵，slot 是位置編號。我給 slot 的唯一限制取名 shelf_slot_key，後面宣告 DEFERRABLE INITIALLY IMMEDIATE。」

淑芬說：「DEFERRABLE 後面又接 INITIALLY IMMEDIATE，是什麼意思。」

阿哲說：「DEFERRABLE 表示這個限制可以被延後檢查。INITIALLY IMMEDIATE 表示預設還是馬上檢查，需要的時候才改成延後。」

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。」

```
\d shelf_demo
```

淑芬說：「用反斜線 d 看看這張表。」

```
             Table "public.shelf_demo"
 Column |  Type   | Collation | Nullable | Default 
--------+---------+-----------+----------+---------
 item   | text    |           | not null | 
 slot   | integer |           | not null | 
Indexes:
    "shelf_demo_pkey" PRIMARY KEY, btree (item)
    "shelf_slot_key" UNIQUE CONSTRAINT, btree (slot) DEFERRABLE
```

阿哲說：「shelf_slot_key 那一行是 UNIQUE CONSTRAINT, btree (slot) DEFERRABLE，看得到它可以被延後。shelf_demo_pkey 我沒有加上 DEFERRABLE，所以這張表的主鍵不能延後。」

老周說：「那 DEFERRABLE 什麼限制都能加嗎。」

阿哲說：「只有 UNIQUE、PRIMARY KEY、外鍵和 EXCLUDE 這幾種可以。像是先前[替數量加上不能是負數的規則](/posts/pg-23-check/)那一篇用的 CHECK，還有 NOT NULL，都不能宣告成 DEFERRABLE。」

```
INSERT INTO shelf_demo (item, slot) VALUES ('咖啡豆', 1), ('茶包', 2);
```

淑芬說：「放進咖啡豆和茶包，咖啡豆在 1 號，茶包在 2 號。」

```
INSERT 0 2
```

老周說：「回覆 INSERT 0 2。」

```
UPDATE shelf_demo SET slot = 2 WHERE item = '咖啡豆';
```

阿哲說：「先直接試著把咖啡豆改到 2 號。」

```
ERROR:  duplicate key value violates unique constraint "shelf_slot_key"
DETAIL:  Key (slot)=(2) already exists.
```

淑芬說：「馬上出錯，違反了 shelf_slot_key，DETAIL 說 slot 2 已經存在。」

```
BEGIN;
```

阿哲說：「剛才是因為預設 INITIALLY IMMEDIATE，所以那句 UPDATE 結束時就檢查了。現在開一個交易。」

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>。」

```
SET CONSTRAINTS shelf_slot_key DEFERRED;
```

阿哲說：「用 SET CONSTRAINTS 把 shelf_slot_key 改成 DEFERRED。」

```
SET CONSTRAINTS
```

淑芬說：「回覆 SET CONSTRAINTS。這個設定會一直留著嗎。」

阿哲說：「只在這個交易裡有效。交易結束後，又回到宣告時的 INITIALLY IMMEDIATE。」

```
UPDATE shelf_demo SET slot = 2 WHERE item = '咖啡豆';
```

老周說：「再執行一次剛才那句 UPDATE。」

```
UPDATE 1
```

淑芬說：「這次回覆 UPDATE 1。」

```
SELECT item, slot FROM shelf_demo ORDER BY item;
```

老周說：「看看現在的內容。」

```
  item  | slot 
--------+------
 咖啡豆 |    2
 茶包   |    2
(2 rows)
```

阿哲說：「咖啡豆和茶包都是 2 號。檢查被延後了，所以暫時的重複還留在交易裡。」

```
UPDATE shelf_demo SET slot = 1 WHERE item = '茶包';
```

淑芬說：「接著把茶包改到 1 號，把重複解開。」

```
UPDATE 1
```

老周說：「回覆 UPDATE 1。」

```
COMMIT;
```

阿哲說：「可以提交了。」

```
COMMIT
```

淑芬說：「回覆 COMMIT，提示回到 island_light=>。檢查在這時候做，結果沒有重複。」

```
SELECT item, slot FROM shelf_demo ORDER BY item;
```

老周說：「確認互換的結果。」

```
  item  | slot 
--------+------
 咖啡豆 |    2
 茶包   |    1
(2 rows)
```

阿哲說：「咖啡豆是 2 號，茶包是 1 號，兩筆互換了位置。」

```
BEGIN;
```

淑芬說：「如果到提交的時候還沒解開重複呢。」

老周說：「再開一個交易試試看。」

```
BEGIN
```

淑芬說：「回覆 BEGIN。」

```
SET CONSTRAINTS ALL DEFERRED;
```

阿哲說：「這次改用 ALL。SET CONSTRAINTS ALL DEFERRED 會把所有可以延後的限制都延後，不能延後的限制不受影響。」

```
SET CONSTRAINTS
```

老周說：「回覆 SET CONSTRAINTS。」

```
UPDATE shelf_demo SET slot = 2 WHERE item = '茶包';
```

淑芬說：「把茶包移到 2 號。」

```
UPDATE 1
```

老周說：「回覆 UPDATE 1。」

```
SELECT item, slot FROM shelf_demo ORDER BY item;
```

阿哲說：「查一下交易裡的狀態。」

```
  item  | slot 
--------+------
 咖啡豆 |    2
 茶包   |    2
(2 rows)
```

淑芬說：「兩筆又都在 2 號。」

```
COMMIT;
```

老周說：「這次不去修正，直接 COMMIT。」

```
ERROR:  duplicate key value violates unique constraint "shelf_slot_key"
DETAIL:  Key (slot)=(2) already exists.
```

阿哲說：「錯誤在 COMMIT 的時候才出現，違反 shelf_slot_key，slot 2 已經存在。」

淑芬說：「錯誤之後，提示直接回到 island_light=>，已經離開交易了。」

```
SELECT item, slot FROM shelf_demo ORDER BY item;
```

老周說：「提交失敗之後，資料會變成怎樣。」

```
  item  | slot 
--------+------
 咖啡豆 |    2
 茶包   |    1
(2 rows)
```

阿哲說：「咖啡豆 2 號，茶包 1 號，和這個交易開始之前一樣。COMMIT 失敗時，整個交易都被退回了，不用再另外 ROLLBACK。」

```
BEGIN;
```

淑芬說：「延後之後，能不能在交易中途就先檢查一次。」

阿哲說：「可以，把 SET CONSTRAINTS 改成 IMMEDIATE。再開一個交易。」

```
BEGIN
```

老周說：「回覆 BEGIN。」

```
SET CONSTRAINTS shelf_slot_key DEFERRED;
```

淑芬說：「一樣先延後 shelf_slot_key。」

```
SET CONSTRAINTS
```

老周說：「回覆 SET CONSTRAINTS。」

```
UPDATE shelf_demo SET slot = 1 WHERE item = '咖啡豆';
```

阿哲說：「把咖啡豆改到 1 號。」

```
UPDATE 1
```

淑芬說：「回覆 UPDATE 1。」

```
SET CONSTRAINTS shelf_slot_key IMMEDIATE;
```

阿哲說：「現在改成 IMMEDIATE，資料庫會當場把先前延後的檢查做完。」

```
ERROR:  duplicate key value violates unique constraint "shelf_slot_key"
DETAIL:  Key (slot)=(1) already exists.
```

老周說：「當場就出錯了，這次是 slot 1 已經存在。提示變成帶有驚嘆號的樣子，表示這個交易出錯了。」

```
ROLLBACK;
```

阿哲說：「這個交易仍然開著，用 ROLLBACK 結束它。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

阿哲說：「改成 IMMEDIATE 適合在提交前先確認一次。往後如果想讓每個交易一開始就延後，可以宣告成 DEFERRABLE INITIALLY DEFERRED，就不必每次都寫 SET CONSTRAINTS DEFERRED。」

```
DROP TABLE shelf_demo;
```

老周說：「示範做完了，把 shelf_demo 刪掉。」

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

```
\dt
```

阿哲說：「看看剩下的資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只剩 purchase 和 vendor。」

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

阿哲說：「延後檢查只是把檢查的時間往後挪，限制本身沒有放寬。交易中途可以暫時重複，提交的時候一定要符合限制。」

老周說：「今天用 DEFERRABLE INITIALLY IMMEDIATE 建立 shelf_slot_key。沒有延後時，把咖啡豆改到 2 號會立刻出錯。用 SET CONSTRAINTS 延後之後，可以先讓兩筆都在 2 號，再把茶包移到 1 號，COMMIT 成功，兩筆互換位置。重複沒有解開就 COMMIT，錯誤會在提交時出現，整個交易被退回。交易中途改成 IMMEDIATE，也會當場檢查。最後示範資料表刪掉了。」

淑芬說：「以後貨架要互換位置，我就知道可以先延後檢查，搬完再一起核對。」

下面是實際在終端機跑過的畫面。

![第一百一十八篇終端機畫面：用 DEFERRABLE 把限制檢查延到提交時](/images/posts/pg-102-deferrable/terminal.png)
