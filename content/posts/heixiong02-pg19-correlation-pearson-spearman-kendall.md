---
title: "台灣黑熊 × PG 19（二）：Pearson、Spearman 與 Kendall τb 實戰——為什麼一顆離群值就能把相關係數炸掉？"
date: 2026-12-18T07:10:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "Pearson", "Spearman", "Kendall", "相關係數"]
description: "只看 Pearson 相關係數，遇到指數成長曲線或單點感測器爆表就會嚴重誤判。這篇用 PostgreSQL 19 實測 heixiong_corr、heixiong_spearman 與 O(n log n) heixiong_kendall，看三種相關係數在非線性、離群值與平手排序下的真實表現。"
cover:
  image: "/images/posts/heixiong02-pg19-correlation-pearson-spearman-kendall/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）Pearson、Spearman 與 Kendall tau-b 相關係數實戰"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 系列第 2 篇。
> 實測環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0**。

## 為什麼相關係數只有 `0.62`，老闆卻說「明明一路在漲」？

做資料分析最常遇到的尷尬情境之一：你把業務兩組數字丟進 `corr(x, y)`，跑出來只有 `0.6244`，於是報告寫「中度相關」；結果業務把圖一畫出來，前 7 個月根本筆直往上漲，只是第 8 個月遇到系統重複入帳多打了一個零。

Pearson 相關係數衡量的是「嚴格直線比例」的相關，對**非線性單調曲線**與**單點極端離群值**非常敏感。真正穩健的做法，是在同一個查詢裡把 **Pearson**、**Spearman 等級相關（$\rho$）** 與 **Kendall 等級相關（$\tau_b$）** 並排看。

## PostgreSQL 19 實跑：四種典型資料型態一次攤開

用台灣黑熊的 `heixiong_covar_samp`、`heixiong_corr`、`heixiong_spearman` 與 $O(n \log n)$ 合併排序實作的 `heixiong_kendall`，一句 SQL 同時比較四種典型情境：

```sql
WITH pairs(case_name, x, y) AS (
    VALUES
        ('線性正相關',           ARRAY[1, 2, 3, 4, 5, 6, 7, 8]::float8[], ARRAY[10, 21, 29, 41, 50, 59, 71, 80]::float8[]),
        ('單調指數曲線(非線性)', ARRAY[1, 2, 3, 4, 5, 6, 7, 8]::float8[], ARRAY[2, 4, 8, 16, 32, 64, 128, 256]::float8[]),
        ('含單點極端離群值',     ARRAY[1, 2, 3, 4, 5, 6, 7, 8]::float8[], ARRAY[10, 20, 30, 40, 50, 60, 70, 999]::float8[]),
        ('平手排序(Ties)',       ARRAY[1, 1, 2, 3, 3, 4, 5, 5]::float8[], ARRAY[10, 10, 20, 20, 30, 40, 50, 50]::float8[])
)
SELECT
    case_name,
    round(heixiong_covar_samp(x, y)::numeric, 4) AS covar_samp,
    round(heixiong_corr(x, y)::numeric, 4)       AS pearson,
    round(heixiong_spearman(x, y)::numeric, 4)   AS spearman,
    round(heixiong_kendall(x, y)::numeric, 4)    AS kendall_tau_b
FROM pairs;
```

PG 19.0 實跑輸出：

```text
      case_name       | covar_samp | pearson | spearman | kendall_tau_b
----------------------+------------+---------+----------+---------------
 線性正相關           |    59.9286 |  0.9994 |   1.0000 |        1.0000
 單調指數曲線(非線性) |   184.4286 |  0.8504 |   1.0000 |        1.0000
 含單點極端離群值     |   519.5000 |  0.6244 |   1.0000 |        1.0000
 平手排序(Ties)       |    25.7143 |  0.9765 |   0.9815 |        0.9600
(4 筆資料)
```

## 怎麼解讀這四列實測結果？

1. **單調指數曲線**：$y = 2^x$ 嚴格單調遞增，但因為不是直線，Pearson 掉到 `0.8504`；Spearman 與 Kendall 都是完美的 `1.0000`。
2. **單點極端離群值**：只要最後一點從 `80` 變成 `999`，Pearson 瞬間被拉垮到 `0.6244`，而 Spearman 與 Kendall 紋風不動維持 `1.0000`。當你看到 **Spearman 很高、Pearson 卻突然偏低**，幾乎就能斷定資料裡藏了非線性或極端值。
3. **平手排序（Ties）**：`heixiong_spearman` 採用精確平均秩（average rank），`heixiong_kendall` 採用 Knight 演算法以 $O(n \log n)$ 合併排序計數逆序對並做完整平手分母修正 $\tau_b = \frac{C - D}{\sqrt{(n_0 - n_1)(n_0 - n_2)}}$，與 Python `scipy.stats.kendalltau` 及 R `cor(..., method="kendall")` 完全一致。

## 效能差距有多大？

在 50,000 列 × 20 元素的單核實測中，同時計算 `heixiong_spearman(x, y) + heixiong_kendall(x, y)` 僅花 **`113.21 ms`**；而純 SQL 用 `LATERAL unnest()` 搭配兩層視窗函式**光是算 Spearman 一項**就花了 **`1399.88 ms`**——台灣黑熊直接快了 **12.37×**，還白送你一個 Kendall $\tau_b$。

---

- 上一篇：[台灣黑熊 × PG 19（一）：從單變量石虎走到雙變量](/posts/heixiong01-pg19-bivariate-array-stats/)
- 下一篇：[台灣黑熊 × PG 19（三）：零展開 OLS 線性回歸與 numeric[] 萬進位快路徑](/posts/heixiong03-pg19-ols-regression-numeric-fast-path/)
