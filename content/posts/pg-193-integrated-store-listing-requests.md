---
title: "綜合演練二十三：門市商品上架申請"
date: 2026-12-29T10:47:41+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "上架申請", "檢視", "觸發器"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "門市透過可更新的檢視送出和修改商品上架申請，營運人員透過合併檢視審核，核准後正式上架，並核對各門市的上架結果與狀態紀錄。演練結束後退回整個交易。"
---

上一篇：[綜合演練二十二：配送路線編碼整理](/posts/pg-192-integrated-delivery-route-codes/)

# 綜合演練二十三：門市商品上架申請

淑芬說：「門市想申請上架新茶品，我希望從送出申請、審核到正式上架都有清楚的流程，退回的商品也查得到原因。」

阿哲說：「這次用檢視當作門市和審核人員的操作入口，再用觸發器記錄每次狀態變更。這些檢視示範的是操作流程，這次沒有另外設定角色權限。」

老周說：「整個演練都在同一個交易中進行，結束時退回交易。」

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

## 第一階段：建立商品資料與狀態紀錄

相關文章：[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[用觸發器的轉移資料表記錄整句變更](/posts/pg-137-transition-tables/)

```
BEGIN;
```

阿哲說：「開始一個交易，門市上架申請的演練最後會全部退回。」

```
BEGIN
```

```
CREATE SCHEMA lr;
```

```
CREATE SCHEMA
```

老周說：「建立這次上架申請用的 lr 結構描述。」

```
CREATE TABLE lr.catalog (
 sku text PRIMARY KEY,
 name text NOT NULL,
 cost integer NOT NULL CHECK (cost > 0),
 available boolean NOT NULL
);
```

```
CREATE TABLE
```

```
INSERT INTO lr.catalog VALUES
 ('P01','阿里山烏龍茶',180,true),
 ('P02','日月潭紅茶',150,true),
 ('P03','桂花烏龍',200,true),
 ('P04','夏季冷萃茶',90,false);
```

淑芬說：「加入四款茶品和每包成本，單位是元。夏季冷萃茶目前停供。」

```
INSERT 0 4
```

```
CREATE TABLE lr.stores (
 store text PRIMARY KEY,
 name text NOT NULL
);
```

```
CREATE TABLE
```

```
INSERT INTO lr.stores VALUES
 ('T01','台北車站店'),
 ('C01','台中車站店');
```

```
INSERT 0 2
```

```
CREATE TABLE lr.requests (
 id integer PRIMARY KEY,
 store text NOT NULL REFERENCES lr.stores,
 sku text NOT NULL REFERENCES lr.catalog,
 price integer NOT NULL CHECK (price > 0),
 qty integer NOT NULL CHECK (qty > 0),
 status text NOT NULL DEFAULT '待審'
   CHECK (status IN
    ('待審','已核准','已退回','已上架')),
 note text NOT NULL DEFAULT ''
);
```

阿哲說：「申請表記錄門市、商品、售價、數量和處理狀態，新申請預設為待審。」

```
CREATE TABLE
```

```
CREATE TABLE lr.history (
 history_id integer GENERATED ALWAYS AS IDENTITY
   PRIMARY KEY,
 request_id integer NOT NULL,
 before_status text,
 after_status text NOT NULL
);
```

老周說：「建立狀態紀錄，保存每筆申請的處理過程。」

```
CREATE TABLE
```

```
CREATE FUNCTION lr.log_status() RETURNS trigger
LANGUAGE plpgsql AS '
BEGIN
 IF TG_OP = ''INSERT'' THEN
   INSERT INTO lr.history
     (request_id,before_status,after_status)
   SELECT n.id,NULL,n.status
   FROM new_rows AS n ORDER BY n.id;
 ELSIF TG_OP = ''UPDATE'' THEN
   INSERT INTO lr.history
     (request_id,before_status,after_status)
   SELECT n.id,o.status,n.status
   FROM new_rows AS n
   JOIN old_rows AS o ON o.id=n.id
   WHERE o.status IS DISTINCT FROM n.status
   ORDER BY n.id;
 ELSE
   INSERT INTO lr.history
     (request_id,before_status,after_status)
   SELECT o.id,o.status,''已取消''
   FROM old_rows AS o ORDER BY o.id;
 END IF;
 RETURN NULL;
END;';
```

淑芬說：「這是整句執行後才觸發的函式，會記錄新增申請、狀態變更和取消申請。」

```
CREATE FUNCTION
```

```
CREATE TRIGGER requests_insert_log
AFTER INSERT ON lr.requests
REFERENCING NEW TABLE AS new_rows
FOR EACH STATEMENT
EXECUTE FUNCTION lr.log_status();
```

```
CREATE TRIGGER
```

```
CREATE TRIGGER requests_update_log
AFTER UPDATE ON lr.requests
REFERENCING OLD TABLE AS old_rows
 NEW TABLE AS new_rows
FOR EACH STATEMENT
EXECUTE FUNCTION lr.log_status();
```

```
CREATE TRIGGER
```

```
CREATE TRIGGER requests_delete_log
AFTER DELETE ON lr.requests
REFERENCING OLD TABLE AS old_rows
FOR EACH STATEMENT
EXECUTE FUNCTION lr.log_status();
```

```
CREATE TRIGGER
```

阿哲說：「新增、修改和刪除申請時，都會由對應的觸發器記錄狀態。」

## 第二階段：門市透過檢視送出與修改申請

相關文章：[用 WITH CHECK OPTION 限制透過檢視寫入的資料](/posts/pg-127-view-check-option/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[在交易裡刪掉資料，再撤回](/posts/pg-14-delete/)

```
CREATE VIEW lr.store_requests AS
SELECT id,store,sku,price,qty,status
FROM lr.requests
WHERE status='待審'
WITH CHECK OPTION;
```

老周說：「建立門市送出申請用的檢視。WITH CHECK OPTION 讓透過這個檢視寫入的資料只能是待審。」

```
CREATE VIEW
```

```
INSERT INTO lr.store_requests
 (id,store,sku,price,qty)
VALUES
 (1,'T01','P01',170,12),
 (2,'T01','P02',260,10),
 (3,'C01','P03',340,8),
 (4,'C01','P04',150,6),
 (5,'C01','P01',320,10)
RETURNING id,store,sku,status;
```

淑芬說：「兩家門市一起送出五筆申請。」

```
 id | store | sku | status 
----+-------+-----+--------
  1 | T01   | P01 | 待審
  2 | T01   | P02 | 待審
  3 | C01   | P03 | 待審
  4 | C01   | P04 | 待審
  5 | C01   | P01 | 待審
(5 rows)

INSERT 0 5
```

阿哲說：「五筆申請都送出了，狀態全部是待審。」

```
SAVEPOINT before_direct_approval;
```

老周說：「先記一個位置，試試看門市能否透過這個檢視直接核准申請。」

```
SAVEPOINT
```

```
UPDATE lr.store_requests
SET status='已核准'
WHERE id=1;
```

```
ERROR:  new row violates check option for view "store_requests"
DETAIL:  Failing row contains (1, T01, P01, 170, 12, 已核准, ).
```

淑芬說：「這次修改被檢視的 CHECK OPTION 擋下了，門市不能透過這個檢視把申請改成已核准。」

```
ROLLBACK TO SAVEPOINT before_direct_approval;
```

阿哲說：「退回到剛才的位置，保留前面送出的申請。」

```
ROLLBACK
```

```
UPDATE lr.store_requests
SET price=300
WHERE id=1
RETURNING id,old.price AS before_price,
 new.price AS after_price;
```

老周說：「門市發現第 1 筆的售價 170 元低於成本 180 元，趁待審時改成 300 元。」

```
 id | before_price | after_price 
----+--------------+-------------
  1 |          170 |         300
(1 row)

UPDATE 1
```

淑芬說：「第 1 筆售價從 170 元改成 300 元，修改前後的價格同時顯示出來。」

```
DELETE FROM lr.store_requests
WHERE id=5
RETURNING old.id,old.store,old.sku;
```

阿哲說：「台中車站店取消第 5 筆申請，因為店內還有阿里山烏龍茶的庫存。」

```
 id | store | sku 
----+-------+-----
  5 | C01   | P01
(1 row)

DELETE 1
```

老周說：「已取消第 5 筆台中車站店的申請，剩下四筆等待審核。」

## 第三階段：透過合併檢視審核申請

相關文章：[用 INSTEAD OF 觸發器寫入合併兩張表的檢視](/posts/pg-132-instead-of-trigger/)、[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)

```
CREATE VIEW lr.review AS
SELECT r.id,s.name AS store,c.name AS item,
 c.cost,c.available,r.price,r.qty,
 r.status,r.note
FROM lr.requests AS r
JOIN lr.stores AS s ON s.store=r.store
JOIN lr.catalog AS c ON c.sku=r.sku;
```

淑芬說：「建立審核用的檢視，把申請、門市和商品資料合在一起，讓審核人員看到成本和供貨狀態。」

```
CREATE VIEW
```

```
SELECT id,store,item,cost,available,
 price,price-cost AS margin
FROM lr.review
ORDER BY id;
```

阿哲說：「查看待審申請的每包差額。」

```
 id |   store    |     item     | cost | available | price | margin 
----+------------+--------------+------+-----------+-------+--------
  1 | 台北車站店 | 阿里山烏龍茶 |  180 | t         |   300 |    120
  2 | 台北車站店 | 日月潭紅茶   |  150 | t         |   260 |    110
  3 | 台中車站店 | 桂花烏龍     |  200 | t         |   340 |    140
  4 | 台中車站店 | 夏季冷萃茶   |   90 | f         |   150 |     60
(4 rows)
```

老周說：「四筆申請的售價都高於成本，但第 4 筆夏季冷萃茶的 available 是 f，表示目前停供。」

```
CREATE FUNCTION lr.review_write() RETURNS trigger
LANGUAGE plpgsql AS '
BEGIN
 IF OLD.status <> ''待審'' THEN
   RAISE EXCEPTION ''申請 % 已審核'',OLD.id;
 END IF;
 IF NEW.status NOT IN (''已核准'',''已退回'') THEN
   RAISE EXCEPTION ''審核結果須為已核准或已退回'';
 END IF;
 IF (NEW.id,NEW.store,NEW.item,NEW.cost,
     NEW.available,NEW.price,NEW.qty)
    IS DISTINCT FROM
    (OLD.id,OLD.store,OLD.item,OLD.cost,
     OLD.available,OLD.price,OLD.qty) THEN
   RAISE EXCEPTION ''審核只能修改結果和說明'';
 END IF;
 IF NEW.status=''已核准'' AND
    (NOT OLD.available OR OLD.price<OLD.cost) THEN
   RAISE EXCEPTION ''商品停供或售價低於成本，不能核准'';
 END IF;
 IF NEW.status=''已退回'' AND btrim(NEW.note)='''' THEN
   RAISE EXCEPTION ''退回時須填寫原因'';
 END IF;
 UPDATE lr.requests
 SET status=NEW.status,note=NEW.note
 WHERE id=OLD.id;
 RETURN NEW;
END;';
```

淑芬說：「這個函式只處理待審申請的審核結果和說明。停供或售價低於成本的商品不能核准，退回時要寫原因。」

```
CREATE FUNCTION
```

```
CREATE TRIGGER review_update
INSTEAD OF UPDATE ON lr.review
FOR EACH ROW
EXECUTE FUNCTION lr.review_write();
```

阿哲說：「合併多張表的檢視不能直接更新，INSTEAD OF 觸發器把審核結果寫回申請表。」

```
CREATE TRIGGER
```

```
UPDATE lr.review
SET status='已核准',note='同意上架'
WHERE id IN (1,2,3)
RETURNING id,item,old.status AS before_status,
 new.status AS after_status;
```

老周說：「審核人員一次核准前三筆申請。」

```
 id |     item     | before_status | after_status 
----+--------------+---------------+--------------
  1 | 阿里山烏龍茶 | 待審          | 已核准
  2 | 日月潭紅茶   | 待審          | 已核准
  3 | 桂花烏龍     | 待審          | 已核准
(3 rows)

UPDATE 3
```

淑芬說：「前三筆都從待審變成已核准。」

```
SAVEPOINT before_unavailable;
```

阿哲說：「記一個位置，再測試停供商品能不能核准。」

```
SAVEPOINT
```

```
UPDATE lr.review
SET status='已核准',note='同意上架'
WHERE id=4;
```

老周說：「試著核准第 4 筆停供的夏季冷萃茶。」

```
ERROR:  商品停供或售價低於成本，不能核准
CONTEXT:  PL/pgSQL function lr.review_write() line 18 at RAISE
```

淑芬說：「第 4 筆因為商品停供，核准被觸發器擋下。」

```
ROLLBACK TO SAVEPOINT before_unavailable;
```

阿哲說：「把剛才失敗的審核退回。」

```
ROLLBACK
```

老周說：「退回到這次審核前的位置，前三筆已核准的結果還在。」

```
UPDATE lr.review
SET status='已退回',note='商品停供，暫停上架'
WHERE id=4
RETURNING id,item,status,note;
```

淑芬說：「第 4 筆改為退回，並寫下停供的原因。」

```
 id |    item    | status |        note        
----+------------+--------+--------------------
  4 | 夏季冷萃茶 | 已退回 | 商品停供，暫停上架
(1 row)

UPDATE 1
```

阿哲說：「第 4 筆已退回，原因是商品停供，暫停上架。」

下面是實際在終端機跑過的畫面，第一部分是門市送出上架申請和審核申請。

![第二百零九篇終端機畫面：綜合演練二十三：門市商品上架申請（第一至第三階段）](/images/posts/pg-193-integrated-store-listing-requests/terminal-1.png)

## 第四階段：將核准商品正式上架

相關文章：[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)

```
CREATE TABLE lr.shelf (
 store text NOT NULL REFERENCES lr.stores,
 sku text NOT NULL REFERENCES lr.catalog,
 price integer NOT NULL CHECK (price>0),
 qty integer NOT NULL CHECK (qty>0),
 request_id integer NOT NULL UNIQUE
   REFERENCES lr.requests,
 PRIMARY KEY (store,sku)
);
```

老周說：「建立門市上架商品表，保留對應的申請編號。」

```
CREATE TABLE
```

```
WITH launched AS (
 INSERT INTO lr.shelf
   (store,sku,price,qty,request_id)
 SELECT store,sku,price,qty,id
 FROM lr.requests
 WHERE status='已核准'
 RETURNING request_id
)
UPDATE lr.requests AS r
SET status='已上架'
FROM launched AS l
WHERE r.id=l.request_id
RETURNING r.id,old.status AS before_status,
 new.status AS after_status;
```

淑芬說：「把已核准的商品寫入上架商品表，同時把對應申請改成已上架。這兩件事寫在同一句中，任何一處失敗都會整句取消。」

```
 id | before_status | after_status 
----+---------------+--------------
  1 | 已核准        | 已上架
  2 | 已核准        | 已上架
  3 | 已核准        | 已上架
(3 rows)

UPDATE 3
```

阿哲說：「三筆已核准的申請都變成已上架。」

```
SELECT store,item,price,qty
FROM lr.review
WHERE status='已上架'
ORDER BY id;
```

老周說：「從審核檢視查看已上架的商品。」

```
   store    |     item     | price | qty 
------------+--------------+-------+-----
 台北車站店 | 阿里山烏龍茶 |   300 |  12
 台北車站店 | 日月潭紅茶   |   260 |  10
 台中車站店 | 桂花烏龍     |   340 |   8
(3 rows)
```

淑芬說：「台北車站店上架兩款，台中車站店上架一款。被退回的夏季冷萃茶沒有上架。」

```
SELECT count(*) AS pending
FROM lr.store_requests;
```

阿哲說：「確認門市的待審清單是否還有資料。」

```
 pending 
---------
       0
(1 row)
```

老周說：「待審清單是 0 筆，已處理的申請不會再出現在門市的待審檢視中。」

## 第五階段：彙總上架結果並核對紀錄

相關文章：[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[把同一組的品名接成一串](/posts/pg-27-string-agg/)、[用觸發器的轉移資料表記錄整句變更](/posts/pg-137-transition-tables/)

```
SELECT s.name AS store,
 count(r.id) AS requests,
 count(r.id) FILTER
   (WHERE r.status='已上架') AS launched,
 count(r.id) FILTER
   (WHERE r.status='已退回') AS returned
FROM lr.stores AS s
LEFT JOIN lr.requests AS r ON r.store=s.store
GROUP BY s.store,s.name
ORDER BY s.store;
```

淑芬說：「依門市統計保留下來的申請、已上架和已退回的筆數。」

```
   store    | requests | launched | returned 
------------+----------+----------+----------
 台中車站店 |        2 |        1 |        1
 台北車站店 |        2 |        2 |        0
(2 rows)
```

阿哲說：「台中車站店有兩筆申請，一筆上架、一筆退回；台北車站店的兩筆都已上架。門市自己取消的那一筆不在申請表中。」

```
SELECT r.id,c.name AS item,
 string_agg(h.after_status,' → '
   ORDER BY h.history_id) AS progress
FROM lr.requests AS r
JOIN lr.catalog AS c ON c.sku=r.sku
JOIN lr.history AS h ON h.request_id=r.id
GROUP BY r.id,c.name
ORDER BY r.id;
```

老周說：「依狀態紀錄查看每筆申請的處理順序。」

```
 id |     item     |        progress        
----+--------------+------------------------
  1 | 阿里山烏龍茶 | 待審 → 已核准 → 已上架
  2 | 日月潭紅茶   | 待審 → 已核准 → 已上架
  3 | 桂花烏龍     | 待審 → 已核准 → 已上架
  4 | 夏季冷萃茶   | 待審 → 已退回
(4 rows)
```

淑芬說：「三筆上架商品都經過待審、已核准、已上架。第 1 筆先前只修改售價，沒有產生額外的狀態紀錄。」

```
SELECT history_id,request_id,after_status
FROM lr.history
WHERE request_id=5;
```

阿哲說：「第 5 筆已由門市取消，查看它留下的紀錄。」

```
 history_id | request_id | after_status 
------------+------------+--------------
          5 |          5 | 待審
          6 |          5 | 已取消
(2 rows)
```

老周說：「第 5 筆雖然已從申請表刪除，狀態紀錄仍保留送出待審和後來取消的過程。」

```
SELECT
 (SELECT count(*) FROM lr.requests
  WHERE status='已上架') AS launched_requests,
 (SELECT count(*) FROM lr.shelf) AS shelf_items,
 (SELECT sum(price*qty) FROM lr.shelf)
   AS retail_amount,
 (SELECT sum((h.price-c.cost)*h.qty)
  FROM lr.shelf AS h
  JOIN lr.catalog AS c ON c.sku=h.sku)
   AS expected_margin;
```

淑芬說：「核對上架申請和上架商品的筆數，並計算這批商品全部售出時的金額與毛利，單位是元。」

```
 launched_requests | shelf_items | retail_amount | expected_margin 
-------------------+-------------+---------------+-----------------
                 3 |           3 |          8920 |            3660
(1 row)
```

阿哲說：「已上架的申請和上架商品都是三筆。這批商品全部售出可得到 8920 元，扣除成本後的毛利是 3660 元。」

## 第六階段：退回演練並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

老周說：「演練結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('lr') IS NULL AS demo_removed;
```

阿哲說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，lr 已經移除。」

```
\dt
```

淑芬說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只有 purchase 和 vendor。」

```
\di
```

老周說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

阿哲說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

淑芬說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

老周說：「看一下進貨。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

阿哲說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

## 演練回顧

淑芬說：「門市待審檢視只接受待審申請，審核檢視集中顯示成本和供貨狀態，審核規則則由觸發器處理。」

阿哲說：「三款門市商品已上架，一筆因停供退回，一筆由門市取消，每筆都能從狀態紀錄查到處理過程。」

老周說：「今天的演練資料已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是商品正式上架、彙總結果和退回演練。

![第二百零九篇終端機畫面：綜合演練二十三：門市商品上架申請（第四至第六階段）](/images/posts/pg-193-integrated-store-listing-requests/terminal-2.png)
