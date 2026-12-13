---
title: "資料庫迷思破解 08｜COUNT(*) 很慢，改寫 COUNT(1) 比較快？PG 19 實測四種寫法"
date: 2026-12-13T17:47:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "COUNT", "NULL", "EXPLAIN", "SQL 都市傳說", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "20 萬列表上，COUNT(*)、COUNT(1)、COUNT(id) 的計畫完全相同（Seq Scan、1,416 buffers，EXPLAIN 都顯示 count(*)），用戶端中位數 3.469、3.464、3.347 ms；COUNT(coupon_code) 會跳過 59,754 筆 NULL，回傳 140,246，也慢到 5.584 ms。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
> - [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
> - [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
> - [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
> - [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
> - **迷思八：COUNT(*) 很慢，改寫 COUNT(1) 比較快？**（本篇）
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

「`COUNT(*)` 要把每個欄位都讀出來，所以很慢，要改成 `COUNT(1)` 或 `COUNT(id)`。」這是流傳了二十年的 SQL 都市傳說。這篇在 PostgreSQL 19.0 上把四種寫法的**結果、計畫與時間**全部攤開。

## 1. 迷思說法：為什麼大家相信「COUNT(1) 比較快」

- `*` 讓人聯想到 `SELECT *`，以為會讀整列資料。
- 「換成常數 1 就不用讀欄位了」聽起來很合理，一代傳一代。
- 另一個誤解是 `COUNT(欄位)` 比較「精準」，卻忘了它的語意是**只算不是 NULL 的列**。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux，kernel 6.12）獨立 PostgreSQL 19.0，`shared_buffers=128MB`、`work_mem=4MB`；資料以 `setseed` 固定亂數產生，每個計時查詢連跑兩次、取第二次的熱快取數字。全部是同機的**相對量測**，不是通用基準。用戶端計時用 psycopg 走本機 Unix socket，每個寫法 7 輪取中位數。

**測試設計**：`orders_m8` 20 萬列，`id` 為主鍵，`coupon_code` 可為 NULL（約 30%）；`VACUUM ANALYZE` 後測試。

| 寫法 | 回傳結果 | EXPLAIN 的 Aggregate | EXPLAIN ANALYZE 第 2 次 | 用戶端 7 輪中位數 | Buffers |
|---|---:|---|---:|---:|---:|
| `COUNT(*)` | 200,000 | `count(*)` | 13.040 ms | **3.469 ms** | 1,416 |
| `COUNT(1)` | 200,000 | `count(*)` | 13.071 ms | **3.464 ms** | 1,416 |
| `COUNT(id)` | 200,000 | `count(*)` | 12.991 ms | **3.347 ms** | 1,416 |
| `COUNT(coupon_code)` | **140,246** | `count(coupon_code)` | 14.814 ms | **5.584 ms** | 1,416 |

幾件事可以從這張表直接讀出來：

1. **前三種寫法的計畫完全一樣**：Seq Scan on orders_m8、讀同樣 1,416 個 buffer，連 `EXPLAIN VERBOSE` 的 Output 都是 `count(*)`——`COUNT(1)` 與 `COUNT(id)`（`id` 是 NOT NULL 主鍵）被化簡成 `COUNT(*)`。7 輪用戶端時間 3.347–3.469 ms 之間的差距，落在各輪自己的範圍（約 3.3–3.6 ms）內，是雜訊。
2. **`COUNT(coupon_code)` 不是另一種寫法，而是另一個問題**：它少算了 `200,000 − 140,246 = 59,754` 筆 NULL。而且每列都要檢查欄位值，EXPLAIN 時間 14.814 ms 對 13 ms 左右、用戶端 5.584 ms 對 3.4 ms 左右，確實更慢。
3. **`COUNT(*)` 真的「慢」的地方在別處**：這 20 萬列表要掃完 1,416 個頁面。表越大，精確計數就越貴，跟你寫 `*` 還是 `1` 無關。

> 提醒：本篇測的是「全表精確計數」。若你的需求其實是「大概有多少列」，那是另一類問題（統計資訊估算、獨立的計數表），不在本篇範圍。

## 3. 視覺化對照圖

![迷思八：COUNT(*)、COUNT(1)、COUNT(id) 同計畫，COUNT(欄位) 會跳過 NULL](/images/posts/db-myths/myth-08-count-star-vs-one.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **要數「有幾列」就寫 `COUNT(*)`**：語意最直接，也是 SQL 標準寫法。
2. **要數「某欄位有值的有幾列」才寫 `COUNT(欄位)`**，並確認你要的就是跳過 NULL 的結果。
3. **想知道有多少種值，用 `COUNT(DISTINCT 欄位)`**，那又是不同的成本。
4. **覺得計數慢，先看計畫與 buffers**：Seq Scan 讀幾頁、能不能縮小範圍（加條件、用部分索引）、能不能接受近似值。
5. **不要為了「微優化」改寫整個專案的 COUNT**：實測沒有差別，反而增加看不懂的人。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

*資料來源：`查證資料/db-myths-06-10/results_rocky2_pg19.txt`（Exp #8，EXPLAIN 與 psycopg 用戶端 7 輪計時）；重現腳本在 `查證資料/db-myths-06-10/scripts/`。Verified 2026-12-13。*
