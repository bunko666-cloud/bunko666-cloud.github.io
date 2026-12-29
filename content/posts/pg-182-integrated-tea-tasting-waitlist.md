---
title: "綜合演練十二：門市品茶會報名與候補"
date: 2026-12-29T09:57:13+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "品茶會", "候補", "FOR UPDATE", "trigger"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入門市品茶會報名，排除重複資料，鎖定活動後依名額分配錄取與候補，取消時自動遞補，並用觸發器記錄狀態變更，再匯出出席彙總。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十一：供應商交貨績效評比](/posts/pg-181-integrated-supplier-delivery-scorecard/)

# 綜合演練十二：門市品茶會報名與候補

淑芬說：「台北店的品茶會只有三個名額，報名人數卻更多，有人取消時要依序讓候補的人參加。」

阿哲說：「我們先排除重複報名，鎖定活動後分配名額，並讓資料庫自動記錄每次狀態變更。」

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

## 第一階段：匯入報名並排除重複資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
CREATE SCHEMA tasting_demo;
```

老周說：「建立獨立的 tasting_demo 結構描述，處理台北店品茶會的報名。」

```
CREATE SCHEMA
```

```
CREATE TABLE tasting_demo.events (
 event_id integer PRIMARY KEY,
 event_name text NOT NULL,
 capacity integer NOT NULL CHECK (capacity>0)
);
```

淑芬說：「建立活動表，保存每場活動的名額。」

```
CREATE TABLE
```

```
INSERT INTO tasting_demo.events VALUES
 (1,'台北品茶會',3);
```

阿哲說：「這場品茶會只有三個名額。」

```
INSERT 0 1
```

```
CREATE TABLE tasting_demo.incoming (
 signup_no integer PRIMARY KEY,
 event_id integer NOT NULL,
 member text NOT NULL
);
```

老周說：「建立匯入表，signup_no 依報名先後編號。」

```
CREATE TABLE
```

```
\copy tasting_demo.incoming FROM '匯入/品茶會報名.csv' WITH (FORMAT csv, HEADER)
```

淑芬說：「匯入品茶會的報名檔。」

```
COPY 7
```

阿哲說：「匯入了 7 筆報名。」

```
SELECT * FROM tasting_demo.incoming ORDER BY signup_no;
```

老周說：「檢查匯入的報名資料。」

```
 signup_no | event_id | member 
-----------+----------+--------
         1 |        1 | M01
         2 |        1 | M02
         3 |        1 | M03
         4 |        1 | M02
         5 |        1 | M04
         6 |        1 | M05
         7 |        1 | M06
(7 rows)
```

淑芬說：「M02 出現兩次，分別是第 2 筆和第 4 筆。」

```
CREATE TABLE tasting_demo.signups (
 signup_no integer PRIMARY KEY,
 event_id integer NOT NULL
   REFERENCES tasting_demo.events(event_id),
 member text NOT NULL,
 state text NOT NULL DEFAULT '待處理'
   CHECK (state IN ('待處理','已錄取','候補','已取消')),
 attended boolean NOT NULL DEFAULT false,
 UNIQUE (event_id,member),
 CHECK (NOT attended OR state='已錄取')
);
```

阿哲說：「建立正式報名表，同一位會員參加同一場活動只能登記一次。」

```
CREATE TABLE
```

```
INSERT INTO tasting_demo.signups(signup_no,event_id,member)
SELECT signup_no,event_id,member
FROM tasting_demo.incoming
ORDER BY signup_no
ON CONFLICT (event_id,member) DO NOTHING
RETURNING signup_no,member,state;
```

老周說：「依報名順序轉入正式表，遇到重複會員就略過，保留較早的那一筆。」

```
 signup_no | member | state  
-----------+--------+--------
         1 | M01    | 待處理
         2 | M02    | 待處理
         3 | M03    | 待處理
         5 | M04    | 待處理
         6 | M05    | 待處理
         7 | M06    | 待處理
(6 rows)

INSERT 0 6
```

淑芬說：「正式表寫入 6 筆，第 4 筆重複的 M02 被略過，保留了較早的第 2 筆。」

```
SAVEPOINT before_duplicate;
```

阿哲說：「再設定儲存點，看看直接新增重複報名會發生什麼事。」

```
SAVEPOINT
```

```
INSERT INTO tasting_demo.signups(signup_no,event_id,member)
VALUES (8,1,'M01');
```

老周說：「試著再次登記 M01。」

```
ERROR:  duplicate key value violates unique constraint "signups_event_id_member_key"
DETAIL:  Key (event_id, member)=(1, M01) already exists.
```

淑芬說：「唯一限制擋下了 M01 的重複報名。」

```
ROLLBACK TO SAVEPOINT before_duplicate;
```

阿哲說：「退回儲存點，繼續處理其他報名。」

```
ROLLBACK
```

## 第二階段：自動記錄報名狀態變更

相關文章：[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)、[用 identity 欄位自動編號](/posts/pg-48-identity/)

```
CREATE TABLE tasting_demo.history (
 history_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 signup_no integer NOT NULL,
 old_state text NOT NULL,
 new_state text NOT NULL
);
```

老周說：「建立狀態變更紀錄表。」

```
CREATE TABLE
```

```
CREATE FUNCTION tasting_demo.log_state()
RETURNS trigger LANGUAGE plpgsql AS
'BEGIN
 INSERT INTO tasting_demo.history(signup_no,old_state,new_state)
 VALUES (NEW.signup_no,OLD.state,NEW.state);
 RETURN NEW;
END;';
```

淑芬說：「建立觸發器函式，把變更前後的狀態寫入紀錄表。」

```
CREATE FUNCTION
```

```
CREATE TRIGGER signups_log_state
AFTER UPDATE OF state ON tasting_demo.signups
FOR EACH ROW
WHEN (OLD.state IS DISTINCT FROM NEW.state)
EXECUTE FUNCTION tasting_demo.log_state();
```

阿哲說：「只要報名狀態改變，就自動執行這個觸發器。」

```
CREATE TRIGGER
```

## 第三階段：鎖定活動並分配名額

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)

```
SELECT event_id,event_name,capacity
FROM tasting_demo.events
WHERE event_id=1
FOR UPDATE;
```

老周說：「分配名額前先鎖住這場活動的資料列，所有分配和取消都要先取得同一把鎖，避免兩個櫃台同時使用相同的剩餘名額。」

```
 event_id | event_name | capacity 
----------+------------+----------
        1 | 台北品茶會 |        3
(1 row)
```

淑芬說：「台北品茶會有 3 個名額。這把鎖會保留到交易結束，其他櫃台若要處理同一場活動，也必須先等待這把鎖。」

```
WITH ranked AS (
 SELECT signup_no,
 row_number() OVER (ORDER BY signup_no) AS n
 FROM tasting_demo.signups
 WHERE event_id=1 AND state='待處理'
), available AS (
 SELECT e.capacity-count(s.signup_no) AS seats
 FROM tasting_demo.events AS e
 LEFT JOIN tasting_demo.signups AS s
   ON s.event_id=e.event_id AND s.state='已錄取'
 WHERE e.event_id=1
 GROUP BY e.capacity
)
UPDATE tasting_demo.signups AS s
SET state=CASE WHEN r.n<=a.seats
               THEN '已錄取' ELSE '候補' END
FROM ranked AS r CROSS JOIN available AS a
WHERE s.signup_no=r.signup_no
RETURNING s.signup_no,s.member,s.state;
```

阿哲說：「鎖定後，在另一個查詢中計算剩餘名額並分配，前三個報名的人錄取，其餘進入候補。」

```
 signup_no | member | state  
-----------+--------+--------
         1 | M01    | 已錄取
         2 | M02    | 已錄取
         3 | M03    | 已錄取
         5 | M04    | 候補
         6 | M05    | 候補
         7 | M06    | 候補
(6 rows)

UPDATE 6
```

老周說：「M01、M02、M03 已錄取，M04、M05、M06 進入候補。」

## 第四階段：查看候補並處理取消遞補

相關文章：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[只取出前面幾筆，再從後面接著看](/posts/pg-20-limit/)、[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)

```
SELECT member,signup_no,
 row_number() OVER (ORDER BY signup_no) AS wait_order
FROM tasting_demo.signups
WHERE event_id=1 AND state='候補'
ORDER BY wait_order;
```

淑芬說：「查看候補名單和遞補順序。」

```
 member | signup_no | wait_order 
--------+-----------+------------
 M04    |         5 |          1
 M05    |         6 |          2
 M06    |         7 |          3
(3 rows)
```

阿哲說：「候補順序是 M04、M05、M06。」

```
SELECT event_id FROM tasting_demo.events
WHERE event_id=1
FOR UPDATE;
```

老周說：「取消報名前，同樣先鎖住這場活動。」

```
 event_id 
----------
        1
(1 row)
```

```
WITH cancelled AS (
 UPDATE tasting_demo.signups
 SET state='已取消'
 WHERE event_id=1 AND member='M02' AND state='已錄取'
 RETURNING event_id,signup_no,member
), next_person AS (
 SELECT s.signup_no
 FROM tasting_demo.signups AS s
 JOIN cancelled AS c ON c.event_id=s.event_id
 WHERE s.state='候補'
 ORDER BY s.signup_no
 LIMIT 1
 FOR UPDATE OF s
), promoted AS (
 UPDATE tasting_demo.signups AS s
 SET state='已錄取'
 FROM next_person AS n
 WHERE s.signup_no=n.signup_no
 RETURNING s.signup_no,s.member
)
SELECT c.member AS cancelled,p.member AS promoted
FROM cancelled AS c
LEFT JOIN promoted AS p ON true;
```

淑芬說：「把 M02 的取消和候補第一位的遞補放在同一句中完成。」

```
 cancelled | promoted 
-----------+----------
 M02       | M04
(1 row)
```

阿哲說：「M02 已取消，M04 從候補遞補為已錄取。」

## 第五階段：核對變更紀錄

相關文章：[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)、[用 ORDER BY 照數量排](/posts/pg-03-order-by/)

```
SELECT history_id,signup_no,old_state,new_state
FROM tasting_demo.history
ORDER BY history_id;
```

老周說：「查看觸發器自動留下的狀態紀錄。」

```
 history_id | signup_no | old_state | new_state 
------------+-----------+-----------+-----------
          1 |         1 | 待處理    | 已錄取
          2 |         2 | 待處理    | 已錄取
          3 |         3 | 待處理    | 已錄取
          4 |         5 | 待處理    | 候補
          5 |         6 | 待處理    | 候補
          6 |         7 | 待處理    | 候補
          7 |         2 | 已錄取    | 已取消
          8 |         5 | 候補      | 已錄取
(8 rows)
```

淑芬說：「共有 8 筆狀態變更，前 6 筆是初次分配，最後 2 筆是 M02 取消和 M04 遞補。」

## 第六階段：登記出席並產生彙總

相關文章：[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)、[在同一句統計裡，分開算符合條件的筆數](/posts/pg-26-filter/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[綜合演練十一：供應商交貨績效評比](/posts/pg-181-integrated-supplier-delivery-scorecard/)

```
UPDATE tasting_demo.signups
SET attended=true
WHERE event_id=1 AND state='已錄取'
 AND member IN ('M01','M04')
RETURNING signup_no,member,attended;
```

阿哲說：「活動當天登記出席，M01 和 M04 到場了。」

```
 signup_no | member | attended 
-----------+--------+----------
         1 | M01    | t
         5 | M04    | t
(2 rows)

UPDATE 2
```

老周說：「M01 和遞補成功的 M04 都已登記出席。出席欄位的變更沒有改變報名狀態，所以不會新增狀態紀錄。」

```
COPY (
 SELECT e.event_name,e.capacity,
 count(*) FILTER (WHERE s.state='已錄取') AS accepted,
 count(*) FILTER (WHERE s.state='候補') AS waitlisted,
 count(*) FILTER (WHERE s.state='已取消') AS cancelled,
 count(*) FILTER (WHERE s.attended) AS attended,
 count(*) FILTER (
   WHERE s.state='已錄取' AND NOT s.attended
 ) AS absent
 FROM tasting_demo.events AS e
 LEFT JOIN tasting_demo.signups AS s USING (event_id)
 GROUP BY e.event_id,e.event_name,e.capacity
 ORDER BY e.event_id
) TO STDOUT WITH (FORMAT csv, HEADER);
```

淑芬說：「彙總錄取、候補、取消、出席和未出席人數，匯出 CSV。」

```
event_name,capacity,accepted,waitlisted,cancelled,attended,absent
台北品茶會,3,3,2,1,2,1
```

阿哲說：「錄取 3 人，仍符合三個名額。候補 2 人、取消 1 人；錄取者中 2 人出席，1 人未出席。」

## 第七階段：退回交易並確認原有資料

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
SELECT to_regnamespace('tasting_demo') IS NULL AS demo_removed;
```

阿哲說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，tasting_demo 和裡面的資料表、函式及觸發器都已經不在了。」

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

淑芬說：「M02 取消後由候補第一位的 M04 遞補，錄取人數仍是三人。最後有兩人出席，還有兩人候補。」

阿哲說：「分配名額和取消遞補都先鎖定同一場活動，避免兩個櫃台同時分配相同的名額。ON CONFLICT 可以略過重複報名，直接重複寫入則會被唯一限制擋下。」

老周說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十八篇終端機畫面：綜合演練十二：門市品茶會報名與候補](/images/posts/pg-182-integrated-tea-tasting-waitlist/terminal.png)
