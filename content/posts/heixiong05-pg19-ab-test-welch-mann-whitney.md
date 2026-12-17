---
title: "台灣黑熊 × PG 19（五）：在 SQL 裡直接算精確 p 值——Welch's t 檢定 vs Mann-Whitney U 長尾延遲 A/B 實戰"
date: 2026-12-18T06:48:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "AB Test", "Welch t-test", "Mann-Whitney U", "假設檢定"]
description: "PostgreSQL 原生算不出雙尾 p 值，每次做 A/B Test 都得把資料拉去 Python 跑 SciPy？這篇用 PostgreSQL 19 實測台灣黑熊的 heixiong_welch_t 與 heixiong_mann_whitney，並用一筆 2500 ms 的長尾延遲揭開為什麼不能只看 t 檢定。"
cover:
  image: "/images/posts/heixiong05-pg19-ab-test-welch-mann-whitney/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）Welch t 檢定與 Mann-Whitney U A/B Test 實戰"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 系列第 5 篇。
> 實測環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0**。

## 為什麼純 SQL 做 A/B Test 總是差最後一哩路？

在 PostgreSQL 裡，如果你夠有耐心，可以用 `LATERAL unnest()` 手寫出 Welch's $t$ 統計量與自由度 $\text{df}$——但做到這裡就會卡住：**PostgreSQL 沒有內建正規化不完全貝塔函式 $I_x(a, b)$**，所以你算不出精確的雙尾 $p$ 值，沒辦法直接在 SQL 裡寫 `WHERE p_value < 0.05`。

台灣黑熊在 Rust 裡內建了 Lanczos 近似 $\ln\Gamma(z)$ 與 Lentz 連分數不完全貝塔函式（`heixiong_welch_t`），以及支援平手變異數修正的無母數檢定（`heixiong_mann_whitney`，口徑精確對齊 `scipy.stats.mannwhitneyu(..., method='asymptotic', use_continuity=False)` 與 R `wilcox.test(..., exact=FALSE, correct=FALSE)`），讓你在 SQL 裡一次拿到完整的檢定報表。

## PostgreSQL 19 實跑：三個 A/B 實驗現場

我們把三組 API 延遲實驗（單位 ms）丟進同一個查詢，同時跑 Welch's t 與 Mann-Whitney U：

```sql
WITH ab_exp(exp_name, ctrl_ms, treat_ms) AS (
    VALUES
        ('結帳 API 優化',
         ARRAY[120, 135, 128, 142, 118, 130, 125, 138, 129, 133]::float8[],
         ARRAY[ 95, 102,  98, 108,  92, 100,  97, 105,  99, 101]::float8[]),
        ('含極端長尾延遲',
         ARRAY[100, 105, 102, 108, 101, 104, 103, 106, 102, 2500]::float8[],
         ARRAY[ 90,  92,  91,  94,  89,  93,  92,  95,  91,   94]::float8[]),
        ('無顯著差異',
         ARRAY[50, 52, 48, 51, 49, 53, 47, 50, 51, 49]::float8[],
         ARRAY[51, 49, 50, 52, 48, 50, 51, 49, 52, 50]::float8[])
)
SELECT
    e.exp_name,
    round(w.diff::numeric, 2)    AS mean_diff,
    round(w.t_stat::numeric, 4)  AS welch_t,
    round(w.df::numeric, 2)      AS welch_df,
    round(w.p_value::numeric, 6) AS welch_p,
    round(m.u_stat::numeric, 2)  AS mw_u,
    round(m.p_value::numeric, 6) AS mw_p
FROM ab_exp e
CROSS JOIN LATERAL heixiong_welch_t(e.ctrl_ms, e.treat_ms) w
CROSS JOIN LATERAL heixiong_mann_whitney(e.ctrl_ms, e.treat_ms) m;
```

PG 19.0 實跑輸出：

```text
    exp_name    | mean_diff | welch_t | welch_df | welch_p  |  mw_u  |   mw_p
----------------+-----------+---------+----------+----------+--------+----------
 結帳 API 優化  |     30.10 | 10.7038 |    14.98 | 0.000000 | 100.00 | 0.000157
 含極端長尾延遲 |    251.00 |  1.0473 |     9.00 | 0.322259 | 100.00 | 0.000153
 無顯著差異     |     -0.20 | -0.2810 |    16.37 | 0.782250 |  46.50 | 0.787800
(3 筆資料)
```

## 盯緊第二列：「含極端長尾延遲」的震撼教育

看看第二列 `含極端長尾延遲`：
- 實驗組每一筆延遲（`89–95 ms`）都**徹底完勝**對照組的每一筆延遲（`100–108 ms` 與一筆 GC 停頓 `2500 ms`）。
- 可是因為那單獨一筆 `2500 ms` 把對照組的樣本變異數撐爆，**Welch's t 檢定竟然算出 `t = 1.0473, p = 0.322259`**——如果你只看 Welch's t，就會誤把一個真實有效的優化判成「不顯著」直接退回！
- 而改看基於排序的無母數 **Mann-Whitney U**，它完全不受單筆 `2500 ms` 的極端量級干擾，穩穩給出 **`u_stat = 100.00, p = 0.000153`**，精準抓出顯著改善。

這也是為什麼我們堅持在台灣黑熊 v0.1.0 就同時交付 `heixiong_welch_t` 與 `heixiong_mann_whitney`：API 延遲、電商客單價這類天生帶長尾的真實指標，永遠值得兩個檢定一起看。而且效能上，50,000 列 × 20 元素的 `heixiong_welch_t` 連同精確 $p$ 值只要 **`86.21 ms`**（`float8[]` **2.20×**、`numeric[]` **3.54×**）。

---

- 上一篇：[台灣黑熊 × PG 19（四）：不裝 pgvector 也能做輕量特徵比對](/posts/heixiong04-pg19-vector-similarity-no-pgvector/)
- 下一篇：[台灣黑熊 × PG 19（六）：Z-score 遮蔽效應與抗干擾 IQR／MAD 離群值偵測 + 雙引擎 751 項驗證與完整基準](/posts/heixiong06-pg19-outliers-zscore-iqr-mad-benchmark/)
