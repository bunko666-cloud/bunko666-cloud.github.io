---
title: "每個區域業績前兩名，第二名並列怎麼辦？每組取前 N 筆的 7 種寫法"
date: 2026-12-14T11:33:10+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "top-N per group", "window function", "LATERAL", "WITH TIES", "DISTINCT ON", "QUALIFY", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "每組取前兩筆，到底是 2 列還是 3 列？在 PostgreSQL 19 上實測 ROW_NUMBER／RANK／DENSE_RANK、FETCH FIRST WITH TIES、LATERAL LIMIT、DISTINCT ON、相關子查詢計數法的並列與 NULL 行為，確認 PG 19 沒有 QUALIFY，並用 EXCEPT 驗證各寫法何時等價。"
---

> **「PTT 真實問題 × PG 19」系列第 4 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現，一步一步看資料庫到底怎麼想。這一篇的靈感來自這幾則老問題：[每個群組取前兩筆（子查詢裡用 TOP 會出錯）](https://www.ptt.cc/bbs/Database/M.1480955581.A.A31.html)、[找出每科最高分的學生與成績](https://www.ptt.cc/bbs/Database/M.1571587469.A.26E.html)、[依類別加總，同時帶出最早一筆的其他欄位](https://www.ptt.cc/bbs/Database/M.1500893438.A.412.html)。前三篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)

![每個區域業績前兩名，第二名並列怎麼辦？](/images/posts/ptt04-pg19-top-n-per-group/ptt04-hero.png)

## 週一早上的「每區前兩名」

小梅是一家連鎖門市公司的業務助理。週一早上，業務主管丟來一句話：「幫我做一張表，每個區域業績最高的前兩位，下午開會要用。」

小梅先打開試算表，一區一區排序、複製、貼上。做到第三區，她想：這種事每週都要做，乾脆讓資料庫來。於是她寫了一段迴圈：先查出所有區域，再對每個區域各下一次「取前兩筆」的查詢。能跑，但每多一個區域就要多一次查詢，程式越寫越長。

更麻煩的是下午開會前，主管看到北區的表格，問了一句：「北區第二名怎麼有兩個人都是 450？你只列一個，那另一個呢？」

小梅愣住了。「前兩名」到底是「剛好兩個人」，還是「名次在前兩名以內的人」？這兩種答案，在資料庫裡是不同的寫法。

這其實是十年前就在 PTT 上被問過的老問題：有人想在每個群組取前兩筆，子查詢裡用 TOP 2 卻出錯；另一則是找出每科最高分的學生，還有一則要依類別加總、同時帶出最早一筆的其他欄位。回覆裡有迴圈、動態 SQL、各式各樣的視窗函數寫法。今天我們把它們放在 PostgreSQL 19 上，逐一跑一遍。

## 先說結論（白話版）

1. **「每組前 N 名」其實是兩個問題：** 一是「剛好 N 列」，二是「名次在 N 以內（並列都算）」。同一份資料，前者 7 列，後者 9 列，再一種寫法是 10 列。先決定你要哪一種，再選寫法。
2. **三種排名函數的差別只在並列：** `ROW_NUMBER` 硬分先後；`RANK` 並列同名次、下一名跳號；`DENSE_RANK` 並列同名次、下一名不跳號。
3. **想要「剛好 N 列」，ORDER BY 最後一定要加一個唯一欄位當 tiebreak。** 不然並列的人誰先誰後，資料庫沒有保證。
4. **視窗函數的結果不能直接放在 WHERE，PostgreSQL 19 也沒有 QUALIFY：** 包一層子查詢或 CTE。我們實際執行過，錯誤訊息都貼在下面。
5. **有了 `LATERAL (... ORDER BY ... LIMIT N)` 和 `FETCH FIRST N ROWS WITH TIES`，大多數情況不必寫迴圈。** 並且，這幾種寫法在有 tiebreak 時，結果可以用 `EXCEPT` 證明完全相同。
6. **NULL 是隱形的陷阱：** `ORDER BY amount DESC` 時 NULL 預設排在最前面，會變成「第 1 名」。

## 三種排名：並列時到底差在哪

![三種排名在並列時的差別](/images/posts/ptt04-pg19-top-n-per-group/ptt04-rank.png)

我們用一份小資料：14 位業務、5 個區域，北區第二名並列 450（兩人），南區第一名並列 900（三人），中區有一位的業績還沒填（NULL），離島暫時沒有業務。

```sql
CREATE TABLE regions (region text PRIMARY KEY);
INSERT INTO regions VALUES ('北區'),('中區'),('南區'),('東區'),('離島');

CREATE TABLE sales (
  sale_id int PRIMARY KEY,
  region  text NOT NULL REFERENCES regions,
  rep     text NOT NULL,
  amount  int
);
INSERT INTO sales VALUES
 (1,'北區','阿德',500),(2,'北區','小芳',450),(3,'北區','大偉',450),(4,'北區','小玲',300),(5,'北區','小傑',100),
 (6,'中區','阿宏',800),(7,'中區','小美',700),(8,'中區','阿龍',600),(9,'中區','小雯',NULL),
 (10,'南區','阿忠',900),(11,'南區','小琪',900),(12,'南區','阿嘉',900),(13,'南區','小宇',200),
 (14,'東區','阿山',400);
```

三個函數放在同一個視窗上：

```sql
SELECT region, rep, amount,
       row_number() OVER w AS rn,
       rank()       OVER w AS rnk,
       dense_rank() OVER w AS drnk
FROM sales
WINDOW w AS (PARTITION BY region ORDER BY amount DESC NULLS LAST)
ORDER BY region, amount DESC NULLS LAST, sale_id;
```

北區與南區的結果（節錄）：

```text
 region | rep  | amount | rn | rnk | drnk
--------+------+--------+----+-----+------
 北區   | 阿德 |    500 |  1 |   1 |    1
 北區   | 小芳 |    450 |  3 |   2 |    2      ← 這次 rn 先給了大偉 2、小芳 3
 北區   | 大偉 |    450 |  2 |   2 |    2
 北區   | 小玲 |    300 |  4 |   4 |    3      ← rank 跳號（沒有 3），dense_rank 不跳
 北區   | 小傑 |    100 |  5 |   5 |    4
 南區   | 阿忠 |    900 |  1 |   1 |    1
 南區   | 小琪 |    900 |  2 |   1 |    1
 南區   | 阿嘉 |    900 |  3 |   1 |    1
 南區   | 小宇 |    200 |  4 |   4 |    2
```

注意北區的 `row_number`：小芳與大偉業績一樣，這次執行是大偉排 2、小芳排 3。這個先後**沒有任何保證**，換個資料物理順序或計畫，可能就反過來。這也是下面一再強調 tiebreak 的原因。

### 同一個「前 2 名」，取到 7、9、10 列

```sql
-- 剛好 2 列（tiebreak：sale_id）
SELECT region, rep, amount FROM (
  SELECT *, row_number() OVER (PARTITION BY region ORDER BY amount DESC NULLS LAST, sale_id) AS rn
  FROM sales) x
WHERE rn <= 2 ORDER BY region, rn;

-- 名次在前 2 以內（並列全留）
SELECT region, rep, amount FROM (
  SELECT *, rank() OVER (PARTITION BY region ORDER BY amount DESC NULLS LAST) AS rk
  FROM sales) x
WHERE rk <= 2;

-- 名次「種類」在前 2 以內（不跳號）
SELECT region, rep, amount FROM (
  SELECT *, dense_rank() OVER (PARTITION BY region ORDER BY amount DESC NULLS LAST) AS drk
  FROM sales) x
WHERE drk <= 2;
```

| 條件 | 列數 | 說明 |
|---|---|---|
| `row_number() <= 2` | 7 | 北區：阿德、小芳；南區：阿忠、小琪（tiebreak 取 sale_id 小的）；中區：阿宏、小美；東區：阿山 |
| `rank() <= 2` | 9 | 北區多了大偉（並列第 2）；南區三人並列第 1 全留 |
| `dense_rank() <= 2` | 10 | 再多了南區 200 的小宇（他是「第二種分數」） |

這張表就是小梅主管那句話的答案：**「前兩名」沒有唯一答案，是業務規則決定的。** 要發獎金，也許就要 `rank`（並列都有）；要排「每區代表兩位」，就要 `row_number` 加 tiebreak。

![每組前 N 名：六種寫法的行為與計畫形狀](/images/posts/ptt04-pg19-top-n-per-group/ptt04-methods.png)

## 視窗函數的結果，為什麼不能直接 WHERE

很多人第一次會這樣寫，結果被擋下來。在 PostgreSQL 19.0 上實測：

```sql
SELECT region, rep FROM sales
WHERE row_number() OVER (PARTITION BY region ORDER BY amount DESC) <= 2;
-- ERROR:  42P20: window functions are not allowed in WHERE

SELECT region, rep, row_number() OVER (PARTITION BY region ORDER BY amount DESC) AS rn
FROM sales WHERE rn <= 2;
-- ERROR:  42703: column "rn" does not exist
```

原因是 SQL 的邏輯處理順序：`WHERE` 先篩資料，視窗函數是在篩完之後才計算，所以在 `WHERE` 裡還沒有名次可用；而 `SELECT` 裡的別名，同一層的 `WHERE` 也看不到。解法是把視窗函數放在內層，外層再篩：子查詢或 CTE 都可以，結果相同（都是上面的 7 列）。

```sql
WITH r AS (
  SELECT *, row_number() OVER (PARTITION BY region ORDER BY amount DESC NULLS LAST, sale_id) AS rn
  FROM sales)
SELECT region, rep, amount FROM r WHERE rn <= 2 ORDER BY region, rn;
```

### PostgreSQL 19 有 QUALIFY 嗎？

有些資料庫提供 `QUALIFY`，可以直接在視窗函數結果上過濾，不用多包一層。**PostgreSQL 19.0 沒有。** 實測：

```sql
SELECT version();
-- PostgreSQL 19.0 on x86_64-pc-linux-gnu, compiled by gcc (GCC) 14.4.1

SELECT region, rep, row_number() OVER (PARTITION BY region ORDER BY amount DESC) AS rn
FROM sales QUALIFY rn <= 2;
-- ERROR:  42601: syntax error at or near "rn"

SELECT region, rep FROM sales
QUALIFY row_number() OVER (PARTITION BY region ORDER BY amount DESC) <= 2;
-- ERROR:  42601: syntax error at or near "row_number"
```

錯誤訊息指到的是 `QUALIFY` 後面那個字，而不是 `QUALIFY` 本身：因為在 PostgreSQL 眼裡，`FROM sales QUALIFY` 的 `QUALIFY` 只是資料表的別名，接下來的 `rn` 才是不該出現的字。看到這個訊息，不是你的條件寫錯，而是這個語法根本不存在。

## 取前 N 名的另外幾種寫法

### FETCH FIRST N ROWS WITH TIES：整張表前 N 名，並列全拿

```sql
SELECT region, rep, amount FROM sales
ORDER BY amount DESC NULLS LAST
FETCH FIRST 2 ROWS WITH TIES;
```

南區的阿嘉、小琪、阿忠都是 900，所以回傳 **3 列**（要求 2 列，並列者全拿）。對照 `LIMIT 2`（加 tiebreak）只會回阿忠和小琪。注意 `WITH TIES` 一定要有 `ORDER BY`：

```text
SELECT region, rep FROM sales FETCH FIRST 2 ROWS WITH TIES;
ERROR:  42601: WITH TIES cannot be specified without ORDER BY clause
```

### LATERAL ... LIMIT N：把「每組」交給資料庫跑迴圈

迴圈沒有錯，錯在讓應用程式去跑。LATERAL 就是「對每一列外層資料，各跑一次內層查詢」，而且是在資料庫裡面。

```sql
SELECT r.region, l.rep, l.amount
FROM regions r
LEFT JOIN LATERAL (
  SELECT s.rep, s.amount FROM sales s
  WHERE s.region = r.region
  ORDER BY s.amount DESC NULLS LAST, s.sale_id
  LIMIT 2
) l ON true
ORDER BY r.region, l.amount DESC NULLS LAST, l.rep;
```

結果：中區 阿宏 800、小美 700；北區 阿德 500、小芳 450；南區 阿忠 900、小琪 900；東區 阿山 400；**離島 NULL**。`LEFT JOIN LATERAL ... ON true` 把沒有業務的離島留下來；改成 `CROSS JOIN LATERAL` 只剩 7 列，離島整個消失。要列出「所有區域，包括沒資料的」時，這個差別很重要。

把 `LIMIT 2` 換成 `FETCH FIRST 2 ROWS WITH TIES`（并且 ORDER BY 不加 tiebreak），就得到「每區前兩名、並列全拿」，共 10 列：北區多了大偉，南區 3 列，離島仍是 NULL 一列。

### DISTINCT ON：只要第 1 名的捷徑

```sql
SELECT DISTINCT ON (region) region, rep, amount
FROM sales
ORDER BY region, amount DESC NULLS LAST, sale_id;
```

回傳阿宏、阿德、阿忠、阿山，四區各一人。`DISTINCT ON` 是 PostgreSQL 的擴充語法，只適合 N = 1。兩個提醒：

- 沒有 tiebreak 的版本（只排到 `amount DESC NULLS LAST`），這次執行剛好也回同樣四人，但這是**運氣**，沒有任何保證（第 3 篇已經講過）。
- `ORDER BY amount DESC` 忘了 `NULLS LAST` 的話，中區第一名會變成業績還沒填的小雯（NULL）。

### 相關子查詢計數法：「比我大的有幾個」

原貼回覆裡也有這種寫法：數一數同組裡比我大的有幾個，少於 N 個就是前 N 名。

```sql
SELECT s.region, s.rep, s.amount FROM sales s
WHERE (SELECT count(*) FROM sales s2
       WHERE s2.region = s.region AND s2.amount > s.amount) < 2;
```

這個寫法的並列行為等同 `rank`：同分的人「比我大的」數量相同，所以全部都留下，共 **10 列**。比 `rank <= 2` 的 9 列還多一列，多的是：

- 中區的小雯，業績是 NULL。`s2.amount > NULL` 永遠不成立，所以「比我大的有 0 個」，她被當成第 1 名。

加上 tiebreak（`amount 較大，或 amount 相同且 sale_id 較小`）後變成 8 列，行為像 `row_number`，但小雯仍然會誤入中區。要把 NULL 列排除，必須額外加 `s.amount IS NOT NULL`，得到 9 列，才和 `rank <= 2` 一致。

換句話說：**這種寫法看起來簡單，但並列和 NULL 的行為都是「附帶」的，不是你寫出來的。** 能用視窗函數或 LATERAL 時，優先用它們。

## 前 N 名之外，其他人合計成一列

報表常要「前兩名各列一行，其餘合併成『其他』」。先用 `row_number` 標出名次，再用 `CASE` 把第 3 名之後歸成同一組：

```sql
WITH r AS (
  SELECT region, rep, amount,
         row_number() OVER (PARTITION BY region ORDER BY amount DESC NULLS LAST, sale_id) AS rn
  FROM sales WHERE amount IS NOT NULL)
SELECT region,
       CASE WHEN rn <= 2 THEN rep ELSE '其他' END AS label,
       count(*) AS n, sum(amount) AS total
FROM r
GROUP BY region, CASE WHEN rn <= 2 THEN rep ELSE '其他' END
ORDER BY region, (CASE WHEN rn <= 2 THEN rep ELSE '其他' END = '其他'), total DESC;
```

```text
 region | label | n | total
--------+-------+---+-------
 中區   | 阿宏  | 1 |   800
 中區   | 小美  | 1 |   700
 中區   | 其他  | 1 |   600
 北區   | 阿德  | 1 |   500
 北區   | 小芳  | 1 |   450
 北區   | 其他  | 3 |   850
 南區   | 阿忠  | 1 |   900
 南區   | 小琪  | 1 |   900
 南區   | 其他  | 2 |  1100
 東區   | 阿山  | 1 |   400
```

要小計與總計，把 `GROUP BY` 換成 `ROLLUP (region, label)`：各區小計 中區 2100、北區 1800、南區 2900、東區 400，總計 7200。我們還用 `EXCEPT` 檢查：「前 N 名＋其他」合併後的各區加總，與原表各區的 `sum(amount)` 兩個方向的差集都是 **0 列**，沒有人被漏掉或重複計算。

## 取「前 20%」：三種百分比，三個答案

主管第二個問題常是：「每班前 20%」。PostgreSQL 沒有 `FETCH FIRST n PERCENT`：

```text
SELECT student FROM exam ORDER BY score DESC FETCH FIRST 20 PERCENT ROWS ONLY;
ERROR:  42601: syntax error at or near "PERCENT"
```

能用的是 `ntile`、`percent_rank`、`cume_dist` 三個函數，但在有並列時，它們給的「前 20%」不一樣。測試資料：A、B 兩班各 10 人；A 班 90 分有 2 人並列，B 班 88 分有 3 人並列。

| 條件 | A 班 | B 班 |
|---|---|---|
| `ntile(5) = 1` | a1、a2 | b1、b2 |
| `percent_rank() <= 0.2` | a1、a2、a3 | b1、b2、b3、b4 |
| `cume_dist() <= 0.2` | a1 | b1 |
| `row_number() <= ceil(人數 * 0.2)` | a1、a2 | b1、b2 |

為什麼會這樣：

- `ntile(5)` 把 10 人**硬切**成 5 桶，並列的人會被切到不同桶（A 班的 a2、a3 都是 90 分，卻一個在第 1 桶、一個在第 2 桶）。
- `percent_rank` 是「比我分數高的人數 ÷（總人數 − 1）」，並列的人拿到同樣的值（a2、a3 都是 0.111），所以並列者全留；
- `cume_dist` 是「分數不低於我的人數 ÷ 總人數」，a2、a3 都是 0.300，超過 0.2，兩個都被排除。

另外在 PostgreSQL 19 上我們還驗證了一件事：**LATERAL 內的 `LIMIT` 可以放子查詢，並引用外層欄位**，所以每班取前 20% 也可以寫成：

```sql
SELECT c.class, l.student
FROM (SELECT DISTINCT class FROM exam) c
CROSS JOIN LATERAL (
  SELECT student FROM exam e WHERE e.class = c.class
  ORDER BY score DESC
  LIMIT (SELECT ceil(count(*) * 0.2)::int FROM exam e2 WHERE e2.class = c.class)
) l;
```

結果 4 列：a1、a2、b1、b2，與 `row_number <= ceil(人數 * 0.2)` 一致。（這是個人實測的結論：我一開始以為這種寫法會被擋，結果它可以執行。）

## 原貼的另外兩個需求

### 每科最高分的學生

```sql
CREATE TABLE score (cno text NOT NULL, sno text NOT NULL, degree int NOT NULL, PRIMARY KEY (cno, sno));
INSERT INTO score VALUES ('C1','s1',90),('C1','s2',95),('C1','s3',95),('C2','s1',80),('C2','s4',70),('C3','s2',60);
```

直覺寫法是 `SELECT cno, sno, max(degree) FROM score GROUP BY cno`，PostgreSQL 回：

```text
ERROR:  42803: column "score.sno" must appear in the GROUP BY clause or be used in an aggregate function
```

（細節請看第 3 篇。）正確寫法有好幾種，結果都一樣：JOIN 回每科最高分、`rank() = 1`、`(cno, degree) IN (SELECT cno, max(degree) ...)`，都回 **4 列**：C1 的 s2、s3（並列 95）、C2 的 s1、C3 的 s2。如果業務規則是「每科只要一位」，用 `DISTINCT ON (cno)` 並在 ORDER BY 最後加 `sno` 當 tiebreak，則回 3 列。

### 依類別加總，同時帶出最早一筆的其他欄位

```sql
CREATE TABLE txn (id int PRIMARY KEY, type text NOT NULL, amt int NOT NULL, dt date NOT NULL, value text NOT NULL);
INSERT INTO txn VALUES
 (1,'A',10,'2017-07-01','v1'),(2,'A',20,'2017-07-01','v2'),(3,'A',30,'2017-07-05','v3'),
 (4,'B',5,'2017-07-02','v4'),(5,'B',15,'2017-07-03','v5'),(6,'C',100,'2017-07-04','v6');
```

需求：每個 type 的 amt 加總，加上最早一筆的 dt 與 value。A 的最早日期 7/1 有兩筆（id 1、2），所以要先決定「最早一筆」怎麼定義：我們用 `ORDER BY dt, id`。

我們寫了六種寫法：視窗（`sum() OVER` ＋ `row_number`）、`DISTINCT ON` ＋ `sum() OVER`、先 `GROUP BY` 求和再 JOIN `DISTINCT ON`、相關子查詢、`(array_agg(dt ORDER BY dt, id))[1]`、`LATERAL`。結果都是：

```text
 type | total |     dt     | value
------+-------+------------+-------
 A    |    60 | 2017-07-01 | v1
 B    |    20 | 2017-07-02 | v4
 C    |   100 | 2017-07-04 | v6
```

並且以第一種為基準，與其他五種做 `EXCEPT`（兩個方向）比對，十個差集全是 **0 列**。

兩個常見陷阱也實測了：

- 用 `min(dt)` 當 JOIN 條件，**A 會出現兩列**（v1 與 v2），因為 7/1 有兩筆。
- 先 JOIN 回去再加總，A 的總額變成 **120**（正確是 60），因為兩筆最早資料各自 JOIN 到三筆明細，總額被重複計算。

![每組前 N 名最常踩的六個坑](/images/posts/ptt04-pg19-top-n-per-group/ptt04-traps.png)

## 硬核驗證：什麼時候這些寫法真的等價？

我們用 `EXCEPT` 檢查：兩個方向的差集都要是 0 列才算相同。

**1. 有 tiebreak（剛好 N 列）：** `row_number <= 2`、`LATERAL ... LIMIT 2`、含 tiebreak 的相關子查詢，三種寫法兩兩 `EXCEPT` 結果全是 0（共 4 個差集）。

**2. 並列全拿：** `rank <= 2`、`LATERAL ... FETCH FIRST 2 ROWS WITH TIES`、不含 tiebreak 的相關子查詢（並排除 NULL 的前提下），兩兩 `EXCEPT` 也全是 0。

**3. `dense_rank <= 2` 與 `rank <= 2` 不是同一件事：** 前者比後者多出的那一列是南區的小宇（200），反向差集 0 列。

**4. 放大到 20 萬列：** 100 個區域、每區 2000 筆、索引 `(region_id, amount DESC, id)`。取前 3 名，只比對 `region_id <= 5` 的資料：三種寫法各回 15 列，差集全是 0。而全部 100 區取前 3 名時，`rank <= 3` 回 **540** 列，`row_number <= 3` 回 **300** 列，多出來的 240 列就是並列者。

## 計畫長什麼樣（只看形狀，沒有量時間）

```sql
CREATE TABLE regions_big (region_id int PRIMARY KEY);
INSERT INTO regions_big SELECT g FROM generate_series(1, 100) g;
CREATE TABLE sales_big (id int PRIMARY KEY, region_id int NOT NULL REFERENCES regions_big, amount int NOT NULL);
INSERT INTO sales_big SELECT g, 1 + g % 100, ((g * 7919) % 10007) / 20 FROM generate_series(1, 200000) g;
CREATE INDEX sales_big_region_amount_idx ON sales_big (region_id, amount DESC, id);
ANALYZE regions_big; ANALYZE sales_big;
```

```sql
EXPLAIN (COSTS OFF)
SELECT region_id, id, amount FROM (
  SELECT *, row_number() OVER (PARTITION BY region_id ORDER BY amount DESC, id) AS rn FROM sales_big) x
WHERE rn <= 3;
```

```text
 Subquery Scan on x
   ->  WindowAgg
         Window: w1 AS (PARTITION BY region_id ORDER BY amount, id ROWS UNBOUNDED PRECEDING)
         Run Condition: (row_number() OVER w1 <= 3)
         ->  Index Only Scan using sales_big_region_amount_idx on sales_big
```

幾個值得注意的點：

- `row_number <= 3` 與 `rank <= 3` 都出現 `Run Condition`：視窗往下算到名次超過 3 就停，不需要把每區全部算完。資料由索引依序提供，**沒有 Sort**。
- 把索引拿掉再看同一句（在交易裡 `DROP INDEX`，看完 `ROLLBACK TO`）：`Run Condition` 還在，但下面多了 `Sort`（`Sort Key: region_id, amount DESC, id`）加 `Seq Scan`。
- `LATERAL ... LIMIT 3`（以及 `WITH TIES` 版）：`Nested Loop` ← 外層 `Seq Scan on regions_big`，內層 `Limit` ← `Index Only Scan`（`Index Cond: region_id = r.region_id`），每個區域各走一次索引。
- `DISTINCT ON`：`Unique` ← `Index Only Scan`。
- 相關子查詢計數法：外層 `Seq Scan` 加 `Filter: (SubPlan ...) < 3`，內層每列各做一次聚合。
- 整張表的前 10 名（不分組）用 `EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY OFF)` 看，`Sort` 節點顯示 `Sort Method: top-N heapsort`：只保留目前最大的 10 列，不必把 20 萬列全排完。

這裡只比較**形狀**；哪一種比較快，取決於資料量、索引、並列數量與硬體，本文沒有計時，也不下這種結論。

## 怎麼選？

| 你要的 | 建議寫法 |
|---|---|
| 每組剛好 N 列 | `row_number` 加唯一 tiebreak，或 `LATERAL ... LIMIT N` |
| 每組前 N 名，並列全留 | `rank`，或 `LATERAL ... FETCH FIRST N ROWS WITH TIES` |
| 每組只要第 1 名 | `DISTINCT ON`（加 tiebreak），或 `row_number = 1` |
| 要保留沒有資料的組 | `LEFT JOIN LATERAL ... ON true` |
| 前 N 名＋其他 | `row_number` 加 `CASE` 與 `GROUP BY` |
| 前百分之幾 | 先決定並列規則，再選 `percent_rank`、`cume_dist` 或 `row_number <= ceil(...)` |
| 數 NULL 的組 | 一律加 `NULLS LAST`，或先排除 NULL |

小梅最後交給主管的，是一份用 `rank` 做的表：北區阿德、小芳、大偉，南區阿忠、小琪、阿嘉。她在表下面加了一行小字：「並列者皆列出」。從此以後，區域增加或減少都不需要改任何程式。

### 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能，也沒有比較速度。EXPLAIN 只用來看計畫形狀。
- 原貼沒有附完整資料與表結構，這裡用自己設計的資料還原概念。資料並列的多寡、NULL 的有無，都會改變各種寫法的結果，請用你自己的資料再驗證一次。
- `row_number` 並列時的先後、`DISTINCT ON` 沒有 tiebreak 時的選擇，這次剛好出現某個結果，不代表之後也是。
- PostgreSQL 19.0 沒有 `QUALIFY`，以後的版本是否加入，請以官方文件為準。

### 延伸閱讀

- 前三篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)
- PostgreSQL 官方文件：[視窗函數](https://www.postgresql.org/docs/current/functions-window.html)、[視窗函數教學](https://www.postgresql.org/docs/current/tutorial-window.html)、[SELECT（LIMIT、WITH TIES、LATERAL、DISTINCT ON）](https://www.postgresql.org/docs/current/sql-select.html)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
