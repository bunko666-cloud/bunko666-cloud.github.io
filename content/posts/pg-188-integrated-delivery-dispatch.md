---
title: "綜合演練十八：配送訂單分派"
date: 2026-12-29T10:28:15+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "配送", "LATERAL", "SKIP LOCKED", "TRIGGER"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入配送訂單並檢查區域與重量，依區域和載重分派司機，示範兩個連線分批領取工作與退回交易，再依規則更新配送狀態並產生摘要。演練結束後移除演練資料，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十七：會員儲值、消費與退款](/posts/pg-187-integrated-member-stored-value/)

# 綜合演練十八：配送訂單分派

淑芬說：「今天要配送北區和南區的訂單，我們要先排除不能配送的訂單，再依司機的區域和載重分派。」

阿哲說：「分派之後，司機的配送程式每次領取兩張訂單。每次變更配送狀態，也都要留下歷史紀錄。」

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

## 第一階段：匯入配送訂單並檢查區域

相關文章：[用 schema 把資料表分開放](/posts/pg-43-schema/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用暫存表先放中間結果](/posts/pg-41-temp-table/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)

```
BEGIN;
```

阿哲說：「開始交易，準備今天的配送資料。」

```
BEGIN
```

```
CREATE SCHEMA ship_demo;
```

老周說：「建立獨立的 ship_demo，保存配送演練資料。」

```
CREATE SCHEMA
```

```
CREATE TABLE ship_demo.zones (
 zone text PRIMARY KEY,
 active boolean NOT NULL
);
```

淑芬說：「建立配送區域主檔，記錄哪些區域目前有配送服務。」

```
CREATE TABLE
```

```
INSERT INTO ship_demo.zones VALUES
 ('北區',true),('南區',true),('西區',false);
```

阿哲說：「北區和南區可以配送，西區暫停配送。」

```
INSERT 0 3
```

```
CREATE TABLE ship_demo.drivers (
 driver text PRIMARY KEY,
 zone text NOT NULL REFERENCES ship_demo.zones,
 capacity integer NOT NULL CHECK (capacity>0),
 priority integer NOT NULL
);
```

老周說：「建立司機主檔，記錄負責區域、載重上限和分派優先順序，重量單位是公斤。」

```
CREATE TABLE
```

```
INSERT INTO ship_demo.drivers VALUES
 ('D1','北區',21,1),('D2','北區',10,2),
 ('D3','南區',10,1);
```

淑芬說：「D1 是北區優先分派的司機，載重上限 21 公斤；D2 也負責北區，上限 10 公斤。D3 負責南區，上限 10 公斤。」

```
INSERT 0 3
```

```
CREATE TEMP TABLE incoming (
 order_id text PRIMARY KEY,
 zone text,
 kg integer
);
```

阿哲說：「建立暫存表接收訂單。」

```
CREATE TABLE
```

```
\copy incoming FROM '匯入/配送訂單.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入配送訂單檔。」

```
COPY 14
```

淑芬說：「匯入了 14 張訂單。」

```
CREATE TEMP VIEW checked AS
SELECT i.*,
 CASE
  WHEN z.zone IS NULL THEN '未知區域'
  WHEN NOT z.active THEN '暫停配送'
  WHEN i.kg IS NULL OR i.kg<=0 THEN '重量錯誤'
  ELSE '有效'
 END AS result
FROM incoming AS i
LEFT JOIN ship_demo.zones AS z USING (zone);
```

阿哲說：「建立暫存檢視，對照區域主檔檢查訂單，並排除不正確的重量。」

```
CREATE VIEW
```

```
SELECT order_id,zone,kg,result
FROM checked
WHERE result!='有效'
ORDER BY order_id;
```

老周說：「列出不能配送的訂單和原因。」

```
 order_id | zone | kg |  result  
----------+------+----+----------
 O12      | 東區 |  2 | 未知區域
 O13      | 西區 |  2 | 暫停配送
 O14      | 南區 |  0 | 重量錯誤
(3 rows)
```

淑芬說：「O12 的東區沒有登記，O13 的西區暫停配送，O14 的重量是 0，這 3 張不進入正式訂單表。」

## 第二階段：保存有效訂單與狀態規則

相關文章：[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)

```
CREATE TABLE ship_demo.transitions (
 from_status text NOT NULL,
 to_status text NOT NULL,
 PRIMARY KEY(from_status,to_status)
);
```

阿哲說：「建立狀態轉換規則表，允許的轉換都以資料列保存。」

```
CREATE TABLE
```

```
INSERT INTO ship_demo.transitions VALUES
 ('待領取','已領取'),
 ('已領取','配送中'),
 ('配送中','已送達'),
 ('配送中','配送失敗'),
 ('配送失敗','待領取');
```

老周說：「加入允許的狀態轉換：領取、開始配送、送達或失敗，失敗後可重新等待領取。」

```
INSERT 0 5
```

```
CREATE TABLE ship_demo.orders (
 order_id text PRIMARY KEY,
 zone text NOT NULL REFERENCES ship_demo.zones,
 kg integer NOT NULL CHECK (kg>0),
 driver text REFERENCES ship_demo.drivers,
 status text NOT NULL DEFAULT '待領取'
);
```

淑芬說：「建立正式訂單表，保存訂單、負責司機和目前狀態。」

```
CREATE TABLE
```

```
CREATE TABLE ship_demo.history (
 id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 order_id text NOT NULL REFERENCES ship_demo.orders,
 from_status text NOT NULL,
 to_status text NOT NULL
);
```

阿哲說：「建立狀態歷史表，記錄每次轉換前後的狀態。」

```
CREATE TABLE
```

```
CREATE FUNCTION ship_demo.check_status()
RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM ship_demo.transitions
   WHERE from_status=OLD.status
     AND to_status=NEW.status
 ) THEN
   RAISE EXCEPTION ''狀態轉換不允許：% -> %'',
     OLD.status,NEW.status;
 END IF;
 INSERT INTO ship_demo.history
   (order_id,from_status,to_status)
 VALUES (NEW.order_id,OLD.status,NEW.status);
 RETURN NEW;
END;
';
```

老周說：「建立觸發函式，只允許規則表中的轉換，並在同一個交易中寫入狀態歷史。」

```
CREATE FUNCTION
```

```
CREATE TRIGGER orders_check
BEFORE UPDATE OF status ON ship_demo.orders
FOR EACH ROW
EXECUTE FUNCTION ship_demo.check_status();
```

淑芬說：「更新狀態前執行這個觸發器，不允許的變更會取消整個語句。」

```
CREATE TRIGGER
```

```
INSERT INTO ship_demo.orders(order_id,zone,kg)
SELECT order_id,zone,kg
FROM checked
WHERE result='有效'
ORDER BY order_id;
```

阿哲說：「只把有效訂單寫入正式訂單表。」

```
INSERT 0 11
```

老周說：「寫入了 11 張有效訂單。」

## 第三階段：依區域與載重分派司機

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)

```
SELECT zone,count(*) AS orders,sum(kg) AS total_kg
FROM ship_demo.orders
GROUP BY zone
ORDER BY zone;
```

淑芬說：「先依區域統計有效訂單數和總重量。」

```
 zone | orders | total_kg 
------+--------+----------
 北區 |      8 |       26
 南區 |      3 |       12
(2 rows)
```

阿哲說：「北區有 8 張，共 26 公斤；南區有 3 張，共 12 公斤。」

```
DO '
DECLARE
 o record;
 chosen text;
BEGIN
 FOR o IN SELECT * FROM ship_demo.orders
          ORDER BY order_id
 LOOP
   SELECT d.driver INTO chosen
   FROM ship_demo.drivers AS d
   CROSS JOIN LATERAL (
     SELECT coalesce(sum(x.kg),0) AS used
     FROM ship_demo.orders AS x
     WHERE x.driver=d.driver
   ) AS u
   WHERE d.zone=o.zone
     AND u.used+o.kg<=d.capacity
   ORDER BY d.priority,u.used,d.driver
   LIMIT 1;

   UPDATE ship_demo.orders
   SET driver=chosen
   WHERE order_id=o.order_id;
 END LOOP;
END;
';
```

老周說：「依訂單編號逐筆分派。每筆用 LATERAL 計算同區域司機的載重，從還能承載的司機中選優先順序最高者，數字小的優先。」

```
DO
```

```
SELECT o.order_id,o.zone,o.kg,o.driver,
 sum(o.kg) OVER (
   PARTITION BY o.driver ORDER BY o.order_id
 ) AS driver_kg
FROM ship_demo.orders AS o
WHERE o.driver IS NOT NULL
ORDER BY o.driver,o.order_id;
```

淑芬說：「查看已分派訂單，以及每位司機逐筆累計的重量。」

```
 order_id | zone | kg | driver | driver_kg 
----------+------+----+--------+-----------
 O01      | 北區 |  3 | D1     |         3
 O02      | 北區 |  4 | D1     |         7
 O03      | 北區 |  3 | D1     |        10
 O04      | 北區 |  2 | D1     |        12
 O05      | 北區 |  4 | D1     |        16
 O06      | 北區 |  3 | D1     |        19
 O07      | 北區 |  4 | D2     |         4
 O08      | 北區 |  3 | D2     |         7
 O09      | 南區 |  4 | D3     |         4
 O10      | 南區 |  5 | D3     |         9
(10 rows)
```

阿哲說：「D1 有 6 張，共 19 公斤；D2 有 2 張，共 7 公斤；D3 有 2 張，共 9 公斤，都沒有超過各自的載重上限。」

```
SELECT order_id,zone,kg
FROM ship_demo.orders
WHERE driver IS NULL
ORDER BY order_id;
```

老周說：「找出容量不足而尚未分派的訂單。」

```
 order_id | zone | kg 
----------+------+----
 O11      | 南區 |  3
(1 row)
```

淑芬說：「O11 是南區的 3 公斤訂單，D3 只剩 1 公斤，所以 O11 尚未分派。」

```
COMMIT;
```

阿哲說：「提交分派結果，讓兩個連線都能看到。」

```
COMMIT
```

老周說：「回覆 COMMIT。」

下面是實際在終端機跑過的畫面，第一部分是匯入、檢查訂單和分派司機。

![第二百零四篇終端機畫面：綜合演練十八：配送訂單分派（第一至第三階段）](/images/posts/pg-188-integrated-delivery-dispatch/terminal-1.png)

## 第四階段：兩個連線分批領取配送工作

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[綜合演練十五：門市員工排班與代班](/posts/pg-185-integrated-store-shift-scheduling/)

```
BEGIN;
```

淑芬說：「連線 A 代表司機 D1 的手機配送程式。D1 的車載平板也會用另一個連線領取同一位司機的訂單。」

```
BEGIN
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D1' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

阿哲說：「第一輪：連線 A 領取 2 張訂單，暫時不提交。」

```
 order_id | driver | status 
----------+--------+--------
 O01      | D1     | 已領取
 O02      | D1     | 已領取
(2 rows)

UPDATE 2
```

老周說：「連線 A 領取 O01、O02，尚未提交。」

```
^Z
```

淑芬說：「暫停連線 A，保留這兩張訂單的鎖。」

```
[1]+  Stopped                 psql -d island_light
```

```
psql -d island_light
```

阿哲說：「開啟連線 B，代表 D1 的車載平板。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
BEGIN;
```

老周說：「連線 B 開始交易。」

```
BEGIN
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D1' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

淑芬說：「連線 B 同樣領取 2 張訂單，使用 SKIP LOCKED 跳過連線 A 鎖住的訂單。」

```
 order_id | driver | status 
----------+--------+--------
 O03      | D1     | 已領取
 O04      | D1     | 已領取
(2 rows)

UPDATE 2
```

阿哲說：「連線 B 領取 O03、O04，和連線 A 的訂單不同。」

```
COMMIT;
```

老周說：「連線 B 提交第一輪領取。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

```
^Z
```

阿哲說：「暫停連線 B。」

```
[2]+  Stopped                 psql -d island_light
```

```
fg %1
```

老周說：「回到連線 A。」

```
psql -d island_light
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D1' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

淑芬說：「第二輪：連線 A 在原交易中再領取 2 張訂單。」

```
 order_id | driver | status 
----------+--------+--------
 O05      | D1     | 已領取
 O06      | D1     | 已領取
(2 rows)

UPDATE 2
```

阿哲說：「連線 A 又領取 O05、O06。」

```
ROLLBACK;
```

老周說：「模擬連線 A 的手機程式中斷，退回連線 A 的領取。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK，連線 A 這兩輪領取的 4 張訂單都會回到佇列，對應的狀態歷史也會取消。」

```
^Z
```

阿哲說：「暫停連線 A。」

```
[1]+  Stopped                 psql -d island_light
```

```
fg %2
```

老周說：「回到連線 B。」

```
psql -d island_light
```

```
SELECT order_id,driver,status
FROM ship_demo.orders
WHERE driver='D1'
ORDER BY order_id;
```

淑芬說：「連線 B 查看 D1 的訂單狀態。」

```
 order_id | driver | status 
----------+--------+--------
 O01      | D1     | 待領取
 O02      | D1     | 待領取
 O03      | D1     | 已領取
 O04      | D1     | 已領取
 O05      | D1     | 待領取
 O06      | D1     | 待領取
(6 rows)
```

阿哲說：「O01、O02、O05、O06 回到待領取，連線 B 已提交的 O03、O04 仍是已領取。」

```
BEGIN;
```

老周說：「連線 B 開始下一輪。」

```
BEGIN
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D1' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

淑芬說：「連線 B 領取重新回到佇列的 2 張訂單。」

```
 order_id | driver | status 
----------+--------+--------
 O01      | D1     | 已領取
 O02      | D1     | 已領取
(2 rows)

UPDATE 2
```

阿哲說：「連線 B 領取了退回佇列的 O01、O02。」

```
COMMIT;
```

老周說：「連線 B 提交這一輪。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

```
^Z
```

阿哲說：「暫停連線 B。」

```
[2]+  Stopped                 psql -d island_light
```

```
fg %1
```

老周說：「回到連線 A。」

```
psql -d island_light
```

```
BEGIN;
```

淑芬說：「連線 A 恢復後開始新的交易。」

```
BEGIN
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D1' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

阿哲說：「連線 A 領取剩下的訂單。」

```
 order_id | driver | status 
----------+--------+--------
 O05      | D1     | 已領取
 O06      | D1     | 已領取
(2 rows)

UPDATE 2
```

老周說：「連線 A 領取剩下的 O05、O06。」

```
COMMIT;
```

淑芬說：「連線 A 提交這一輪。」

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
BEGIN;
```

阿哲說：「連線 B 檢查是否還有訂單。」

```
BEGIN
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D1' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

老周說：「連線 B 再嘗試領取。」

```
 order_id | driver | status 
----------+--------+--------
(0 rows)

UPDATE 0
```

淑芬說：「結果是 0 列，D1 已沒有待領取訂單，配送程式可以結束領取循環。」

阿哲說：「門市排班那次是一次找一個班次。這次每次領取兩張訂單，重複執行到沒有可領取的訂單為止。SKIP LOCKED 回傳零列時，仍可能有其他交易鎖住尚未提交的訂單，所以之後還可以再檢查佇列。」

```
COMMIT;
```

老周說：「結束這次檢查。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

```
\q
```

阿哲說：「關閉連線 B。」

```
fg %1
```

老周說：「回到連線 A。」

```
psql -d island_light
```

下面是實際在終端機跑過的畫面，第二部分是兩個連線分批領取配送工作。

![第二百零四篇終端機畫面：綜合演練十八：配送訂單分派（第四階段）](/images/posts/pg-188-integrated-delivery-dispatch/terminal-2.png)

## 第五階段：依規則更新配送狀態並保留歷史

相關文章：[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)、[用 RETURNING 同時取得修改前後的資料](/posts/pg-139-returning-old-new/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
BEGIN;
```

淑芬說：「開始處理 D2、D3 和其他訂單的配送狀態。」

```
BEGIN
```

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D2' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

阿哲說：「D2 領取自己的訂單。」

```
 order_id | driver | status 
----------+--------+--------
 O07      | D2     | 已領取
 O08      | D2     | 已領取
(2 rows)

UPDATE 2
```

老周說：「D2 領取 O07、O08。」

```
WITH picked AS (
 SELECT order_id
 FROM ship_demo.orders
 WHERE driver='D3' AND status='待領取'
 ORDER BY order_id
 LIMIT 2
 FOR UPDATE SKIP LOCKED
)
UPDATE ship_demo.orders AS o
SET status='已領取'
FROM picked AS p
WHERE o.order_id=p.order_id
RETURNING o.order_id,o.driver,o.status;
```

淑芬說：「D3 領取自己的訂單。」

```
 order_id | driver | status 
----------+--------+--------
 O09      | D3     | 已領取
 O10      | D3     | 已領取
(2 rows)

UPDATE 2
```

阿哲說：「D3 領取 O09、O10。」

```
UPDATE ship_demo.orders
SET status='配送中'
WHERE driver IN ('D1','D3') AND status='已領取'
RETURNING order_id,driver,status;
```

老周說：「D1 和 D3 已領取的訂單開始配送。」

```
 order_id | driver | status 
----------+--------+--------
 O03      | D1     | 配送中
 O04      | D1     | 配送中
 O01      | D1     | 配送中
 O02      | D1     | 配送中
 O05      | D1     | 配送中
 O06      | D1     | 配送中
 O09      | D3     | 配送中
 O10      | D3     | 配送中
(8 rows)

UPDATE 8
```

淑芬說：「D1 的 6 張和 D3 的 2 張訂單都改為配送中。」

```
UPDATE ship_demo.orders
SET status='已送達'
WHERE order_id IN ('O01','O02','O09')
RETURNING order_id,OLD.status AS previous,status;
```

阿哲說：「O01、O02、O09 完成送達，同時列出變更前後的狀態。」

```
 order_id | previous | status 
----------+----------+--------
 O01      | 配送中   | 已送達
 O02      | 配送中   | 已送達
 O09      | 配送中   | 已送達
(3 rows)

UPDATE 3
```

老周說：「O01、O02、O09 從配送中改為已送達。」

```
UPDATE ship_demo.orders
SET status='配送失敗'
WHERE order_id='O10'
RETURNING order_id,OLD.status AS previous,status;
```

淑芬說：「O10 收件人不在，登記為配送失敗。」

```
 order_id | previous |  status  
----------+----------+----------
 O10      | 配送中   | 配送失敗
(1 row)

UPDATE 1
```

阿哲說：「O10 從配送中改為配送失敗。」

```
COMMIT;
```

老周說：「提交成功的狀態更新。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

```
BEGIN;
```

阿哲說：「嘗試把已送達的訂單改回待領取。」

```
BEGIN
```

```
UPDATE ship_demo.orders
SET status='待領取'
WHERE order_id='O01';
```

老周說：「規則表沒有從已送達回到待領取的轉換。」

```
ERROR:  狀態轉換不允許：已送達 -> 待領取
CONTEXT:  PL/pgSQL function ship_demo.check_status() line 8 at RAISE
```

淑芬說：「資料庫拒絕這次變更，顯示已送達不能直接改為待領取。」

```
ROLLBACK;
```

阿哲說：「退回這個不允許的變更。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK，O01 的狀態沒有改變。」

```
SELECT order_id,from_status,to_status
FROM ship_demo.history
WHERE order_id IN ('O01','O10')
ORDER BY order_id,id;
```

淑芬說：「查看 O01 和 O10 的狀態歷史。」

```
 order_id | from_status | to_status 
----------+-------------+-----------
 O01      | 待領取      | 已領取
 O01      | 已領取      | 配送中
 O01      | 配送中      | 已送達
 O10      | 待領取      | 已領取
 O10      | 已領取      | 配送中
 O10      | 配送中      | 配送失敗
(6 rows)
```

阿哲說：「O01 依序從待領取、已領取、配送中到已送達。O10 最後是配送失敗，歷史中沒有被拒絕的變更，也沒有連線 A 已退回的領取紀錄。」

## 第六階段：產生司機與區域配送摘要

相關文章：[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)

```
SELECT d.driver,d.zone,
 count(o.order_id) AS orders,
 coalesce(sum(o.kg),0) AS total_kg,
 d.capacity-coalesce(sum(o.kg),0) AS remaining_kg,
 count(*) FILTER (WHERE o.status='已送達') AS delivered,
 count(*) FILTER (WHERE o.status='配送中') AS delivering,
 count(*) FILTER (WHERE o.status='配送失敗') AS failed
FROM ship_demo.drivers AS d
LEFT JOIN ship_demo.orders AS o ON o.driver=d.driver
GROUP BY d.driver,d.zone,d.capacity
ORDER BY d.zone,d.driver;
```

老周說：「依司機和區域彙整訂單數、載重、剩餘載重及各配送狀態。」

```
 driver | zone | orders | total_kg | remaining_kg | delivered | delivering | failed 
--------+------+--------+----------+--------------+-----------+------------+--------
 D1     | 北區 |      6 |       19 |            2 |         2 |          4 |      0
 D2     | 北區 |      2 |        7 |            3 |         0 |          0 |      0
 D3     | 南區 |      2 |        9 |            1 |         1 |          0 |      1
(3 rows)
```

淑芬說：「D1、D2、D3 分別還能載 2、3、1 公斤。D1 有 2 張已送達、4 張配送中；D3 有 1 張已送達、1 張配送失敗。」

```
COPY (
 SELECT coalesce(o.driver,'未分派') AS driver,
        o.zone,o.status,count(*) AS orders,
        sum(o.kg) AS total_kg
 FROM ship_demo.orders AS o
 GROUP BY o.driver,o.zone,o.status
 ORDER BY o.driver NULLS LAST,o.zone,o.status
) TO STDOUT WITH (FORMAT csv, HEADER);
```

阿哲說：「匯出完整摘要，包含尚未分派的訂單和仍在已領取狀態的訂單。」

```
driver,zone,status,orders,total_kg
D1,北區,已送達,2,7
D1,北區,配送中,4,12
D2,北區,已領取,2,7
D3,南區,已送達,1,4
D3,南區,配送失敗,1,5
未分派,南區,待領取,1,3
```

老周說：「匯出結果也包含 D2 的 2 張已領取訂單，以及南區尚未分派的 1 張 3 公斤訂單。」

## 第七階段：移除演練資料並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[綜合演練十七：會員儲值、消費與退款](/posts/pg-187-integrated-member-stored-value/)

```
BEGIN;
```

淑芬說：「演練結束，開始清理。」

```
BEGIN
```

```
DROP VIEW checked;
```

阿哲說：「刪除暫存檢視。」

```
DROP VIEW
```

```
DROP TABLE incoming;
```

老周說：「刪除接收訂單的暫存表。」

```
DROP TABLE
```

```
DROP SCHEMA ship_demo CASCADE;
```

淑芬說：「刪除 ship_demo 和其中的配送資料、規則與觸發器。」

```
NOTICE:  drop cascades to 6 other objects
DETAIL:  drop cascades to table ship_demo.zones
drop cascades to table ship_demo.drivers
drop cascades to table ship_demo.transitions
drop cascades to table ship_demo.orders
drop cascades to table ship_demo.history
drop cascades to function ship_demo.check_status()
DROP SCHEMA
```

```
COMMIT;
```

阿哲說：「提交清理。」

```
COMMIT
```

老周說：「回覆 COMMIT。」

```
SELECT to_regnamespace('ship_demo') IS NULL AS demo_removed;
```

淑芬說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

阿哲說：「結果是 t，ship_demo 已經移除。」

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

老周說：「兩個連線領到不同的訂單，退回的訂單也回到佇列，讓配送程式可以再次領取。」

淑芬說：「配送狀態的規則存在資料表中，之後若要調整允許的轉換，修改規則表的資料即可。」

阿哲說：「今天的演練資料已經移除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第三部分是配送狀態、配送摘要和清理。

![第二百零四篇終端機畫面：綜合演練十八：配送訂單分派（第五至第七階段）](/images/posts/pg-188-integrated-delivery-dispatch/terminal-3.png)
