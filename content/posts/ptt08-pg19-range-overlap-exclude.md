---
title: "PTT 真實問題 × PG 19（八）：兩段時間重疊了嗎？從「最多同時幾種產品」到「不准重複訂位」"
date: 2026-12-14T12:27:28+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "SQL", "PTT", "範圍型別", "EXCLUDE", "btree_gist", "WITHOUT OVERLAPS", "range_agg"]
description: "一個式子判斷兩段時間重疊、為什麼只檢查端點會漏掉「包含」、含尾與半開、NULL 結束日、daterange 的 && 與 @>、用 EXCLUDE 擋住重複訂位並實測兩個連線、PG 19.0 的 WITHOUT OVERLAPS 與 PERIOD 外鍵支援到哪，最後用掃描線算出最多同時幾個。全部在 PostgreSQL 19.0 實測。"
cover:
  image: "/images/posts/ptt08-pg19-range-overlap-exclude/ptt08-hero.png"
  alt: "兩段時間重疊的判斷式與常見錯誤寫法"
---

> **PTT 真實問題 × PG 19** 系列第 8 篇。這個系列從 PTT Database 板挑真實的發問，在 PostgreSQL 19.0 上照原樣重現、驗證，再整理成能直接用的寫法。
> 這一篇的原文：[[SQL] 挑選時間區間內重複的日期和種類](https://www.ptt.cc/bbs/Database/M.1462425466.A.4C6.html)。
> 前幾篇：[（一）同交易 DELETE 後 INSERT 唯一鍵衝突](/posts/ptt01-pg19-delete-insert-unique-violation/)、[（二）LEFT JOIN 的條件放 ON 還是 WHERE](/posts/ptt02-pg19-left-join-on-vs-where/)、[（三）GROUP BY 的不確定性](/posts/ptt03-pg19-group-by-nondeterminism/)、[（四）每組取前 N 筆](/posts/ptt04-pg19-top-n-per-group/)、[（五）用 LAG 找出變化](/posts/ptt05-pg19-lag-change-detection/)、[（六）連續區段與 NULL 往下填](/posts/ptt06-pg19-gaps-islands-fill-down/)、[（七）行列轉置](/posts/ptt07-pg19-pivot-filter-crosstab/)。

## 一個主管會問的問題

業務經理拿著一張表來問：「每個業務手上，同一天**最多同時**有幾種產品在談？哪一天？」

表很簡單：業務、產品、開始日、結束日。Amy 的 A 產品從 1 月 1 日談到 1 月 5 日，B 產品 1 月 1 日到 1 月 3 日，C 產品 1 月 4 日到 1 月 8 日，D 產品 1 月 3 日到 1 月 4 日……每個人有一堆區間，彼此疊來疊去。

發問的人想的是「把區間裡的每一天都列出來，再數」。這個做法沒錯，但問題背後其實是一個更基本、也更常出事的問題：**兩段時間到底算不算重疊？**

同一個問題換個場景，就是會議室、民宿、機台、合約、價目表：
- 同一間會議室，10:00–12:00 已經有人訂了，11:00–13:00 能不能再訂？
- 合約「還沒結束」時，結束日欄位要填什麼？
- 兩個人幾乎同時按下「訂位」，資料庫怎麼確保只有一個成功？

這篇把這些一次講完，而且每一個結論都在 PostgreSQL 19.0 上實際跑過。

## 先看結論（白話版）

1. **兩段時間重疊的判斷只要一個式子**：`a.開始 < b.結束 AND b.開始 < a.結束`。它同時處理了部分重疊、包含、被包含、完全相同。常見的錯誤寫法是「檢查 b 的開始或結束有沒有落在 a 裡面」，這會漏掉「a 整段落在 b 裡面」，還會把首尾相接誤判成重疊。
2. **先決定邊界的語意**：「3/5 結束」和「3/5 開始」算不算重疊？用半開區間 `[開始, 結束)` 就不算（最乾淨）；日期欄位若兩端都含（像原貼），就要把 `<` 換成 `<=`，或用 `daterange(開始, 結束, '[]')`。
3. **還沒結束的合約，結束日用 NULL 最誠實**，但直接拿 NULL 去比較會得到「未知」，整列被默默丟掉。用 `daterange(開始, 結束)` 最省事：NULL 結束就是「沒有上限」。
4. **PostgreSQL 有範圍型別**（`daterange`、`tstzrange` …）和運算子 `&&`（重疊）、`@>`（包含）、`-|-`（相鄰），重疊判斷不必自己拼條件。
5. **想讓資料庫「不准重複訂位」，用 EXCLUDE 限制**（需要 `btree_gist` 擴充）。實測兩個連線同時搶同一個時段：沒有限制，兩個人都訂到；有限制，第二個人會**先等待**，第一個人 COMMIT 之後失敗（錯誤碼 `23P01`），第一個人若 ROLLBACK，第二個人就成功。
6. **PG 19.0 已支援** `PRIMARY KEY (…, 期間 WITHOUT OVERLAPS)`、`UNIQUE … WITHOUT OVERLAPS` 與 `FOREIGN KEY (…, PERIOD …)`；**還不支援** PERIOD 外鍵的 ON DELETE CASCADE／SET NULL／RESTRICT，也沒有 `UPDATE … FOR PORTION OF`。
7. **「最多同時幾個」用掃描線**：每個區間拆成「開始 +1」「結束 −1」兩個事件，排序後累計；比逐日展開省事，而且同一個人同一種產品的重疊區間要先用 `range_agg` 合併，才不會重複計算。

![兩段時間重疊的判斷式與常見錯誤寫法](/images/posts/ptt08-pg19-range-overlap-exclude/ptt08-hero.png)

---

## 一、九種關係，一個式子

先用整數代替日期。把兩個半開區間 a、b 可能的關係全部列出來，比較四種常見寫法：

- **正確**：`a.s < b.e AND b.s < a.e`
- **W1（只檢查 b 的端點在 a 裡面）**：`(b.s >= a.s AND b.s < a.e) OR (b.e > a.s AND b.e <= a.e)`
- **W2（只檢查 a 的端點在 b 裡面）**：同上，但角色對調
- **W3（只檢查 b 的起點在 a 裡面）**
- **W4（半開區間卻用 `<=`）**：`a.s <= b.e AND b.s <= a.e`

| 關係 | a | b | 正確 | W1 | W2 | W3 | W4 | `&&` |
|---|---|---|---|---|---|---|---|---|
| 1 部分重疊 | 1–5 | 3–8 | 重疊 | 重疊 | 重疊 | 重疊 | 重疊 | 重疊 |
| 2 b 在 a 裡面 | 1–10 | 3–6 | 重疊 | 重疊 | **不重疊** | 重疊 | 重疊 | 重疊 |
| 3 a 在 b 裡面 | 3–6 | 1–10 | 重疊 | **不重疊** | 重疊 | **不重疊** | 重疊 | 重疊 |
| 4 完全相同 | 2–7 | 2–7 | 重疊 | 重疊 | 重疊 | **不重疊** | 重疊 | 重疊 |
| 5 首尾相接 | 1–5 | 5–8 | 不重疊 | **重疊** | **重疊** | 不重疊 | **重疊** | 不重疊 |
| 6 有空隙 | 1–4 | 6–9 | 不重疊 | 不重疊 | 不重疊 | 不重疊 | 不重疊 | 不重疊 |
| 7 b 先、a 後 | 4–9 | 1–6 | 重疊 | 重疊 | 重疊 | **不重疊** | 重疊 | 重疊 |
| 8 同起點、b 較短 | 2–9 | 2–5 | 重疊 | 重疊 | 重疊 | **不重疊** | 重疊 | 重疊 |
| 9 同終點、b 較短 | 2–9 | 6–9 | 重疊 | 重疊 | 重疊 | 重疊 | 重疊 | 重疊 |

九種關係實測：W1 錯 2 題、W2 錯 2 題、W3 錯 4 題、W4 錯 1 題，正確式與 `&&` 都是 0 題。

這就是為什麼「檢查端點有沒有落在對方裡面」不可靠：**包含**的時候，有一方的兩個端點都在對方外面。

## 二、邊界：含尾還是半開？

原貼的日期是「含頭含尾」：1 月 4 日結束的 C 產品和 1 月 3 日到 4 日的 D 產品，在 1 月 4 日那天**同時存在**，所以算重疊。這時候：

```sql
-- 含頭含尾的日期欄位：用 <=
SELECT a.product, b.product
FROM sales_prod a JOIN sales_prod b
  ON a.sales = b.sales AND a.product < b.product
 AND a.start_date <= b.end_date AND b.start_date <= a.end_date;
```

實測原貼資料裡 C（1/4～1/8）與 D（1/3～1/4）：含尾版 **重疊**，如果誤用嚴格的 `<` 則 **不重疊**（漏掉共用的那一天）。

換成範圍型別，把「含尾」寫在建構子裡：

```sql
SELECT daterange('2026-03-01', '2026-03-05', '[]');
-- [2026-03-01,2026-03-06)   日期是離散的，含尾會被規格化成半開
```

首尾相接的兩段（3/1～3/5 與 3/5～3/9）：

| 寫法 | `&&`（重疊） | `-|-`（相鄰） |
|---|---|---|
| 半開 `[)` | false | true |
| 含尾 `[]` | true | — |

**建議**：新設計的資料表用半開區間（結束日是「第一個不屬於」的那一天），首尾相接自然不重疊；含尾只留在不能改的舊欄位上。

![半開與含尾、NULL 結束日與範圍型別運算子](/images/posts/ptt08-pg19-range-overlap-exclude/ptt08-ranges.png)

## 三、結束日 NULL：還沒結束

合約還在進行中，結束日填 NULL。測試資料 5 筆：甲 [1/1, 3/1)、乙 [2/1, 還沒結束)、丙 [3/1, 5/1)、丁 [6/1, 還沒結束)、戊（去年）。

| 寫法 | 找到幾對重疊 |
|---|---|
| `a.s < b.e AND b.s < a.e`（直接比） | **0** |
| `coalesce(e, 'infinity')` | 3 |
| `coalesce(e, '9999-12-31')`（哨兵日期） | 3 |
| `a.e IS NULL OR …`（逐一補條件） | 3 |
| `daterange(s, e) &&` | 3 |

正確的 3 對是 甲乙、乙丙、乙丁（甲和丙只是首尾相接，不算）。第一種寫法 0 對的原因：只要有一邊的結束日是 NULL，整個條件是「未知」，WHERE 把它當作不成立。

`daterange(s, e)` 在 `e` 是 NULL 時顯示成 `[2026-02-01,)`，沒有上限，`upper_inf` 為 true。哨兵日期（9999-12-31）也能用，但那是「把假資料放進真欄位」，報表一不小心就會看到它。

查「2026-04-01 有效的合約」：`daterange(s, e) @> date '2026-04-01'` 回傳乙、丙，與手寫條件一致。

## 四、範圍型別的運算子與地雷

```sql
SELECT daterange('2026-01-01','2026-03-01') && daterange('2026-02-01','2026-04-01');   -- 重疊 t
SELECT daterange('2026-01-01','2026-03-01') @> date '2026-02-14';                      -- 包含某一天 t
SELECT daterange('2026-01-01','2026-02-01') -|- daterange('2026-02-01','2026-03-01'); -- 相鄰 t
SELECT daterange('2026-01-01','2026-03-01') * daterange('2026-01-15','2026-04-01');    -- 交集 [2026-01-15,2026-03-01)
```

實測的行為與錯誤：

- **tsrange 的 `[]` 不會被規格化**：`tsrange('2026-01-01 10:00','2026-01-01 12:00','[]')` 仍然是含尾（`upper_inc` 為 true）；daterange、int4range 則被轉成半開。
- **聯集與差集的結果必須連續**：不連續的 `+` 與在中間挖洞的 `-` 都會失敗，錯誤碼 `22000`（result of range union would not be contiguous／result of range difference would not be contiguous）。
- **開始大於結束**：`daterange('2026-02-01','2026-01-01')` 直接 22000（range lower bound must be less than or equal to range upper bound），所以髒資料在寫入時就被擋下。
- **空區間**（開始等於結束的半開區間）：不與任何東西重疊，但被任何範圍「包含」（`<@`）。
- 用手寫條件與 `&&` 比對九種關係，兩個方向 EXCEPT 都是 0 列。

## 五、原貼：每天最多幾種產品

回到業務經理的問題。原貼 10 列資料，Amy 5 列、Jack 5 列。照原樣建表，把每個區間用 `generate_series` 展開成天，再數：

```sql
WITH per_day AS (
  SELECT sales, d::date AS day, count(DISTINCT product) AS products
  FROM sales_prod, generate_series(start_date, end_date, interval '1 day') AS d
  GROUP BY sales, d::date
), mx AS (
  SELECT sales, max(products) AS m FROM per_day GROUP BY sales
)
SELECT p.sales, mx.m AS max_products, array_agg(p.day ORDER BY p.day) AS days
FROM per_day p JOIN mx ON mx.sales = p.sales AND p.products = mx.m
GROUP BY p.sales, mx.m;
```

| 業務 | 最多同時 | 發生在 |
|---|---|---|
| Amy | 3 種 | **2000-01-03 與 2000-01-04** |
| Jack | 2 種 | 2000-02-04 |

兩個發現：

1. **原貼期待的答案只寫了 Amy 的 1 月 4 日，實際上 1 月 3 日也是 3 種**（A、B、D 同時在談）。有並列時，要說清楚「列出全部」還是「只列一天」。
2. **Jack 2 月 4 日有 3 列資料，但只有 2 種產品**（產品 B 登記了兩段重疊的區間）。用 `count(*)` 會得到 3，必須 `count(DISTINCT product)`。實測 Jack：數列 3，數產品 2。

## 六、更省事：掃描線

逐日展開在區間很長、資料很多時很浪費。掃描線的想法：每個區間變成兩個事件，**開始那天 +1，結束隔天 −1**，依時間排序後累計，累計值就是「這個時間點有幾個區間有效」。

```sql
WITH merged AS (          -- 同一個業務、同一種產品的重疊區間先合併，才不會重複計算
  SELECT sales, product, unnest(range_agg(daterange(start_date, end_date, '[]'))) AS r
  FROM sales_prod GROUP BY sales, product
), ev AS (
  SELECT sales, lower(r) AS t, +1 AS delta FROM merged
  UNION ALL
  SELECT sales, upper(r),      -1 FROM merged
), prof AS (
  SELECT sales, t, sum(sum(delta)) OVER (PARTITION BY sales ORDER BY t) AS n
  FROM ev GROUP BY sales, t
)
SELECT * FROM prof ORDER BY sales, t;
```

Amy 的輪廓：1/1 起 2 種、1/3 起 3 種、1/4 起 3 種、1/5 起 2 種、1/6 起 1 種、1/9 起 0、1/10 起 1 種、1/12 起 0。Jack：2/4 起 2 種。最大值與逐日展開完全相同；展開後與逐日結果 EXCEPT 兩個方向都是 0 列。

`range_agg` 把同一種產品的重疊與相鄰區間先併成一段，這正是[第（六）篇](/posts/ptt06-pg19-gaps-islands-fill-down/)連續區段的範圍型別寫法。

找出**哪幾對**重疊也很簡單：

```sql
SELECT a.product AS a, b.product AS b, a.r * b.r AS shared
FROM merged a JOIN merged b
  ON a.sales = b.sales AND a.product < b.product AND a.r && b.r;
```

Amy 有 5 對：A–B 共用 [1/1, 1/4)、A–C 共用 [1/4, 1/6)、A–D 共用 [1/3, 1/5)、B–D 共用 [1/3, 1/4)、C–D 共用 [1/4, 1/5)。

![掃描線與 PG 19.0 時態限制的支援狀況](/images/posts/ptt08-pg19-range-overlap-exclude/ptt08-sweep.png)

---

## 七、不准重複訂位：EXCLUDE

資料已經進去了才發現重疊，要人工整理；最好的方法是讓資料庫根本不接受。唯一鍵限制只能比「相等」，重疊要用 EXCLUDE：

```sql
CREATE EXTENSION btree_gist;   -- contrib 套件（postgresql19-contrib）；只在要用的資料庫安裝

CREATE TABLE booking (
  room   text,
  guest  text,
  during tsrange,
  EXCLUDE USING gist (room WITH =, during WITH &&)
);
```

`room WITH =` 需要 `btree_gist` 才能放進 GiST 索引。實測：

- 同房間首尾相接（10:00–12:00 與 12:00–14:00）、不同房間同時段：**可以**。
- 同房間 11:00–13:00：

```
ERROR:  23P01: conflicting key value violates exclusion constraint "bk_ex_room_during_excl"
DETAIL:  Key (room, during)=(R1, ["2026-03-01 11:00:00","2026-03-01 13:00:00")) conflicts with existing key (room, during)=(R1, ["2026-03-01 10:00:00","2026-03-01 12:00:00")).
```

- `UPDATE` 把訂位挪到別人的時段：同樣 `23P01`。
- `INSERT … ON CONFLICT DO NOTHING` 可以用（衝突時 `INSERT 0 0`）；`ON CONFLICT (room, during) DO UPDATE` 會是 `42P10`，`ON CONFLICT ON CONSTRAINT … DO UPDATE` 是 `42809`（EXCLUDE 不支援 DO UPDATE）。
- 舊表只有「開始、結束」兩欄：`EXCLUDE USING gist (room WITH =, tsrange(s, e) WITH &&)` 用運算式即可，不必改欄位；`e < s` 會在寫入時出現 22000。
- **會被忽略的情況**：房間是 NULL 時不衝突（NULL = NULL 不是真）；空區間不衝突；沒有上限的區間會擋住之後所有的訂位。
- 取消的訂位可以不算：`EXCLUDE … WHERE (NOT cancelled)`。取消甲之後乙能訂同一個時段；再把甲改回未取消，會因 23P01 失敗。
- 對已有重疊資料的表加 EXCLUDE：`ALTER TABLE … ADD EXCLUDE` 會以 23P01 失敗（could not create exclusion constraint），要先把重疊整理掉。

## 八、兩個連線同時訂位

兩個人幾乎同時訂同一個房間。時間線（秒）：A 在 0 秒 INSERT 但**還沒 COMMIT**，B 在 1 秒 INSERT 一個重疊時段，A 在 3 秒 COMMIT。

| 情境 | 結果 |
|---|---|
| 沒有限制 | B 在 1 秒就 INSERT＋COMMIT 成功，**兩筆重疊的訂位都存在**（重疊 11:00–12:00） |
| 先 SELECT 檢查再 INSERT（READ COMMITTED） | 兩邊都檢查到 0 筆衝突，**兩筆都寫入**（檢查後寫入是經典的競態） |
| 同樣流程，SERIALIZABLE | 後寫入的 A 收到 `could not serialize access due to read/write dependencies among transactions`（可重試），只剩 B |
| EXCLUDE，A 之後 COMMIT | B 在 1 秒開始**等待**（觀察 `pg_stat_activity`：Lock／transactionid，被 A 的交易擋住），3 秒 A COMMIT 的同時 B 得到 `23P01`，只剩 A |
| EXCLUDE，A 之後 ROLLBACK | B 在 3 秒（A 回滾）才 INSERT 成功並 COMMIT，只剩 B |
| EXCLUDE，B 與 A 首尾相接 | B 不等待，1 秒就成功，兩筆都在 |

（「先檢查再寫入」的兩種情境，時序是 A 先檢查、B 檢查並 COMMIT、A 再寫入。）

重點：EXCLUDE 等的是「對方交易的結果」，不是無條件拒絕；而且**只有真的重疊才會等**。

![沒有限制與 EXCLUDE 的兩個連線時間線](/images/posts/ptt08-pg19-range-overlap-exclude/ptt08-exclude.png)

## 九、PG 19.0 的時態限制：WITHOUT OVERLAPS 與 PERIOD

PostgreSQL 18 之後，「同一個房間的價目不能有重疊期間」可以直接寫在主鍵上，不必自己拼 EXCLUDE。我在 19.0 一項一項試，不憑印象：

```sql
CREATE TABLE rate (room text, valid daterange, price int,
  PRIMARY KEY (room, valid WITHOUT OVERLAPS));

CREATE TABLE booking_rate (id int, room text, stay daterange,
  FOREIGN KEY (room, PERIOD stay) REFERENCES rate (room, PERIOD valid));
```

| 項目 | 19.0 實測 |
|---|---|
| `PRIMARY KEY (room, valid WITHOUT OVERLAPS)` | 支援。首尾相接可以；重疊 → `23P01`（constraint "rate_pkey"）；範圍欄位為 NULL → `23502` |
| `UNIQUE (room, valid WITHOUT OVERLAPS)` | 支援；`room` 為 NULL 的兩列不衝突 |
| 範圍欄位是產生欄位（`GENERATED ALWAYS AS (daterange(s, e)) STORED`）或 multirange | 都支援 |
| 直接對運算式 `UNIQUE (room, daterange(s, e) WITHOUT OVERLAPS)` | `42601` 語法錯誤；要先有一個範圍欄位 |
| 對已有重疊資料的表加 PRIMARY KEY … WITHOUT OVERLAPS | `23P01` could not create exclusion constraint |
| `FOREIGN KEY (room, PERIOD stay)`（預設 NO ACTION） | 支援。子期間 5/20～6/10 橫跨父表兩段（1/1～6/1、6/1～12/1）→ 通過；11/20～12/10 超出涵蓋 → `23503`；不存在的房間 → `23503` |
| 刪掉被引用的父列、或把父列縮短出現空隙 | `23503`；縮短但仍涵蓋 → 允許 |
| PERIOD 外鍵的 `ON DELETE CASCADE / SET NULL / RESTRICT` | **不支援**：`0A000` unsupported ON DELETE action for foreign key constraint using PERIOD |
| `UPDATE … FOR PORTION OF`、`DELETE … FOR PORTION OF` | **不支援**：`42601` 語法錯誤 |

測試時 `btree_gist` 已安裝；沒有另外驗證沒裝時的行為。

## 十、一大批資料：驗證與計畫

為了確認寫法在大資料量下仍然一致，我產生 5000 個含尾的日期區間（2024-01-01 起，平均 15.5 天，50 個群組），所有比較都用 EXCEPT 兩個方向檢查（兩邊都是 0 列才算相同）。

**重疊的對數**

| 寫法 | 對數 |
|---|---|
| 手寫 `a.s <= b.e AND b.s <= a.e` | 525,289 |
| `daterange(…,'[]') &&` | 525,289 |
| 掃描線（每個開始事件加上當時仍有效的區間數，結束事件排前面） | 525,289 |
| W1（只檢查 b 的端點） | 478,449，少了 46,840 |
| W2（含尾卻用嚴格 `<`） | 490,823，少了 34,466 |

少掉的兩個數字有明確的解釋：W1 漏掉的 46,840 正好是「a 整段落在 b 裡面」的對數；W2 漏掉的 34,466 正好是「只共用端點那一天」的對數。

**最多同時** 146 個，出現在 2024-03-11、2024-11-26、2025-07-04 三天。掃描線、逐日展開、`@>` 展開三種算法的「每天數量」互相 EXCEPT 都是 0。

**合併**：`range_agg` 與視窗函數版的合併結果相同，5000 筆合併成 700 段；合併後的涵蓋日與原始資料 EXCEPT 為 0。

**GiST 索引的計畫形狀**（只看 `EXPLAIN (COSTS OFF)`，沒有計時；6 萬筆）：

| 查詢 | 計畫 |
|---|---|
| `rng && 窗口` | Bitmap Index Scan on GiST 索引（條件在 Index Cond） |
| 手寫 `s < X AND Y < e`（只有 s 的 btree） | Bitmap Index Scan 只用得到 `s < X`，`e` 的條件變成 Filter |
| `room = 7 AND rng &&` | 複合 GiST（room, rng）：兩個條件都在 Index Cond |
| `rng @> date`、`rng -|- …` | 都走 GiST 的 Bitmap Index Scan |
| 同房間自我 JOIN 找重疊對 | Nested Loop ＋ GiST 的 Index Scan（Index Cond: room 與 &&） |
| 同樣的 JOIN 改手寫比較 | Hash Join＋Join Filter，兩邊 Seq Scan |

形狀只代表「索引能不能被用上」，不代表比較快；要談速度需要另外做效能測試，這一篇沒有。

## 十一、怎麼選

| 需求 | 建議 |
|---|---|
| 只是查詢兩段是否重疊 | 半開區間 `a.s < b.e AND b.s < a.e`，或 `daterange(…) &&` |
| 日期含頭含尾（舊欄位） | `<=`，或 `daterange(s, e, '[]')` |
| 結束日 NULL = 進行中 | `daterange(s, e)`（NULL 上界是無限） |
| 資料庫不准重疊 | 範圍欄位 ＋ `EXCLUDE USING gist`；PG 18+ 可用 `WITHOUT OVERLAPS` |
| 需要「期間外鍵」 | `PERIOD` 外鍵（預設 NO ACTION；連動刪除要自己處理） |
| 最多同時幾個、哪幾天 | 掃描線 ＋ `range_agg` 合併 |
| 並列的最大值 | 先說清楚要列出全部還是一個，再 `WHERE n = max` |

## 十二、限制與誠實聲明

- 所有結果在 Rocky Linux 10.3、PostgreSQL 19.0 上以全新建立的測試資料取得；`WITHOUT OVERLAPS` 與 PERIOD 外鍵是較新的功能，之後的版本行為可能改變。
- 這是**功能驗證**。GiST 的 EXPLAIN 只看形狀，沒有計時，沒有比較誰快。
- 原貼資料只有兩位業務十列，大表的數字（525,289 對等）是我自己產生的資料。
- 並行實驗用兩個 psql 連線，以固定的睡眠秒數控制時序，目的是重現順序，不是壓力測試。

## 延伸閱讀

- PostgreSQL 文件：[Range Types](https://www.postgresql.org/docs/current/rangetypes.html)、[Range／Multirange Functions and Operators](https://www.postgresql.org/docs/current/functions-range.html)
- [btree_gist](https://www.postgresql.org/docs/current/btree-gist.html)
- [Constraints（含 WITHOUT OVERLAPS 與 PERIOD）](https://www.postgresql.org/docs/current/ddl-constraints.html)
- [CREATE TABLE 的 EXCLUDE 與 WITHOUT OVERLAPS 語法](https://www.postgresql.org/docs/current/sql-createtable.html)

---

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
