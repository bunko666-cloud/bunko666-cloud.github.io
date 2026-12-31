---
title: "SQL 函式裡的子查詢被拉平：以為只拆一次的地址，其實每列拆了 12 次"
date: 2026-12-31T17:30:00+08:00
slug: "sql-function-subquery-pullup-repeated-calls"
draft: false
categories: ["PostgreSQL 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "SQL 函式", "inline", "子查詢拉平", "效能", "shanyang_portable", "台灣長鬃山羊", "地址整理"]
description: "整理實價登錄地址時，發現可攜版 shanyang_tw_address_key 比拆解函式本身慢 12 倍。用 pg_stat_user_functions 的呼叫次數查出原因：SQL 函式內的子查詢被規劃器拉平，12 個欄位各自重算一次拆解。本文釐清 inline 與子查詢拉平的差別、SET search_path 對 inline 的影響，並用 5 筆改寫過的地址示範三種修法與呼叫端的同類陷阱。"
---

在實價登錄地址整理的實際工作中，有一個步驟是替每個地址算出一個地址鍵，之後用這個鍵比對相同的地址。台灣長鬃山羊的可攜版 `shanyang_portable` 提供了 `shanyang_tw_address_key`，它先呼叫拆解函式 `_shanyang_parse`，再把 12 個欄位用 `|` 串起來。

照理說，地址鍵只是把拆解結果串起來，應該和拆解本身差不多快。實際量測卻不是這樣。在 1,000 筆地址上，原版地址鍵要 4,606.078 ms，原版拆解只要 384.291 ms，地址鍵慢了約 12 倍。

這篇文章記錄怎麼用呼叫次數找出原因、原因和一開始的推測有什麼不同，以及怎麼修。所有輸出都是在 PostgreSQL 19.0 的私人叢集上實際執行的結果。

## 1. 先看原本的寫法

原版 `shanyang_tw_address_key` 是一個 SQL 函式：

```sql
CREATE FUNCTION shanyang_portable.shanyang_tw_address_key(addr text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
SET search_path = pg_catalog, pg_temp
AS $f$
  SELECT pg_catalog.concat_ws('|',
    coalesce(a->>'city', ''), coalesce(a->>'district', ''), coalesce(a->>'road', ''),
    coalesce(a->>'section', ''), coalesce(a->>'lane', ''), coalesce(a->>'alley', ''),
    coalesce(a->>'sub_alley', ''), coalesce(a->>'number', ''), coalesce(a->>'sub_number', ''),
    coalesce(a->>'floor', ''), coalesce(a->>'sub_floor', ''), coalesce(a->>'room', ''))
  FROM (SELECT shanyang_portable._shanyang_parse(addr) AS a) q
$f$;
```

寫的時候，子查詢 `(SELECT shanyang_portable._shanyang_parse(addr) AS a) q` 的用意是先拆一次，把結果命名為 `a`，外面 12 個 `a->>'欄位'` 只是讀取 `a`。從 SQL 文字看，拆解函式只出現 1 次。

## 2. 準備 5 筆示範地址

為了讓讀者能直接重現，下面用 5 筆改寫過的地址。路名是常見路名，巷、弄、號都是自行編的，不對應真實門牌。

```sql
CREATE TABLE sample5 (id int PRIMARY KEY, addr text NOT NULL);
INSERT INTO sample5 VALUES
 (1, '臺北市大安區和平東路三段１８７巷２９弄８１３號７樓'),
 (2, '新北市板橋區文化路二段３１７巷２３弄９０６號之５，１２樓'),
 (3, '臺中市西屯區臺灣大道三段９１３巷１７弄７２８號５樓'),
 (4, '高雄市苓雅區四維三路２８７巷３１弄６１９號３樓'),
 (5, '臺南市東區東門路二段４１３巷２７弄５３８號９樓');
```

這 5 筆涵蓋段、巷、弄、號、樓，其中第 2 筆有「之 5」。原版地址鍵的輸出如下：

```
                    key                    
-------------------------------------------
 臺北市|大安區|和平東路|3|187|29||813||7||
 新北市|板橋區|文化路|2|317|23||906|5|12||
 臺中市|西屯區|臺灣大道|3|913|17||728||5||
 高雄市|苓雅區|四維三路||287|31||619||3||
 臺南市|東區|東門路|2|413|27||538||9||
```

## 3. 用呼叫次數確認：每列拆了 12 次

`track_functions` 會統計每個使用者自訂函式被呼叫的次數，結果放在 `pg_stat_user_functions`。統計資料由各連線暫存，查之前先用 `pg_stat_force_next_flush()` 要求寫出。

注意：如果 psql 設了 `AUTOCOMMIT off`，每句指令都會停在尚未提交的交易裡，函式呼叫統計要等提交後才寫得出來。我們實際量測時，最早兩次讀到的次數就是因此不準。大量寫入或量測用的腳本，可以在開頭先設定：

```sql
\set AUTOCOMMIT on
```

這樣每句指令執行完就自動提交，統計也能即時寫出，平常互動操作仍可保留 `AUTOCOMMIT off`。

```sql
SET track_functions = 'all';

SELECT pg_stat_reset_single_function_counters(p.oid)
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('shanyang_portable', 'shanyang_opt');

SELECT shanyang_portable.shanyang_tw_address_key(addr) AS key FROM sample5 ORDER BY id;

SELECT pg_stat_force_next_flush();
SELECT n.nspname AS schema, p.proname AS funcname, s.calls
FROM pg_stat_user_functions s
JOIN pg_proc p ON p.oid = s.funcid
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE p.proname IN ('shanyang_tw_address_key', 'shanyang_parse_tw_address', '_shanyang_parse')
ORDER BY 1, 2;
```

原版的結果：

```
      schema       |        funcname         | calls 
-------------------+-------------------------+-------
 shanyang_portable | _shanyang_parse         |    60
 shanyang_portable | shanyang_tw_address_key |     5
```

地址鍵呼叫 5 次，拆解函式卻被呼叫 60 次，也就是每列 12 次，剛好等於地址鍵串起來的欄位數。函式標了 `IMMUTABLE`，但 PostgreSQL 不會因此把同一列裡相同的呼叫合併成一次。

今天優化後的版本把地址鍵改成 plpgsql，先把拆解結果存進變數：

```sql
CREATE FUNCTION shanyang_portable.shanyang_tw_address_key(addr text) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT PARALLEL SAFE
SET search_path = pg_catalog, pg_temp
AS $f$
DECLARE
  a jsonb;
BEGIN
  a := shanyang_portable._shanyang_parse(addr);
  RETURN pg_catalog.concat_ws('|',
    coalesce(a->>'city', ''), coalesce(a->>'district', ''), coalesce(a->>'road', ''),
    coalesce(a->>'section', ''), coalesce(a->>'lane', ''), coalesce(a->>'alley', ''),
    coalesce(a->>'sub_alley', ''), coalesce(a->>'number', ''), coalesce(a->>'sub_number', ''),
    coalesce(a->>'floor', ''), coalesce(a->>'sub_floor', ''), coalesce(a->>'room', ''));
END;
$f$;
```

同樣 5 筆，優化版的呼叫次數：

```
      schema       |        funcname         | calls 
-------------------+-------------------------+-------
 shanyang_opt      | _shanyang_parse         |     5
 shanyang_opt      | shanyang_tw_address_key |     5
```

每列只拆 1 次。兩版的輸出逐筆比較，差異 0 筆。

## 4. 原因不是外層的 inline，而是函式內的子查詢被拉平

一開始的推測是：PostgreSQL 把 SQL 函式 inline 進呼叫它的查詢，再把子查詢拉平。實際看執行計畫，這個推測只對了一半。

對呼叫端下 `EXPLAIN (VERBOSE, COSTS OFF)`：

```sql
EXPLAIN (VERBOSE, COSTS OFF) SELECT shanyang_portable.shanyang_tw_address_key(addr) FROM sample5;
```

```
                        QUERY PLAN                         
-----------------------------------------------------------
 Seq Scan on public.sample5
   Output: shanyang_portable.shanyang_tw_address_key(addr)
```

計畫裡仍然是 `shanyang_tw_address_key(addr)` 這個函式呼叫，沒有被展開。原因有兩個，任何一個都足以阻止 inline：

1. 這個函式有 `SET search_path = pg_catalog, pg_temp`。PostgreSQL 原始碼 `src/backend/optimizer/util/clauses.c` 的 `inline_function()` 會檢查 `proconfig`，只要函式定義裡有任何 `SET` 子句，就不 inline。
2. 函式主體有 `FROM` 子查詢。純量 SQL 函式要 inline，主體必須是一句單純的 `SELECT 運算式`，不能有 `FROM`、子查詢、聚合等。

為了確認 `SET search_path` 的影響，另外建了兩個對照函式：

- `demo.key_noset`：原版地址鍵拿掉 `SET search_path`，其他不變。它仍然有 `FROM`，所以 `EXPLAIN` 還是顯示 `demo.key_noset(addr)`，沒有被 inline。5 筆的呼叫次數是地址鍵 5 次、`_shanyang_parse` 60 次，和原版一樣。
- `demo.parse_noset`：`shanyang_parse_tw_address` 的複本，主體是 `SELECT shanyang_portable._shanyang_parse(addr)`，沒有 `FROM`，也沒有 `SET`。`EXPLAIN` 直接顯示 `shanyang_portable._shanyang_parse(addr)`，這才是被 inline 的樣子。保留 `SET search_path` 的複本 `demo.parse_set` 則顯示 `demo.parse_set(addr)`，沒有被 inline。

```
-- demo.parse_noset 單獨呼叫
                    QUERY PLAN                     
---------------------------------------------------
 Seq Scan on public.sample5
   Output: shanyang_portable._shanyang_parse(addr)

-- demo.parse_set 單獨呼叫
           QUERY PLAN           
--------------------------------
 Seq Scan on public.sample5
   Output: demo.parse_set(addr)
```

所以原版地址鍵並沒有被 inline 進呼叫端。重複計算發生在函式內部：SQL 函式的主體本身就是一個查詢，執行前一樣經過規劃器。規劃器看到子查詢 `q` 只是單純的 `SELECT`，沒有聚合、排序、`LIMIT`、`OFFSET`，就把子查詢拉平（pull up），把外層每一個 `a` 換回子查詢裡的 `_shanyang_parse(addr)`。

要看到展開後的運算式，可以把函式主體拿出來，將參數 `addr` 換成資料表欄位 `sample5.addr`，再下 `EXPLAIN (VERBOSE, COSTS OFF)`：

```sql
EXPLAIN (VERBOSE, COSTS OFF)
  SELECT pg_catalog.concat_ws('|',
    coalesce(a->>'city', ''), coalesce(a->>'district', ''), coalesce(a->>'road', ''),
    coalesce(a->>'section', ''), coalesce(a->>'lane', ''), coalesce(a->>'alley', ''),
    coalesce(a->>'sub_alley', ''), coalesce(a->>'number', ''), coalesce(a->>'sub_number', ''),
    coalesce(a->>'floor', ''), coalesce(a->>'sub_floor', ''), coalesce(a->>'room', ''))
  FROM (SELECT shanyang_portable._shanyang_parse(sample5.addr) AS a FROM sample5) q;
```

```
 Seq Scan on public.sample5
   Output: concat_ws('|'::text, COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'city'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'district'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'road'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'section'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'lane'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'alley'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'sub_alley'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'number'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'sub_number'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'floor'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'sub_floor'::text), ''::text), COALESCE((shanyang_portable._shanyang_parse(sample5.addr) ->> 'room'::text), ''::text))
```

`_shanyang_parse(sample5.addr)` 出現了 12 次，子查詢不見了。

這裡的教訓是：子查詢拉平不只發生在被 inline 的函式裡。沒有被 inline 的 SQL 函式，主體在函式內部規劃時一樣會被拉平。inline 和子查詢拉平是兩個不同的機制，結果卻很像：一個運算式被複製到多個地方，每個地方各算一次。

## 5. 三種修法

目標都是讓拆解結果先算出來、存起來，不要被換回原本的呼叫。

### 修法 1：改成 plpgsql，先存進變數

就是第 3 節的優化版。plpgsql 的指定敘述不會被規劃器改寫，`a := _shanyang_parse(addr)` 只執行一次。

### 修法 2：子查詢加 OFFSET 0

`OFFSET` 會阻止子查詢被拉平，`OFFSET 0` 不改變任何資料列。

```sql
CREATE FUNCTION demo.key_offset0(addr text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
SET search_path = pg_catalog, pg_temp
AS 'SELECT pg_catalog.concat_ws(''|'',
    coalesce(a->>''city'', ''''), coalesce(a->>''district'', ''''), coalesce(a->>''road'', ''''),
    coalesce(a->>''section'', ''''), coalesce(a->>''lane'', ''''), coalesce(a->>''alley'', ''''),
    coalesce(a->>''sub_alley'', ''''), coalesce(a->>''number'', ''''), coalesce(a->>''sub_number'', ''''),
    coalesce(a->>''floor'', ''''), coalesce(a->>''sub_floor'', ''''), coalesce(a->>''room'', ''''))
  FROM (SELECT shanyang_portable._shanyang_parse(addr) AS a OFFSET 0) q';
```

把主體拿出來看計畫，子查詢保留下來了，拆解只出現 1 次：

```
 Subquery Scan on q
   Output: concat_ws('|'::text, COALESCE((q.a ->> 'city'::text), ''::text), COALESCE((q.a ->> 'district'::text), ''::text), COALESCE((q.a ->> 'road'::text), ''::text), COALESCE((q.a ->> 'section'::text), ''::text), COALESCE((q.a ->> 'lane'::text), ''::text), COALESCE((q.a ->> 'alley'::text), ''::text), COALESCE((q.a ->> 'sub_alley'::text), ''::text), COALESCE((q.a ->> 'number'::text), ''::text), COALESCE((q.a ->> 'sub_number'::text), ''::text), COALESCE((q.a ->> 'floor'::text), ''::text), COALESCE((q.a ->> 'sub_floor'::text), ''::text), COALESCE((q.a ->> 'room'::text), ''::text))
   ->  Seq Scan on public.sample5
         Output: shanyang_portable._shanyang_parse(sample5.addr)
```

### 修法 3：MATERIALIZED CTE

PostgreSQL 12 以後，只被引用一次的 CTE 預設可能被拉平。加上 `MATERIALIZED` 就會先算出結果。

```sql
CREATE FUNCTION demo.key_mat(addr text) RETURNS text
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE
SET search_path = pg_catalog, pg_temp
AS 'WITH q AS MATERIALIZED (SELECT shanyang_portable._shanyang_parse(addr) AS a)
  SELECT pg_catalog.concat_ws(''|'',
    coalesce(a->>''city'', ''''), coalesce(a->>''district'', ''''), coalesce(a->>''road'', ''''),
    coalesce(a->>''section'', ''''), coalesce(a->>''lane'', ''''), coalesce(a->>''alley'', ''''),
    coalesce(a->>''sub_alley'', ''''), coalesce(a->>''number'', ''''), coalesce(a->>''sub_number'', ''''),
    coalesce(a->>''floor'', ''''), coalesce(a->>''sub_floor'', ''''), coalesce(a->>''room'', ''''))
  FROM q';
```

```
 CTE Scan on q
   Output: concat_ws('|'::text, COALESCE((q.a ->> 'city'::text), ''::text), COALESCE((q.a ->> 'district'::text), ''::text), COALESCE((q.a ->> 'road'::text), ''::text), COALESCE((q.a ->> 'section'::text), ''::text), COALESCE((q.a ->> 'lane'::text), ''::text), COALESCE((q.a ->> 'alley'::text), ''::text), COALESCE((q.a ->> 'sub_alley'::text), ''::text), COALESCE((q.a ->> 'number'::text), ''::text), COALESCE((q.a ->> 'sub_number'::text), ''::text), COALESCE((q.a ->> 'floor'::text), ''::text), COALESCE((q.a ->> 'sub_floor'::text), ''::text), COALESCE((q.a ->> 'room'::text), ''::text))
   CTE q
     ->  Seq Scan on public.sample5
           Output: shanyang_portable._shanyang_parse(sample5.addr)
```

### 三種修法的呼叫次數

5 筆，各自重設計數後執行一次：

| 寫法 | 地址鍵呼叫次數 | `_shanyang_parse` 呼叫次數 | 與原版輸出差異 |
|---|---|---|---|
| 原版 SQL 函式 | 5 | 60 | 0 |
| 修法 1：plpgsql 存變數 | 5 | 5 | 0 |
| 修法 2：子查詢 `OFFSET 0` | 5 | 5 | 0 |
| 修法 3：`MATERIALIZED` CTE | 5 | 5 | 0 |

三種修法都有效，輸出都和原版相同。今天正式採用的是修法 1。

## 6. 呼叫端也會踩到同一個坑

就算函式本身沒問題，呼叫端的寫法也可能讓同一個函式每列被算好幾次。例如逐欄取值：

```sql
SELECT (shanyang_portable.shanyang_parse_tw_address(addr))->>'city' AS city,
       (shanyang_portable.shanyang_parse_tw_address(addr))->>'district' AS district,
       (shanyang_portable.shanyang_parse_tw_address(addr))->>'road' AS road
FROM sample5 ORDER BY id;
```

```
      schema       |         funcname          | calls 
-------------------+---------------------------+-------
 shanyang_portable | _shanyang_parse           |    15
 shanyang_portable | shanyang_parse_tw_address |    15
```

取 3 個欄位，5 筆就呼叫了 15 次。這裡的 `shanyang_parse_tw_address` 有 `SET search_path`，沒有被 inline，但查詢裡本來就寫了 3 次，所以算 3 次。Rust 版的 `shanyang_parse_tw_address` 是 `LANGUAGE c`，不會被 inline，但呼叫端寫成這樣，一樣是寫幾次就算幾次。後來在測試機上用同樣 5 筆虛構地址實際跑了 Rust 版，結果如下：

| Rust 版呼叫端寫法 | `public.shanyang_parse_tw_address` 呼叫次數 | 是否每列只拆一次 |
|---|---|---|
| 單獨呼叫拆解 | 5 | 是 |
| 逐欄各寫一次，取 3 個欄位 | 15 | 否 |
| 子查詢，加 `OFFSET 0` | 5 | 是 |
| `MATERIALIZED` CTE | 5 | 是 |
| `CROSS JOIN LATERAL`，不加 `OFFSET 0` | 15 | 否 |
| `CROSS JOIN LATERAL`，加 `OFFSET 0` | 5 | 是 |

Rust 版的 C 函式在 `track_functions = 'all'` 下也會被計入 `pg_stat_user_functions`。`EXPLAIN (VERBOSE)` 顯示計畫裡有 3 個 `shanyang_parse_tw_address(addr)`，沒有被展開。結果和可攜版相同。


如果拆解函式沒有 `SET` 子句而被 inline，情況相同，只是計畫裡直接看到內層函式重複出現。對照函式 `demo.parse_noset` 逐欄取 3 個欄位，`_shanyang_parse` 也是 15 次：

```
 Seq Scan on public.sample5
   Output: (shanyang_portable._shanyang_parse(addr) ->> 'city'::text), (shanyang_portable._shanyang_parse(addr) ->> 'district'::text), (shanyang_portable._shanyang_parse(addr) ->> 'road'::text)
```

修正寫法是先拆一次，再取各欄位。以下幾種寫法都實測過：

| 呼叫端寫法 | `shanyang_parse_tw_address` 呼叫次數 | 是否每列只拆一次 |
|---|---|---|
| 逐欄各寫一次函式呼叫 | 15 | 否 |
| 子查詢，加 `OFFSET 0` | 5 | 是 |
| `MATERIALIZED` CTE | 5 | 是 |
| `CROSS JOIN LATERAL (SELECT f(s.addr) AS a) q` | 15 | 否 |
| `CROSS JOIN LATERAL (SELECT f(s.addr) AS a OFFSET 0) q` | 5 | 是 |

要注意 `LATERAL` 本身不會阻止拉平。單純的 `LATERAL` 子查詢一樣被拉平，計畫變成：

```
 Seq Scan on public.sample5 s
   Output: (shanyang_portable.shanyang_parse_tw_address(s.addr) ->> 'city'::text), (shanyang_portable.shanyang_parse_tw_address(s.addr) ->> 'district'::text), (shanyang_portable.shanyang_parse_tw_address(s.addr) ->> 'road'::text)
```

`LATERAL` 要加上 `OFFSET 0` 才只算一次。

子查詢：

```sql
SELECT a->>'city' AS city, a->>'district' AS district, a->>'road' AS road
FROM (SELECT shanyang_portable.shanyang_parse_tw_address(addr) AS a FROM sample5 OFFSET 0) q;
```

`MATERIALIZED` CTE：

```sql
WITH q AS MATERIALIZED (SELECT shanyang_portable.shanyang_parse_tw_address(addr) AS a FROM sample5)
SELECT a->>'city' AS city, a->>'district' AS district, a->>'road' AS road FROM q;
```

## 7. 計時查詢本身也可能多算一次

量速度時常用這種寫法，同時取得筆數和長度總和，避免結果被丟掉：

```sql
SELECT count(k), sum(length(k))
FROM (SELECT shanyang_portable.shanyang_tw_address_key(addr) AS k FROM sample5) s;
```

```
                                                                   QUERY PLAN                                                                    
-------------------------------------------------------------------------------------------------------------------------------------------------
 Aggregate
   Output: count(shanyang_portable.shanyang_tw_address_key(sample5.addr)), sum(length(shanyang_portable.shanyang_tw_address_key(sample5.addr)))
   ->  Seq Scan on public.sample5
         Output: sample5.id, sample5.addr
```

子查詢被拉平，`count(k)` 和 `sum(length(k))` 各有一份地址鍵。呼叫次數：

```
      schema       |        funcname         | calls 
-------------------+-------------------------+-------
 shanyang_portable | _shanyang_parse         |   120
 shanyang_portable | shanyang_tw_address_key |    10
```

5 筆的地址鍵被呼叫 10 次，拆解 120 次。子查詢加上 `OFFSET 0` 後，地址鍵 5 次，拆解 60 次。今天稍早的量測就是先發現這件事，之後計時都在子查詢加 `OFFSET 0`。如果沒發現，量到的時間會接近實際的 2 倍。

## 8. 不依賴山羊的最小例子

下面的例子只用一個 plpgsql 函式 `demo.tag`，讀者可以自己建立並重現。SQL 函式用 `BEGIN ATOMIC` 寫主體，效果和字串主體相同，而且 `BEGIN ATOMIC` 的 SQL 函式一樣會被 inline。

```sql
CREATE SCHEMA IF NOT EXISTS demo;

CREATE FUNCTION demo.tag(s text) RETURNS text
LANGUAGE plpgsql IMMUTABLE
AS 'BEGIN RETURN ''['' || s || '']''; END';

-- 主體只有一句 SELECT，沒有 FROM，沒有 SET
CREATE FUNCTION demo.wrap_tag(s text) RETURNS text
LANGUAGE sql IMMUTABLE
BEGIN ATOMIC
  SELECT demo.tag(s);
END;

-- 同樣的主體，加上 SET 子句
CREATE FUNCTION demo.wrap_tag_set(s text) RETURNS text
LANGUAGE sql IMMUTABLE
SET search_path = pg_catalog, pg_temp
BEGIN ATOMIC
  SELECT demo.tag(s);
END;

-- 主體用子查詢先算一次，再把結果用兩次
CREATE FUNCTION demo.tag_twice(s text) RETURNS text
LANGUAGE sql IMMUTABLE
BEGIN ATOMIC
  SELECT q.a || q.a FROM (SELECT demo.tag(s) AS a) q;
END;

-- 同樣寫法，子查詢加 OFFSET 0
CREATE FUNCTION demo.tag_twice_offset0(s text) RETURNS text
LANGUAGE sql IMMUTABLE
BEGIN ATOMIC
  SELECT q.a || q.a FROM (SELECT demo.tag(s) AS a OFFSET 0) q;
END;
```

每次先重設 `demo` 底下函式的計數，再執行查詢，最後查 `pg_stat_user_functions`。5 筆的結果：

| 查詢 | 計畫中看到的樣子 | `demo.tag` 呼叫次數 |
|---|---|---|
| `SELECT demo.wrap_tag(addr) FROM sample5` | `demo.tag(addr)`，已被 inline | 5 |
| `SELECT demo.wrap_tag(addr) \|\| demo.wrap_tag(addr) FROM sample5` | `demo.tag(addr) \|\| demo.tag(addr)` | 10 |
| `SELECT demo.wrap_tag_set(addr) FROM sample5` | `demo.wrap_tag_set(addr)`，沒有 inline | 5 |
| `SELECT demo.tag_twice(addr) FROM sample5` | `demo.tag_twice(addr)`，沒有 inline | 10 |
| `SELECT demo.tag_twice_offset0(addr) FROM sample5` | `demo.tag_twice_offset0(addr)` | 5 |
| `SELECT q.a \|\| q.a FROM (SELECT demo.tag(addr) AS a FROM sample5) q` | `demo.tag(sample5.addr) \|\| demo.tag(sample5.addr)` | 10 |
| `SELECT q.a \|\| q.a FROM (SELECT demo.tag(addr) AS a FROM sample5 OFFSET 0) q` | `Subquery Scan on q`，內層只算一次 | 5 |

`tag_twice` 這一列最能說明問題：它有 `FROM`，不會被 inline，但函式內部的子查詢被拉平，`demo.tag` 仍然每列算了 2 次。

## 9. inline 的條件

依 PostgreSQL 原始碼 `inline_function()`（本次對照的是 18.6 的原始碼）與 PostgreSQL wiki 的整理，純量 SQL 函式要被 inline，至少要符合：

- `LANGUAGE sql`。
- 不是 `SECURITY DEFINER`。
- 不回傳集合，也不回傳 `RECORD`。
- 定義裡沒有任何 `SET` 子句，例如 `SET search_path`。
- 主體只有一句 `SELECT 運算式`，沒有 `FROM`、子查詢、CTE、聚合、`GROUP BY`、`ORDER BY`、`DISTINCT`、`LIMIT`、`OFFSET` 或集合運算。
- 其他條件，例如 `STRICT` 函式的主體必須能保證參數為 NULL 時結果也是 NULL，參數是昂貴或 volatile 的運算式時不能在主體中出現一次以上。

`BEGIN ATOMIC` 寫的 SQL 函式也適用同樣的條件，上面的最小例子已經確認它會被 inline。

反過來說，函式沒有被 inline，不代表裡面的運算只算一次。SQL 函式的主體仍由規劃器規劃，子查詢拉平照樣發生。

這些條件其實有人整理過。PostgreSQL wiki 的 [Inlining of SQL functions](https://wiki.postgresql.org/wiki/Inlining_of_SQL_functions) 逐條列出純量函式與表函式的 inline 條件，頁面也直說這些規則「除了原始碼以外沒什麼文件」。要注意，那一頁寫明內容是依 8.4 到 9.5 版整理的。本文在 PostgreSQL 19 上實測，結果和頁面列的條件一致：有 `SET` 子句不會 inline，主體有 `FROM` 也不會 inline。

用 `OFFSET 0` 擋住子查詢拉平，也不是我們自己發明的。這在郵件論壇和老手之間是常見技巧，PostgreSQL 開發者自己也這樣用：2023 年一個修改迴歸測試的提交，就是依 Tom Lane 的意見，把阻止子查詢拉平的寫法從 `ORDER BY` 改成 `OFFSET 0`，提交說明寫的是「OFFSET 0 是我們阻止子查詢拉平的標準做法」（[提交通知](https://www.postgresql.org/message-id/E1pK7Vj-0059n5-Es%40gemulon.postgresql.org)）。CTE 的 `MATERIALIZED` 寫在官方文件 [WITH 查詢](https://www.postgresql.org/docs/current/queries-with.html) 一節，從 PostgreSQL 12 開始，CTE 預設可以被展開，要它只算一次就要加 `MATERIALIZED`。

單獨的知識點找得到，少見的是把它們串起來：從真實工作的慢開始，量出每列拆 12 次，分出規劃階段與執行階段，再避開量測本身的陷阱。這篇記錄的是這一整段過程。

## 10. 優化前後的數字

以下是今天稍早在 1,000 筆地址上的量測，每個項目只跑一次，計時查詢的子查詢都加了 `OFFSET 0`：

| 項目 | 原版 | 優化版 |
|---|---|---|
| 地址鍵 | 4,606.078 ms | 266.951 ms |
| 拆解 | 384.291 ms | 266.730 ms |
| 地址鍵的 `_shanyang_parse` 呼叫次數 | 12,000 | 1,000 |

地址鍵快了約 17 倍。優化版除了把地址鍵改成 plpgsql，也改寫了幾個小型輔助函式，所以拆解本身也從 384.291 ms 降到 266.730 ms。優化後的地址鍵 266.951 ms 和拆解 266.730 ms 幾乎相同，符合「地址鍵只是把拆解結果串起來」的預期。兩版輸出逐筆比較，差異 0 筆。

另外，在測試機上用 1 萬筆量測，原版可攜版地址鍵 27,760 ms、拆解 2,343 ms；Rust 版地址鍵 20 ms、拆解 53 ms。Rust 版的 `shanyang_tw_address_key` 在 Rust 裡只呼叫一次 `parse_address`，再直接組出地址鍵，沒有這個問題。大量整理應該用 Rust 版；可攜版是給不能安裝擴充的環境使用。

### 在同一台機器上對照各版本

上面 1,000 筆的數字是在另一台機器上量的，測試機的 1 萬筆是另外一次量的。為了在同一台機器、同一份資料上比較，後來在測試機（PostgreSQL 19.0）重跑了一次。樣本是同一組依 md5 排序的地址，取前 1,000 筆與全部 1 萬筆。另外準備一個「只改地址鍵、輔助函式維持原樣」的中間版本，用來分開兩項優化各自的效果。單連線執行，計時查詢的子查詢加了 `OFFSET 0`，每項只跑一次。

1,000 筆：

| 版本 | 地址鍵 | 拆解 | 地址鍵的 `_shanyang_parse` 呼叫次數 |
|---|---|---|---|
| 原版可攜版 | 2,836.976 ms | 246.959 ms | 12,000 |
| 只改地址鍵 | 249.452 ms | 244.777 ms | 1,000 |
| 優化版（地址鍵與輔助函式都改） | 174.836 ms | 172.098 ms | 1,000 |
| Rust 版 | 3.404 ms | 8.096 ms | 不適用（C 函式，地址鍵呼叫 1,000 次） |

1 萬筆：

| 版本 | 地址鍵 | 拆解 | 地址鍵的 `_shanyang_parse` 呼叫次數 |
|---|---|---|---|
| 原版可攜版 | 28,548.886 ms | 2,444.438 ms | 120,000 |
| 只改地址鍵 | 2,407.704 ms | 2,432.755 ms | 10,000 |
| 優化版（地址鍵與輔助函式都改） | 1,665.722 ms | 1,674.911 ms | 10,000 |
| Rust 版 | 21.844 ms | 67.667 ms | 不適用（C 函式，地址鍵呼叫 10,000 次） |

從中間版本可以看出兩項優化各自的貢獻：

- 只把地址鍵改成 plpgsql、只拆一次，1,000 筆從 2,836.976 ms 降到 249.452 ms，約 11.4 倍；1 萬筆從 28,548.886 ms 降到 2,407.704 ms，約 11.9 倍。這是主要的改善。
- 再改寫輔助函式，地址鍵從 249.452 ms 降到 174.836 ms（1,000 筆），約再快 1.4 倍；1 萬筆從 2,407.704 ms 降到 1,665.722 ms，約 1.4 倍。拆解本身也從 246.959 ms 降到 172.098 ms。
- 兩項合起來，地址鍵在 1,000 筆快約 16.2 倍，在 1 萬筆快約 17.1 倍。
- Rust 版的地址鍵在 1 萬筆是 21.844 ms，比優化版可攜版的 1,665.722 ms 再快約 76 倍。

1,000 筆與 1 萬筆的輸出逐筆比較，原版、只改地址鍵、優化版、Rust 版之間，地址鍵與拆解的差異都是 0 筆。

### 重複計算發生在規劃階段還是執行階段

原版地址鍵是 `IMMUTABLE`。如果參數是常數，規劃器在規劃階段就會先把函式算出來，換成常數，這叫常數折疊。用 5 筆虛構地址中的第 1 筆當常數測試：

```sql
EXPLAIN (VERBOSE, COSTS OFF) SELECT shanyang_portable.shanyang_tw_address_key('臺北市大安區和平東路三段１８７巷２９弄８１３號７樓');
```

```
 Result
   Output: '臺北市|大安區|和平東路|3|187|29||813||7||'::text
```

只下 `EXPLAIN`、沒有 `ANALYZE`，計畫裡已經是算好的地址鍵，Planning Time 4.586 ms，代表函式在規劃階段就被執行了。這時的呼叫次數是地址鍵 1 次、`_shanyang_parse` 12 次。所以常數參數時，12 次重複拆解發生在規劃階段。

| 呼叫方式 | 地址鍵呼叫次數 | `_shanyang_parse` 呼叫次數 | 重複發生的階段 |
|---|---|---|---|
| `EXPLAIN`（不執行）常數參數 | 1 | 12 | 規劃 |
| `SELECT` 常數參數 | 1 | 12 | 規劃（執行時不再算） |
| `PREPARE` 常數參數後 `EXECUTE` 3 次 | 1 | 12 | 規劃，準備時算一次 |
| `PREPARE` 帶位置參數後 `EXECUTE` 3 次 | 3 | 36 | 執行，每次 12 |
| 參數是資料表欄位，5 筆 | 5 | 60 | 執行，每列 12 |

參數是位置參數或資料表欄位時，規劃器不知道實際值，不能折疊，函式在執行階段每列被呼叫，每次呼叫內部拆 12 次。常數參數時，同樣的 12 次改在規劃階段發生，而且只發生在產生計畫的那一次。兩種情況的原因相同，都是函式主體裡的子查詢被拉平。

## 11. 檢查清單

1. 懷疑某個函式太慢時，先開 `SET track_functions = 'all'`，重設計數，用少量資料（例如 5 筆）跑一次，再查 `pg_stat_user_functions`。呼叫次數比預期多，就是重複計算的線索。
2. 查 `pg_stat_user_functions` 前先呼叫 `pg_stat_force_next_flush()`。若 psql 的 `AUTOCOMMIT` 是 off，大量寫入或量測腳本開頭先下 `\set AUTOCOMMIT on`。
3. 對呼叫端下 `EXPLAIN (VERBOSE, COSTS OFF)`，看函式是否被展開。還看得到函式名稱，表示沒有被 inline。
4. 函式沒有被 inline，也要檢查 SQL 函式主體裡的子查詢或 CTE 是否被拉平。可以把主體拿出來，將參數換成欄位，再看 `EXPLAIN VERBOSE`。
5. 檢查函式定義有沒有 `SET` 子句、主體有沒有 `FROM`，判斷它能不能被 inline。
6. 修法可以選 plpgsql 先存變數、子查詢加 `OFFSET 0`、或 `MATERIALIZED` CTE，修完再用呼叫次數確認每列只算一次。
7. 呼叫端逐欄取值時，先在子查詢或 CTE 裡算一次。`LATERAL` 要加 `OFFSET 0` 才不會被拉平。
8. 計時查詢如果同時用 `count` 和 `sum` 讀同一個子查詢欄位，子查詢要加 `OFFSET 0`，否則量到的是兩倍的工作。
9. 修改後逐筆比對輸出，確認結果和原本相同。
10. `auto_explain` 加上 `log_nested_statements` 會把函式內每一層的計畫都記下來，只對少數幾筆使用。
11. 量呼叫次數或計時時，查詢一定要真的用到函式結果。外層只寫 `count(*)` 而不用欄位，規劃器可能把函式呼叫整個省掉，量到 0 次。

## 延伸閱讀

- [PostgreSQL wiki：Inlining of SQL functions](https://wiki.postgresql.org/wiki/Inlining_of_SQL_functions)
- [PostgreSQL 文件：WITH 查詢（含 MATERIALIZED）](https://www.postgresql.org/docs/current/queries-with.html)
- [pgsql-committers：Use OFFSET 0 instead of ORDER BY to stop subquery pullup](https://www.postgresql.org/message-id/E1pK7Vj-0059n5-Es%40gemulon.postgresql.org)
