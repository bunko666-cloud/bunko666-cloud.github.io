---
title: "台灣梅花鹿（meihualu）× PG 19 實戰（一）：不必搬去 ClickHouse，在 PostgreSQL 19 原生跑 windowFunnel 與 Session 分析"
date: 2026-12-18T07:50:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "meihualu", "台灣梅花鹿", "windowFunnel", "Session"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/meihualu-hero.png"
  alt: "台灣梅花鹿 meihualu — PostgreSQL 事件漏斗、Session 切分與路徑轉換擴充"
---

產品經理早上進辦公室問了三個看似簡單的問題：「過去 7 天從瀏覽 → 加購物車 → 結帳 → 付款，在 1 小時內走完 4 步的轉換率是多少？」「使用者以 30 分鐘無操作切分 Session，平均停留幾秒、跳出率多少？」「流失在結帳前一步的人，下一步最常點去哪個頁面？」

在純 PostgreSQL 裡回答這三個問題，不是寫出四層自連接（self-join）的 CTE 漏斗，就是寫好幾層 `lag()` + 累加 `SUM(CASE ...)` 視窗函式——不只 SQL 動輒上百行、容易寫錯邊界條件，只要事件量到數十萬筆，執行時間立刻飆破半秒。很多人因此為了幾個漏斗查詢，被迫再維運一整套 ClickHouse。

**[台灣梅花鹿（meihualu）](https://github.com/bunko666-cloud/meihualu)** 把這三大產品分析引擎直接帶進 PostgreSQL 19：以 Rust（`pgrx 0.19.5`）打造的 **14 個零 SPI、`IMMUTABLE PARALLEL SAFE` 函式**，讓你留在熟悉的 PostgreSQL 裡，用一行 SQL 跑出 **5× 到 21.8×** 的單核加速。

## 單核實測總覽（50 萬筆事件、零誤差）

於 Rocky Linux 10.3 (`x86_64`)、PostgreSQL 19.0、Rust `1.100.1`、`pgrx 0.19.5`、`max_parallel_workers_per_gather = 0` 下，獨立 Python Oracle **526 / 526 全數通過**（`max_abs_err = 0.000e+00`），2 萬名獨立使用者 × 25 筆事件（共 50 萬筆）5 次中位數實測：

| 測試項目 | `meihualu` (ms) | Pure SQL (ms) | 加速倍數 | Checksum |
|---|---:|---:|---:|:---:|
| Q1 4 步 `windowFunnel` 文字版（50 萬事件） | **32.41** | 697.79 | **21.53×** | EXACT |
| Q2 4 步 `windowFunnel` 整數版（50 萬事件） | **28.09** | 611.09 | **21.76×** | EXACT |
| Q3 30 分鐘逾時 Session 數（50 萬事件） | **11.32** | 170.92 | **15.09×** | EXACT |
| Q4 含 Session 斷開與去重路徑轉換（50 萬事件） | **47.38** | 248.82 | **5.25×** | EXACT |

接下來四篇文章，我們會依序拆解 `windowFunnel` 四種模式與留存分析、Session 切分與 `lanque` 的跨擴充整合、路徑轉換與序列比對，以及最後一篇的一分鐘之內複製即跑範例。
