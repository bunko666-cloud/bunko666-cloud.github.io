---
title: "綜合演練十七：會員儲值、消費與退款"
date: 2026-12-29T10:21:44+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "會員儲值", "ON CONFLICT", "FOR UPDATE", "TRIGGER"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入會員儲值，以交易明細同步更新餘額，示範金額捨入、重複請求、兩個連線同時消費、部分退款，以及餘額核對與累計明細。演練結束後移除演練資料，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十六：門市與線上庫存同步](/posts/pg-186-integrated-online-store-stock-sync/)

# 綜合演練十七：會員儲值、消費與退款

淑芬說：「會員可以先儲值，再到櫃台消費，遇到退貨時也可能只退一部分。我們希望每一筆錢的變化都查得到。」

阿哲說：「我們把儲值、消費和退款都寫入交易明細，再用觸發器在同一個交易中更新餘額。」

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

## 第一階段：建立儲值帳戶並匯入儲值

相關文章：[用 schema 把資料表分開放](/posts/pg-43-schema/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用暫存表先放中間結果](/posts/pg-41-temp-table/)、[替兩張表加上規則，擋住對不上的資料](/posts/pg-07-keys/)、[替數量加上不能是負數的規則](/posts/pg-23-check/)、[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)

```
BEGIN;
```

阿哲說：「開始一個交易，建立會員儲值演練的資料。」

```
BEGIN
```

```
CREATE SCHEMA wallet_demo;
```

老周說：「建立獨立的 wallet_demo 結構描述。交易明細是帳目的依據，餘額表方便查詢目前可用金額。」

```
CREATE SCHEMA
```

```
CREATE TABLE wallet_demo.wallets (
 member text PRIMARY KEY,
 balance numeric(10,2) NOT NULL DEFAULT 0
   CHECK (balance>=0)
);
```

淑芬說：「建立餘額表，金額以 numeric 保存兩位小數，CHECK 不允許餘額小於零。」

```
CREATE TABLE
```

阿哲說：「餘額表建立好了，預設餘額是零。」

```
CREATE TABLE wallet_demo.ledger (
 id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 request_id text NOT NULL UNIQUE,
 member text NOT NULL REFERENCES wallet_demo.wallets,
 kind text NOT NULL,
 amount numeric(10,2) NOT NULL,
 ref text REFERENCES wallet_demo.ledger(request_id),
 CHECK (
  (kind='儲值' AND amount>0 AND ref IS NULL) OR
  (kind='消費' AND amount<0 AND ref IS NULL) OR
  (kind='退款' AND amount>0 AND ref IS NOT NULL)
 )
);
```

老周說：「建立交易明細表，請求編號唯一。儲值和退款記正數，消費記負數，退款必須對應一筆原交易。」

```
CREATE TABLE
```

```
CREATE FUNCTION wallet_demo.apply_ledger()
RETURNS trigger LANGUAGE plpgsql AS '
BEGIN
 UPDATE wallet_demo.wallets
 SET balance=balance+NEW.amount
 WHERE member=NEW.member;
 RETURN NEW;
END;
';
```

淑芬說：「建立觸發函式，新增明細時，在同一個交易中更新該會員的餘額。」

```
CREATE FUNCTION
```

```
CREATE TRIGGER ledger_apply
AFTER INSERT ON wallet_demo.ledger
FOR EACH ROW
EXECUTE FUNCTION wallet_demo.apply_ledger();
```

阿哲說：「把觸發函式接到交易明細表。如果餘額檢查失敗，這次新增的明細也會一起取消。」

```
CREATE TRIGGER
```

```
INSERT INTO wallet_demo.wallets(member)
VALUES ('M01'),('M02');
```

老周說：「建立兩位會員，初始餘額都是零。」

```
INSERT 0 2
```

```
CREATE TEMP TABLE topups (
 request_id text,
 member text,
 amount numeric(10,2)
) ON COMMIT DROP;
```

淑芬說：「建立交易結束時會自動移除的暫存表。」

```
CREATE TABLE
```

```
\copy topups FROM '匯入/會員儲值.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入儲值檔。」

```
COPY 2
```

老周說：「匯入了 2 筆儲值。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount)
SELECT request_id,member,'儲值',amount
FROM topups
RETURNING request_id,member,amount;
```

淑芬說：「把儲值寫入交易明細。」

```
 request_id | member | amount 
------------+--------+--------
 T01        | M01    | 500.00
 T02        | M02    | 200.00
(2 rows)

INSERT 0 2
```

阿哲說：「T01 替 M01 儲值 500 元，T02 替 M02 儲值 200 元。」

```
SELECT member,balance
FROM wallet_demo.wallets
ORDER BY member;
```

老周說：「查看觸發器更新後的餘額。」

```
 member | balance 
--------+---------
 M01    |  500.00
 M02    |  200.00
(2 rows)
```

淑芬說：「兩位會員的餘額分別是 500 元和 200 元，已經同步增加。」

```
COMMIT;
```

阿哲說：「提交帳戶和儲值，讓兩個連線都能看到。」

```
COMMIT
```

老周說：「回覆 COMMIT。」

## 第二階段：計算折後金額並防止重複消費

相關文章：[比較 numeric 和浮點數的捨入與轉型結果](/posts/pg-130-numeric-rounding/)、[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)

```
SELECT 3*59.95*0.90 AS exact_amount,
 round(3*59.95*0.90,2) AS payment;
```

淑芬說：「計算三包茶打九折的金額，每包 59.95 元，最後四捨五入到小數第二位。」

```
 exact_amount | payment 
--------------+---------
     161.8650 |  161.87
(1 row)
```

阿哲說：「計算結果是 161.8650 元，四捨五入後收費 161.87 元。金額以元計算，最小保存到 0.01 元。」

```
BEGIN;
```

老周說：「開始處理 P01。每次修改帳戶前，都先鎖住該會員的餘額資料列。」

```
BEGIN
```

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01'
FOR UPDATE;
```

淑芬說：「鎖住 M01，並查看餘額。」

```
 member | balance |   time   
--------+---------+----------
 M01    |  500.00 | 10:20:41
(1 row)
```

阿哲說：「M01 目前有 500 元。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount)
VALUES ('P01','M01','消費',
 -round(3*59.95*0.90,2))
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount;
```

老周說：「直接使用捨入後的算式寫入 P01。」

```
 request_id | amount  
------------+---------
 P01        | -161.87
(1 row)

INSERT 0 1
```

淑芬說：「P01 已寫入，金額是負 161.87 元。」

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01';
```

阿哲說：「查看扣款後的餘額。」

```
 member | balance |   time   
--------+---------+----------
 M01    |  338.13 | 10:20:42
(1 row)
```

老周說：「M01 剩下 338.13 元。」

```
COMMIT;
```

淑芬說：「提交 P01。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
BEGIN;
```

老周說：「模擬櫃台重新送出同一個請求。」

```
BEGIN
```

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01'
FOR UPDATE;
```

淑芬說：「先鎖住 M01。」

```
 member | balance |   time   
--------+---------+----------
 M01    |  338.13 | 10:20:43
(1 row)
```

阿哲說：「M01 仍是 338.13 元。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount)
VALUES ('P01','M01','消費',
 -round(3*59.95*0.90,2))
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount;
```

老周說：「再次寫入 P01，請求編號相同時不新增明細。」

```
 request_id | amount 
------------+--------
(0 rows)

INSERT 0 0
```

淑芬說：「沒有新增明細，觸發器也沒有再次扣款。」

```
SELECT request_id,member,kind,amount
FROM wallet_demo.ledger
WHERE request_id='P01';
```

阿哲說：「檢查原來保存的 P01，確認重送的內容與原請求相同。」

```
 request_id | member | kind | amount  
------------+--------+------+---------
 P01        | M01    | 消費 | -161.87
(1 row)
```

老周說：「原請求 P01 是 M01 的消費，金額負 161.87 元，與這次重送的內容一致。若同一個編號送來不同內容，就不能當成已完成的重送。」

```
COMMIT;
```

淑芬說：「結束重送檢查。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

## 第三階段：兩個連線同時消費同一帳戶

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[用交易隔離層級看同時進行的交易看到什麼](/posts/pg-83-isolation/)、[綜合演練十六：門市與線上庫存同步](/posts/pg-186-integrated-online-store-stock-sync/)

```
BEGIN ISOLATION LEVEL READ COMMITTED;
```

老周說：「連線 A 以 READ COMMITTED 開始處理 P02。取得鎖之後，下一句就能讀到同一帳戶已提交的最新資料。」

```
BEGIN
```

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01'
FOR UPDATE;
```

淑芬說：「連線 A 先鎖住 M01 帳戶。」

```
 member | balance |   time   
--------+---------+----------
 M01    |  338.13 | 10:20:45
(1 row)
```

阿哲說：「連線 A 鎖住 M01，此時餘額是 338.13 元。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount)
VALUES ('P02','M01','消費',-250.00)
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount;
```

老周說：「連線 A 寫入 P02，消費 250 元，但尚未提交。」

```
 request_id | amount  
------------+---------
 P02        | -250.00
(1 row)

INSERT 0 1
```

淑芬說：「P02 已寫入消費 250 元，但連線 A 還沒有提交。」

```
^Z
```

阿哲說：「暫停連線 A，M01 的鎖仍由連線 A 保留。」

```
[1]+  Stopped                 psql -d island_light
```

```
psql -d island_light
```

老周說：「開啟連線 B，模擬另一個櫃台。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

```
BEGIN ISOLATION LEVEL READ COMMITTED;
```

淑芬說：「連線 B 也開始交易，準備處理 P03。」

```
BEGIN
```

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01'
FOR UPDATE NOWAIT;
```

阿哲說：「連線 B 嘗試取得同一個 M01 帳戶的鎖，使用 NOWAIT 讓它立即回報結果。」

```
ERROR:  could not obtain lock on row in relation "wallets"
```

老周說：「連線 B 無法取得鎖，立刻收到錯誤。沒有使用 NOWAIT 時，連線 B 會等待連線 A 結束交易。」

```
ROLLBACK;
```

淑芬說：「連線 B 結束這次未取得鎖的交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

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
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01';
```

阿哲說：「連線 A 查看自己交易中的餘額。」

```
 member | balance |   time   
--------+---------+----------
 M01    |   88.13 | 10:20:50
(1 row)
```

老周說：「連線 A 內看到 M01 剩下 88.13 元。」

```
COMMIT;
```

淑芬說：「連線 A 提交 P02，釋放 M01 的鎖。」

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
BEGIN ISOLATION LEVEL READ COMMITTED;
```

阿哲說：「連線 B 開始新的交易，重新處理 P03。」

```
BEGIN
```

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01'
FOR UPDATE;
```

老周說：「連線 B 取得 M01 的鎖，讀到連線 A 提交後的餘額。」

```
 member | balance |   time   
--------+---------+----------
 M01    |   88.13 | 10:20:53
(1 row)
```

淑芬說：「連線 B 取得鎖後，讀到的是 88.13 元。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount)
VALUES ('P03','M01','消費',-200.00)
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount;
```

阿哲說：「連線 B 寫入 P03，消費 200 元。觸發器更新餘額時會由 CHECK 檢查。」

```
ERROR:  new row for relation "wallets" violates check constraint "wallets_balance_check"
DETAIL:  Failing row contains (M01, -111.87).
CONTEXT:  SQL statement "UPDATE wallet_demo.wallets
 SET balance=balance+NEW.amount
 WHERE member=NEW.member"
PL/pgSQL function wallet_demo.apply_ledger() line 3 at SQL statement
```

老周說：「扣掉 200 元會變成負 111.87 元，違反 wallets_balance_check。」

```
ROLLBACK;
```

淑芬說：「連線 B 退回整個交易，取消 P03 的明細。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK，P03 被拒絕。」

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01';
```

老周說：「確認 P03 退回後的餘額。」

```
 member | balance |   time   
--------+---------+----------
 M01    |   88.13 | 10:20:54
(1 row)
```

淑芬說：「M01 仍有 88.13 元。P02 成功，P03 沒有扣款。」

阿哲說：「上一篇的庫存同步，是在更新庫存的同一句中檢查剩餘數量。這次先用 SELECT FOR UPDATE 鎖住會員帳戶，再新增明細，讓同一位會員的消費與退款依序完成。不同會員的資料列可以分別鎖定。」

老周說：「這次只有新增交易明細，沒有直接修改餘額。若之後要更正帳目，也應新增一筆明細來保留原來的紀錄。」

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

下面是實際在終端機跑過的畫面，第一部分是儲值、消費和兩個連線同時處理。

![第二百零三篇終端機畫面：綜合演練十七：會員儲值、消費與退款（第一至第三階段）](/images/posts/pg-187-integrated-member-stored-value/terminal-1.png)

## 第四階段：依原本消費處理部分退款

相關文章：[用 SELECT FOR UPDATE 鎖住查到的資料列](/posts/pg-85-for-update/)、[把另一句查詢的結果拿來當條件](/posts/pg-11-subquery/)、[找出還沒填的空值](/posts/pg-17-null/)、[資料已存在就改，不存在就新增](/posts/pg-29-upsert/)

```
BEGIN;
```

老周說：「開始處理 P02 的部分退款。」

```
BEGIN
```

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01'
FOR UPDATE;
```

淑芬說：「退款前也先鎖住 M01，讓退款和消費排隊處理。」

```
 member | balance |   time   
--------+---------+----------
 M01    |   88.13 | 10:20:56
(1 row)
```

阿哲說：「退款前 M01 的餘額是 88.13 元。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount,ref)
SELECT 'F01',p.member,'退款',100.00,p.request_id
FROM wallet_demo.ledger AS p
WHERE p.request_id='P02'
 AND p.member='M01' AND p.kind='消費'
 AND 100.00>0
 AND 100.00+(
   SELECT coalesce(sum(r.amount),0)
   FROM wallet_demo.ledger AS r
   WHERE r.ref=p.request_id
 )<=-p.amount
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount,ref;
```

老周說：「替 P02 退款 100 元。原交易必須是這位會員的消費，退款必須大於零，累計退款不能超過原消費。」

```
 request_id | amount | ref 
------------+--------+-----
 F01        | 100.00 | P02
(1 row)

INSERT 0 1
```

淑芬說：「F01 退款 100 元，對應原消費 P02。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount,ref)
SELECT 'F02',p.member,'退款',160.00,p.request_id
FROM wallet_demo.ledger AS p
WHERE p.request_id='P02'
 AND p.member='M01' AND p.kind='消費'
 AND 160.00>0
 AND 160.00+(
   SELECT coalesce(sum(r.amount),0)
   FROM wallet_demo.ledger AS r
   WHERE r.ref=p.request_id
 )<=-p.amount
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount,ref;
```

阿哲說：「嘗試以 F02 再退款 160 元。」

```
 request_id | amount | ref 
------------+--------+-----
(0 rows)

INSERT 0 0
```

老周說：「結果是 0 列，累計退款會變成 260 元，超過 P02 的 250 元。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount,ref)
SELECT 'F01',p.member,'退款',100.00,p.request_id
FROM wallet_demo.ledger AS p
WHERE p.request_id='P02'
 AND p.member='M01' AND p.kind='消費'
 AND 100.00>0
 AND 100.00+(
   SELECT coalesce(sum(r.amount),0)
   FROM wallet_demo.ledger AS r
   WHERE r.ref=p.request_id
 )<=-p.amount
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount,ref;
```

淑芬說：「重送已經完成的 F01。」

```
 request_id | amount | ref 
------------+--------+-----
(0 rows)

INSERT 0 0
```

阿哲說：「結果是 0 列，相同的退款請求沒有再次入帳。」

```
INSERT INTO wallet_demo.ledger
 (request_id,member,kind,amount,ref)
SELECT 'F03',p.member,'退款',150.00,p.request_id
FROM wallet_demo.ledger AS p
WHERE p.request_id='P02'
 AND p.member='M01' AND p.kind='消費'
 AND 150.00>0
 AND 150.00+(
   SELECT coalesce(sum(r.amount),0)
   FROM wallet_demo.ledger AS r
   WHERE r.ref=p.request_id
 )<=-p.amount
ON CONFLICT (request_id) DO NOTHING
RETURNING request_id,amount,ref;
```

老周說：「以 F03 退還 P02 剩下的 150 元。」

```
 request_id | amount | ref 
------------+--------+-----
 F03        | 150.00 | P02
(1 row)

INSERT 0 1
```

淑芬說：「F03 再退款 150 元。加上 F01 的 100 元，P02 已經全部退還。」

```
SELECT member,balance,
 to_char(clock_timestamp(),'HH24:MI:SS') AS time
FROM wallet_demo.wallets
WHERE member='M01';
```

阿哲說：「查看退款後的餘額。」

```
 member | balance |   time   
--------+---------+----------
 M01    |  338.13 | 10:20:58
(1 row)
```

老周說：「兩筆退款共 250 元，M01 的餘額回到 338.13 元。」

```
COMMIT;
```

淑芬說：「提交所有成功的退款。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

## 第五階段：核對餘額並產生交易明細

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[用視窗的範圍計算累計和移動平均](/posts/pg-107-window-frame/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)

```
SELECT w.member,w.balance,
 coalesce(sum(l.amount),0) AS ledger_sum,
 w.balance-coalesce(sum(l.amount),0) AS diff
FROM wallet_demo.wallets AS w
LEFT JOIN wallet_demo.ledger AS l USING (member)
GROUP BY w.member,w.balance
ORDER BY w.member;
```

老周說：「逐一核對每位會員的餘額和交易明細合計。」

```
 member | balance | ledger_sum | diff 
--------+---------+------------+------
 M01    |  338.13 |     338.13 | 0.00
 M02    |  200.00 |     200.00 | 0.00
(2 rows)
```

淑芬說：「M01 是 338.13 元，M02 是 200 元，兩位會員的餘額與明細合計相差都是 0.00 元。」

```
COPY (
 SELECT id,request_id,kind,amount,
 sum(amount) OVER (
   PARTITION BY member ORDER BY id
   ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
 ) AS running_balance
 FROM wallet_demo.ledger
 ORDER BY member,id
) TO STDOUT WITH (FORMAT csv, HEADER);
```

阿哲說：「匯出兩位會員的交易明細，依會員分別計算每筆交易後的餘額。」

```
id,request_id,kind,amount,running_balance
1,T01,儲值,500.00,500.00
3,P01,消費,-161.87,338.13
5,P02,消費,-250.00,88.13
7,F01,退款,100.00,188.13
9,F03,退款,150.00,338.13
2,T02,儲值,200.00,200.00
```

老周說：「M01 的餘額依序是 500.00、338.13、88.13、188.13、338.13 元。M02 從自己的 200.00 元開始計算。重複或失敗的請求也可能消耗自動編號，所以明細編號不連續。」

## 第六階段：移除演練資料並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[綜合演練十六：門市與線上庫存同步](/posts/pg-186-integrated-online-store-stock-sync/)

```
BEGIN;
```

淑芬說：「演練結束，開始清理。」

```
BEGIN
```

```
DROP SCHEMA wallet_demo CASCADE;
```

阿哲說：「刪除 wallet_demo 和其中的資料表、觸發器與函式。」

```
NOTICE:  drop cascades to 3 other objects
DETAIL:  drop cascades to table wallet_demo.wallets
drop cascades to table wallet_demo.ledger
drop cascades to function wallet_demo.apply_ledger()
DROP SCHEMA
```

```
COMMIT;
```

老周說：「提交清理。」

```
COMMIT
```

淑芬說：「回覆 COMMIT。」

```
SELECT to_regnamespace('wallet_demo') IS NULL AS demo_removed;
```

阿哲說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，wallet_demo 已經移除。」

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

淑芬說：「兩個連線同時處理 M01 的消費，P02 成功，重試的 P03 因餘額不足而被拒絕。部分退款和重複請求也都按照規則處理。」

阿哲說：「兩位會員的餘額與交易明細合計一致，最後一筆交易的累計餘額也相同。」

老周說：「今天的演練資料已經移除，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是退款、餘額核對和清理。

![第二百零三篇終端機畫面：綜合演練十七：會員儲值、消費與退款（第四至第六階段）](/images/posts/pg-187-integrated-member-stored-value/terminal-2.png)
