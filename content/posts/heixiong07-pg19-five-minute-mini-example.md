---
title: "台灣黑熊 × PG 19（番外）：3 列資料、5 分鐘看懂台灣黑熊——用讀書時間與考分迷你案例一次上手"
date: 2026-12-18T06:52:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "入門教學", "線性回歸", "相關係數"]
description: "不想一開始就看 5 萬列基準測試與統計公式？這篇用 3 位學生、每人 4 次小考的超迷你數字，5 分鐘帶你用心算驗證台灣黑熊（heixiong）的相關係數、斜率、截距與預測，一眼看懂零展開雙變量統計在幹嘛。"
cover:
  image: "/images/posts/heixiong07-pg19-five-minute-mini-example/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）3 列資料 5 分鐘入門迷你案例"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 番外入門篇。
> 實測環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0**。

## 先別管 5 萬列測試，我們只看 3 位同學的 4 次小考

假設班上有 3 位同學，每個人各考了 4 次小考，我們把他們每次考前的「讀書小時數 `hours`」和「考出來的分數 `scores`」存成兩個陣列：

- **小明**：讀 `1, 2, 3, 4` 小時 → 考 `60, 70, 80, 90` 分（每多讀 1 小時剛好加 10 分，0 小時基本分 50 分）
- **小華**：讀 `1, 2, 3, 4` 小時 → 考 `62, 68, 79, 91` 分（大致每多讀 1 小時加接近 10 分，有一點小起伏）
- **小美**：讀 `1, 2, 3, 4` 小時 → 考 `90, 80, 70, 60` 分（熬夜讀太久反而累到越考越低，每多 1 小時倒扣 10 分）

這三個例子連計算機都不用按，我們心算就知道：
- 小明如果讀 5 小時，應該考 **100 分**；
- 小華應該在 **99–100 分**附近；
- 小美如果繼續熬夜讀到 5 小時，照這個趨勢會掉到 **50 分**。

## 只要一句 SQL，把心算交給台灣黑熊

不需要 `LATERAL unnest()` 把 3 列拆成 12 列再 `GROUP BY`，直接把兩個陣列丟進台灣黑熊：

```sql
WITH study(student, hours, scores) AS (
    VALUES
        ('小明', ARRAY[1, 2, 3, 4]::float8[], ARRAY[60, 70, 80, 90]::float8[]),
        ('小華', ARRAY[1, 2, 3, 4]::float8[], ARRAY[62, 68, 79, 91]::float8[]),
        ('小美', ARRAY[1, 2, 3, 4]::float8[], ARRAY[90, 80, 70, 60]::float8[])
)
SELECT
    student,
    round(heixiong_corr(hours, scores)::numeric, 4)             AS pearson_r,
    round(heixiong_ols_slope(scores, hours)::numeric, 4)        AS slope,
    round(heixiong_ols_intercept(scores, hours)::numeric, 4)    AS intercept,
    round(heixiong_ols_r2(scores, hours)::numeric, 4)           AS r2,
    round(heixiong_ols_predict(scores, hours, 5.0)::numeric, 2) AS pred_5h
FROM study;
```

PostgreSQL 19.0 實跑輸出：

```text
 student | pearson_r |  slope   | intercept |   r2   | pred_5h
---------+-----------+----------+-----------+--------+---------
 小明    |    1.0000 |  10.0000 |   50.0000 | 1.0000 |  100.00
 小華    |    0.9899 |   9.8000 |   50.5000 | 0.9800 |   99.50
 小美    |   -1.0000 | -10.0000 |  100.0000 | 1.0000 |   50.00
(3 筆資料)
```

## 每個欄位 10 秒看懂

1. **`pearson_r`（相關係數）**：`+1.0000` 是完美正相關（小明）、`-1.0000` 是完美負相關（小美）、`0.9899` 是高度正相關但帶點自然波動（小華）。
2. **`slope`（斜率）**：每多讀 1 小時分數變化多少——小明 `+10.0`、小華 `+9.8`、小美 `-10.0`。記得參數順序跟 PostgreSQL 原生 `regr_slope(Y, X)` 一樣是 `(scores, hours)`！
3. **`intercept`（截距）**：讀 0 小時的起點基準分（小明 `50.0`、小華 `50.5`、小美 `100.0`）。
4. **`r2`（決定係數 $R^2$）**：這條直線解釋了多少比例的分數變化——小明和小美 100%（`1.0000`），小華高達 `98%`（`0.9800`）。
5. **`pred_5h`（單點預測）**：把 `x_new = 5.0` 代入 $\text{intercept} + \text{slope} \times 5$，小明剛好 `100.00`、小華 `99.50`、小美 `50.00`，與心算 100% 吻合。

## 看懂這 3 列，你就能無痛進階

把「讀書小時 vs 考分」換成「廣告費 vs 營收」、「對照組延遲 vs 實驗組延遲」或「溫度感測窗」，全部都是同一套零展開寫法：

- 想看非線性與離群值怎麼把 Pearson 炸掉 → [第 2 篇：Pearson、Spearman 與 Kendall $\tau_b$](/posts/heixiong02-pg19-correlation-pearson-spearman-kendall/)
- 想看財務 `numeric[]` 萬進位快路徑 → [第 3 篇：OLS 線性回歸實戰](/posts/heixiong03-pg19-ols-regression-numeric-fast-path/)
- 想看在 SQL 裡直接算 A/B Test 雙尾 $p$ 值 → [第 5 篇：Welch's t 與 Mann-Whitney U](/posts/heixiong05-pg19-ab-test-welch-mann-whitney/)
- 開源原始碼與更多範例：[github.com/bunko666-cloud/heixiong](https://github.com/bunko666-cloud/heixiong)
