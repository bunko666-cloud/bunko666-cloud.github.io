---
title: "負零與無限日期：可攜版的對照測試，抓到了 Rust 版的邊界錯誤（heixiong / lanque 0.1.1）"
date: 2026-12-18T14:10:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "lanque", "台灣藍鵲", "可攜版", "對照測試", "Kendall", "負零", "infinity", "邊界案例", "台灣原生動物擴充系列"]
description: "替 Rust 擴充寫純 SQL / PL/pgSQL 可攜版時，用 Python 與 R 參考實作做對照測試，結果抓到 Rust 版兩個邊界錯誤：Kendall τb 沒把 -0 和 0 當同分，以及無限日期 infinity 被當成一般數字計算。本文用白話說明原因，再展示修正、回歸測試與 0.1.0 升級到 0.1.1 的驗證。"
cover:
  image: "/images/posts/heixiong-lanque-011-edge-case-fixes/edge-fix-hero.png"
  alt: "負零與無限日期：heixiong · lanque 0.1.1 邊界案例修正"
---

小美在整理一份感測器資料，裡面有一個讀值剛好是零，但因為前面的減法，它在資料庫裡存成了「負零」（`-0`）。她用[台灣黑熊（heixiong）](/posts/heixiong01-pg19-bivariate-array-stats/)的 `heixiong_kendall` 算等級相關，得到 `-1`，也就是「完全負相關」。她有點懷疑，拿同一組數字到 R 裡算，R 給的卻是 `-0.9128709291752769`。兩個答案都看起來合理，到底誰對？

這件事不是小美先發現的。我們替 Rust 擴充寫「可攜版」（純 SQL / PL/pgSQL 版本，給 RDS、Cloud SQL 這類託管服務用）時，會把同一批案例同時丟給 Python 參考實作、R、Rust 版和可攜版，逐筆比對。就是這套對照測試，抓到了 Rust 版的兩個邊界錯誤：一個是負零，一個是無限日期 `infinity`。這篇文章記錄這兩個錯誤從哪裡來、怎麼修，以及 0.1.1 版怎麼驗證。

## 白話版：兩個小地方，兩個大教訓

### 教訓一：負零和零，是同一個數

電腦用 IEEE-754 浮點數存小數，零有兩種寫法：`0` 和 `-0`。它們的位元不一樣，但數值相等，`-0 = 0` 在一般比較中是成立的。

Kendall τb 在計算時，要把資料「排序」後再數有幾對同分。問題出在 Rust 的一種排序方式 `total_cmp`：它是為了讓所有浮點數都有固定順序而設計的，所以刻意把 `-0` 排在 `0` 前面。排序用「`-0` 比 `0` 小」，判斷同分卻用「`-0` 等於 `0`」，兩套規則兜不起來。結果在同分的那一段裡，順序亂了，多算了一對「不一致」，答案就被拉到 `-1`。

修好之後，Rust 版、R、Python 和可攜版都得到 `-0.9128709291752769`。

### 教訓二：無限遠的日期，沒有星期幾

PostgreSQL 的日期型別有兩個特別的值：`infinity` 和 `-infinity`，代表「無限遠的未來」和「無限遠的過去」。

[台灣藍鵲（lanque）](/posts/lanque01-pg19-business-calendar-sla-overview/)的營業日函式，內部把日期換成「距離 2000-01-01 幾天」的整數。無限日期在內部剛好是整數的最大值和最小值，於是 0.1.0 把它們當成普通日期繼續算，結果有的溢位、有的繞回，甚至出現「無限遠的那天是不是營業日」這種沒有意義的答案。可攜版走的是 PostgreSQL 的日期運算，遇到超出範圍就報錯，或得到另一個錯誤結果。兩邊不一致，而且`lanque_business_days_series` 如果上界是 `infinity`，會試著列出幾十億天，把記憶體用光。

0.1.1 的做法很單純：**只要純量日期或時間戳是無限值，就直接回報清楚的錯誤**。無限的日期沒有星期幾，也算不出營業日數，與其回傳一個任意的數字，不如明確告訴使用者這個輸入不支援。

| 輸入 | 0.1.0 Rust 版 | 0.1.0 可攜版 | 0.1.1（兩邊相同） |
|---|---|---|---|
| `lanque_is_business_day('infinity')` | `true` | `false` | 錯誤 22008 |
| `lanque_next_business_day('infinity')` | `infinity` | `-infinity` | 錯誤 22008 |
| `lanque_business_days_between('-infinity', '2026-01-01')` | `-1533910105` | `1533923676` | 錯誤 22008 |
| `lanque_add_business_days('infinity', -1)` | `5881610-07-10` | `date out of range` | 錯誤 22008 |
| `lanque_sla_minutes('2026-01-05', 'infinity')` | 有回傳值 | `bigint out of range` | 錯誤 22008 |
| `lanque_business_days_series('2026-01-01', 'infinity')` | 可能耗盡記憶體 | 可能耗盡記憶體 | 錯誤 22008 |

有一個例外要說清楚：時間區間 `tstzrange` 的「無界端點」，例如 `[2026-01-01,)`，意思是「這一側沒有邊界」。這是區間型別本來就有的功能，五個區間函式仍然支援。

## 技術版：根因、修正與驗證

> 驗證環境：Debian GNU/Linux 13 (trixie)，x86_64，PostgreSQL 19.0 (Debian 19.0-2.pgdg13+1)，rustc 1.100.1，cargo-pgrx 0.19.5（pgrx 0.19.5），R 4.5.0，pg_tle 1.5.3。只做功能驗證，沒有做效能測試。

### 1. heixiong：Kendall τb 的排序規則

0.1.0 的核心程式碼（節錄）：

```rust
// 排序：total_cmp 把 -0.0 排在 +0.0 前面
pairs.sort_unstable_by(|a, b| a.0.total_cmp(&b.0).then_with(|| a.1.total_cmp(&b.1)));
// 判斷同分：IEEE-754 的 ==，-0.0 == 0.0 成立
while j < n && pairs[j].0 == pairs[i].0 { j += 1; }
```

以 x = `[-0, 0, 1, 2]`、y = `[3, 2, 1, 0]` 為例，總配對數 n0 = 6：

- 正確情況：x 同分的那一段依 y 排成 `(0, 2)`、`(-0, 3)`，逆序數 5，x 同分 1 對，τb = -5 ÷ √30 ≈ -0.9128709291752769。
- 0.1.0：`total_cmp` 讓 `(-0, 3)` 排在 `(0, 2)` 前面，逆序數變成 6，分子 -7，結果小於 -1，被限制在 -1。

0.1.1 新增一個比較函式，改用 IEEE-754 的順序，讓排序和同分判斷用同一套規則：

```rust
fn cmp_f64(a: f64, b: f64) -> core::cmp::Ordering {
    a.partial_cmp(&b).unwrap_or(core::cmp::Ordering::Equal)
}
```

我們也檢查了其他用 `total_cmp` 排序的地方：Spearman 平均秩、Mann-Whitney 合併秩、IQR／MAD 離群值。這些地方排序後是用 `==` 分組，而 `-0` 和 `0` 在 `total_cmp` 下本來就相鄰，所以 0.1.0 的結果是對的。為了讓規則一致，0.1.1 也一併換成 `cmp_f64`。

回歸案例：

```sql
SET statement_timeout = '30s';
SET temp_file_limit = '1GB';

SELECT heixiong_kendall(ARRAY['-0'::float8, 0, 1, 2], ARRAY[3,2,1,0]::float8[]) AS kendall_f8;
-- 0.1.0: -1
-- 0.1.1: -0.9128709291752769

SELECT heixiong_kendall(ARRAY['-0'::numeric, 0, 1, 2], ARRAY[3,2,1,0]::numeric[]) AS kendall_num;
-- 0.1.1: -0.9128709291752769

SELECT heixiong_kendall(ARRAY[3,2,1,0]::float8[], ARRAY['-0'::float8, 0, 1, 2]) AS kendall_y_tie;
-- 0.1.1: -0.9128709291752769（同分在 y 上也一樣）
```

用 R 對照：

```r
cor(c(-0, 0, 1, 2), c(3, 2, 1, 0), method = "kendall")
# [1] -0.9128709
```

對照測試組（可攜版開發時建立的 1458 個案例）結果：

| 比較 | 0.1.0 | 0.1.1 |
|---|---|---|
| Python 參考 vs Rust | 1457 / 1458 | 1458 / 1458 |
| Python 參考 vs 可攜版 | 1458 / 1458 | 1458 / 1458 |
| Rust vs 可攜版不一致 | 1 | 0 |

可攜版 heixiong_portable 本來就是對的，所以維持 0.1.0。

### 2. lanque：無限日期與時間戳

0.1.1 在每個接受日期或時間戳的函式入口檢查無限值，錯誤碼是 SQLSTATE `22008`：

```sql
SET statement_timeout = '10s';
SET temp_file_limit = '1GB';
\set VERBOSITY verbose

SELECT lanque_next_business_day('infinity');
-- ERROR:  22008: lanque_next_business_day: infinite date is not supported (argument "d")
-- DETAIL:  Pass a finite date instead of 'infinity' or '-infinity'.

SELECT lanque_sla_minutes('2026-01-05', 'infinity');
-- ERROR:  22008: lanque_sla_minutes: infinite timestamp is not supported (argument "end_ts")

SELECT lanque_is_business_day('2026-01-05', ARRAY['infinity']::date[]);
-- ERROR:  22008: lanque_is_business_day: infinite date is not supported (argument "holidays")

SELECT * FROM lanque_business_days_series('2026-01-01', 'infinity');
-- ERROR:  22008: lanque_business_days_series: infinite date is not supported (argument "end_d")
```

規則整理如下：

| 函式 | ±∞ 純量輸入 | 假日／補班陣列中的 ±∞ |
|---|---|---|
| `lanque_is_business_day`、`lanque_add_business_days`、`lanque_next_business_day` | 錯誤 22008 | 錯誤 22008 |
| `lanque_business_days_between`、`lanque_business_days_series` | 錯誤 22008 | 錯誤 22008 |
| `lanque_month_end_business_day` | 不接受日期參數 | 錯誤 22008 |
| `lanque_sla_minutes`、`lanque_sla_add_minutes`、`lanque_is_working_time`、`lanque_sla_breach_minutes` | 錯誤 22008 | 錯誤 22008 |
| `lanque_tw_holidays`、`lanque_tw_makeup_days` | 只接受整數年份，不受影響 | 不適用 |
| 五個 `lanque_range_*` 區間函式 | 無界端點維持支援 | 不適用 |

區間函式的無界端點：

```sql
SELECT lanque_range_merge(ARRAY['(,2026-01-02)', '[2026-01-01,)']::tstzrange[]);
-- {"(,)"}
SELECT lanque_range_overlap_seconds(ARRAY['(,2026-01-02)']::tstzrange[], ARRAY['[2026-01-01,)']::tstzrange[]);
-- 86400
```

驗證結果：

- 對照測試組 20,314 個案例：Python 參考 vs Rust 20314 / 20314，Python 參考 vs 可攜版 20314 / 20314，Rust vs 可攜版 20314 / 20314，失敗 0。
- 新增 27 個無限輸入案例：Rust 0.1.1 與 lanque_portable 0.1.1 的 SQLSTATE 和錯誤訊息完全相同。可攜版在 plain 腳本、檔案系統 `CREATE EXTENSION`、pg_tle 三種安裝方式，以及從 0.1.0 升級的資料庫上都驗過。

### 3. 從 0.1.0 升級到 0.1.1

三個擴充都附上升級腳本 `--0.1.0--0.1.1.sql`。heixiong 和 lanque 這次沒有變更 SQL 物件，修正都在共享函式庫裡，所以升級腳本只是空的說明；lanque_portable 的升級腳本會新增 4 個內部輔助函式，並取代受影響函式的內容。

```sql
SELECT extname, extversion FROM pg_extension WHERE extname IN ('heixiong', 'lanque');
--  heixiong | 0.1.0
--  lanque   | 0.1.0
ALTER EXTENSION heixiong UPDATE TO '0.1.1';
ALTER EXTENSION lanque UPDATE TO '0.1.1';
SELECT extname, extversion FROM pg_extension WHERE extname IN ('heixiong', 'lanque');
--  heixiong | 0.1.1
--  lanque   | 0.1.1
```

| 擴充 | 升級方式 | 結果 |
|---|---|---|
| heixiong | `ALTER EXTENSION heixiong UPDATE TO '0.1.1'` | 成功，38 個函式都在 |
| lanque | `ALTER EXTENSION lanque UPDATE TO '0.1.1'` | 成功，17 個函式都在 |
| lanque_portable（檔案系統） | `ALTER EXTENSION lanque_portable UPDATE TO '0.1.1'` | 成功 |
| lanque_portable（pg_tle 1.5.3） | 先用 `pgtle.install_update_path` 註冊升級路徑，再 `ALTER EXTENSION` | 成功 |

## 結語

可攜版原本是為了讓託管服務也能用這些函式，但它帶來的對照測試還有另一個好處：同一批案例交給幾套獨立的實作去算，只要有一套在邊界上處理得不一樣，就會立刻被看見。負零和無限日期都是平常很少碰到的輸入，卻剛好暴露出「排序規則」和「特殊值」這兩個容易忽略的地方。

- [heixiong v0.1.1](https://github.com/bunko666-cloud/heixiong/releases/tag/v0.1.1)
- [lanque v0.1.1](https://github.com/bunko666-cloud/lanque/releases/tag/v0.1.1)
- [lanque_portable v0.1.1](https://github.com/bunko666-cloud/lanque_portable/releases/tag/v0.1.1)

## 後續更新（2026-12-18）

對照測試時還發現一個風格不一致的地方：lanque 有些函式不是 STRICT，傳入 NULL 會直接報錯。這時 Rust 版回報的是 `XX000: argument N must not be null`，可攜版 lanque_portable 回報的是 `P0001: argument N must not be null`，訊息只寫參數的位置編號，而且兩邊的 SQLSTATE 不同。

這次把兩邊統一成同一個寫法：不允許為 NULL 的參數若傳入 NULL，一律回報 SQLSTATE `22004`（null_value_not_allowed），訊息寫出函式名稱和參數名稱：

```sql
SELECT lanque_is_business_day(NULL);
-- 0.1.1  Rust 版：  ERROR:  XX000: argument 0 must not be null
-- 0.1.1  可攜版：   ERROR:  P0001: argument 0 must not be null
-- 0.1.2  兩版相同： ERROR:  22004: lanque_is_business_day: argument "d" must not be NULL
```

原本傳 NULL 會回傳 NULL 的 STRICT 函式維持不變，NULL 的 `holidays` / `makeup_days` 也仍視為空陣列。其他四個擴充（shihu、shihu_portable、heixiong、heixiong_portable）的函式都是 STRICT，傳入 NULL 一律回傳 NULL，沒有這種差異，所以沒有修改。

驗證結果（PostgreSQL 19.0，只做功能驗證）：

- 對照測試組 20,314 個案例：Python 參考 vs Rust、Python 參考 vs 可攜版、Rust vs 可攜版，都是 20314/20314。
- 逐一檢查 17 個函式的 68 個參數位置：Rust 版與可攜版的結果、SQLSTATE 與訊息 68/68 相同。
- 新增 56 項 NULL 參數回歸案例，全新安裝與從 0.1.1 升級的資料庫都是 56/56 符合預期。
- `ALTER EXTENSION ... UPDATE TO '0.1.2'`：lanque，以及 lanque_portable 的檔案系統安裝與 pg_tle 安裝，都從 0.1.1 升級成功。

- [lanque v0.1.2](https://github.com/bunko666-cloud/lanque/releases/tag/v0.1.2)
- [lanque_portable v0.1.2](https://github.com/bunko666-cloud/lanque_portable/releases/tag/v0.1.2)
