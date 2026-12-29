---
title: "綜合演練五：門市退貨與庫存調整"
date: 2026-12-29T09:31:38+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "退貨", "庫存", "NOT EXISTS", "WITH", "FOR UPDATE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入門市退貨紀錄，檢查退貨原因、數量與原始銷售，鎖定資料後更新庫存並記錄異動，再分析各商品退貨率。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練四：月底供應商帳單對帳](/posts/pg-174-integrated-supplier-reconciliation/)

# 綜合演練五：門市退貨與庫存調整

淑芬說：「門市傳來七筆退貨紀錄，有些商品可以重新上架，有些已經損壞。我們來處理這批退貨，並看看哪些商品比較常被退回。」

阿哲說：「先檢查退貨紀錄，再鎖定銷售和庫存。每筆成功的退貨都會同時留下庫存異動紀錄。」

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

## 第一階段：建立資料並匯入退貨紀錄

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA return_demo;
```

老周說：「建立獨立的 return_demo 結構描述，處理這次門市退貨。」

```
CREATE SCHEMA
```

```
CREATE TABLE return_demo.reasons (
 code text PRIMARY KEY,
 description text NOT NULL,
 restock boolean NOT NULL
);
```

淑芬說：「建立退貨原因表，記錄每種原因的商品能不能重新入庫。」

```
CREATE TABLE
```

```
INSERT INTO return_demo.reasons VALUES
 ('CHANGE','不需要了',true),
 ('WRONG','送錯商品',true),
 ('DAMAGED','商品損壞',false);
```

阿哲說：「放入三種退貨原因。前兩種可以重新入庫，損壞的商品不再放回可售庫存。」

```
INSERT 0 3
```

老周說：「回覆 INSERT 0 3。」

```
CREATE TABLE return_demo.sales (
 id integer PRIMARY KEY,
 product text NOT NULL,
 qty integer NOT NULL CHECK (qty > 0),
 returned integer NOT NULL DEFAULT 0,
 CHECK (returned >= 0 AND returned <= qty)
);
```

淑芬說：「建立原始銷售表，記錄每筆銷售數量和累計退貨數量，累計退貨不能超過原本售出的數量。」

```
CREATE TABLE
```

```
INSERT INTO return_demo.sales(id,product,qty) VALUES
 (1,'茶包',10),
 (2,'咖啡豆',5),
 (3,'茶包',10),
 (4,'綠茶',4);
```

阿哲說：「放入四筆原始銷售。」

```
INSERT 0 4
```

老周說：「回覆 INSERT 0 4。」

```
CREATE TABLE return_demo.stock (
 product text PRIMARY KEY,
 qty integer NOT NULL CHECK (qty >= 0)
);
```

淑芬說：「建立可售庫存表。」

```
CREATE TABLE
```

```
INSERT INTO return_demo.stock VALUES
 ('茶包',20),('咖啡豆',8),('綠茶',6);
```

阿哲說：「放入目前的庫存。」

```
INSERT 0 3
```

老周說：「回覆 INSERT 0 3。」

```
CREATE TABLE return_demo.incoming (
 id integer PRIMARY KEY,
 sale_id integer NOT NULL,
 reason text NOT NULL,
 qty integer NOT NULL
);
```

淑芬說：「建立接收表，先保留門市傳來的全部退貨紀錄。」

```
CREATE TABLE
```

```
\copy return_demo.incoming FROM '匯入/門市退貨.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「從 CSV 匯入門市退貨紀錄。」

```
COPY 7
```

老周說：「回覆 COPY 7，匯入七筆。」

## 第二階段：檢查退貨原因、數量與原始銷售

相關文章：[找出還沒有進貨的供應商](/posts/pg-28-exists/)、[比較 NOT IN 和 NOT EXISTS 遇到空值的結果](/posts/pg-126-not-in-null/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)

```
SELECT i.id,i.sale_id,i.reason,i.qty
FROM return_demo.incoming AS i
WHERE NOT EXISTS (
 SELECT 1 FROM return_demo.sales AS s
 WHERE s.id=i.sale_id
)
ORDER BY i.id;
```

淑芬說：「用 NOT EXISTS 找出沒有對應原始銷售的退貨。」

```
 id | sale_id | reason | qty 
----+---------+--------+-----
  4 |      99 | CHANGE |   1
(1 row)
```

阿哲說：「第四筆退貨寫的是銷售編號 99，找不到對應的原始銷售，所以先不處理。」

```
SELECT i.id,i.reason,i.qty,
 CASE
  WHEN i.qty <= 0 THEN '數量錯誤'
  ELSE '原因未登記'
 END AS problem
FROM return_demo.incoming AS i
WHERE i.qty <= 0
 OR NOT EXISTS (
   SELECT 1 FROM return_demo.reasons AS c
   WHERE c.code=i.reason
 )
ORDER BY i.id;
```

老周說：「再找出數量不是正數，或退貨原因沒有登記的紀錄。」

```
 id | reason | qty |  problem   
----+--------+-----+------------
  5 | OTHER  |   1 | 原因未登記
  6 | CHANGE |   0 | 數量錯誤
(2 rows)
```

淑芬說：「第五筆的 OTHER 沒有登記在退貨原因表，第六筆的退貨數量是零，這兩筆也先交給門市確認。」

```
CREATE TABLE return_demo.returns (
 id integer PRIMARY KEY,
 sale_id integer NOT NULL REFERENCES return_demo.sales(id),
 reason text NOT NULL REFERENCES return_demo.reasons(code),
 qty integer NOT NULL CHECK (qty > 0)
);
```

阿哲說：「建立正式退貨表，用外鍵對應原始銷售和退貨原因，並用 CHECK 限制退貨數量大於零。」

```
CREATE TABLE
```

```
CREATE TABLE return_demo.movements (
 return_id integer PRIMARY KEY REFERENCES return_demo.returns(id),
 product text NOT NULL REFERENCES return_demo.stock(product),
 before_qty integer NOT NULL,
 after_qty integer NOT NULL
);
```

老周說：「建立庫存異動表，每筆正式退貨記錄一次處理前後的庫存。」

```
CREATE TABLE
```

## 第三階段：鎖定並處理退貨

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)

```
SELECT id,product,qty,returned
FROM return_demo.sales
ORDER BY id
FOR UPDATE;
```

淑芬說：「先依固定順序鎖定原始銷售，避免同時處理退貨而超過可退數量。」

```
 id | product | qty | returned 
----+---------+-----+----------
  1 | 茶包    |  10 |        0
  2 | 咖啡豆  |   5 |        0
  3 | 茶包    |  10 |        0
  4 | 綠茶    |   4 |        0
(4 rows)
```

阿哲說：「四筆原始銷售都已鎖定，目前累計退貨數量都是零。」

```
SELECT product,qty
FROM return_demo.stock
ORDER BY product
FOR UPDATE;
```

老周說：「再鎖定要調整的庫存。」

```
 product | qty 
---------+-----
 咖啡豆  |   8
 綠茶    |   6
 茶包    |  20
(3 rows)
```

淑芬說：「三種商品的庫存也已鎖定。其他處理也維持先鎖銷售、再鎖庫存的順序，可以減少互相等待的情況。」

```
WITH ins AS (
 INSERT INTO return_demo.returns
 SELECT id,sale_id,reason,qty
 FROM return_demo.incoming
 WHERE id=1
 RETURNING *
), sold AS (
 UPDATE return_demo.sales AS s
 SET returned=s.returned+i.qty
 FROM ins AS i
 WHERE s.id=i.sale_id
 RETURNING i.id,s.product,i.qty,i.reason
), changed AS (
 UPDATE return_demo.stock AS st
 SET qty=st.qty +
   CASE WHEN c.restock THEN u.qty ELSE 0 END
 FROM sold AS u
 JOIN return_demo.reasons AS c ON c.code=u.reason
 WHERE st.product=u.product
 RETURNING u.id,st.product,old.qty,new.qty
)
INSERT INTO return_demo.movements
SELECT * FROM changed
RETURNING *;
```

阿哲說：「處理第一筆退貨。同一句 WITH 裡依序寫入正式退貨、更新累計退貨量、把可以重新出售的商品加回庫存，並記錄庫存異動。」

```
 return_id | product | before_qty | after_qty 
-----------+---------+------------+-----------
         1 | 茶包    |         20 |        22
(1 row)

INSERT 0 1
```

老周說：「第一筆退回 2 包茶包，庫存從 20 變成 22。」

```
WITH ins AS (
 INSERT INTO return_demo.returns
 SELECT id,sale_id,reason,qty
 FROM return_demo.incoming
 WHERE id=2
 RETURNING *
), sold AS (
 UPDATE return_demo.sales AS s
 SET returned=s.returned+i.qty
 FROM ins AS i
 WHERE s.id=i.sale_id
 RETURNING i.id,s.product,i.qty,i.reason
), changed AS (
 UPDATE return_demo.stock AS st
 SET qty=st.qty +
   CASE WHEN c.restock THEN u.qty ELSE 0 END
 FROM sold AS u
 JOIN return_demo.reasons AS c ON c.code=u.reason
 WHERE st.product=u.product
 RETURNING u.id,st.product,old.qty,new.qty
)
INSERT INTO return_demo.movements
SELECT * FROM changed
RETURNING *;
```

淑芬說：「用同樣的流程處理第二筆損壞的咖啡豆。」

```
 return_id | product | before_qty | after_qty 
-----------+---------+------------+-----------
         2 | 咖啡豆  |          8 |         8
(1 row)

INSERT 0 1
```

阿哲說：「第二筆咖啡豆已登記為損壞退貨，但可售庫存仍是 8，異動紀錄也保留了這次處理。」

## 第四階段：處理超量退貨並繼續其餘紀錄

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
SAVEPOINT before_excess_return;
```

老周說：「處理第三筆之前設定儲存點。」

```
SAVEPOINT
```

```
WITH ins AS (
 INSERT INTO return_demo.returns
 SELECT id,sale_id,reason,qty
 FROM return_demo.incoming
 WHERE id=3
 RETURNING *
), sold AS (
 UPDATE return_demo.sales AS s
 SET returned=s.returned+i.qty
 FROM ins AS i
 WHERE s.id=i.sale_id
 RETURNING i.id,s.product,i.qty,i.reason
), changed AS (
 UPDATE return_demo.stock AS st
 SET qty=st.qty +
   CASE WHEN c.restock THEN u.qty ELSE 0 END
 FROM sold AS u
 JOIN return_demo.reasons AS c ON c.code=u.reason
 WHERE st.product=u.product
 RETURNING u.id,st.product,old.qty,new.qty
)
INSERT INTO return_demo.movements
SELECT * FROM changed
RETURNING *;
```

淑芬說：「第三筆也要退第一筆銷售的茶包，數量是 9 包。」

```
ERROR:  new row for relation "sales" violates check constraint "sales_check"
DETAIL:  Failing row contains (1, 茶包, 10, 11).
```

阿哲說：「處理失敗。第一筆銷售原本賣出 10 包茶包，已經退了 2 包，再退 9 包會變成累計 11 包。」

```
ROLLBACK TO SAVEPOINT before_excess_return;
```

老周說：「退回儲存點，取消第三筆退貨的所有變更。」

```
ROLLBACK
```

```
WITH ins AS (
 INSERT INTO return_demo.returns
 SELECT id,sale_id,reason,qty
 FROM return_demo.incoming
 WHERE id=7
 RETURNING *
), sold AS (
 UPDATE return_demo.sales AS s
 SET returned=s.returned+i.qty
 FROM ins AS i
 WHERE s.id=i.sale_id
 RETURNING i.id,s.product,i.qty,i.reason
), changed AS (
 UPDATE return_demo.stock AS st
 SET qty=st.qty +
   CASE WHEN c.restock THEN u.qty ELSE 0 END
 FROM sold AS u
 JOIN return_demo.reasons AS c ON c.code=u.reason
 WHERE st.product=u.product
 RETURNING u.id,st.product,old.qty,new.qty
)
INSERT INTO return_demo.movements
SELECT * FROM changed
RETURNING *;
```

淑芬說：「接著處理第七筆，第三筆銷售的茶包退回 1 包。」

```
 return_id | product | before_qty | after_qty 
-----------+---------+------------+-----------
         7 | 茶包    |         22 |        23
(1 row)

INSERT 0 1
```

阿哲說：「第七筆處理完成，茶包庫存從 22 增加到 23。這也表示先前失敗的第三筆沒有增加庫存。」

```
SAVEPOINT before_duplicate;
```

老周說：「再設定一個儲存點，測試同一筆退貨重複送出。」

```
SAVEPOINT
```

```
WITH ins AS (
 INSERT INTO return_demo.returns
 SELECT id,sale_id,reason,qty
 FROM return_demo.incoming
 WHERE id=1
 RETURNING *
), sold AS (
 UPDATE return_demo.sales AS s
 SET returned=s.returned+i.qty
 FROM ins AS i
 WHERE s.id=i.sale_id
 RETURNING i.id,s.product,i.qty,i.reason
), changed AS (
 UPDATE return_demo.stock AS st
 SET qty=st.qty +
   CASE WHEN c.restock THEN u.qty ELSE 0 END
 FROM sold AS u
 JOIN return_demo.reasons AS c ON c.code=u.reason
 WHERE st.product=u.product
 RETURNING u.id,st.product,old.qty,new.qty
)
INSERT INTO return_demo.movements
SELECT * FROM changed
RETURNING *;
```

淑芬說：「試著再次處理第一筆退貨。」

```
ERROR:  duplicate key value violates unique constraint "returns_pkey"
DETAIL:  Key (id)=(1) already exists.
```

阿哲說：「主鍵擋下了重複的第一筆退貨，這一筆不會再次增加庫存。」

```
ROLLBACK TO SAVEPOINT before_duplicate;
```

老周說：「退回儲存點。」

```
ROLLBACK
```

## 第五階段：核對庫存異動

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)

```
SELECT return_id,product,before_qty,after_qty,
 after_qty-before_qty AS changed
FROM return_demo.movements
ORDER BY return_id;
```

淑芬說：「查看庫存異動紀錄。」

```
 return_id | product | before_qty | after_qty | changed 
-----------+---------+------------+-----------+---------
         1 | 茶包    |         20 |        22 |       2
         2 | 咖啡豆  |          8 |         8 |       0
         7 | 茶包    |         22 |        23 |       1
(3 rows)
```

阿哲說：「異動紀錄只有第一、第二和第七筆。第二筆損壞商品也有紀錄，但庫存變動量是零。」

```
SELECT product,qty
FROM return_demo.stock
ORDER BY product;
```

老周說：「核對目前的可售庫存。」

```
 product | qty 
---------+-----
 咖啡豆  |   8
 綠茶    |   6
 茶包    |  23
(3 rows)
```

淑芬說：「咖啡豆仍是 8，綠茶仍是 6，茶包是 23，與異動紀錄一致。」

## 第六階段：分析各商品退貨率

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)

```
WITH returned AS (
 SELECT s.product,
 sum(r.qty) AS returned,
 sum(r.qty) FILTER (WHERE NOT c.restock) AS damaged
 FROM return_demo.returns AS r
 JOIN return_demo.sales AS s ON s.id=r.sale_id
 JOIN return_demo.reasons AS c ON c.code=r.reason
 GROUP BY s.product
), totals AS (
 SELECT product,sum(qty) AS sold
 FROM return_demo.sales
 GROUP BY product
)
SELECT t.product,t.sold,
 coalesce(r.returned,0) AS returned,
 coalesce(r.damaged,0) AS damaged,
 round(100.0*coalesce(r.returned,0)/t.sold,1) AS rate,
 rank() OVER (
   ORDER BY coalesce(r.returned,0)::numeric/t.sold DESC
 ) AS rate_rank
FROM totals AS t
LEFT JOIN returned AS r USING(product)
ORDER BY rate_rank,t.product;
```

阿哲說：「依商品計算退貨率並排名。先分別彙總銷售和退貨，避免同一筆銷售有多次退貨時重複計算銷售數量。」

```
 product | sold | returned | damaged | rate | rate_rank 
---------+------+----------+---------+------+-----------
 咖啡豆  |    5 |        1 |       1 | 20.0 |         1
 茶包    |   20 |        3 |       0 | 15.0 |         2
 綠茶    |    4 |        0 |       0 |  0.0 |         3
(3 rows)
```

老周說：「咖啡豆退貨率最高，售出 5 份、退回 1 份，是 20.0%，而且這一份已損壞。茶包售出 20 包、退回 3 包，是 15.0%。綠茶沒有退貨，是 0.0%。」

```
SELECT c.description,count(r.id) AS records,
 coalesce(sum(r.qty),0) AS returned
FROM return_demo.reasons AS c
LEFT JOIN return_demo.returns AS r ON r.reason=c.code
GROUP BY c.code,c.description
ORDER BY c.code;
```

淑芬說：「再依退貨原因統計。」

```
 description | records | returned 
-------------+---------+----------
 不需要了    |       1 |        2
 商品損壞    |       1 |        1
 送錯商品    |       1 |        1
(3 rows)
```

阿哲說：「不需要了退回 2 包，商品損壞退回 1 份，送錯商品退回 1 包，共 4 份商品。」

```
SELECT i.id
FROM return_demo.incoming AS i
WHERE NOT EXISTS (
 SELECT 1 FROM return_demo.returns AS r
 WHERE r.id=i.id
)
ORDER BY i.id;
```

老周說：「列出這次沒有處理的退貨編號，交給門市確認。」

```
 id 
----
  3
  4
  5
  6
(4 rows)
```

淑芬說：「第三到第六筆尚未處理，它們仍保留在接收表裡，方便門市核對後再送出修正。」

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
SELECT to_regnamespace('return_demo') IS NULL AS demo_removed;
```

淑芬說：「確認整個演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，return_demo 和裡面的資料表已經不在了。」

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

老周說：「七筆退貨中完成了三筆，共退回 4 份商品，其中 3 包茶包重新入庫。其餘四筆留待門市確認。」

淑芬說：「退貨、銷售累計、庫存和異動紀錄在同一句查詢裡一起變更，任何一步失敗就整筆不會寫入，庫存和紀錄才能對得上。」

阿哲說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十一篇終端機畫面：綜合演練五：門市退貨與庫存調整](/images/posts/pg-175-integrated-store-returns/terminal.png)
