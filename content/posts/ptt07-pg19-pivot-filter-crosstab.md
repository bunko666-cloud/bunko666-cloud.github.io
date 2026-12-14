---
title: "一人三列怎麼變一人一列？直轉橫（pivot）、crosstab、動態欄位與合計列"
date: 2026-12-14T12:12:05+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "pivot", "FILTER", "crosstab", "tablefunc", "jsonb", "ROLLUP", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "屬性表一人多列要變一人一列、配方投入量要橫向對照、請假要依週統計還要合計列。在 PostgreSQL 19 實測 FILTER 與 CASE、count 與 sum 的 0 與 NULL、tablefunc crosstab 的 1 參數與 2 參數、動態欄位（format 加 gexec）、jsonb 替代方案、unpivot 與 ROLLUP，並用 EXCEPT 驗證各寫法等價。"
---

> **「PTT 真實問題 × PG 19」系列第 7 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現，一步一步看資料庫到底怎麼想。這一篇的靈感來自三則老問題：[屬性表要合併成一人一列](https://www.ptt.cc/bbs/Database/M.1453285431.A.F68.html)、[配方投入量要橫向轉置，欄位還要動態](https://www.ptt.cc/bbs/Database/M.1457060206.A.B4E.html)、[員工每月請假依週統計](https://www.ptt.cc/bbs/Database/M.1459996005.A.A02.html)。前六篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)、[每個區域業績前兩名，第二名並列怎麼辦？](/posts/ptt04-pg19-top-n-per-group/)、[誰換了部門？用 LAG 看「上一列」](/posts/ptt05-pg19-lag-change-detection/)、[編號斷了幾段？NULL 怎麼往下補？](/posts/ptt06-pg19-gaps-islands-fill-down/)

![一人三列變一人一列：直轉橫](/images/posts/ptt07-pg19-pivot-filter-crosstab/ptt07-hero.png)

## 小林的三張報表

小林在一間小工廠管資訊。這個月她接到三個要求：

1. 人資的員工資料，email、電話、性別不是一人一列的欄位，而是存在一張「屬性表」裡：每個人每個屬性一列。主管要一張「一人一列」的名單。
2. 品管想看每種原料「每一次投入的數量」，由左到右排開，好對照。有的原料投 3 次，有的投 5 次。
3. 每個月要交一份請假統計：每位員工每一週請了幾小時，沒有請假的週要顯示 0，最後還要有合計。

三件事其實是同一個動作：**把「直的」資料轉成「橫的」**，叫做 **pivot**（直轉橫、行轉列）。有些資料庫提供 `PIVOT` 語法；PostgreSQL 沒有（我們實測，直接寫 `PIVOT (...)` 會得到 `syntax error at or near "("`），但有更靈活的工具：條件式彙總 `FILTER`、`CASE`，以及 contrib 擴充 `tablefunc` 裡的 `crosstab()`。反方向（橫轉直）叫 **unpivot**，也一起講。

這三件事都出現過在 PTT 的 Database 板上：有人問兩個表要合成「一人一列、屬性變欄位」；有人問配方投入量要橫向展開、欄位數還要「動態」；也有人問每週請假時數的統計。回覆當時有人提到「子查詢寫死不是好方法」、「要用預存程序」、「一個月其實有五到六週，要先定義週」。今天我們一個一個驗證。

## 先說結論（白話版）

1. **直轉橫的標準寫法：** `GROUP BY` 之後，每個要變成欄位的值各寫一個「帶條件的彙總」：`max(meta_data) FILTER (WHERE meta_id = 101) AS email`。`CASE` 寫法結果完全相同，只是比較長。
2. **注意 0 與 NULL：** 沒有符合的列時，`count(*) FILTER` 是 0，但 `sum() FILTER` 是 NULL。要顯示 0，就用 `coalesce(…, 0)` 或 `CASE … ELSE 0`。
3. **條件放在 `FILTER` 裡，沒請假的人還在；放在 `WHERE` 裡，他們整個消失**（和第 2 篇的 ON／WHERE 是同一個道理）。
4. **crosstab 要用 2 參數版。** 1 參數版是「依出現順序往左填」，缺類別會讓值**移到別的欄位**，而且不報錯。
5. **SQL 的結果欄位要在執行前就決定，所以不可能「動態欄位」。** 想要動態，就先查出有幾欄、用 `format()` 和 `string_agg()` 組出 SQL 文字，再執行（psql 的 `\gexec`，或應用程式、函數裡的 `EXECUTE`）。或者放棄多欄，用 `array_agg`、`jsonb_object_agg` 把「橫的」放進一個欄位。
6. **合計列、合計欄：** 合計欄直接 `sum()`；合計列用 `GROUP BY ROLLUP (…)`，只掃描一次，比手寫 `UNION ALL` 好。
7. **反向（unpivot）：** `CROSS JOIN LATERAL (VALUES …)`，或 `jsonb_each_text(to_jsonb(列))`（新增欄位會自動跟上）。
8. **全部用 `EXCEPT` 兩個方向比對：** 10 萬人、26 萬筆屬性、8.5 萬筆請假的資料上，各種寫法的差集都是 0 列；只有 1 參數的 crosstab 不一樣，而且錯的人數正好等於「缺了前面類別」的人數。

## 屬性表變一人一列

### 原貼的資料

A 表是人，B 表是屬性表（101 是 email、102 是電話、103 是性別）：

```sql
CREATE TABLE a_person (id int PRIMARY KEY, name text, nickname text);
INSERT INTO a_person VALUES (1,'A','AA'),(2,'B','BB'),(3,'C','CC');
CREATE TABLE b_meta (id int, meta_id int, meta_data text);
INSERT INTO b_meta VALUES
 (1,101,'a@example.com'),(1,102,'0987654321'),(1,103,'男'),
 (2,101,'b@example.com'),(2,102,'0912345678'),(2,103,'女'),
 (3,101,'c@example.com'),(3,102,'0911111111'),(3,103,'女');
```

（原貼網頁上的 email 被站方隱藏，這裡用 `example.com` 代替。）想要的結果是：

```text
 id | name | nickname |     email     |   phone    | sex
----+------+----------+---------------+------------+-----
  1 | A    | AA       | a@example.com | 0987654321 | 男
  2 | B    | BB       | b@example.com | 0912345678 | 女
  3 | C    | CC       | c@example.com | 0911111111 | 女
```

### 寫法一：FILTER

```sql
SELECT p.id, p.name, p.nickname,
       max(m.meta_data) FILTER (WHERE m.meta_id = 101) AS email,
       max(m.meta_data) FILTER (WHERE m.meta_id = 102) AS phone,
       max(m.meta_data) FILTER (WHERE m.meta_id = 103) AS sex
FROM a_person p LEFT JOIN b_meta m ON m.id = p.id
GROUP BY p.id
ORDER BY p.id;
```

思路是：先把人和他的所有屬性 JOIN 起來（一人三列），再依人分組，每一個欄位只挑「meta_id 是我」的那一列。因為每個人每個屬性只有一筆，`max()` 只是「把那唯一一個值拿出來」。結果正是上面的三列。（`GROUP BY p.id` 之後還能直接選 `p.name`、`p.nickname`，是因為 `id` 是主鍵，其他欄位由它決定。）

### 寫法二：CASE ＋ max（全版本通用）

```sql
SELECT p.id, p.name, p.nickname,
       max(CASE WHEN m.meta_id = 101 THEN m.meta_data END) AS email,
       max(CASE WHEN m.meta_id = 102 THEN m.meta_data END) AS phone,
       max(CASE WHEN m.meta_id = 103 THEN m.meta_data END) AS sex
FROM a_person p LEFT JOIN b_meta m ON m.id = p.id
GROUP BY p.id ORDER BY p.id;
```

`CASE WHEN … THEN 值 END` 在條件不成立時是 NULL，而彙總函數會忽略 NULL，效果和 `FILTER` 一樣。結果與寫法一完全相同。

### 寫法三、四：多次 LEFT JOIN、純量子查詢

```sql
-- 三次 LEFT JOIN
SELECT p.id, p.name, p.nickname, e.meta_data AS email, h.meta_data AS phone, s.meta_data AS sex
FROM a_person p
LEFT JOIN b_meta e ON e.id = p.id AND e.meta_id = 101
LEFT JOIN b_meta h ON h.id = p.id AND h.meta_id = 102
LEFT JOIN b_meta s ON s.id = p.id AND s.meta_id = 103
ORDER BY p.id;

-- 純量子查詢（原貼回覆提到的「子查詢寫死」）
SELECT p.id, p.name, p.nickname,
  (SELECT meta_data FROM b_meta WHERE id = p.id AND meta_id = 101) AS email,
  (SELECT meta_data FROM b_meta WHERE id = p.id AND meta_id = 102) AS phone,
  (SELECT meta_data FROM b_meta WHERE id = p.id AND meta_id = 103) AS sex
FROM a_person p ORDER BY p.id;
```

兩種的結果也都和上面一樣。注意三次 `LEFT JOIN` 的條件（`meta_id = 101`）一定放在 `ON` 裡，不能放 `WHERE`，否則缺屬性的人就整個不見了（第 2 篇）。

### 資料不完美的時候

現實的屬性表會缺值，也會重複。我們多加一個沒有任何屬性的人 D，並讓人 2 沒有電話、人 3 沒有 email，人 1 的電話有兩筆（一筆是更正）：

```text
 id | meta_id |   meta_data
----+---------+---------------
  1 |     101 | a@example.com
  1 |     102 | 0987654321
  1 |     102 | 0900000000      ← 同一個屬性兩筆
  1 |     103 | 男
  2 |     101 | b@example.com   ← 人 2 沒有電話
  2 |     103 | 女
  3 |     102 | 0911111111      ← 人 3 沒有 email
  3 |     103 | 女
```

**用 `LEFT JOIN` ＋ `FILTER`：**缺的是 NULL，沒有屬性的 D 還在：

```text
 id | name |     email     |   phone    |  sex
----+------+---------------+------------+--------
  1 | A    | a@example.com | 0987654321 | 男
  2 | B    | b@example.com | [NULL]     | 女
  3 | C    | [NULL]        | 0911111111 | 女
  4 | D    | [NULL]        | [NULL]     | [NULL]
```

**如果改成 `INNER JOIN`，D 就消失了**（我們實測只剩 3 列）。

**重複的屬性（人 1 的兩支電話）：**三種寫法的反應完全不同，而且都不會主動告訴你：

- `max() FILTER`：靜默只留一個。這裡文字比大小，留下 `0987654321`，更正過的 `0900000000` 被丟掉了。
- 三次 `LEFT JOIN`：人 1 變成兩列（共 5 列），主管看到的是「重複的人」。
- 純量子查詢：直接報錯 `ERROR: more than one row returned by a subquery used as an expression`。

重複通常代表資料有問題。轉置之前先用 `GROUP BY id, meta_id HAVING count(*) > 1` 找出來，我們的例子會列出 `1 | 102 | 2 | {0900000000,0987654321}`。

欄位也可以不寫死 101、102、103：把屬性對照表 `meta_type (meta_id, meta_name)` JOIN 進來，條件寫 `meta_name = 'email'`，語意更清楚，結果與前面相同。

## FILTER 與 CASE：0 還是 NULL？

### 請假週報表（原貼）

員工每月請假的原貼資料（日期是 `varchar`）與預期結果：

```sql
CREATE TABLE leave_orig (employe text, "date" varchar, off_hour int);
INSERT INTO leave_orig VALUES
 ('張三','2016/01/02',8),('張三','2016/01/10',8),
 ('李四','2016/01/03',4),('李四','2016/01/04',2),('李四','2016/01/26',8),
 ('王五','2016/01/02',2),('王五','2016/01/16',1),('王五','2016/01/25',8);
```

```text
employe   第一週  第二週  第三週  第四週
張三        8       8       0       0
李四        6       0       0       8
王五        2       0       1       8
```

回覆提到的重點是：**「一個月有幾週」要先定義**。原貼的預期結果其實是「每個月從 1 號起，每 7 天算一週」（1/2 與 1/3、1/4 同在第一週，1/10 在第二週，1/16 在第三週，1/25、1/26 在第四週）。週的編號就是 `(日 − 1) / 7 + 1`：

```sql
SELECT employe,
  coalesce(sum(off_hour) FILTER (WHERE w = 1), 0) AS "第一週",
  coalesce(sum(off_hour) FILTER (WHERE w = 2), 0) AS "第二週",
  coalesce(sum(off_hour) FILTER (WHERE w = 3), 0) AS "第三週",
  coalesce(sum(off_hour) FILTER (WHERE w = 4), 0) AS "第四週"
FROM (SELECT employe, off_hour, ((extract(day FROM to_date("date", 'YYYY/MM/DD'))::int - 1) / 7 + 1) AS w
      FROM leave_orig
      WHERE to_date("date", 'YYYY/MM/DD') BETWEEN date '2016-01-01' AND date '2016-01-30') x
GROUP BY employe ORDER BY employe;
```

```text
 employe | 第一週 | 第二週 | 第三週 | 第四週
---------+--------+--------+--------+--------
 張三    |      8 |      8 |      0 |      0
 李四    |      6 |      0 |      0 |      8
 王五    |      2 |      0 |      1 |      8
```

和預期完全一致。把 `FILTER` 換成 `sum(CASE WHEN w = 1 THEN off_hour ELSE 0 END)` 也得到同樣的結果。（日期是 `varchar`，先用 `to_date` 轉成真正的日期再算，格式不對時才會被資料庫擋下來。）

**「週」是業務規則：**如果改用日曆週（週日到週六；2016/1/1 是星期五），同樣的資料會是：張三 8、0、8、0、0，李四 0、6、0、0、8，王五 2、0、1、0、8（五週）。哪一種才對，要問使用者。一個月最多有五週（29–31 號是第 5 週），我們用多加的 1/30 那一筆驗證了第 5 週的存在。

### 0 與 NULL

我們加了幾筆資料：李四 1/12 的時數是 `NULL`（沒填）；一筆員工名是 `NULL`；趙六只在二月請假。看「第 2 週」：

```sql
SELECT employe,
  count(*) FILTER (WHERE w = 2)                 AS cnt,
  count(off_hour) FILTER (WHERE w = 2)          AS cnt_hours,
  sum(off_hour) FILTER (WHERE w = 2)            AS sum_filter,
  sum(CASE WHEN w = 2 THEN off_hour END)        AS sum_case,
  sum(CASE WHEN w = 2 THEN off_hour ELSE 0 END) AS sum_case_else0,
  coalesce(sum(off_hour) FILTER (WHERE w = 2), 0) AS sum_filter_coalesce,
  avg(off_hour) FILTER (WHERE w = 2)            AS avg_filter
FROM … GROUP BY employe ORDER BY employe;
```

```text
 employe | cnt | cnt_hours | sum_filter | sum_case | sum_case_else0 | sum_filter_coalesce | avg_filter
---------+-----+-----------+------------+----------+----------------+---------------------+-----------
 張三    |   1 |         1 |          8 |        8 |              8 |                   8 |     8.0000
 李四    |   1 |         0 |     [NULL] |   [NULL] |              0 |                   0 |     [NULL]
 王五    |   0 |         0 |     [NULL] |   [NULL] |              0 |                   0 |     [NULL]
 [NULL]  |   0 |         0 |     [NULL] |   [NULL] |              0 |                   0 |     [NULL]
```

重點：

- **沒有符合的列：** `count(*) FILTER` 是 **0**，`sum() FILTER` 與 `sum(CASE … END)` 是 **NULL**。想顯示 0，用 `coalesce` 或 `ELSE 0`。
- **有列，但時數是 NULL（李四）：**`count(*)` 是 1，`count(off_hour)` 是 0，`sum` 是 NULL。「有一筆請假紀錄，但沒填時數」和「沒有請假」在 `count(*)` 上看起來不同，在 `sum` 上卻一樣。報表要不要區分，是業務決定。
- **`avg` 沒有符合的列時也是 NULL**，不是 0。
- **整張表一列都沒有時：**`count(*)` 是 0，`sum` 是 NULL（我們實測，連加上 `FILTER (WHERE true)` 也一樣）。
- **`FILTER` 與 `CASE` 兩種寫法，我們用 `EXCEPT` 兩個方向比對，差集都是 0 列。**

### 條件放 WHERE 還是 FILTER

```text
-- 條件放 WHERE：趙六消失            -- 條件放 FILTER：趙六還在，補 0
 employe | jan_hours                   employe | jan_hours | jan_rows
---------+-----------                 ---------+-----------+----------
 張三    |        20                   張三    |        20 |        3
 李四    |        14                   李四    |        14 |        4
 王五    |        11                   王五    |        11 |        3
 [NULL]  |         3                   趙六    |         0 |        0
                                       [NULL]  |         3 |        1
```

要把「這個月沒請假的人」也列出來補 0，條件就要放進 `FILTER`（這和第 2 篇的 `ON` 與 `WHERE` 是同一個道理）。真正的做法通常是從員工主檔出發 `LEFT JOIN` 請假紀錄，因為從請假紀錄是看不到「完全沒請過假、連二月都沒有」的人。

## 合計欄與合計列

合計欄最簡單，直接對所有時數 `sum()`。合計列用 `GROUP BY ROLLUP (employe)`，它會多產生一列「所有員工」的總計：

```sql
SELECT CASE WHEN GROUPING(employe) = 1 THEN '合計' ELSE employe END AS employe,
  coalesce(sum(off_hour) FILTER (WHERE w = 1), 0) AS "第一週",
  coalesce(sum(off_hour) FILTER (WHERE w = 2), 0) AS "第二週",
  coalesce(sum(off_hour) FILTER (WHERE w = 3), 0) AS "第三週",
  coalesce(sum(off_hour) FILTER (WHERE w = 4), 0) AS "第四週",
  sum(off_hour) AS "合計"
FROM (…同上的子查詢，資料是 leave_orig…) x
GROUP BY ROLLUP (employe)
ORDER BY GROUPING(employe), employe;
```

```text
 employe | 第一週 | 第二週 | 第三週 | 第四週 | 合計
---------+--------+--------+--------+--------+------
 張三    |      8 |      8 |      0 |      0 |   16
 李四    |      6 |      0 |      0 |      8 |   14
 王五    |      2 |      0 |      1 |      8 |   11
 合計    |     16 |      8 |      1 |     16 |   41
```

三個細節：

1. **用 `GROUPING()` 判斷合計列，不要用 `coalesce(employe, '合計')`。** 如果資料裡本來就有員工名是 NULL 的列，用 `coalesce` 的版本會出現**兩個「合計」**（我們實測：一個是 NULL 員工的 3 小時，一個是真正的總計 48）。`GROUPING(employe)` 為 1 才是真正的合計列。
2. **合計欄直接 `sum(off_hour)`。**把各週的 `FILTER` 欄位用 `+` 加起來，只要有一個是 NULL，整個就是 NULL（我們實測：張三 16，李四、王五都是 NULL）。
3. **空輸入：**`ROLLUP` 即使完全沒有符合的列，也會回一列總計（`count` 0、`sum` NULL）；一般 `GROUP BY` 則是 0 列。

`GROUPING SETS ((employe), ())` 和 `ROLLUP (employe)` 等價。長表也可以：`ROLLUP (employe, w)` 得到每人小計與總計，`CUBE (employe, w)` 連每週合計都有；`GROUPING(employe, w)` 的值 0、1、2、3 表示哪幾個欄位被合併了。我們把 `ROLLUP`、`GROUPING SETS`、手寫 `UNION ALL` 三種寫法兩兩用 `EXCEPT` 比對，差集都是 0 列。

![0 與 NULL，以及 ROLLUP 的合計列](/images/posts/ptt07-pg19-pivot-filter-crosstab/ptt07-totals.png)

## crosstab：tablefunc 的轉置函數

`crosstab()` 在 contrib 擴充 `tablefunc` 裡。在 PostgreSQL 19 的官方套件（PGDG）中，它放在 `postgresql19-contrib` 套件，我們確認該套件已裝，版本是 `tablefunc 1.0`，只在測試資料庫裡執行 `CREATE EXTENSION tablefunc`（裝進測試用的 schema，測完隨 schema 一起刪掉）。

### 1 參數版

```sql
SELECT * FROM crosstab('SELECT id, meta_id, meta_data FROM b_meta ORDER BY 1, 2')
  AS ct(id int, email text, phone text, sex text);
```

來源查詢必須回傳三欄：**列名、類別、值**，而且要照列名排序。`AS ct(…)` 的欄位定義清單一定要寫，否則 `ERROR: a column definition list is required for functions returning "record"`。資料完整時，結果完全正確（與前面一樣的三列）。

**但它不看類別，只依「出現的順序」由左往右填。**把缺值的資料丟進去（人 2 沒有電話，人 3 沒有 email）：

```text
 id |     email     |   phone    |  sex
----+---------------+------------+--------
  1 | a@example.com | 0987654321 | 男
  2 | b@example.com | 女         | [NULL]      ← 性別跑到電話欄
  3 | 0911111111    | 女         | [NULL]      ← 電話跑到 email 欄，性別跑到電話欄
```

沒有任何錯誤或警告，資料就錯了。如果同一個類別有兩筆（人 1 的兩支電話），第二支電話會擠進下一欄，原本的性別被擠到欄位外面、直接消失（我們實測：人 1 的 `phone` 是 `0900000000`，`sex` 是 `0987654321`）。

### 2 參數版：用類別清單決定欄位

```sql
SELECT * FROM crosstab(
  'SELECT id, meta_id, meta_data FROM b_meta2 ORDER BY 1, 2, 3',
  'SELECT meta_id FROM meta_type ORDER BY 1')
  AS ct(id int, email text, phone text, sex text);
```

第二個參數是「類別清單」，決定欄位的順序與個數；來源的每一列依類別放到正確的欄位，缺的就是 NULL：

```text
 id |     email     |   phone    | sex
----+---------------+------------+-----
  1 | a@example.com | 0987654321 | 男
  2 | b@example.com | [NULL]     | 女
  3 | [NULL]        | 0911111111 | 女
```

（人 1 的重複電話在這個版本是「後一筆蓋過前一筆」，同樣是靜默的，所以前面說的 `HAVING count(*) > 1` 檢查還是要做。）

2 參數版還有幾個行為要知道：

- **來源有清單沒列的類別（例如 104）：**整列被靜默丟掉。
- **欄位定義清單的欄數是寫死的。**配方資料裡 XY900 投了 5 次，如果只宣告 3 欄，第 4、5 次就消失了；宣告 5 欄，其他只投 3 次的原料後兩欄是 NULL。
- **可以帶額外欄位：**列名與類別之間可以放 `name`、`nickname` 這類固定欄位（同一個列名的第一列為準）。
- **沒有人的列不會出現：**沒有任何屬性的人 D，crosstab 的輸出沒有他，要用 `LEFT JOIN` 補回來。

配方資料也可以驗證。AF101 缺了第 2 次投入時，1 參數版是 `(15.2, 17.5, NULL)`，2 參數版（類別清單是 `generate_series(1, 3)`）才是正確的 `(15.2, NULL, 17.5)`。

![crosstab 的 1 參數與 2 參數](/images/posts/ptt07-pg19-pivot-filter-crosstab/ptt07-crosstab.png)

## 配方投入量：欄位數要「動態」

### 原貼的問題

配方表的原貼只有「原料名稱」與「投入數量」兩欄，沒有排序欄位。要把「第幾次投入」轉成第 1、2、3 欄，一定要有排序依據，否則「第一次」是哪一筆沒有定義（和第 6 篇的往下補一樣：資料表沒有天生的順序）。我們補一個 `seq` 欄：

```sql
CREATE TABLE recipe (material text, seq int, qty numeric(6,1), PRIMARY KEY (material, seq));
INSERT INTO recipe VALUES
 ('AC107',1,20.2),('AC107',2,21.3),('AC107',3,22.5),
 ('AF101',1,15.2),('AF101',2,16.3),('AF101',3,17.5),
 ('NP805',1,5.5),('NP805',2,6.0),('NP805',3,7.5);
```

固定三欄就是前面的 `FILTER` 寫法：

```sql
SELECT material,
  max(qty) FILTER (WHERE seq = 1) AS n1, max(qty) FILTER (WHERE seq = 2) AS n2, max(qty) FILTER (WHERE seq = 3) AS n3
FROM recipe GROUP BY material ORDER BY material;
```

```text
 material |  n1  |  n2  |  n3
----------+------+------+------
 AC107    | 20.2 | 21.3 | 22.5
 AF101    | 15.2 | 16.3 | 17.5
 NP805    |  5.5 |  6.0 |  7.5
```

原貼最後一句是：「橫向的欄位要動態產生」。也就是如果某種原料投了 5 次，就要有 5 欄。

### 為什麼 SQL 沒辦法有「動態欄位」

一條 SQL 的結果有幾個欄位、各是什麼型別，必須在**執行之前（解析時）**就確定。查詢計畫、驅動程式、應用程式都要靠這份資訊。所以 `SELECT *` 展開的欄位數是固定的；用 `crosstab` 也必須在 `AS ct(…)` 寫出每個欄位。「看資料決定有幾欄」，在單一查詢裡做不到。

做法就變成兩步：**先查資料，決定有哪些欄位；再產生並執行一條欄位寫死的 SQL。** 這就是原貼回覆說的「動態 SQL」。

### 用 format() ＋ string_agg() 組 SQL，\gexec 執行

我們再加一種原料 XY900，投了 5 次。

```sql
SELECT format('SELECT material, %s FROM recipe_dyn GROUP BY material ORDER BY material',
         string_agg(format('max(qty) FILTER (WHERE seq = %s) AS %I', seq, 'n' || seq), ', ' ORDER BY seq))
FROM (SELECT DISTINCT seq FROM recipe_dyn) s \gexec
```

第一層 `format` 把每一欄的片段組好（`%I` 會把識別字加上正確的引號，`%s` 是數字），`string_agg` 用逗號接起來，外層 `format` 再組成完整的 `SELECT`。`\gexec` 是 psql 的指令：把查詢結果的每個儲存格當成 SQL 送出執行。組出來的 SQL 是：

```sql
SELECT material, max(qty) FILTER (WHERE seq = 1) AS n1, max(qty) FILTER (WHERE seq = 2) AS n2,
       max(qty) FILTER (WHERE seq = 3) AS n3, max(qty) FILTER (WHERE seq = 4) AS n4,
       max(qty) FILTER (WHERE seq = 5) AS n5
FROM recipe_dyn GROUP BY material ORDER BY material
```

```text
 material |  n1  |  n2  |  n3  |   n4   |   n5
----------+------+------+------+--------+--------
 AC107    | 20.2 | 21.3 | 22.5 | [NULL] | [NULL]
 AF101    | 15.2 | 16.3 | 17.5 | [NULL] | [NULL]
 NP805    |  5.5 |  6.0 |  7.5 | [NULL] | [NULL]
 XY900    |  1.5 |  2.5 |  3.5 |    4.5 |    5.5
```

`crosstab` 也能這樣用：用 `%L` 把來源 SQL 與類別 SQL 當字串帶進去，欄位定義清單用 `%I numeric` 組出來，結果相同。

**引號與注入：**如果欄位名稱來自資料（例如使用者輸入的類別），一定要用 `%I`（識別字）與 `%L`（字串值）。我們用 `a"b` 與 `O'Brien` 兩個奇怪的類別名實測，組出來的是：

```sql
SELECT id, max(v) FILTER (WHERE k = 'a"b') AS "a""b", max(v) FILTER (WHERE k = 'O''Brien') AS "O'Brien" FROM kv GROUP BY id ORDER BY id
```

引號都正確跳脫，結果是 `id 1 → v1, v2；id 2 → v3, NULL`。不用 `%I` 與 `%L` 而自己用 `||` 接字串，就是 SQL 注入的入口。

**這是兩段式流程，不是一條 SQL。**在應用程式裡就是「先查、再組、再執行」；在資料庫裡可以寫成函數用 `EXECUTE`，但函數的回傳型別一樣要固定，所以通常回傳 `refcursor`、`jsonb` 或暫存表。

**欄位數有上限：**資料表最多 1600 欄，`SELECT` 的目標清單最多 1664 項。我們實測：組出 1665 欄的 `SELECT` 得到 `ERROR: target lists can have at most 1664 entries`；建立 1600 欄的表成功，1601 欄是 `ERROR: tables can have at most 1600 columns`。

### 其他選擇：不要多欄，把「橫的」放進一欄

原貼的提問者本來用字串組合成逗號分隔的一欄，因為有小數點又有逗號，不好辨識。更好的做法是用陣列或 JSON：

```sql
SELECT material,
       array_agg(qty ORDER BY seq)            AS qty_array,
       string_agg(qty::text, ',' ORDER BY seq) AS qty_csv,
       jsonb_object_agg(seq, qty ORDER BY seq) AS qty_json
FROM recipe_dyn GROUP BY material ORDER BY material;
```

```text
 material |       qty_array       |       qty_csv       |                      qty_json
----------+-----------------------+---------------------+----------------------------------------------------
 AC107    | {20.2,21.3,22.5}      | 20.2,21.3,22.5      | {"1": 20.2, "2": 21.3, "3": 22.5}
 AF101    | {15.2,16.3,17.5}      | 15.2,16.3,17.5      | {"1": 15.2, "2": 16.3, "3": 17.5}
 NP805    | {5.5,6.0,7.5}         | 5.5,6.0,7.5         | {"1": 5.5, "2": 6.0, "3": 7.5}
 XY900    | {1.5,2.5,3.5,4.5,5.5} | 1.5,2.5,3.5,4.5,5.5 | {"1": 1.5, "2": 2.5, "3": 3.5, "4": 4.5, "5": 5.5}
```

欄位數固定（一欄），不管投幾次都能用。要注意兩件事：

- **陣列沒有「位置」的概念：**AF101 缺了第 2 次投入，陣列是 `{15.2,17.5}`，17.5 變成第 2 個（和 crosstab 1 參數版同樣的移位）；JSON 的 key 會保留：`{"1": 15.2, "3": 17.5}`。
- **`jsonb_object_agg` 遇到重複的 key，後面的蓋掉前面的：**我們用 `('x',1)、('x',2)、('y',3)` 實測，排序是 `ORDER BY v` 時得到 `{"x": 2, "y": 3}`，改成 `ORDER BY v DESC` 就變成 `{"x": 1, "y": 3}`。沒有指定排序，留哪一個就沒有保證。

要從 JSON 取回成欄位（`(j ->> '1')::numeric`）又要寫死 key，所以它的價值是「讓資料庫輸出一個固定形狀的結果，由應用程式去展開」。

![動態欄位：先產生 SQL，再執行](/images/posts/ptt07-pg19-pivot-filter-crosstab/ptt07-dynamic.png)

## 反過來：橫轉直（unpivot）

Excel 匯入的資料常常是「一週一欄」，要轉成「一週一列」才好分析。最簡單的寫法是 `CROSS JOIN LATERAL (VALUES …)`，每一列產生好幾列：

```sql
SELECT w.id, v.meta_name, v.meta_data
FROM wide w CROSS JOIN LATERAL (VALUES ('email', w.email), ('phone', w.phone), ('sex', w.sex)) AS v(meta_name, meta_data)
WHERE v.meta_data IS NOT NULL
ORDER BY w.id, v.meta_name;
```

把前面 4 個人的寬表（D 沒有任何屬性）展開：不加 `WHERE` 是 12 列，包含 NULL；加了 `WHERE v.meta_data IS NOT NULL` 是 7 列，正好等於原本的屬性表：

```text
 id | meta_name |   meta_data
----+-----------+---------------
  1 | email     | a@example.com
  1 | phone     | 0987654321
  1 | sex       | 男
  2 | email     | b@example.com
  2 | sex       | 女
  3 | phone     | 0911111111
  3 | sex       | 女
```

**不想一個個寫欄位名：**用 `jsonb_each_text(to_jsonb(列))`，把整列轉成 JSON 再展開成 key／value，不想展開的欄位用 `-` 扣掉：

```sql
SELECT w.id, e.key AS meta_name, e.value AS meta_data
FROM wide w CROSS JOIN LATERAL jsonb_each_text(to_jsonb(w) - 'id' - 'name') AS e
WHERE e.value IS NOT NULL;
```

結果和 `VALUES` 版相同。差別是：**資料表之後新增一欄，jsonb 版會自動跟上，`VALUES` 版要手動加。**我們新增一個 `fax` 欄並填了一筆：`VALUES` 版仍是 7 列，jsonb 版變成 8 列。多參數的 `unnest(ARRAY['email','phone','sex'], ARRAY[w.email, w.phone, w.sex])` 也可以，結果相同。

**三個要注意的：**

- **型別要一致。** `VALUES` 的同一個欄位只有一種型別。把週時數（整數）與一個文字混在一起，我們得到 `ERROR: invalid input syntax for type bigint: "x"`（沒有標型別的字面值被推成整數）。不同型別的欄位要先 `::text`。jsonb 版一律是文字，要用時再轉型。
- **要不要保留 NULL 的列：**看需求。轉回「屬性表」要濾掉；轉成「每週一列」通常也濾掉（沒有請假就沒有資料）。
- **來回一趟要一致。**我們把「屬性表 → 一人一列 → 屬性表」走了一趟，與原本的差集兩個方向都是 0 列。週時數表（4 欄）轉成每人每週一列也是 7 列，與先聚合出來的長表相同。

## 用 EXCEPT 證明：這些寫法是等價的

下面全部是「兩個方向的差集都是 0 列」（`EXCEPT` 會比對每個欄位，包含 NULL）：

- **屬性表轉一人一列（10 萬人、26.6 萬筆屬性；101 缺 10,000 人、102 缺 14,286 人、103 缺 9,091 人，另有 130 人完全沒有屬性）：**`FILTER`、`CASE`、三次 `LEFT JOIN`、純量子查詢、`crosstab` 2 參數、先 `jsonb_object_agg` 再取值，六種完全一致。
- **1 參數的 `crosstab` 有 21,558 個人不同。**我們另外用「已出現的類別之前有缺類別」這個條件算了一次：恰好是 21,558 人。所以它的錯誤完全可以預期：只缺最後一個類別（或只有第一個類別）的人，值還在正確的欄位；其他人都會移位。（單看「缺 email 或缺電話」是 22,727 人，多出來的是缺後面類別而值仍然在原位的人。）
- **一人一列轉回屬性表（26.6 萬筆）：**`VALUES`、`jsonb_each_text`、多參數 `unnest` 三種，與原本的屬性表完全一致。
- **請假週表（5,000 人、85,007 筆，其中 4,999 筆時數是 NULL，最多到第 5 週）：**`FILTER`、`CASE`、`crosstab` 2 參數、`jsonb_object_agg` 四種完全一致；週表轉回長表兩種寫法與先聚合的長表一致。
- **合計列：**`ROLLUP` 與手寫 `UNION ALL` 完全一致，共 5,001 列；合計列的總計 360,040，等於各員工合計相加（360,040），也等於直接對整張表 `sum`（360,040）。

## 計畫長什麼樣（只看形狀，沒有量時間）

這一節只用 `EXPLAIN (COSTS OFF)` 看形狀，沒有執行、沒有量任何時間，也不下「哪個比較快」的結論。

- **`FILTER` 轉置：**`GroupAggregate` ← `Merge Left Join`，兩邊都是主鍵索引的 `Index Scan`。
- **三次 `LEFT JOIN`：**三層 `Hash Left Join`，屬性表被掃描三次。
- **純量子查詢：**外層 `Seq Scan`，三個 `SubPlan`，每個都是用主鍵索引找（`Index Cond: (id = p.id) AND (meta_id = 101)` 這類條件）。
- **`crosstab`：**`Function Scan on crosstab`（資料庫看不到裡面，沒有辦法最佳化）。
- **`jsonb_object_agg`：**`GroupAggregate` ← `Index Scan`。
- **unpivot：**`VALUES` 版是 `Nested Loop` ← `Seq Scan` ＋ `Values Scan`；`jsonb_each_text` 版是 `Nested Loop` ← `Seq Scan` ＋ `Function Scan`。
- **合計列：**`ROLLUP` 與 `GROUPING SETS` 都是一個 `MixedAggregate`（`Hash Key: employe`、`Group Key: ()`），只有**一次** `Seq Scan`；手寫 `UNION ALL` 是 `Gather` ← `Parallel Append`，`HashAggregate` 與 `Aggregate` 各掃一次表，共兩次。

## 怎麼選？

| 你要的 | 建議寫法 |
|---|---|
| 一人多列轉一人一列 | `max(…) FILTER (WHERE 類別 = …)` ＋ `GROUP BY` ＋ `LEFT JOIN` 人的主檔；轉置前先檢查重複 |
| 要顯示 0 | `coalesce(sum(…) FILTER (…), 0)`，或 `CASE … ELSE 0`；`count(*)` 本來就是 0 |
| 沒有符合的人也要列出 | 條件放 `FILTER`，從主檔 `LEFT JOIN` 出發，不要放 `WHERE` |
| 合計欄與合計列 | 合計欄用 `sum()`；合計列用 `ROLLUP` ＋ `GROUPING()` |
| 用 crosstab | 一律用 2 參數版；欄位定義清單與類別清單要對得起來；來源先檢查重複 |
| 欄位數不固定 | 先查出欄位，用 `format()` 的 `%I`、`%L` 組 SQL；或改用 `array_agg`／`jsonb_object_agg` |
| 橫轉直 | `CROSS JOIN LATERAL (VALUES …)`；欄位會變動就用 `jsonb_each_text(to_jsonb(列))` |

小林最後交了三張報表：一人一列的員工名單、每種原料依序排開的投入量（用 JSON 欄位，由系統展開）、含合計列與合計欄的請假週報。下個月來了新的屬性類別，只要在對照表加一列，SQL 就不用改。

### 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能，也沒有比較速度。EXPLAIN 只用來看計畫形狀。
- 原貼的資料與預期結果已完整重現（屬性表三人、配方九列、請假八列）；缺值、重複屬性、第 5 週、NULL 時數、NULL 員工名，以及 10 萬人與 5,000 人的大表，是為了驗證細節自己設計的，請用你自己的資料再驗證一次。
- 原貼的 email 在網頁上被隱藏，這裡用 `example.com` 代替；配方表原貼沒有排序欄位，是我們補的 `seq`。
- `crosstab` 在 PostgreSQL 19.0（`tablefunc 1.0`）上測試；它是 contrib 擴充，需要先安裝對應套件並 `CREATE EXTENSION`。
- 「一個月的週怎麼算」、「缺時數與沒請假要不要區分」是業務規則，不是 SQL 能替你決定的。

### 延伸閱讀

- 前六篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)、[LEFT JOIN 的條件放 ON 還是 WHERE？](/posts/ptt02-pg19-left-join-on-vs-where/)、[GROUP BY 之後到底拿哪一列？](/posts/ptt03-pg19-group-by-nondeterminism/)、[每個區域業績前兩名，第二名並列怎麼辦？](/posts/ptt04-pg19-top-n-per-group/)、[誰換了部門？用 LAG 看「上一列」](/posts/ptt05-pg19-lag-change-detection/)、[編號斷了幾段？NULL 怎麼往下補？](/posts/ptt06-pg19-gaps-islands-fill-down/)
- PostgreSQL 官方文件：[tablefunc（crosstab）](https://www.postgresql.org/docs/current/tablefunc.html)、[聚合函數與 FILTER](https://www.postgresql.org/docs/current/sql-expressions.html#SYNTAX-AGGREGATES)、[GROUPING SETS、CUBE、ROLLUP](https://www.postgresql.org/docs/current/queries-table-expressions.html#QUERIES-GROUPING-SETS)、[format() 與 %I／%L](https://www.postgresql.org/docs/current/functions-string.html#FUNCTIONS-STRING-FORMAT)、[JSON 函數](https://www.postgresql.org/docs/current/functions-json.html)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
