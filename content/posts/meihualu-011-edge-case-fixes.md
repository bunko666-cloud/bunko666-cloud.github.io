---
title: "無限時間戳、超大參數與 NULL 錯誤碼：meihualu 與 meihualu_portable 0.1.1 的三項修正"
date: 2026-12-18T16:03:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "meihualu", "台灣梅花鹿", "meihualu_portable", "可攜版", "infinity", "邊界案例", "錯誤碼", "台灣原生動物擴充系列"]
description: "替台灣梅花鹿寫可攜版時，對照測試抓到 Rust 版兩個邊界問題：無限時間戳被當成一般數字計算，超大的 max_steps 會讓後端程序中止。0.1.1 讓 Rust 版與可攜版一起修正，並統一 NULL 參數的錯誤碼。本文先用白話說明，再列出驗證結果與升級方式。"
cover:
  image: "/images/posts/meihualu-portable-pg19-plpgsql-pg-tle/meihualu-portable-hero.png"
  alt: "台灣梅花鹿可攜版 meihualu_portable"
---

在[台灣梅花鹿可攜版 meihualu_portable](/posts/meihualu-portable-pg19-plpgsql-pg-tle/)的文章最後，我們提到對照測試抓到 Rust 版的兩個問題，當時只回報、沒有修改。之後決定兩個版本一起修，並同時發布 0.1.1。這篇文章說明修正了什麼、為什麼這樣修，以及怎麼驗證。

## 白話版：三個小修正

### 一、無限遠的時間，不能拿來算時間差

PostgreSQL 的時間戳有兩個特別的值：`infinity`（無限遠的未來）和 `-infinity`（無限遠的過去）。

梅花鹿的函式內部把時間戳換成「距離 2000-01-01 幾微秒」的 64 位元整數。無限時間戳剛好對應這個整數的最大值和最小值，0.1.0 把它們當成普通時間繼續計算，兩個時間相減時就會溢位、繞回。例如 `meihualu_session_durations(ARRAY['-infinity','infinity']::timestamptz[], 30)` 回傳 `{-1e-06}`，一個負的持續時間，這沒有意義。

0.1.1 的做法和[台灣藍鵲 0.1.1](/posts/heixiong-lanque-011-edge-case-fixes/)一樣：**只要時間戳陣列裡有無限值，就直接回報清楚的錯誤**（SQLSTATE `22008`）。13 個接受時間戳陣列的函式都這樣處理。`meihualu_session_bounds` 對一般時間戳回傳的時間區間不變。

### 二、參數決定結果有多大時，要先設上限

`meihualu_funnel_counts(max_steps, reached_steps)` 會回傳一個長度等於 `max_steps` 的陣列。0.1.0 的 Rust 版在 `max_steps` 非常大時，例如 `meihualu_funnel_counts(2147483647, ARRAY[1])`，會先配置一大塊記憶體，配置失敗就讓整個後端程序中止，連線跟著斷掉。

可攜版 0.1.0 已經在 `max_steps` 大於 10000000 時回報可以攔截的錯誤。0.1.1 讓 Rust 版採用**同一個上限、同一個錯誤碼與同一句訊息**（SQLSTATE `54000`）。

我們也檢查了其他由使用者參數決定大小的配置。`meihualu_retention` 會回傳長度等於 `num_buckets` 的陣列，是唯一類似的地方；它在 0.1.0 遇到極大值時會得到 PostgreSQL 自己的「陣列大小超過上限」錯誤，沒有觀察到後端中止，但為了規則一致，0.1.1 也套用同一個 10000000 的上限。其他函式配置的記憶體只和輸入陣列的長度有關，不需要另外設上限。

### 三、NULL 參數的錯誤，統一一種寫法

`meihualu_path_transitions` 和 `meihualu_sequence_match` 不是 STRICT 函式，遇到不允許的 NULL 參數時會自己報錯。0.1.0 的訊息是 Rust 框架產生的 `0 was null`、`argument 3 must not be null`，錯誤碼是籠統的 `XX000`。

0.1.1 改成和其他擴充一致的寫法（與 lanque 0.1.2 相同）：SQLSTATE `22004`，訊息為 `<函式名>: argument "<參數名>" must not be NULL`，直接指出是哪個參數。STRICT 函式遇到 NULL 參數仍然回傳 NULL，行為不變。

檢查順序也統一了：**先檢查 NULL，再檢查無限時間戳**，Rust 版和可攜版順序相同。

| 情況 | 0.1.0 | 0.1.1（Rust 版與可攜版相同） |
|---|---|---|
| 時間戳陣列含 `infinity` / `-infinity` | 溢位繞回，得到不合理的結果 | 錯誤 22008 |
| `meihualu_funnel_counts(2147483647, ARRAY[1])` | Rust 版中止後端程序；可攜版錯誤 54000 | 錯誤 54000 |
| `meihualu_retention(..., 10000001)` | 正常回傳 | 錯誤 54000 |
| `meihualu_path_transitions(NULL, ARRAY['a'])` | 錯誤 XX000 `0 was null` | 錯誤 22004 `meihualu_path_transitions: argument "ts" must not be NULL` |

## 技術版：驗證

> 驗證環境：Debian GNU/Linux 13 (trixie)，x86_64，PostgreSQL 19.0，以及 PGDG 的 14.25、15.20、16.16、17.12、18.7；pg_tle 1.5.3；rustc 1.100.1，cargo-pgrx 0.19.5。只做功能驗證，沒有做效能測試。

### 對照測試

對照案例由 3,203 個增加到 3,282 個，新增的案例包括：多維陣列中的無限值、無限值與 NULL 元素並存、無限值搭配其他無效參數、NULL 與無限值同時出現（確認 NULL 先報錯）、`max_steps` / `num_buckets` 在上限附近與極大值。預期錯誤現在同時比對 SQLSTATE 與訊息。

| 比較 | PostgreSQL 19.0 結果 |
|---|---|
| Python 參考 vs Rust meihualu 0.1.1 | 3282/3282 |
| Python 參考 vs meihualu_portable 0.1.1 | 3282/3282 |
| Rust vs 可攜版輸出相同 | 3282/3282 |

可攜版在 PostgreSQL 14–19、三種安裝方式（純 SQL 腳本、檔案系統 `CREATE EXTENSION`、pg_tle）共 18 組，本機與 GitHub Actions 都是 3282/3282，解除安裝後沒有殘留函式。

幾個例子：

~~~sql
SET statement_timeout = '60s';
SET temp_file_limit = '1GB';

SELECT meihualu_session_count(ARRAY['2026-03-01 00:00+08','infinity']::timestamptz[], 60);
-- ERROR:  22008: meihualu_session_count: infinite timestamp is not supported (argument "ts")

SELECT meihualu_funnel_counts(2147483647, ARRAY[1]);
-- ERROR:  54000: meihualu_funnel_counts: max_steps 2147483647 is too large (limit 10000000)

SELECT meihualu_sequence_match(ARRAY['2026-03-01 00:00+08']::timestamptz[], NULL, ARRAY['a']);
-- ERROR:  22004: meihualu_sequence_match: argument "events" must not be NULL
~~~

### 從 0.1.0 升級

14 個函式的名稱與簽章都沒有變。

- **Rust 版**：安裝 0.1.1 的共享函式庫，再執行 `ALTER EXTENSION meihualu UPDATE TO '0.1.1';`。在 PostgreSQL 19.0 測試，升級後的函式目錄與全新安裝相同，3,282 個案例全部通過。
- **可攜版（檔案系統）**：放入 0.1.1 的檔案後執行 `ALTER EXTENSION meihualu_portable UPDATE TO '0.1.1';`。
- **可攜版（pg_tle）**：先用 `pgtle.install_update_path` 註冊升級腳本 `meihualu_portable--0.1.0--0.1.1.sql`，再執行同樣的 `ALTER EXTENSION`。
- **可攜版（純 SQL 腳本）**：這種安裝沒有版本記錄，先執行 `uninstall_plain.sql`，再執行新的 `install_plain.sql`。

可攜版的兩種升級路徑在 PostgreSQL 14–19 都測過：升級後版本為 0.1.1，31 個函式（含內部輔助函式）的定義與全新安裝完全相同；升級後的資料庫也通過全部 3,282 個案例。

## 小結

- 無限時間戳不再算出沒有意義的結果，而是明確報錯。
- 由參數決定大小的結果陣列有了共同上限，不會再讓後端程序中止。
- NULL 參數的錯誤碼與訊息統一，而且 NULL 一定先於無限值檢查。
- Rust 版、可攜版與 Python 參考在 3,282 個案例上完全一致。

原始碼：[meihualu 0.1.1](https://github.com/bunko666-cloud/meihualu/releases/tag/v0.1.1) · [meihualu_portable 0.1.1](https://github.com/bunko666-cloud/meihualu_portable/releases/tag/v0.1.1) · 前文：[台灣梅花鹿可攜版 meihualu_portable](/posts/meihualu-portable-pg19-plpgsql-pg-tle/)
