---
title: "綜合演練十四：會員資料清理與合併"
date: 2026-12-29T10:05:23+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "會員", "pg_trgm", "DEFERRABLE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入三家門市的會員資料，統一姓名、電話和電子郵件，找出重複與相似紀錄，選出保留會員後轉移購買紀錄並刪除重複資料。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十三：茶葉保存期限與促銷安排](/posts/pg-183-integrated-tea-expiry-promotions/)

# 綜合演練十四：會員資料清理與合併

淑芬說：「三家門市送來的會員資料格式不太一樣，有些人登記了好幾次，我們要合併重複會員，但購買紀錄不能弄丟。」

阿哲說：「我們先統一格式，再找出相同和相似的資料，確認是同一人後才合併。」

老周說：「整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：匯入各門市的會員與購買紀錄

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[用 DEFERRABLE 把限制檢查延到提交時](/posts/pg-102-deferrable/)

```
CREATE SCHEMA merge_demo;
```

老周說：「建立獨立的 merge_demo 結構描述，整理三家門市送來的會員資料。」

```
CREATE SCHEMA
```

```
CREATE TABLE merge_demo.members (
 id integer PRIMARY KEY,
 store text NOT NULL,
 name text,
 phone text,
 email text
);
```

淑芬說：「先建立會員表，完整保留各門市送來的內容，方便整理前比對。」

```
CREATE TABLE
```

```
\copy merge_demo.members FROM '匯入/台北台中會員.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入台北店和台中店的會員。」

```
COPY 4
```

老周說：「匯入了 4 筆會員。」

```
\copy merge_demo.members FROM '匯入/高雄會員.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入高雄店的會員。」

```
COPY 3
```

阿哲說：「又匯入了 3 筆會員，共 7 筆。」

```
CREATE TABLE merge_demo.sales (
 id integer PRIMARY KEY,
 member_id integer NOT NULL,
 CONSTRAINT sales_fk FOREIGN KEY (member_id)
 REFERENCES merge_demo.members(id)
 DEFERRABLE INITIALLY IMMEDIATE,
 amount integer NOT NULL CHECK (amount>0)
);
```

老周說：「建立會員購買紀錄，外鍵平常立即檢查，需要時可以延後檢查。」

```
CREATE TABLE
```

```
INSERT INTO merge_demo.sales VALUES
 (101,1,200),(102,2,350),(103,3,150),
 (104,4,300),(105,5,250),(106,6,400),
 (107,7,100);
```

淑芬說：「放入七筆購買紀錄，每位會員編號各有一筆。」

```
INSERT 0 7
```

```
CREATE TABLE merge_demo.before_summary AS
SELECT '整理前' AS stage,
 (SELECT count(*) FROM merge_demo.members) AS members,
 count(*) AS purchases,sum(amount) AS total
FROM merge_demo.sales;
```

阿哲說：「保存整理前的會員數、購買筆數和購買總額。」

```
SELECT 1
```

## 第二階段：統一姓名、電話與電子郵件

相關文章：[用 unistr 和 normalize 統一匯入商品文字的編碼形式](/posts/pg-169-unistr-normalize/)、[用正規表示式比對文字](/posts/pg-46-regex/)、[把文字接起來，再看長度和擷取](/posts/pg-18-string/)、[找出還沒填的空值](/posts/pg-17-null/)、[把常看的查詢存成檢視](/posts/pg-10-view/)

```
CREATE VIEW merge_demo.clean AS
SELECT id,store,
 lower(regexp_replace(
   btrim(normalize(name,NFKC)),'s+',' ','g')) AS name,
 regexp_replace(normalize(phone,NFKC),
   '[^0-9]','','g') AS phone,
 nullif(lower(btrim(normalize(email,NFKC))),'') AS email
FROM merge_demo.members;
```

老周說：「統一姓名的全形字、空白和大小寫，電話只保留數字，電子郵件轉成小寫，空白的電子郵件改成空值。」

```
CREATE VIEW
```

```
SELECT id,name,phone,email
FROM merge_demo.clean
ORDER BY id;
```

淑芬說：「查看正規化後的會員資料。」

```
 id |   name   |   phone    |        email        
----+----------+------------+---------------------
  1 | amy chen | 0912111222 | 
  2 | amy chen | 0912111222 | amy@example.com
  3 | amy chen | 0912111222 | amy@example.com
  4 | ben lin  | 0922333444 | ben@example.com
  5 | ben lynn | 0922333444 | ben@example.com
  6 | ben lin  | 0955777888 | ben.lin@example.com
  7 | cara wu  | 0933555666 | cara@example.com
(7 rows)
```

阿哲說：「1、2、3 號的姓名都整理成 amy chen，電話都是 0912111222；1 號沒有電子郵件。」

## 第三階段：找出完全相同與相似的會員

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[用三連字找出相近的文字](/posts/pg-68-trigram/)

```
SELECT a.id AS first_id,b.id AS second_id,a.name
FROM merge_demo.clean AS a
JOIN merge_demo.clean AS b
 ON a.id<b.id
 AND a.name=b.name
 AND a.phone=b.phone
 AND a.email=b.email
ORDER BY a.id,b.id;
```

老周說：「找出正規化後姓名、電話和電子郵件完全相同的配對。」

```
 first_id | second_id |   name   
----------+-----------+----------
        2 |         3 | amy chen
(1 row)
```

淑芬說：「2 號和 3 號正規化後的三個欄位完全相同。」

```
CREATE EXTENSION pg_trgm WITH SCHEMA merge_demo;
```

阿哲說：「在演練的結構描述中啟用 pg_trgm，用來比較文字相似度。」

```
CREATE EXTENSION
```

```
SELECT a.id AS first_id,b.id AS second_id,
 a.phone=b.phone AS same_phone,
 round(merge_demo.similarity(a.name,b.name)::numeric,2)
   AS name_sim,
 coalesce(a.email=b.email,false) AS same_email
FROM merge_demo.clean AS a
JOIN merge_demo.clean AS b
 ON a.id<b.id
 AND (a.phone=b.phone
      OR merge_demo.similarity(a.name,b.name)>=0.5)
ORDER BY a.id,b.id;
```

老周說：「列出電話相同或姓名相似的配對，交給門市確認是否為同一人。」

```
 first_id | second_id | same_phone | name_sim | same_email 
----------+-----------+------------+----------+------------
        1 |         2 | t          |     1.00 | f
        1 |         3 | t          |     1.00 | f
        2 |         3 | t          |     1.00 | t
        4 |         5 | t          |     0.42 | t
        4 |         6 | f          |     1.00 | f
(5 rows)
```

淑芬說：「4 號和 5 號電話、電子郵件相同，姓名相似度是 0.42。4 號和 6 號姓名相同，但聯絡資料不同，不能只憑姓名合併。」

## 第四階段：確認群組並選出保留的會員

相關文章：[每個供應商只留數量最大的那一筆](/posts/pg-25-distinct-on/)、[用 NULLS FIRST 和 NULLS LAST 決定空值排在哪裡](/posts/pg-113-nulls-order/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)

```
CREATE TABLE merge_demo.confirmed (
 member_id integer PRIMARY KEY,
 group_no integer NOT NULL
);
```

阿哲說：「建立已確認的合併群組，保存整理前的會員編號，合併後仍可追查原本的分組。」

```
CREATE TABLE
```

```
INSERT INTO merge_demo.confirmed VALUES
 (1,1),(2,1),(3,1),
 (4,2),(5,2),
 (6,3),(7,4);
```

老周說：「確認 1、2、3 號是同一位 Amy Chen，4、5 號是同一位 Ben Lin，5 號是姓名拼字錯誤。6 號雖然也叫 Ben Lin，但電話和電子郵件不同，保留為另一位會員。」

```
INSERT 0 7
```

```
CREATE TABLE merge_demo.mapping AS
WITH chosen AS (
 SELECT DISTINCT ON (g.group_no)
   g.group_no,c.id AS survivor
 FROM merge_demo.confirmed AS g
 JOIN merge_demo.clean AS c ON c.id=g.member_id
 ORDER BY g.group_no,(c.email IS NULL),c.id
)
SELECT g.member_id,c.survivor
FROM merge_demo.confirmed AS g
JOIN chosen AS c USING (group_no);
```

淑芬說：「每組優先保留有電子郵件的資料，再保留編號最小的那一筆。」

```
SELECT 7
```

```
SELECT * FROM merge_demo.mapping
ORDER BY member_id;
```

阿哲說：「查看每位會員對應到哪一筆保留資料。」

```
 member_id | survivor 
-----------+----------
         1 |        2
         2 |        2
         3 |        2
         4 |        4
         5 |        4
         6 |        6
         7 |        7
(7 rows)
```

老周說：「第一組保留 2 號，因為 1 號缺少電子郵件；第二組保留 4 號。」

## 第五階段：轉移購買紀錄並刪除重複會員

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[用 DEFERRABLE 把限制檢查延到提交時](/posts/pg-102-deferrable/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[在交易裡刪掉資料，再撤回](/posts/pg-14-delete/)、[用 DELETE USING 依另一張表刪除資料](/posts/pg-109-delete-using/)

```
SAVEPOINT before_wrong_delete;
```

淑芬說：「設定儲存點，先試一次沒有轉移購買紀錄就刪除會員。」

```
SAVEPOINT
```

```
DELETE FROM merge_demo.members
WHERE id=3;
```

阿哲說：「嘗試直接刪除 3 號會員。」

```
ERROR:  update or delete on table "members" violates foreign key constraint "sales_fk" on table "sales"
DETAIL:  Key (id)=(3) is still referenced from table "sales".
```

老周說：「3 號仍有購買紀錄，所以外鍵擋下了這次刪除。」

```
ROLLBACK TO SAVEPOINT before_wrong_delete;
```

淑芬說：「刪除被外鍵擋下，退回儲存點。」

```
ROLLBACK
```

```
SET CONSTRAINTS ALL DEFERRED;
```

阿哲說：「延後檢查這次合併涉及的外鍵，讓我們能先刪除重複會員，再轉移購買紀錄。」

```
SET CONSTRAINTS
```

老周說：「外鍵檢查已延後。中間步驟可以暫時不一致，但檢查時所有參照都必須有效。」

```
DELETE FROM merge_demo.members AS m
USING merge_demo.mapping AS p
WHERE m.id=p.member_id AND p.member_id!=p.survivor
RETURNING m.id,m.name;
```

淑芬說：「刪除不保留的重複會員。」

```
 id |    name     
----+-------------
  1 |   Amy Chen 
  3 | Amy Chen
  5 | Ben Lynn
(3 rows)

DELETE 3
```

阿哲說：「刪除了 1、3、5 號會員。」

```
UPDATE merge_demo.sales AS b
SET member_id=p.survivor
FROM merge_demo.mapping AS p
WHERE b.member_id=p.member_id
 AND p.member_id!=p.survivor
RETURNING b.id,b.member_id,b.amount;
```

老周說：「把原本屬於這些會員的購買紀錄改連到保留的會員。」

```
 id  | member_id | amount 
-----+-----------+--------
 101 |         2 |    200
 103 |         2 |    150
 105 |         4 |    250
(3 rows)

UPDATE 3
```

淑芬說：「購買紀錄 101 和 103 改連到 2 號，105 改連到 4 號。」

```
SET CONSTRAINTS ALL IMMEDIATE;
```

阿哲說：「立即檢查延後的外鍵，確認每筆購買紀錄都對應到存在的會員。」

```
SET CONSTRAINTS
```

老周說：「外鍵檢查通過，每筆購買紀錄都對應到存在的會員。」

## 第六階段：保存清理結果並比較前後資料

相關文章：[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[綜合演練十三：茶葉保存期限與促銷安排](/posts/pg-183-integrated-tea-expiry-promotions/)

```
UPDATE merge_demo.members AS m
SET name=c.name,phone=c.phone,email=c.email
FROM merge_demo.clean AS c
WHERE m.id=c.id
RETURNING m.id,m.name,m.phone,m.email;
```

淑芬說：「將保留下來的會員資料也寫成統一後的格式。」

```
 id |   name   |   phone    |        email        
----+----------+------------+---------------------
  2 | amy chen | 0912111222 | amy@example.com
  4 | ben lin  | 0922333444 | ben@example.com
  6 | ben lin  | 0955777888 | ben.lin@example.com
  7 | cara wu  | 0933555666 | cara@example.com
(4 rows)

UPDATE 4
```

阿哲說：「保留了 2、4、6、7 號四位會員，內容都已統一格式。」

```
SELECT stage,members,purchases,total
FROM merge_demo.before_summary
UNION ALL
SELECT '整理後',
 (SELECT count(*) FROM merge_demo.members),
 count(*),sum(amount)
FROM merge_demo.sales;
```

老周說：「比較整理前後的會員數和購買紀錄。」

```
 stage  | members | purchases | total 
--------+---------+-----------+-------
 整理前 |       7 |         7 |  1750
 整理後 |       4 |         7 |  1750
(2 rows)
```

淑芬說：「會員從 7 筆減少為 4 筆，購買紀錄仍是 7 筆，總額仍是 1750 元。」

## 第七階段：退回交易並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

阿哲說：「演練結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('merge_demo') IS NULL AS demo_removed,
 NOT EXISTS (
   SELECT 1 FROM pg_extension WHERE extname='pg_trgm'
 ) AS trgm_removed;
```

淑芬說：「確認演練用的結構描述和擴充。」

```
 demo_removed | trgm_removed 
--------------+--------------
 t            | t
(1 row)
```

阿哲說：「兩項結果都是 t，merge_demo 和 pg_trgm 都已經移除。」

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

## 演練回顧

老周說：「七筆會員整理成四位，購買紀錄仍是七筆，總額也沒有改變。同名但聯絡資料不同的 Ben Lin 也保留了下來。」

淑芬說：「相似度只能幫忙找出可能重複的資料，合併前還是要確認。刪除和轉移放在同一個交易中，最後再檢查外鍵。」

阿哲說：「今天的演練已經退回，purchase 和 vendor 沒有改變。今天也正好是這個系列的第二百篇。」

下面是實際在終端機跑過的畫面。

![第二百篇終端機畫面：綜合演練十四：會員資料清理與合併](/images/posts/pg-184-integrated-member-data-cleanup/terminal.png)
