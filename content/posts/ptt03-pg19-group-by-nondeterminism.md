---
title: "GROUP BY 之後，沒有彙總的欄位到底拿哪一列？同一句 SQL 為什麼會「換答案」"
date: 2026-12-14T11:23:53+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "GROUP BY", "DISTINCT ON", "window function", "any_value", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "SELECT * FROM T1 GROUP BY name，同一組有兩列，到底回哪一列？在 PostgreSQL 19 上實測：為什麼會被 42803 擋下來、只認主鍵的函數相依、DISTINCT ON／ROW_NUMBER／RANK／array_agg／LIMIT 在並列時的表現、any_value 與 mode，並且用 UPDATE 搬動資料列與平行計畫，實際看到「同一句 SQL、同樣的資料，結果卻換了」。"
---

> **「PTT 真實問題 × PG 19」系列第 3 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現，一步一步看資料庫到底怎麼想。這一篇的靈感來自這則老問題：[group by 的問題（同一組有兩筆，結果有時回第一筆、有時回第二筆）](https://www.ptt.cc/bbs/Database/M.1456391466.A.1E2.html)。前兩篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)

![GROUP BY 之後，沒有彙總的欄位到底拿哪一列？](/images/posts/ptt03-pg19-group-by-nondeterminism/ptt03-hero.png)

## 昨天是 001，今天怎麼變成 002？

阿凱是一家小公司的後端工程師。客服系統有一張工單表，同一位客戶常常有好幾張工單。老闆要一張「每位客戶一筆」的報表，阿凱寫得很快：

```sql
SELECT * FROM tickets GROUP BY customer_name;
```

昨天報表上，阿凱的客戶 alan 對應的工單是 001，今天打開卻變成 002。資料沒人動過、SQL 一個字都沒改。老闆問：「數字怎麼會自己變？」阿凱也答不上來。

這和十年前 PTT 上的提問一模一樣：資料表 T1 有 001 alan、002 alan、003 bob 三列，執行 `select * from T1 group by name`，通常得到 001 與 003，但「有時」會變成 002 與 003，想知道有沒有辦法固定回其中一筆。當時有人建議 `min(key)`，提問者回覆「好像可以」。

阿凱後來把系統搬到 PostgreSQL。第一句 `GROUP BY` 跑下去，PostgreSQL 直接拒絕了。這其實是一件好事。今天我們就把這件事拆開來看。

## 先說結論（白話版）

1. **「同一組有好幾列，沒彙總的欄位該拿哪一列」本來就沒有答案。** alan 這一組有 001 與 002 兩列，兩個答案都同樣「合理」。SQL 標準的立場是：你必須說清楚。
2. **PostgreSQL 在編譯階段就擋下來：** `ERROR 42803: column "t1.key" must appear in the GROUP BY clause or be used in an aggregate function`。它寧可讓你多寫一個字，也不要給你一個「看運氣」的答案。
3. **「看運氣」是真的會變。** 資料沒改、SQL 沒改，只要資料列在磁碟上的實體順序變了（例如一次沒有任何值變化的 UPDATE），或是換了執行計畫（平行掃描），結果就可能不同。我在 PostgreSQL 19 上實際看到了。
4. **想要固定的答案，就要把「怎麼挑」寫成規則**：用 `min()`／`max()`，或 `DISTINCT ON`、`ROW_NUMBER()`，而且排序要**完整到不會並列**（加一個唯一欄位當 tiebreak）。
5. **`any_value()`（PostgreSQL 16 起有）是正式的「我不在乎拿哪一個」**：你明說了不在乎，結果就不該被當成會固定。

## 為什麼「隨便拿一列」不行

![PG 的規則：三條路](/images/posts/ptt03-pg19-group-by-nondeterminism/ptt03-rules.png)

PostgreSQL 的規則很簡單：`SELECT` 清單裡的每一個欄位，只有三種合法的身分：

1. **寫進 `GROUP BY`**，那一組的值就是確定的；
2. **被彙總函數包起來**（`min`、`max`、`array_agg(... ORDER BY ...)`、`any_value` 等），你明確說了「從這一組挑哪個值」；
3. **函數相依**：`GROUP BY` 的是這張表的**主鍵**，那這一組只會有一列，同一張表的其他欄位自然是確定的，不必再彙總。

只是 `UNIQUE NOT NULL` 不算（PostgreSQL 只認主鍵），把主鍵拿掉，同一句馬上變成 42803。

## 想「每組取一筆」，有哪些工具

![每組取一筆：並列時的表現](/images/posts/ptt03-pg19-group-by-nondeterminism/ptt03-pick.png)

重點只有一個：**並列時怎麼辦**。

- `DISTINCT ON`、`ROW_NUMBER() = 1`、`LIMIT 1`：每組（或整張表）只拿一列，並列時挑哪一列**不確定**，除非排序裡加了一個唯一的 tiebreak（例如主鍵）。
- `RANK() = 1`、`DENSE_RANK() = 1`、`FETCH FIRST ... WITH TIES`：並列者**全部都拿**，結果列數可能比組數多。
- `array_agg(... ORDER BY ...)` 取第一個：只要 ORDER BY 完整，也是確定的。
- `min()`／`max()`：確定，但各欄位各挑各的，不一定來自同一列。

## 最有感的一張圖：資料沒變，結果換了

![同一句 SQL，資料沒改，結果卻變了](/images/posts/ptt03-pg19-group-by-nondeterminism/ptt03-move.png)

我對員工表做了一次「沒有任何值改變」的 UPDATE（`SET name = name`），兩列的實體位置搬到了頁面後面。沒有完整排序的查詢，答案換了；有完整排序（含 tiebreak）的查詢，完全不受影響。另外，在平行計畫下，同一句 `any_value` 連跑 6 次，得到 6 個不同的結果。

## 小結

- 不要期待「沒寫的規則」是固定的，包括沒寫 ORDER BY 的 `LIMIT`、沒有 ORDER BY 的 `array_agg`、沒有 tiebreak 的 `DISTINCT ON`。
- 要固定答案：**排序鍵要能分出每一列**，最後一個鍵放主鍵或其他唯一欄位。
- 想要並列者全拿，用 `RANK()` 或 `WITH TIES`；只要一個，就加 tiebreak。
- 只想要「隨便一個」，請明說 `any_value()`，並且別把結果當成固定的。

---

## 下半場：硬核驗證

> 以下全部在 Rocky Linux 10.3、PostgreSQL 19.0 實機執行（2026-12-14），只做功能驗證，沒有任何效能或計時比較。我的 psql 設定是 AUTOCOMMIT off，所以腳本都有明確的 `BEGIN`／`COMMIT`；要測會報錯的語句，用 `SAVEPOINT` 包起來、事後 `ROLLBACK TO`。會改資料的測試都以 `ROLLBACK` 結尾，資料沒有被改。原貼的資料庫與版本與本文無關，我用自己的資料還原它的概念。

### 0. 可重現的資料

```sql
BEGIN;
CREATE TABLE t1 (key text PRIMARY KEY, name text NOT NULL);
INSERT INTO t1 VALUES ('001','alan'),('002','alan'),('003','bob');

CREATE TABLE staff (emp_id int PRIMARY KEY, dept text NOT NULL, name text NOT NULL,
                    salary int NOT NULL, hired_on date NOT NULL, city text NOT NULL);
INSERT INTO staff VALUES
 (1,'業務','王小明',70000,'2020-03-01','台北'), (2,'業務','李大華',70000,'2021-06-15','台中'),
 (3,'業務','陳小美',65000,'2019-01-10','台北'), (4,'研發','張阿明',90000,'2018-05-20','台北'),
 (5,'研發','林小雄',85000,'2022-02-01','台中'), (6,'研發','黃靜香',90000,'2023-07-07','高雄'),
 (7,'人資','吳胖虎',55000,'2021-09-09','台中');

CREATE TABLE uq (id int UNIQUE NOT NULL, grp text NOT NULL, v int);
INSERT INTO uq VALUES (1,'a',10),(2,'a',20),(3,'b',30);

CREATE TABLE big (id int PRIMARY KEY, grp int NOT NULL, v int NOT NULL);
INSERT INTO big SELECT g, g % 50, (g * 7919) % 1000 FROM generate_series(1, 200000) g;
ANALYZE t1; ANALYZE staff; ANALYZE uq; ANALYZE big;
COMMIT;
```

故意設計：業務部 70000 有兩人（1、2）、研發部 90000 有兩人（4、6）；研發部三位員工來自三個不同城市。

### 1. 42803 與函數相依

```sql
SELECT * FROM t1 GROUP BY name;
SELECT name, key FROM t1 GROUP BY name;
```

兩句都是：

```
ERROR:  42803: column "t1.key" must appear in the GROUP BY clause or be used in an aggregate function
```

明確說要哪一個：

```sql
SELECT name, min(key) AS first_key, max(key) AS last_key, count(*) AS n FROM t1 GROUP BY name ORDER BY name;
```

| name | first_key | last_key | n |
|---|---|---|---|
| alan | 001 | 002 | 2 |
| bob | 003 | 003 | 1 |

回覆建議的 `min(key)` 只對「鍵本身」有效；要拿整列，需 JOIN 回去：`SELECT t.key, t.name FROM t1 t JOIN (SELECT min(key) AS k FROM t1 GROUP BY name) m ON m.k = t.key`，得到 001 alan、003 bob。

**函數相依：**

| 測試 | 結果 |
|---|---|
| `SELECT emp_id, name, dept, salary FROM staff GROUP BY emp_id` | 成功，7 列 |
| `SELECT dept, name FROM staff GROUP BY dept` | `42803` `"staff.name"` |
| `uq`（只有 `UNIQUE NOT NULL`）：`SELECT id, grp, v FROM uq GROUP BY id` | `42803` `"uq.grp"` |
| `staff s JOIN staff s2 ON s2.dept = s.dept GROUP BY s.emp_id`，SELECT `s.name, s.dept` | 成功（colleagues 3, 3, 3, 3, 3, 3, 1） |
| 交易內 `ALTER TABLE staff DROP CONSTRAINT staff_pkey` 後 `SELECT emp_id, name FROM staff GROUP BY emp_id` | `42803` `"staff.name"`；`ROLLBACK TO` 後主鍵還在，同一句又成功 |

### 2. DISTINCT ON：有沒有完整的 ORDER BY

實體順序（`ctid`）一開始是 `(0,1)` 到 `(0,7)`，對應 emp_id 1 到 7。

```sql
-- A 沒有 tiebreak
SELECT DISTINCT ON (dept) dept, emp_id, name, salary FROM staff ORDER BY dept, salary DESC;
-- B 有 tiebreak
SELECT DISTINCT ON (dept) dept, emp_id, name, salary FROM staff ORDER BY dept, salary DESC, emp_id;
-- C 完全沒有 ORDER BY
SELECT DISTINCT ON (dept) dept, emp_id, name, salary FROM staff;
-- D ORDER BY 開頭與 DISTINCT ON 不一致
SELECT DISTINCT ON (dept) dept, name FROM staff ORDER BY salary DESC;
```

D 的結果：`ERROR: 42P10: SELECT DISTINCT ON expressions must match initial ORDER BY expressions`。

然後做一次沒有任何值變化的 UPDATE，讓 emp_id 1 與 4 的新版本落到頁面後面：

```sql
UPDATE staff SET name = name WHERE emp_id IN (1, 4);   -- UPDATE 2；ctid：1 → (0,8)，4 → (0,9)
```

| 查詢 | UPDATE 前（業務／研發） | UPDATE 後（業務／研發） |
|---|---|---|
| A：ORDER BY dept, salary DESC | 李大華（2）／張阿明（4） | **王小明（1）／黃靜香（6）** |
| B：加 tiebreak emp_id | 王小明（1）／張阿明（4） | 王小明（1）／張阿明（4） |
| C：沒有 ORDER BY | 李大華（2）／張阿明（4） | **王小明（1）／黃靜香（6）** |

注意：A 在 UPDATE 前挑的是 emp_id 2，不是頁面裡最前面的 1，因為排序並不是「穩定」的；重點是，**挑哪一個取決於實作細節**，無法靠猜。B 全程不變。（以上都以 `ROLLBACK` 結尾，資料沒有被改。）

### 3. ROW_NUMBER、RANK、DENSE_RANK 遇到並列

```sql
SELECT dept, emp_id, name, salary, row_number() OVER w AS rn, rank() OVER w AS rnk, dense_rank() OVER w AS drnk
FROM staff WINDOW w AS (PARTITION BY dept ORDER BY salary DESC) ORDER BY dept, salary DESC, emp_id;
```

| dept | emp_id | salary | rn | rank | dense_rank |
|---|---|---|---|---|---|
| 人資 | 7 | 55000 | 1 | 1 | 1 |
| 業務 | 1 | 70000 | **2** | 1 | 1 |
| 業務 | 2 | 70000 | **1** | 1 | 1 |
| 業務 | 3 | 65000 | 3 | **3** | **2** |
| 研發 | 4 | 90000 | 1 | 1 | 1 |
| 研發 | 6 | 90000 | 2 | 1 | 1 |
| 研發 | 5 | 85000 | 3 | **3** | **2** |

`ROW_NUMBER` 硬把並列分出 1 和 2（誰是 1 不確定）；`RANK` 並列同名次，下一名跳號（3）；`DENSE_RANK` 並列同名次，下一名不跳號（2）。取「每組第一名」：

| 寫法 | 結果 |
|---|---|
| `rn = 1`（無 tiebreak） | 3 列：人資 7、業務 2、研發 4 |
| `rank = 1` | **5 列**：7、1、2、4、6（並列者全拿） |
| `rn = 1`，ORDER BY `salary DESC, emp_id` | 3 列：7、1、4（確定） |
| 搬動 tuple（UPDATE 1、4）後，`rn = 1` 無 tiebreak | 7、1、**6**（業務變 1、研發變 6） |
| 搬動後，有 tiebreak | 7、1、4（不變） |

### 4. array_agg / string_agg 的順序

```sql
SELECT dept, array_agg(name) AS names, string_agg(name, ',') AS s FROM staff GROUP BY dept ORDER BY dept;
SELECT dept, array_agg(name ORDER BY salary DESC, emp_id) AS names FROM staff GROUP BY dept ORDER BY dept;
```

| 狀態 | 業務 array_agg(name)（無 ORDER BY） | 業務／研發 array_agg(name ORDER BY salary DESC, emp_id) |
|---|---|---|
| UPDATE 前 | {王小明,李大華,陳小美} | {王小明,李大華,陳小美}／{張阿明,黃靜香,林小雄} |
| UPDATE（1、4）後 | **{李大華,陳小美,王小明}**（研發 {林小雄,黃靜香,張阿明}） | 完全不變 |

「每組第一個」的慣用寫法 `(array_agg(name ORDER BY salary DESC, emp_id))[1]` 得到：人資 吳胖虎、業務 王小明、研發 張阿明。

聚合函數內的 `DISTINCT` 與 `ORDER BY` 有規則：

```sql
SELECT string_agg(DISTINCT city, ',' ORDER BY emp_id) FROM staff;
-- ERROR:  42P10: in an aggregate with DISTINCT, ORDER BY expressions must appear in argument list
SELECT string_agg(DISTINCT city, ',' ORDER BY city) AS cities FROM staff;   -- 台中,台北,高雄
```

### 5. LIMIT：沒有 ORDER BY，或排序有並列

| 查詢 | UPDATE（1、4）前 | UPDATE 後 |
|---|---|---|
| `SELECT emp_id, name FROM staff LIMIT 1` | emp 1 | **emp 2** |
| `ORDER BY salary DESC LIMIT 1`（90000 有 4、6 兩人） | emp 4 | **emp 6** |
| `ORDER BY salary DESC, emp_id LIMIT 1` | emp 4 | emp 4 |
| `ORDER BY salary DESC FETCH FIRST 1 ROW WITH TIES` | 4、6 | 6、4（兩列都在，順序變了） |

### 6. any_value、min/max、FILTER、mode

**any_value（PG 16 起）在 19.0 上：** `pg_proc` 裡 `any_value` 是聚合函數（`prokind = 'a'`，1 個引數）。

```sql
SELECT dept, any_value(name) AS some_name, any_value(salary) AS some_salary FROM staff GROUP BY dept ORDER BY dept;
```

結果：人資 吳胖虎／55000、業務 王小明／70000、研發 張阿明／90000（這次剛好是各組掃描到的第一列，但**不是承諾**）。它忽略 NULL：`any_value(x)` 對 `NULL, 5, NULL` 回傳 5。兩個 `any_value` 並用，兩欄**也不保證來自同一列**；要同一列請用 `DISTINCT ON` 或視窗函數。

**min／max 各挑各的：**

```sql
SELECT dept, max(salary) AS max_salary, max(name) AS max_name,
       (SELECT s2.salary FROM staff s2 WHERE s2.name = max(s.name)) AS salary_of_max_name
FROM staff s GROUP BY dept ORDER BY dept;
```

| dept | max_salary | max_name | salary_of_max_name |
|---|---|---|---|
| 人資 | 55000 | 吳胖虎 | 55000 |
| 業務 | 70000 | 陳小美 | **65000** |
| 研發 | 90000 | 黃靜香 | 90000 |

業務部的最高薪是 70000，但「名字最大」的陳小美薪水是 65000，`max(salary)` 與 `max(name)` 來自不同的列，不能拼成一列。

**FILTER：**

```sql
SELECT dept, count(*) AS n, count(*) FILTER (WHERE salary >= 70000) AS high_paid,
       max(salary) FILTER (WHERE hired_on >= '2022-01-01') AS max_recent_salary,
       min(name) FILTER (WHERE city = '台北') AS first_taipei
FROM staff GROUP BY dept ORDER BY dept;
```

| dept | n | high_paid | max_recent_salary | first_taipei |
|---|---|---|---|---|
| 人資 | 1 | 0 | NULL | NULL |
| 業務 | 3 | 2 | NULL | 王小明 |
| 研發 | 3 | 3 | 90000 | 張阿明 |

沒有任何列符合 `FILTER` 時，`max／min` 是 NULL、`count` 是 0。

**mode() WITHIN GROUP：**

| dept | mode(salary) | mode(city ORDER BY city) | mode(city ORDER BY city DESC) | 不同城市數 |
|---|---|---|---|---|
| 人資 | 55000 | 台中 | 台中 | 1 |
| 業務 | 70000 | 台北 | 台北 | 2 |
| 研發 | 90000 | 台中 | **高雄** | 3 |

研發部三個城市各一人，三者並列；`mode` 回傳**排序上最前面的那一個**，所以 `ORDER BY` 的方向決定了答案。`percentile_disc(0.5)` 得到中位數 55000、70000、90000。

### 7. 順序為什麼會變：Hash 聚合、平行計畫

**組別輸出順序（沒有 ORDER BY）：**

| 計畫 | `SELECT dept, count(*) FROM staff GROUP BY dept` 的組別順序 |
|---|---|
| `HashAggregate` | 人資、研發、業務 |
| `SET LOCAL enable_hashagg = off` → `GroupAggregate` + `Sort` | 人資、業務、研發 |

**平行計畫：** 在交易內把平行成本設為 0，對 20 萬列的表：

```
 Finalize GroupAggregate
   Group Key: grp
   ->  Gather Merge
         Workers Planned: 2
         ->  Sort
               Sort Key: grp
               ->  Partial HashAggregate
                     Group Key: grp
                     ->  Parallel Seq Scan on big
```

同一句 `SELECT grp, any_value(id) FROM big GROUP BY grp` 連跑 6 次，每次把結果壓成 md5：

| 次 | any_value(id) 的 md5 | 次 | min(id) 的 md5 |
|---|---|---|---|
| 1 | fa4b992b… | 1 | 153c7557… |
| 2 | b08db55d… | 2 | 153c7557…（相同） |
| 3 | 325fa693… | | |
| 4 | e2bff21e… | | |
| 5 | 801a0ff9… | | |
| 6 | 6776df09… | | |

6 次結果**全部不同**（平行 worker 各自讀不同的資料區塊，誰先讀到哪一列不固定）；而 `min(id)` 兩次完全相同。關掉平行、依序掃描時，`any_value(id)` 與 `(array_agg(id))[1]` 都是掃描到的第一列（grp 0 → 50、grp 1 → 1、grp 2 → 2）。

> 這一節只看**結果是否一致**，沒有量任何時間。這些平行參數只用 `SET LOCAL` 在交易內設定，離開交易就恢復。

### 8. 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能。
- 「搬動 tuple」用的是沒有改任何值的 `UPDATE`；真實系統中，更新、VACUUM、複寫來源不同、plan 改變都可能造成同樣的效果。結果是否改變取決於資料與版本，不保證每次都會改變，也不保證不會改變。
- 原貼沒有說明資料與資料庫，這裡用自己設計的資料還原概念。

### 延伸閱讀

- 前兩篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)
- PostgreSQL 官方文件：[GROUP BY 與 HAVING](https://www.postgresql.org/docs/current/queries-table-expressions.html#QUERIES-GROUP)、[聚合函數（含 any_value、mode）](https://www.postgresql.org/docs/current/functions-aggregate.html)、[SELECT（DISTINCT ON、LIMIT、WITH TIES）](https://www.postgresql.org/docs/current/sql-select.html)、[視窗函數](https://www.postgresql.org/docs/current/functions-window.html)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
