---
title: "綜合演練十：茶葉禮盒的原料需求"
date: 2026-12-29T09:50:37+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "禮盒", "WITH RECURSIVE", "FIFO"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入茶葉禮盒訂單，用遞迴查詢展開多層配方並偵測循環，彙總原料需求後依訂單優先順序分配先進先出的庫存批次，再匯出缺料報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練九：門市營業額週報](/posts/pg-179-integrated-weekly-store-sales/)

# 綜合演練十：茶葉禮盒的原料需求

淑芬說：「收到三張茶葉禮盒訂單，禮盒裡面還有先包好的茶組，我想知道總共需要多少底層原料。」

阿哲說：「我們一層一層展開配方，確認沒有循環後，再依訂單優先順序分配庫存，同一種原料先用較早入庫的批次。」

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

## 第一階段：匯入禮盒訂單並建立配方

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用 domain 自訂欄位型別](/posts/pg-49-domain/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA gift_demo;
```

老周說：「建立獨立的 gift_demo 結構描述，準備計算茶葉禮盒需要的原料。」

```
CREATE SCHEMA
```

```
CREATE DOMAIN gift_demo.positive_qty AS integer
 CHECK (VALUE > 0);
```

淑芬說：「建立正整數的自訂型別，讓訂單和配方共用同一個數量規則。」

```
CREATE DOMAIN
```

```
CREATE TABLE gift_demo.orders (
 order_id text PRIMARY KEY,
 priority gift_demo.positive_qty NOT NULL,
 product text NOT NULL,
 qty gift_demo.positive_qty NOT NULL
);
```

阿哲說：「建立訂單表，priority 的數字越小，越優先分配。」

```
CREATE TABLE
```

```
\copy gift_demo.orders FROM '匯入/茶葉禮盒訂單.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入三張禮盒訂單。」

```
COPY 3
```

淑芬說：「匯入了 3 張訂單。」

```
SELECT * FROM gift_demo.orders ORDER BY priority;
```

阿哲說：「依優先順序查看訂單。」

```
 order_id | priority | product | qty 
----------+----------+---------+-----
 A2       |        1 | 大禮盒  |   3
 A1       |        2 | 小禮盒  |   4
 A3       |        3 | 小禮盒  |   2
(3 rows)
```

老周說：「A2 最先分配，其次是 A1，最後是 A3。」

```
CREATE TABLE gift_demo.bom (
 parent text NOT NULL,
 child text NOT NULL,
 qty gift_demo.positive_qty NOT NULL,
 PRIMARY KEY (parent,child)
);
```

淑芬說：「建立配方表，記錄每一層需要多少下一層的項目。」

```
CREATE TABLE
```

```
INSERT INTO gift_demo.bom VALUES
 ('大禮盒','茶組',2),
 ('大禮盒','外盒',1),
 ('小禮盒','茶組',1),
 ('小禮盒','外盒',1),
 ('小禮盒','緞帶',1),
 ('茶組','茶包',4),
 ('茶組','內袋',1);
```

阿哲說：「登錄配方。大禮盒裝兩組茶組，小禮盒裝一組茶組，每組茶組有四個茶包和一個內袋。」

```
INSERT 0 7
```

老周說：「加入了 7 筆配方。」

## 第二階段：展開多層配方並檢查循環

相關文章：[用遞迴的 WITH 一層一層往下找](/posts/pg-39-recursive/)、[把常看的查詢存成檢視](/posts/pg-10-view/)、[把文字接起來，再看長度和擷取](/posts/pg-18-string/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[把文字轉成數字，再轉成日期](/posts/pg-22-cast/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
CREATE VIEW gift_demo.tree AS
WITH RECURSIVE tree AS (
 SELECT order_id,product AS item,qty::integer AS qty,
   product AS path
 FROM gift_demo.orders
 UNION ALL
 SELECT t.order_id,b.child,t.qty*b.qty,
   t.path || ' > ' || b.child
 FROM tree AS t
 JOIN gift_demo.bom AS b ON b.parent=t.item
 WHERE NOT t.is_cycle
)
SEARCH DEPTH FIRST BY item SET tree_order
CYCLE item SET is_cycle USING cycle_path
SELECT order_id,item,qty,path,is_cycle,
 row_number() OVER (ORDER BY order_id,tree_order) AS tree_order
FROM tree;
```

淑芬說：「建立展開配方的檢視，起始數量轉成整數，每往下一層就把數量相乘。CYCLE 遇到重複項目會標記出來，讓查詢停止往下展開。」

```
CREATE VIEW
```

阿哲說：「SEARCH 保存深度優先的順序。這裡用 row_number 把這個順序轉成編號，方便存進檢視並在查詢時排序。」

```
SELECT path,qty,is_cycle
FROM gift_demo.tree
WHERE order_id='A2'
ORDER BY tree_order;
```

老周說：「先看優先的 A2 訂單，檢查大禮盒展開後的各層數量。」

```
         path         | qty | is_cycle 
----------------------+-----+----------
 大禮盒               |   3 | f
 大禮盒 > 外盒        |   3 | f
 大禮盒 > 茶組        |   6 | f
 大禮盒 > 茶組 > 內袋 |   6 | f
 大禮盒 > 茶組 > 茶包 |  24 | f
(5 rows)
```

淑芬說：「三個大禮盒需要六組茶組，每組茶組四個茶包，所以 A2 需要 24 個茶包。這張訂單展開的結果沒有循環。」

```
SAVEPOINT before_cycle;
```

阿哲說：「先設定儲存點，模擬有人登錄了一筆錯誤的配方。」

```
SAVEPOINT
```

```
INSERT INTO gift_demo.bom VALUES
 ('茶包','大禮盒',1);
```

老周說：「加入錯誤資料，把茶包的組成寫成大禮盒。」

```
INSERT 0 1
```

```
SELECT order_id,path,is_cycle
FROM gift_demo.tree
WHERE is_cycle
ORDER BY order_id;
```

淑芬說：「檢查所有訂單展開後有沒有循環。」

```
 order_id |                 path                 | is_cycle 
----------+--------------------------------------+----------
 A1       | 小禮盒 > 茶組 > 茶包 > 大禮盒 > 茶組 | t
 A2       | 大禮盒 > 茶組 > 茶包 > 大禮盒        | t
 A3       | 小禮盒 > 茶組 > 茶包 > 大禮盒 > 茶組 | t
(3 rows)
```

阿哲說：「三張訂單都偵測到循環。A1 走到茶組之後，又再次遇到茶組，查詢記下這個循環後就停止往下走。」

```
ROLLBACK TO SAVEPOINT before_cycle;
```

老周說：「這筆配方是錯的，退回儲存點，取消這筆錯誤資料。」

```
ROLLBACK
```

淑芬說：「錯誤的配方已經取消。」

```
SELECT count(*) FILTER (WHERE is_cycle) AS cycles
FROM gift_demo.tree;
```

阿哲說：「再次確認配方中已經沒有循環。」

```
 cycles 
--------
      0
(1 row)
```

老周說：「循環數量是 0，可以繼續計算原料需求。」

## 第三階段：彙總各訂單與全部原料需求

相關文章：[找出還沒有進貨的供應商](/posts/pg-28-exists/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[用 ORDER BY 照數量排](/posts/pg-03-order-by/)

```
CREATE TABLE gift_demo.needs AS
SELECT t.order_id,o.priority,t.item,
 sum(t.qty)::integer AS qty
FROM gift_demo.tree AS t
JOIN gift_demo.orders AS o USING (order_id)
WHERE NOT EXISTS (
 SELECT 1 FROM gift_demo.bom AS b
 WHERE b.parent=t.item
)
GROUP BY t.order_id,o.priority,t.item;
```

淑芬說：「只取最底層的原料，依訂單彙總需求，避免把中間的茶組和底層原料重複計算。」

```
SELECT 11
```

```
SELECT order_id,item,qty
FROM gift_demo.needs
ORDER BY priority,item;
```

阿哲說：「查看每張訂單需要的底層原料。」

```
 order_id | item | qty 
----------+------+-----
 A2       | 內袋 |   6
 A2       | 外盒 |   3
 A2       | 茶包 |  24
 A1       | 內袋 |   4
 A1       | 外盒 |   4
 A1       | 緞帶 |   4
 A1       | 茶包 |  16
 A3       | 內袋 |   2
 A3       | 外盒 |   2
 A3       | 緞帶 |   2
 A3       | 茶包 |   8
(11 rows)
```

老周說：「每張訂單的茶包和內袋都是經過茶組展開後的數量。」

```
SELECT item,sum(qty) AS gross_qty
FROM gift_demo.needs
GROUP BY item
ORDER BY item;
```

淑芬說：「合計全部訂單的原料需求，還沒有扣除現有庫存。」

```
 item | gross_qty 
------+-----------
 內袋 |        12
 外盒 |         9
 緞帶 |         6
 茶包 |        48
(4 rows)
```

阿哲說：「合計需要內袋 12 個、外盒 9 個、緞帶 6 條和茶包 48 個。」

## 第四階段：依訂單優先順序分配先進先出的批次

相關文章：[用 LOCK TABLE 鎖住資料表](/posts/pg-84-lock-table/)、[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)、[綜合演練九：門市營業額週報](/posts/pg-179-integrated-weekly-store-sales/)

```
CREATE TABLE gift_demo.lots (
 lot text PRIMARY KEY,
 item text NOT NULL,
 received date NOT NULL,
 qty integer NOT NULL CHECK (qty >= 0)
);
```

老周說：「建立分批庫存表，記錄每批原料的入庫日期。」

```
CREATE TABLE
```

```
INSERT INTO gift_demo.lots VALUES
 ('T2','茶包','2026-12-25',25),
 ('T1','茶包','2026-12-20',20),
 ('N1','內袋','2026-12-22',14),
 ('B1','外盒','2026-12-23',9);
```

淑芬說：「放入庫存批次。茶包故意先登錄較晚入庫的 T2，緞帶目前沒有庫存。」

```
INSERT 0 4
```

```
LOCK TABLE gift_demo.lots IN SHARE ROW EXCLUSIVE MODE;
```

阿哲說：「分配前鎖住演練用的庫存表，避免計算和扣減之間有其他交易修改庫存。」

```
LOCK TABLE
```

老周說：「鎖會持續到這個交易結束。其他交易仍可讀取這張表，但不能同時修改庫存。」

```
CREATE TABLE gift_demo.allocations AS
WITH demand AS (
 SELECT order_id,priority,item,qty,
 sum(qty) OVER (
  PARTITION BY item ORDER BY priority,order_id
  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
 ) AS end_qty
 FROM gift_demo.needs
), stock AS (
 SELECT lot,item,qty,
 sum(qty) OVER (
  PARTITION BY item ORDER BY received,lot
  ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
 ) AS end_qty
 FROM gift_demo.lots
), pairs AS (
 SELECT d.order_id,d.priority,d.item,s.lot,
 least(d.end_qty,s.end_qty)
 - greatest(d.end_qty-d.qty,s.end_qty-s.qty)
 AS qty
 FROM demand AS d
 JOIN stock AS s ON s.item=d.item
)
SELECT * FROM pairs WHERE qty>0;
```

淑芬說：「把訂單需求和庫存批次分別累計成數量區段：訂單依優先順序，庫存依入庫日期。兩者重疊的長度就是該訂單從該批次分配到的數量。」

```
SELECT 10
```

```
SELECT order_id,item,lot,qty
FROM gift_demo.allocations
ORDER BY priority,item,lot;
```

阿哲說：「查看分配結果。」

```
 order_id | item | lot | qty 
----------+------+-----+-----
 A2       | 內袋 | N1  |   6
 A2       | 外盒 | B1  |   3
 A2       | 茶包 | T1  |  20
 A2       | 茶包 | T2  |   4
 A1       | 內袋 | N1  |   4
 A1       | 外盒 | B1  |   4
 A1       | 茶包 | T2  |  16
 A3       | 內袋 | N1  |   2
 A3       | 外盒 | B1  |   2
 A3       | 茶包 | T2  |   5
(10 rows)
```

老周說：「A2 的 24 個茶包先從較早入庫的 T1 取 20 個，再從 T2 取 4 個。A1 取 T2 的 16 個，A3 只拿到剩下的 5 個。」

```
UPDATE gift_demo.lots AS l
SET qty=l.qty-a.used
FROM (
 SELECT lot,sum(qty)::integer AS used
 FROM gift_demo.allocations
 GROUP BY lot
) AS a
WHERE l.lot=a.lot
RETURNING l.lot,l.item,old.qty AS before_qty,
 new.qty AS after_qty;
```

淑芬說：「依分配數量扣減各批次庫存，並顯示扣減前後的數量。」

```
 lot | item | before_qty | after_qty 
-----+------+------------+-----------
 T2  | 茶包 |         25 |         0
 T1  | 茶包 |         20 |         0
 N1  | 內袋 |         14 |         2
 B1  | 外盒 |          9 |         0
(4 rows)

UPDATE 4
```

阿哲說：「四個批次都已扣減。茶包和外盒用完了，內袋還剩 2 個。」

## 第五階段：產生缺料報表

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[找出還沒填的空值](/posts/pg-17-null/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[把常看的查詢存成檢視](/posts/pg-10-view/)、[把同一組的品名接成一串](/posts/pg-27-string-agg/)、[綜合演練九：門市營業額週報](/posts/pg-179-integrated-weekly-store-sales/)

```
CREATE VIEW gift_demo.shortages AS
SELECT n.order_id,n.priority,n.item,
 n.qty AS required,
 coalesce(sum(a.qty),0)::integer AS allocated,
 (n.qty-coalesce(sum(a.qty),0))::integer AS shortage
FROM gift_demo.needs AS n
LEFT JOIN gift_demo.allocations AS a
 ON a.order_id=n.order_id AND a.item=n.item
GROUP BY n.order_id,n.priority,n.item,n.qty;
```

老周說：「以全部需求為準，連接分配結果。完全沒有庫存的原料，分配數量也要以零計算。」

```
CREATE VIEW
```

```
SELECT order_id,item,required,allocated,shortage
FROM gift_demo.shortages
WHERE shortage>0
ORDER BY priority,item;
```

淑芬說：「列出每張訂單缺少的原料。」

```
 order_id | item | required | allocated | shortage 
----------+------+----------+-----------+----------
 A1       | 緞帶 |        4 |         0 |        4
 A3       | 緞帶 |        2 |         0 |        2
 A3       | 茶包 |        8 |         5 |        3
(3 rows)
```

阿哲說：「A1 和 A3 都缺緞帶，因為緞帶完全沒有庫存。A3 還缺 3 個茶包。」

```
COPY (
 SELECT item,sum(shortage) AS shortage,
 string_agg(order_id,'/' ORDER BY priority) AS orders
 FROM gift_demo.shortages
 WHERE shortage>0
 GROUP BY item
 ORDER BY item
) TO STDOUT WITH (FORMAT csv, HEADER);
```

老周說：「依原料合計缺料數量，匯出給採購使用的 CSV。」

```
item,shortage,orders
緞帶,6,A1/A3
茶包,3,A3
```

淑芬說：「採購需要補 6 條緞帶和 3 個茶包，CSV 也列出了受影響的訂單。」

## 第六階段：退回交易並確認原有資料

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
SELECT to_regnamespace('gift_demo') IS NULL AS demo_removed;
```

淑芬說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，gift_demo 和裡面的資料都已經不在了。」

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

老周說：「最優先的 A2 已經分配到全部原料。採購還需要補 6 條緞帶和 3 個茶包，給 A1 和 A3 使用。」

淑芬說：「這次先檢查循環才計算需求，分配時同時處理了訂單優先順序和批次入庫順序。這次是部分分配，缺少的數量另外列在報表中。」

阿哲說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十六篇終端機畫面：綜合演練十：茶葉禮盒的原料需求](/images/posts/pg-180-integrated-gift-box-materials/terminal.png)
