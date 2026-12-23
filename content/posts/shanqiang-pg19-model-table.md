---
title: "台灣山羌 shanqiang 0.3.0：把模型放進表裡，查詢只叫名字"
date: 2026-12-23T08:45:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "機器學習", "台灣山羌", "shanqiang"]
categories: ["台灣野生動物系列"]
description: "台灣山羌 shanqiang 0.3.0 增加表 sq_model 與函式 sq_model_predict。模型用名稱存進表裡，查詢只叫名字。原本直接傳入模型 JSON 的 12 支函式仍是 IMMUTABLE。"
cover:
  image: "/images/shanqiang/shanqiang-hero.jpg"
  alt: "台灣山羌 shanqiang：PostgreSQL 19 純 Rust 模型入表"
---

台灣山羌（`shanqiang`）v0.2.0 把已經定好的模型當成資料，用純函式在 PostgreSQL 19 裡評分。v0.3.0 再往前一步：模型可以放進表 `sq_model`。之後查詢只給模型名稱和這一列的特徵。

這仍是系列的函數式純函式核心精神：讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化傳出去給應用層算完再搬回來。訓練仍留在資料庫外面。

![台灣山羌成長後的 Logo](/images/shanqiang/shanqiang-logo-growth.png)

## 表和函式

`sq_model` 有三個欄位：`model_name`、`algorithm`、`model`。`algorithm` 只能是 `tree`、`logistic`、`forest`、`bayes`、`knn`、`kmeans`。

新函式是 `sq_model_predict(model_name text, features jsonb)`。它依名稱讀出演算法和模型，再交給對應的評分。因為它要讀表，所以是 `STABLE + PARALLEL SAFE + STRICT`。原本 12 支直接接收模型 JSON 的函式沒有改，仍是 `IMMUTABLE + PARALLEL SAFE + STRICT`。

```sql
INSERT INTO sq_model (model_name, algorithm, model) VALUES
(
  'credit_tree',
  'tree',
  '{"feature":"overdue_days","threshold":30,"left":{"feature":"debt_ratio","threshold":0.4,"left":{"leaf":"low"},"right":{"leaf":"mid"}},"right":{"leaf":"high"}}'
);

SELECT sq_model_predict(
  'credit_tree',
  '{"overdue_days":12,"debt_ratio":0.55}'::jsonb
);
```

示範結果是 `mid`，路徑是 `overdue_days<=30`、`debt_ratio>0.4`，深度是 2。同一列特徵若改叫邏輯迴歸模型，機率是 0.3329217229043748。用名稱呼叫的結果，和直接把模型 JSON 傳給原本函式的結果相同。

找不到模型時，SQLSTATE 是 `22023`。

## 從 0.2.0 升級

```sql
ALTER EXTENSION shanqiang UPDATE TO '0.3.0';
```

升級腳本補上 `sq_model_predict` 和表 `sq_model`。v0.2.0 的 12 支函式仍在。

原始碼在 [shanqiang](https://github.com/bunko666-cloud/shanqiang)。
