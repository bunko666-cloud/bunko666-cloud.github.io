---
title: "台灣黑熊 × PG 19（四）：不裝 pgvector 也能做輕量特徵比對——Dot、L2、L1 與 Cosine 相似度方向 vs 距離實戰"
date: 2026-12-18T07:20:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "向量相似度", "Cosine", "L2", "特徵比對"]
description: "當你的場景只是幾萬筆商品的 5–50 維業務特徵向量，直接存在原生 float8[] 或 numeric[] 裡就行。這篇用 PostgreSQL 19 實測台灣黑熊的 heixiong_cosine_sim、heixiong_l2_distance、heixiong_l1_distance 與 heixiong_dot，看懂方向與距離的關鍵差別，並在 numeric[] 上拿下 12.30× 加速。"
cover:
  image: "/images/posts/heixiong04-pg19-vector-similarity-no-pgvector/heixiong-hero.png"
  alt: "台灣黑熊（heixiong）向量相似度 Dot、L2、L1 與 Cosine 實戰"
---

> **台灣黑熊（heixiong）× PG 19 雙變量陣列統計實戰** 系列第 4 篇。
> 實測環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + heixiong 0.1.0**。

## 什麼時候你其實不需要為了向量比對大動干戈？

如果是千萬筆 1536 維 LLM Embedding 需要 HNSW / IVFFlat 近似最近鄰索引，那當然交給專門的向量索引工具。但在大量日常業務系統裡，我們其實常常只有：

- 數萬筆商品的 5–30 維評分特徵（降噪、音質、續航、輕量、價格敏感度）
- 顧客過去 12 個月的消費品類比例向量
- 工廠感測器的固定長度頻譜或特徵簽章

這些資料本來就放在原生 `float8[]` 或 `numeric[]` 裡。過去用純 SQL `LATERAL unnest()` 算一次 Dot + L2 + Cosine，5 萬列就要跑近 0.2 秒（`numeric[]` 更要快 0.9 秒）；用台灣黑熊只要單趟掃描原生陣列記憶體，**`49.72 ms`**（`float8[]` **3.58×**）與 **`72.81 ms`**（`numeric[]` **12.30×**）就全部算完。

## PostgreSQL 19 實跑：一個經典陷阱——Cosine = 1.0000 不代表離你最近！

來看一組非常容易踩雷的商品特徵比對：使用者偏好向量是 `[0.9, 0.8, 0.1, 0.2, 0.7]`，架上有三款耳機：

```sql
WITH query_vec AS (
    SELECT ARRAY[0.9, 0.8, 0.1, 0.2, 0.7]::float8[] AS q
),
items(item_name, vec) AS (
    VALUES
        ('旗艦降噪耳機 A', ARRAY[0.92, 0.78, 0.12, 0.18, 0.68]::float8[]),
        ('高音質耳罩 B',   ARRAY[1.80, 1.60, 0.20, 0.40, 1.40]::float8[]),
        ('平價運動耳機 C', ARRAY[0.30, 0.40, 0.90, 0.85, 0.20]::float8[])
)
SELECT
    i.item_name,
    round(heixiong_cosine_sim(q.q, i.vec)::numeric, 4)  AS cosine_sim,
    round(heixiong_l2_distance(q.q, i.vec)::numeric, 4) AS l2_dist,
    round(heixiong_l1_distance(q.q, i.vec)::numeric, 4) AS l1_dist,
    round(heixiong_dot(q.q, i.vec)::numeric, 4)         AS dot_prod
FROM items i, query_vec q
ORDER BY cosine_sim DESC;
```

PG 19.0 實跑輸出：

```text
   item_name    | cosine_sim | l2_dist | l1_dist | dot_prod
----------------+------------+---------+---------+----------
 高音質耳罩 B   |     1.0000 |  1.4107 |  2.7000 |   3.9800
 旗艦降噪耳機 A |     0.9995 |  0.0447 |  0.1000 |   1.9760
 平價運動耳機 C |     0.5198 |  1.3537 |  2.9500 |   0.9900
(3 筆資料)
```

這個輸出直接講透四個指標該怎麼選：

- **高音質耳罩 B** 是使用者向量的剛好 **2 倍等比例放大**：所以它的「方向」與查詢向量 100% 重合（`cosine_sim = 1.0000`），內積最大（`3.9800`），但歐氏距離其實比運動耳機 C 還遠（`l2_dist = 1.4107`）。
- **旗艦降噪耳機 A** 幾乎緊貼在使用者向量旁邊：`l2_dist = 0.0447`、`l1_dist = 0.1000`，而且方向也幾乎完全一致（`cosine_sim = 0.9995`）。

實務選用口訣很簡單：
- 在意「比例結構像不像」（例如消費品類佔比、文章主題分布）→ 用 `heixiong_cosine_sim`。
- 在意「絕對數值接不接近」（例如感測器數值、價格帶與規格絕對值）→ 用 `heixiong_l2_distance` 或對單維異常較不敏感的 `heixiong_l1_distance`。
- 兩組向量已完成單位正規化，或權重本身代表強度 → 用 `heixiong_dot`。

---

- 上一篇：[台灣黑熊 × PG 19（三）：零展開 OLS 線性回歸與 numeric[] 萬進位快路徑](/posts/heixiong03-pg19-ols-regression-numeric-fast-path/)
- 下一篇：[台灣黑熊 × PG 19（五）：在 SQL 裡直接算精確 p 值——Welch's t 檢定 vs Mann-Whitney U 長尾延遲 A/B 實戰](/posts/heixiong05-pg19-ab-test-welch-mann-whitney/)
