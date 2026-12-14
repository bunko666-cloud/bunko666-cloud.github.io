---
title: "PTT 真實問題 × PG 19（九）：年底還在職是誰？離職日 1900-01-01、不存在的日期與年資怎麼算"
date: 2026-12-14T12:42:34+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "SQL", "PTT", "日期", "年資", "pg_input_is_valid", "age", "特休"]
description: "離職日填 1900-01-01 代表還在職、文字欄位裡的 20160231、民國年 1050229，這些「假日期」怎麼找、怎麼擋；年資的 age() 要不要加一天、1/31 加一個月是幾號、2/29 到職怎麼算、特休天數怎麼用級距表算。全部在 PostgreSQL 19.0 實測。"
cover:
  image: "/images/posts/ptt09-pg19-fake-dates-seniority/ptt09-hero.png"
  alt: "日期欄位裡的假日期：哨兵日期、不存在的日子、民國年字串"
---

> **PTT 真實問題 × PG 19** 系列第 9 篇。這個系列從 PTT Database 板挑真實的發問，在 PostgreSQL 19.0 上照原樣重現、驗證，再整理成能直接用的寫法。
> 這一篇用了兩篇原文：[撈資料時間設定（年底還在職的員工）](https://www.ptt.cc/bbs/Database/M.1463711711.A.D99.html)、[如何取得員工年資](https://www.ptt.cc/bbs/Database/M.1517194818.A.B6A.html)。
> 前幾篇：[（一）同交易 DELETE 後 INSERT 唯一鍵衝突](/posts/ptt01-pg19-delete-insert-unique-violation/)、[（二）LEFT JOIN 的條件放 ON 還是 WHERE](/posts/ptt02-pg19-left-join-on-vs-where/)、[（三）GROUP BY 的不確定性](/posts/ptt03-pg19-group-by-nondeterminism/)、[（四）每組取前 N 筆](/posts/ptt04-pg19-top-n-per-group/)、[（五）用 LAG 找出變化](/posts/ptt05-pg19-lag-change-detection/)、[（六）連續區段與 NULL 往下填](/posts/ptt06-pg19-gaps-islands-fill-down/)、[（七）行列轉置](/posts/ptt07-pg19-pivot-filter-crosstab/)、[（八）區間重疊與 EXCLUDE](/posts/ptt08-pg19-range-overlap-exclude/)。

## 年底的兩個報表

人資小美在年底要交兩份東西。

第一份是「2013、2014 年 12 月 31 日還在職的員工」。她翻開老系統的員工表，到職日有，離職日也有——但還在職的人，離職日不是空白，而是 **1900-01-01**。她寫了一句 `WHERE 到職日 <= '2013-12-31' AND 離職日 >= '2013-12-31'`，結果算出來的人數少得離譜：所有還在職的人，全被擋在外面了。

第二份是離職證明：到職 2017-02-01、離職 2018-01-31，系統說「11 個月 30 天」，人事說「一年整」。差一天，年資差了一個月。

這兩個問題看起來是兩回事，其實都是**日期欄位裡的「假資料」與「邊界」**：一個是用 1900-01-01 假裝「沒有日期」，一個是「離職當天算不算在職」。這篇把它們一起整理，再加上同一類最常見的假日期——文字欄位裡根本不存在的 `20160231`、民國年 `1050229`——以及年資、特休天數的算法。每個結論都在 PostgreSQL 19.0 實際跑過。

## 先看結論（白話版）

1. **1900-01-01 這種「哨兵日期」是假日期**：它讓 BETWEEN、平均年資、最大最小值全部出錯。最乾淨的做法是改成 NULL，再加一條 CHECK（離職日不能早於到職日）。不能改的舊系統，查詢時用 `nullif(離職日, '1900-01-01')` 統一處理。
2. **「在職」的條件要寫清楚**：到職日 <= 基準日，且（離職日 >= 基準日 或 還在職）。離職當天算在職就用 >=，這一個符號就差一個人。
3. **PG 19 的 ::date 與 to_date 都不會把 2 月 30 日進位成 3 月 2 日**，直接報 22008。但 `to_date` 很寬鬆：會吃掉字串尾巴，空字串變成西元前 1 年 1 月 1 日。要驗證用 `pg_input_is_valid(字串, 'date')`。
4. **民國年字串不能直接 ::date**：`'1050229'`（民國 105 年 2 月 29 日，真的存在）會被擋，`'1040229'`（不存在）卻會變成西元 104 年 2 月 29 日放行。要先 +1911 再驗證。
5. **擋住新的壞資料**：欄位直接用 date 型別最乾淨；一定要留文字，就用 DOMAIN 或 CHECK，並且 `NOT VALID` 先擋新資料、再慢慢清舊資料。
6. **年資的 age() 要看「結束日算不算」**：離職當天也算在職，就要 `age(離職日 + 1, 到職日)`。到職日都在 1 號時，age() 與「到職日加幾個月」完全一致；到職日在其他天，age() 的天數會和「加月份」差 1 天，要先決定規則。
7. **特休天數用級距表算**，月份數用「到職日 + n 個月」；範例級距僅供示範，**不是法律意見**。

![日期欄位裡的假日期：哨兵、不存在的日子、民國年字串](/images/posts/ptt09-pg19-fake-dates-seniority/ptt09-hero.png)

---

## 一、原貼：年底還在職的員工

原貼附的是截圖，我依文字重建：員工表有到職日、離職日，離職日預設 1900-01-01。回覆的人最先問的是「還沒離職的人，離職日到底是 NULL 還是別的值」，另一位給了範圍式「到職日 <= 在職期限 <= 離職日」。這個式子是對的，但它碰到 1900-01-01 就不成立了。

我建了 12 位員工，涵蓋各種邊界（離職日剛好 12/31、12/31 才到職、離職日填 NULL、離職日早於到職日的髒資料）：

```sql
CREATE TABLE emp (id int PRIMARY KEY, name text, hire_date date, leave_date date DEFAULT '1900-01-01');
INSERT INTO emp VALUES
 (1,  '王一',   '2010-03-01', '1900-01-01'),
 (2,  '李二',   '2012-07-15', '2013-12-30'),
 (3,  '張三',   '2011-01-10', '2013-12-31'),
 (4,  '趙四',   '2013-12-31', '1900-01-01'),
 (5,  '錢五',   '2014-01-01', '1900-01-01'),
 (6,  '孫六',   '2009-05-01', '2014-12-31'),
 (7,  '周七',   '2013-06-01', '2014-06-30'),
 (8,  '吳八',   '2014-03-01', '2014-11-30'),
 (9,  '鄭九',   '2008-08-08', '2015-01-01'),
 (10, '馮十',   '2015-01-01', '1900-01-01'),
 (11, '陳十一', '2011-11-11', NULL),
 (12, '褚十二', '2014-05-05', '2014-04-30');
```

正確的寫法，同時處理哨兵與 NULL：

```sql
SELECT d AS as_of, array_agg(id ORDER BY id) AS ids, count(*) AS n
FROM (VALUES (date '2013-12-31'), (date '2014-12-31')) v(d)
JOIN emp ON hire_date <= d
        AND (leave_date >= d OR leave_date = '1900-01-01' OR leave_date IS NULL)
GROUP BY d ORDER BY d;
```

| 基準日 | 在職的 id | 人數 |
|---|---|---|
| 2013-12-31 | 1, 3, 4, 6, 7, 9, 11 | 7 |
| 2014-12-31 | 1, 4, 5, 6, 9, 11 | 6 |

張三在 2013-12-31 離職，算在職（離職當天算）；趙四 2013-12-31 才到職，也算。褚十二的離職日早於到職日，是髒資料，兩天都不在名單內。

### 常見的錯誤寫法

```sql
SELECT d.as_of,
  (SELECT array_agg(id ORDER BY id) FROM emp WHERE hire_date <= d.as_of AND leave_date >= d.as_of) AS only_between,
  (SELECT array_agg(id ORDER BY id) FROM emp WHERE hire_date <= d.as_of
      AND (leave_date > d.as_of OR leave_date = '1900-01-01' OR leave_date IS NULL)) AS strict_gt,
  (SELECT array_agg(id ORDER BY id) FROM emp WHERE hire_date <= d.as_of
      AND (leave_date >= d.as_of OR leave_date = '1900-01-01')) AS forgot_null
FROM (VALUES (date '2013-12-31'), (date '2014-12-31')) d(as_of);
```

| 基準日 | 正確 | 只用 BETWEEN | 離職日用 > | 忘了 NULL |
|---|---|---|---|---|
| 2013-12-31 | 7 人 | {3,6,7,9}（4 人） | {1,4,6,7,9,11}（6 人，漏張三） | {1,3,4,6,7,9}（6 人，漏陳十一） |
| 2014-12-31 | 6 人 | {6,9}（2 人） | {1,4,5,9,11}（5 人，漏孫六） | {1,4,5,6,9}（5 人，漏陳十一） |

「只用 BETWEEN」是最可怕的：所有還在職的人（離職日 1900-01-01）通通消失。

![年底在職判斷：離職日 1900-01-01 要當成還沒離職](/images/posts/ptt09-pg19-fake-dates-seniority/ptt09-service.png)

### 為什麼哨兵日期是「假日期」

1900-01-01 看起來是個日期，所以不會報錯，也不會出現 NULL 的警訊；但它參與的任何運算都是錯的。我另外建了 2 萬人的表（約 40% 還在職，離職日 1900-01-01）：

```sql
CREATE TABLE emp_big AS
SELECT i AS id,
       (date '2005-01-01' + ((i * 37) % 4200))::date AS hire_date,
       CASE WHEN i % 5 IN (0, 1) THEN date '1900-01-01'
            ELSE (date '2005-01-01' + ((i * 37) % 4200) + 1 + ((i * 53) % 2500))::date END AS leave_date
FROM generate_series(1, 20000) AS i;

SELECT round(avg(leave_date - hire_date)) AS avg_days_with_sentinel,
       round(avg(coalesce(nullif(leave_date, '1900-01-01'), date '2016-12-31') - hire_date)) AS avg_days_as_of_2016_end
FROM emp_big;
```

平均在職天數：含哨兵算出 **−15,429 天**（負的），把哨兵當成「到 2016 年底還在職」則是 **1,665 天**。

### 根治：改成 NULL，再用 CHECK 擋住

```sql
CREATE TABLE emp2 AS SELECT * FROM emp WHERE id <> 12;     -- 先去掉髒資料那一列
UPDATE emp2 SET leave_date = NULL WHERE leave_date = '1900-01-01';
ALTER TABLE emp2 ALTER COLUMN leave_date DROP DEFAULT;
ALTER TABLE emp2 ADD CONSTRAINT emp2_leave_after_hire CHECK (leave_date IS NULL OR leave_date >= hire_date);

SELECT d AS as_of, array_agg(id ORDER BY id) AS ids
FROM (VALUES (date '2013-12-31'), (date '2014-12-31')) v(d)
JOIN emp2 ON hire_date <= d AND (leave_date IS NULL OR leave_date >= d)
GROUP BY d ORDER BY d;
```

結果與前面完全相同（7 人、6 人）。之後想再寫入 1900-01-01，或離職日早於到職日，都會被 CHECK 擋下：

```sql
-- 預期會出錯（23514）
INSERT INTO emp2 VALUES (14, '新人', '2015-05-05', '1900-01-01');
```

### 不能改欄位時：NULLIF 與範圍型別

```sql
-- 統一在查詢裡把哨兵轉成「無限遠」
SELECT id FROM emp
WHERE hire_date <= date '2014-12-31'
  AND coalesce(nullif(leave_date, '1900-01-01'), 'infinity') >= date '2014-12-31'
ORDER BY id;
```

用[上一篇](/posts/ptt08-pg19-range-overlap-exclude/)的範圍型別也可以：`daterange(hire_date, nullif(leave_date, '1900-01-01'), '[]') @> 基準日`。但離職日早於到職日的髒資料，會讓 `daterange` 直接報 22000，這其實是好事——它逼你先清資料：

```sql
-- 預期會出錯（22000：range lower bound must be less than or equal to range upper bound）
SELECT id FROM emp WHERE daterange(hire_date, nullif(leave_date, '1900-01-01'), '[]') @> date '2013-12-31';
```

### 大表的互相驗證

2005–2016 每個年底的在職人數，用四種寫法算（哨兵版、NULLIF 版、daterange 版、先改成 NULL 的版本），互相 EXCEPT：

```sql
CREATE TEMP TABLE yend AS SELECT make_date(y, 12, 31) AS d FROM generate_series(2005, 2016) y;
CREATE TABLE emp_big2 AS SELECT id, hire_date, nullif(leave_date, '1900-01-01') AS leave_date FROM emp_big;

CREATE TEMP TABLE m1 AS SELECT y.d, e.id FROM yend y JOIN emp_big e
  ON e.hire_date <= y.d AND (e.leave_date >= y.d OR e.leave_date = '1900-01-01');
CREATE TEMP TABLE m2 AS SELECT y.d, e.id FROM yend y JOIN emp_big e
  ON e.hire_date <= y.d AND coalesce(nullif(e.leave_date, '1900-01-01'), 'infinity') >= y.d;
CREATE TEMP TABLE m3 AS SELECT y.d, e.id FROM yend y JOIN emp_big e
  ON daterange(e.hire_date, nullif(e.leave_date, '1900-01-01'), '[]') @> y.d;
CREATE TEMP TABLE m4 AS SELECT y.d, e.id FROM yend y JOIN emp_big2 e
  ON e.hire_date <= y.d AND (e.leave_date IS NULL OR e.leave_date >= y.d);
CREATE TEMP TABLE w1 AS SELECT y.d, e.id FROM yend y JOIN emp_big e
  ON e.hire_date <= y.d AND e.leave_date >= y.d;

SELECT (SELECT count(*) FROM (SELECT * FROM m1 EXCEPT SELECT * FROM m2) x) AS m1_minus_m2,
       (SELECT count(*) FROM (SELECT * FROM m2 EXCEPT SELECT * FROM m1) x) AS m2_minus_m1,
       (SELECT count(*) FROM (SELECT * FROM m1 EXCEPT SELECT * FROM m3) x) AS m1_minus_m3,
       (SELECT count(*) FROM (SELECT * FROM m3 EXCEPT SELECT * FROM m1) x) AS m3_minus_m1,
       (SELECT count(*) FROM (SELECT * FROM m1 EXCEPT SELECT * FROM m4) x) AS m1_minus_m4,
       (SELECT count(*) FROM (SELECT * FROM m4 EXCEPT SELECT * FROM m1) x) AS m4_minus_m1,
       (SELECT count(*) FROM (SELECT * FROM m1 EXCEPT SELECT * FROM w1) x) AS m1_minus_only_between;

SELECT extract(year FROM d)::int AS year_end,
       (SELECT count(*) FROM m1 WHERE m1.d = y.d) AS correct,
       (SELECT count(*) FROM w1 WHERE w1.d = y.d) AS only_between
FROM yend y WHERE extract(year FROM d) IN (2013, 2014) ORDER BY 1;
```

四種寫法互相 EXCEPT 全部是 **0**；與「只用 BETWEEN」相比，正確版多出 **53,953** 個（年底，人）組合——全是被哨兵吃掉的在職者。2013 年底正確是 9,809 人，只用 BETWEEN 只算出 3,546 人。

---

## 二、文字與整數欄位裡的假日期

老系統常把日期存成文字（`'20160231'`）或整數（`20160231`），沒有任何東西擋住不存在的日子。先看 PG 19.0 對這些字串怎麼反應。為了一次看很多筆，我寫了個小工具函數，把運算式當字串執行，回傳結果或錯誤碼：

```sql
CREATE FUNCTION try(expr text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE r text;
BEGIN
  EXECUTE 'SELECT (' || expr || ')::text' INTO r;
  RETURN coalesce(r, '[NULL]');
EXCEPTION WHEN others THEN
  RETURN 'ERR ' || SQLSTATE || ' ' || SQLERRM;
END $$;

SELECT expr, try(expr) AS result FROM (VALUES
 ($$'20160229'::date$$), ($$'20160230'::date$$), ($$'2016-02-30'::date$$), ($$'2016/2/30'::date$$), ($$'2016/2/29'::date$$),
 ($$'19000229'::date$$), ($$'20000229'::date$$), ($$'2016-13-01'::date$$), ($$'2016-2-9'::date$$), ($$'2016.02.28'::date$$),
 ($$' 20160228 '::date$$), ($$''::date$$), ($$'00000000'::date$$), ($$'2016-02-28junk'::date$$)
) v(expr) ORDER BY 1;
```

| 輸入 | PG 19.0 結果 |
|---|---|
| `'20160229'` | 2016-02-29 |
| `'20160230'` | 22008 date/time field value out of range |
| `'2016-02-30'` | 22008 |
| `'2016/2/30'` | 22008 |
| `'2016/2/29'` | 2016-02-29 |
| `'19000229'` | 22008（1900 不是閏年） |
| `'20000229'` | 2000-02-29（2000 是閏年） |
| `'2016-13-01'` | 22008 |
| `'2016-2-9'` | 2016-02-09 |
| `'2016.02.28'`、`' 20160228 '` | 2016-02-28（點分隔、前後空白都可以） |
| `''` | 22007 invalid input syntax for type date |
| `'00000000'` | 22008 |
| `'2016-02-28junk'` | 22007 |

重點：**PG 19 的 ::date 不會把 2 月 30 日往後推成 3 月 2 日，而是直接報錯**。有的資料庫會「體貼」地進位，這裡不會。

### to_date 與 make_date

```sql
SELECT expr, try(expr) AS result FROM (VALUES
 ($$to_date('2016-02-30','YYYY-MM-DD')$$), ($$to_date('20160231','YYYYMMDD')$$), ($$to_date('1900-02-29','YYYY-MM-DD')$$),
 ($$to_date('2016-02-3','YYYY-MM-DD')$$), ($$to_date('2016-02-28junk','YYYY-MM-DD')$$), ($$to_date('20160228 99','YYYYMMDD')$$),
 ($$to_date('201602','YYYYMMDD')$$), ($$to_date('2016-02-00','YYYY-MM-DD')$$), ($$to_date('','YYYYMMDD')$$), ($$to_date('00000000','YYYYMMDD')$$),
 ($$make_date(2016,2,29)$$), ($$make_date(2016,2,30)$$), ($$make_date(1900,2,29)$$), ($$make_date(2000,2,29)$$), ($$make_date(0,1,1)$$)
) v(expr) ORDER BY 1;
```

| 輸入 | 結果 |
|---|---|
| `to_date('2016-02-30','YYYY-MM-DD')`、`to_date('20160231','YYYYMMDD')`、`to_date('1900-02-29', …)` | **都是 22008 錯誤**（沒有進位） |
| `to_date('2016-02-3','YYYY-MM-DD')` | 2016-02-**03**（少一位數，被當成 3 日） |
| `to_date('2016-02-28junk','YYYY-MM-DD')`、`to_date('20160228 99','YYYYMMDD')` | 2016-02-28（**尾巴被吃掉**） |
| `to_date('201602','YYYYMMDD')` | 2016-02-**01**（缺的日被補成 1） |
| `to_date('2016-02-00','YYYY-MM-DD')` | 2016-02-**01**（0 日被當成 1 日） |
| `to_date('','YYYYMMDD')`、`to_date('00000000','YYYYMMDD')` | **0001-01-01 BC**（空字串與全 0 變成西元前 1 年） |
| `make_date(2016,2,29)`、`make_date(2000,2,29)` | 2016-02-29、2000-02-29 |
| `make_date(2016,2,30)`、`make_date(1900,2,29)`、`make_date(0,1,1)` | 22008 date field value out of range（沒有西元 0 年） |

**to_date 的寬鬆才是真正的陷阱**：不存在的日子它會擋，但空字串、全 0、缺位數、尾巴多餘的字它都放行，而且給你一個看起來合理的日期。拿它當「驗證」會漏掉很多壞資料。

### 找出壞資料：pg_input_is_valid 與 pg_input_error_info

PG 16 之後有兩個專門做這件事的函數，**不用寫例外處理**，在 19.0 上都可用：

```sql
SELECT s, pg_input_is_valid(s, 'date') AS valid,
       (pg_input_error_info(s, 'date')).sql_error_code AS code,
       (pg_input_error_info(s, 'date')).message AS message
FROM (VALUES ('20160229'), ('20160231'), ('2016-02-30'), ('2016/2/30'), ('19000229'),
             ('1050229'), ('2016-13-01'), (''), ('abc'), ('today'), ('infinity'), ('20160228junk')) v(s)
ORDER BY s;
```

結果：`20160229` 有效；`20160231`、`2016-02-30`、`2016/2/30`、`19000229`、`1050229`、`2016-13-01` 是 22008；空字串、`abc`、`20160228junk` 是 22007。要特別注意：`today`、`infinity` 這兩個**特殊字串也算有效日期**——如果欄位不該出現它們，要另外用格式（例如 8 位數字的正規表示式）擋。

### 一個驗證函數，四種寫法

我把「8 位數字、而且是真的存在的日子」寫成四種版本，對 1850–2150 年的每一個 `YYYYMMDD` 字串（月 0–13、日 0–32，加上幾個怪字串，共 13 萬多筆）互相比對：

```sql
CREATE FUNCTION ymd8_pg(s text) RETURNS bool LANGUAGE sql IMMUTABLE AS $$
  SELECT s ~ '^[0-9]{8}$' AND pg_input_is_valid(s, 'date') $$;

CREATE FUNCTION ymd8_exc(s text) RETURNS bool LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF s !~ '^[0-9]{8}$' THEN RETURN false; END IF;
  PERFORM make_date(substr(s,1,4)::int, substr(s,5,2)::int, substr(s,7,2)::int);
  RETURN true;
EXCEPTION WHEN others THEN RETURN false;
END $$;

CREATE FUNCTION ymd8_arith(s text) RETURNS bool LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN s !~ '^[0-9]{8}$' THEN false
    ELSE substr(s,1,4)::int >= 1 AND substr(s,5,2)::int BETWEEN 1 AND 12
     AND substr(s,7,2)::int BETWEEN 1 AND
         CASE substr(s,5,2)::int WHEN 2 THEN 28 + ((substr(s,1,4)::int % 4 = 0 AND substr(s,1,4)::int % 100 <> 0) OR substr(s,1,4)::int % 400 = 0)::int
              WHEN 4 THEN 30 WHEN 6 THEN 30 WHEN 9 THEN 30 WHEN 11 THEN 30 ELSE 31 END END $$;

CREATE FUNCTION ymd8_roundtrip(s text) RETURNS bool LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  RETURN to_char(to_date(s, 'YYYYMMDD'), 'YYYYMMDD') = s;      -- to_date 很寬鬆，所以要轉回字串比對
EXCEPTION WHEN others THEN RETURN false;
END $$;

CREATE TEMP TABLE all8 AS
SELECT lpad(y::text, 4, '0') || lpad(m::text, 2, '0') || lpad(d::text, 2, '0') AS s
FROM generate_series(1850, 2150) y, generate_series(0, 13) m, generate_series(0, 32) d;
INSERT INTO all8 VALUES (''), ('20160228x'), ('00000000'), ('99999999');

CREATE TEMP TABLE v_pg AS SELECT s FROM all8 WHERE ymd8_pg(s);
CREATE TEMP TABLE v_exc AS SELECT s FROM all8 WHERE ymd8_exc(s);
CREATE TEMP TABLE v_ar AS SELECT s FROM all8 WHERE ymd8_arith(s);
CREATE TEMP TABLE v_rt AS SELECT s FROM all8 WHERE ymd8_roundtrip(s);

SELECT (SELECT count(*) FROM all8) AS strings, (SELECT count(*) FROM v_pg) AS valid_pg, (SELECT count(*) FROM v_exc) AS valid_exc,
       (SELECT count(*) FROM v_ar) AS valid_arith, (SELECT count(*) FROM v_rt) AS valid_roundtrip,
       (SELECT count(*) FROM (SELECT s FROM v_pg EXCEPT SELECT s FROM v_exc) x) + (SELECT count(*) FROM (SELECT s FROM v_exc EXCEPT SELECT s FROM v_pg) x) AS pg_vs_exc,
       (SELECT count(*) FROM (SELECT s FROM v_pg EXCEPT SELECT s FROM v_ar) x) + (SELECT count(*) FROM (SELECT s FROM v_ar EXCEPT SELECT s FROM v_pg) x) AS pg_vs_arith,
       (SELECT count(*) FROM (SELECT s FROM v_pg EXCEPT SELECT s FROM v_rt) x) + (SELECT count(*) FROM (SELECT s FROM v_rt EXCEPT SELECT s FROM v_pg) x) AS pg_vs_roundtrip;
```

13 萬多個字串裡，四種寫法都判定 **109,938** 個有效，互相的差異全是 0。建議用最簡單的 `pg_input_is_valid` 版本（再加一個格式正規表示式）；純算術版的好處是**不丟例外**，要極大量檢查時有用；`to_date` 版必須「轉回字串比對」才可靠。

### 整數日期

整數 `20160231` 先補成 8 位字串再驗證即可：`pg_input_is_valid(lpad(d::text, 8, '0'), 'date')`。**不要**直接把整數轉成日期或用 `make_date(d/10000, d/100%100, d%100)` 而不檢查——遇到壞資料會直接報錯，中斷整個查詢。

### 擋住新資料、整理舊資料

**最乾淨的做法是欄位改成 date 型別**。但舊系統不能馬上改時，先用 DOMAIN 或 CHECK 擋住新的壞資料：

```sql
CREATE DOMAIN ymd8 AS text CHECK (VALUE ~ '^[0-9]{8}$' AND pg_input_is_valid(VALUE, 'date'));
CREATE TABLE t_dom (id int, d ymd8);
INSERT INTO t_dom VALUES (1, '20160229');
```

```sql
-- 預期會出錯（23514：value for domain ymd8 violates check constraint）
INSERT INTO t_dom VALUES (2, '20160231');
```

已經有壞資料的表，先用 `NOT VALID` 只擋新資料，等清完舊資料再 `VALIDATE`：

```sql
CREATE TABLE raw_txt (id int PRIMARY KEY, d text);
INSERT INTO raw_txt VALUES (1, '20160228'), (2, '20160229'), (3, '20160230'), (4, '20160231'), (5, '20170229'), (6, '19000229'), (7, '20000229'), (8, '21000229'),
 (9, '20160431'), (10, '20161301'), (11, '20160100'), (12, '00000000'), (13, '99999999'), (14, ''), (15, '2016/2/30'), (16, '2016/2/9');
ALTER TABLE raw_txt ADD CONSTRAINT raw_txt_ymd8 CHECK (d ~ '^[0-9]{8}$' AND pg_input_is_valid(d, 'date')) NOT VALID;
```

```sql
-- 預期會出錯（23514：新資料被擋）
INSERT INTO raw_txt VALUES (99, '20160231');
```

```sql
-- 預期會出錯（23514：舊資料還有壞的，VALIDATE 失敗）
ALTER TABLE raw_txt VALIDATE CONSTRAINT raw_txt_ymd8;
```

直接把文字欄位改成 date 型別，會在第一筆壞資料就失敗（22008，指出第一個壞值 `20160230`）。正確做法是**先把壞資料隔離到另一張表，再轉型**：

```sql
CREATE TABLE raw_bad AS
SELECT id, d, (pg_input_error_info(d, 'date')).message AS why
FROM raw_txt WHERE NOT (d ~ '^[0-9]{8}$' AND pg_input_is_valid(d, 'date'));
SELECT count(*) AS bad_rows FROM raw_bad;

CREATE TABLE raw_conv AS
SELECT id, CASE WHEN d ~ '^[0-9]{8}$' AND pg_input_is_valid(d, 'date') THEN to_date(d, 'YYYYMMDD') END AS d FROM raw_txt;
SELECT count(*) AS rows_kept, count(d) AS dates_ok, count(*) FILTER (WHERE d IS NULL) AS nulls FROM raw_conv;
```

16 筆裡 13 筆被隔離（`2016/2/9` 是真的日期，只是不是 8 位格式，要另外正規化），轉型後留下 3 筆有效日期；被隔離的資料連同錯誤原因留在另一張表，可以交給人處理。

---

## 三、民國年字串

台灣的系統常存民國年字串，例如 `'1050229'`（民國 105 年 2 月 29 日 = 2016-02-29）。**不要直接 ::date**：

| 輸入 | ::date 的結果 | 真正的意思 |
|---|---|---|
| `'1050229'` | 22008 錯誤 | 民國 105/02/29 = 2016-02-29（**存在**，卻被擋） |
| `'1040229'` | 0104-02-29 | 民國 104/02/29 = 2015-02-29（**不存在**，卻放行） |
| `'990101'` | 1999-01-01 | 民國 99/01/01 = 2010-01-01（**差 11 年**） |
| `'0990101'` | 0099-01-01 | 民國 99/01/01 = 2010-01-01 |

原因：PG 把 7 位數字當成「年（可能不足 4 位）月日」，把 6 位數字當成 YYMMDD。所以民國字串被當成西元解讀，閏年規則也錯（西元 104 年是閏年，2015 年不是）。同一組 `pg_input_is_valid` 在這裡會給出**相反的結論**：民國 104/02/29 被判定有效，民國 105/02/29 被判定無效。

純 SQL 的轉換：年份 +1911，再驗證；民國元年是 1912，所以年份必須 >= 1：

```sql
CREATE FUNCTION roc_to_date(s text) RETURNS date LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE m text[]; iso text;
BEGIN
  m := regexp_match(btrim(s), '^([0-9]{1,3})[-/.]?([0-9]{2})[-/.]?([0-9]{2})$');
  IF m IS NULL OR m[1]::int < 1 THEN RETURN NULL; END IF;       -- 民國元年 = 1912
  iso := format('%s-%s-%s', m[1]::int + 1911, m[2], m[3]);
  IF NOT pg_input_is_valid(iso, 'date') THEN RETURN NULL; END IF;
  RETURN iso::date;
END $$;

SELECT s, roc_to_date(s) AS roc_date FROM (VALUES
 ('1050229'), ('1040229'), ('990101'), ('0990101'), ('1010229'), ('0890229'), ('1890229'), ('0010101'), ('0000101'),
 ('105/02/29'), ('105.02.29'), ('105-02-30'), ('1050431'), ('')) v(s);

-- 民國 1–200 年的每個月日，與「改成西元年再用算術驗證」互相比對
CREATE TEMP TABLE roc_all AS
SELECT lpad(y::text, 3, '0') || lpad(m::text, 2, '0') || lpad(d::text, 2, '0') AS s
FROM generate_series(1, 200) y, generate_series(1, 12) m, generate_series(1, 31) d;
SELECT count(*) AS roc_strings, count(roc_to_date(s)) AS valid FROM roc_all;
SELECT (SELECT count(*) FROM (SELECT s FROM roc_all WHERE roc_to_date(s) IS NOT NULL
          EXCEPT SELECT s FROM roc_all WHERE ymd8_arith(lpad((substr(s,1,3)::int + 1911)::text, 4, '0') || substr(s,4,4))) x) AS roc_not_ad,
       (SELECT count(*) FROM (SELECT s FROM roc_all WHERE ymd8_arith(lpad((substr(s,1,3)::int + 1911)::text, 4, '0') || substr(s,4,4))
          EXCEPT SELECT s FROM roc_all WHERE roc_to_date(s) IS NOT NULL) x) AS ad_not_roc;
```

| 輸入 | 結果 | 說明 |
|---|---|---|
| `1050229` | 2016-02-29 | 民國 105 年是閏年 |
| `1040229` | NULL | 2015 年不是閏年 |
| `990101`、`0990101` | 2010-01-01 | 6 位與 7 位都能處理 |
| `1010229` | 2012-02-29 | 民國 101 年 = 2012 |
| `0890229` | 2000-02-29 | 民國 89 年 = 2000，閏年 |
| `1890229` | NULL | 民國 189 年 = 2100，不是閏年 |
| `0010101` | 1912-01-01 | 民國元年 |
| `0000101`、空字串 | NULL | 民國 0 年不存在 |
| `105/02/29`、`105.02.29` | 2016-02-29 | 斜線、點分隔也可 |
| `105-02-30`、`1050431` | NULL | 日期不存在 |

我把民國 1–200 年的每個月（1–12）日（1–31）共 74,400 個字串都跑過：73,049 個轉得出日期，而且和「改成西元年再用算術驗證」的結果互相 EXCEPT 都是 0。

民國年數字轉成中文（「一百零五年」）是另一回事，可以看[這篇用 icu_ext 的做法](/posts/pg19-icu-ext-roc-era-chinese-numerals/)；這裡只用純 SQL 做日期轉換。

## 四、閏年：1900 不是、2000 是

```sql
SELECT y, make_date(y, 3, 1) - make_date(y, 2, 1) AS feb_days, (y % 4 = 0 AND y % 100 <> 0) OR y % 400 = 0 AS formula
FROM generate_series(1896, 1904) y ORDER BY y;

SELECT (SELECT count(*) FROM (SELECT y FROM generate_series(1, 3000) y WHERE make_date(y,3,1) - make_date(y,2,1) = 29
                              EXCEPT SELECT y FROM generate_series(1, 3000) y WHERE (y % 4 = 0 AND y % 100 <> 0) OR y % 400 = 0) x) AS cal_minus_formula,
       (SELECT count(*) FROM (SELECT y FROM generate_series(1, 3000) y WHERE (y % 4 = 0 AND y % 100 <> 0) OR y % 400 = 0
                              EXCEPT SELECT y FROM generate_series(1, 3000) y WHERE make_date(y,3,1) - make_date(y,2,1) = 29) x) AS formula_minus_cal;

SELECT date '1900-02-28' + 1 AS d1900, date '2000-02-28' + 1 AS d2000, date '2100-02-28' + 1 AS d2100;
```

1896–1904 年的二月天數：1896 是 29 天、1897–1903 都是 28 天（包含 **1900**）、1904 是 29 天。`1900-02-28 + 1` 是 **1900-03-01**，`2000-02-28 + 1` 是 **2000-02-29**，`2100-02-28 + 1` 是 2100-03-01。1–3000 年之間，用日曆實測的閏年與公式 `(y%4=0 AND y%100<>0) OR y%400=0` 互相 EXCEPT 是 0，共 727 個閏年。

## 五、時區：只留一個短提醒

日期型別（`date`）沒有時區，**生日、到職日這類「某一天」就用 date**。用 `timestamptz` 存的話，換一個連線時區，同一個瞬間會變成不同的一天：

```sql
CREATE TEMP TABLE bad (hired timestamptz);
SET LOCAL timezone = 'Asia/Taipei';
INSERT INTO bad VALUES ('2016-03-01 00:00:00+08');
SET LOCAL timezone = 'UTC';
SELECT hired::date AS seen_from_utc FROM bad;
SET LOCAL timezone = 'Asia/Taipei';
SELECT hired::date AS seen_from_taipei FROM bad;
SET LOCAL timezone = 'America/New_York';
SELECT timestamptz '2026-03-07 12:00:00-05' + interval '1 day' AS plus_1_day, timestamptz '2026-03-07 12:00:00-05' + interval '24 hours' AS plus_24_hours;
```

同一筆資料，UTC 連線看到 **2016-02-29**，臺北連線看到 **2016-03-01**。另外在有夏令時間的時區（上例用紐約），加 `interval '1 day'` 得到隔天同一時刻（2026-03-08 12:00，-04），加 `interval '24 hours'` 得到 13:00——「一天」與「24 小時」不同。

---

## 六、原貼：員工年資

第二篇原文：到職日 2017-02-01、離職日 2018-01-31，要算成「一年○個月○天」；另一組到職 2017-02-01、離職 2020-04-01，答案是「三年二個月一天」。回覆確認了「到職日都是 1 號」。

從這兩個預期答案可以反推規則：**離職當天也算在職**（結束日含）。2017-02-01 到 2018-01-31，含頭含尾就是整整一年；2017-02-01 到 2020-04-01，滿 3 年 2 個月之後再多一天（4 月 1 日），所以是 1 天。

```sql
CREATE TEMP TABLE poster (hire date, leave date);
INSERT INTO poster VALUES ('2017-02-01', '2018-01-31'), ('2017-02-01', '2020-04-01');

SELECT hire, leave,
       age(leave, hire) AS age_exclusive,
       age(leave + 1, hire) AS age_inclusive,
       leave - hire AS days_exclusive, leave - hire + 1 AS days_inclusive,
       (extract(year FROM leave) - extract(year FROM hire)) * 12 + extract(month FROM leave) - extract(month FROM hire) AS month_boundary_diff
FROM poster;
```

| 到職 | 離職 | `age(離職, 到職)` | `age(離職 + 1, 到職)` | 日數（不含／含） | 月份邊界相減 |
|---|---|---|---|---|---|
| 2017-02-01 | 2018-01-31 | 11 mons 30 days | **1 year** | 364／365 | 11 |
| 2017-02-01 | 2020-04-01 | 3 years 2 mons | **3 years 2 mons 1 day** | 1155／1156 | 38 |

不加一天的話，第一組是「11 個月 30 天」——正是離職證明差一個月的來源。包成函數：

```sql
CREATE FUNCTION seniority(hire date, asof date, OUT yy int, OUT mm int, OUT dd int) LANGUAGE sql IMMUTABLE AS $$
  SELECT extract(year FROM a)::int, extract(month FROM a)::int, extract(day FROM a)::int
  FROM (SELECT age(asof + 1, hire) AS a) t $$;

SELECT hire, leave, s.yy || ' 年 ' || s.mm || ' 月 ' || s.dd || ' 天' AS seniority
FROM poster, LATERAL seniority(hire, leave) s;
```

結果：**1 年 0 月 0 天**、**3 年 2 月 1 天**，與原貼的預期完全一致。

![原貼的兩組年資，以及月底與 age() 的細節](/images/posts/ptt09-pg19-fake-dates-seniority/ptt09-seniority.png)

### age()、date 相減、date_part 的差別

- `date - date` 回傳**整數天數**；`timestamp - timestamp` 回傳 interval，只有「天」和時間，沒有年月。
- `extract(month FROM age(…))` 只是「月」這個欄位（0–11），不是總月數；總月數是 `extract(year …) * 12 + extract(month …)`。第一組資料（含結束日）：月欄位 0、總月數 12；第二組：月欄位 2、總月數 38。
- `extract(day FROM (date - date))` 會報 42883（整數沒有 day 欄位）。
- 把天數除以 365 或 365.25 來估年資不可靠：在後面 34,038 組比對裡，除以 365 有 60 組錯、除以 365.25 有 306 組錯、天數除以 30 當月數有 9,548 組錯、月份邊界相減有 16,531 組錯。

### justify_interval：把 30 天當一個月

`justify_interval` 把 30 天當一個月、12 個月當一年，**和日曆無關**：

```sql
SELECT justify_days(interval '400 days') AS days_400, justify_interval(interval '400 days') AS j400,
       age(date '2017-02-04', date '2016-01-01') AS real_400_days,
       justify_hours(interval '36 hours') AS h36, justify_interval(interval '1 month 40 days') AS m1d40,
       justify_interval(timestamp '2018-01-31' - timestamp '2017-02-01') AS justified_364_days;
```

400 天 → `1 year 1 mon 10 days`，但 2016-01-01 過 400 天（2017-02-04）真正的年資是 `1 year 1 mon 3 days`；364 天 → `1 year 4 days`（比實際的 11 個月多）。**算年資不要用 justify_interval**，它適合「工時、工期」這種不在乎日曆的場合。

## 七、月底：1/31 加一個月

```sql
SELECT date '2017-01-31' + interval '1 month' AS m1,
       date '2017-01-31' + interval '2 months' AS m2,
       (date '2017-01-31' + interval '1 month') + interval '1 month' AS stepwise_m2,
       date '2016-01-31' + interval '1 month' AS leap_m1,
       date '2017-03-31' - interval '1 month' AS minus_m1;

SELECT n, (date '2017-01-31' + n * interval '1 month')::date AS from_start, g::date AS series_stepwise
FROM generate_series(0, 5) n
JOIN LATERAL (SELECT row_number() OVER () - 1 AS i, g
              FROM generate_series(timestamp '2017-01-31', timestamp '2017-06-30', interval '1 month') g) s ON s.i = n
ORDER BY n;
```

| 運算式 | 結果 |
|---|---|
| 1/31 + 1 個月 | 2017-02-28（沒有 2/31，取月底） |
| 1/31 + 2 個月（一次加） | 2017-03-31 |
| (1/31 + 1 個月) + 1 個月 | **2017-03-28**（先落到 28 號，再加就停在 28） |
| 2016-01-31 + 1 個月 | 2016-02-29 |
| 2017-03-31 − 1 個月 | 2017-02-28 |

`generate_series(起, 迄, interval '1 month')` 是**逐次累加**：從 1/31 開始會得到 1/31、2/28、3/28、4/28、5/28、6/28，一旦落到 28 就回不去 31。要「每個月的月底」請用 `起 + n * interval '1 month'`（從起點一次加 n 個月）：1/31、2/28、3/31、4/30、5/31、6/30。

### age() 與「加月份」，到底一不一致？

```sql
CREATE FUNCTION months_series(hire date, endx date) RETURNS int LANGUAGE sql IMMUTABLE AS $$
  SELECT max(n)::int FROM generate_series(0, 60) n WHERE (hire + n * interval '1 month')::date <= endx $$;

CREATE TEMP TABLE pairs AS
SELECT h::date AS hire, (h::date + k) AS endx
FROM generate_series(date '2016-01-01', date '2016-12-31', interval '1 day') h, generate_series(1, 1200, 13) k;

CREATE TEMP TABLE cmp AS
SELECT hire, endx,
       extract(year FROM age(endx, hire))::int * 12 + extract(month FROM age(endx, hire))::int AS months_age,
       months_series(hire, endx) AS months_series,
       extract(day FROM age(endx, hire))::int AS days_age,
       endx - (hire + months_series(hire, endx) * interval '1 month')::date AS days_series
FROM pairs;

SELECT count(*) AS total_pairs,
       count(*) FILTER (WHERE months_age <> months_series) AS months_differ,
       count(*) FILTER (WHERE days_age <> days_series) AS days_differ,
       count(*) FILTER (WHERE extract(day FROM hire) = 1 AND (months_age <> months_series OR days_age <> days_series)) AS differ_when_hire_on_1st,
       count(*) FILTER (WHERE extract(day FROM hire) <= 28 AND (months_age <> months_series OR days_age <> days_series)) AS differ_when_hire_day_le_28,
       count(*) FILTER (WHERE (hire + months_age * interval '1 month' + days_age * interval '1 day')::date <> endx) AS age_not_roundtrip,
       count(*) FILTER (WHERE (hire + months_series * interval '1 month' + days_series * interval '1 day')::date <> endx) AS series_not_roundtrip
FROM cmp;

-- 一個具體的例子
SELECT hire, endx, age(endx, hire) AS age_, months_series, days_series,
       (hire + months_age * interval '1 month' + days_age * interval '1 day')::date AS back_from_age
FROM cmp WHERE hire = date '2016-01-02' AND endx = date '2017-10-01';

-- 概算寫法的錯誤組數
SELECT count(*) FILTER (WHERE floor((endx - hire) / 365.0) <> extract(year FROM age(endx, hire))) AS div365_wrong,
       count(*) FILTER (WHERE floor((endx - hire) / 365.25) <> extract(year FROM age(endx, hire))) AS div36525_wrong,
       count(*) FILTER (WHERE floor((endx - hire) / 30.0) <> months_age) AS div30_months_wrong,
       count(*) FILTER (WHERE ((extract(year FROM endx) - extract(year FROM hire)) * 12 + extract(month FROM endx) - extract(month FROM hire)) <> months_age) AS boundary_months_wrong
FROM cmp;
```

我取 2016 年每一天當到職日（366 天）、各配 93 個不同的結束日，共 **34,038** 組，比對 `age()` 與「最大的整月數 n 使得 到職 + n 個月 <= 結束日，再數剩下的天」：

| 項目 | 組數 |
|---|---|
| 總組數 | 34,038 |
| 月數不同 | 17（全部是到職日 29、30、31 號） |
| 天數不同 | 8,432 |
| 到職日是 1 號時有差異 | **0** |
| 到職日在 28 號以前、仍有差異 | 7,414（月數相同，只是天數差 1） |
| age() 的結果無法用「到職 + 月 + 天」還原 | **8,418**（約 25%） |
| 「加月份」版無法還原 | 0 |

例子：到職 2016-01-02、結束 2017-10-01，`age()` 給 20 個月又 **30** 天，但 2016-01-02 + 20 個月 = 2017-09-02，到 10-01 只有 **29** 天；用 age() 的結果加回去會多出一天（2017-10-02）。從數字推測，age() 借天數時用的是「較早那個月」的天數（一月 31 天）。

結論：**到職日都在 1 號，兩種算法完全一樣**（原貼就是這個情形，所以 `age(離職日 + 1, 到職日)` 安全）；到職日在其他天，必須事先決定規則並寫進文件，不要假設 age() 的天數與「加月份」一致。

### 2/29 到職

```sql
SELECT asof, age(asof, date '2016-02-29') AS age_,
       date '2016-02-29' + interval '1 year' AS anniv_1y, date '2016-02-29' + interval '4 years' AS anniv_4y
FROM (VALUES (date '2017-02-27'), (date '2017-02-28'), (date '2017-03-01'), (date '2020-02-28'), (date '2020-02-29'), (date '2020-03-01')) v(asof)
ORDER BY asof;
```

| 基準日 | age(基準日, 2016-02-29) |
|---|---|
| 2017-02-27 | 11 mons 27 days |
| 2017-02-28 | 11 mons 28 days |
| 2017-03-01 | **1 year 1 day** |
| 2020-02-28 | 3 years 11 mons 28 days |
| 2020-02-29 | 4 years |
| 2020-03-01 | 4 years 1 day |

2016-02-29 + 1 年 = **2017-02-28**，+ 4 年 = 2020-02-29。也就是說 `+ interval` 把週年日定在 2/28，但 `age()` 要到 **3/1** 才算滿一年（2/28 還是 11 個月 28 天）。兩個答案差一天，哪個才對是**公司規則**（2/28 或 3/1 算週年），資料庫只能照規則實作。

---

## 八、特休天數：級距表（簡化範例，非法律意見）

> 以下級距是參考勞動基準法特別休假的常見說明所做的**簡化範例**，只用來示範 SQL 寫法；實際年資起算、曆年制或週年制、折算與例外，請依法規與公司規章，並以專業人員的意見為準。

範例級距：滿 6 個月 3 天、滿 1 年 7 天、滿 2 年 10 天、滿 3 年 14 天、滿 5 年 15 天、滿 10 年 16 天，之後每多一年加 1 天、最多 30 天。

```sql
CREATE TABLE leave_tier (min_months int PRIMARY KEY, days int NOT NULL);
INSERT INTO leave_tier VALUES (0, 0), (6, 3), (12, 7), (24, 10), (36, 14), (60, 15), (120, 16);

CREATE FUNCTION leave_days_case(m int) RETURNS int LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN m < 6 THEN 0 WHEN m < 12 THEN 3 WHEN m < 24 THEN 7 WHEN m < 36 THEN 10 WHEN m < 60 THEN 14 WHEN m < 120 THEN 15
              ELSE least(30, 15 + (m / 12 - 9)) END $$;

CREATE FUNCTION leave_days_tbl(m int) RETURNS int LANGUAGE sql STABLE AS $$
  SELECT CASE WHEN m >= 120 THEN least(30, 16 + (m / 12 - 10))
              ELSE (SELECT days FROM leave_tier WHERE min_months <= m ORDER BY min_months DESC LIMIT 1) END $$;

SELECT (SELECT count(*) FROM (SELECT m, leave_days_case(m) FROM generate_series(0, 600) m EXCEPT SELECT m, leave_days_tbl(m) FROM generate_series(0, 600) m) x) AS case_minus_tbl,
       (SELECT count(*) FROM (SELECT m, leave_days_tbl(m) FROM generate_series(0, 600) m EXCEPT SELECT m, leave_days_case(m) FROM generate_series(0, 600) m) x) AS tbl_minus_case;

SELECT m, leave_days_case(m) AS days FROM (VALUES (5), (6), (11), (12), (23), (24), (35), (36), (59), (60), (119), (120), (131), (132), (287), (288), (300)) v(m) ORDER BY m;
```

CASE 與級距表兩種寫法，在 0–600 個月的每個月數上互相 EXCEPT 都是 0。5 個月 0 天、6 個月 3 天、11 個月 3 天、12 個月 7 天、23 個月 7 天、24 個月 10 天、35 個月 10 天、36 個月 14 天、59 個月 14 天、60 個月 15 天、119 個月 15 天、**120 個月 16 天**、132 個月 17 天、287 個月 29 天、**288 個月（24 年）30 天**、300 個月仍是 30 天。級距若有改動，只要改 `leave_tier` 這一張表（以及 10 年以上的規則）。

特休看的是**週年日當天**，用 `到職日 + n 個月` 算，而且不像年資那樣「結束日 +1」。用 `generate_series` 走月份，找出特休天數何時改變（到職 2017-02-01）：

```sql
WITH s AS (
  SELECT n, (date '2017-02-01' + n * interval '1 month')::date AS anniv, leave_days_case(n) AS days FROM generate_series(0, 330) n
), c AS (SELECT *, lag(days) OVER (ORDER BY n) AS prev FROM s)
SELECT n AS months, anniv, days FROM c WHERE days IS DISTINCT FROM prev AND n <= 300 ORDER BY n LIMIT 12;
```

| 滿幾個月 | 日期 | 特休天數 |
|---|---|---|
| 6 | 2017-08-01 | 3 |
| 12 | 2018-02-01 | 7 |
| 24 | 2019-02-01 | 10 |
| 36 | 2020-02-01 | 14 |
| 60 | 2022-02-01 | 15 |
| 120 | 2027-02-01 | 16 |
| 132 | 2028-02-01 | 17 |
| 144、156、168、180 | 2029、2030、2031、2032-02-01 | 18、19、20、21 |

月底到職的人要注意規則：

```sql
SELECT hire, (hire + interval '6 months')::date AS six_months, (hire + interval '12 months')::date AS one_year
FROM (VALUES (date '2017-08-29'), (date '2017-08-30'), (date '2017-08-31'), (date '2016-02-29'), (date '2017-05-31')) v(hire) ORDER BY hire;
```

2017-08-29、08-30、08-31 到職，滿 6 個月都是 **2018-02-28**；2016-02-29 滿一年是 2017-02-28；2017-05-31 滿 6 個月是 2017-11-30。這是「取月底」的規則，與前面 1/31 加一個月一致。

### 兩種月數算法，對特休有沒有影響？

我用 2 萬名員工、兩個基準日（2016-12-31 與 2020-06-30，共 4 萬筆）比對「到職 + n 個月 <= 基準日」與 `age()` 算出的滿月數：

```sql
CREATE FUNCTION months_done_series(hire date, asof date) RETURNS int LANGUAGE sql IMMUTABLE AS $$
  SELECT max(n)::int FROM generate_series(0, 400) n WHERE (hire + n * interval '1 month')::date <= asof $$;
CREATE FUNCTION months_done_age(hire date, asof date) RETURNS int LANGUAGE sql IMMUTABLE AS $$
  SELECT (extract(year FROM a) * 12 + extract(month FROM a))::int FROM (SELECT age(asof, hire) AS a) t $$;

CREATE TEMP TABLE lv AS
SELECT id, hire_date, d.asof, months_done_series(hire_date, d.asof) AS m_series, months_done_age(hire_date, d.asof) AS m_age
FROM emp_big e CROSS JOIN (VALUES (date '2016-12-31'), (date '2020-06-30')) d(asof) WHERE e.hire_date <= d.asof;

SELECT count(*) AS rows, count(*) FILTER (WHERE m_series <> m_age) AS months_differ,
       count(*) FILTER (WHERE leave_days_case(m_series) <> leave_days_case(m_age)) AS leave_days_differ FROM lv;

SELECT id, hire_date, asof, m_series, m_age FROM lv WHERE id = 111 AND asof = date '2020-06-30';
```

40,000 筆裡，滿月數不同的有 **378** 筆（全是月底到職、基準日在月底前後的情形，例如到職 2016-03-31、基準日 2020-06-30：「加月份」版 51 個月，age() 版 50 個月），但**特休天數不同的是 0 筆**，因為這 378 筆都沒有跨過級距邊界。邊界附近的人（剛好滿 6 個月、滿 1 年的月底到職者）還是可能不同，所以規則要明文化。

發給「2014-12-31 還在職」的人各幾天特休（沿用第一節的在職判斷）：

```sql
SELECT name, hire_date, months_done_series(hire_date, date '2014-12-31') AS months_done,
       leave_days_case(months_done_series(hire_date, date '2014-12-31')) AS leave_days,
       s.yy || 'y' || s.mm || 'm' || s.dd || 'd' AS seniority
FROM emp, LATERAL seniority(hire_date, date '2014-12-31') s
WHERE hire_date <= date '2014-12-31' AND (leave_date >= date '2014-12-31' OR leave_date = '1900-01-01' OR leave_date IS NULL)
ORDER BY hire_date;
```

| 姓名 | 到職日 | 滿月數 | 特休天數 | 年資（含基準日） |
|---|---|---|---|---|
| 鄭九 | 2008-08-08 | 76 | 15 | 6y4m24d |
| 孫六 | 2009-05-01 | 67 | 15 | 5y8m0d |
| 王一 | 2010-03-01 | 57 | 14 | 4y10m0d |
| 陳十一 | 2011-11-11 | 37 | 14 | 3y1m20d |
| 趙四 | 2013-12-31 | 12 | 7 | 1y0m1d |
| 錢五 | 2014-01-01 | 11 | 3 | 1y0m0d |

![驗證函數與特休級距](/images/posts/ptt09-pg19-fake-dates-seniority/ptt09-leave.png)

## 九、用 generate_series 走月份

每個月在職幾天（月薪、月報常用）：

```sql
CREATE TEMP TABLE span (hire date, leave date);
INSERT INTO span VALUES ('2017-02-01', '2018-01-31'), ('2017-02-15', '2017-04-14'), ('2016-02-29', '2016-03-01');

SELECT hire, leave, m::date AS month_start,
       least(leave, (m + interval '1 month')::date - 1) - greatest(hire, m::date) + 1 AS days_in_month
FROM span, LATERAL generate_series(date_trunc('month', hire), date_trunc('month', leave), interval '1 month') m
ORDER BY hire, m;
```

2017-02-01 到 2018-01-31：2 月 28、3 月 31、4 月 30、5 月 31、6 月 30、7 月 31、8 月 31、9 月 30、10 月 31、11 月 30、12 月 31、1 月 31，共 365 天；2017-02-15 到 2017-04-14：2 月 14、3 月 31、4 月 14；2016-02-29 到 2016-03-01：2 月 1 天、3 月 1 天。

另外對 47,214 組（2016 年每天到職、各配一批結束日）驗證兩件事：每月在職天數的總和等於「結束日 − 到職日 + 1」（不符 **0** 組）；以及「碰到的月份數 − 1」等於月份邊界相減（不符 **0** 組）。這也說明了：**月份邊界相減數的是「跨過幾個月份」，不是「滿幾個月」**——2017-01-31 到 2017-02-01 只差一天，邊界差卻是 1。

```sql
CREATE TEMP TABLE sp2 AS
SELECT h::date AS hire, (h::date + k) AS leave
FROM generate_series(date '2016-01-01', date '2016-12-31', interval '1 day') h, generate_series(0, 900, 7) k;

SELECT count(*) AS pairs, count(*) FILTER (WHERE total <> leave - hire + 1) AS sum_mismatch,
       count(*) FILTER (WHERE touched - 1 <> boundary) AS touched_minus_1_vs_boundary
FROM (SELECT hire, leave,
        (SELECT sum(least(leave, (m + interval '1 month')::date - 1) - greatest(hire, m::date) + 1)
         FROM generate_series(date_trunc('month', hire), date_trunc('month', leave), interval '1 month') m) AS total,
        (SELECT count(*) FROM generate_series(date_trunc('month', hire), date_trunc('month', leave), interval '1 month')) AS touched,
        (extract(year FROM leave) - extract(year FROM hire)) * 12 + extract(month FROM leave) - extract(month FROM hire) AS boundary
      FROM sp2) x;
```

## 十、日期條件不要包函數：EXPLAIN 的形狀

假日期常讓人用函數把欄位包起來再比較，索引就用不上了（只看形狀，沒有計時；30 萬筆）：

```sql
CREATE TABLE emp_idx AS
SELECT i AS id, (date '2000-01-01' + (i % 9000))::date AS hire_date, to_char(date '2000-01-01' + (i % 9000), 'YYYYMMDD') AS hire_txt
FROM generate_series(1, 300000) i;
CREATE INDEX emp_idx_hire ON emp_idx (hire_date);
CREATE INDEX emp_idx_txt ON emp_idx (hire_txt);
ANALYZE emp_idx;

EXPLAIN (COSTS OFF) SELECT id FROM emp_idx WHERE date_part('year', hire_date) = 2014;
EXPLAIN (COSTS OFF) SELECT id FROM emp_idx WHERE hire_date >= '2014-01-01' AND hire_date < '2015-01-01';
EXPLAIN (COSTS OFF) SELECT id FROM emp_idx WHERE hire_txt::date = '2014-05-05';
EXPLAIN (COSTS OFF) SELECT id FROM emp_idx WHERE hire_txt = '20140505';
EXPLAIN (COSTS OFF) SELECT id FROM emp_idx WHERE to_char(hire_date, 'YYYY') = '2014';

SELECT (SELECT count(*) FROM (SELECT id FROM emp_idx WHERE date_part('year', hire_date) = 2014
                              EXCEPT SELECT id FROM emp_idx WHERE hire_date >= '2014-01-01' AND hire_date < '2015-01-01') x) AS a_minus_b,
       (SELECT count(*) FROM (SELECT id FROM emp_idx WHERE hire_date >= '2014-01-01' AND hire_date < '2015-01-01'
                              EXCEPT SELECT id FROM emp_idx WHERE to_char(hire_date, 'YYYY') = '2014') x) AS b_minus_c,
       (SELECT count(*) FROM (SELECT id FROM emp_idx WHERE hire_txt::date = '2014-05-05'
                              EXCEPT SELECT id FROM emp_idx WHERE hire_txt = '20140505') x) AS d_minus_e,
       (SELECT count(*) FROM emp_idx WHERE hire_date >= '2014-01-01' AND hire_date < '2015-01-01') AS rows_2014;
```

| 條件 | 計畫 |
|---|---|
| `date_part('year', hire_date) = 2014` | Gather ＋ Parallel Seq Scan |
| `hire_date >= '2014-01-01' AND hire_date < '2015-01-01'` | Bitmap Heap Scan ← Bitmap Index Scan（索引 hire_date） |
| `hire_txt::date = '2014-05-05'` | Gather ＋ Parallel Seq Scan |
| `hire_txt = '20140505'` | Bitmap Heap Scan ← Bitmap Index Scan（索引 hire_txt） |
| `to_char(hire_date, 'YYYY') = '2014'` | Gather ＋ Parallel Seq Scan |

各寫法的結果集合互相 EXCEPT 都是 0（2014 年共 12,045 筆）：差別只在於索引能不能用上。**把欄位轉型的那種寫法還有一個隱憂**：`hire_txt::date` 只要欄位裡有一筆壞資料，整個查詢就會因 22008 失敗——假日期不只是「查不到」，還會讓報表直接掛掉。

## 十一、怎麼選

| 情境 | 建議 |
|---|---|
| 離職日 1900-01-01 代表在職 | 能改就改成 NULL ＋ CHECK；不能改就 `nullif` 統一處理 |
| 在職判斷 | `到職日 <= 基準日 AND (離職日 >= 基準日 OR 離職日 IS NULL)`（離職當天算在職用 >=） |
| 文字／整數日期 | `pg_input_is_valid` 找壞資料，隔離後轉成 date 型別 |
| 擋新資料 | DOMAIN 或 CHECK `NOT VALID`；最好直接用 date 欄位 |
| 民國年 | 年 + 1911 再驗證，不要直接 ::date |
| 年資（離職當天算在職） | `age(離職日 + 1, 到職日)`；到職不在 1 號先定規則 |
| 週年日、特休 | `到職日 + n * interval '1 month'` ＋ 級距表 |
| 每月在職天數、月報 | `generate_series` 走月份，用 `least / greatest` 截取 |
| 不在乎日曆的工時 | `justify_interval` |

## 十二、限制與誠實聲明

- 所有結果在 Rocky Linux 10.3、PostgreSQL 19.0 上以全新建立的測試資料取得。原貼附的是圖片，資料表是依文字描述重建的。
- 這是**功能驗證**。EXPLAIN 只看形狀，沒有計時。
- 特休級距是簡化範例，不是法律意見；實務還有曆年制、週年制、折算、結算等規則。
- 年資的月底與 2/29 規則是公司政策問題，文中只示範 PostgreSQL 的實際行為，並不替任何公司決定哪一種才對。
- 驗證函數只針對 8 位數日期字串；其他格式（斜線、民國年）要先正規化。

## 延伸閱讀

- PostgreSQL 文件：[Date/Time Types](https://www.postgresql.org/docs/current/datatype-datetime.html)、[Date/Time Functions and Operators](https://www.postgresql.org/docs/current/functions-datetime.html)
- [pg_input_is_valid／pg_input_error_info](https://www.postgresql.org/docs/current/functions-info.html)
- [Date/Time Input Interpretation](https://www.postgresql.org/docs/current/datetime-input-rules.html)
- [CREATE DOMAIN](https://www.postgresql.org/docs/current/sql-createdomain.html)、[ALTER TABLE（NOT VALID／VALIDATE）](https://www.postgresql.org/docs/current/sql-altertable.html)

---

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
