---
title: "資料庫迷思破解 03｜分頁用 OFFSET 最簡單，資料多了再說？深分頁的延遲懸崖"
date: 2026-12-13T17:23:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "分頁", "OFFSET", "Keyset Pagination", "pgbench", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "OFFSET 必須先算出再丟掉前 N 列：100 萬列 orders 在位置 900,000 時 OFFSET 要 60.396 ms、讀 128,231 個 buffer，Keyset 游標只要 0.038 ms、6 個 buffer；4 連線吞吐 54 對 106,692 tps。但 OR 展開式少了一個範圍條件，Keyset 也會慢回 62.6 ms。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - **迷思三：分頁用 OFFSET 最簡單，資料多了再說？**（本篇）
> - [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
> - [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
> - [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
> - [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

`LIMIT 20 OFFSET 200` 幾乎是每個人寫的第一個分頁。資料量小的時候它完全沒問題，所以大家習慣「之後再說」。問題是，「之後」通常發生在正式環境、使用者最多的時候。這篇用 pgbench 量出一條完整的曲線，讓你看見懸崖從哪裡開始。

## 1. 迷思說法：為什麼大家先用 OFFSET

- 寫法最直覺，ORM 與後台框架預設就是 `page` + `size`。
- 前幾頁永遠很快（位置 0 時 0.032 ms），測試環境很難發現問題。
- 「跳到第 N 頁」的 UI 需求，讓人覺得只能用 OFFSET。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：Rocky VM 上的 PostgreSQL 19.0（`perf48`），`orders` 100 萬列，每頁 20 筆，索引 `(ordered_at, order_id)`。筆電效能模式、熱快取；pgbench 單連線，暖機 5 秒後 3 次 × 15 秒取中位數。七種寫法在每個位置取回的 20 個 `order_id` 全部相同（md5 比對）。

```sql
-- M1：OFFSET
SELECT order_id, ordered_at, amount FROM orders
ORDER BY ordered_at DESC, order_id DESC LIMIT 20 OFFSET :off;

-- M4：Keyset（row value 比較，帶唯一鍵 tie-breaker）
SELECT order_id, ordered_at, amount FROM orders
WHERE (ordered_at, order_id) < (to_timestamp(:ts), :id)
ORDER BY ordered_at DESC, order_id DESC LIMIT 20;
```

| 位置 | M1 OFFSET（回表） | M2 OFFSET（覆蓋索引） | M3 延遲 join | **M4 Keyset** |
|---|---:|---:|---:|---:|
| 0 | 0.032 ms | 0.031 ms | 0.094 ms | 0.042 ms |
| 10,000 | 0.700 ms | 0.428 ms | 0.530 ms | 0.041 ms |
| 100,000 | 6.606 ms | 3.925 ms | 4.009 ms | 0.038 ms |
| 500,000 | 34.393 ms | 19.926 ms | 20.091 ms | 0.040 ms |
| 900,000 | **60.396 ms** | 35.681 ms | 35.880 ms | **0.038 ms** |

三個值得記住的觀察：

1. **OFFSET 是線性的**：位置變 10 倍，延遲也差不多變 10 倍。位置 900,000 時 M1 約是 M4 的 **1,600 倍**。第 1 次 `EXPLAIN (ANALYZE, BUFFERS)`：M1 讀 **128,231** 個 buffer、掃過 900,020 列；M4 只讀 **6** 個 buffer、20 列。
2. **覆蓋索引與延遲 join 只是減半，沒有改變線性**：M2 少讀 heap（3,452 對 128,231 個 buffer），延遲約一半；常被推薦的延遲 join（M3）在這組資料上和 M2 幾乎相同（35.9 ms），因為子查詢仍要走完前面的列。
3. **4 連線吞吐**（位置 900,000）：M1 **54.085 tps**，M4 **106,692 tps**，M7 覆蓋 Keyset **114,934 tps**。

### Keyset 也有陷阱：OR 展開式少一個條件

有人不用 row value，而是手寫 `ordered_at < ts OR (ordered_at = ts AND order_id < id)`（M5）。它的條件全部落在 Filter：位置 900,000 時濾掉 900,000 列、128,231 個 buffer、**62.6 ms**，和 OFFSET 一樣慢。多加一個看似多餘的 `ordered_at <= ts`（M6）後，索引能定位，只濾掉 1～5 列，回到 **0.048 ms**。

另一組在 `rocky2`、200 萬列的對照也一致：`OFFSET 500000 LIMIT 20` **63.475 ms**（9,534 buffers），Keyset **0.050 ms**（4 buffers）。

## 3. 視覺化對照圖

![迷思三：OFFSET 與 Keyset 分頁延遲曲線](/images/posts/db-myths/myth-03-offset-vs-keyset.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **無限捲動、「下一頁」、API 匯出、批次處理：一律用 Keyset。** 回傳最後一筆的 `(排序欄, 唯一鍵)` 當游標。
2. **排序欄一定要帶唯一鍵 tie-breaker**，並建立同順序的複合索引，例如 `(ordered_at, order_id)`。
3. **優先用 row value 比較 `(a, b) < ($1, $2)`**；如果非用 OR 展開不可，補上 `a <= $1` 範圍條件，再用 EXPLAIN 確認不是全落在 Filter。
4. **真的需要「跳到第 N 頁」時**：限制最大頁數，或只對前幾十頁開放 OFFSET；後台報表可接受，前台高流量清單不行。
5. **別把覆蓋索引或延遲 join 當解藥**，它們只把斜率減半。
6. 驗收時**一定要測深頁**（例如第 1 萬頁），不要只測第 1 頁。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

延伸深度文：[PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點](/posts/pg19-perf-tuning-lock-sql-lab/)（含 200 萬列 Keyset 對照）。參考：Markus Winand〈No Offset〉與 PostgreSQL 手冊 `queries-limit` 也都說明了 OFFSET 必須先算出被跳過的列。

*資料來源：`查證資料/48-sqlperf-paging-notin/結果.md`（第 1 節，效能模式主結果）、`rocky/sql/pt1-M*.pgb`；`課程/pg19-perf-tuning-lock-sql/verification/results/exp2_sql_index_showdowns.txt`（2A 段）。Verified 2026-12-13。*
