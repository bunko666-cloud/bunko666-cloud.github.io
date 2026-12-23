---
title: "台灣山羌 shanqiang 0.2.0：從決策樹長成 PostgreSQL 19 裡的已存模型評分"
date: 2026-12-23T08:14:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "機器學習", "台灣山羌", "shanqiang"]
categories: ["台灣野生動物系列"]
description: "台灣山羌 shanqiang 0.2.0 保留第一版的決策樹，並加入邏輯迴歸、隨機森林、高斯單純貝氏、k 近鄰、k-means 指派與評估。模型仍是資料，評分仍在 PostgreSQL 19 記憶體裡貼近資料執行。"
cover:
  image: "/images/shanqiang/shanqiang-hero.jpg"
  alt: "台灣山羌 shanqiang：PostgreSQL 19 純 Rust 已存模型評分"
---

台灣山羌（`shanqiang`）第一版只把一棵已經定好的決策樹，套到一列特徵上。v0.2.0 讓它長大，成為一組把已定好的模型存在資料裡的評分函式。訓練仍留在資料庫外面。資料庫裡做的，是把模型套到每一列上。

這仍是系列的函數式純函式核心精神：讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化傳出去給應用層算完再搬回來。

![台灣山羌成長後的 Logo](/images/shanqiang/shanqiang-logo-growth.png)

![台灣山羌第一版 Logo](/images/shanqiang/shanqiang-logo-v1.png)

上面第一張是成長後的 logo，鹿角的分叉變多。第二張是第一版。第一版的圖沒有改。

## 12 支 `sq_*` 函式

本機 `wildlife_course` 安裝的是 `shanqiang` 0.2.0。目錄查詢確認 12 支函式全數為 `IMMUTABLE + PARALLEL SAFE + STRICT`。

| 函式 | 用途 |
|---|---|
| `sq_predict` | 回傳葉節點的值、路徑與深度 |
| `sq_predict_value` | 只回傳葉節點的值 |
| `sq_validate` | 檢查樹的分割與葉節點 |
| `sq_logistic_predict` | 回傳邏輯迴歸的機率 |
| `sq_logistic_probability` | 只回傳邏輯迴歸的機率 |
| `sq_logistic_class` | 依門檻回傳類別 0 或 1 |
| `sq_forest_predict` | 讓一組已定好的樹投票或取平均 |
| `sq_bayes_predict` | 用已定好的高斯單純貝氏模型選類別 |
| `sq_knn_predict` | 用已存好的樣本做 k 近鄰 |
| `sq_kmeans_assign` | 把一列指派到已存好的中心，不重新分群 |
| `sq_evaluate` | 回傳筆數、答對筆數、準確率與混淆表 |
| `sq_evaluate_binary` | 另外回傳正類的 precision 與 recall |

數值特徵小於或等於門檻時走 `left`，否則走 `right`。分割也可以寫 `equals`，特徵值相等時走 `left`。同一個節點不能同時有 `threshold` 和 `equals`。

## 示範

下面的樹和模型都是說明用的手寫資料，不是從資料訓練出來的。

```sql
SELECT sq_predict(
  '{"feature":"overdue_days","threshold":30,"left":{"feature":"debt_ratio","threshold":0.4,"left":{"leaf":"low"},"right":{"leaf":"mid"}},"right":{"leaf":"high"}}'::jsonb,
  '{"overdue_days":12,"debt_ratio":0.55}'::jsonb
);
```

逾期 12 天、負債比 0.55 的結果是 `mid`，路徑是 `overdue_days<=30`、`debt_ratio>0.4`，深度是 2。

```sql
SELECT sq_logistic_probability(
  '{"intercept":-2.0,"coefficients":{"overdue_days":0.04,"debt_ratio":1.5}}'::jsonb,
  '{"overdue_days":12,"debt_ratio":0.55}'::jsonb
);
```

這個機率是 0.3329217229043748。

## 從 0.1.0 升級

發布包裡有 `shanqiang--0.1.0--0.2.0.sql`。在測試資料庫先以 0.1.0 建立擴充，當時是 3 支函式，再執行：

```sql
ALTER EXTENSION shanqiang UPDATE TO '0.2.0';
```

升級後版本是 0.2.0，函式是 12 支。邏輯迴歸示範機率仍是 0.3329217229043748。

發布的擴充庫是 3.54 MiB（3,710,984 bytes），CLI 是 1.03 MiB（1,083,320 bytes）。`ldd` 只看到 `libgcc_s.so.1`、`libm.so.6` 與 `libc.so.6`，沒有 OpenSSL。

## 開源下載

- **GitHub 儲存庫**：[bunko666-cloud/shanqiang](https://github.com/bunko666-cloud/shanqiang)
- **Release v0.2.0**：[shanqiang v0.2.0](https://github.com/bunko666-cloud/shanqiang/releases/tag/v0.2.0)
- **第一版**：[shanqiang v0.1.0](https://github.com/bunko666-cloud/shanqiang/releases/tag/v0.1.0) 與 [第一版技術文章](/posts/shanqiang-pg19-decision-tree/)
- **配套小說**：[第三十四部：山羌角上的分叉](/novel/shanqiang-grown-antlers/)
