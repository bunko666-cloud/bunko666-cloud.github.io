---
title: "石虎 × PG 19（四）：加權平均、眾數與跨期彙總——shihu_concat_agg 為何比正規化明細表還快 2.39 倍"
date: 2026-12-17T23:53:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "加權平均", "眾數", "shihu_concat_agg", "陣列統計"]
description: "季末想把 Q1 和 Q2 的訂單陣列合起來算上半年中位數與最常見成交價，難道一定要回頭拆回百萬列明細表？這篇實測 shihu_weighted_mean、shihu_mode 與跨列彙總聚合 shihu_concat_agg，看陣列直查為何反而比正規化明細表快 2.39 倍。"
cover:
  image: "/images/posts/shihu04-pg19-weighted-mean-mode-concat-agg/shihu-hero.png"
  alt: "石虎（shihu）PostgreSQL 19：加權平均、眾數與 shihu_concat_agg 跨期彙總"
---

> **石虎（shihu）× PG 19 陣列統計實戰** 系列第 4 篇。
> 所有 SQL 均在 **Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + [shihu v0.1.0](https://github.com/bunko666-cloud/shihu)** 上實跑驗證。

## 「Q1 和 Q2 合起來算中位數」，不能拿兩個中位數直接平均嗎？

這是財務和數據分析最常踩的經典數學誤區：**中位數與眾數不具可加性**。Q1 的中位數是 100、Q2 的中位數是 150，上半年（H1）的真實中位數絕不是 `(100 + 150) / 2 = 125`，而是必須把 Q1 與 Q2 的所有原始金額重新合在一起再算一次。

很多團隊因為這句需求，只好把原本按季打包好的陣列重新拆回一張百萬列的正規化明細表（`order_detail`），每次算上半年報表就對百萬列明細做 `GROUP BY customer_id` 加排序。

其實只要一個跨列陣列串接聚合 `shihu_concat_agg(arr)`，就能在不建明細表的前提下，先按群組把多季陣列拼成一個大陣列，再直接套上 `shihu_median` 或 `shihu_mode`。

## 先看結論（白話版）

1. **`shihu_weighted_mean(values, weights)` 成對防呆**：兩個陣列長度不同直接報錯、出現負權重直接報錯、任一側為 `NULL` 時成對略過（絕不把缺金額的權重算進分母）。
2. **`shihu_mode(arr)` 貼緊 PG 原生語意**：對 `numeric[]`，`100.0`、`100.00`、`100.000` 依數值等價合併計算頻率；遇到多個值並列最高頻率（平手）時，確定性地回傳最小值（與 PostgreSQL `mode() WITHIN GROUP (ORDER BY x)` 一致）。
3. **`shihu_concat_agg` 跨期彙總比正規化明細表還快 2.39 倍**：在 10 萬列 × ~11.5 元素（115 萬筆資料）的上半年 H1 彙總實測裡，`shihu_concat_agg` + `shihu_median` 只要 **80.74 ms**，不僅比 `LATERAL unnest()`（587.33 ms）快 **7.27 倍**，甚至比直接查 115 萬列正規化明細表（192.91 ms）快 **2.39 倍**！

## PostgreSQL 19.0 真機實測

先看加權平均與眾數在 `NULL`、`100.0 = 100.00` 以及平手（`C02` 裡 `50.0` 與 `80.0` 各出現 2 次）時的表現：

```sql
WITH q_sales(cust, quarter, prices, qtys) AS (
    VALUES
    ('C01', '2026Q1', ARRAY[100.0, 100.00, 150.0, NULL]::numeric[], ARRAY[2, 3, 1, 5]::float8[]),
    ('C01', '2026Q2', ARRAY[100.000, 200.0, 150.0]::numeric[],      ARRAY[4, 1, 2]::float8[]),
    ('C02', '2026Q1', ARRAY[50.0, 80.0, 50.0, 80.0]::numeric[],     ARRAY[1, 1, 1, 1]::float8[])
)
SELECT
    cust,
    quarter,
    round(shihu_weighted_mean(prices, qtys)::numeric, 2) AS wmean,
    shihu_mode(prices) AS mode_price
FROM q_sales
ORDER BY cust, quarter;
```

實跑輸出：

```text
 cust | quarter | wmean  | mode_price 
------+---------+--------+------------
 C01  | 2026Q1  | 108.33 |      100.0
 C01  | 2026Q2  | 128.57 |    100.000
 C02  | 2026Q1  |  65.00 |       50.0
(3 rows)
```

看 `C01 2026Q1` 的加權平均：`NULL` 對應的權重 `5` 被正確略過，只算 `(100*2 + 100*3 + 150*1) / (2+3+1) = 650 / 6 = 108.33`；而 `C02` 平手時確定回傳較小的 `50.0`。

接著把 `C01` 的 Q1 與 Q2 用 `shihu_concat_agg` 直接跨列合併算上半年 H1 總額、中位數與眾數：

```sql
WITH q_sales(cust, quarter, prices) AS (
    VALUES
    ('C01', '2026Q1', ARRAY[100.0, 100.00, 150.0, NULL]::numeric[]),
    ('C01', '2026Q2', ARRAY[100.000, 200.0, 150.0]::numeric[])
)
SELECT
    cust,
    shihu_count(shihu_concat_agg(prices)) AS h1_n,
    shihu_sum(shihu_concat_agg(prices)) AS h1_sum,
    round(shihu_median(shihu_concat_agg(prices))::numeric, 2) AS h1_median,
    shihu_mode(shihu_concat_agg(prices)) AS h1_mode
FROM q_sales
GROUP BY cust;
```

實跑輸出：

```text
 cust | h1_n | h1_sum  | h1_median | h1_mode 
------+------+---------+-----------+---------
 C01  |    6 | 800.000 |    125.00 |   100.0
(1 row)
```

### 跨期 H1 彙總效能實測（115 萬筆資料，單核 5 次中位數）

| 查詢寫法 | 執行時間 | 相比 `unnest()` | 相比正規化明細表 |
|---|---:|---:|---:|
| `S1 float8[]` + `shihu_concat_agg` + `shihu_median` | **70.20 ms** | **7.08x** | **2.75x** |
| `S1 numeric[]` + `shihu_concat_agg` + `shihu_median` | **80.74 ms** | **7.27x** | **2.39x** |
| 115 萬列正規化明細表（`S1_detail` 直接 `GROUP BY`） | 192.91 ms | 2.58x | 1.00x |
| `S1 float8[]` + `LATERAL unnest()` | 497.34 ms | 1.00x | 0.39x |
| `S1 numeric[]` + `LATERAL unnest()` | 587.33 ms | 1.00x | 0.33x |

連正規化明細表都跑輸 `shihu_concat_agg`，關鍵在於資料儲存密度：10 萬列陣列的頁數與 Tuple Header 開銷遠小於 115 萬列明細表，I/O 掃描與雜湊分組的負擔都小了一個量級。

---

### 系列導覽
- 上一篇：[石虎 × PG 19（三）：中位數、分位數、切尾平均與直方圖——不拆表也能看清資料分布](/posts/shihu03-pg19-median-percentiles-histogram/)
- **第 4 篇（本篇）**：加權平均、眾數與跨期彙總——`shihu_concat_agg` 為何比正規化明細表還快 2.39 倍
- 下一篇：[石虎 × PG 19（五）：深入 PG 宇宙內部——直讀 `NumericShort`/`NumericLong` 讓 `numeric[]` 逆轉提速 4.84 倍](/posts/shihu05-pg19-numeric-base10000-fast-path/)
