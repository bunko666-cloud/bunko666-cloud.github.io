---
title: "資料庫迷思破解 09｜不要在資料庫 JOIN，撈回程式跑迴圈比較好擴展？N+1 的真實成本"
date: 2026-12-13T17:48:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "JOIN", "N+1", "Memoize", "ORM", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "取 500 筆最新訂單與客戶名：1 次 JOIN 用戶端中位數 3.248 ms；先撈訂單再逐筆查客戶的 N+1（501 次查詢）要 23.842 ms，約 7.3 倍。每個內層查詢在伺服器上只要 0.004–0.009 ms，慢的是 501 次往返。"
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
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - **迷思九：不要在資料庫 JOIN，撈回程式跑迴圈比較好擴展？**（本篇）
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

「JOIN 會鎖表、會拖垮資料庫，不如把資料撈回應用程式，自己迴圈組起來，資料庫才好擴展。」這句話在 ORM 與微服務時代特別常聽到。我們在 PostgreSQL 19.0 上實際比一次：**同樣的 500 筆訂單加客戶名，一次 JOIN 對上 1 + 500 次查詢。**

## 1. 迷思說法：為什麼大家相信「JOIN 要拆開」

- 「資料庫是最難擴充的一層，所以工作要盡量搬到應用程式」的直覺。
- ORM 的延遲載入（lazy loading）很方便，卻容易在不知不覺中產生 N+1 查詢。
- 每一個單筆查詢在資料庫裡都「很快」，加總起來的往返成本很少人量。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux，kernel 6.12）獨立 PostgreSQL 19.0，`shared_buffers=128MB`、`work_mem=4MB`；資料以 `setseed` 固定亂數產生，每個計時查詢連跑兩次、取第二次的熱快取數字。全部是同機的**相對量測**，不是通用基準。用戶端計時用 psycopg 走本機 Unix socket，7 輪取中位數。

**測試設計**：`customers_m9` 1 萬列、`orders_m9` 20 萬列（`created_at` 有索引）。工作是「取最新 500 筆訂單，並附上客戶名稱」：

- **JOIN**：一句 `SELECT … FROM orders_m9 o JOIN customers_m9 c ON c.id = o.customer_id ORDER BY o.created_at DESC LIMIT 500`。
- **N+1**：先撈 500 筆訂單，再對每一筆執行 `SELECT full_name FROM customers_m9 WHERE id = ...`，共 **501 次**往返。

| 做法 | 往返次數 | 用戶端中位數（7 輪範圍） |
|---|---:|---:|
| 1 次 JOIN | 1 | **3.248 ms**（2.815–3.652） |
| N+1 迴圈 | 501 | **23.842 ms**（23.248–24.265） |

N+1 約是 JOIN 的 **7.3 倍**，兩組 7 輪範圍完全沒有重疊。

伺服器端看 JOIN 的計畫：`Limit → Nested Loop`，外層用 `idx_orders_m9_created` 的 Index Scan 抓 500 筆，內層是 **Memoize**（500 次查找中 12 次命中快取、488 次未命中，改走 `customers_m9_pkey` 主鍵索引），`Execution Time` **0.829 ms**（第 2 次；第 1 次 1.149 ms），共 1,963 個 buffer。反過來，N+1 裡每一句 `WHERE id = 4242` 這類單筆查詢，在伺服器上只要 **0.004–0.009 ms**。

所以 N+1 的成本不是來自「查詢複雜」，而是 **501 次來回**：23.842 ms ÷ 501 ≈ **每次往返 0.048 ms**。而這還是在最理想的條件下——同一台機器、本機 Unix socket、沒有連線池等待、沒有網路延遲。實際跨機器時，每次往返還要再加上網路延遲，501 次會線性放大（本篇沒有實測跨機器數字）。

## 3. 視覺化對照圖

![迷思九：1 次 JOIN 對上 501 次往返的 N+1](/images/posts/db-myths/myth-09-join-vs-n-plus-1.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **要「一起用」的資料，優先在資料庫用 JOIN 一次取回**，讓優化器選 Nested Loop、Hash Join 或 Merge Join。
2. **偵測 N+1**：開啟 `pg_stat_statements` 或慢查詢紀錄，找「同一個語句執行次數極高、單次極快」的查詢——那就是迴圈的足跡。
3. **ORM 用預先載入（eager loading / `JOIN FETCH` / `IN (...)` 批次查）取代逐筆延遲載入**。
4. **真的需要拆開時（跨服務、跨資料庫）**，也用批次查詢（一次傳 500 個 id）取代 500 次單筆查詢。
5. **別用本機測試判斷「往返沒差」**：把測試放到真正的網路拓撲與連線池設定下再量。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

*資料來源：`查證資料/db-myths-06-10/results_rocky2_pg19.txt`（Exp #9，EXPLAIN 與 psycopg 用戶端 7 輪計時）；重現腳本在 `查證資料/db-myths-06-10/scripts/`。Verified 2026-12-13。*
