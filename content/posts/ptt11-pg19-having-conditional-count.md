---
title: "PTT 真實問題 × PG 19（十一）：至少兩科高於 85，而且沒有一科低於 75——WHERE 先過濾為什麼會多列出人？"
date: 2026-12-14T13:07:54+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "SQL", "PTT", "HAVING", "FILTER", "GROUP BY", "NULL", "關聯除法"]
description: "面試題：每位學生多科成績，選出至少 2 科高於 85 分且沒有任何一科低於 75 分的學生。WHERE 與 HAVING 的分工、count(*) FILTER 與 sum(CASE)、先用 WHERE 過濾的陷阱、NULL 對「全部」「都沒有」的影響、關聯除法，以及 HAVING 的別名與無 GROUP BY 用法。全部在 PostgreSQL 19.0 實測。"
cover:
  image: "/images/posts/ptt11-pg19-having-conditional-count/ptt11-hero.png"
  alt: "成績單上的兩條規則：至少兩科高於 85，而且沒有一科低於 75"
---

> **PTT 真實問題 × PG 19** 系列第 11 篇。這個系列從 PTT Database 板挑真實的發問，在 PostgreSQL 19.0 上照原樣重現、驗證，再整理成能直接用的寫法。
> 這一篇的原文：[資料選取問題](https://www.ptt.cc/bbs/Database/M.1457697671.A.BB5.html)。
> 前幾篇：[（一）同交易 DELETE 後 INSERT 唯一鍵衝突](/posts/ptt01-pg19-delete-insert-unique-violation/)、[（二）LEFT JOIN 的條件放 ON 還是 WHERE](/posts/ptt02-pg19-left-join-on-vs-where/)、[（三）GROUP BY 的不確定性](/posts/ptt03-pg19-group-by-nondeterminism/)、[（四）每組取前 N 筆](/posts/ptt04-pg19-top-n-per-group/)、[（五）用 LAG 找出變化](/posts/ptt05-pg19-lag-change-detection/)、[（六）連續區段與 NULL 往下填](/posts/ptt06-pg19-gaps-islands-fill-down/)、[（七）行列轉置](/posts/ptt07-pg19-pivot-filter-crosstab/)、[（八）區間重疊與 EXCLUDE](/posts/ptt08-pg19-range-overlap-exclude/)、[（九）假日期與年資](/posts/ptt09-pg19-fake-dates-seniority/)、[（十）狀態優先順序](/posts/ptt10-pg19-status-priority/)。

## 面試題：兩條規則，一張成績單

小杰去面試，考官給了一張成績單：三位學生，每人三科。

| name | subject | score |
|---|---|---|
| aaa | math | 90 |
| aaa | chem | 75 |
| aaa | eng | 70 |
| bbb | chem | 85 |
| bbb | math | 95 |
| bbb | eng | 90 |
| ccc | eng | 65 |
| ccc | chem | 80 |
| ccc | math | 75 |

題目是：**選出至少 2 科分數高於 85，而且沒有任何一科低於 75 的人。**

小杰回家後把題目貼到 PTT 求救。有人給了一個正確的答案；也有人建議「先用 `WHERE score >= 75` 排除不合格的資料，再分組計算，觀念比較清楚」。這個建議聽起來很合理，而且在原本的資料上，答案也剛好一樣。可是只要資料裡多一個「有兩科高分、卻有一科很低」的學生，它就會把這個人也列出來。

這一篇把這道題從頭到尾在 PostgreSQL 19.0 上跑一遍，並整理 `HAVING` 與條件計數的常見用法和陷阱。

## 先看結論（白話版）

1. **答案是 bbb**：bbb 有兩科高於 85（95、90），最低分 85，沒有低於 75。aaa 有一科 70，ccc 有一科 65，都不合格。
2. **`WHERE` 篩的是「列」，`HAVING` 篩的是「組」**。「這個人有沒有低分」是整組的性質，必須在分組之後判斷，不能先把低分的列刪掉。
3. **先用 `WHERE score >= 75` 過濾，會把「沒有任何一科低於 75」這個條件變成永遠成立**：在 10 萬名學生的資料上，正確答案是 1,962 人，陷阱寫法卻列出 30,928 人。
4. **條件計數有三種寫法**：`count(*) FILTER (WHERE ...)`、`sum(CASE WHEN ... THEN 1 ELSE 0 END)`、`count(CASE WHEN ... END)`，結果相同；但 `sum(CASE ...)` 少寫 `ELSE` 時，沒有符合的組會得到 NULL 而不是 0。
5. **「全部」「都沒有」「至少 N 個」都能用計數表達**：`count(*) = count(*) FILTER (...)`、`count(*) FILTER (...) = 0`、`>= N`。
6. **NULL 會讓「全部」有好幾種解讀**：嚴格、寬鬆、把 NULL 當不合格，答案分別是 8,015、11,013、8,015。先決定 NULL 算什麼，再選寫法。
7. **`HAVING` 裡不能用 SELECT 的別名**；沒有 `GROUP BY` 時，整張表就是一組，`HAVING` 可以決定要不要回傳這一組。
8. **關聯除法（買齊了指定產品的客戶）**用 `HAVING count(DISTINCT ...) = ...` 或 `NOT EXISTS ... NOT EXISTS` 都能寫，五種寫法在 48,625 位客戶上結果一致。

![成績單上的兩條規則](/images/posts/ptt11-pg19-having-conditional-count/ptt11-hero.png)

---

## 一、原貼：照原樣重現

```sql
CREATE TABLE score_orig (name text, subject text, score int);
INSERT INTO score_orig VALUES
 ('aaa', 'math', 90),
 ('aaa', 'chem', 75),
 ('aaa', 'eng',  70),
 ('bbb', 'chem', 85),
 ('bbb', 'math', 95),
 ('bbb', 'eng',  90),
 ('ccc', 'eng',  65),
 ('ccc', 'chem', 80),
 ('ccc', 'math', 75);
SELECT * FROM score_orig ORDER BY name, subject;
```

先看清楚題目的兩個邊界：

- 「**高於** 85」是 `> 85`，85 分本身不算。bbb 的化學是 85，所以 bbb 高於 85 的只有數學 95 和英文 90，剛好兩科。
- 「**低於** 75」是 `< 75`，75 分本身不算低。aaa 的化學 75、ccc 的數學 75 都不算低分；真正的低分是 aaa 的英文 70 與 ccc 的英文 65。

討論中的第一個回覆，是先分組，再用 `HAVING` 同時檢查兩件事：

```sql
SELECT name
FROM score_orig
GROUP BY name
HAVING min(score) >= 75
   AND sum(CASE WHEN score > 85 THEN 1 ELSE 0 END) > 1
ORDER BY name;
```

```text
 name
------
 bbb
```

`min(score) >= 75` 就是「沒有任何一科低於 75」：最低分都不低於 75，其他科自然也不會。`sum(CASE WHEN score > 85 THEN 1 ELSE 0 END)` 數的是高於 85 的科目數，`> 1` 就是「至少 2 科」。

同樣的意思，用 `FILTER` 寫：

```sql
SELECT name
FROM score_orig
GROUP BY name
HAVING min(score) >= 75
   AND count(*) FILTER (WHERE score > 85) >= 2
ORDER BY name;
```

```text
 name
------
 bbb
```

## 二、另一個建議：先用 WHERE 過濾

討論中另一則回覆建議：先 `WHERE score >= 75` 排除不合格的資料，再分組計算。照著寫：

```sql
SELECT name
FROM score_orig
WHERE score >= 75
GROUP BY name
HAVING sum(CASE WHEN score > 85 THEN 1 ELSE 0 END) > 1
ORDER BY name;
```

```text
 name
------
 bbb
```

結果一樣是 bbb。為什麼？因為被 `WHERE` 刪掉的只有低於 75 的列，而這些列本來也不會高於 85，所以「至少 2 科高於 85」不受影響；至於「沒有任何一科低於 75」，在原資料上剛好沒有人是「兩科高分、卻有一科低分」，所以看不出差別。

### 讓陷阱現形

補一位學生 ddd：數學 95、英文 92、化學 60。他有兩科高於 85，但有一科低於 75，照題目**不合格**。

```sql
BEGIN;
INSERT INTO score_orig VALUES ('ddd', 'math', 95), ('ddd', 'eng', 92), ('ddd', 'chem', 60);

-- 正確寫法：不先過濾
SELECT name
FROM score_orig
GROUP BY name
HAVING min(score) >= 75
   AND sum(CASE WHEN score > 85 THEN 1 ELSE 0 END) > 1
ORDER BY name;

-- 陷阱寫法：WHERE 先刪掉 60 分那一列
SELECT name
FROM score_orig
WHERE score >= 75
GROUP BY name
HAVING sum(CASE WHEN score > 85 THEN 1 ELSE 0 END) > 1
ORDER BY name;
ROLLBACK;
```

```text
 name
------
 bbb

 name
------
 bbb
 ddd
```

正確寫法只有 bbb；陷阱寫法多了 ddd。原因很直接：`WHERE` 先把 60 分那一列刪掉了，剩下的兩列都是 90 分以上，ddd 的「沒有一科低於 75」就永遠成立。對照一下每個人的最低分：

```sql
BEGIN;
INSERT INTO score_orig VALUES ('ddd', 'math', 95), ('ddd', 'eng', 92), ('ddd', 'chem', 60);
SELECT name, min(score) AS min_all, count(*) AS rows_all
FROM score_orig GROUP BY name ORDER BY name;
SELECT name, min(score) AS min_after_where, count(*) AS rows_after_where
FROM score_orig WHERE score >= 75 GROUP BY name ORDER BY name;
ROLLBACK;
```

```text
 name | min_all | rows_all
------+---------+----------
 aaa  |      70 |        3
 bbb  |      85 |        3
 ccc  |      65 |        3
 ddd  |      60 |        3

 name | min_after_where | rows_after_where
------+-----------------+------------------
 aaa  |              75 |                2
 bbb  |              85 |                3
 ccc  |              75 |                2
 ddd  |              92 |                2
```

過濾之後，ddd 的最低分從 60 變成 92。**`WHERE` 改變了每一組裡有哪些列，所以凡是要看「整組」的條件，都不能靠 `WHERE` 先刪列。**

「沒有任何一科低於 75」也可以用計數寫，和 `min` 等價：

```sql
SELECT name
FROM score_orig
GROUP BY name
HAVING count(*) FILTER (WHERE score < 75) = 0
   AND count(*) FILTER (WHERE score > 85) >= 2
ORDER BY name;
```

```text
 name
------
 bbb
```

## 三、條件計數的三種寫法

「符合條件的有幾個」是這一類題目的核心。常見寫法有三種，再加上把布林轉成整數的一種：

```sql
SELECT student,
       count(*) FILTER (WHERE score > 85)                          AS f_count,
       sum(CASE WHEN score > 85 THEN 1 ELSE 0 END)                 AS sum_case,
       count(CASE WHEN score > 85 THEN 1 END)                      AS count_case,
       sum((score > 85)::int)                                      AS sum_bool
FROM score GROUP BY student ORDER BY student LIMIT 6;
```

```text
 student | f_count | sum_case | count_case | sum_bool
---------+---------+----------+------------+----------
       1 |       2 |        2 |          2 |        2
       2 |       2 |        2 |          2 |        2
       3 |       0 |        0 |          0 |        0
       4 |       1 |        1 |          1 |        1
       5 |       1 |        1 |          1 |        1
       6 |       0 |        0 |          0 |        0
```

（這裡的 `score` 是後面用的大表，10 萬名學生。小例子看不出差別，大表才看得出。）四種寫法在 10 萬組上逐組比較：

```sql
SELECT count(*) AS groups_checked,
       count(*) FILTER (WHERE f_count <> sum_case OR f_count <> count_case OR f_count <> sum_bool) AS groups_differ,
       min(sum_case) AS min_sum_case, max(sum_case) AS max_sum_case
FROM (
  SELECT student,
         count(*) FILTER (WHERE score > 85)          AS f_count,
         sum(CASE WHEN score > 85 THEN 1 ELSE 0 END) AS sum_case,
         count(CASE WHEN score > 85 THEN 1 END)      AS count_case,
         sum((score > 85)::int)                      AS sum_bool
  FROM score GROUP BY student) q;
```

```text
 groups_checked | groups_differ | min_sum_case | max_sum_case
----------------+---------------+--------------+--------------
         100000 |             0 |            0 |            7
```

10 萬組，不同的有 0 組。`FILTER` 是標準 SQL 的寫法，讀起來最接近「數符合條件的」，而且不只 `count`，`sum`、`avg` 也能加 `FILTER`：

```sql
SELECT count(*) FILTER (WHERE score > 85) AS n_high,
       sum(score) FILTER (WHERE score > 85) AS total_high,
       round(avg(score) FILTER (WHERE score > 85), 2) AS avg_high
FROM score;
```

```text
 n_high | total_high | avg_high
--------+------------+----------
 111533 |   10373016 |    93.00
```

三種寫法的原理不同：

- `count(*) FILTER (WHERE 條件)`：只數條件成立的列。
- `sum(CASE WHEN 條件 THEN 1 ELSE 0 END)`：成立給 1、不成立給 0，再加總。
- `count(CASE WHEN 條件 THEN 1 END)`：成立給 1、不成立給 NULL，而 `count(運算式)` 不數 NULL。

### 陷阱：sum(CASE) 少了 ELSE

第三種寫法靠的是「不數 NULL」，第二種如果也忘了寫 `ELSE 0`，就會出事：沒有任何一列符合時，`sum` 加總的全是 NULL，結果是 **NULL**，不是 0。

```sql
SELECT student,
       count(*) FILTER (WHERE score > 99)                  AS f_count,
       sum(CASE WHEN score > 99 THEN 1 END)                AS sum_no_else,
       count(CASE WHEN score > 99 THEN 1 END)              AS count_case,
       coalesce(sum(CASE WHEN score > 99 THEN 1 END), 0)   AS sum_coalesced
FROM score GROUP BY student
HAVING count(*) FILTER (WHERE score > 99) = 0
ORDER BY student LIMIT 3;
```

```text
 student | f_count | sum_no_else | count_case | sum_coalesced
---------+---------+-------------+------------+---------------
       1 |       0 |             |          0 |             0
       2 |       0 |             |          0 |             0
       3 |       0 |             |          0 |             0
```

如果後面拿這個 NULL 去比較（例如 `= 0`），NULL 的比較結果是「未知」，這一組就會被漏掉。`count` 系列沒有這個問題。另外，直接寫 `sum(score > 85)` 也不行：

```sql
-- 預期會出錯：boolean 沒有 sum
SELECT sum(score > 85) FROM score;
```

```text
ERROR:  42883: function sum(boolean) does not exist
```

要這樣寫得先轉成整數：`sum((score > 85)::int)`。

## 四、WHERE 與 HAVING：什麼時候可以先過濾

「把條件放在 WHERE」不一定錯，要看條件問的是什麼。

**問「符合條件的列有幾個」**：例如「至少兩科高於 85」。先把不高於 85 的列刪掉，剩下的列數就是高於 85 的科目數，兩種寫法結果相同：

```sql
SELECT count(*) AS students_where FROM (SELECT student FROM score WHERE score > 85 GROUP BY student HAVING count(*) >= 2) q;
SELECT count(*) AS students_having FROM (SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
SELECT count(*) AS differ FROM (
  (SELECT student FROM score WHERE score > 85 GROUP BY student HAVING count(*) >= 2
   EXCEPT SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2)
  UNION ALL
  (SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2
   EXCEPT SELECT student FROM score WHERE score > 85 GROUP BY student HAVING count(*) >= 2)) q;
```

```text
 students_where
----------------
          30928

 students_having
-----------------
           30928

 differ
--------
      0
```

都是 30,928 人，差集 0。**但只要同時還需要這一組的其他資訊，WHERE 版本就錯了**，因為每一組的列已經被刪掉一部分：

```sql
SELECT student, count(*) AS subjects_all, round(avg(score), 1) AS avg_all
FROM score WHERE student IN (1, 2, 3) GROUP BY student ORDER BY student;
SELECT student, count(*) AS subjects_left, round(avg(score), 1) AS avg_left
FROM score WHERE student IN (1, 2, 3) AND score > 85 GROUP BY student ORDER BY student;
```

```text
 student | subjects_all | avg_all
---------+--------------+---------
       1 |            2 |    93.0
       2 |            6 |    61.7
       3 |            2 |    59.0

 student | subjects_left | avg_left
---------+---------------+----------
       1 |             2 |     93.0
       2 |             2 |     90.0
```

學生 2 原本有 6 科、平均 61.7，過濾後只剩 2 科、平均 90.0；學生 3 沒有任何一科高於 85，整個人消失了。

**問「有沒有不符合的列」**：例如「沒有任何一科低於 75」。這種條件靠的正是那些「不符合」的列，先刪掉它們，條件就永遠成立：

```sql
SELECT count(*) AS students_ok_correct FROM (SELECT student FROM score GROUP BY student HAVING min(score) >= 75) q;
SELECT count(*) AS students_ok_where FROM (SELECT student FROM score WHERE score >= 75 GROUP BY student) q;
```

```text
 students_ok_correct
---------------------
                9347

 students_ok_where
-------------------
             83524
```

正確是 9,347 人，先過濾後變成 83,524 人：只要還剩下一列，就會被算成「合格」。

原題的兩個條件一起看：

```sql
SELECT count(*) AS both_correct FROM (SELECT student FROM score GROUP BY student HAVING min(score) >= 75 AND count(*) FILTER (WHERE score > 85) >= 2) q;
SELECT count(*) AS both_where_trap FROM (SELECT student FROM score WHERE score >= 75 GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
SELECT count(*) AS extra_students FROM (
  SELECT student FROM score WHERE score >= 75 GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2
  EXCEPT
  SELECT student FROM score GROUP BY student HAVING min(score) >= 75 AND count(*) FILTER (WHERE score > 85) >= 2) q;
SELECT count(*) AS missing_students FROM (
  SELECT student FROM score GROUP BY student HAVING min(score) >= 75 AND count(*) FILTER (WHERE score > 85) >= 2
  EXCEPT
  SELECT student FROM score WHERE score >= 75 GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
```

```text
 both_correct
--------------
         1962

 both_where_trap
-----------------
           30928

 extra_students
----------------
          28966

 missing_students
------------------
                0
```

正確答案 1,962 人，陷阱寫法 30,928 人：多出 28,966 人，漏掉 0 人。陷阱寫法其實只檢查了「至少兩科高於 85」，另一個條件被悄悄拿掉了。

**WHERE 與 HAVING 可以同時用**，分工是：WHERE 先篩列（例如只看某些科目），HAVING 再篩組：

```sql
SELECT count(*) AS students FROM (
  SELECT student FROM score WHERE subject IN ('S1', 'S2', 'S3')
  GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
```

```text
 students
----------
    12232
```

反過來，HAVING 裡不能直接拿沒有分組的欄位來比：

```sql
-- 預期會出錯：HAVING 裡的 subject 沒有分組，也沒有被聚合
SELECT student FROM score GROUP BY student HAVING subject = 'S1';
```

```text
ERROR:  42803: column "score.subject" must appear in the GROUP BY clause or be used in an aggregate function
```

![WHERE 篩列，HAVING 篩組](/images/posts/ptt11-pg19-having-conditional-count/ptt11-where.png)

## 五、「全部」「都沒有」「至少 N 個」

這三種問法都可以用計數表達：

| 問法 | 寫法 |
|---|---|
| 全部都符合 | `count(*) = count(*) FILTER (WHERE 條件)`，或 `bool_and(條件)` |
| 都沒有符合 | `count(*) FILTER (WHERE 條件) = 0`，或 `NOT bool_or(條件)` |
| 至少 N 個符合 | `count(*) FILTER (WHERE 條件) >= N` |

在沒有 NULL 的資料上，這些寫法一致：

```sql
SELECT count(*) AS a FROM (SELECT student FROM score GROUP BY student HAVING count(*) = count(*) FILTER (WHERE score >= 75)) q;
SELECT count(*) AS b FROM (SELECT student FROM score GROUP BY student HAVING bool_and(score >= 75)) q;
SELECT count(*) AS c FROM (SELECT student FROM score GROUP BY student HAVING min(score) >= 75) q;
SELECT count(*) AS d FROM (SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score < 75) = 0) q;
SELECT count(*) AS diff FROM (
  (SELECT student FROM score GROUP BY student HAVING bool_and(score >= 75)
   EXCEPT SELECT student FROM score GROUP BY student HAVING min(score) >= 75)
  UNION ALL
  (SELECT student FROM score GROUP BY student HAVING min(score) >= 75
   EXCEPT SELECT student FROM score GROUP BY student HAVING bool_and(score >= 75))) q;

SELECT count(*) AS at_least_one_gt_95 FROM (SELECT student FROM score GROUP BY student HAVING bool_or(score > 95)) q;
SELECT count(*) AS none_gt_95 FROM (SELECT student FROM score GROUP BY student HAVING NOT bool_or(score > 95)) q;
SELECT count(*) AS none_gt_95_count FROM (SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 95) = 0) q;
```

```text
 a
------
 9347

 b
------
 9347

 c
------
 9347

 d
------
 9347

 diff
------
    0

 at_least_one_gt_95
--------------------
              31024

 none_gt_95
------------
      68976

 none_gt_95_count
------------------
            68976
```

「所有科目都 >= 75」的四種寫法都是 9,347 人，`bool_and` 與 `min` 的差集是 0。至少一科高於 95 的有 31,024 人；一科都沒有高於 95 的有 68,976 人，兩種寫法相同，兩者相加是 100,000。

`bool_and` 是標準 SQL `every` 的別名，兩者相同：

```sql
SELECT bool_and(v) AS bool_and, every(v) AS every_, bool_or(v) AS bool_or
FROM (VALUES (true), (NULL)) t(v);
```

```text
 bool_and | every_ | bool_or
----------+--------+---------
 t        | t      | t
```

## 六、NULL：count(col) 與 count(*)，以及條件裡的 NULL

真實的成績單常有缺考、未登錄，分數是 NULL。做一份帶 NULL 的複本：每 13 列有一列分數改成 NULL。

```sql
CREATE TABLE sc_null AS
SELECT id, student, subject,
       CASE WHEN id % 13 = 0 THEN NULL ELSE score END AS score
FROM score;
ANALYZE sc_null;
SELECT count(*) AS rows_, count(*) FILTER (WHERE score IS NULL) AS null_scores,
       count(DISTINCT student) AS students
FROM sc_null;
SELECT count(*) AS students_all_null FROM (SELECT student FROM sc_null GROUP BY student HAVING count(score) = 0) q;
```

```text
 rows_  | null_scores | students
--------+-------------+----------
 450814 |       34678 |   100000

 students_all_null
-------------------
              1005
```

34,678 個分數是 NULL，其中 1,005 名學生所有科目都是 NULL。

**`count(*)` 數列，`count(col)` 數非 NULL 的值**：

```sql
SELECT student, count(*) AS cnt_star, count(score) AS cnt_score, count(DISTINCT score) AS cnt_distinct
FROM sc_null WHERE student IN (SELECT student FROM sc_null WHERE score IS NULL LIMIT 3) OR student = 1
GROUP BY student ORDER BY student;
```

```text
 student | cnt_star | cnt_score | cnt_distinct
---------+----------+-----------+--------------
       1 |        2 |         2 |            2
       4 |        5 |         4 |            4
       9 |        3 |         2 |            2
      12 |        5 |         4 |            4
```

**條件裡的 NULL**：`NULL < 75` 的結果是「未知」，不是真也不是假，所以 NULL 既不會被算成「低於 75」，也不會被算成「不低於 75」。看幾位學生：

```sql
SELECT student,
       count(*) AS cnt_star,
       count(score) AS cnt_score,
       count(*) FILTER (WHERE score < 75) AS below_75,
       bool_and(score >= 75) AS bool_and_ge75,
       min(score) AS min_score
FROM sc_null
WHERE student IN (SELECT student FROM sc_null GROUP BY student HAVING count(score) = 0 ORDER BY student LIMIT 2)
   OR student IN (SELECT student FROM sc_null GROUP BY student HAVING count(*) FILTER (WHERE score IS NULL) > 0 AND count(score) > 0 AND min(score) >= 75 ORDER BY student LIMIT 2)
GROUP BY student ORDER BY student;
```

```text
 student | cnt_star | cnt_score | below_75 | bool_and_ge75 | min_score
---------+----------+-----------+----------+---------------+-----------
      15 |        1 |         0 |        0 |               |          
      26 |        3 |         2 |        0 | t             |        75
      46 |        1 |         0 |        0 |               |          
      95 |        3 |         2 |        0 | t             |        89
```

學生 15 只有一科，而且是 NULL：沒有任何一科「確定低於 75」，但 `bool_and` 與 `min` 都是 NULL。學生 26 有一科 NULL、其他科最低 75，`bool_and` 是 t——**`bool_and` 會忽略 NULL**，只要沒有確定的 false，而且至少有一個 true，結果就是 true。

於是「所有科目都 >= 75」在有 NULL 時，不同寫法給出不同的人數：

```sql
SELECT count(*) AS by_count_star_eq FROM (SELECT student FROM sc_null GROUP BY student HAVING count(*) = count(*) FILTER (WHERE score >= 75)) q;
SELECT count(*) AS by_count_score_eq FROM (SELECT student FROM sc_null GROUP BY student HAVING count(score) = count(*) FILTER (WHERE score >= 75)) q;
SELECT count(*) AS by_bool_and FROM (SELECT student FROM sc_null GROUP BY student HAVING bool_and(score >= 75)) q;
SELECT count(*) AS by_min FROM (SELECT student FROM sc_null GROUP BY student HAVING min(score) >= 75) q;
SELECT count(*) AS by_no_below FROM (SELECT student FROM sc_null GROUP BY student HAVING count(*) FILTER (WHERE score < 75) = 0) q;
SELECT count(*) AS by_no_below_and_has_score FROM (SELECT student FROM sc_null GROUP BY student HAVING count(*) FILTER (WHERE score < 75) = 0 AND count(score) > 0) q;
```

```text
 by_count_star_eq
------------------
             8015

 by_count_score_eq
-------------------
             11013

 by_bool_and
-------------
       10008

 by_min
--------
  10008

 by_no_below
-------------
       11013

 by_no_below_and_has_score
---------------------------
                     10008
```

三種人數，對應三種對 NULL 的看法：

- **8,015：嚴格**。`count(*) = count(*) FILTER (WHERE score >= 75)` 要求每一列（包括 NULL 的列）都確定 >= 75，NULL 的列不算，所以有 NULL 的學生不合格。
- **10,008：忽略 NULL，但至少要有一個分數**。`bool_and`、`min(score) >= 75` 都忽略 NULL；全部都是 NULL 的學生，`bool_and` 是 NULL，在 `HAVING` 裡不算成立，所以被排除。`count(*) FILTER (WHERE score < 75) = 0 AND count(score) > 0` 也是這個意思。
- **11,013：寬鬆**。`count(score) = count(*) FILTER (WHERE score >= 75)` 與 `count(*) FILTER (WHERE score < 75) = 0` 只問「有沒有確定低於 75」，全部都是 NULL 的 1,005 人也會通過：11,013 − 10,008 = 1,005。

如果業務規定「NULL 當作不合格」，就明寫出來：

```sql
SELECT count(*) AS strict_all FROM (SELECT student FROM sc_null GROUP BY student HAVING count(*) = count(*) FILTER (WHERE score >= 75)) q;
SELECT count(*) AS lenient_none_below FROM (SELECT student FROM sc_null GROUP BY student HAVING count(*) FILTER (WHERE score < 75) = 0) q;
SELECT count(*) AS null_as_fail FROM (SELECT student FROM sc_null GROUP BY student HAVING count(*) = count(*) FILTER (WHERE coalesce(score, 0) >= 75)) q;
```

```text
 strict_all
------------
       8015

 lenient_none_below
--------------------
              11013

 null_as_fail
--------------
         8015
```

`coalesce(score, 0)` 把 NULL 當成 0 分，結果與嚴格版相同，都是 8,015。**NULL 代表什麼，是業務要決定的事**；SQL 只會照你寫的規則算。

`bool_and`、`bool_or` 遇到 NULL 的規則：

```sql
SELECT bool_and(v) AS bool_and_all_null, bool_or(v) AS bool_or_all_null
FROM (VALUES (NULL::boolean), (NULL)) t(v);
SELECT bool_and(v) AS bool_and_false_null FROM (VALUES (false), (NULL)) t(v);
```

```text
 bool_and_all_null | bool_or_all_null
-------------------+------------------
                   |

 bool_and_false_null
---------------------
 f
```

全部是 NULL 時，兩者都是 NULL；有一個 false，`bool_and` 就是 false，不管有沒有 NULL。

![NULL 讓「全部」有好幾種解讀](/images/posts/ptt11-pg19-having-conditional-count/ptt11-null.png)

## 七、關聯除法：買齊了指定產品的客戶

「找出買齊了 P1、P2、P3 的客戶」是經典的關聯除法。它和原題是同一類問題：**對每一組，檢查一組條件是否全部成立**。準備資料：48,625 位客戶、135,420 筆購買紀錄、6 種產品。

```sql
CREATE TABLE purchase (customer int, product text, qty int);
INSERT INTO purchase
SELECT c, 'P' || p, 1 + abs(hashint4(c * 3 + p)) % 5
FROM generate_series(1, 50000) AS g(c)
CROSS JOIN LATERAL generate_series(1, 6) AS h(p)
WHERE abs(hashint4(c * 17 + p * 101)) % 100 < 45;
CREATE INDEX purchase_customer_idx ON purchase (customer, product);
ANALYZE purchase;

CREATE TABLE wanted (product text PRIMARY KEY);
INSERT INTO wanted VALUES ('P1'), ('P2'), ('P3');
```

五種寫法：

```sql
-- 1 HAVING count(DISTINCT ...) = 指定產品數
CREATE TEMP TABLE d1 AS
SELECT p.customer
FROM purchase p JOIN wanted w USING (product)
GROUP BY p.customer
HAVING count(DISTINCT p.product) = (SELECT count(*) FROM wanted);

-- 2 NOT EXISTS ... NOT EXISTS：不存在一個指定產品，是這個客戶沒買的
CREATE TEMP TABLE d2 AS
SELECT c.customer
FROM (SELECT DISTINCT customer FROM purchase) c
WHERE NOT EXISTS (
  SELECT 1 FROM wanted w
  WHERE NOT EXISTS (SELECT 1 FROM purchase p WHERE p.customer = c.customer AND p.product = w.product));

-- 3 EXCEPT：指定產品扣掉客戶買過的，剩下空的就是買齊
CREATE TEMP TABLE d3 AS
SELECT c.customer
FROM (SELECT DISTINCT customer FROM purchase) c
WHERE NOT EXISTS (
  SELECT w.product FROM wanted w
  EXCEPT
  SELECT p.product FROM purchase p WHERE p.customer = c.customer);

-- 4 每個指定產品各一個條件
CREATE TEMP TABLE d4 AS
SELECT customer
FROM purchase
GROUP BY customer
HAVING count(*) FILTER (WHERE product = 'P1') > 0
   AND count(*) FILTER (WHERE product = 'P2') > 0
   AND count(*) FILTER (WHERE product = 'P3') > 0;

-- 5 陣列包含
CREATE TEMP TABLE d5 AS
SELECT customer
FROM purchase
GROUP BY customer
HAVING array_agg(DISTINCT product) @> ARRAY(SELECT product FROM wanted);

SELECT 'd1' AS method, count(*) AS customers FROM d1
UNION ALL SELECT 'd2', count(*) FROM d2
UNION ALL SELECT 'd3', count(*) FROM d3
UNION ALL SELECT 'd4', count(*) FROM d4
UNION ALL SELECT 'd5', count(*) FROM d5
ORDER BY 1;

SELECT 'd2' AS method, (SELECT count(*) FROM (SELECT * FROM d1 EXCEPT SELECT * FROM d2) q) AS d1_minus_d, (SELECT count(*) FROM (SELECT * FROM d2 EXCEPT SELECT * FROM d1) q) AS d_minus_d1
UNION ALL SELECT 'd3', (SELECT count(*) FROM (SELECT * FROM d1 EXCEPT SELECT * FROM d3) q), (SELECT count(*) FROM (SELECT * FROM d3 EXCEPT SELECT * FROM d1) q)
UNION ALL SELECT 'd4', (SELECT count(*) FROM (SELECT * FROM d1 EXCEPT SELECT * FROM d4) q), (SELECT count(*) FROM (SELECT * FROM d4 EXCEPT SELECT * FROM d1) q)
UNION ALL SELECT 'd5', (SELECT count(*) FROM (SELECT * FROM d1 EXCEPT SELECT * FROM d5) q), (SELECT count(*) FROM (SELECT * FROM d5 EXCEPT SELECT * FROM d1) q);
```

```text
 method | customers
--------+-----------
 d1     |      4618
 d2     |      4618
 d3     |      4618
 d4     |      4618
 d5     |      4618

 method | d1_minus_d | d_minus_d1
--------+------------+------------
 d2     |          0 |          0
 d3     |          0 |          0
 d4     |          0 |          0
 d5     |          0 |          0
```

五種寫法都是 4,618 位客戶，互相的差集都是 0。

![關聯除法的五種寫法與大表八種寫法](/images/posts/ptt11-pg19-having-conditional-count/ptt11-division.png)

第一種有一個容易漏的地方：**要先把購買紀錄限定在指定產品內**，否則 `count(DISTINCT product)` 數的是「買過幾種產品」，買了任意三種的客戶也會被算進去：

```sql
SELECT count(*) AS wrong_no_restriction FROM (
  SELECT customer FROM purchase
  GROUP BY customer
  HAVING count(DISTINCT product) >= (SELECT count(*) FROM wanted)) q;
SELECT count(*) AS right_restricted FROM (
  SELECT p.customer FROM purchase p JOIN wanted w USING (product)
  GROUP BY p.customer
  HAVING count(DISTINCT p.product) >= (SELECT count(*) FROM wanted)) q;
```

```text
 wrong_no_restriction
----------------------
                28083

 right_restricted
------------------
             4618
```

沒限定是 28,083 位，限定後是 4,618 位。用 `=` 而不是 `>=` 也一樣，只要先限定範圍，兩者相同；用 `>=` 只是多一層保險。

## 八、HAVING 的別名，以及沒有 GROUP BY 的 HAVING

**別名**：SELECT 裡取的別名，在 HAVING 裡不能用：

```sql
-- 預期會出錯：HAVING 裡不能用 SELECT 的別名
SELECT student, count(*) FILTER (WHERE score > 85) AS high
FROM score GROUP BY student HAVING high >= 2;
```

```text
ERROR:  42703: column "high" does not exist
```

原因是執行順序：`HAVING` 在 `SELECT` 之前執行，那時別名還不存在。`ORDER BY` 在 `SELECT` 之後，所以可以用別名：

```sql
SELECT student, count(*) FILTER (WHERE score > 85) AS high
FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2
ORDER BY high DESC, student LIMIT 3;
```

```text
 student | high
---------+------
    3226 |    7
   39922 |    7
   44693 |    7
```

想用別名，就先在子查詢裡算好，外層再用 `WHERE` 篩：

```sql
SELECT student, high FROM (
  SELECT student, count(*) FILTER (WHERE score > 85) AS high FROM score GROUP BY student) q
WHERE high >= 2 ORDER BY student LIMIT 3;
SELECT count(*) AS via_subquery FROM (
  SELECT student, count(*) FILTER (WHERE score > 85) AS high FROM score GROUP BY student) q
WHERE high >= 2;
```

```text
 student | high
---------+------
       1 |    2
       2 |    2
      12 |    3

 via_subquery
--------------
        30928
```

**沒有 GROUP BY 的 HAVING**：整張表被當成一組。條件成立就回傳這一組，不成立就回傳 0 列：

```sql
SELECT count(*) AS rows_, round(avg(score), 2) AS avg_score FROM score HAVING avg(score) > 60;
SELECT count(*) AS rows_, round(avg(score), 2) AS avg_score FROM score HAVING avg(score) > 90;
SELECT count(*) AS n FROM score HAVING bool_and(score >= 40);
SELECT 'ok' AS result HAVING 1 = 1;
SELECT 'never' AS result HAVING 1 = 0;
SELECT count(*) AS n FROM score WHERE score > 85 HAVING count(*) > 100000;
```

```text
 rows_  | avg_score
--------+-----------
 450814 |     70.08

 rows_ | avg_score
-------+-----------
(0 rows)

   n
--------
 450814

 result
--------
 ok

 result
--------
(0 rows)

   n
--------
 111533
```

全部成績的平均是 70.08，大於 60，所以回傳一列；要求大於 90 就不回傳。沒有 `FROM` 也可以用 `HAVING`。這種寫法適合「整批資料符合某個條件才輸出」的檢查。

其他幾個常見錯誤：

```sql
-- 預期會出錯：沒有 GROUP BY 時，HAVING 裡放沒聚合的欄位；WHERE 裡放聚合；聚合裡再放聚合；HAVING 裡放視窗函數
SELECT count(*) FROM score HAVING score > 90;
SELECT student FROM score WHERE count(*) > 2 GROUP BY student;
SELECT student FROM score GROUP BY student HAVING sum(count(*)) > 2;
SELECT student FROM score GROUP BY student HAVING row_number() OVER () = 1;
```

```text
ERROR:  42803: column "score.score" must appear in the GROUP BY clause or be used in an aggregate function
ERROR:  42803: aggregate functions are not allowed in WHERE
ERROR:  42803: aggregate function calls cannot be nested
ERROR:  42P20: window functions are not allowed in HAVING
```

## 九、大表：八種寫法互相比對

大表 `score`：10 萬名學生、450,814 列成績，每人 1～8 科，分數 40～100，用雜湊函數產生，每次跑結果都一樣。

```sql
CREATE TABLE score (
  id      int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  student int NOT NULL,
  subject text NOT NULL,
  score   int NOT NULL
);
INSERT INTO score (student, subject, score)
SELECT s,
       'S' || k,
       40 + abs(hashint4(s * 7 + k * 131)) % 61
FROM generate_series(1, 100000) AS g(s)
CROSS JOIN LATERAL generate_series(1, 1 + abs(hashint4(s * 11)) % 8) AS h(k);
CREATE INDEX score_student_idx ON score (student);
ANALYZE score;
SELECT count(*) AS rows_, count(DISTINCT student) AS students FROM score;
```

```text
 rows_  | students
--------+----------
 450814 |   100000
```

把原題用八種寫法各做一次：

```sql
-- 1 回覆的寫法：min + sum(CASE)
CREATE TEMP TABLE e1 AS
SELECT student FROM score GROUP BY student
HAVING min(score) >= 75 AND sum(CASE WHEN score > 85 THEN 1 ELSE 0 END) > 1;

-- 2 FILTER
CREATE TEMP TABLE e2 AS
SELECT student FROM score GROUP BY student
HAVING count(*) FILTER (WHERE score < 75) = 0 AND count(*) FILTER (WHERE score > 85) >= 2;

-- 3 count(CASE ... END)
CREATE TEMP TABLE e3 AS
SELECT student FROM score GROUP BY student
HAVING count(CASE WHEN score < 75 THEN 1 END) = 0 AND count(CASE WHEN score > 85 THEN 1 END) >= 2;

-- 4 bool_and
CREATE TEMP TABLE e4 AS
SELECT student FROM score GROUP BY student
HAVING bool_and(score >= 75) AND count(*) FILTER (WHERE score > 85) >= 2;

-- 5 子查詢先算，外層 WHERE
CREATE TEMP TABLE e5 AS
SELECT student FROM (
  SELECT student, min(score) AS lo, count(*) FILTER (WHERE score > 85) AS high
  FROM score GROUP BY student) q
WHERE lo >= 75 AND high >= 2;

-- 6 NOT bool_or + 相關子查詢
CREATE TEMP TABLE e6 AS
SELECT s.student FROM score s
GROUP BY s.student
HAVING NOT bool_or(s.score < 75)
   AND (SELECT count(*) FROM score h WHERE h.student = s.student AND h.score > 85) >= 2;

-- 7 視窗函數
CREATE TEMP TABLE e7 AS
SELECT DISTINCT student FROM (
  SELECT student,
         min(score) OVER (PARTITION BY student) AS lo,
         count(*) FILTER (WHERE score > 85) OVER (PARTITION BY student) AS high
  FROM score) q
WHERE lo >= 75 AND high >= 2;

-- 8 兩個條件分開算，再取交集
CREATE TEMP TABLE e8 AS
SELECT student FROM score GROUP BY student HAVING min(score) >= 75
INTERSECT
SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2;

SELECT 'e1' AS method, count(*) AS students FROM e1
UNION ALL SELECT 'e2', count(*) FROM e2
UNION ALL SELECT 'e3', count(*) FROM e3
UNION ALL SELECT 'e4', count(*) FROM e4
UNION ALL SELECT 'e5', count(*) FROM e5
UNION ALL SELECT 'e6', count(*) FROM e6
UNION ALL SELECT 'e7', count(*) FROM e7
UNION ALL SELECT 'e8', count(*) FROM e8
ORDER BY 1;
```

```text
 method | students
--------+----------
 e1     |     1962
 e2     |     1962
 e3     |     1962
 e4     |     1962
 e5     |     1962
 e6     |     1962
 e7     |     1962
 e8     |     1962
```

```sql
SELECT 'e2' AS method, (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e2) q) AS e1_minus_e, (SELECT count(*) FROM (SELECT * FROM e2 EXCEPT SELECT * FROM e1) q) AS e_minus_e1
UNION ALL SELECT 'e3', (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e3) q), (SELECT count(*) FROM (SELECT * FROM e3 EXCEPT SELECT * FROM e1) q)
UNION ALL SELECT 'e4', (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e4) q), (SELECT count(*) FROM (SELECT * FROM e4 EXCEPT SELECT * FROM e1) q)
UNION ALL SELECT 'e5', (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e5) q), (SELECT count(*) FROM (SELECT * FROM e5 EXCEPT SELECT * FROM e1) q)
UNION ALL SELECT 'e6', (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e6) q), (SELECT count(*) FROM (SELECT * FROM e6 EXCEPT SELECT * FROM e1) q)
UNION ALL SELECT 'e7', (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e7) q), (SELECT count(*) FROM (SELECT * FROM e7 EXCEPT SELECT * FROM e1) q)
UNION ALL SELECT 'e8', (SELECT count(*) FROM (SELECT * FROM e1 EXCEPT SELECT * FROM e8) q), (SELECT count(*) FROM (SELECT * FROM e8 EXCEPT SELECT * FROM e1) q);
```

```text
 method | e1_minus_e | e_minus_e1
--------+------------+------------
 e2     |          0 |          0
 e3     |          0 |          0
 e4     |          0 |          0
 e5     |          0 |          0
 e6     |          0 |          0
 e7     |          0 |          0
 e8     |          0 |          0
```

八種寫法都是 1,962 人，互相的差集都是 0。再用「兩個條件分開算」做獨立驗證：

```sql
SELECT count(*) AS no_subject_below_75 FROM (SELECT student FROM score GROUP BY student HAVING min(score) >= 75) q;
SELECT count(*) AS at_least_two_above_85 FROM (SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
SELECT count(*) AS intersection FROM (
  SELECT student FROM score GROUP BY student HAVING min(score) >= 75
  INTERSECT
  SELECT student FROM score GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
SELECT count(*) AS trap_where FROM (SELECT student FROM score WHERE score >= 75 GROUP BY student HAVING count(*) FILTER (WHERE score > 85) >= 2) q;
```

```text
 no_subject_below_75
---------------------
                9347

 at_least_two_above_85
-----------------------
                 30928

 intersection
--------------
         1962

 trap_where
------------
      30928
```

沒有任何一科低於 75 的有 9,347 人，至少兩科高於 85 的有 30,928 人，兩者的交集是 1,962 人，與八種寫法一致。陷阱寫法的 30,928 人，剛好等於「至少兩科高於 85」的人數。

## 十、EXPLAIN：只看形狀

只看計畫的形狀，不比較快慢。先關掉平行查詢。

```sql
SET max_parallel_workers_per_gather = 0;

EXPLAIN (COSTS OFF)
SELECT student FROM score GROUP BY student
HAVING min(score) >= 75 AND count(*) FILTER (WHERE score > 85) >= 2;
```

```text
 HashAggregate
   Group Key: student
   Filter: ((min(score) >= 75) AND (count(*) FILTER (WHERE (score > 85)) >= 2))
   ->  Seq Scan on score
```

`HAVING` 的條件出現在 HashAggregate 的 **Filter** 那一行：先分組、算出聚合值，再篩掉不符合的組。陷阱寫法的計畫多一行，是掃描時的列過濾：

```sql
EXPLAIN (COSTS OFF)
SELECT student FROM score WHERE score >= 75 GROUP BY student
HAVING count(*) FILTER (WHERE score > 85) >= 2;
```

```text
 HashAggregate
   Group Key: student
   Filter: (count(*) FILTER (WHERE (score > 85)) >= 2)
   ->  Seq Scan on score
         Filter: (score >= 75)
```

`WHERE score >= 75` 在 Seq Scan 就先刪列，所以上面的聚合看不到低分的列。子查詢寫法的條件也會被推進聚合：

```sql
EXPLAIN (COSTS OFF)
SELECT student FROM (
  SELECT student, min(score) AS lo, count(*) FILTER (WHERE score > 85) AS high
  FROM score GROUP BY student) q
WHERE lo >= 75 AND high >= 2;
```

```text
 Subquery Scan on q
   ->  HashAggregate
         Group Key: score.student
         Filter: ((min(score.score) >= 75) AND (count(*) FILTER (WHERE (score.score > 85)) >= 2))
         ->  Seq Scan on score
```

外層的 `WHERE lo >= 75 AND high >= 2` 被推進 HashAggregate 的 Filter，形狀和直接寫 `HAVING` 相同。只查一位學生時，會用到索引：

```sql
EXPLAIN (COSTS OFF)
SELECT student FROM score WHERE student = 42 GROUP BY student
HAVING min(score) >= 75 AND count(*) FILTER (WHERE score > 85) >= 2;
```

```text
 GroupAggregate
   Filter: ((min(score) >= 75) AND (count(*) FILTER (WHERE (score > 85)) >= 2))
   ->  Index Scan using score_student_idx on score
         Index Cond: (student = 42)
```

關聯除法的兩種寫法：

```sql
EXPLAIN (COSTS OFF)
SELECT p.customer FROM purchase p WHERE p.product IN ('P1', 'P2', 'P3')
GROUP BY p.customer HAVING count(DISTINCT p.product) = 3;

EXPLAIN (COSTS OFF)
SELECT c.customer
FROM (SELECT DISTINCT customer FROM purchase) c
WHERE NOT EXISTS (
  SELECT 1 FROM (VALUES ('P1'), ('P2'), ('P3')) w(product)
  WHERE NOT EXISTS (SELECT 1 FROM purchase p WHERE p.customer = c.customer AND p.product = w.product));
```

```text
 GroupAggregate
   Group Key: customer
   Filter: (count(DISTINCT product) = 3)
   ->  Index Only Scan using purchase_customer_idx on purchase p
         Index Cond: (product = ANY ('{P1,P2,P3}'::text[]))

 Nested Loop Anti Join
   Join Filter: (NOT (ANY ((purchase.customer = (hashed SubPlan exists_to_any_1).col1) AND ("*VALUES*".column1 = (hashed SubPlan exists_to_any_1).col2))))
   ->  HashAggregate
         Group Key: purchase.customer
         ->  Seq Scan on purchase
   ->  Materialize
         ->  Values Scan on "*VALUES*"
   SubPlan exists_to_any_1
     ->  Seq Scan on purchase p
```

前者是分組後用 Filter 檢查 `count(DISTINCT product) = 3`；後者是 Nested Loop Anti Join，把「客戶 × 指定產品」的組合拿去比對，找出沒買的組合，再用 Anti Join 排除有這種組合的客戶。兩者結果相同（第七節），形狀完全不同。

## 十一、怎麼選：一張對照表

| 問題 | 建議寫法 | 要注意 |
|---|---|---|
| 符合條件的有幾個 | `count(*) FILTER (WHERE ...)` | `sum(CASE)` 要寫 `ELSE 0`，否則沒符合時是 NULL |
| 至少 N 個符合 | `HAVING count(*) FILTER (...) >= N` | 只問這件事時，先 `WHERE` 篩也可以 |
| 全部都符合 | `HAVING count(*) = count(*) FILTER (...)` 或 `bool_and` | 不能先用 WHERE 刪掉不符合的列 |
| 都沒有符合 | `HAVING count(*) FILTER (...) = 0` | 有 NULL 時要想清楚 NULL 算不算 |
| 買齊指定項目 | `HAVING count(DISTINCT ...) = ...`，先限定範圍 | `NOT EXISTS ... NOT EXISTS` 也可以 |
| 條件很長、想用別名 | 子查詢先算，外層 `WHERE` | `HAVING` 不能用 SELECT 的別名 |

回到小杰的面試題：正確答案是 bbb。「先用 WHERE 排除不合格的資料」在原資料上看不出問題，是因為原資料裡剛好沒有 ddd 這種人。**判斷一組資料的性質，要在分組之後用 HAVING；WHERE 只能決定哪些列進得了這一組。**

Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。大表資料為自行產生。
