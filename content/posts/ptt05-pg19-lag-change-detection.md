---
title: "誰換了部門？用 LAG 看「上一列」，不必自己跟自己 JOIN"
date: 2026-12-14T11:43:31+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "LAG", "LEAD", "window function", "IS DISTINCT FROM", "IGNORE NULLS", "gaps and islands", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "想找出「哪一年換了部門」：每一列和上一列比就好。在 PostgreSQL 19 實測 LAG/LEAD 的 offset 與 default、<> 與 IS DISTINCT FROM 的 NULL 差異、連續狀態收成一段並算持續時間、ORDER BY 並列讓 LAG 換答案、自我 JOIN 的陷阱、LAG(...) IGNORE NULLS 是否支援，以及 LAST_VALUE 的預設 frame。"
---

> **「PTT 真實問題 × PG 19」系列第 5 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現，一步一步看資料庫到底怎麼想。這一篇的靈感來自這則老問題：[列出一個欄位中開始變化的前後值（員工換單位）](https://www.ptt.cc/bbs/Database/M.1461836341.A.213.html)。前四篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)、[每個區域業績前兩名，第二名並列怎麼辦？](/posts/ptt04-pg19-top-n-per-group/)

![誰換了單位？不必自己跟自己 JOIN，看「上一列」就好](/images/posts/ptt05-pg19-lag-change-detection/ptt05-hero.png)

## 年底的人事異動表

小惠是一家公司的人資專員。年底前，主管問她一句：「今年有哪些同仁換過部門？換之前在哪、換之後在哪？」

人事系統裡，每位員工每年一列，記著那一年所屬的單位。小惠的第一個念頭是：把這張表複製一份，兩份並排，把「今年」那份和「去年」那份用員工編號對起來，不一樣的就是換過的。她在試算表裡 VLOOKUP 了半天，結果有兩位員工中間有一年沒資料、對不起來；還有一位員工，這幾年換了兩次。

後來同事跟她說：「你不用把表複製一份，資料庫有個函數叫 `LAG`，可以直接看『上一列』。」

這其實也是十年前 PTT 上被問過的問題：資料是「員工、年度、單位」，想列出員工在哪一年換了單位，沒有換過的員工不要列，預期結果是換單位那一年的新單位，加上換之前的那一列。當時有回覆提到可以先找出每位員工最早一年的單位再比對。今天我們用 PostgreSQL 19 把這件事做完整，也一起把「真的上線時會踩到的細節」逐一驗證。

## 先說結論（白話版）

1. **「和上一列比」就是 `LAG`，「和下一列比」就是 `LEAD`。** 兩者都要寫清楚 `PARTITION BY`（每個人／每台設備各比各的）和 `ORDER BY`（什麼叫「上一列」）。
2. **比較「有沒有變」要用 `IS DISTINCT FROM`，不要用 `<>`。** 只要有 NULL，`<>` 的結果是「未知」，變化就被漏掉了。但 `IS DISTINCT FROM` 又會把每個分組的第一列（上一列是 NULL）誤當成變化，所以要另外判斷「有沒有上一列」。
3. **每一列都是「一個時間點」，要的是「一段時間」時：** 先標出變化點，累計加總得到「第幾段」，再分組，最後用 `LEAD` 取下一段的開始時間算持續多久。
4. **`ORDER BY` 有並列時，`LAG` 會換答案。** 我們實測：一次沒改任何值的 `UPDATE` 之後，同一句 SQL 回了不同結果。要補上唯一欄位當 tiebreak。
5. **自我 JOIN 可以做，但容易漏、容易多：** 年份不連續會漏、只用 `EXISTS` 會多列出整位員工、不限相鄰會列數暴增。
6. **PostgreSQL 19.0 支援 `IGNORE NULLS`：** `lag`、`lead`、`first_value`、`last_value`、`nth_value` 都可以用；其他函數會報錯。
7. **`LAST_VALUE` 的預設 frame 只到「目前這一列」**，所以回傳的就是自己。要整個分組的最後一列，必須明寫 frame。

## 準備資料：原貼的 14 列

```sql
CREATE TABLE emp_unit (
  num  int  NOT NULL,
  id   int  NOT NULL,
  year int  NOT NULL,
  unit text NOT NULL,
  PRIMARY KEY (id, year)
);
INSERT INTO emp_unit VALUES
 (1,1,99,'A'),(2,1,98,'B'),(3,1,97,'B'),(4,1,96,'B'),
 (1,2,99,'B'),(2,2,98,'B'),(3,2,97,'B'),
 (1,3,97,'C'),(2,3,96,'C'),(3,3,95,'C'),(4,3,94,'B'),
 (1,4,97,'A'),(2,4,96,'B'),(3,4,95,'B');
```

員工 1 在 99 年從 B 換到 A；員工 2 一直是 B；員工 3 在 95 年從 B 換到 C；員工 4 在 97 年從 B 換到 A。原貼希望得到的是 6 列：

```text
 id | year | unit
----+------+------
  1 |   99 | A
  1 |   98 | B
  3 |   95 | C
  3 |   94 | B
  4 |   97 | A
  4 |   96 | B
```

## LAG 與 LEAD：offset 與 default

```sql
SELECT id, year, unit,
       lag(unit) OVER w                 AS prev1,
       lag(unit, 1, '(none)') OVER w    AS prev1_def,
       lag(unit, 2, '(none)') OVER w    AS prev2_def,
       lead(unit) OVER w                AS next1,
       lead(unit, 2, '(none)') OVER w   AS next2_def
FROM emp_unit
WHERE id IN (1, 3)
WINDOW w AS (PARTITION BY id ORDER BY year)
ORDER BY id, year;
```

```text
 id | year | unit | prev1  | prev1_def | prev2_def | next1  | next2_def
----+------+------+--------+-----------+-----------+--------+-----------
  1 |   96 | B    | [NULL] | (none)    | (none)    | B      | B
  1 |   97 | B    | B      | B         | (none)    | B      | A
  1 |   98 | B    | B      | B         | B         | A      | (none)
  1 |   99 | A    | B      | B         | B         | [NULL] | (none)
  3 |   94 | B    | [NULL] | (none)    | (none)    | C      | C
  3 |   95 | C    | B      | B         | (none)    | C      | C
  3 |   96 | C    | C      | C         | B         | C      | (none)
  3 |   97 | C    | C      | C         | C         | [NULL] | (none)
```

幾個重點：

- 第二個參數是 **offset**（往前或往後幾列，預設 1），第三個參數是 **default**（超出分組邊界時用什麼值，預設 NULL）。
- **default 只管「出界」。** 上一列本身存在、但值是 NULL 時，回傳的仍然是 NULL，不會變成 default。實測（員工 1：97 年 B、98 年 NULL、99 年 A）：`lag(unit, 1, '(first)')` 依序回 `(first)`、`B`、`NULL`。
- default 的型別要和欄位相容：`lag(year, 1, 'none')` 會得到 `ERROR: 22P02: invalid input syntax for type integer: "none"`。
- offset 為 0 時回傳目前列；offset 為負數也可以執行，`lag(unit, -1)` 的結果就等於 `lead(unit)`（我們實測員工 3 完全一致）。不建議這樣寫，只是知道有這回事。
- **沒有 `PARTITION BY` 的話，視窗會跨員工。** 對 `OVER (ORDER BY id, year)`，員工 2 的第一列拿到的「上一列」是員工 1 的最後一列（A）；加上 `PARTITION BY id` 後才是 NULL。

## 偵測變化：和上一列比

先看每一列和上一列的比較（`unit <> lag(unit)`）：

```text
 id | year | unit | prev_unit | changed
----+------+------+-----------+---------
  1 |   96 | B    | [NULL]    | [NULL]
  1 |   97 | B    | B         | f
  1 |   98 | B    | B         | f
  1 |   99 | A    | B         | t        ← 變了
  ...
  3 |   94 | B    | [NULL]    | [NULL]
  3 |   95 | C    | B         | t        ← 變了
```

每個分組的第一列沒有上一列，所以 `changed` 是 NULL，不是 true 也不是 false。原貼要的結果，要同時帶出「換單位後的新單位列」與「換之前的那一列」，所以同時看 `LAG` 與 `LEAD`：

```sql
SELECT id, year, unit FROM (
  SELECT id, year, unit,
         lag(year)  OVER w AS prev_year,  lag(unit)  OVER w AS prev_unit,
         lead(year) OVER w AS next_year,  lead(unit) OVER w AS next_unit
  FROM emp_unit
  WINDOW w AS (PARTITION BY id ORDER BY year)) x
WHERE (prev_year IS NOT NULL AND unit IS DISTINCT FROM prev_unit)   -- 換單位後的新單位列
   OR (next_year IS NOT NULL AND unit IS DISTINCT FROM next_unit)   -- 換單位前的那一列
ORDER BY id, year DESC;
```

結果正是上面那 6 列。我們把這個結果與原貼預期的 6 列做 `EXCEPT`（兩個方向）：

```text
     d      | count
------------+-------
 got - want |     0
 want - got |     0
```

如果只要「從哪個單位換到哪個單位」，只留下新單位列就好：

```text
 id | year | from_unit | to_unit
----+------+-----------+---------
  1 |   99 | B         | A
  3 |   95 | B         | C
  4 |   97 | B         | A
```

![誰換了單位](/images/posts/ptt05-pg19-lag-change-detection/ptt05-hero.png)

## NULL：<> 看不見，IS DISTINCT FROM 又要小心第一列

單位欄位有可能是 NULL（例如這一年的單位還沒登錄）。我們另外準備了一張 `emp_null`：

```text
 id | year | unit
----+------+--------
  1 |   97 | B
  1 |   98 | [NULL]
  1 |   99 | A
  2 |   97 | [NULL]
  2 |   98 | [NULL]
  2 |   99 | [NULL]
  3 |   97 | A
  3 |   98 | A
  3 |   99 | [NULL]
```

三種寫法，結果完全不同：

| 寫法 | 列數 | 實際回傳 |
|---|---|---|
| `WHERE unit <> prev_unit` | **0** | 全部漏掉：只要其中一邊是 NULL，比較結果就是「未知」，被 WHERE 當成不成立 |
| `WHERE unit IS DISTINCT FROM prev_unit`（沒排除第一列） | **5** | 員工 1 的 97、98、99 年，員工 3 的 97、99 年 |
| `IS DISTINCT FROM` 加上「有上一列」 | **3** | 員工 1：98 年 B→NULL、99 年 NULL→A；員工 3：99 年 A→NULL |

第二種的 5 列裡，員工 1 與員工 3 的第一列（97 年）被當成「變化」，因為上一列是 NULL、這一列是 B 或 A，兩者「不同」。但員工 2 的第一列卻沒被列出，因為上一列 NULL、這一列也是 NULL，在 `IS DISTINCT FROM` 的眼中是「相同」。結果既不是「全部第一列」，也不是「沒有第一列」，非常容易誤判。

正確做法是另外判斷「有沒有上一列」。判斷依據不要用 `lag(unit) IS NOT NULL`（unit 本身可能是 NULL），而要用一定不會是 NULL 的欄位：

```sql
-- 方法一：用 lag(year) 判斷有沒有上一列
SELECT id, year, prev_unit, unit FROM (
  SELECT id, year, unit, lag(unit) OVER w AS prev_unit, lag(year) OVER w AS prev_year
  FROM emp_null WINDOW w AS (PARTITION BY id ORDER BY year)) x
WHERE prev_year IS NOT NULL AND unit IS DISTINCT FROM prev_unit;

-- 方法二：用 row_number() 判斷是不是第一列
SELECT id, year, prev_unit, unit FROM (
  SELECT id, year, unit, lag(unit) OVER w AS prev_unit, row_number() OVER w AS rn
  FROM emp_null WINDOW w AS (PARTITION BY id ORDER BY year)) x
WHERE rn > 1 AND unit IS DISTINCT FROM prev_unit;
```

兩種寫法都回 3 列。另一個常見的做法是 `coalesce(unit, '') <> coalesce(prev_unit, '')`，在這份資料上也是 3 列，但它把 NULL 與空字串當成同一個值，資料裡若真的有空字串就會漏判，所以只在「確定資料不會出現這個哨兵值」時才適合。

![NULL 與第一列](/images/posts/ptt05-pg19-lag-change-detection/ptt05-null.png)

### 多次異動與缺年份

員工在不同年份換過兩次以上，或者中間缺了一年，LAG 都能照樣處理。我們另外準備 `emp_gap`：員工 5（95 年 A、97 年 B，缺 96 年）、員工 6（A、B、A、A、C 連續五年）、員工 7（A、A）。偵測結果：

```text
 id | year | from_unit | to_unit
----+------+-----------+---------
  5 |   97 | A         | B
  6 |   96 | A         | B
  6 |   97 | B         | A
  6 |   99 | A         | C
```

員工 5 缺了 96 年，LAG 看的是「資料裡的上一列」，所以還是能抓到 95 → 97 的那一次變化；員工 7 從頭到尾是 A，不會出現。

## 連續相同的狀態，收成一段；每一段持續多久

單位是「一年一列」，更常見的情境是**事件記錄**：設備每隔一段時間回報一次狀態，同樣的狀態常常連續出現很多次。我們想知道「每一段連續的 up／down 從幾點到幾點、持續多久」。

```sql
CREATE TABLE dev_log (id int PRIMARY KEY, device text NOT NULL, ts timestamp NOT NULL, status text NOT NULL);
INSERT INTO dev_log VALUES
 (1,'d1','2026-12-14 08:00','up'),  (2,'d1','2026-12-14 08:05','up'),   (3,'d1','2026-12-14 08:10','down'),
 (4,'d1','2026-12-14 08:20','down'), (5,'d1','2026-12-14 08:25','up'),   (6,'d1','2026-12-14 09:00','up'),
 (7,'d2','2026-12-14 08:00','down'), (8,'d2','2026-12-14 08:30','up'),
 (9,'d3','2026-12-14 08:00','up');
```

做法是三步：**標出變化點 → 累計加總得到「第幾段」→ 分組取起訖**。

```sql
WITH f AS (
  SELECT *, (status IS DISTINCT FROM lag(status) OVER w)::int AS chg
  FROM dev_log
  WINDOW w AS (PARTITION BY device ORDER BY ts, id)),
r AS (
  SELECT *, sum(chg) OVER (PARTITION BY device ORDER BY ts, id) AS run_no FROM f)
SELECT device, run_no, status, min(ts) AS start_ts, max(ts) AS last_ts, count(*) AS n
FROM r GROUP BY device, run_no, status ORDER BY device, run_no;
```

```text
 device | run_no | status | start_t  |  last_t  | n
--------+--------+--------+----------+----------+---
 d1     |      1 | up     | 08:00:00 | 08:05:00 | 2
 d1     |      2 | down   | 08:10:00 | 08:20:00 | 2
 d1     |      3 | up     | 08:25:00 | 09:00:00 | 2
 d2     |      1 | down   | 08:00:00 | 08:00:00 | 1
 d2     |      2 | up     | 08:30:00 | 08:30:00 | 1
 d3     |      1 | up     | 08:00:00 | 08:00:00 | 1
```

這裡刻意用 `IS DISTINCT FROM`：每台設備的第一列，上一列是 NULL，所以 `chg` 自然是 1，第一段的編號就從 1 開始，不需要另外處理第一列。

另一個常見寫法是「行號相減」（gaps and islands）：全部分組的 `row_number` 減去「同狀態分組」的 `row_number`，同一段連續的狀態會得到同一個數字。我們把兩種方法的結果做 `EXCEPT`：

```text
   d   | count
-------+-------
 a - b |     0
 b - a |     0
```

### 每一段持續多久：LEAD

「持續時間」不是 `last_ts - start_ts`，因為最後一筆事件之後，狀態還會維持到**下一段開始**才結束。所以用 `LEAD` 取下一段的開始時間；最後一段沒有下一段，就用「現在」（這裡是 09:30）。

```sql
SELECT device, status, start_ts,
       next_start,
       coalesce(next_start, timestamp '2026-12-14 09:30') - start_ts AS duration,
       next_start IS NULL AS still_open
FROM (SELECT device, status, start_ts,
             lead(start_ts) OVER (PARTITION BY device ORDER BY start_ts) AS next_start
      FROM runs) x;   -- runs 是上一步的結果
```

```text
 device | status | start_t  |  end_t   | duration | still_open
--------+--------+----------+----------+----------+------------
 d1     | up     | 08:00:00 | 08:10:00 | 00:10:00 | f
 d1     | down   | 08:10:00 | 08:25:00 | 00:15:00 | f
 d1     | up     | 08:25:00 | [NULL]   | 01:05:00 | t
 d2     | down   | 08:00:00 | 08:30:00 | 00:30:00 | f
 d2     | up     | 08:30:00 | [NULL]   | 01:00:00 | t
 d3     | up     | 08:00:00 | [NULL]   | 01:30:00 | t
```

d1 的第一段 up，最後一筆事件在 08:05，但實際到 08:10 才換成 down。如果用「最後一筆事件時間」當結束，就少算了 5 分鐘（我們實測：d1 兩個轉換都差 5 分鐘，d2 差 30 分鐘）。

若只想知道「每台設備在每種狀態待了多久」，不必先分段，直接對每個事件取 `lead(ts)` 再按狀態加總：

```text
 device | status |  total
--------+--------+----------
 d1     | down   | 00:15:00
 d1     | up     | 01:15:00
 d2     | down   | 00:30:00
 d2     | up     | 01:00:00
 d3     | up     | 01:30:00
```

![連續相同狀態與持續時間](/images/posts/ptt05-pg19-lag-change-detection/ptt05-runs.png)

## ORDER BY 有並列時：LAG 會換答案

如果 `ORDER BY ts` 有兩筆的時間完全相同，哪一筆是「上一列」？資料庫沒有保證。我們放一台設備 d4：id 21（up）與 id 22（down）都在 08:00:00，id 23（up）在 08:10:00。

```sql
SELECT id, ts, status,
       lag(status) OVER (PARTITION BY device ORDER BY ts) AS prev_status,
       lag(id)     OVER (PARTITION BY device ORDER BY ts) AS prev_id
FROM tie_log ORDER BY ts, id;
```

| id | status | 第一次：prev_status（prev_id） | 做完一次沒有改值的 UPDATE 之後 |
|---|---|---|---|
| 21 | up | NULL（NULL） | **down（22）** |
| 22 | down | up（21） | **NULL（NULL）** |
| 23 | up | down（22） | **up（21）** |

中間做的事情只有一句：

```sql
UPDATE tie_log SET status = status WHERE id = 21;   -- 沒有改任何值
```

這句讓 id 21 這一列在磁碟上搬了家（我們看 `ctid`：`(0,1)` 變成 `(0,4)`），原本排第一的 21 和 22 順序被交換，整個結果跟著翻轉。**資料沒有任何改變，答案卻換了**。這就是第 3 篇講過的「不要讓答案靠運氣」。

直接的影響是「變化」被誤判：只用 `ts` 排序時，上面這個狀態算出的變化是 **1** 次，補上唯一欄位後是 **2** 次（up→down、down→up）。修法只有一個：**ORDER BY 最後加上唯一的欄位**：

```sql
lag(status) OVER (PARTITION BY device ORDER BY ts, id)
```

加了 `id` 之後，UPDATE 前後的結果完全一樣（21 是第一列，22 的上一列是 21，23 的上一列是 22）。（這個實驗在交易內完成，最後 `ROLLBACK`，資料沒有被改。）

## 自我 JOIN 的做法，與它的陷阱

沒有視窗函數的年代，大家用自我 JOIN。把「這一年」和「下一年」接起來：

```sql
SELECT a.id, b.year AS to_year, a.unit AS from_unit, b.unit AS to_unit
FROM emp_unit a
JOIN emp_unit b ON b.id = a.id AND b.year = a.year + 1
WHERE a.unit <> b.unit;
```

在原貼資料（年份連續）上，這個結果與 `LAG` 版 `EXCEPT` 兩個方向都是 0 列。但是：

| 做法 | 實測結果 | 問題 |
|---|---|---|
| `b.year = a.year + 1` | 缺 96 年的員工 5，**漏掉 (5, 97, A→B)** 1 列 | 假設年份連續 |
| `b.year > a.year`（不限相鄰） | 8 對，真正的變化只有 4 次 | 員工 6 的 95 年 A 會和之後每個不同的單位配成一對 |
| `EXISTS (同員工有別的單位)` | **11 列**（員工 1：4 列、員工 3：4 列、員工 4：3 列），要的只有 6 列 | 整位員工的所有列都被列出 |
| 相鄰 JOIN 用 `<>` | 在 `emp_null` 得 **0**；改 `IS DISTINCT FROM` 得 3 | NULL 一樣會漏 |

要在自我 JOIN 裡找到「真正相鄰的下一列」，需要再加一個 `NOT EXISTS`（找不到中間還有別的列）：

```sql
SELECT a.id, b.year AS to_year, a.unit AS from_unit, b.unit AS to_unit
FROM emp_gap a
JOIN emp_gap b ON b.id = a.id AND b.year > a.year
WHERE NOT EXISTS (SELECT 1 FROM emp_gap c
                  WHERE c.id = a.id AND c.year > a.year AND c.year < b.year)
  AND a.unit IS DISTINCT FROM b.unit;
```

這個版本在 `emp_unit` 與 `emp_gap` 上與 `LAG` 版 `EXCEPT` 都是 0 列。能做到同樣的事，但要寫的東西多很多，而且 `LAG` 一次掃描就好，自我 JOIN 要靠計畫器去找路。

## LAG(...) IGNORE NULLS：PostgreSQL 19 支援嗎？

有些情境「上一列」不是想要的：感測器偶爾沒回報（值是 NULL），我們想要的是「上一個**有值**的讀數」。這時候標準 SQL 的做法是 `IGNORE NULLS`。**我們沒有假設，直接測了。結論：PostgreSQL 19.0 支援。**

測試資料：

```text
 sensor |    t     |  val
--------+----------+--------
 s1     | 08:00:00 |   20.5
 s1     | 08:01:00 | [NULL]
 s1     | 08:02:00 | [NULL]
 s1     | 08:03:00 |   21.0
 s1     | 08:04:00 | [NULL]
 s1     | 08:05:00 |   21.5
 s2     | 08:00:00 | [NULL]
 s2     | 08:01:00 |   19.0
 s2     | 08:02:00 | [NULL]
```

```sql
SELECT sensor, ts, val,
       lag(val) IGNORE NULLS OVER (PARTITION BY sensor ORDER BY ts) AS prev_nn,
       lag(val)              OVER (PARTITION BY sensor ORDER BY ts) AS prev
FROM readings;
```

s1 的結果：

```text
    t     |  val   | prev_nn | prev
----------+--------+---------+--------
 08:00:00 |   20.5 | [NULL]  | [NULL]
 08:01:00 | [NULL] |   20.5  |   20.5
 08:02:00 | [NULL] |   20.5  | [NULL]      ← 預設 RESPECT NULLS：上一列就是 NULL
 08:03:00 |   21.0 |   20.5  | [NULL]
 08:04:00 | [NULL] |   21.0  |   21.0
 08:05:00 |   21.5 |   21.0  | [NULL]
```

我們逐一驗證支援的範圍（全部在 19.0 上實際執行）：

| 寫法 | 結果 |
|---|---|
| `lag(val) IGNORE NULLS OVER (...)`、`lead(val) IGNORE NULLS OVER (...)` | 可用 |
| `lag(val, 2, -1) IGNORE NULLS OVER (...)`（有 offset 與 default） | 可用（s1：前 3 列沒有「前兩個有值」，回 `-1`；08:04 與 08:05 回 20.5） |
| `first_value`、`last_value`、`nth_value` 加 `IGNORE NULLS` | 可用；`last_value(val) IGNORE NULLS OVER (PARTITION BY sensor ORDER BY ts)` 就是「向前填補」（08:01、08:02 填 20.5） |
| `RESPECT NULLS` 明寫 | 可用，等於預設行為 |
| `row_number() IGNORE NULLS OVER (...)`、`rank() IGNORE NULLS ...` | `ERROR: 0A000: function row_number does not allow RESPECT/IGNORE NULLS`（rank 同理） |
| `sum(val) IGNORE NULLS OVER (...)`、一般聚合 `sum(val) IGNORE NULLS` | `ERROR: 42809: aggregate functions do not accept RESPECT/IGNORE NULLS` |
| `lag(val) OVER (...) IGNORE NULLS`（寫在 OVER 後面） | `ERROR: 42601: syntax error at or near "IGNORE"` |

也就是說，`IGNORE NULLS` 要寫在函數的右括號**後面、OVER 前面**，而且只有 `lag`、`lead`、`first_value`、`last_value`、`nth_value` 這幾個可以用。（本文只在 19.0 上測試，其他版本沒有測，請自行確認。）

如果你的環境沒有這個語法，也有一個等價的寫法：用 `count(val)` 的累計值當分組鍵（遇到有值的列才加 1，所以 NULL 會跟著前一個有值的列歸成同一組），再取每組的第一個值：

```sql
SELECT sensor, ts, val,
       first_value(val) OVER (PARTITION BY sensor, grp ORDER BY ts) AS filled
FROM (SELECT *, count(val) OVER (PARTITION BY sensor ORDER BY ts) AS grp FROM readings) x;
```

「上一個有值的讀數」就是把它再 `lag` 一次。我們把 `IGNORE NULLS` 版與這個替代版（`filled` 與 `prev_nn` 兩個欄位）做 `EXCEPT`：

```text
      d       | count
--------------+-------
 ignore - alt |     0
 alt - ignore |     0
```

## FIRST_VALUE / LAST_VALUE：預設 frame 的陷阱

很多人想用 `last_value` 取「這個分組最後一列」，結果拿到的是自己：

```sql
SELECT ts, status,
       first_value(status) OVER w AS first_default,
       last_value(status)  OVER w AS last_default,
       last_value(status)  OVER (w ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_full_frame
FROM dev_log WHERE device = 'd1'
WINDOW w AS (PARTITION BY device ORDER BY ts, id);
```

```text
    t     | status | first_default | last_default | last_full_frame
----------+--------+---------------+--------------+-----------------
 08:00:00 | up     | up            | up           | up
 08:05:00 | up     | up            | up           | up
 08:10:00 | down   | up            | down         | up
 08:20:00 | down   | up            | down         | up
 08:25:00 | up     | up            | up           | up
 09:00:00 | up     | up            | up           | up
```

原因是：有 ORDER BY 的視窗，預設 frame 是 `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`（從分組第一列到目前這一列）。`first_value` 看的是 frame 的第一列，不受影響；`last_value` 看 frame 的最後一列，就是目前這一列。用員工 3 更清楚：`last_value(year)` 在預設 frame 下是 94、95、96、97（跟著目前列走），明寫 frame 後則全是 97。

三種解法：

1. 明寫 `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`；
2. 把排序反過來，用 `first_value(... ORDER BY ts DESC, id DESC)`（上面的資料也回 up）；
3. 如果真的是要「整個分組」，就不要寫 `ORDER BY`，frame 自然是整個分組，但這樣「最後一列」就沒有定義了：我們實測 `last_value(id) OVER (PARTITION BY device)` 在 d1 全部回 6，那是這次的結果，沒有保證。

還有一個細節：預設是 `RANGE`，ORDER BY 相同的列互為「同順位（peers）」，會一起算進 frame。tie_log 中 id 21 與 22 時間相同，預設 frame 下 `last_value(id)` 對兩列都回 **22**；改成 `ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` 則是 21、22。

## 用 EXCEPT 證明：寫法之間是否等價

我們把前面幾種寫法一一比對（兩個方向的差集都要是 0 列）：

- **LAG 版與 LEAD 版：** 各自算出「每一次變化」，（員工：to_year、from_unit、to_unit；設備：to_ts、from_status、to_status），在 `emp_gap`、`emp_null`、`dev_log` 三份資料上，差集全是 0（變化次數 4、3、3）。
- **旗標累計法與行號相減法：** 在 `dev_log` 上差集是 0。
- **放大到 20 萬列：** 1000 台設備、每台 200 筆，每 5 筆換一次狀態。兩種分段法各算出每台設備的段數，差集是 0；每台 40 段，共 40000 段。
- **`IGNORE NULLS` 與 `count()` 分組鍵填補：** 差集是 0。
- **自我 JOIN（NOT EXISTS 相鄰版）與 LAG：** 在 `emp_unit`、`emp_gap` 上差集是 0；`year + 1` 版在 `emp_gap` 上差了 1 列，就是前面看到的 (5, 97, A→B)。

## 計畫長什麼樣（只看形狀，沒有量時間）

在 20 萬列的設備表上（索引 `(device_id, ts, id) INCLUDE (status)`）：

```text
-- lag + lead 同一個視窗
 WindowAgg
   Window: w AS (PARTITION BY device_id ORDER BY ts, id)
   ->  Index Only Scan using dev_big_dev_ts_idx on dev_big

-- 沒有索引時（交易內 DROP INDEX，看完 ROLLBACK TO）
 WindowAgg
   ->  Sort
         Sort Key: device_id, ts, id
         ->  Seq Scan on dev_big
```

- 同一個視窗的 `lag` 與 `lead` **共用一個 WindowAgg**，資料由索引依序提供，不需要 Sort。
- 「變化旗標＋累計加總」兩層視窗，排序一樣，是兩個 `WindowAgg` 疊在一起，中間沒有 Sort。
- 兩個**不同排序**的視窗（`ORDER BY ts` 與 `ORDER BY ts DESC`）：兩個 `WindowAgg`，中間多了 `Incremental Sort`（`Presorted Key: device_id`）。
- 自我 JOIN 版（用每台設備的序號 `seq + 1` 當相鄰）：`Gather` ← `Merge Join`，兩邊各有 `Sort`，一邊還有 `Materialize`。

這裡只比較**形狀**，沒有量任何時間，也不下「哪個比較快」的結論。

## 怎麼選？

| 你要的 | 建議寫法 |
|---|---|
| 和上一列／下一列比較 | `lag`／`lead`，一定要寫 `PARTITION BY` 與唯一的 `ORDER BY` |
| 判斷「有沒有變」 | `IS DISTINCT FROM`，並另外判斷「有上一列」（`lag(year) IS NOT NULL` 或 `row_number() > 1`） |
| 連續相同狀態收成一段 | 變化旗標 ＋ 累計加總，或行號相減 |
| 每一段持續多久 | 下一段開始時間（`lead`）減這一段開始時間；最後一段要有「現在」 |
| 上一個有值的讀數 | `lag(...) IGNORE NULLS`（PG 19.0 支援）；舊環境用 `count()` 分組鍵 |
| 整個分組的最後一列 | 明寫 `ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING`，或反向排序取 `first_value` |
| 沒有視窗函數可用 | 自我 JOIN 加 `NOT EXISTS` 取相鄰列，並用 `IS DISTINCT FROM` |

小惠最後做出的表很簡單：每位員工、換單位的那一年、從哪裡到哪裡。同一份查詢，明年資料多了一年，不需要改任何東西。

![六個細節](/images/posts/ptt05-pg19-lag-change-detection/ptt05-traps.png)

### 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能，也沒有比較速度。EXPLAIN 只用來看計畫形狀。
- 原貼的資料與預期結果已完整重現；其他資料（缺年份、NULL、設備事件、感測值）是為了驗證細節自己設計的，請用你自己的資料再驗證一次。
- 並列時 `LAG` 的結果會不會翻轉，取決於資料在磁碟上的順序與計畫，我們這次的實驗只能證明「可能會」，不能證明「一定會」。
- `IGNORE NULLS` 只在 PostgreSQL 19.0 上測試；舊版本是否支援沒有測，請以官方文件為準。

### 延伸閱讀

- 前四篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)、[每個區域業績前兩名，第二名並列怎麼辦？](/posts/ptt04-pg19-top-n-per-group/)
- PostgreSQL 官方文件：[視窗函數](https://www.postgresql.org/docs/current/functions-window.html)、[視窗函數教學](https://www.postgresql.org/docs/current/tutorial-window.html)、[比較函數與運算子（IS DISTINCT FROM）](https://www.postgresql.org/docs/current/functions-comparison.html)、[視窗函數的呼叫語法（frame）](https://www.postgresql.org/docs/current/sql-expressions.html#SYNTAX-WINDOW-FUNCTIONS)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
