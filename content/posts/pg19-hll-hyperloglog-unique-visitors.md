---
title: "PG extension 專欄｜hll：用 1.3 KB 數出「今天有幾個不重複的訪客」——HyperLogLog 的誤差、合併，以及三個容易踩的坑"
date: 2026-12-14T09:39:37+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "hll", "HyperLogLog", "近似計數", "不重複計數", "彙總表", "實機實測"]
categories: ["資料庫實戰"]
summary: "老闆問：「今天有幾個不重複的訪客？這週呢？這個月呢？」count(DISTINCT) 要記住每一個 ID，而且每天的人數還不能加起來。HyperLogLog（hll 擴充）只用固定約 1.3 KB 的小東西，就能把幾百萬個不同的 ID 估到誤差約 2%，而且可以合併成每週、每月。前半篇用白話講原理與情境；後半篇是 PG 19.0 ＋ hll 2.21 的實測：大小與表示法的轉換、各基數與參數的誤差（含與理論值的比較）、彙總表與滾動 7 日、交集的誤差為什麼會爆炸，以及我實測遇到的「seed 剛好等於資料長度，雜湊就壞掉」。"
---

![每天的人數不能相加：不重複人數要合併「集合」](/images/posts/pg19-hll-hyperloglog-unique-visitors/hll-story.png)

## 「今天有幾個不重複的訪客？」

上一篇[PGroonga](/posts/pg19-pgroonga-chinese-full-text-search/)之後，小樂的網站越來越熱鬧。老闆每天早上都問同一個問題（情境與數字都是模擬的）：

> 「昨天有幾個**不重複**的訪客？上週呢？這個月呢？」

小樂第一個想到的是 `SELECT count(DISTINCT user_id) FROM visits WHERE day = ...`。這句沒有錯，但是有兩個麻煩：

1. **要記住每一個 ID**。資料庫得把這一天所有訪客 ID 排序（或放進雜湊表）才數得出「不重複」。造訪紀錄是每天幾千萬筆的話，每次看報表都要重掃一次。
2. **每天的人數不能加起來**。他很快想到：「那我先算好每天的不重複人數存起來，週報就把七天加起來。」這是錯的：同一個會員週一、週二、週三都來，每天都被算一次，加起來就變成三個人。

我用模擬資料做了一次：30 天、148 萬次造訪、30 萬個會員。三種算法的「30 天不重複人數」：

| 算法 | 結果 |
|---|---|
| 把 30 天「每日不重複人數」加起來 | **1,190,060**（正解的 4.2 倍） |
| 對原始資料做 `count(DISTINCT user_id)` | 283,463（正解） |
| 把 30 天的 hll 小東西「合併」再估計 | 274,952（誤差 −3.0%） |

「不重複人數」是**集合**的性質，不是數字的性質：每天的「人」可以合併成一個大集合再數；每天的「人數」只是一個數字，已經把誰是誰丟掉了，沒辦法加。

## HyperLogLog：丟掉名單，只留下「很稀有的樣子有多稀有」

![HyperLogLog 的四個步驟](/images/posts/pg19-hll-hyperloglog-unique-visitors/hll-hero.png)

用最白話的方式講：

- 把每個 ID 用雜湊函式變成一串隨機的位元，像丟了很多次硬幣。
- 你丟硬幣丟到「連續 10 次正面」這種稀有事件，代表你大概已經丟了上千次。同理，雜湊值開頭連續很多個 0，代表你大概看過了很多不同的 ID。
- 只靠一次的「最稀有」會很不準，所以 hll 把雜湊值分到 2,048 個桶（暫存器），每桶只記自己看過最稀有的程度（5 個位元），最後把 2,048 個桶平均起來。
- 因此**大小是固定的**：2,048 × 5 bit = 1,280 bytes，不管你放進去的是 1 萬個還是 1 千萬個不同的 ID。
- 兩個 sketch 合併，就是「每個桶取比較大的那一個」——這正是為什麼每天的 sketch 可以合併成每週、每月，也可以隨時再加新資料進去。

代價是：**它是估計值**。預設參數的相對標準誤差約 1.04 ÷ √2048 ≈ **2.3%**。要多準，可以用更大的 sketch 換（log2m 加 1，大小變兩倍、誤差變成 1/√2）。

這跟專欄第二篇的[德國坦克問題](/posts/pg19-permuteseq-german-tank-problem/)是同一種精神：不需要看完全部，只要手上有一點「有結構的線索」（坦克序號、雜湊值開頭的 0），就能用統計估出總數，而且還能說出誤差大概多少。差別是坦克問題估的是「總共有幾輛」，hll 估的是「看過幾種不同的」。

## 什麼時候用、什麼時候不要用

- **適合**：儀表板、營運報表、「大概幾個人」。例如：每日／每週／每月不重複訪客、不重複搜尋字串數、不重複裝置數、廣告觸及人數。特別適合「先彙總、之後再合併」的情境。
- **不適合**：要對帳的數字、要精確到個位的數字、要列出名單、要做**交集**（兩週都來的人有幾個）。交集要用到的相減會把誤差放大，下面「交集」那一節有實測，結果比想像的糟。
- **數量小就精確**：預設最多 160 個不同值以內，hll 會直接存原始雜湊值，答案是**精確**的；超過才開始估計。

## 給工程師的深入篇

> 環境：Rocky Linux 10.3、PostgreSQL 19.0（PGDG 套件）、hll 2.21。以下輸出都是 2026-12-14 實機執行的結果；造訪資料是用亂數產生的模擬資料。**這篇沒有任何速度或吞吐量的測試**，只看大小、誤差、執行計畫與筆數。

### 0. 安裝：PG 19 直接有套件

PGDG 的 PG 19 repo 已經提供 `hll_19`（版本 2.21，和 PG 14–18 的版本相同，44 kB，沒有額外相依），不必編譯，也不需要退回 PG 18：

```bash
sudo dnf install -y hll_19      # 檔案：/usr/pgsql-19/lib/hll.so、share/extension/hll*（含 2.10 → 2.21 升級腳本）
```

```sql
CREATE EXTENSION hll;
SELECT extversion FROM pg_extension WHERE extname = 'hll';   -- 2.21
```

不需要 `shared_preload_libraries`。擴充提供：

- **型別**：`hll`（變長，儲存策略 external，不壓縮）、`hll_hashval`（8 bytes）。
- **雜湊函式**：`hll_hash_integer`、`hll_hash_bigint`、`hll_hash_smallint`、`hll_hash_text`、`hll_hash_bytea`、`hll_hash_boolean`、`hll_hash_any`（以及可選的 seed 參數）。
- **聚合**：`hll_add_agg(hashval [, log2m [, regwidth [, expthresh [, sparseon]]]])`、`hll_union_agg(hll)`；兩個都標為 parallel safe。
- **運算**：`hll_cardinality(hll)`（也可寫 `#hll`）、`hll_union(a, b)`、`||`（hll || hll 是聯集；hll || 雜湊值是加入元素）、`=`、`<>`。
- **資訊**：`hll_print`、`hll_type`、`hll_log2m`、`hll_regwidth`、`hll_expthresh`、`hll_sparseon`、`hll_schema_version`。
- 一個設定：`hll.force_groupagg`（預設 off，第 6 節）。

### 1. 基本用法

```sql
SELECT hll_cardinality(hll_add_agg(hll_hash_integer(g))) AS est, count(DISTINCT g) AS exact
FROM generate_series(1, 1000) g;
```

```text
        est        | exact
-------------------+-------
 999.7020724616214 |  1000
```

幾個小行為（實測）：

```text
hll_empty() || hll_hash_text('alice') || hll_hash_text('bob') || hll_hash_text('alice')  → 基數 2（重複的 alice 不會多算）
#(hll_empty() || hll_hash_text('alice'))                                                  → 1（# 是 hll_cardinality 的一元運算子）
hll_add_agg(...) FILTER (WHERE false)、或 generate_series(1,0) 的聚合                      → NULL（要用 COALESCE(…, hll_empty())）
hll_hash_text(NULL)                                                                        → NULL，聚合會略過 NULL
hll_union(x, NULL)                                                                         → NULL（STRICT）
```

### 2. 一個 sketch 的大小：表示法會長大，但有上限

hll 有四種內部表示法：**EMPTY → EXPLICIT → SPARSE → FULL**（`hll_type()` 回傳 1 到 4）。預設參數 `hll(11,5,-1,1)`（log2m=11、regwidth=5、expthresh=-1 即自動、sparseon=1），我一個一個元素加進去，記錄每次表示法改變的位置與 `pg_column_size`：

```text
              cfg              | first_n |   rep    | bytes
-------------------------------+---------+----------+-------
 default (11,5,-1,1)           |       0 | EMPTY    |     7
 default (11,5,-1,1)           |       1 | EXPLICIT |    15
 default (11,5,-1,1)           |     161 | SPARSE   |   321
 default (11,5,-1,1)           |     769 | FULL     |  1287
 expthresh=0 (no EXPLICIT)     |       1 | SPARSE   |     9
 expthresh=16                  |      17 | SPARSE   |    41
 sparseon=0                    |     161 | FULL     |  1287
 expthresh=0,sparseon=0        |       1 | FULL     |  1287
 log2m=10                      |      81 | SPARSE   |   152      （FULL 從 409 起，647 B）
 log2m=14                      |    1281 | SPARSE   |  2929      （FULL 從 5035 起，10247 B）
```

![sketch 的四種表示法與大小](/images/posts/pg19-hll-hyperloglog-unique-visitors/hll-repr.png)

- **EXPLICIT**：1–160 個元素，直接存每個元素的 64 位元雜湊值（每個 8 bytes），所以基數是精確的。160 這個門檻是自動算出來的：FULL 的大小 1,280 bytes ÷ 8。
- **SPARSE**：只記非零的暫存器。轉換時位元組數反而下降（1,287 → 321），之後隨著暫存器填滿增加。
- **FULL**：全部暫存器，大小固定。**FULL 大小 = regwidth × 2^log2m ÷ 8，再加 7 bytes（varlena 標頭 4 ＋ hll 標頭 3）**。

FULL 的大小，log2m（列）× regwidth（欄），單位 bytes（實測）：

```text
 log2m | registers | rw3   | rw4   | rw5   | rw6   | rw7
-------+-----------+-------+-------+-------+-------+-------
    10 |      1024 |   391 |   519 |   647 |   775 |   903
    11 |      2048 |   775 |  1031 |  1287 |  1543 |  1799
    12 |      4096 |  1543 |  2055 |  2567 |  3079 |  3591
    13 |      8192 |  3079 |  4103 |  5127 |  6151 |  7175
    14 |     16384 |  6151 |  8199 | 10247 | 12295 | 14343
    16 |     65536 | 24583 | 32775 | 40967 | 49159 | 57351
```

隨著元素增加（預設參數），n = 1,000 開始全部是 1,287 bytes，到一百萬個不同的值也還是 1,287 bytes。

**每個設定的意思：**

- `log2m`：暫存器數量 = 2^log2m。越大越準、越大；相對標準誤差 = 1.04 / √(2^log2m)。
- `regwidth`：每個暫存器幾個位元。決定「能估多大的基數」：太小會**飽和**（見第 3 節的實測）。
- `expthresh`：EXPLICIT 升級門檻。-1 = 自動（160），0 = 不用 EXPLICIT，其他必須是 2 的次方（我試了 16 可以、160 與 3 不行）。
- `sparseon`：是否使用 SPARSE（0 或 1）。

**手冊與實機的落差（我沒有回報上游）：** README 與儲存格式規格寫 log2m 可以是 4–31、regwidth 1–8；我這台 PG 19.0 上的 hll 2.21 實測：log2m 0–17 都接受（31 會報 `log2m modifier must be between 0 and 17`）、regwidth 0–7（8 會報 `between 0 and 7`；7 的 FULL 是 1,799 bytes）、expthresh 最大 16384（262,144 被拒）。要用到 log2m 超過 17 的人，請先在自己的環境試。

### 3. 誤差：實測 vs 理論 1.04/√m

**實驗設計**：每次試驗用不同的 ID 集合、不同的雜湊 seed；事件流把每個 ID 重複 3 次（一千萬那一組不重複），同一個查詢同時算 `hll_cardinality` 與 `count(DISTINCT)`（所有試驗的精確值都等於預期的 n）。**預設 hll(11,5)**，理論相對標準誤差 2.30%：

```text
        n | trials | 平均誤差% | RMS 誤差% | 最大絕對誤差%
----------+--------+-----------+-----------+--------------
      100 |     30 |      0.00 |      0.00 |          0.00    ← EXPLICIT，精確
    1,000 |     30 |     -0.40 |      1.22 |          2.14
   10,000 |     30 |     -0.22 |      1.59 |          3.84
  100,000 |     30 |      0.17 |      2.00 |          4.16
1,000,000 |     10 |      1.00 |      2.48 |          6.05
10,000,000 |     3 |      0.95 |      2.71 |          3.96
```

RMS 與理論 2.30% 吻合（樣本不多，所以 1.2–2.7% 之間浮動是正常的）。**最大誤差可以到 4–6%**：「約 2%」是標準差，不是保證上限。

接著固定 n = 100,000、regwidth = 5，掃 log2m（每個 30 次試驗）：

![誤差與 log2m：理論與實測](/images/posts/pg19-hll-hyperloglog-unique-visitors/hll-error.png)

```text
 log2m |     m | 理論 1.04/√m | 實測 RMS | 最大絕對 | FULL 大小
-------+-------+--------------+----------+----------+----------
     4 |    16 |       26.00% |   20.70% |   44.10% |     17 B
     8 |   256 |        6.50% |    6.40% |   14.34% |    167 B
    10 |  1024 |        3.25% |    2.72% |    6.00% |    647 B
    11 |  2048 |        2.30% |    2.00% |    4.16% |  1,287 B
    12 |  4096 |        1.63% |    1.41% |    3.15% |  2,567 B
    14 | 16384 |        0.81% |    0.66% |    1.60% | 10,247 B
    15 | 32768 |        0.57% |    1.09% |    2.03% | 20,487 B
    16 | 65536 |        0.41% |    0.31% |    0.96% | 40,967 B
```

（完整 13 個點都畫在圖裡。）log2m = 15 那一點偏高：此時 n/m ≈ 3，接近 HyperLogLog 從「小範圍修正」切到一般估計式的交界，我猜是這個原因，但沒有進一步驗證。

**regwidth 太小會飽和**（log2m = 11，每格 3 次試驗）：

```text
 regwidth |          n | 平均估計值 | 平均誤差%
----------+------------+------------+----------
        3 |    100,000 |    150,085 |   +50.09
        3 |  1,000,000 |        NaN |      NaN
        3 | 10,000,000 |        NaN |      NaN
        4 |    100,000 |     99,519 |    -0.48
        4 |  1,000,000 |  1,019,163 |    +1.92
        4 | 10,000,000 | 11,736,146 |   +17.36
        5 |  10,000,000 | 10,094,988 |    +0.95
```

regwidth 3 在十萬筆就偏離 50%，一百萬筆就回傳 `NaN`；regwidth 4 撐到百萬沒事，一千萬就偏 17%。預設 5 在一千萬時還正常。要估十億以上的基數，用 5 以上並請自己驗證。

### 4. 彙總表：每日 sketch → 每週、每月、滾動 7 日

模擬資料：30 天，每天 4–6 萬次造訪，30 萬個會員，活躍度偏斜（有些人天天來）。

```sql
BEGIN;
CREATE TABLE visits   (day date NOT NULL, user_id int NOT NULL);
CREATE TABLE daily_uv (day date PRIMARY KEY, uv hll NOT NULL);
-- ... 填入 visits（共 1,484,500 列）...
INSERT INTO daily_uv
SELECT day, hll_add_agg(hll_hash_integer(user_id)) FROM visits GROUP BY day;
COMMIT;
```

大小比較：

```text
 visits 原始表：51 MB（1,484,500 列）
 daily_uv：30 列、每列 1,287 bytes（全部是 FULL），含主鍵索引共 88 kB（資料本身 40 kB）
```

**週報**：直接把七天的 sketch 合併：

```sql
SELECT date_trunc('week', day) AS wk, hll_cardinality(hll_union_agg(uv)) AS uv
FROM daily_uv GROUP BY 1 ORDER BY 1;
```

我以 11/01 起每 7 天為一週，對照三種算法：

```text
 週 | 起日       | 每日人數加總（錯） | 精確 | hll 合併 | 誤差
----+------------+--------------------+---------+----------+--------
  0 | 2026-11-01 |            241,620 | 152,677 |  146,292 | -4.18%
  1 | 2026-11-08 |            266,070 | 163,171 |  159,424 | -2.30%
  2 | 2026-11-15 |            289,645 | 172,296 |  172,525 | +0.13%
  3 | 2026-11-22 |            312,950 | 181,231 |  178,859 | -1.31%
```

**滾動 7 日**（儀表板最常見）：視窗函式搭配 `hll_union_agg` 直接可用：

```sql
SELECT day, hll_cardinality(hll_union_agg(uv) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)) AS uv_7d
FROM daily_uv;
```

和每個視窗的精確值比對：30 個視窗**最大絕對誤差 5.12%、平均 2.07%**（第一天只有一天資料，誤差 −4.83%；之後逐漸回到 0–3%；11/30 是 −0.28%）。

**一個容易忽略的地方：** 這個彙總表的每一天都用同一個雜湊（seed 0），所以同一個會員在每一天都落在同一個暫存器，誤差在各天之間是**相關**的：聯集也不會自動「平均掉」誤差，上表連續幾週偏低就是這個原因。也就是說合併不會讓誤差變小，只是不會變大。

**「今天的新訪客」**可以寫成「前面所有天的聯集再加上今天」減去「前面所有天的聯集」：

```text
 日期       | 今日不重複 | 新訪客（hll） | 新訪客（精確）
------------+-----------+---------------+--------------
 2026-11-01 |    31,381 |        31,381 |        32,972
 2026-11-02 |    33,242 |        25,534 |        27,012
 2026-11-03 |    32,413 |        23,137 |        23,339
 2026-11-06 |    34,194 |        14,741 |        16,276   ← 誤差 −9.4%
```

兩個估計值**相減**，誤差會被放大（11/06 的新訪客偏低 9.4%）。這個現象在下一節的交集會更嚴重。

**執行計畫**（不看時間）：

```text
GROUP BY day 建每日 sketch：   HashAggregate → Seq Scan on visits
SET hll.force_groupagg = on：  GroupAggregate → Sort (Sort Key: day) → Seq Scan on visits
滾動視窗：                     WindowAgg (ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) → Index Scan using daily_uv_pkey
單一聚合（整張表）：           Finalize Aggregate → Gather (Workers Planned: 2) → Partial Aggregate → Parallel Seq Scan
```

聚合支援平行（聚合函式是 parallel safe），也能走 HashAggregate；如果你的分組數很多（每個 key 一個 sketch），HashAggregate 的記憶體用量可能很大，`hll.force_groupagg = on` 可以強迫改走 GroupAggregate（需要排序）。我沒有測它在大量分組下的記憶體差異。

### 5. 交集：用 |A| + |B| − |A ∪ B|，誤差會爆炸

hll 沒有交集運算，常見做法是容斥原理：|A ∩ B| = |A| + |B| − |A ∪ B|。三個都是估計值，誤差來自 **A 與 B 的大小**，不是來自交集的大小。我讓 A = 100 萬個 ID、B = 100 萬個 ID，兩者重疊不同比例，每組 10 次試驗：

```text
 log2m | 重疊     | 真實交集 | 平均估計 | 估計範圍           | 平均絕對誤差 / 真實值 | 估計為負數
-------+----------+----------+----------+--------------------+----------------------+-----------
    11 | 50%      |  500,000 |  495,854 | 458,213 … 532,668  |                 4.1% | 0/10
    11 | 10%      |  100,000 |   98,204 |  46,583 … 173,489  |                29.8% | 0/10
    11 | 1%       |   10,000 |    1,507 | -57,337 … 105,645  |               388.7% | 6/10
    11 | 0.1%     |    1,000 |   -7,218 | -64,278 …  98,192  |             3925.3% | 7/10
    14 | 50%      |  500,000 |  497,323 | 480,628 … 517,545  |                 2.1% | 0/10
    14 | 10%      |  100,000 |  100,246 |  77,915 … 119,346  |                11.5% | 0/10
    14 | 1%       |   10,000 |    8,907 | -11,738 …  27,637  |               124.3% | 3/10
    14 | 0.1%     |    1,000 |     -310 | -21,007 …  20,109  |              1265.1% | 5/10
```

重疊 1% 的時候，用預設大小的 sketch 估出來的交集可以是 −57,337。重點：誤差大約是兩個集合各 1–2% 的量級（約 ±2 萬到 ±4 萬），要看交集本身比這個量級大多少。把 sketch 加大（log2m 14）會好一些，但也只是把門檻往下推。

**有一個特例是安全的：** 小集合完全落在大集合裡（B = 1 萬個，全部包含在 A = 100 萬個之中），真實交集 10,000，估計平均 10,099（log2m 11，平均絕對誤差 1.3%）、log2m 14 是 0.3%。因為這時 A ∪ B = A，sketch 完全相同，誤差只剩 B 自己。

結論：**不要用 hll 做小比例的交集**（例如「連續兩週都來的人」「兩個廣告觸及的重疊人數」）。需要精確的交集時，要用其他工具（例如 roaring bitmap 這類精確集合），或是另外留一份精確資料。

### 6. 雜湊的坑

hll 本身不負責雜湊：你必須把值轉成 `hll_hashval` 再放進去，而且**所有要合併的 sketch 必須使用同樣的雜湊函式與 seed**。

**(a) 混用雜湊函式：靜默地變成兩倍。**

```sql
SELECT hll_cardinality(hll_union(
  (SELECT hll_add_agg(hll_hash_integer(g)) FROM generate_series(1,1000) g),
  (SELECT hll_add_agg(hll_hash_bigint(g))  FROM generate_series(1,1000) g)));   -- 1985，不是 1000
```

同一批 ID 1..1000，一個用 `hll_hash_integer`、一個用 `hll_hash_bigint`，合併後得到 **1,985**；同一個函式是 1,000。不同 seed（1 和 2）合併得到 2,030。整數 42 和文字 '42' 當然也是兩個不同的值（基數 2）。**建議：欄位型別一旦選定，就把雜湊函式寫在同一個 view 或函式裡**。

**(b) 正規化是你的責任。** `'Alice'`、`'alice'`、`'alice '`、`'ALICE'` 直接雜湊會是 4 個，先 `lower(btrim())` 再雜湊是 1 個。

**(c) seed 剛好等於資料長度，雜湊會退化（我這次實測的意外發現）。** 我第一次跑精度實驗時，種子 1 到 30 的試驗裡，有一組在 n = 10 萬與 100 萬都得到「約 1,420」（誤差約 −98.6% 與 −99.9%）。追查之後發現：

```text
 型別           | seed | 10 萬個不同值的估計值
----------------+------+----------------------
 smallint       |    2 |  1,420
 integer        |    4 |  1,420          （seed 0 → 101,045）
 bigint         |    8 |  1,420          （seed 0 → 96,663）
 text，長度 5–8  | 長度 |  1,420          （seed 0 → 約 10 萬；長度 9 以上沒事）
```

也就是說，**當 seed 恰好等於鍵的位元組長度（長度 8 位元組以內）時，所有雜湊值的最低位元都是 0（我檢查了 10,000 個值，全部是偶數），估計值固定崩到 1,420。** 預設 seed 0 沒有這個問題；我猜原因是雜湊最後一步的「再混入長度」與 seed 相消，但這只是推測，我沒有讀原始碼驗證，也沒有向上游回報。實務上：**用預設的 seed 0；若真的需要換 seed，請先拿一批已知基數的資料測一次估計值是否正常**。

**(d) 連號整數直接當雜湊值。** `hll_hashval(bigint)` 依名稱與文件是直接把數字當成雜湊值（我沒有讀原始碼確認），並不會幫你雜湊。我拿 1 到 100,000 的連號直接放進去，得到 94,492（正常雜湊是 96,663），出乎意料地沒有爆掉，但我沒有找出原因，所以不要依賴這個結果，一律先雜湊。

**(e) 參數不同的 sketch 不能合併，但至少會報錯**（不是靜默）：

```text
union log2m 11 + 12            → ERROR: register count does not match: source uses 4096 and dest uses 2048
union regwidth 5 + 4           → ERROR: register width does not match: source uses 4 and dest uses 5
union expthresh/sparseon 不同  → ERROR: explicit threshold does not match: source uses 0 and dest uses -1
hll(11,5) 塞進 hll(12,5) 欄位   → ERROR: register count does not match
```

所以**彙總表的欄位請宣告完整型別**，例如 `uv hll(12,5)`，讓不一致的寫入在寫入時就失敗。

另外 `hll_hash_any` 對 uuid、timestamptz、numeric、float8 都不報錯（我只測有沒有錯誤，沒測語意）；跨系統傳遞時，**最穩的做法是你自己把值轉成固定格式的文字，再用 `hll_hash_text`**。

### 7. 儲存格式與文字輸出

`hll` 的文字輸出是十六進位的二進位內容，輸入同樣的字串可以還原，所以 `pg_dump` 與 COPY 都能往返：

```text
SELECT hll_empty();                                  → \x118b7f
SELECT hll_empty() || hll_hash_integer(1);           → \x128b7f 8895a3f5af28cafe    （標頭 3 bytes ＋ 一個 8 bytes 雜湊值）
SELECT '\x128b7f8895a3f5af28cafe'::hll;              → 基數 1，且與上面相等
```

標頭三個位元組（與公開的 hll 儲存格式規格一致）：`0x12` = 版本 1／型別 2（EXPLICIT）；`0x8b` = (regwidth−1) 放前三位元（4 → regwidth 5）、log2m 放後五位元（11）；`0x7f` = SPARSE 開啟旗標，加上 EXPLICIT 門檻（63 = 自動）。`hll_print()` 可以讓人讀懂：

```text
EMPTY, nregs=2048, nbits=5, expthresh=-1(160), sparseon=1
```

因為格式是公開規格，其他語言或資料庫（例如規格相同的實作）理論上可以讀同一份；但**不同系統即使讀得懂格式，雜湊函式不同就不能合併**，這件事我沒有測試。

### 8. 與其他做法的簡單比較（沒有測試）

- `count(DISTINCT)`：精確，但要排序或雜湊整份資料、不能合併。
- 預先算好每天精確的 ID 集合（陣列或 roaring bitmap）：可以精確合併與做交集，但每天的大小隨人數成長。
- 其他近似結構（例如 Apache DataSketches 的 Theta／HLL sketch）：理論上 Theta sketch 可以直接做交集；t-digest 則是估計分位數，不是估計不重複數。這些我都沒有在這台機器上測，這裡只提醒有這些選擇。

### 9. 手冊與實測的落差，以及必須記住的限制

1. 參數範圍與手冊不一致（第 2 節）。
2. **誤差是「標準差」不是上限**：預設 log2m=11 的 RMS 約 2%，但單次可以到 4–6%（第 3 節）。
3. 合併不會讓誤差變小；同一個雜湊的各天誤差是相關的（第 4 節）。
4. 交集與「相減」會放大誤差，小比例重疊根本不可用（第 4、5 節）。
5. regwidth 太小會飽和甚至回傳 NaN（第 3 節）。
6. 雜湊函式與 seed 必須全系統一致；seed 與資料長度相同會讓雜湊退化（第 6 節）。
7. 沒有做任何速度、吞吐量或記憶體用量的測試；PG 19 上的版本 2.21 是 PGDG 打包的版本。

### 在你自己的 PG 上重現

```sql
BEGIN;
CREATE EXTENSION hll;
CREATE TABLE visits (day date NOT NULL, user_id int NOT NULL);
INSERT INTO visits
SELECT DATE '2026-11-01' + d, 1 + floor(300000 * power(random(), 2.5))::int
FROM generate_series(0, 29) d, generate_series(1, 40000) v;
CREATE TABLE daily_uv (day date PRIMARY KEY, uv hll(11,5) NOT NULL);
INSERT INTO daily_uv SELECT day, hll_add_agg(hll_hash_integer(user_id)) FROM visits GROUP BY day;
COMMIT;
BEGIN;
SELECT (SELECT count(DISTINCT user_id) FROM visits)                    AS exact_30d,
       hll_cardinality((SELECT hll_union_agg(uv) FROM daily_uv))        AS hll_30d,
       (SELECT sum(c) FROM (SELECT count(DISTINCT user_id) c FROM visits GROUP BY day) s) AS sum_of_daily_wrong;
COMMIT;
```

## 連結與資料來源

- hll：[GitHub（citusdata/postgresql-hll）](https://github.com/citusdata/postgresql-hll)、[HyperLogLog 論文（Flajolet 等，2007）](https://algo.inria.fr/flajolet/Publications/FlFuGaMe07.pdf)、[Aggregate Knowledge 的儲存格式規格](https://github.com/aggregateknowledge/hll-storage-spec)
- 專欄其他篇：[上一篇 PGroonga](/posts/pg19-pgroonga-chinese-full-text-search/)、[permuteseq 與德國坦克問題](/posts/pg19-permuteseq-german-tank-problem/)、[pg_trgm × pg_bigm](/posts/pg19-pg-trgm-typo-tolerant-search/)、[pgcrypto](/posts/pg19-pgcrypto-protect-national-id/)、[icu_ext](/posts/pg19-icu-ext-roc-era-chinese-numerals/)
- 文中訪客資料為模擬資料。

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · hll 2.21 · 精度與大小驗證，無效能測試。*
