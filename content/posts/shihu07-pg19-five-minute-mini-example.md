---
title: "石虎 × PG 19（番外）：3 列資料、5 分鐘看懂石虎——用小茶飲店迷你案例一次上手"
date: 2026-12-18T00:20:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "入門範例", "陣列統計", "SQL教學"]
description: "不談效能測試、不講底層實作——只用 3 列、每列 5 個一眼就能心算的小茶飲店數字，5 分鐘帶你一次看懂石虎（shihu）怎麼算出平均、中位數、切尾平均、眾數、加權平均、直方圖與跨天彙總。"
cover:
  image: "/images/posts/shihu07-pg19-five-minute-mini-example/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19：3 列資料 5 分鐘入門迷你案例"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 入門番外篇。
> 如果你還沒看前面 6 篇效能與原理也沒關係——這篇完全不講壓測、不講底層，只用 **3 列、每列 5 個連心算都算得出來的數字**，讓你 5 分鐘內直接體會「原來石虎就是拿來這樣用的！」。
> 所有 SQL 均在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + [shihu v0.1.0](https://github.com/bunko666-cloud/shihu)** 實跑驗證。

## 場景：一間小茶飲店 3 天的結帳紀錄

假設你幫一間手搖飲小店記帳，每天只存 **1 列**資料：一欄記這天各筆點單的「單價（`prices`）」，另一欄記對應的「杯數（`cups`）」。

我們故意只放 **3 天、每天 5 筆小數字**，並塞進兩個真實世界一定會遇到的狀況：
- **週一**：很正常的 5 筆點單 `[50, 60, 60, 70, 80]`。
- **週二**：前面 4 筆跟週一一樣，但最後多了一筆 `200` 元的特製禮盒單 `[50, 60, 60, 70, 200]`。
- **週三**：有 1 筆金額還沒入帳（`NULL`），但杯數欄已經寫了 `9`。

```sql
CREATE TEMP TABLE tea_daily (
    day_no   int,
    day_name text,
    prices   numeric[],
    cups     float8[]
);

INSERT INTO tea_daily VALUES
(1, '週一', ARRAY[50, 60, 60, 70, 80]::numeric[],       ARRAY[2, 5, 3, 2, 1]::float8[]),
(2, '週二', ARRAY[50, 60, 60, 70, 200]::numeric[],      ARRAY[2, 4, 4, 2, 1]::float8[]),
(3, '週三', ARRAY[50, 50, 60, 70, 80, NULL]::numeric[], ARRAY[3, 2, 4, 2, 1, 9]::float8[]);
```

不用 `LATERAL unnest()`、也不用再拆一張明細表，我們直接問老闆最常問的 **5 個問題**。

---

## 問題一：週二那筆 200 元大單，把均價拉歪了多少？哪個價位最常被點？

直接對 `prices` 陣列呼叫 `shihu_mean`（平均）、`shihu_median`（中位數）、`shihu_trimmed_mean(..., 0.2)`（去掉最高與最低各 20% 後的切尾平均）與 `shihu_mode`（最常出現的眾數）：

```sql
SELECT
    day_name,
    round(shihu_mean(prices), 1)                       AS 平均價,
    round(shihu_median(prices)::numeric, 1)            AS 中位數,
    round(shihu_trimmed_mean(prices, 0.2)::numeric, 1) AS 切尾平均,
    shihu_mode(prices)                                 AS 最常點價位
FROM tea_daily
ORDER BY day_no;
```

實跑結果：

```text
 day_name | 平均價 | 中位數 | 切尾平均 | 最常點價位 
----------+--------+--------+----------+------------
 週一     |   64.0 |   60.0 |     63.3 |         60
 週二     |   88.0 |   60.0 |     63.3 |         60
 週三     |   62.0 |   60.0 |     60.0 |         50
(3 rows)
```

用眼睛心算就能秒懂：
- 週二因為多了那一筆 `200`，**平均價從 64 暴衝到 88**，很容易讓老闆誤以為大家突然改喝高價茶。
- 但**中位數穩穩守在 `60.0`**，**切尾平均把頭尾（`50` 和 `200`）各切掉 1 筆後算出 `(60+60+70)/3 = 63.3`**，跟週一一模一樣——一眼就看穿週二只是被一筆大單拉偏！

---

## 問題二：如果考慮「買了幾杯」，實際每杯平均賣多少？

週三最後一筆金額是 `NULL`、杯數卻填了 `9`。用 `shihu_weighted_mean(prices, cups)`，石虎會自動把「缺金額」的那一對成對略過，絕不會把 `9` 杯誤算進分母：

```sql
SELECT
    day_name,
    round(shihu_weighted_mean(prices, cups)::numeric, 1) AS 杯數加權均價
FROM tea_daily
ORDER BY day_no;
```

實跑結果：

```text
 day_name | 杯數加權均價 
----------+--------------
 週一     |         61.5
 週二     |         70.8
 週三     |         59.2
(3 rows)
```

驗證週三：`(50*3 + 50*2 + 60*4 + 70*2 + 80*1) / (3+2+4+2+1) = 710 / 12 = 59.166...`，精準四捨五入為 **`59.2`**。

---

## 問題三：我想一行 SQL 就看完整組數字的 10 項健康檢查？

呼叫 `shihu_summary(prices)`，一次回傳筆數、空值數、總和、平均、樣本標準差、最小、Q1、中位數、Q3、最大共 10 個欄位：

```sql
SELECT s.*
FROM tea_daily, LATERAL shihu_summary(prices) AS s
WHERE day_no = 2;
```

實跑結果（週二 `[50, 60, 60, 70, 200]`）：

```text
 count | null_count | sum | mean |    stddev_samp    | min | q1 | median | q3 | max 
-------+------------+-----+------+-------------------+-----+----+--------+----+-----
     5 |          0 | 440 |   88 | 63.00793600809346 |  50 | 60 |     60 | 70 | 200
(1 row)
```

光看 `q3 = 70` 卻跳到 `max = 200`，就能馬上察覺頂端藏著一個極端值。

---

## 問題四：把週一到週三「全部合起來」，算整週真實中位數與最常點價位

前面提過，中位數不能把三天的中位數拿來平均。用 `shihu_concat_agg(prices)` 直接在查詢裡把三天陣列拼在一起，再套上石虎函式即可：

```sql
SELECT
    shihu_count(shihu_concat_agg(prices))                     AS 總筆數,
    shihu_sum(shihu_concat_agg(prices))                       AS 總金額,
    round(shihu_mean(shihu_concat_agg(prices)), 1)            AS 整週平均,
    round(shihu_median(shihu_concat_agg(prices))::numeric, 1) AS 整週中位數,
    shihu_mode(shihu_concat_agg(prices))                      AS 整週最常點
FROM tea_daily;
```

實跑結果：

```text
 總筆數 | 總金額 | 整週平均 | 整週中位數 | 整週最常點 
--------+--------+----------+------------+------------
     15 |   1070 |     71.3 |       60.0 |         60
(1 row)
```

3 天合計 15 筆有效點單（自動忽略週三的 `NULL`）、總金額 `1070`、整週中位數 `60.0`、最常點的依然是 `60` 元。

---

## 問題五：這 15 筆點單落在哪些價格帶？一秒切出直方圖

用 `shihu_histogram(陣列, 3)` 把這三天合起來的 15 筆價格自動切成 3 個等寬區間：

```sql
SELECT h.*
FROM (SELECT shihu_concat_agg(prices) AS all_prices FROM tea_daily) t,
     LATERAL shihu_histogram(t.all_prices, 3) AS h;
```

實跑結果：

```text
 bin_index | bin_low | bin_high | count |     proportion      
-----------+---------+----------+-------+---------------------
         1 |      50 |      100 |    14 |  0.9333333333333333
         2 |     100 |      150 |     0 |                   0
         3 |     150 |      200 |     1 | 0.06666666666666667
(3 rows)
```

15 筆裡有 **14 筆（93.3%）都集中在 50–100 元**，中間 100–150 元掛零，最後 150–200 元就是週二那一筆 200 元（6.7%）。

---

## 小結

把這 5 段極短的 SQL 放一起，你其實已經用完石虎最核心的日常工作流：

- **看代表值與防離群值**：`shihu_mean`、`shihu_median`、`shihu_trimmed_mean`、`shihu_mode`
- **看加權與空值安全**：`shihu_weighted_mean`
- **一行看全貌與分布**：`shihu_summary`、`shihu_histogram`
- **跨列合併再統計**：`shihu_concat_agg`

等你把這個 3 列迷你範例玩熟了，想知道背後的設計、精準度驗證與百萬筆效能實測，可以隨時接著看前面的 6 篇實戰系列，或直接到 [bunko666-cloud/shihu](https://github.com/bunko666-cloud/shihu) 下載試跑！

---

### 系列總覽
- **入門番外篇（本篇）**：3 列資料、5 分鐘看懂石虎——用小茶飲店迷你案例一次上手
1. [石虎 × PG 19（一）：告別 `LATERAL unnest()` 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（`shihu`）？](/posts/shihu01-pg19-zero-unnest-array-stats/)
2. [石虎 × PG 19（二）：一趟掃描、十項指標——`shihu_summary` 與基礎統計如何守住 `NaN` / `NULL` 邊界](/posts/shihu02-pg19-summary-dispersion-nan-guard/)
3. [石虎 × PG 19（三）：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布](/posts/shihu03-pg19-median-percentiles-histogram/)
4. [石虎 × PG 19（四）：加權平均、眾數與跨期彙總——`shihu_concat_agg` 為何比正規化明細表還快 2.39 倍](/posts/shihu04-pg19-weighted-mean-mode-concat-agg/)
5. [石虎 × PG 19（五）：深入 PG 宇宙內部——直讀 `NumericShort`/`NumericLong` 讓 `numeric[]` 逆轉提速 4.84 倍](/posts/shihu05-pg19-numeric-base10000-fast-path/)
6. [石虎 × PG 19（六）：雙引擎差分驗證與完整基準報告——Python (NumPy) × Base R × PG 19 實測總結](/posts/shihu06-pg19-dual-oracle-benchmark-guide/)
