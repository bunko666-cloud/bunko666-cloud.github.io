---
title: "台灣山羌 shanqiang 0.1.0：第 33 號台灣野生動物擴充，在 PostgreSQL 19 記憶體內套用已定好的決策樹"
date: 2026-12-23T06:53:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "決策樹", "台灣山羌", "shanqiang", "台灣藍腹鷴", "lanfuxian"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 33 號純 Rust 擴充台灣山羌（shanqiang 0.1.0），以 3 支 IMMUTABLE + PARALLEL SAFE + STRICT 的 sq_* 純函式，把一棵已經定好的決策樹當成 JSON 資料，在 PostgreSQL 19 記憶體內對每一列特徵走出葉節點。"
cover:
  image: "/images/shanqiang/shanqiang-hero.jpg"
  alt: "台灣山羌 shanqiang：PostgreSQL 19 純 Rust 決策樹套用擴充"
---

台灣野生動物 PostgreSQL 19 擴充套件家族來到 **第 33 號成員**。本機 `wildlife_course` 以 `pg_extension` 核對後，台灣野生動物擴充為 33 隻，函式合計 734 支，不含簡體中文的朱䴉 `zhuhuan`。

**台灣山羌（`shanqiang`）** 只做一件事：把一棵已經定好的決策樹，套到一列特徵上。樹可以是人訂的規則，也可以是外面訓練好、再寫回資料庫的模型。訓練不放進擴充裡，也不把 Python、PyTorch 或 GPU 嵌進 PostgreSQL。查詢不必把分支寫成一層層 `CASE`。樹是 JSON，換一棵樹就是換這份資料。

這符合系列的函數式純函式核心精神：讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化傳出去給應用層算完再搬回來。山羌預期比較常當其他動物的合作夥伴，而不是單獨使用。

![台灣山羌 shanqiang Logo](/images/shanqiang/shanqiang-logo.png)

## 三層純 Rust 架構與零 OpenSSL 驗證

- **`shanqiang-core`**：純 Rust 決策樹核心。數值特徵小於或等於門檻時走 `left`，否則走 `right`。葉節點可以是字串或數字。深度上限 256。v0.1.0 的分割只接受數值特徵。
- **`shanqiang-pg`**（`pgrx 0.19.5`，`shanqiang.so` **3.43 MiB / 3,596,720 bytes**）：導出 3 支 `sq_*` 函式，目錄查詢確認全數為 `IMMUTABLE + PARALLEL SAFE + STRICT`。缺少特徵或樹的格式不合法時，SQLSTATE 為 `22023`。
- **`shanqiang-cli`**（獨立執行檔 `shanqiang` **0.95 MiB / 995,912 bytes**）：與 PostgreSQL 19 共享同一顆核心。兩支產物經 `ldd` 檢核只相依 `libgcc_s.so.1` 與 `libc.so.6`，確認 **0 OpenSSL**。

核心單元測試 6 / 6 通過。CLI 與 PostgreSQL 對同一棵示範樹的 `predict`、`predict-value`、`validate` 輸出一致。

## 3 支 `sq_*` 函式

| 函式 | 用途 |
|---|---|
| `sq_predict(tree jsonb, features jsonb)` | 回傳葉節點的值、路徑與深度 |
| `sq_predict_value(tree jsonb, features jsonb)` | 只回傳葉節點的值 |
| `sq_validate(tree jsonb)` | 檢查樹是否由數值分割與葉節點組成，並回傳分割數、葉節點數與最大深度 |

## 示範樹

下面這棵樹是說明用的手寫規則，不是從資料訓練出來的。逾期天數小於或等於 30 時，再看負債比：負債比小於或等於 0.4 為 `low`，否則為 `mid`。逾期天數大於 30 為 `high`。等於門檻時走左邊。

```sql
SELECT sq_predict(
  '{"feature":"overdue_days","threshold":30,"left":{"feature":"debt_ratio","threshold":0.4,"left":{"leaf":"low"},"right":{"leaf":"mid"}},"right":{"leaf":"high"}}'::jsonb,
  '{"overdue_days":12,"debt_ratio":0.55}'::jsonb
);
```

逾期 12 天、負債比 0.55 的結果是 `mid`，路徑是 `overdue_days<=30`、`debt_ratio>0.4`，深度是 2。

同一棵樹對三列各走一次：

| id | overdue_days | debt_ratio | tree_value |
|---:|---:|---:|---|
| 1 | 12 | 0.55 | `mid` |
| 2 | 30 | 0.40 | `low` |
| 3 | 45 | 0.10 | `high` |

`sq_validate` 對這棵樹回傳 `valid: true`、`splits: 2`、`leaves: 3`、`max_depth: 2`。缺少 `overdue_days` 時，錯誤是 `sq_predict: features missing overdue_days`，SQLSTATE `22023`。

## 與藍腹鷴放在同一條查詢

山羌的葉節點可以和既有動物放在同一條 SQL。下面把三列的決策樹結果，和藍腹鷴 `lfx_ifrs9_stage` 依逾期天數算出的分期放在一起。這次呼叫另外給了 `pd_orig = 0.02`、`pd_curr = 0.03`，PD 比率 1.5 本身就觸發 SICR，所以三列的 `stage` 都是 2。決策樹的 `mid`、`low`、`high` 仍然各自不同。

| id | overdue_days | tree_value | stage |
|---:|---:|---|---:|
| 1 | 12 | `mid` | 2 |
| 2 | 30 | `low` | 2 |
| 3 | 45 | `high` | 2 |

## 開源下載

- **GitHub 儲存庫**：[bunko666-cloud/shanqiang](https://github.com/bunko666-cloud/shanqiang)（MIT 授權）
- **Release v0.1.0**：[shanqiang v0.1.0](https://github.com/bunko666-cloud/shanqiang/releases/tag/v0.1.0)（PostgreSQL 19 擴充壓縮包、獨立 CLI 與兩份 SHA-256 校驗檔，共 4 件資產）
