---
title: "編號斷了幾段？NULL 怎麼往下補？gaps and islands 與 fill-down 一次講清楚"
date: 2026-12-14T11:59:01+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "gaps and islands", "range_agg", "multirange", "IGNORE NULLS", "window function", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "連續編號找起點與終點、列出缺號、連續及格幾天、容忍缺一天仍算連續，再到 Excel 匯入後只有第一列有值的 NULL 往下補。在 PostgreSQL 19 實測 row_number 差值、dense_rank、LAG 旗標、range_agg 與 multirange、count() 分組鍵、IGNORE NULLS、遞迴 CTE、相關子查詢，並用 EXCEPT 驗證各寫法等價。"
---

> **「PTT 真實問題 × PG 19」系列第 6 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現，一步一步看資料庫到底怎麼想。這一篇的靈感來自三則老問題：[連續及格天數](https://www.ptt.cc/bbs/Database/M.1586298166.A.7C5.html)、[取得每段連續數字的開始與結束](https://www.ptt.cc/bbs/Database/M.1504684576.A.4C9.html)、[把 NULL 補成前一個非 NULL 的值](https://www.ptt.cc/bbs/Database/M.1728038351.A.C5F.html)。前五篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)、[每個區域業績前兩名，第二名並列怎麼辦？](/posts/ptt04-pg19-top-n-per-group/)、[誰換了部門？用 LAG 看「上一列」](/posts/ptt05-pg19-lag-change-detection/)

![編號斷了幾段？id 減 row_number，同一段的答案一樣](/images/posts/ptt06-pg19-gaps-islands-fill-down/ptt06-hero.png)

## 補習班的三個小麻煩

小安在一間補習班做行政。這週她同時碰到三件事：

1. 老師想頒獎給「最近連續及格最多天」的學生，要她從每天的小考成績算出來。
2. 總務發現學員編號好像少了幾個號碼，問她「到底哪幾段是有的、哪幾個號碼是空的」。
3. 她從 Excel 匯入了一份名單，部門欄位只有每一組的第一列有字，下面全是空白，主管要她「把空白補成上面那個部門」。

這三件事看起來不相干，其實是同一族問題：**資料是一長串有順序的列，我們關心的是「連續的一段」，或者「前一個有值的列」**。前兩件事叫 **gaps and islands**（缺口與島：連續的一段叫島，島與島之間的空隙叫缺口），第三件叫 **fill-down**（往下補值，也叫 last observation carried forward）。

這三件事都出現過在 PTT 的 Database 板上：有人要算每位學生到最近一天為止的連續及格天數；有人要找出一欄 id 裡每一段連續數字的起點與終點；也有人一欄資料是 1、NULL、NULL、5、NULL、NULL、8、NULL、NULL，想把 NULL 補成前一個非 NULL 的值。當時的回覆有的建議用相鄰列的 `LEAD／LAG`，有的提到要有明確的排序欄位。今天我們用 PostgreSQL 19 把它們逐一重現，並把「容易踩的細節」一起驗證。

## 先說結論（白話版）

1. **找連續的一段（島）：** 把 id（或日期）減掉 `row_number()`。同一段連續的資料，這個差值是同一個數字；斷開之後差值就變了。照差值分組，取最小值與最大值，就是每一段的起點與終點。
2. **日期有重複時，要用 `dense_rank()`（或先 `DISTINCT`）。** 用 `row_number` 會把同一段切碎，而且切出來的幾段還會互相重疊。
3. **要「容忍」小缺口**（例如缺一天仍算連續），改用 `LAG` 算和上一列的差距，超過門檻才切段，再累計加總。或者用 PG 14 起的 `range_agg`，把每天各自延伸成兩天長的區間，再合併。
4. **列出缺號：** 用 `generate_series` 展開預期範圍，反向比對；或用 `LEAD` 看下一個值跳了多少。頭尾的缺口 `LEAD` 看不到，要補哨兵列。
5. **NULL 往下補：** 最通用的是「`count(val)` 累計當分組鍵，再取每組第一個值」；PostgreSQL 19 另有 `last_value(val) IGNORE NULLS`（第 5 篇驗證過），一行搞定。只用 `LAG` 補不完，連續兩個以上的 NULL 就失效。
6. **補值一定要有排序欄位，有分組就一定要 `PARTITION BY`。** 我們實測：忘了分組，別的感測器的值會「漏」過來。
7. **每一種寫法，我們都用 `EXCEPT` 兩個方向比對**，14 萬列的島、6 萬個缺口、5 萬列的補值，差集全是 0 列。

## 找出每一段連續的 id

先看原貼的資料：

```sql
CREATE TABLE ids_orig (id int PRIMARY KEY);
INSERT INTO ids_orig VALUES (1),(2),(3),(5),(6),(8),(9),(10);
```

希望得到三段：1–3、5–6、8–10。

### 原貼的做法：自我 JOIN

原貼的解法是給每列一個 `row_number`（`num`），再把表跟自己 JOIN，條件是「id 的差等於 num 的差」，也就是兩列在同一段連續的資料裡：

```sql
WITH tb1 AS (SELECT id, row_number() OVER (ORDER BY id) AS num FROM ids_orig)
SELECT DISTINCT min(t2.id) AS begin_id, max(t2.id) AS end_id
FROM tb1 t1 INNER JOIN tb1 t2 ON t2.id - t1.id = t2.num - t1.num
GROUP BY t1.id
ORDER BY 1;
```

（原貼的欄位叫 `Begin`、`End`，是保留字，這裡改叫 `begin_id`、`end_id`。）結果完全正確：

```text
 begin_id | end_id
----------+--------
        1 |      3
        5 |      6
        8 |     10
```

不過當時就有回覆指出：資料表一大，這種做法會「爆炸」。原因是同一段裡每一對列都會配成一對，一段有 n 列就產生 n² 列。我們數了一下：8 列資料，這個 JOIN 實際產生 **22 列**配對（3² + 2² + 3²）。

### row_number 差值：不用 JOIN

既然「同一段的 id 減 row_number 是同一個數字」，直接用這個數字分組就好：

```sql
SELECT min(id) AS begin_id, max(id) AS end_id, count(*) AS n
FROM (SELECT id, id - row_number() OVER (ORDER BY id)::int AS grp FROM ids_orig) x
GROUP BY grp
ORDER BY 1;
```

先看每列的差值：

```text
 id | rn | grp
----+----+-----
  1 |  1 |   0
  2 |  2 |   0
  3 |  3 |   0
  5 |  4 |   1      ← 4 號缺了，差值從 0 變 1
  6 |  5 |   1
  8 |  6 |   2      ← 7 號缺了，差值變 2
  9 |  7 |   2
 10 |  8 |   2
```

分組結果：

```text
 begin_id | end_id | n
----------+--------+---
        1 |      3 | 3
        5 |      6 | 2
        8 |     10 | 3
```

只要掃描一次、一個視窗函數、一次分組。

### 另外兩種寫法：LAG 旗標、NOT EXISTS

**LAG 旗標加累計加總**：和上一列的差大於 1 就是「新的一段」，把旗標累計起來就是段的編號。這裡有個容易忽略的坑：第一列沒有上一列，旗標是 NULL，累計加總的結果也是 NULL，第一列會自己變成一段。我們實測，沒處理的話得到 **4 段**（1、2–3、5–6、8–10）：

```sql
-- 錯：第一列旗標是 NULL
SELECT min(id) AS begin_id, max(id) AS end_id, count(*) AS n
FROM (SELECT id, sum(brk) OVER (ORDER BY id) AS grp
      FROM (SELECT id, (id - lag(id) OVER (ORDER BY id) > 1)::int AS brk FROM ids_orig) f) x
GROUP BY grp ORDER BY 1;

-- 對：用 coalesce 把第一列補成 0
SELECT min(id) AS begin_id, max(id) AS end_id, count(*) AS n
FROM (SELECT id, sum(brk) OVER (ORDER BY id) AS grp
      FROM (SELECT id, (coalesce(id - lag(id) OVER (ORDER BY id), 0) > 1)::int AS brk FROM ids_orig) f) x
GROUP BY grp ORDER BY 1;
```

加了 `coalesce` 之後是正確的 3 段。**NOT EXISTS**（原貼回覆提到的方向）：先找每一段的起點（前一個 id 不存在），再找這個起點之後最近的終點（下一個 id 不存在）：

```sql
SELECT s.id AS begin_id,
       (SELECT min(e.id) FROM ids_orig e
        WHERE e.id >= s.id
          AND NOT EXISTS (SELECT 1 FROM ids_orig x WHERE x.id = e.id + 1)) AS end_id
FROM ids_orig s
WHERE NOT EXISTS (SELECT 1 FROM ids_orig p WHERE p.id = s.id - 1)
ORDER BY 1;
```

同樣是 3 段，不需要視窗函數，但每一段要做兩次查詢。

![id 減 row_number](/images/posts/ptt06-pg19-gaps-islands-fill-down/ptt06-hero.png)

## 日期有重複：row_number 會把同一段切碎

編號通常不會重複，日期卻常常重複（同一天多筆）。測試資料：

```text
     d      | n
------------+---
 2026-12-01 | 2     ← 同一天兩筆
 2026-12-02 | 1
 2026-12-03 | 2
 2026-12-05 | 1
 2026-12-06 | 2
 2026-12-09 | 1
```

用 `d - row_number()` 的結果：

```text
  begin_d   |   end_d    | n_rows
------------+------------+--------
 2026-12-01 | 2026-12-06 |      5
 2026-12-01 | 2026-12-09 |      2
 2026-12-03 | 2026-12-06 |      2
```

三段互相重疊，完全不對。原因：同一天的兩列各有不同的 `row_number`，差值就不同了。改成 `dense_rank()`（同一天同名次）就恢復正確：

```sql
SELECT min(d) AS begin_d, max(d) AS end_d, count(*) AS n_rows, count(DISTINCT d) AS n_days
FROM (SELECT d, d - dense_rank() OVER (ORDER BY d)::int AS grp FROM d_dup) x
GROUP BY grp ORDER BY 1;
```

```text
  begin_d   |   end_d    | n_rows | n_days
------------+------------+--------+--------
 2026-12-01 | 2026-12-03 |      5 |      3
 2026-12-05 | 2026-12-06 |      3 |      2
 2026-12-09 | 2026-12-09 |      1 |      1
```

（日期減整數，結果還是日期，所以 `d - row_number()::int` 可以直接當分組鍵。先 `DISTINCT` 再用 `row_number` 也行，結果相同。）

### 容忍小缺口：缺一天還算連續

實務上常常是「中間缺一天沒關係」，例如週末沒上課。這時候用 `LAG` 算與上一個日期的差，**超過門檻才切段**：

```sql
SELECT min(d) AS begin_d, max(d) AS end_d, count(*) AS n_days FROM (
  SELECT d, sum(brk) OVER (ORDER BY d) AS grp FROM (
    SELECT d, (coalesce(d - lag(d) OVER (ORDER BY d), 0) > 2)::int AS brk   -- 差距 > 2 天才算斷開
    FROM (SELECT DISTINCT d FROM d_dup) u) f) x
GROUP BY grp ORDER BY 1;
```

```text
  begin_d   |   end_d    | n_days
------------+------------+--------
 2026-12-01 | 2026-12-06 |      5
 2026-12-09 | 2026-12-09 |      1
```

12-03 到 12-05 缺了 12-04 一天，被接起來；12-06 到 12-09 缺了兩天，仍然斷開。門檻越大，段數越少：我們實測門檻 1（必須逐日連續）、2（缺 1 天可）、3（缺 2 天可）依序得到 **3、2、1** 段。

## 連續及格天數（原貼的問題）

原貼的描述是：學生某十天的分數由遠到近是 20, 48, 65, 49, 71, 56, 61, 55, 72, 68，及格是大於 60 分，到最近一天為止連續及格的是最後的 72 與 68，**2 天**。他希望把每位學生每天的情況都列出來。

```sql
CREATE TABLE sdb (pid int PRIMARY KEY, sid text NOT NULL, grade int NOT NULL, gdate date NOT NULL, UNIQUE (sid, gdate));
-- s1 為原貼的十天分數（2026-12-01 到 2026-12-10）；另外加了 s2~s5 做不同情況的驗證
```

### 每一天的「連續及格天數」

```sql
SELECT gdate, grade,
       CASE WHEN grade > 60 THEN row_number() OVER (PARTITION BY sid, grp ORDER BY gdate) ELSE 0 END AS streak
FROM (SELECT *,
        row_number() OVER (PARTITION BY sid ORDER BY gdate)
      - row_number() OVER (PARTITION BY sid, grade > 60 ORDER BY gdate) AS grp
      FROM sdb) x
WHERE sid = 's1' ORDER BY gdate;
```

這是「兩個 row_number 相減」的版本：全部列的序號，減掉「同樣及不及格」那些列的序號，同一段連續及格（或連續不及格）會得到同一個差值。

```text
   gdate    | grade | streak
------------+-------+--------
 2026-12-01 |    20 |      0
 2026-12-02 |    48 |      0
 2026-12-03 |    65 |      1
 2026-12-04 |    49 |      0
 2026-12-05 |    71 |      1
 2026-12-06 |    56 |      0
 2026-12-07 |    61 |      1
 2026-12-08 |    55 |      0
 2026-12-09 |    72 |      1
 2026-12-10 |    68 |      2
```

### 到最近一天為止，每位學生連續及格幾天

只留及格的列，用「日期減 row_number」分段，再挑出「結尾剛好是最後一天」的那一段：

```sql
WITH p AS (SELECT sid, gdate, gdate - (row_number() OVER (PARTITION BY sid ORDER BY gdate))::int AS grp
           FROM sdb WHERE grade > 60),
     i AS (SELECT sid, grp, min(gdate) AS start_d, max(gdate) AS end_d, count(*) AS n FROM p GROUP BY sid, grp)
SELECT s.sid, coalesce(i.n, 0) AS streak, i.start_d, i.end_d
FROM (SELECT DISTINCT sid FROM sdb) s
LEFT JOIN i ON i.sid = s.sid AND i.end_d = (SELECT max(gdate) FROM sdb)
ORDER BY s.sid;
```

```text
 sid | streak |  start_d   |   end_d
-----+--------+------------+------------
 s1  |      2 | 2026-12-09 | 2026-12-10
 s2  |      6 | 2026-12-05 | 2026-12-10
 s3  |      0 | [NULL]     | [NULL]
 s4  |     10 | 2026-12-01 | 2026-12-10
 s5  |      5 | 2026-12-06 | 2026-12-10
```

s3 最後一天不及格（50 分），所以是 0。**s5 是個值得注意的情況**：它十天全部都 70 分，但 12-05 沒有資料。以日曆天來看，連續及格是 12-06 到 12-10，**5 天**；如果用「列數」算（最後一個不及格列之後有幾列），會得到 **9**。日期減 `row_number` 的寫法是以日曆天為準，缺資料的日子會自然斷開；如果你的規則是「沒資料就當沒到班」，這是對的；如果規則是「忽略沒資料的日子」，就要改用別的算法。這是業務規則，不是 SQL 能替你決定的。

另一個思路是「找到最後一個不及格（或沒資料）的日子，之後就是連續及格」，用 `generate_series` 展開日曆天，也得到 s1=2、s2=6、s3=0、s4=10、s5=5。我們把這兩種寫法，加上 `range_agg` 版（下一節），做 `EXCEPT` 比對，差集都是 0 列。

## 列出缺口

總務要的是「缺了哪幾個號碼」。

### 用 generate_series

```sql
SELECT g AS missing_id
FROM generate_series((SELECT min(id) FROM ids_orig), (SELECT max(id) FROM ids_orig)) g
WHERE NOT EXISTS (SELECT 1 FROM ids_orig x WHERE x.id = g)
ORDER BY 1;
```

結果是 4 和 7。優點是可以直接指定範圍：如果規定編號應該是 1 到 12，把 `generate_series` 改成 `(1, 12)`，就會得到 4、7、11、12，包含尾端的 11 與 12。

### 用 LEAD：一個缺口一列

```sql
SELECT id + 1 AS gap_start, next_id - 1 AS gap_end, next_id - id - 1 AS missing
FROM (SELECT id, lead(id) OVER (ORDER BY id) AS next_id FROM ids_orig) x
WHERE next_id - id > 1
ORDER BY 1;
```

```text
 gap_start | gap_end | missing
-----------+---------+---------
         4 |       4 |       1
         7 |       7 |       1
```

它只看「兩個存在的 id 之間」，所以頭尾的缺口看不到。如果規定的範圍是 1 到 12，尾端缺的 11–12 就不見了。補上哨兵列（0 與 13）就能找到：

```sql
SELECT id + 1 AS gap_start, next_id - 1 AS gap_end
FROM (SELECT id, lead(id) OVER (ORDER BY id) AS next_id
      FROM (SELECT id FROM ids_orig UNION ALL SELECT 0 UNION ALL SELECT 13) u) x
WHERE next_id - id > 1 ORDER BY 1;
```

```text
 gap_start | gap_end
-----------+---------
         4 |       4
         7 |       7
        11 |      12
```

日期的缺口也一樣。去重後的日期缺口是 12-04、12-07、12-08；用 `LEAD` 就是兩個缺口：12-04 到 12-04（1 天）、12-07 到 12-08（2 天）。

## PG 14 起的 range_agg：讓資料庫幫你合併區間

PostgreSQL 14 起有 multirange（多重範圍）型別與 `range_agg` 聚合函數。把每個 id 變成一個半開區間 `[id, id+1)`，`range_agg` 會把**相鄰或重疊**的區間自動合併。**我們在 PostgreSQL 19.0 上實際驗證：**

```sql
SELECT range_agg(int4range(id, id + 1)) AS merged FROM ids_orig;
```

```text
        merged
----------------------
 {[1,4),[5,7),[8,11)}
```

三段就是三個區間，要起點與終點，用 `unnest` 展開：

```sql
SELECT lower(r) AS begin_id, upper(r) - 1 AS end_id
FROM (SELECT unnest(range_agg(int4range(id, id + 1))) AS r FROM ids_orig) x
ORDER BY 1;
```

結果與前面完全一樣（1–3、5–6、8–10）。對於含重複的日期，不需要 `dense_rank`：重複的日期會自己合併：

```sql
SELECT range_agg(daterange(d, d + 1)) FROM d_dup;
-- {[2026-12-01,2026-12-04),[2026-12-05,2026-12-07),[2026-12-09,2026-12-10)}
```

**容忍小缺口**也很簡單：把每天各延伸成兩天長的區間 `[d, d+2)`，缺一天的相鄰日期就會接起來；最後的結束日要扣掉多延伸的 2 天：

```sql
SELECT lower(r) AS begin_d, upper(r) - 2 AS end_d
FROM (SELECT unnest(range_agg(daterange(d, d + 2))) AS r FROM d_dup) x ORDER BY 1;
```

```text
  begin_d   |   end_d
------------+------------
 2026-12-01 | 2026-12-06
 2026-12-09 | 2026-12-09
```

和前面 `LAG` 門檻 2 的結果相同。**缺口**也可以直接用 multirange 相減：預期範圍減掉已有的區間：

```sql
SELECT int4multirange(int4range(1, 13)) - range_agg(int4range(id, id + 1)) AS gaps FROM ids_orig;
-- {[4,5),[7,8),[11,13)}
```

連頭尾缺口都有（`[11,13)` 就是 11 與 12）。另外 `range_agg(...) @> 4` 可以直接問「4 在不在」（我們得到 `f`，5 得到 `t`）。

## NULL 往下補

### 原貼的資料

```sql
CREATE TABLE ff_orig (id int PRIMARY KEY, val int);
INSERT INTO ff_orig VALUES (1,1),(2,NULL),(3,NULL),(4,5),(5,NULL),(6,NULL),(7,8),(8,NULL),(9,NULL);
```

希望把 NULL 補成前一個非 NULL 的值：1,1,1,5,5,5,8,8,8。原貼有人回覆「要有第二個排序用的欄位，不然資料反序出來值不一樣」，這是對的：**資料表沒有天生的順序**，「上一個」必須由排序欄位決定，這裡的 `id` 就是。

![NULL 往下補](/images/posts/ptt06-pg19-gaps-islands-fill-down/ptt06-filldown.png)

### 方法一：count() 當分組鍵 ＋ first_value

```sql
SELECT id, val,
       first_value(val) OVER (PARTITION BY grp ORDER BY id) AS filled
FROM (SELECT *, count(val) OVER (ORDER BY id) AS grp FROM ff_orig) x
ORDER BY id;
```

`count(val)` 只會算非 NULL 的值，所以累計起來，每遇到一個非 NULL，`grp` 就加 1；NULL 的那幾列跟著前面的非 NULL 歸在同一組。每組的第一列正好就是那個非 NULL，用 `first_value` 取出來：

```text
 id |  val   | filled
----+--------+--------
  1 |      1 |      1
  2 | [NULL] |      1
  3 | [NULL] |      1
  4 |      5 |      5
  5 | [NULL] |      5
  6 | [NULL] |      5
  7 |      8 |      8
  8 | [NULL] |      8
  9 | [NULL] |      8
```

### 方法二：PG 19 的 IGNORE NULLS

第 5 篇我們驗證過：PostgreSQL 19.0 支援 `IGNORE NULLS`（用在 `lag`、`lead`、`first_value`、`last_value`、`nth_value`）。往下補就是「到目前這一列為止，最後一個非 NULL」：

```sql
SELECT id, val,
       last_value(val) IGNORE NULLS OVER (ORDER BY id) AS last_nn,
       lag(val)        IGNORE NULLS OVER (ORDER BY id) AS lag_nn,
       coalesce(val, lag(val) IGNORE NULLS OVER (ORDER BY id)) AS filled
FROM ff_orig ORDER BY id;
```

```text
 id |  val   | last_nn | lag_nn | filled
----+--------+---------+--------+--------
  1 |      1 |       1 | [NULL] |      1
  2 | [NULL] |       1 |      1 |      1
  3 | [NULL] |       1 |      1 |      1
  4 |      5 |       5 |      1 |      5
  5 | [NULL] |       5 |      5 |      5
  6 | [NULL] |       5 |      5 |      5
  7 |      8 |       8 |      5 |      8
  8 | [NULL] |       8 |      8 |      8
  9 | [NULL] |       8 |      8 |      8
```

`last_value ... IGNORE NULLS` 預設的 frame 到目前列為止，所以包含目前列自己；`lag ... IGNORE NULLS` 只看目前列**之前**，所以第 1 列是 NULL；要補值就 `coalesce(val, lag(val) IGNORE NULLS ...)`。兩種都得到 1,1,1,5,5,5,8,8,8。（`IGNORE NULLS` 的位置是函數括號之後、`OVER` 之前，詳見第 5 篇。）

### 方法三：遞迴 CTE

```sql
WITH RECURSIVE n AS (SELECT id, val, row_number() OVER (ORDER BY id) AS rn FROM ff_orig),
r AS (SELECT rn, id, val, val AS filled FROM n WHERE rn = 1
      UNION ALL
      SELECT n.rn, n.id, n.val, coalesce(n.val, r.filled)
      FROM r JOIN n ON n.rn = r.rn + 1)
SELECT id, val, filled FROM r ORDER BY id;
```

從第一列開始，每一列取「自己，沒有就拿上一列已經補好的值」。需要連續的序號（用 `row_number` 產生），邏輯最直接，也最像「手動往下拉」。結果同樣是 1,1,1,5,5,5,8,8,8。

### 方法四：相關子查詢

```sql
SELECT id, val,
       (SELECT t2.val FROM ff_orig t2
        WHERE t2.id <= t.id AND t2.val IS NOT NULL
        ORDER BY t2.id DESC LIMIT 1) AS filled
FROM ff_orig t ORDER BY id;
```

「往前找最近的一個非 NULL」。改成 `LEFT JOIN LATERAL` 也得到同樣的結果。

### 回覆建議的 LAG：為什麼補不完

原貼有人建議用 `lead／lag`，「如果這列是 NULL 就抓上一筆」。這個寫法只補得到第一個 NULL：

```sql
SELECT id, val, coalesce(val, lag(val) OVER (ORDER BY id)) AS lag_only FROM ff_orig ORDER BY id;
```

```text
 id |  val   | lag_only
----+--------+----------
  1 |      1 |        1
  2 | [NULL] |        1
  3 | [NULL] |   [NULL]      ← 上一列也是 NULL，補不到
  4 |      5 |        5
  5 | [NULL] |        5
  6 | [NULL] |   [NULL]
  7 |      8 |        8
  8 | [NULL] |        8
  9 | [NULL] |   [NULL]
```

沒有 `IGNORE NULLS` 的 `lag` 只看「相鄰的上一列」，那一列如果也是 NULL，就補不到。這就是為什麼要用 `count()` 分組鍵，或者 `IGNORE NULLS`。

### 開頭就是 NULL、以及分組

- **開頭就是 NULL：**前面沒有值可以補，結果就保持 NULL。我們測試 `NULL, NULL, 10, NULL, 20`，得到 `NULL, NULL, 10, 10, 20`；需要預設值就再包一層 `coalesce`。
- **每個分組各補各的：**感測器資料有多個 sensor，`count()` 與 `first_value` 的視窗都要加 `PARTITION BY sensor`。我們用三個感測器實測，其中 s2 開頭是 NULL，s3 全是 NULL：正確的寫法 s2 開頭保持 NULL、s3 全部保持 NULL；**如果忘了 `PARTITION BY sensor`**（用 `last_value(val) IGNORE NULLS OVER (ORDER BY sensor, ts)`），s2 開頭的 NULL 被補成 s1 的最後一個值 **21.5**，s3 的兩列被補成 s2 的最後值 **19.5**。資料是錯的，而且看起來很合理。
- **Excel 匯入的部門欄：**只有每組第一列有部門名稱，下面是空白。同樣的 `count(dept)` ＋ `first_value(dept)`（或 `last_value(dept) IGNORE NULLS`），得到 業務部×3、工程部×2、人資部×2，兩種寫法結果相同。

## 往上補與線性內插

有時候是反過來：每個 NULL 要取「之後第一個非 NULL」（往上補，backfill）。原貼資料的結果是 `1,5,5,5,8,8,8,NULL,NULL`，最後兩列後面沒有值，所以保持 NULL：

```sql
-- 方法 A：排序反過來做 count() 分組鍵
SELECT id, val, first_value(val) OVER (PARTITION BY grp ORDER BY id DESC) AS up_cnt
FROM (SELECT *, count(val) OVER (ORDER BY id DESC) AS grp FROM ff_orig) x ORDER BY id;

-- 方法 B：PG 19 IGNORE NULLS，frame 往後
SELECT id, val,
       first_value(val) IGNORE NULLS OVER (ORDER BY id ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING) AS up_ign
FROM ff_orig ORDER BY id;
```

兩種寫法（以及 `coalesce(val, lead(val) IGNORE NULLS ...)`、反向的相關子查詢）結果都是 `1,5,5,5,8,8,8,NULL,NULL`。

**線性內插（選用）：**用 `IGNORE NULLS` 取前一個已知點與後一個已知點，再按比例計算：

```sql
SELECT id, val,
  CASE WHEN val IS NOT NULL THEN val::numeric
       ELSE round(pv + (nv - pv) * (id - pid)::numeric / (nid - pid), 3) END AS interp
FROM (SELECT id, val,
        last_value(CASE WHEN val IS NOT NULL THEN id END) IGNORE NULLS OVER (ORDER BY id) AS pid,
        last_value(val) IGNORE NULLS OVER (ORDER BY id) AS pv,
        first_value(CASE WHEN val IS NOT NULL THEN id END) IGNORE NULLS OVER (ORDER BY id ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING) AS nid,
        first_value(val) IGNORE NULLS OVER (ORDER BY id ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING) AS nv
      FROM ff_orig) x ORDER BY id;
```

結果：1、2.333、3.667、5、6.000、7.000、8、NULL、NULL（最後兩列沒有後一個已知點，所以不內插）。

## 用 EXCEPT 證明：這些寫法是等價的

下面全部是「兩個方向的差集都是 0 列」：

- **島（14 萬個 id，範圍 1 到 200000）：**`id - row_number`、`LAG` 旗標、`range_agg`、`NOT EXISTS` 四種寫法完全一致，共 20000 段，每段的列數加起來是 140000。
- **缺口（6 萬個缺號）：**`generate_series` 反向比對、`LEAD` 加哨兵列展開、multirange 相減展開，三種完全一致。
- **含重複的日期（2 萬列）：**`dense_rank`、`range_agg`、先 `DISTINCT` 再 `LAG`，三種完全一致（嚴格逐日連續是 1251 段）；容忍缺 1 天：`LAG` 門檻 2 與 `range_agg` 延伸 2 天一致（626 段）。
- **連續及格天數（5 位學生）：**日期減 `row_number`、最後一個不及格的日子、`range_agg`，三種一致。
- **往下補（原貼，9 列）：**`count()` 分組鍵、`last_value IGNORE NULLS`、`coalesce(val, lag IGNORE NULLS)`、遞迴 CTE、相關子查詢，五種一致。
- **往下補與往上補（5 萬列，100 個感測器，約 30% 有值）：**`count()`、`IGNORE NULLS`、遞迴 CTE、相關子查詢一致；各有 280 列因為前面（往下補）或後面（往上補）沒有值而保持 NULL。

## 計畫長什麼樣（只看形狀，沒有量時間）

![各種寫法的差別與計畫形狀](/images/posts/ptt06-pg19-gaps-islands-fill-down/ptt06-methods.png)

- **`id - row_number`：**`HashAggregate` ← `WindowAgg` ← `Index Only Scan`（主鍵索引依序提供）。
- **`LAG` 旗標加累計：**`HashAggregate` ← 兩層 `WindowAgg`（同一個排序）← `Index Only Scan`。
- **`LEAD` 找缺口：**`WindowAgg` ← `Index Only Scan`，外面是篩選條件的 `Subquery Scan`。
- **`range_agg`：**`ProjectSet` ← `Aggregate` ← `Seq Scan`：一次掃描，聚合出 multirange，再展開成列。
- **`generate_series` 反向比對缺口：**`Hash Anti Join`（一邊是 `Function Scan`，一邊是資料表）。
- **`count()` ＋ `first_value`：**兩層視窗，中間有 `Incremental Sort`（因為第二個視窗多了 `grp` 這個分組鍵）。
- **`IGNORE NULLS`：**單一 `WindowAgg` ← `Index Scan`，最精簡。
- **遞迴 CTE：**`CTE Scan` ＋ `Recursive Union`，遞迴的那一側是 `Merge Join`（`WorkTable Scan` 與 CTE）。
- **相關子查詢：**外層 `Seq Scan` ＋ `SubPlan`，子查詢是 `Limit` ← `Index Scan Backward`（`Index Cond` 是 sensor 與 ts，`Filter: val IS NOT NULL`）。

這裡只比較**形狀**，沒有量任何時間，也不下「哪個比較快」的結論。

## 怎麼選？

![六個常見的坑](/images/posts/ptt06-pg19-gaps-islands-fill-down/ptt06-traps.png)

| 你要的 | 建議寫法 |
|---|---|
| 連續 id／日期的起點與終點 | `id - row_number()` 分組；日期有重複用 `dense_rank` |
| 容忍小缺口 | `LAG` 差距門檻 ＋ 累計加總（記得 `coalesce` 第一列），或 `range_agg` 把區間延伸再合併 |
| 列出缺號 | `generate_series` 反向比對（可指定頭尾）；或 multirange 相減；用 `LEAD` 要補哨兵列 |
| 到最近一天為止連續幾天 | 日期減 `row_number` 後取「結尾是最後一天」那段；先決定「缺資料」算不算斷開 |
| NULL 往下補 | `last_value(...) IGNORE NULLS`（PG 19.0）；其他版本用 `count()` 分組鍵 ＋ `first_value` |
| NULL 往上補 | 排序反過來做 `count()`，或 `first_value(...) IGNORE NULLS` 配 `ROWS BETWEEN CURRENT ROW AND UNBOUNDED FOLLOWING` |
| 有分組的補值 | 每個視窗都要 `PARTITION BY`（`count()` 與 `first_value` 兩個都要） |

小安最後把三件事交了出去：連續及格最多天的學生名單、學員編號的三段與缺的幾個號碼、補好部門的名單。下週資料多了，也不需要改 SQL。

### 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能，也沒有比較速度。EXPLAIN 只用來看計畫形狀。
- 原貼的資料與預期結果已完整重現（連續 id、s1 十天的分數、1/NULL/NULL/5… 的補值）；其他資料（含重複日期、缺資料的學生、多個感測器、14 萬列與 5 萬列的大表）是為了驗證細節自己設計的，請用你自己的資料再驗證一次。
- `IGNORE NULLS` 與 `range_agg` 只在 PostgreSQL 19.0 上測試；其他版本請以官方文件為準。
- 「缺資料的日子算不算斷開」、「缺幾天還算連續」是業務規則，不是 SQL 能替你決定的。

### 延伸閱讀

- 前五篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)、[每個區域業績前兩名，第二名並列怎麼辦？](/posts/ptt04-pg19-top-n-per-group/)、[誰換了部門？用 LAG 看「上一列」](/posts/ptt05-pg19-lag-change-detection/)
- PostgreSQL 官方文件：[視窗函數](https://www.postgresql.org/docs/current/functions-window.html)、[範圍型別與 multirange](https://www.postgresql.org/docs/current/rangetypes.html)、[範圍與 multirange 的函數](https://www.postgresql.org/docs/current/functions-range.html)、[聚合函數（range_agg）](https://www.postgresql.org/docs/current/functions-aggregate.html)
- 雲豹（yunbao）新版延伸：[PostgreSQL 沒有原生 ASOF JOIN？不規則取樣與斷訊保護](/posts/yunbao02-pg19-asof-join-resample/)、[冷鏈倉儲與主機 SLO（state_episodes 斷層與孤島）](/posts/yunbao03-pg19-cold-chain-host-slo/)、[用雲豹改寫冷鏈車隊 ASOF JOIN](/posts/yunbao-pg19-asof-join-cold-chain-rewrite/)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
