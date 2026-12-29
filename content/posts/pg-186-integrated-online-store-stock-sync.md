---
title: "綜合演練十六：門市與線上庫存同步"
date: 2026-12-29T10:14:57+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "庫存", "ON CONFLICT", "UPDATE", "REPEATABLE READ"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入線上訂單、門市銷售和補貨事件，略過重複事件，只在庫存足夠時扣減，示範兩個連線爭售最後庫存，再比對異動紀錄與目前庫存。演練結束後移除演練資料，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十五：門市員工排班與代班](/posts/pg-185-integrated-store-shift-scheduling/)

# 綜合演練十六：門市與線上庫存同步

淑芬說：「線上訂單和門市銷售共用同一批庫存，有時同一個事件還會重複送達，我們要避免庫存重複扣減或賣超過。」

阿哲說：「我們先用事件編號排除重複資料，再把檢查庫存和扣減放在同一個更新指令中。」

老周說：「為了讓兩個連線看到相同資料，準備好的演練資料會先提交，最後再刪除整個演練用的結構描述。」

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

阿哲說：「開始一個交易，建立庫存同步演練的資料。」

```
BEGIN
```

## 第一階段：匯入多個來源的庫存異動

相關文章：[用 schema 把資料表分開放](/posts/pg-43-schema/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)

```
CREATE SCHEMA sync_demo;
```

老周說：「建立獨立的 sync_demo 結構描述，整理線上訂單、門市銷售和補貨。」

```
CREATE SCHEMA
```

```
CREATE TABLE sync_demo.stock (
 item text PRIMARY KEY,
 opening integer NOT NULL CHECK (opening>=0),
 qty integer NOT NULL CHECK (qty>=0)
);
```

淑芬說：「建立共用庫存表，保存期初庫存和目前庫存。」

```
CREATE TABLE
```

```
INSERT INTO sync_demo.stock VALUES
 ('烏龍茶',5,5),('綠茶',2,2),('紅茶',3,3);
```

阿哲說：「放入三種茶的期初庫存。」

```
INSERT 0 3
```

```
CREATE TABLE sync_demo.incoming (
 event_id text NOT NULL,
 source text NOT NULL,
 item text NOT NULL,
 delta integer NOT NULL CHECK (delta!=0)
);
```

老周說：「建立匯入表，正數表示補貨，負數表示售出。」

```
CREATE TABLE
```

```
\copy sync_demo.incoming FROM '匯入/線上庫存異動.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入線上訂單的庫存異動。」

```
COPY 3
```

阿哲說：「匯入了 3 筆線上異動。」

```
\copy sync_demo.incoming FROM '匯入/門市庫存異動.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入門市銷售的庫存異動。」

```
COPY 4
```

淑芬說：「匯入了 4 筆，其中一筆是重複轉送的 W01。」

```
\copy sync_demo.incoming FROM '匯入/補貨庫存異動.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入補貨的庫存異動。」

```
COPY 1
```

老周說：「匯入了 1 筆補貨。」

## 第二階段：去除重複事件並套用補貨

相關文章：[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)

```
CREATE TABLE sync_demo.events (
 event_id text PRIMARY KEY,
 source text NOT NULL,
 item text NOT NULL REFERENCES sync_demo.stock(item),
 delta integer NOT NULL CHECK (delta!=0),
 status text NOT NULL DEFAULT '待處理'
   CHECK (status IN ('待處理','已套用','已拒絕'))
);
```

淑芬說：「建立正式異動紀錄，每種事件編號只能保存一次。」

```
CREATE TABLE
```

```
INSERT INTO sync_demo.events(event_id,source,item,delta)
SELECT event_id,source,item,delta
FROM sync_demo.incoming
ON CONFLICT (event_id) DO NOTHING
RETURNING event_id;
```

阿哲說：「轉入正式異動紀錄，相同事件編號就略過。」

```
 event_id 
----------
 W01
 W02
 W03
 S01
 S02
 S03
 R01
(7 rows)

INSERT 0 7
```

老周說：「保存了 7 個不同的事件，重複的 W01 沒有再次寫入。」

```
COMMIT;
```

淑芬說：「提交庫存和異動紀錄，稍後讓兩個連線共用。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
INSERT INTO sync_demo.events(event_id,source,item,delta)
SELECT event_id,source,item,delta
FROM sync_demo.incoming
ON CONFLICT (event_id) DO NOTHING
RETURNING event_id;
```

老周說：「再轉入一次匯入表，模擬事件重複送達。」

```
 event_id 
----------
(0 rows)

INSERT 0 0
```

淑芬說：「結果是 0 列，沒有新增事件。」

```
BEGIN;
```

阿哲說：「開始處理補貨。」

```
BEGIN
```

```
WITH restock AS (
 SELECT item,sum(delta)::integer AS delta
 FROM sync_demo.events
 WHERE status='待處理' AND delta>0
 GROUP BY item
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+r.delta
 FROM restock AS r
 WHERE s.item=r.item
 RETURNING s.item,s.qty
)
UPDATE sync_demo.events AS e
SET status='已套用'
FROM changed AS c
WHERE e.item=c.item AND e.status='待處理' AND e.delta>0
RETURNING e.event_id,e.item,e.status,c.qty;
```

老周說：「依商品合計待處理的補貨，增加庫存，並在同一句中把事件標成已套用。」

```
 event_id |  item  | status | qty 
----------+--------+--------+-----
 R01      | 烏龍茶 | 已套用 |   9
(1 row)

UPDATE 1
```

```
COMMIT;
```

淑芬說：「提交補貨結果。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

## 第三階段：只在庫存足夠時扣減

相關文章：[替數量加上不能是負數的規則](/posts/pg-23-check/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)

```
BEGIN;
```

老周說：「開始處理第一筆線上銷售。」

```
BEGIN
```

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='W01' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

淑芬說：「處理 W01：扣減烏龍茶 2 包，條件是扣減後庫存不能小於零。」

```
 event_id | status | qty_after |   time   
----------+--------+-----------+----------
 W01      | 已套用 |         7 | 10:14:14
(1 row)

UPDATE 1
```

阿哲說：「W01 已套用，烏龍茶剩 7 包。」

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='S03' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

老周說：「處理 S03：門市想售出 20 包烏龍茶。」

```
 event_id | status | qty_after |   time   
----------+--------+-----------+----------
 S03      | 已拒絕 |           | 10:14:14
(1 row)

UPDATE 1
```

淑芬說：「庫存不足，S03 被拒絕，沒有扣減庫存。」

```
COMMIT;
```

阿哲說：「提交這兩筆銷售的處理結果。」

```
COMMIT
```

老周說：「回覆 COMMIT。」

## 第四階段：兩個連線爭售最後的綠茶

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[綜合演練十五：門市員工排班與代班](/posts/pg-185-integrated-store-shift-scheduling/)

```
BEGIN;
```

淑芬說：「連線 A 開始處理線上訂單 W02。」

```
BEGIN
```

```
SELECT item,qty,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM sync_demo.stock
WHERE item='綠茶';
```

阿哲說：「連線 A 讀取綠茶庫存。」

```
 item | qty |   time   
------+-----+----------
 綠茶 |   2 | 10:14:16
(1 row)
```

老周說：「綠茶還有 2 包。」

```
^Z
```

淑芬說：「暫停連線 A。」

```
[1]+  Stopped                 psql -d island_light
```

```
psql -d island_light
```

阿哲說：「開啟連線 B，處理門市銷售。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
BEGIN;
```

老周說：「連線 B 開始處理門市銷售 S01。」

```
BEGIN
```

```
SELECT item,qty,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM sync_demo.stock
WHERE item='綠茶';
```

淑芬說：「連線 B 也讀取綠茶庫存。」

```
 item | qty |   time   
------+-----+----------
 綠茶 |   2 | 10:14:17
(1 row)
```

阿哲說：「連線 B 讀到的綠茶同樣是 2 包。」

```
^Z
```

老周說：「暫停連線 B。」

```
[2]+  Stopped                 psql -d island_light
```

```
fg %1
```

淑芬說：「回到連線 A。」

```
psql -d island_light
```

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='W02' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

阿哲說：「連線 A 嘗試售出最後 2 包綠茶。」

```
 event_id | status | qty_after |   time   
----------+--------+-----------+----------
 W02      | 已套用 |         0 | 10:14:19
(1 row)

UPDATE 1
```

老周說：「連線 A 成功售出，綠茶剩 0 包。」

```
COMMIT;
```

淑芬說：「連線 A 提交銷售。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
^Z
```

老周說：「暫停連線 A。」

```
[1]+  Stopped                 psql -d island_light
```

```
fg %2
```

淑芬說：「回到連線 B。」

```
psql -d island_light
```

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='S01' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

阿哲說：「連線 B 也嘗試售出這 2 包綠茶，扣減時再次檢查目前庫存。」

```
 event_id | status | qty_after |   time   
----------+--------+-----------+----------
 S01      | 已拒絕 |           | 10:14:22
(1 row)

UPDATE 1
```

老周說：「S01 已記錄為拒絕，沒有扣減庫存。」

```
COMMIT;
```

淑芬說：「連線 B 提交拒絕結果。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

## 第五階段：比較先讀取再寫回的做法

相關文章：[用交易隔離層級看同時進行的交易看到什麼](/posts/pg-83-isolation/)、[用 SERIALIZABLE 看交易互相衝突](/posts/pg-90-serializable/)

```
BEGIN ISOLATION LEVEL REPEATABLE READ;
```

老周說：「改用另一種示範：連線 B 以 REPEATABLE READ 先讀取紅茶庫存，稍後再用讀到的舊數值計算並寫回。」

```
BEGIN
```

```
SELECT item,qty,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM sync_demo.stock
WHERE item='紅茶';
```

淑芬說：「連線 B 讀取紅茶庫存。」

```
 item | qty |   time   
------+-----+----------
 紅茶 |   3 | 10:14:23
(1 row)
```

阿哲說：「連線 B 讀到紅茶 3 包。」

```
^Z
```

老周說：「暫停連線 B。」

```
[2]+  Stopped                 psql -d island_light
```

```
fg %1
```

淑芬說：「回到連線 A。」

```
psql -d island_light
```

```
BEGIN ISOLATION LEVEL REPEATABLE READ;
```

阿哲說：「連線 A 也以相同隔離層級開始交易。」

```
BEGIN
```

```
SELECT item,qty,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM sync_demo.stock
WHERE item='紅茶';
```

老周說：「連線 A 讀取紅茶庫存。」

```
 item | qty |   time   
------+-----+----------
 紅茶 |   3 | 10:14:25
(1 row)
```

淑芬說：「連線 A 也讀到紅茶 3 包。」

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='W03' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

阿哲說：「連線 A 用安全的條件式更新售出 2 包紅茶。」

```
 event_id | status | qty_after |   time   
----------+--------+-----------+----------
 W03      | 已套用 |         1 | 10:14:26
(1 row)

UPDATE 1
```

老周說：「連線 A 成功，紅茶剩 1 包。」

```
COMMIT;
```

淑芬說：「連線 A 提交紅茶銷售。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
^Z
```

老周說：「暫停連線 A。」

```
[1]+  Stopped                 psql -d island_light
```

```
fg %2
```

淑芬說：「回到連線 B。」

```
psql -d island_light
```

```
UPDATE sync_demo.stock
SET qty=3-2
WHERE item='紅茶'
RETURNING item,qty;
```

阿哲說：「連線 B 示範舊式做法，直接用先前讀到的 3 包減去 2 包寫回。」

```
ERROR:  could not serialize access due to concurrent update
```

老周說：「資料庫回報 could not serialize access due to concurrent update，因為連線 A 已經修改過這筆庫存。」

```
ROLLBACK;
```

淑芬說：「連線 B 的交易發生錯誤，整個退回。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK，S02 仍是待處理。」

```
BEGIN;
```

老周說：「連線 B 開始新交易，改用條件式更新重試 S02。」

```
BEGIN
```

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='S02' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

淑芬說：「重新以目前庫存處理 S02。」

```
 event_id | status | qty_after |   time   
----------+--------+-----------+----------
 S02      | 已拒絕 |           | 10:14:29
(1 row)

UPDATE 1
```

阿哲說：「紅茶只剩 1 包，S02 需要 2 包，因此被拒絕。」

```
WITH e AS (
 SELECT event_id,item,delta
 FROM sync_demo.events
 WHERE event_id='W02' AND status='待處理'
 FOR UPDATE
), changed AS (
 UPDATE sync_demo.stock AS s
 SET qty=s.qty+e.delta
 FROM e
 WHERE s.item=e.item AND s.qty+e.delta>=0
 RETURNING s.qty
)
UPDATE sync_demo.events AS v
SET status=CASE WHEN EXISTS (SELECT 1 FROM changed)
                THEN '已套用' ELSE '已拒絕' END
FROM e
WHERE v.event_id=e.event_id
RETURNING v.event_id,v.status,
 (SELECT qty FROM changed) AS qty_after,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

老周說：「再送一次已處理的 W02，確認不會重複扣庫存。」

```
 event_id | status | qty_after | time 
----------+--------+-----------+------
(0 rows)

UPDATE 0
```

淑芬說：「結果是 0 列，W02 已經處理過。」

```
COMMIT;
```

阿哲說：「提交連線 B 的處理結果。」

```
COMMIT
```

老周說：「回覆 COMMIT。」

```
\q
```

淑芬說：「關閉連線 B。」

```
fg %1
```

阿哲說：「回到連線 A。」

```
psql -d island_light
```

## 第六階段：比對異動紀錄與目前庫存

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[把常看的查詢存成檢視](/posts/pg-10-view/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)

```
CREATE VIEW sync_demo.differences AS
SELECT s.item,s.opening,
 coalesce(sum(e.delta) FILTER (
   WHERE e.status='已套用'),0)::integer AS applied,
 s.opening+coalesce(sum(e.delta) FILTER (
   WHERE e.status='已套用'),0)::integer AS expected,
 s.qty AS actual,
 s.qty-(s.opening+coalesce(sum(e.delta) FILTER (
   WHERE e.status='已套用'),0))::integer AS diff
FROM sync_demo.stock AS s
LEFT JOIN sync_demo.events AS e ON e.item=s.item
GROUP BY s.item,s.opening,s.qty;
```

老周說：「建立差異報表，將期初庫存加上所有已套用的異動，再和目前庫存比較。」

```
CREATE VIEW
```

```
SELECT * FROM sync_demo.differences
ORDER BY item;
```

淑芬說：「查看三種茶的差異。」

```
  item  | opening | applied | expected | actual | diff 
--------+---------+---------+----------+--------+------
 烏龍茶 |       5 |       2 |        7 |      7 |    0
 紅茶   |       3 |      -2 |        1 |      1 |    0
 綠茶   |       2 |      -2 |        0 |      0 |    0
(3 rows)
```

阿哲說：「三種茶的差異都是 0。」

```
BEGIN;
```

老周說：「開始一個交易，模擬有人沒有留下異動紀錄就修改庫存。」

```
BEGIN
```

```
UPDATE sync_demo.stock
SET qty=qty+1
WHERE item='綠茶'
RETURNING item,qty;
```

淑芬說：「將綠茶庫存直接加 1。」

```
 item | qty 
------+-----
 綠茶 |   1
(1 row)

UPDATE 1
```

阿哲說：「綠茶變成 1 包，但沒有對應的異動事件。」

```
SELECT item,expected,actual,diff
FROM sync_demo.differences
WHERE diff!=0
ORDER BY item;
```

老周說：「只列出有差異的商品。」

```
 item | expected | actual | diff 
------+----------+--------+------
 綠茶 |        0 |      1 |    1
(1 row)
```

淑芬說：「綠茶應有 0 包，實際是 1 包，差異為 1。」

```
UPDATE sync_demo.stock AS s
SET qty=d.expected
FROM sync_demo.differences AS d
WHERE s.item=d.item AND d.diff!=0
RETURNING s.item,old.qty AS before_qty,
 new.qty AS after_qty;
```

阿哲說：「確認應以異動紀錄為準後，修正有差異的庫存。」

```
 item | before_qty | after_qty 
------+------------+-----------
 綠茶 |          1 |         0
(1 row)

UPDATE 1
```

老周說：「綠茶已從 1 包修正為 0 包。」

```
COMMIT;
```

淑芬說：「提交修正結果。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

## 第七階段：匯出報表並移除演練資料

相關文章：[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[綜合演練十五：門市員工排班與代班](/posts/pg-185-integrated-store-shift-scheduling/)

```
COPY (
 SELECT item,opening,applied,actual,diff
 FROM sync_demo.differences
 ORDER BY item
) TO STDOUT WITH (FORMAT csv, HEADER);
```

老周說：「匯出最後的庫存核對報表。」

```
item,opening,applied,actual,diff
烏龍茶,5,2,7,0
紅茶,3,-2,1,0
綠茶,2,-2,0,0
```

淑芬說：「烏龍茶 7 包，綠茶 0 包，紅茶 1 包，差異都是 0。」

```
BEGIN;
```

阿哲說：「演練結束，開始清理。」

```
BEGIN
```

```
DROP SCHEMA sync_demo CASCADE;
```

老周說：「刪除這次建立的 sync_demo 和其中所有資料。」

```
NOTICE:  drop cascades to 4 other objects
DETAIL:  drop cascades to table sync_demo.stock
drop cascades to table sync_demo.incoming
drop cascades to table sync_demo.events
drop cascades to view sync_demo.differences
DROP SCHEMA
```

```
COMMIT;
```

淑芬說：「提交清理。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
SELECT to_regnamespace('sync_demo') IS NULL AS demo_removed;
```

老周說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，sync_demo 已經移除。」

```
\dt
```

阿哲說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor。」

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

阿哲說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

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

## 演練回顧

阿哲說：「兩個連線同時爭售最後的綠茶，只有線上訂單成功。差異報表也找出了沒有記錄成事件的庫存修改。」

老周說：「事件處理結果和庫存要在同一個交易中一起保存。遇到交易衝突時，重新開始交易，再依目前庫存處理。」

淑芬說：「今天的演練資料已經移除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第二百零二篇終端機畫面：綜合演練十六：門市與線上庫存同步](/images/posts/pg-186-integrated-online-store-stock-sync/terminal.png)
