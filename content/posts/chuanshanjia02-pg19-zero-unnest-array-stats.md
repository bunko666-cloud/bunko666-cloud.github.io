---
title: "穿山甲（chuanshanjia）× PG 19（二）：零展開陣列統計、巢狀點路徑與加權分組加總"
date: 2026-12-18T06:55:00+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "JSONB", "SQL", "chuanshanjia", "穿山甲"]
categories: ["PostgreSQL 實戰"]
cover:
  image: "/images/chuanshanjia-hero.png"
  alt: "穿山甲零展開 JSONB 陣列統計"
  relative: false
---

一張電商訂單裡常把商品明細存在 `items jsonb` 欄位中：

```json
[
  {"sku": "T01", "cat": "茶飲", "price": 65, "qty": 2, "meta": {"cost": 22}},
  {"sku": "D02", "cat": "點心", "price": 90, "qty": 1, "meta": {"cost": 38}},
  {"sku": "T03", "cat": "茶飲", "price": 55, "qty": 3, "meta": {"cost": 18}}
]
```

如果只靠原生 SQL，每次要算「訂單總額、單價中位數、各分類小計、或深層 `meta.cost` 總成本」，都必須 `CROSS JOIN LATERAL jsonb_array_elements(items)` 把每筆訂單拆成十幾列再 `GROUP BY` 聚合回來——不只寫起來囉嗦，執行計畫還得在執行器層反覆建立 tuple、轉型文字與排序。

## 1. 一行拿七項統計：`csj_array_stats`

用穿山甲的 `csj_array_stats(doc, key)`，不需要 `LATERAL jsonb_array_elements`，單趟掃描二進位 `JsonbContainer` 直接回傳 `n`、`sum`、`mean`、`stddev_samp`、`min`、`median`、`max` 七個欄位：

```sql
SELECT *
FROM csj_array_stats(
    '[{"price":65,"meta":{"cost":22}},{"price":90,"meta":{"cost":38}},{"price":55,"meta":{"cost":18}}]'::jsonb,
    'price'
);
-- n=3, sum=210, mean=70, stddev_samp=18.027756..., min=55, median=65, max=90
```

想深入巢狀物件也很直覺，直接傳點分隔路徑 `'meta.cost'`：

```sql
SELECT csj_array_sum(items, 'meta.cost') AS total_cost
FROM orders;
```

## 2. 加權總額與分類加總：`weighted_sum` 與 `group_sum`

計算整張訂單的 `sum(price × qty)` 與「依分類 `cat` 彙總金額」各只要一個函式呼叫：

```sql
SELECT
    csj_array_weighted_sum(items, 'price', 'qty') AS order_total,
    csj_array_group_sum(items, 'cat', 'price')    AS by_category
FROM orders;
-- order_total = 65*2 + 90*1 + 55*3 = 385
-- by_category = {"點心": 90, "茶飲": 120}
```

## 3. 與石虎、台灣黑熊無縫接軌：`csj_array_extract_f64`

如果你還想對 JSONB 陣列裡的數值做偏度、峰度、百分位數（石虎 `shihu`），或是拿 `price` 與 `meta.cost` 做皮爾森相關係數、OLS 線性迴歸（台灣黑熊 `heixiong`），直接用 `csj_array_extract_f64` 抽成 `float8[]` 丟進去即可：

```sql
SELECT *
FROM heixiong_ols(
    csj_array_extract_f64(items, 'meta.cost'),
    csj_array_extract_f64(items, 'price')
);
```

所有非有限值（`null`、字串、`NaN`、`Infinity`）都會在抽取階段安全略過，不會讓整筆查詢報錯中斷。
