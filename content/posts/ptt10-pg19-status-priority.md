---
title: "PTT 真實問題 × PG 19（十）：同一張單有 Fail、Pending、OK，狀態到底顯示哪一個？"
date: 2026-12-14T12:59:01+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "SQL", "PTT", "GROUP BY", "狀態優先順序", "bool_or", "DISTINCT ON", "enum"]
description: "訂單、工單、檢驗結果依單號彙總時，同一張單底下有 Fail、Pending、OK，報表上只能顯示一個狀態。min(CASE)、bool_or、規則表、array_position、enum、DISTINCT ON、min(ROW) 九種以上的寫法，在 PostgreSQL 19.0 上用 20 萬筆資料互相比對，並談平手、不認識的狀態與如何擋住壞資料。"
cover:
  image: "/images/posts/ptt10-pg19-status-priority/ptt10-hero.png"
  alt: "同一張單的 Fail、Pending、OK：依優先順序只顯示一個狀態"
---

> **PTT 真實問題 × PG 19** 系列第 10 篇。這個系列從 PTT Database 板挑真實的發問，在 PostgreSQL 19.0 上照原樣重現、驗證，再整理成能直接用的寫法。
> 這一篇的原文：[SELECT * FROM x GROUP BY y 語法](https://www.ptt.cc/bbs/Database/M.1513610169.A.634.html)。
> 前幾篇：[（一）同交易 DELETE 後 INSERT 唯一鍵衝突](/posts/ptt01-pg19-delete-insert-unique-violation/)、[（二）LEFT JOIN 的條件放 ON 還是 WHERE](/posts/ptt02-pg19-left-join-on-vs-where/)、[（三）GROUP BY 的不確定性](/posts/ptt03-pg19-group-by-nondeterminism/)、[（四）每組取前 N 筆](/posts/ptt04-pg19-top-n-per-group/)、[（五）用 LAG 找出變化](/posts/ptt05-pg19-lag-change-detection/)、[（六）連續區段與 NULL 往下填](/posts/ptt06-pg19-gaps-islands-fill-down/)、[（七）行列轉置](/posts/ptt07-pg19-pivot-filter-crosstab/)、[（八）區間重疊與 EXCLUDE](/posts/ptt08-pg19-range-overlap-exclude/)、[（九）假日期與年資](/posts/ptt09-pg19-fake-dates-seniority/)。

## 報表上的狀態，時好時壞

品管小陳每天早上要交一份出貨檢驗日報：每張單一列，數量加總，再加一欄「狀態」。

一張單要過好幾關檢驗，每一關各有一筆紀錄：OK、Pending（還在等）、Fail（沒過）。主管的規則很直覺：**只要有一關 Fail，整張單就是 Fail；沒有 Fail 但還有 Pending，整張單是 Pending；全部 OK 才是 OK。**

小陳照著寫了 `GROUP BY 單號`，數量加總沒問題，狀態欄卻怪怪的：同一張單，有時顯示 OK，有時顯示 Fail——明明裡面有一關沒過。他重新整理一次，又變了。

問題不在資料，而在**狀態這個欄位不能「加總」**。加總有現成的 `sum`，但「Fail 比 Pending 重要、Pending 比 OK 重要」這件事，資料庫不知道——除非你把它寫進 SQL。這一篇就是把這條規則寫進 SQL 的各種方法，以及每一種的陷阱。

## 先看結論（白話版）

1. **原貼的寫法在 PG 19 直接報錯**：`status` 既沒放進 `GROUP BY`，也沒有被聚合，錯誤碼 42803。原文用的那個資料庫不報錯，只是「隨便給一筆」（原發問者觀察到「先搶先贏」），這就是狀態時好時壞的來源。
2. **`min(status)`、`max(status)` 照字母排，不是照重要性排**：Fail、OK、Pending 的字母順序，剛好讓兩種取法各錯一張單。
3. **最短的解：把狀態換成數字（Fail=1、Pending=2、OK=3），取最小的，再換回名稱。**
4. **「只要有一筆是 Fail 就 Fail」可以直接用 `bool_or`**，一串 CASE 照優先順序往下問。
5. **規則會變、狀態會增加，就把優先順序放進一張規則表**，查詢用 join 取用；新增一個狀態是 INSERT 一列，不必改任何查詢。
6. **要連同那一筆的其他欄位（哪個步驟失敗、什麼時候）**，用 `DISTINCT ON`、`row_number`、`array_agg(... ORDER BY ...)[1]` 或 `min(ROW(...))`；**同一個優先序有好幾筆（平手）時一定要寫決勝規則**，否則答案取決於資料的實體順序——本篇的 20 萬筆資料裡，39,767 張單有 12,963 張挑到不同的那一筆。
7. **不認識的狀態與 NULL 要先決定政策**：`ELSE 0` 會讓它變成最優先、串尾的 `ELSE 'OK'` 會把整張不認識的單說成 OK、INNER JOIN 規則表會把那些明細連同數量一起丟掉。
8. **擋住壞狀態**：外鍵指到規則表、加 `NOT NULL`（外鍵不管 NULL）、或用 enum 型別。已經髒掉的表用 `NOT VALID` 先擋新資料。
9. **enum 的排序是宣告順序**，`min()` 直接可用；但 `ALTER TYPE ... ADD VALUE` 預設加在最後面（等於優先序最低），而且值加錯位置後沒有辦法搬或刪。
10. **九種寫法在 39,767 張單上互相比對（EXCEPT 兩個方向），差異都是 0。**

![同一張單的 Fail、Pending、OK：依優先順序只顯示一個狀態](/images/posts/ptt10-pg19-status-priority/ptt10-hero.png)

---

## 一、原貼：照原樣重現

原文的資料只有 8 列：三張單 A、B、C，每列有單價 `unit`、數量 `quantity`、狀態 `status`。想要的是同一個單號下數量加總，狀態依 Fail > Pending > OK 顯示。

```sql
CREATE TABLE t_orig (id text, unit int, quantity int, status text);
INSERT INTO t_orig VALUES
 ('A', 10, 10, 'OK'),
 ('A', 10, 20, 'Pending'),
 ('A', 20, 10, 'OK'),
 ('B', 10, 10, 'OK'),
 ('B', 10, 10, 'Fail'),
 ('C', 10, 10, 'OK'),
 ('C', 10, 10, 'OK'),
 ('C', 10, 10, 'OK');

SELECT id, sum(unit * quantity) AS total FROM t_orig GROUP BY id ORDER BY id;
```

```text
 id | total
----+-------
 A  |   500
 B  |   200
 C  |   300
```

加總沒有問題。原貼的查詢是這樣（欄位名稱 `count` 照原文）：

```sql
-- 預期會出錯：原貼的寫法
SELECT id, sum(unit * quantity) AS count, status FROM t_orig GROUP BY id;
```

```text
ERROR:  42803: column "t_orig.status" must appear in the GROUP BY clause or be used in an aggregate function
```

PG 一向不接受這種寫法：每一個沒放進 `GROUP BY` 的欄位，都必須被聚合函數包起來。原文用的資料庫允許它，代價是 A 單底下有 OK 也有 Pending，它「先搶先贏」，給你碰到的第一筆（[第三篇](/posts/ptt03-pg19-group-by-nondeterminism/)談過這種不確定性）。

原發問者後來自己找到的方法，是在子查詢裡先 ORDER BY 再分組。這在 PG 一樣不行，排序不會讓沒聚合的欄位變成合法：

```sql
-- 預期會出錯：把 ORDER BY 包進子查詢
SELECT id, sum(unit * quantity) AS count, status
FROM (SELECT * FROM t_orig
      ORDER BY CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 ELSE 3 END) x
GROUP BY id;
```

```text
ERROR:  42803: column "x.status" must appear in the GROUP BY clause or be used in an aggregate function
```

## 二、最短的解：換成數字，取最小

最直覺的做法是 `min(status)` 或 `max(status)`。先看看會發生什麼事：

```sql
SELECT id, sum(unit * quantity) AS total,
       min(status) AS min_status, max(status) AS max_status
FROM t_orig GROUP BY id ORDER BY id;
```

```text
 id | total | min_status | max_status
----+-------+------------+------------
 A  |   500 | OK         | Pending
 B  |   200 | Fail       | OK
 C  |   300 | OK         | OK
```

文字的大小是**字母順序**：Fail < OK < Pending。想要 Pending 勝過 OK，得用 `max`（A 對了）；想要 Fail 勝過 OK，得用 `min`（B 對了）。兩邊不能同時成立——因為優先順序根本不是字母順序。

做法是先把狀態換成能比大小的數字，取最小（最優先），再換回名稱：

```sql
SELECT id,
       sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[
         min(CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 WHEN 'OK' THEN 3 END)
       ] AS status
FROM t_orig GROUP BY id ORDER BY id;
```

```text
 id | total | status
----+-------+---------
 A  |   500 | Pending
 B  |   200 | Fail
 C  |   300 | OK
```

`CASE` 把狀態變成 1、2、3，`min` 取最小的，`(ARRAY[...])[n]` 用位置把數字換回名稱。三張單都對了。

> 原貼底下有一則回覆建議「用數值表達，fail=0」。**換成數字的方向是對的，但數字要拿去比大小，不是乘進 `sum`。**如果真的把 Fail 換成 0 乘進加總，Fail 那一筆的數量就被抹掉了：

```sql
SELECT id,
       sum(unit * quantity) AS right_total,
       sum(unit * quantity * CASE status WHEN 'Fail' THEN 0 ELSE 1 END) AS multiplied_total
FROM t_orig GROUP BY id ORDER BY id;
```

```text
 id | right_total | multiplied_total
----+-------------+------------------
 A  |         500 |              500
 B  |         200 |              100
 C  |         300 |              300
```

B 單的合計從 200 變成 100。狀態與數量是兩件事：數量照常 `sum`，狀態另外用 `min` 取。

## 三、「只要有一筆是 X 就是 X」：bool_or

主管的規則本來就是文字：有 Fail 就 Fail，否則有 Pending 就 Pending，否則 OK。可以原樣翻成 SQL：

```sql
SELECT id,
       sum(unit * quantity) AS total,
       CASE WHEN bool_or(status = 'Fail')    THEN 'Fail'
            WHEN bool_or(status = 'Pending') THEN 'Pending'
            ELSE 'OK' END AS status
FROM t_orig GROUP BY id ORDER BY id;
```

結果與上一節完全一樣。用 `count(*) FILTER (WHERE ...)` 也可以，好處是順便把「有幾筆 Fail」一起帶出來給報表用：

```sql
SELECT id,
       sum(unit * quantity) AS total,
       count(*) FILTER (WHERE status = 'Fail')    AS fails,
       count(*) FILTER (WHERE status = 'Pending') AS pendings,
       CASE WHEN count(*) FILTER (WHERE status = 'Fail') > 0    THEN 'Fail'
            WHEN count(*) FILTER (WHERE status = 'Pending') > 0 THEN 'Pending'
            ELSE 'OK' END AS status
FROM t_orig GROUP BY id ORDER BY id;
```

```text
 id | total | fails | pendings | status
----+-------+-------+----------+---------
 A  |   500 |     0 |        1 | Pending
 B  |   200 |     1 |        0 | Fail
 C  |   300 |     0 |        0 | OK
```

（[第七篇](/posts/ptt07-pg19-pivot-filter-crosstab/)談過 `FILTER`。）兩種寫法等價；注意最後那個 `ELSE 'OK'`，第八節會回來談它的風險。

## 四、規則放進表裡：查表

CASE 寫法有個不方便：優先順序寫死在每一個查詢裡。哪天多一個狀態 Hold，所有報表都要改。把規則放進一張表，查詢去查它：

```sql
CREATE TABLE status_rank (status text PRIMARY KEY, prio int NOT NULL UNIQUE);
INSERT INTO status_rank VALUES ('Fail', 1), ('Pending', 2), ('OK', 3);

SELECT o.id,
       sum(o.unit * o.quantity) AS total,
       (array_agg(r.status ORDER BY r.prio))[1] AS status
FROM t_orig o
LEFT JOIN status_rank r USING (status)
GROUP BY o.id ORDER BY o.id;
```

結果同樣是 A Pending、B Fail、C OK。`array_agg(... ORDER BY r.prio)` 把這張單的狀態依優先序排好、組成陣列，`[1]` 取第一個；也就是「優先序最前面的那一個」。

把它包成 view，報表只看 view：

```sql
CREATE VIEW orig_status AS
SELECT o.id, sum(o.unit * o.quantity) AS total,
       (array_agg(r.status ORDER BY r.prio NULLS LAST))[1] AS status
FROM t_orig o LEFT JOIN status_rank r USING (status)
GROUP BY o.id;
```

現在試試「規則是資料」的好處：多一個狀態 Hold，優先序在 Fail 與 Pending 之間；順手把原本的 1、2、3 乘 10，留出空位好以後再插入。試完還原：

```sql
BEGIN;
UPDATE status_rank SET prio = prio * 10;
INSERT INTO status_rank VALUES ('Hold', 15);
INSERT INTO t_orig VALUES ('A', 10, 5, 'Hold');
SELECT * FROM status_rank ORDER BY prio;
SELECT * FROM orig_status ORDER BY id;
ROLLBACK;
```

```text
 status  | prio
---------+------
 Fail    |   10
 Hold    |   15
 Pending |   20
 OK      |   30

 id | total | status
----+-------+--------
 A  |   550 | Hold
 B  |   200 | Fail
 C  |   300 | OK
```

查詢一個字都沒改，A 單就因為多了一筆 Hold 而顯示 Hold，合計也多了 50。規則要調整優先順序，也只是 UPDATE 規則表。

## 五、array_position 與 enum

兩個介於「CASE 寫死」與「規則表」之間的寫法。

**array_position**：把優先順序寫成一個陣列，用位置當數字。找不到時回傳 NULL：

```sql
SELECT id,
       sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[
         min(array_position(ARRAY['Fail', 'Pending', 'OK'], status))
       ] AS status
FROM t_orig GROUP BY id ORDER BY id;
```

結果相同。好處是優先順序只寫一個陣列（雖然這裡寫了兩次，實際可以放進函數或用 CTE 帶進來）；壞處是不在陣列裡的狀態會得到 NULL，同樣要想清楚（第八節）。

**enum 型別**：狀態本身就是有順序的型別，宣告時的順序就是排序。`min()`、`max()` 直接可用：

```sql
CREATE TYPE status_e AS ENUM ('Fail', 'Pending', 'OK');
SELECT a, b, a < b AS a_lt_b
FROM (VALUES ('Fail'::status_e, 'OK'::status_e), ('Pending', 'OK'), ('Fail', 'Pending')) v(a, b);
```

```text
    a    |    b    | a_lt_b
---------+---------+--------
 Fail    | OK      | t
 Pending | OK      | t
 Fail    | Pending | t
```

後面第六節的大表會用到它。enum 看起來最簡潔，但它的排序有一個很大的陷阱，第六節的最後一段專門講。

## 六、換成 20 萬筆，九種寫法互相比對

小例子看不出差別，換成像樣的資料量：20 萬筆明細、約 4 萬張單，狀態分佈大約 75% OK、20% Pending、5% Fail。資料用雜湊函數產生，每次跑結果都一樣：

```sql
CREATE TABLE step (
  id        int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ticket_id int NOT NULL,
  unit      int NOT NULL,
  quantity  int NOT NULL,
  status    text NOT NULL REFERENCES status_rank (status),
  ts        timestamptz NOT NULL,
  step_name text NOT NULL
);
INSERT INTO step (ticket_id, unit, quantity, status, ts, step_name)
SELECT abs(hashint4(i)) % 40000 + 1,
       10 * (1 + abs(hashint4(i * 3)) % 3),
       1 + abs(hashint4(i * 5)) % 30,
       CASE WHEN abs(hashint4(i * 7 + 3)) % 100 < 5  THEN 'Fail'
            WHEN abs(hashint4(i * 7 + 3)) % 100 < 25 THEN 'Pending'
            ELSE 'OK' END,
       timestamptz '2026-01-01 00:00+08' + (abs(hashint4(i * 13 + 1)) % 2592000) * interval '1 second',
       'S' || (1 + abs(hashint4(i * 11)) % 8)
FROM generate_series(1, 200000) AS g(i);
CREATE INDEX step_ticket_idx ON step (ticket_id);
CREATE TABLE ticket AS SELECT DISTINCT ticket_id AS id FROM step;
ALTER TABLE ticket ADD PRIMARY KEY (id);
ANALYZE step; ANALYZE ticket;

SELECT status, count(*) FROM step GROUP BY status ORDER BY 2 DESC;
SELECT count(*) AS step_rows, count(DISTINCT ticket_id) AS tickets FROM step;
```

```text
 status  | count
---------+--------
 OK      | 149878
 Pending |  40119
 Fail    |  10003

 step_rows | tickets
-----------+---------
    200000 |   39767
```

（注意 `status` 欄位有外鍵指向剛才的規則表——這是第九節的伏筆。）

接著把「每張單一個狀態」用九種寫法各做一次，各存成暫存表。前四種是這篇前面講過的：

```sql
-- 1 min(CASE)
CREATE TEMP TABLE r_case AS
SELECT ticket_id, sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[
         min(CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 WHEN 'OK' THEN 3 END)
       ] AS status
FROM step GROUP BY ticket_id;

-- 2 bool_or
CREATE TEMP TABLE r_boolor AS
SELECT ticket_id, sum(unit * quantity) AS total,
       CASE WHEN bool_or(status = 'Fail')    THEN 'Fail'
            WHEN bool_or(status = 'Pending') THEN 'Pending'
            ELSE 'OK' END AS status
FROM step GROUP BY ticket_id;

-- 3 規則表：先取每張單最小的 prio，再換回名稱
CREATE TEMP TABLE r_lookup AS
WITH g AS (
  SELECT s.ticket_id, sum(s.unit * s.quantity) AS total, min(r.prio) AS prio
  FROM step s JOIN status_rank r USING (status)
  GROUP BY s.ticket_id
)
SELECT g.ticket_id, g.total, r.status
FROM g JOIN status_rank r USING (prio);

-- 4 array_position
CREATE TEMP TABLE r_arraypos AS
SELECT ticket_id, sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[
         min(array_position(ARRAY['Fail', 'Pending', 'OK'], status))
       ] AS status
FROM step GROUP BY ticket_id;
```

第 5 種是 enum（這張表把 `status` 轉成 `status_e`）；第 6、7 種是挑出每張單最優先的那一列，再把加總另外算好湊上去：

```sql
-- 5 enum：min() 直接用
CREATE TABLE step_e AS
SELECT id, ticket_id, unit, quantity, status::status_e AS status, ts, step_name FROM step;
CREATE TEMP TABLE r_enum AS
SELECT ticket_id, sum(unit * quantity) AS total, min(status)::text AS status
FROM step_e GROUP BY ticket_id;

-- 6 DISTINCT ON：每張單依優先序取第一列
CREATE TEMP TABLE r_distinct AS
SELECT d.ticket_id, a.total, d.status
FROM (SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.status
      FROM step s JOIN status_rank r USING (status)
      ORDER BY s.ticket_id, r.prio) d
JOIN (SELECT ticket_id, sum(unit * quantity) AS total FROM step GROUP BY ticket_id) a
  USING (ticket_id);

-- 7 row_number：先用視窗函數算好合計，再取每張單的第 1 名
CREATE TEMP TABLE r_window AS
SELECT ticket_id, total, status
FROM (SELECT s.ticket_id, s.status,
             sum(s.unit * s.quantity) OVER (PARTITION BY s.ticket_id) AS total,
             row_number() OVER (PARTITION BY s.ticket_id ORDER BY r.prio, s.ts, s.id) AS rn
      FROM step s JOIN status_rank r USING (status)) q
WHERE rn = 1;
```

最後兩種從 `ticket` 這張「單」的清單出發，每張單各自去明細裡找：

```sql
-- 8 LATERAL + LIMIT 1
CREATE TEMP TABLE r_lateral AS
SELECT t.id AS ticket_id, a.total, w.status
FROM ticket t
CROSS JOIN LATERAL (SELECT sum(unit * quantity) AS total FROM step WHERE ticket_id = t.id) a
CROSS JOIN LATERAL (SELECT s.status FROM step s JOIN status_rank r USING (status)
                    WHERE s.ticket_id = t.id ORDER BY r.prio LIMIT 1) w;

-- 9 EXISTS：有沒有 Fail、有沒有 Pending
CREATE TEMP TABLE r_exists AS
SELECT t.id AS ticket_id,
       (SELECT sum(unit * quantity) FROM step WHERE ticket_id = t.id) AS total,
       CASE WHEN EXISTS (SELECT 1 FROM step WHERE ticket_id = t.id AND status = 'Fail')    THEN 'Fail'
            WHEN EXISTS (SELECT 1 FROM step WHERE ticket_id = t.id AND status = 'Pending') THEN 'Pending'
            ELSE 'OK' END AS status
FROM ticket t;
```

先看結果的分佈，再用一個**獨立的簡單算法**驗證（完全不碰這九種寫法）：

```sql
SELECT status, count(*) AS tickets FROM r_case GROUP BY status ORDER BY status;

SELECT count(DISTINCT ticket_id) AS tickets_with_fail FROM step WHERE status = 'Fail';

SELECT count(DISTINCT s.ticket_id) AS tickets_pending_without_fail
FROM step s
WHERE s.status = 'Pending'
  AND NOT EXISTS (SELECT 1 FROM step f WHERE f.ticket_id = s.ticket_id AND f.status = 'Fail');
```

```text
 status  | tickets
---------+---------
 Fail    |    8851
 OK      |   11299
 Pending |   19617

 tickets_with_fail
-------------------
              8851

 tickets_pending_without_fail
------------------------------
                        19617
```

8,851 + 19,617 + 11,299 = 39,767 張單，與前面的單數吻合；「有 Fail 的單」和「有 Pending 且沒有 Fail 的單」兩個獨立算出的數字，和九種寫法算出的一致。再用 `EXCEPT` 兩個方向，把其他八種和第 1 種逐列比對（合計與狀態都要一樣）：

```sql
SELECT 'r_boolor' AS method,
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_boolor) q) AS case_minus_m,
       (SELECT count(*) FROM (SELECT * FROM r_boolor EXCEPT SELECT * FROM r_case) q) AS m_minus_case
UNION ALL SELECT 'r_lookup',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_lookup) q),
       (SELECT count(*) FROM (SELECT * FROM r_lookup EXCEPT SELECT * FROM r_case) q)
UNION ALL SELECT 'r_arraypos',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_arraypos) q),
       (SELECT count(*) FROM (SELECT * FROM r_arraypos EXCEPT SELECT * FROM r_case) q)
UNION ALL SELECT 'r_enum',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_enum) q),
       (SELECT count(*) FROM (SELECT * FROM r_enum EXCEPT SELECT * FROM r_case) q)
UNION ALL SELECT 'r_distinct',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_distinct) q),
       (SELECT count(*) FROM (SELECT * FROM r_distinct EXCEPT SELECT * FROM r_case) q)
UNION ALL SELECT 'r_window',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_window) q),
       (SELECT count(*) FROM (SELECT * FROM r_window EXCEPT SELECT * FROM r_case) q)
UNION ALL SELECT 'r_lateral',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_lateral) q),
       (SELECT count(*) FROM (SELECT * FROM r_lateral EXCEPT SELECT * FROM r_case) q)
UNION ALL SELECT 'r_exists',
       (SELECT count(*) FROM (SELECT * FROM r_case EXCEPT SELECT * FROM r_exists) q),
       (SELECT count(*) FROM (SELECT * FROM r_exists EXCEPT SELECT * FROM r_case) q);
```

```text
   method   | case_minus_m | m_minus_case
------------+--------------+--------------
 r_boolor   |            0 |            0
 r_lookup   |            0 |            0
 r_arraypos |            0 |            0
 r_enum     |            0 |            0
 r_distinct |            0 |            0
 r_window   |            0 |            0
 r_lateral  |            0 |            0
 r_exists   |            0 |            0
```

八個比對全是 0：**九種寫法在 39,767 張單上，合計與狀態完全一樣。**

![九種寫法比對：結果完全一致](/images/posts/ptt10-pg19-status-priority/ptt10-methods.png)

### enum 的陷阱：新增狀態加在哪裡

enum 的排序是**宣告順序**，不是字母順序。新增一個值時，位置由 `ADD VALUE` 決定。先用一個示範用的型別（和上面的 `status_e` 分開）：

```sql
CREATE TYPE status_demo AS ENUM ('Fail', 'Pending', 'OK');
SELECT enumlabel, enumsortorder FROM pg_enum
WHERE enumtypid = 'status_demo'::regtype ORDER BY enumsortorder;
```

```text
 enumlabel | enumsortorder
-----------+---------------
 Fail      |             1
 Pending   |             2
 OK        |             3
```

現在要加一個比 Pending 更嚴重的 Blocked。先看看在同一個交易裡能不能馬上用：

```sql
-- 預期會出錯：新加的 enum 值，在同一個交易內不能使用
BEGIN;
ALTER TYPE status_demo ADD VALUE 'Blocked';
SELECT 'Blocked'::status_demo;
ROLLBACK;
```

```text
ERROR:  55P04: unsafe use of new value "Blocked" of enum type status_demo
```

新值必須先提交，之後才能用。所以實際做的時候，是獨立的一句（沒寫位置）：

```sql
-- 另一個交易
ALTER TYPE status_demo ADD VALUE 'Blocked';
SELECT enumlabel, enumsortorder FROM pg_enum
WHERE enumtypid = 'status_demo'::regtype ORDER BY enumsortorder;
SELECT min(s) AS min_s, max(s) AS max_s
FROM (VALUES ('Blocked'::status_demo), ('Pending'), ('OK')) v(s);
```

```text
 enumlabel | enumsortorder
-----------+---------------
 Fail      |             1
 Pending   |             2
 OK        |             3
 Blocked   |             4

  min_s  |  max_s
---------+---------
 Pending | Blocked
```

**Blocked 被接在最後面，排在 OK 後面**。照優先順序取最小，Pending 與 Blocked 同時出現時，選到的是 Pending——比較嚴重的 Blocked 反而輸了。這才是 `ADD VALUE` 預設的行為，也是最容易漏掉的一點。

正確的做法是用 `BEFORE` 或 `AFTER` 指定位置。這裡再加一個 Hold，放在 Pending 前面：

```sql
-- 另一個交易
ALTER TYPE status_demo ADD VALUE 'Hold' BEFORE 'Pending';
SELECT enumlabel, enumsortorder FROM pg_enum
WHERE enumtypid = 'status_demo'::regtype ORDER BY enumsortorder;
```

```text
 enumlabel | enumsortorder
-----------+---------------
 Fail      |             1
 Hold      |           1.5
 Pending   |             2
 OK        |             3
 Blocked   |             4
```

Hold 得到 1.5，插在中間，這次對了。可是已經接錯位置的 Blocked 呢？PG 沒有搬動的指令，也不能刪除一個 enum 值：

```sql
-- 預期會出錯：enum 值不能刪
ALTER TYPE status_demo DROP VALUE 'Blocked';
```

```text
ERROR:  0A000: dropping an enum value is not implemented
```

唯一的辦法是重建一個型別，再把欄位轉過去（整張表會被重寫）：

```sql
CREATE TABLE d1 (id int, s status_demo);
INSERT INTO d1 VALUES (1, 'Blocked'), (2, 'Pending'), (3, 'Fail'), (4, 'OK');
CREATE TYPE status_demo2 AS ENUM ('Fail', 'Blocked', 'Hold', 'Pending', 'OK');
ALTER TABLE d1 ALTER COLUMN s TYPE status_demo2 USING s::text::status_demo2;
SELECT id, s FROM d1 ORDER BY s;
```

```text
 id |    s
----+---------
  3 | Fail
  1 | Blocked
  2 | Pending
  4 | OK
```

另外要記得：把 enum `::text` 再排序，是**字母順序**（Blocked、Fail、Hold、OK、Pending），不是優先順序。

所以 enum 適合「狀態很少改、順序一開始就想清楚」的情況；狀態會增減、順序可能調整的，規則表比較有彈性。

## 七、要連同那一筆的其他欄位

報表常常不只要狀態，還要「是哪一步失敗、什麼時候」。這時要的是**最優先的那一整列**，不只是狀態名稱。用一張小表看清楚（單 1 有兩筆 Fail，單 2 有兩筆 Fail 而且同一秒）：

```sql
CREATE TABLE step_tie (id int, ticket_id int, status text, ts timestamptz, step_name text, note text);
INSERT INTO step_tie VALUES
 (1, 1, 'OK',      '2026-12-14 09:00+08', 'S1', NULL),
 (2, 1, 'Fail',    '2026-12-14 09:10+08', 'S2', 'timeout'),
 (3, 1, 'Fail',    '2026-12-14 09:05+08', 'S3', 'disk full'),
 (4, 1, 'Pending', '2026-12-14 09:20+08', 'S4', NULL),
 (5, 2, 'Fail',    '2026-12-14 10:00+08', 'S1', 'bad label'),
 (6, 2, 'Fail',    '2026-12-14 10:00+08', 'S2', 'bad barcode'),
 (7, 3, 'OK',      '2026-12-14 11:00+08', 'S1', NULL),
 (8, 3, 'Pending', '2026-12-14 11:05+08', 'S2', NULL);
```

單 1 的 Fail 有兩筆（S2 在 09:10、S3 在 09:05），「這張單失敗在哪一步」就有兩個合理答案。這叫**平手（ties）**：同一個優先序有好幾筆。

### DISTINCT ON 與 row_number

`DISTINCT ON` 依 `ORDER BY` 排好後，每組取第一列。平手時要靠 `ORDER BY` 後面的欄位決勝：

```sql
-- 平手時取「最早」那一筆
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.status, s.step_name, s.ts, s.note
FROM step_tie s JOIN status_rank r USING (status)
ORDER BY s.ticket_id, r.prio, s.ts, s.id;

-- 平手時取「最近」那一筆
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.status, s.step_name, s.ts, s.note
FROM step_tie s JOIN status_rank r USING (status)
ORDER BY s.ticket_id, r.prio, s.ts DESC, s.id DESC;
```

```text
 ticket_id | status  | step_name |           ts           |   note
-----------+---------+-----------+------------------------+-----------
         1 | Fail    | S3        | 2026-12-14 09:05:00+08 | disk full
         2 | Fail    | S1        | 2026-12-14 10:00:00+08 | bad label
         3 | Pending | S2        | 2026-12-14 11:05:00+08 |

 ticket_id | status  | step_name |           ts           |    note
-----------+---------+-----------+------------------------+-------------
         1 | Fail    | S2        | 2026-12-14 09:10:00+08 | timeout
         2 | Fail    | S2        | 2026-12-14 10:00:00+08 | bad barcode
         3 | Pending | S2        | 2026-12-14 11:05:00+08 |
```

單 1 取最早是 S3（disk full）、取最近是 S2（timeout）。單 2 兩筆 Fail 連時間都一樣，只剩 `id` 能決勝。**「最早還是最近」是業務要決定的事，不是資料庫的事**；但一定要有人決定，並且最後補上一個唯一的欄位（通常是 `id`）當最終決勝，答案才是確定的。

### 沒寫決勝規則會怎樣

很多人寫 `ORDER BY ticket_id, r.prio` 就收工，想說反正狀態都是 Fail。狀態確實不變，但**被挑中的那一列**會變。證明方式：把同一份資料倒著存一份（實體順序相反），各做一次沒有決勝規則的 `DISTINCT ON`：

```sql
CREATE TEMP TABLE step_rev AS SELECT * FROM step ORDER BY id DESC;

CREATE TEMP TABLE pick_a AS
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.id
FROM step s JOIN status_rank r USING (status) ORDER BY s.ticket_id, r.prio;
CREATE TEMP TABLE pick_b AS
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.id
FROM step_rev s JOIN status_rank r USING (status) ORDER BY s.ticket_id, r.prio;

SELECT count(*) AS tickets_picked_differently
FROM (SELECT * FROM pick_a EXCEPT SELECT * FROM pick_b) q;

SELECT count(*) AS status_differs
FROM pick_a a JOIN pick_b b USING (ticket_id)
JOIN step sa ON sa.id = a.id JOIN step sb ON sb.id = b.id
WHERE sa.status <> sb.status;
```

```text
 tickets_picked_differently
----------------------------
                      12963

 status_differs
----------------
              0
```

39,767 張單裡有 **12,963 張挑到不同的明細列**，但狀態不同的有 0 張。也就是說只要報表上只有「狀態」，沒寫決勝規則也看不出問題；等到哪天加上「失敗的步驟」或「失敗時間」，每次重跑報表都可能不一樣——而且不會報錯。

![平手：同一張單兩筆 Fail，要有決勝規則](/images/posts/ptt10-pg19-status-priority/ptt10-ties.png)

### 另外三種取整列的寫法

**`array_agg(... ORDER BY ...)[1]`**：先把整列依優先序排好放進陣列，取第一個，整列或欄位都能取：

```sql
SELECT ticket_id,
       ((array_agg(s ORDER BY r.prio, s.ts, s.id))[1]).step_name AS step_name,
       ((array_agg(s ORDER BY r.prio, s.ts, s.id))[1]).note      AS note
FROM step_tie s JOIN status_rank r USING (status)
GROUP BY ticket_id ORDER BY ticket_id;
```

```text
 ticket_id | step_name |   note
-----------+-----------+-----------
         1 | S3        | disk full
         2 | S1        | bad label
         3 | S2        |
```

**`min(ROW(...))`**：把「優先序、時間、id」包成一個 ROW 取最小，ROW 會由左到右逐欄比較。這在 PG 19.0 可以直接用：

```sql
SELECT ticket_id, min(ROW(r.prio, s.ts, s.id)) AS best
FROM step_tie s JOIN status_rank r USING (status)
GROUP BY ticket_id ORDER BY ticket_id;
```

```text
 ticket_id |              best
-----------+--------------------------------
         1 | (1,"2026-12-14 09:05:00+08",3)
         2 | (1,"2026-12-14 10:00:00+08",5)
         3 | (2,"2026-12-14 11:05:00+08",8)
```

（官方文件說明 `min`、`max` 可用於含有可排序型別的複合型別；我是在 19.0 上實測。）可是它回傳的是匿名的 `record`，欄位取不出來：

```sql
-- 預期會出錯：匿名 record 取不出欄位
SELECT ticket_id, (min(ROW(r.prio, s.ts, s.id))).id
FROM step_tie s JOIN status_rank r USING (status) GROUP BY ticket_id;
```

```text
ERROR:  42703: could not identify column "id" in record data type
```

繞法是先轉成文字，再轉成一個具名的複合型別，就能取欄位：

```sql
CREATE TYPE pick_t AS (prio int, ts timestamptz, id int);

SELECT ticket_id, (best).prio, (best).ts, (best).id
FROM (SELECT ticket_id, min(ROW(r.prio, s.ts, s.id))::text::pick_t AS best
      FROM step_tie s JOIN status_rank r USING (status)
      GROUP BY ticket_id) x
ORDER BY ticket_id;
```

```text
 ticket_id | prio |           ts           | id
-----------+------+------------------------+----
         1 |    1 | 2026-12-14 09:05:00+08 |  3
         2 |    1 | 2026-12-14 10:00:00+08 |  5
         3 |    2 | 2026-12-14 11:05:00+08 |  8
```

（record 比較時 NULL 排在任何值的後面：對 `(1,NULL)` 與 `(1,5)` 兩列取 `min` 得到 `(1,5)`，取 `max` 得到 `(1,)`。）

**`min(ARRAY[...])`**：整數陣列也能比大小，由左到右逐元素。把時間換成秒數，三個欄位都是整數就能用：

```sql
SELECT ticket_id,
       (min(ARRAY[r.prio::bigint, extract(epoch FROM s.ts)::bigint, s.id]))[3] AS picked_id
FROM step_tie s JOIN status_rank r USING (status)
GROUP BY ticket_id ORDER BY ticket_id;
```

```text
 ticket_id | picked_id
-----------+-----------
         1 |         3
         2 |         5
         3 |         8
```

這兩種「單一聚合取整列」寫法能用，但看起來比較繞。要整列時，`DISTINCT ON` 與 `array_agg(...)[1]` 通常最好讀。

最後在大表上，把六種取整列的寫法挑出來的明細 `id` 互相比對：

```sql
CREATE TEMP TABLE w_distinct AS
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.id
FROM step s JOIN status_rank r USING (status)
ORDER BY s.ticket_id, r.prio, s.ts, s.id;

CREATE TEMP TABLE w_window AS
SELECT ticket_id, id FROM (
  SELECT s.ticket_id, s.id,
         row_number() OVER (PARTITION BY s.ticket_id ORDER BY r.prio, s.ts, s.id) AS rn
  FROM step s JOIN status_rank r USING (status)) q
WHERE rn = 1;

CREATE TEMP TABLE w_array AS
SELECT ticket_id, ((array_agg(s ORDER BY r.prio, s.ts, s.id))[1]).id AS id
FROM step s JOIN status_rank r USING (status)
GROUP BY ticket_id;

CREATE TEMP TABLE w_lateral AS
SELECT t.id AS ticket_id, w.id
FROM ticket t
CROSS JOIN LATERAL (SELECT s.id FROM step s JOIN status_rank r USING (status)
                    WHERE s.ticket_id = t.id ORDER BY r.prio, s.ts, s.id LIMIT 1) w;

CREATE TEMP TABLE w_minarr AS
SELECT ticket_id, (min(ARRAY[r.prio::bigint, extract(epoch FROM s.ts)::bigint, s.id]))[3]::int AS id
FROM step s JOIN status_rank r USING (status)
GROUP BY ticket_id;

CREATE TEMP TABLE w_minrow AS
SELECT ticket_id, (min(ROW(r.prio, s.ts, s.id))::text::pick_t).id AS id
FROM step s JOIN status_rank r USING (status)
GROUP BY ticket_id;

SELECT 'w_window' AS method,
       (SELECT count(*) FROM (SELECT * FROM w_distinct EXCEPT SELECT * FROM w_window) q) AS distinct_minus_m,
       (SELECT count(*) FROM (SELECT * FROM w_window EXCEPT SELECT * FROM w_distinct) q) AS m_minus_distinct
UNION ALL SELECT 'w_array',
       (SELECT count(*) FROM (SELECT * FROM w_distinct EXCEPT SELECT * FROM w_array) q),
       (SELECT count(*) FROM (SELECT * FROM w_array EXCEPT SELECT * FROM w_distinct) q)
UNION ALL SELECT 'w_lateral',
       (SELECT count(*) FROM (SELECT * FROM w_distinct EXCEPT SELECT * FROM w_lateral) q),
       (SELECT count(*) FROM (SELECT * FROM w_lateral EXCEPT SELECT * FROM w_distinct) q)
UNION ALL SELECT 'w_minarr',
       (SELECT count(*) FROM (SELECT * FROM w_distinct EXCEPT SELECT * FROM w_minarr) q),
       (SELECT count(*) FROM (SELECT * FROM w_minarr EXCEPT SELECT * FROM w_distinct) q)
UNION ALL SELECT 'w_minrow',
       (SELECT count(*) FROM (SELECT * FROM w_distinct EXCEPT SELECT * FROM w_minrow) q),
       (SELECT count(*) FROM (SELECT * FROM w_minrow EXCEPT SELECT * FROM w_distinct) q);
```

```text
  method   | distinct_minus_m | m_minus_distinct
-----------+------------------+------------------
 w_window  |                0 |                0
 w_array   |                0 |                0
 w_lateral |                0 |                0
 w_minarr  |                0 |                0
 w_minrow  |                0 |                0
```

六種寫法（含完整決勝規則）挑出的明細完全相同。

### 「全部都 OK」與「有任何一筆 Fail」

這類條件也常見。`bool_and` 問「是不是每一筆都是 OK」，`bool_or` 和 `EXISTS` 問「有沒有一筆是 Fail」：

```sql
SELECT count(*) AS all_ok_tickets
FROM (SELECT ticket_id FROM step GROUP BY ticket_id HAVING bool_and(status = 'OK')) q;

SELECT count(*) AS any_fail_by_bool_or
FROM (SELECT ticket_id FROM step GROUP BY ticket_id HAVING bool_or(status = 'Fail')) q;

SELECT count(*) AS any_fail_by_exists
FROM ticket t WHERE EXISTS (SELECT 1 FROM step s WHERE s.ticket_id = t.id AND s.status = 'Fail');
```

```text
 all_ok_tickets
----------------
          11299

 any_fail_by_bool_or
---------------------
                8851

 any_fail_by_exists
--------------------
               8851
```

全 OK 的 11,299 張，和前面九種寫法算出的 OK 張數相同；有 Fail 的 8,851 張，兩種問法一致。

## 八、不認識的狀態與 NULL

真實的資料不會乖乖只有三種狀態。有人手動輸入了 `fail`（小寫）、有人填了 `Skipped`、有人留空。每一種寫法碰到這些值，反應都不一樣。用一個小例子：

```sql
CREATE TABLE t_unk (ord int, id text, unit int, quantity int, status text);
INSERT INTO t_unk VALUES
 (1, 'A', 10, 10, 'OK'),      (2, 'A', 10, 20, 'Skipped'),
 (3, 'B', 10, 10, 'Pending'), (4, 'B', 10, 10, NULL), (5, 'B', 10, 30, 'OK'),
 (6, 'C', 10, 10, 'Skipped'), (7, 'C', 10, 10, NULL),
 (8, 'D', 10, 10, 'fail'),    (9, 'D', 10, 10, 'OK'),
 (10, 'E', 10, 10, 'Fail'),   (11, 'E', 10, 40, 'Skipped');
```

A 有 OK 和不認識的 Skipped；B 有 Pending、NULL、OK；C 全是不認識的；D 是小寫的 `fail` 加 OK；E 有 Fail 和 Skipped。

**寫法一：`CASE` 沒寫 `ELSE`**，不認識的變成 NULL，`min` 會略過 NULL：

```sql
SELECT id, sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[min(CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 WHEN 'OK' THEN 3 END)] AS status
FROM t_unk GROUP BY id ORDER BY id;
```

```text
 id | total | status
----+-------+---------
 A  |   300 | OK
 B  |   500 | Pending
 C  |   200 |
 D  |   200 | OK
 E  |   500 | Fail
```

不認識的被略過；C 全是不認識的，所以狀態是 NULL（「無法判斷」），這個結果是誠實的。但請注意 D：小寫的 `fail` 被當成不認識而略過，D 單顯示 OK——**一個真正的失敗被藏起來了**。

**寫法二：`ELSE 0`** 看起來很謹慎，想說「不認識的先排最前面引起注意」，結果：

```sql
SELECT id, sum(unit * quantity) AS total,
       min(CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 WHEN 'OK' THEN 3 ELSE 0 END) AS prio
FROM t_unk GROUP BY id ORDER BY id;
```

```text
 id | total | prio
----+-------+------
 A  |   300 |    0
 B  |   500 |    0
 C  |   200 |    0
 D  |   200 |    0
 E  |   500 |    0
```

每一張單都有至少一筆不認識的明細，所以**全部都變成 0（最優先）**，E 的真正 Fail 也被蓋過去了。如果真要「不認識的要被看見」，應該另外標記，而不是讓它去搶優先序。

**寫法三：bool_or 串尾的 `ELSE 'OK'`**：

```sql
SELECT id,
       CASE WHEN bool_or(status = 'Fail')    THEN 'Fail'
            WHEN bool_or(status = 'Pending') THEN 'Pending'
            ELSE 'OK' END AS status_else_ok,
       CASE WHEN bool_or(status = 'Fail')    THEN 'Fail'
            WHEN bool_or(status = 'Pending') THEN 'Pending'
            WHEN bool_or(status = 'OK')      THEN 'OK' END AS status_no_else
FROM t_unk GROUP BY id ORDER BY id;
```

```text
 id | status_else_ok | status_no_else
----+----------------+----------------
 A  | OK             | OK
 B  | Pending        | Pending
 C  | OK             |
 D  | OK             | OK
 E  | Fail           | Fail
```

C 單全是不認識的狀態，`ELSE 'OK'` 卻把它說成 OK。把最後一層也寫成 `WHEN bool_or(status = 'OK') THEN 'OK'`，沒有 ELSE，才會得到「無法判斷」。**「全部都 OK」要明確問出來，不要用「其他情況都是 OK」。**

**寫法四：查規則表，INNER JOIN 還是 LEFT JOIN**：

```sql
SELECT o.id, sum(o.unit * o.quantity) AS total_inner, min(r.prio) AS prio
FROM t_unk o JOIN status_rank r USING (status)
GROUP BY o.id ORDER BY o.id;

SELECT o.id, sum(o.unit * o.quantity) AS total_left, min(r.prio) AS prio
FROM t_unk o LEFT JOIN status_rank r USING (status)
GROUP BY o.id ORDER BY o.id;
```

```text
 id | total_inner | prio
----+-------------+------
 A  |         100 |    3
 B  |         400 |    2
 D  |         100 |    3
 E  |         100 |    1

 id | total_left |  prio
----+------------+--------
 A  |        300 |      3
 B  |        500 |      2
 C  |        200 |
 D  |        200 |      3
 E  |        500 |      1
```

**INNER JOIN 讓 C 單整張消失，其他單的合計也少了**（A 從 300 變 100），因為不認識的明細連同數量一起被丟掉。要查規則表，就用 LEFT JOIN，讓數量照算，只是優先序是 NULL。

**寫法五：`DISTINCT ON` 的排序遇到 NULL**。`ORDER BY` 預設升冪時 NULL 排最後、降冪時 NULL 排最前：

```sql
SELECT DISTINCT ON (o.id) o.id, o.status AS picked_status
FROM t_unk o LEFT JOIN status_rank r USING (status)
ORDER BY o.id, r.prio, o.ord;

SELECT DISTINCT ON (o.id) o.id, o.status AS picked_status
FROM t_unk o LEFT JOIN status_rank r USING (status)
ORDER BY o.id, r.prio DESC, o.ord;

SELECT DISTINCT ON (o.id) o.id, o.status AS picked_status
FROM t_unk o LEFT JOIN status_rank r USING (status)
ORDER BY o.id, r.prio DESC NULLS LAST, o.ord;
```

```text
 id | 升冪（預設） | 降冪 | 降冪 NULLS LAST
----+--------------+---------+-----------------
 A  | OK           | Skipped | OK
 B  | Pending      | (NULL)  | OK
 C  | Skipped      | Skipped | Skipped
 D  | OK           | fail    | OK
 E  | Fail         | Skipped | Fail
```

（三個查詢的結果整理成一張表。）第一個是升冪，不認識的排在後面，結果合理（C 全是不認識的，所以只能選到 Skipped）；第二個是優先序用降冪（數字大的優先），NULL 跑到最前面，**不認識的反而被選中**；第三個加 `NULLS LAST` 才對。如果你的優先序是「數字越大越重要」，一定要加 `NULLS LAST`。

**不認識的狀態要被看見，不要靠排序偷偷藏**：另外數出來，交給負責的人清理。找「不在規則表裡」的資料，`NOT EXISTS` 會把 NULL 也抓出來，`NOT IN` 不會（NULL 與任何值比較的結果是「未知」，不算符合）：

```sql
SELECT status, count(*) AS n
FROM t_unk o
WHERE NOT EXISTS (SELECT 1 FROM status_rank r WHERE r.status = o.status)
GROUP BY status ORDER BY status;

SELECT count(*) FILTER (WHERE status NOT IN (SELECT status FROM status_rank)) AS not_in,
       count(*) FILTER (WHERE NOT EXISTS (SELECT 1 FROM status_rank r WHERE r.status = o.status)) AS not_exists
FROM t_unk o;
```

```text
 status  | n
---------+---
 fail    | 1
 Skipped | 3
         | 2

 not_in | not_exists
--------+------------
      4 |          6
```

### 大表上的髒資料

大表也做一份髒的複本：約 2% 的 `Skipped`、1% 的 NULL、0.5% 的小寫 `fail`。選定的政策是：**不認識的略過；整張單都不認識，狀態就是 NULL。**

```sql
CREATE TABLE step_dirty AS
SELECT id, ticket_id, unit, quantity,
       CASE WHEN id % 50 = 0  THEN 'Skipped'
            WHEN id % 97 = 0  THEN NULL
            WHEN id % 211 = 0 THEN 'fail'
            ELSE status END AS status,
       ts, step_name
FROM step;
CREATE INDEX step_dirty_ticket_idx ON step_dirty (ticket_id);
ANALYZE step_dirty;

SELECT coalesce(status, '(NULL)') AS status, count(*) FROM step_dirty GROUP BY status ORDER BY 2 DESC;
```

```text
 status  | count
---------+--------
 OK      | 144729
 Pending |  38700
 Fail    |   9631
 Skipped |   4000
 (NULL)  |   2020
 fail    |    920
```

照同一個政策，用五種寫法各做一次：

```sql
CREATE TEMP TABLE d_case AS
SELECT ticket_id, sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[min(CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 WHEN 'OK' THEN 3 END)] AS status
FROM step_dirty GROUP BY ticket_id;

CREATE TEMP TABLE d_boolor AS
SELECT ticket_id, sum(unit * quantity) AS total,
       CASE WHEN bool_or(status = 'Fail')    THEN 'Fail'
            WHEN bool_or(status = 'Pending') THEN 'Pending'
            WHEN bool_or(status = 'OK')      THEN 'OK' END AS status
FROM step_dirty GROUP BY ticket_id;

CREATE TEMP TABLE d_lookup AS
WITH g AS (SELECT s.ticket_id, sum(s.unit * s.quantity) AS total, min(r.prio) AS prio
           FROM step_dirty s LEFT JOIN status_rank r USING (status) GROUP BY s.ticket_id)
SELECT g.ticket_id, g.total, r.status FROM g LEFT JOIN status_rank r USING (prio);

CREATE TEMP TABLE d_arraypos AS
SELECT ticket_id, sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[min(array_position(ARRAY['Fail', 'Pending', 'OK'], status))] AS status
FROM step_dirty GROUP BY ticket_id;

CREATE TEMP TABLE d_distinct AS
SELECT x.ticket_id, a.total, x.status
FROM (SELECT DISTINCT ON (s.ticket_id) s.ticket_id, r.status
      FROM step_dirty s LEFT JOIN status_rank r USING (status)
      ORDER BY s.ticket_id, r.prio NULLS LAST) x
JOIN (SELECT ticket_id, sum(unit * quantity) AS total FROM step_dirty GROUP BY ticket_id) a USING (ticket_id);

SELECT 'd_boolor' AS method,
       (SELECT count(*) FROM (SELECT * FROM d_case EXCEPT SELECT * FROM d_boolor) q) AS case_minus_m,
       (SELECT count(*) FROM (SELECT * FROM d_boolor EXCEPT SELECT * FROM d_case) q) AS m_minus_case
UNION ALL SELECT 'd_lookup',
       (SELECT count(*) FROM (SELECT * FROM d_case EXCEPT SELECT * FROM d_lookup) q),
       (SELECT count(*) FROM (SELECT * FROM d_lookup EXCEPT SELECT * FROM d_case) q)
UNION ALL SELECT 'd_arraypos',
       (SELECT count(*) FROM (SELECT * FROM d_case EXCEPT SELECT * FROM d_arraypos) q),
       (SELECT count(*) FROM (SELECT * FROM d_arraypos EXCEPT SELECT * FROM d_case) q)
UNION ALL SELECT 'd_distinct',
       (SELECT count(*) FROM (SELECT * FROM d_case EXCEPT SELECT * FROM d_distinct) q),
       (SELECT count(*) FROM (SELECT * FROM d_distinct EXCEPT SELECT * FROM d_case) q);

SELECT coalesce(status, '(NULL)') AS status, count(*) AS tickets FROM d_case GROUP BY status ORDER BY status;
```

```text
   method   | case_minus_m | m_minus_case
------------+--------------+--------------
 d_boolor   |            0 |            0
 d_lookup   |            0 |            0
 d_arraypos |            0 |            0
 d_distinct |            0 |            0

 status  | tickets
---------+---------
 (NULL)  |      46
 Fail    |    8557
 OK      |   11735
 Pending |   19429
```

五種寫法在髒資料上也一致：46 張單整張都不認識，狀態是 NULL。再看看髒資料造成多大的影響：

```sql
SELECT count(*) AS tickets_with_unknown_rows
FROM (SELECT ticket_id FROM step_dirty s
      WHERE NOT EXISTS (SELECT 1 FROM status_rank r WHERE r.status = s.status)
      GROUP BY ticket_id) q;

SELECT count(*) AS tickets_status_changed
FROM d_case d JOIN r_case c USING (ticket_id)
WHERE d.status IS DISTINCT FROM c.status;
```

```text
 tickets_with_unknown_rows
---------------------------
                      6371

 tickets_status_changed
------------------------
                    720
```

39,767 張單裡有 6,371 張含有不認識的明細；其中 720 張的狀態因此和乾淨資料算出來的不一樣（被略過的列原本就是那張單最優先的狀態，略過後狀態變輕，或整張變成 NULL）。**髒資料不是只影響髒的那一列，它會改變整張單的狀態**。

![不認識的狀態：ELSE 0、ELSE 'OK'、INNER JOIN 各有各的陷阱](/images/posts/ptt10-pg19-status-priority/ptt10-unknown.png)

## 九、擋住壞狀態：外鍵、NOT NULL、enum、CHECK

最好的辦法是讓壞狀態根本進不了表。第六節的 `step` 表就有外鍵指向規則表，試試看：

```sql
-- 預期會出錯：不在規則表裡的狀態、NULL、大小寫不同、被使用中的規則不能刪改
INSERT INTO step (ticket_id, unit, quantity, status, ts, step_name) VALUES (1, 10, 1, 'Skipped', now(), 'S1');
INSERT INTO step (ticket_id, unit, quantity, status, ts, step_name) VALUES (1, 10, 1, NULL, now(), 'S1');
INSERT INTO step (ticket_id, unit, quantity, status, ts, step_name) VALUES (1, 10, 1, 'fail', now(), 'S1');
DELETE FROM status_rank WHERE status = 'Fail';
UPDATE status_rank SET status = 'FAIL' WHERE status = 'Fail';
```

```text
ERROR:  23503: insert or update on table "step" violates foreign key constraint "step_status_fkey"
ERROR:  23502: null value in column "status" of relation "step" violates not-null constraint
ERROR:  23503: insert or update on table "step" violates foreign key constraint "step_status_fkey"
ERROR:  23503: update or delete on table "status_rank" violates foreign key constraint "step_status_fkey" on table "step"
ERROR:  23503: update or delete on table "status_rank" violates foreign key constraint "step_status_fkey" on table "step"
```

五條都被擋：不認識的狀態與小寫 `fail` 都是外鍵錯誤（23503）；NULL 被 `NOT NULL` 擋（23502）——**外鍵本身不管 NULL，要擋 NULL 必須另外加 `NOT NULL`**；已經被明細用到的規則，不能刪也不能改名。

另兩種擋法。`CHECK` 清單簡單，但新增狀態就要改約束，而且同樣不擋 NULL：

```sql
CREATE TABLE step_chk (id int, status text CHECK (status IN ('Fail', 'Pending', 'OK')));
INSERT INTO step_chk VALUES (2, NULL);
SELECT * FROM step_chk;
```

```sql
-- 預期會出錯：CHECK 清單與 enum 的拒絕方式
INSERT INTO step_chk VALUES (1, 'Skipped');
SELECT 'fail'::status_e;
SELECT 'Skipped'::status_e;
```

```text
ERROR:  23514: new row for relation "step_chk" violates check constraint "step_chk_status_check"
ERROR:  22P02: invalid input value for enum status_e: "fail"
ERROR:  22P02: invalid input value for enum status_e: "Skipped"
```

### 已經髒了的表：先擋新資料，再清舊資料

第八節那份髒資料表（`step_dirty`）想補上外鍵，一次到位會失敗，因為舊資料裡有壞值。先看有哪些：

```sql
SELECT coalesce(status, '(NULL)') AS status, count(*) AS rows
FROM step_dirty d
WHERE NOT EXISTS (SELECT 1 FROM status_rank r WHERE r.status = d.status)
GROUP BY status ORDER BY rows DESC;
```

```text
 status  | rows
---------+------
 Skipped | 4000
 (NULL)  | 2020
 fail    |  920
```

```sql
-- 預期會出錯：舊資料有壞值，直接加外鍵會失敗
ALTER TABLE step_dirty ADD CONSTRAINT step_dirty_status_fk
  FOREIGN KEY (status) REFERENCES status_rank (status);
```

```text
ERROR:  23503: insert or update on table "step_dirty" violates foreign key constraint "step_dirty_status_fk"
```

用 `NOT VALID`：舊資料先不檢查，**新資料立刻受管**；之後清完再 `VALIDATE`：

```sql
ALTER TABLE step_dirty ADD CONSTRAINT step_dirty_status_fk
  FOREIGN KEY (status) REFERENCES status_rank (status) NOT VALID;
```

```sql
-- 預期會出錯：新資料被擋；舊的壞值讓 VALIDATE 失敗
INSERT INTO step_dirty (id, ticket_id, unit, quantity, status, ts, step_name) VALUES (-1, 1, 10, 1, 'Skipped', now(), 'S1');
ALTER TABLE step_dirty VALIDATE CONSTRAINT step_dirty_status_fk;
```

```text
ERROR:  23503: insert or update on table "step_dirty" violates foreign key constraint "step_dirty_status_fk"
ERROR:  23503: insert or update on table "step_dirty" violates foreign key constraint "step_dirty_status_fk"
```

（兩個錯誤訊息的文字相同，前者是新資料被擋，後者是 `VALIDATE` 掃到舊的壞值。）NULL 的部分，外鍵不管，要另外處理：

```sql
INSERT INTO step_dirty (id, ticket_id, unit, quantity, status, ts, step_name) VALUES (-2, 1, 10, 1, NULL, now(), 'S1');
```

```sql
-- 預期會出錯：已有 NULL，不能直接加 NOT NULL
ALTER TABLE step_dirty ALTER COLUMN status SET NOT NULL;
```

```text
ERROR:  23502: column "status" of relation "step_dirty" contains null values
```

清理的順序是：能對應的先修（例如小寫的 `fail` 用 `initcap(btrim(status))` 改回 `Fail`，這份資料有 920 筆）；其餘不認識的先改成一個明確的「待確認」狀態（放進規則表）或補上正確值；再 `VALIDATE` 與 `SET NOT NULL`。

```sql
SELECT count(*) AS fixable_case_variants
FROM step_dirty
WHERE initcap(btrim(status)) IN (SELECT status FROM status_rank)
  AND status NOT IN (SELECT status FROM status_rank);
```

```text
 fixable_case_variants
-----------------------
                   920
```

## 十、EXPLAIN：只看形狀

這一節只看計畫的形狀，不比較快慢。為了讓計畫簡單好讀，先關掉平行查詢（`max_parallel_workers_per_gather = 0`）。

```sql
SET max_parallel_workers_per_gather = 0;

EXPLAIN (COSTS OFF)
SELECT ticket_id, sum(unit * quantity) AS total,
       (ARRAY['Fail', 'Pending', 'OK'])[min(CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 WHEN 'OK' THEN 3 END)] AS status
FROM step GROUP BY ticket_id;
```

```text
 HashAggregate
   Group Key: ticket_id
   ->  Seq Scan on step
```

`min(CASE)` 只掃一次表，雜湊分組；沒有 join、沒有排序。查規則表的版本多一個小表的 join：

```sql
EXPLAIN (COSTS OFF)
SELECT s.ticket_id, sum(s.unit * s.quantity) AS total, min(r.prio) AS prio
FROM step s JOIN status_rank r USING (status)
GROUP BY s.ticket_id;
```

```text
 HashAggregate
   Group Key: s.ticket_id
   ->  Hash Join
         Hash Cond: (s.status = r.status)
         ->  Seq Scan on step s
         ->  Hash
               ->  Seq Scan on status_rank r
```

規則表只有三列，被做成雜湊表，明細掃過去逐列查。形狀與 `CASE` 版相近，多一個 Hash Join。

取整列的 `DISTINCT ON` 與 `row_number` 要排序：

```sql
EXPLAIN (COSTS OFF)
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.id
FROM step s JOIN status_rank r USING (status)
ORDER BY s.ticket_id, r.prio, s.ts, s.id;
```

```text
 Unique
   ->  Incremental Sort
         Sort Key: s.ticket_id, r.prio, s.ts, s.id
         Presorted Key: s.ticket_id
         ->  Nested Loop
               ->  Index Scan using step_ticket_idx on step s
               ->  Memoize
                     Cache Key: s.status
                     Cache Mode: logical
                     ->  Index Scan using status_rank_pkey on status_rank r
                           Index Cond: (status = s.status)
```

PG 19 利用 `ticket_id` 的索引讓明細先按單號排好（Presorted Key），只在每張單內部再排（Incremental Sort），上面是 `Unique` 取每組第一列。規則表的查找用了 Memoize 快取。同樣的條件下，`row_number` 版是 Subquery Scan → WindowAgg（計畫裡有 `Run Condition: row_number() <= 1`，提早結束）→ Incremental Sort，下面一樣；`LATERAL ... LIMIT 1` 版則是對每張單（Seq Scan on ticket）各做一次 Limit ← Sort ← 以 `step_ticket_idx` 找出該單明細的 Bitmap Heap Scan。

如果這個排法常用，可以建一個「優先序運算式」索引，讓 PG 直接依 (單號, 優先序, 時間, id) 的順序讀，連排序都免了：

```sql
CREATE INDEX step_prio_idx ON step
  (ticket_id, (CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 ELSE 3 END), ts, id);
ANALYZE step;

EXPLAIN (COSTS OFF)
SELECT DISTINCT ON (ticket_id) ticket_id, id
FROM step
ORDER BY ticket_id, (CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 ELSE 3 END), ts, id;

EXPLAIN (COSTS OFF)
SELECT id FROM step WHERE ticket_id = 3541
ORDER BY (CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 ELSE 3 END), ts, id LIMIT 1;
```

```text
 Unique
   ->  Index Scan using step_prio_idx on step

 Limit
   ->  Index Scan using step_prio_idx on step
         Index Cond: (ticket_id = 3541)
```

前者變成 Unique ← Index Scan，沒有 Sort；後者查單一張單的「最優先那一筆」，是 Limit ← Index Scan，只讀索引的前面幾筆。這個索引用的是寫死的 CASE（要和查詢的運算式一字不差），規則表的版本就用不上它。這是寫死 CASE 的一個好處，代價是優先序又回到寫死。

結果與沒有這個索引的寫法也一致：

```sql
CREATE TEMP TABLE e1 AS
SELECT DISTINCT ON (ticket_id) ticket_id, id
FROM step
ORDER BY ticket_id, (CASE status WHEN 'Fail' THEN 1 WHEN 'Pending' THEN 2 ELSE 3 END), ts, id;
CREATE TEMP TABLE e2 AS
SELECT DISTINCT ON (s.ticket_id) s.ticket_id, s.id
FROM step s JOIN status_rank r USING (status)
ORDER BY s.ticket_id, r.prio, s.ts, s.id;
SELECT (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e2) q) AS e1_minus_e2,
       (SELECT count(*) FROM (SELECT * FROM e2 EXCEPT SELECT * FROM e1) q) AS e2_minus_e1;
```

```text
 e1_minus_e2 | e2_minus_e1
-------------+-------------
           0 |           0
```

## 十一、怎麼選：一張對照表

| 情況 | 建議寫法 | 要注意 |
|---|---|---|
| 只要「這張單的狀態」，規則固定、狀態很少 | `min(CASE ...)` 換成數字再換回名稱，或 `bool_or` 一串 | 不認識的狀態：不要寫 `ELSE 0`、也不要把串尾的 `ELSE` 當成 OK |
| 規則會變、狀態會增加，很多報表共用 | 規則表 + LEFT JOIN，包成 view | 用 LEFT JOIN；優先序留空位（10、20、30） |
| 狀態極少改、順序一開始就想清楚 | enum + `min()` | `ADD VALUE` 要寫 `BEFORE/AFTER`；錯了不能搬、不能刪 |
| 還要「是哪一步、什麼時候」 | `DISTINCT ON` 或 `array_agg(... ORDER BY ...)[1]` | 一定要有完整的決勝規則（最後加 `id`） |
| 「全部都 OK」 | `bool_and(status = 'OK')` | 不要用「其他都算 OK」 |
| 擋住壞資料 | 外鍵到規則表 + `NOT NULL` | 外鍵不管 NULL；舊表用 `NOT VALID` |

![優先順序彙總的選擇](/images/posts/ptt10-pg19-status-priority/ptt10-hero.png)

回到小陳的日報：他把狀態欄改成 `min(CASE ...)` 換回名稱，數量照常 `sum`，狀態從此不再時好時壞。後來主管又加了一個 Hold，他把優先順序搬進規則表，報表一行沒改。真正花時間的，是清理那 920 筆小寫的 `fail`。

Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。資料為自行產生。
