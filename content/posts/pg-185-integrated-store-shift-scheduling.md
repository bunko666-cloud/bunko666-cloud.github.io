---
title: "綜合演練十五：門市員工排班與代班"
date: 2026-12-29T10:10:16+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "排班", "tsrange", "FOR UPDATE", "SKIP LOCKED"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入門市班表，用時間範圍排除同一員工的重疊班次，找出沒有人值班的時段，再讓兩個連線分別鎖定並安排代班，最後匯出完整班表。演練結束後移除演練資料，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十四：會員資料清理與合併](/posts/pg-184-integrated-member-data-cleanup/)

# 綜合演練十五：門市員工排班與代班

淑芬說：「明天門市有位員工請假，原本的班表也有一段時間沒排人，我們要找出空缺並安排代班。」

阿哲說：「兩位排班人員可能同時處理空缺，這次就用兩個連線實際操作，確認同一個空缺不會重複安排。」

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

阿哲說：「開始一個交易，建立這次排班演練使用的資料。」

```
BEGIN
```

## 第一階段：建立排班表並匯入班表

相關文章：[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用範圍型別表示一段數量或日期](/posts/pg-57-range/)、[用排除條件避免範圍互相重疊](/posts/pg-59-exclude/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[綜合演練八：供應商價格調整與成本比較](/posts/pg-178-integrated-supplier-price-changes/)

```
CREATE SCHEMA shift_demo;
```

老周說：「建立獨立的 shift_demo 結構描述。稍後兩個連線都要讀取這些資料，所以準備好後會先提交。」

```
CREATE SCHEMA
```

```
CREATE EXTENSION btree_gist WITH SCHEMA shift_demo;
```

淑芬說：「在演練的結構描述中啟用 btree_gist，讓同一位員工的班表不能重疊。」

```
CREATE EXTENSION
```

```
CREATE TABLE shift_demo.shifts (
 id integer PRIMARY KEY,
 staff text NOT NULL,
 starts timestamp NOT NULL,
 ends timestamp NOT NULL,
 CHECK (ends>starts),
 CONSTRAINT no_overlap EXCLUDE USING gist
 (staff WITH =, tsrange(starts,ends,'[)') WITH &&)
);
```

阿哲說：「建立班表，限制同一位員工的時段不能重疊。每個時段包含開始時間，不包含結束時間，所以前後相接的班可以安排。」

```
CREATE TABLE
```

```
\copy shift_demo.shifts FROM '匯入/門市排班.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入 12 月 30 日的班表。」

```
COPY 4
```

淑芬說：「匯入了 4 個班次。」

## 第二階段：擋下重疊班表並找出空缺

相關文章：[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)、[用排除條件避免範圍互相重疊](/posts/pg-59-exclude/)、[用多重範圍把幾段不連續的範圍放在一起](/posts/pg-58-multirange/)

```
SAVEPOINT before_overlap;
```

阿哲說：「設定儲存點，檢查一筆時間重疊的班。」

```
SAVEPOINT
```

```
\set VERBOSITY terse
```

老周說：「先將錯誤訊息設為簡短顯示。」

```
INSERT INTO shift_demo.shifts VALUES
 (9,'E02','2026-12-30 12:00','2026-12-30 14:00');
```

淑芬說：「試著替 E02 增加 12 點到 14 點的班。」

```
ERROR:  conflicting key value violates exclusion constraint "no_overlap"
```

阿哲說：「E02 原本 11 點到 13 點已有班，排除限制擋下了重疊的班次。」

```
ROLLBACK TO SAVEPOINT before_overlap;
```

老周說：「退回儲存點，取消這筆重疊班表。」

```
ROLLBACK
```

```
\set VERBOSITY default
```

淑芬說：「恢復預設的錯誤訊息顯示方式。」

```
CREATE TABLE shift_demo.open_shifts (
 id integer PRIMARY KEY,
 starts timestamp NOT NULL,
 ends timestamp NOT NULL,
 staff text
);
```

阿哲說：「建立待代班表，staff 是空值時表示還沒有人代班。」

```
CREATE TABLE
```

```
DELETE FROM shift_demo.shifts
WHERE id=1
RETURNING id,staff,to_char(starts,'HH24:MI') AS starts,
 to_char(ends,'HH24:MI') AS ends;
```

老周說：「E01 早上請假，將 E01 的早班從現有班表移除。」

```
 id | staff | starts | ends  
----+-------+--------+-------
  1 | E01   | 09:00  | 11:00
(1 row)

DELETE 1
```

淑芬說：「E01 的 9 點到 11 點早班已移除。」

```
CREATE VIEW shift_demo.gaps AS
SELECT lower(g) AS starts,upper(g) AS ends
FROM unnest(
 tsmultirange(tsrange(
   '2026-12-30 09:00','2026-12-30 18:00','[)'))
 - coalesce(
   (SELECT range_agg(tsrange(starts,ends,'[)'))
    FROM shift_demo.shifts),
   '{}'::tsmultirange)
) AS g;
```

阿哲說：「門市營業時間是 9 點到 18 點。把營業時間減去所有已安排的班，就會得到沒有人值班的時段。」

```
CREATE VIEW
```

```
INSERT INTO shift_demo.open_shifts(id,starts,ends)
SELECT row_number() OVER (ORDER BY starts),starts,ends
FROM shift_demo.gaps
RETURNING id,to_char(starts,'HH24:MI') AS starts,
 to_char(ends,'HH24:MI') AS ends;
```

老周說：「將空缺存成待代班的班次。」

```
 id | starts | ends  
----+--------+-------
  1 | 09:00  | 11:00
  2 | 13:00  | 14:00
(2 rows)

INSERT 0 2
```

淑芬說：「有兩個空缺：1 號是 E01 請假的 9 點到 11 點，2 號是原本就沒排人的 13 點到 14 點。」

## 第三階段：找出可代班的員工

相關文章：[找出還沒有進貨的供應商](/posts/pg-28-exists/)、[用範圍型別表示一段數量或日期](/posts/pg-57-range/)

```
CREATE TABLE shift_demo.staff (
 staff text PRIMARY KEY
);
```

阿哲說：「建立員工清單，找出各空缺可以安排的代班員工。」

```
CREATE TABLE
```

```
INSERT INTO shift_demo.staff VALUES
 ('E02'),('E03'),('E04');
```

老周說：「今天可以支援的員工是 E02、E03 和 E04。」

```
INSERT 0 3
```

```
SELECT o.id,
 string_agg(s.staff,',' ORDER BY s.staff) AS candidates
FROM shift_demo.open_shifts AS o
JOIN shift_demo.staff AS s
 ON NOT EXISTS (
  SELECT 1 FROM shift_demo.shifts AS h
  WHERE h.staff=s.staff
   AND tsrange(h.starts,h.ends,'[)')
       && tsrange(o.starts,o.ends,'[)')
 )
GROUP BY o.id
ORDER BY o.id;
```

淑芬說：「排除已有重疊班次的員工，列出每個空缺的代班人選。E01 今天請假，不列入名單。」

```
 id | candidates  
----+-------------
  1 | E02,E03,E04
  2 | E02,E03,E04
(2 rows)
```

阿哲說：「兩個空缺都可以由 E02、E03 或 E04 代班。」

```
COMMIT;
```

老周說：「提交準備好的排班資料，讓另一個連線也能看到。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

## 第四階段：兩個連線同時安排代班

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[用 lock_timeout 限制等待鎖的時間](/posts/pg-99-lock-timeout/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[綜合演練十二：門市品茶會報名與候補](/posts/pg-182-integrated-tea-tasting-waitlist/)

```
BEGIN;
```

阿哲說：「連線 A 開始交易，準備替 E02 安排 1 號代班。」

```
BEGIN
```

```
SELECT id,to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM shift_demo.open_shifts
WHERE id=1 AND staff IS NULL
FOR UPDATE;
```

老周說：「連線 A 鎖住 1 號空缺，並記錄現在時間。」

```
 id |   time   
----+----------
  1 | 10:09:30
(1 row)
```

淑芬說：「連線 A 已取得 1 號空缺的鎖，其他連線現在無法同時取得這把鎖。」

```
^Z
```

阿哲說：「暫停連線 A，但保留它的交易和鎖。」

```
[1]+  Stopped                 psql -d island_light
```

```
psql -d island_light
```

老周說：「開啟第二個連線 B，模擬另一位排班人員。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
BEGIN;
```

淑芬說：「連線 B 也開始交易，想替 E03 安排同一個 1 號代班。」

```
BEGIN
```

```
SET LOCAL lock_timeout='2s';
```

阿哲說：「連線 B 最多等待兩秒，避免一直卡住。」

```
SET
```

```
SELECT to_char(clock_timestamp(),'HH24:MI:SS') AS b_start;
```

老周說：「記錄連線 B 開始嘗試的時間。」

```
 b_start  
----------
 10:09:32
(1 row)
```

```
\set VERBOSITY terse
```

淑芬說：「等待逾時的錯誤也先用簡短訊息顯示。」

```
SELECT id,to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM shift_demo.open_shifts
WHERE id=1 AND staff IS NULL
FOR UPDATE;
```

阿哲說：「連線 B 嘗試取得同一個 1 號空缺。」

```
ERROR:  canceling statement due to lock timeout
```

老周說：「連線 A 仍持有鎖，連線 B 等待兩秒後逾時，沒有取得 1 號空缺。」

```
ROLLBACK;
```

淑芬說：「連線 B 等待逾時，退回這個交易。」

```
ROLLBACK
```

阿哲說：「連線 B 已退回失敗的交易。」

```
\set VERBOSITY default
```

老周說：「連線 B 恢復預設的錯誤訊息顯示方式。」

```
BEGIN;
```

淑芬說：「連線 B 重新開始交易。」

```
BEGIN
```

```
SELECT id,to_char(starts,'HH24:MI') AS starts,
 to_char(ends,'HH24:MI') AS ends,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM shift_demo.open_shifts
WHERE staff IS NULL
ORDER BY id
LIMIT 1
FOR UPDATE SKIP LOCKED;
```

阿哲說：「連線 B 改用 SKIP LOCKED，跳過已被鎖住的空缺，接手另一個空缺。」

```
 id | starts | ends  |   time   
----+--------+-------+----------
  2 | 13:00  | 14:00 | 10:09:37
(1 row)
```

老周說：「連線 B 跳過 1 號空缺，鎖住了 2 號空缺，也就是 13 點到 14 點。」

```
WITH claimed AS (
 UPDATE shift_demo.open_shifts
 SET staff='E03'
 WHERE id=2 AND staff IS NULL
 RETURNING starts,ends,staff
)
INSERT INTO shift_demo.shifts(id,staff,starts,ends)
SELECT 6,staff,starts,ends FROM claimed
RETURNING id,staff,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

淑芬說：「連線 B 將 2 號空缺安排給 E03，同時寫入正式班表。」

```
 id | staff |   time   
----+-------+----------
  6 | E03   | 10:09:37
(1 row)

INSERT 0 1
```

阿哲說：「E03 已安排到 13 點到 14 點的班。」

```
COMMIT;
```

老周說：「連線 B 提交。」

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
WITH claimed AS (
 UPDATE shift_demo.open_shifts
 SET staff='E02'
 WHERE id=1 AND staff IS NULL
 RETURNING starts,ends,staff
)
INSERT INTO shift_demo.shifts(id,staff,starts,ends)
SELECT 5,staff,starts,ends FROM claimed
RETURNING id,staff,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

淑芬說：「連線 A 將 1 號空缺安排給 E02，同時寫入正式班表。」

```
 id | staff |   time   
----+-------+----------
  5 | E02   | 10:09:39
(1 row)

INSERT 0 1
```

阿哲說：「E02 已安排到 9 點到 11 點的班。」

```
COMMIT;
```

老周說：「連線 A 提交。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

```
^Z
```

阿哲說：「暫停連線 A，切回連線 B。」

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

## 第五階段：確認代班結果並輸出最終班表

相關文章：[用 ORDER BY 照數量排](/posts/pg-03-order-by/)、[找出還沒填的空值](/posts/pg-17-null/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[綜合演練十四：會員資料清理與合併](/posts/pg-184-integrated-member-data-cleanup/)

```
BEGIN;
```

淑芬說：「連線 B 再開一個交易，確認剛才沒有處理完的 1 號空缺。」

```
BEGIN
```

```
WITH claimed AS (
 UPDATE shift_demo.open_shifts
 SET staff='E04'
 WHERE id=1 AND staff IS NULL
 RETURNING starts,ends,staff
)
INSERT INTO shift_demo.shifts(id,staff,starts,ends)
SELECT 7,staff,starts,ends FROM claimed
RETURNING id,staff,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time;
```

阿哲說：「連線 B 再試一次 1 號空缺，避免重複安排代班。」

```
 id | staff | time 
----+-------+------
(0 rows)

INSERT 0 0
```

老周說：「1 號空缺已經有人代班，所以這次沒有新增任何班次。」

```
COMMIT;
```

淑芬說：「結束連線 B 的檢查。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
\q
```

老周說：「關閉連線 B。」

```
fg %1
```

淑芬說：「回到連線 A。」

```
psql -d island_light
```

```
SELECT count(*) AS uncovered
FROM shift_demo.gaps;
```

阿哲說：「確認還有沒有空缺。」

```
 uncovered 
-----------
         0
(1 row)
```

老周說：「結果是 0，營業時間內已經沒有空缺。」

```
COPY (
 SELECT id,staff,
 to_char(starts,'HH24:MI') AS starts,
 to_char(ends,'HH24:MI') AS ends
 FROM shift_demo.shifts
 ORDER BY starts
) TO STDOUT WITH (FORMAT csv, HEADER);
```

淑芬說：「匯出最終班表。」

```
id,staff,starts,ends
5,E02,09:00,11:00
2,E02,11:00,13:00
6,E03,13:00,14:00
3,E03,14:00,16:00
4,E02,16:00,18:00
```

阿哲說：「最終班表從 9 點連續到 18 點，同一位員工相接的班次沒有重疊。」

## 第六階段：移除演練資料並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
BEGIN;
```

老周說：「演練結束，開始清理。」

```
BEGIN
```

```
DROP SCHEMA shift_demo CASCADE;
```

淑芬說：「刪除這次建立的 shift_demo 和其中所有資料。」

```
NOTICE:  drop cascades to 5 other objects
DETAIL:  drop cascades to extension btree_gist
drop cascades to table shift_demo.shifts
drop cascades to table shift_demo.open_shifts
drop cascades to view shift_demo.gaps
drop cascades to table shift_demo.staff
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
SELECT to_regnamespace('shift_demo') IS NULL AS demo_removed,
 NOT EXISTS (
  SELECT 1 FROM pg_extension WHERE extname='btree_gist'
 ) AS extension_removed;
```

淑芬說：「確認演練用的結構描述和擴充。」

```
 demo_removed | extension_removed 
--------------+-------------------
 t            | t
(1 row)
```

阿哲說：「兩項結果都是 t，shift_demo 和 btree_gist 都已經移除。」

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

老周說：「兩個空缺分別安排給了 E02 和 E03，門市從 9 點到 18 點都有人值班。」

淑芬說：「兩個連線同時處理時，一個連線等待同一個空缺而逾時，後來跳過已鎖定的班次，安排了另一個空缺。已完成的空缺也不會再次安排。」

阿哲說：「今天的演練資料已經移除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第二百零一篇終端機畫面：綜合演練十五：門市員工排班與代班](/images/posts/pg-185-integrated-store-shift-scheduling/terminal.png)
