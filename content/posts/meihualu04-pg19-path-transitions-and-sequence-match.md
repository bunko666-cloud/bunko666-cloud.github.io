---
title: "台灣梅花鹿（meihualu）× PG 19 實戰（四）：路徑轉換矩陣、Sankey 邊表與 sequence_match 序列比對"
date: 2026-12-18T07:53:00+08:00
draft: false
tags: ["PostgreSQL 19", "meihualu", "台灣梅花鹿", "路徑分析", "Sankey", "sequenceMatch"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/meihualu-hero.png"
  alt: "台灣梅花鹿 meihualu 路徑轉換與序列比對"
---

漏斗告訴你「有多少人流失」，而**路徑轉換分析**告訴你「流失的人都去了哪裡」。做 Sankey 圖或馬可夫鏈歸因時，資料工程師最常需要把使用者的事件流轉成有向邊 `'A -> B'`，同時處理兩個現實雜訊：

1. **連續重複事件**：使用者連點五次 `view`，應該壓成一次再接 `cart`，否則路徑全被 `view -> view` 淹沒。
2. **跨 Session 斷邊**：昨天晚上點完 `cart`、隔天早上點 `home`，不應該算成一條 `cart -> home` 的行為轉換。

`meihualu_path_transitions(ts, events, timeout_secs, dedup_consecutive)` 在單趟掃描裡同時搞定排序、逾時斷邊與連續去重，回傳 `text[]` 有向邊陣列，接著一個 `unnest` + `GROUP BY` 就能直接餵給 BI 畫 Sankey 圖：

```sql
-- 統計全站 Top 10 使用者行為轉換路徑（30 分鐘跨 Session 斷開、連續相同事件去重）
SELECT
    edge,
    count(*) AS transitions
FROM user_events_packed,
     LATERAL unnest(meihualu_path_transitions(ts_arr, ev_arr, 1800, true)) AS edge
GROUP BY edge
ORDER BY transitions DESC
LIMIT 10;
```

在 2 萬使用者 × 25 事件（50 萬事件）的單核實測中，`meihualu_path_transitions` 僅花 **47.38 ms**，比純 SQL 視窗函式（**248.82 ms**）快了 **5.25×**。

## 搭配另外三個路徑利器

- `meihualu_path_compact(ts, events, max_len, dedup_consecutive)`：把每個使用者的完整旅程壓成單一可讀字串（如 `'view -> search -> cart -> checkout -> pay'`），方便做 Top 路徑排行。
- `meihualu_sequence_match(ts, events, pattern, max_gap_secs)`：快速篩出「曾在限定間隔內依序觸發 `ARRAY['view','cart','pay']`」的使用者。
- `meihualu_time_between_events(ts, events, from_event, to_event, mode)`：支援 `'first'`、`'min'`、`'median'` 三種模式，直接算出某兩個關鍵事件之間的轉換秒數。
