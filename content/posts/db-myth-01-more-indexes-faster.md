---
title: "資料庫迷思破解 01｜索引加越多，查詢就越快？用 PG 19 實測看懂索引的帳本"
date: 2026-12-13T17:21:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "索引", "B-Tree", "Skip Scan", "HOT Update", "GIN", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "索引讀得快是真的，但它也有帳要付：部分覆蓋索引把 38.968 ms 壓到 0.030 ms、體積只有全覆蓋索引的 2,400 kB 對 105 MB；在常被更新的欄位上多建一條索引，HOT 比例從 73.57% 掉到 0.00%、表＋索引從 22 MB 膨脹到 42 MB。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - **迷思一：索引加越多，查詢就越快？**（本篇）
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
> - [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
> - [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
> - [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
> - [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

很多人第一次遇到慢查詢，直覺就是「加索引」；第二次遇到，就「再加一條」。久了，一張表掛十幾條索引，誰也不敢刪。這篇用我們在 PostgreSQL 19.0 上實際跑過的紀錄，把索引當成一本帳來看：**收入是讀取變快，支出是寫入、空間，以及選錯工具時的反效果。**

## 1. 迷思說法：為什麼大家相信「越多越快」

- 教科書的第一個索引例子，通常是「沒索引 Seq Scan、有索引 Index Scan，快了幾百倍」，印象太深刻。
- 讀取變快立刻看得到；寫入變慢、表變胖、VACUUM 變累，則是幾週後才慢慢浮現，很少有人把兩件事連起來。
- 索引種類越來越多（B-Tree、GIN、部分索引、INCLUDE、運算式索引），容易以為「全部都建一套」最保險。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux 10.3、6 vCPU、7.5 GiB RAM）獨立 PostgreSQL 19.0，200 萬列 `orders`、5 萬列庫存表；JSONB 案例在 Rocky VM 的 PG 19.0（`jsonb50`）。全部是同機、熱快取的**相對量測**，不是通用基準。

### 收入：選對的索引，讀取端真的很賺

| 情境 | 沒有合適索引 | 用對索引之後 |
|---|---|---|
| 查近期取消訂單（`status='cancelled'` 只佔 3%） | Parallel Seq Scan **38.968 ms**（30,536 buffers） | 部分覆蓋索引 Index Only Scan **0.030 ms**（4 buffers、`Heap Fetches: 0`） |
| 跳過複合索引的前導欄 | Parallel Seq Scan **26.381 ms**（30,460 buffers） | PG 19 B-Tree Skip Scan **0.527 ms**（131 buffers） |

同一個需求，索引大小也差很多：全覆蓋 `INCLUDE` 索引 **105 MB**、一般複合索引 **71 MB**，而只涵蓋 `status='cancelled'` 的**部分覆蓋索引只有 2,400 kB**（約小 44 倍）。Skip Scan 則代表：很多「為了第二欄再建一條」的索引，在 PG 19 其實可以省下來。

### 支出：多一條索引，寫入端要付錢

對 5 萬列庫存表各做 5 輪全表 `UPDATE`（共 25 萬次）：

| 表 | 設計 | HOT 比例 | Heap | 索引 | 總計 |
|---|---|---:|---:|---:|---:|
| `inv_hot` | `fillfactor=70`，被更新的 `stock_qty` **沒有**索引 | **73.57%**（183,917／250,000） | 20 MB | 2,200 kB | **22 MB** |
| `inv_nonhot` | `fillfactor=100`，`stock_qty` **有**索引 | **0.00%** | 36 MB | 5,672 kB | **42 MB** |

只因為在「常被改的欄位」上多了一條索引，HOT（Heap-Only Tuple）更新完全失效，總體積 **1.91 倍**、索引 **2.58 倍**。而且 `VACUUM` 之後，作業系統上的檔案大小一個 byte 都沒變小。

### 選錯工具：索引在，但比不用更糟

- **`jsonb_path_ops` 遇到 `.**` 萬用路徑**：只能全索引掃描，讀了 **14,062** 個 buffer，比直接 Seq Scan 的 **10,000** 還多；它也完全不支援 `?` 這類鍵存在運算子。
- **裝了 `intarray` 之後寫 `@>`**：運算子被解析成 `_int_contains`，原本的 `array_ops` GIN 索引直接用不到、改走 Seq Scan；要改建 `gin__int_ops` 或寫 `OPERATOR(pg_catalog.@>)`。

## 3. 視覺化對照圖

![迷思一：索引的讀取收穫與寫入代價對照](/images/posts/db-myths/myth-01-index-tradeoff.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **先有慢查詢，再有索引。** 用 `EXPLAIN (ANALYZE, BUFFERS)` 確認瓶頸真的是掃描，而不是寫法（例如欄位被函數包住、型別不符）。
2. **熱條件只佔少數列時，優先考慮部分索引**，必要時加 `INCLUDE` 讓它走 Index Only Scan。注意：查詢條件必須能推出索引條件，prepared statement 的 generic plan 可能用不到部分索引。
3. **建第二條複合索引前，先看 PG 19 Skip Scan 能不能接手**（計畫裡會出現 `Index Searches`）。
4. **高頻更新的欄位盡量不建索引**，並把 `fillfactor` 設在 70～80，用 `pg_stat_user_tables.n_tup_hot_upd` 追 HOT 比例。
5. **JSONB 選 GIN 運算子類別前先確認查詢形狀**：只用 `@>` 查精準路徑才選 `jsonb_path_ops`；需要 `?` 或 `.**` 用預設 `jsonb_ops`；數值範圍改建運算式 B-Tree。
6. **定期盤點沒被用的索引**（`pg_stat_user_indexes.idx_scan`），每一條都要說得出它服務哪條 SQL。

## 5. 系列導覽與延伸閱讀

- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

延伸深度文：[不背參數口訣：用 200 萬筆資料與 16 份實機 Log 拆穿 PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點](/posts/pg19-perf-tuning-lock-sql-lab/)、[系列六完整課綱](/courses/pg19-perf-tuning-lock-sql/)。

*資料來源：`課程/pg19-perf-tuning-lock-sql/verification/results/exp2_sql_index_showdowns.txt`、`exp2c_covering_partial_fixed.txt`、`exp3_mvcc_hot_locks.txt`；`查證資料/50-jsonb-index-line/結果.md`；`查證資料/43-pg-index-course/pg-index-course/驗證紀錄.md`（G5、G6）。Verified 2026-12-13。*
