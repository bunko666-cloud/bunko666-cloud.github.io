---
title: "資料庫迷思破解 06｜不要用 VIEW，會拖慢效能、不能走索引？用 PG 19 看 VIEW 如何被展開"
date: 2026-12-13T17:45:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "VIEW", "view merging", "security_invoker", "OFFSET 0", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "20 萬列訂單表查 customer_id = 42 的已付款訂單：直接查表 0.055 ms、查普通 VIEW 0.033 ms，兩者計畫完全相同（Bitmap Index Scan、98 buffers）；只有加了 OFFSET 0 的「圍牆 VIEW」退化成 Seq Scan，12.282 ms、1,554 buffers。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
> - [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
> - [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
> - **迷思六：不要用 VIEW，會拖慢效能、不能走索引？**（本篇）
> - [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

「這個查詢好慢，因為你用了 VIEW。」不少團隊把這句話當成規範，新人一進來就被告知「資料庫不要用 VIEW」。這篇用 PostgreSQL 19.0 實際跑一遍：**普通 VIEW 在查詢規劃時會被直接展開成底層查詢，索引照用；真正會讓條件推不下去的，是 VIEW 裡特別的「圍牆」寫法。**

## 1. 迷思說法：為什麼大家相信「VIEW 很慢」

- VIEW 看起來像一張「先算好的表」，直覺上以為每次都要先把整個 VIEW 結果算出來，再從裡面篩。
- 早年有人遇過疊了很多層、又夾帶 `OFFSET`、`DISTINCT`、`GROUP BY` 的 VIEW 變慢，結論就被簡化成「VIEW 慢」。
- 其實「VIEW 慢」與「某個 VIEW 的寫法慢」是兩件事，後者可以用 `EXPLAIN` 檢查。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux，kernel 6.12）獨立 PostgreSQL 19.0，`shared_buffers=128MB`、`work_mem=4MB`；資料以 `setseed` 固定亂數產生，每個計時查詢連跑兩次、取第二次的熱快取數字。全部是同機的**相對量測**，不是通用基準。

**測試設計**：`orders_m6` 20 萬列（`id`、`customer_id`、`status`、`amount`、`created_at`），B-Tree 索引 `(customer_id, created_at DESC)`。其中 `status='PAID'` 有 119,794 列；`customer_id = 42` 共 98 列，已付款 58 列。三種查法拿到的都是這 58 列。

| 查法 | 執行計畫 | Execution Time | Buffers |
|---|---|---:|---:|
| (a) 直接查表 `WHERE status='PAID' AND customer_id=42` | Bitmap Index Scan → Bitmap Heap Scan | **0.055 ms** | shared hit=98 |
| (b) 普通 VIEW `v_active_orders`（`WHERE status='PAID'`） | **與 (a) 完全相同**，VIEW 已被展開 | **0.033 ms** | shared hit=98 |
| (c) 圍牆 VIEW `v_active_orders_fence`（加 `OFFSET 0`） | Seq Scan（119,794 列）→ Subquery Scan 再濾掉 119,736 列 | **12.282 ms** | shared hit=1,554 |

(a) 與 (b) 的 0.055 與 0.033 ms 都在雜訊等級（兩者連跑兩次第一次分別是 0.141、0.042 ms，第一次多半是冷快取），重點是**計畫一模一樣**：優化器把 `customer_id = 42` 與 VIEW 內的 `status='PAID'` 合併，直接走 `idx_orders_m6_cust_created`。(c) 的 `OFFSET 0` 是經典的「優化圍牆」：它要求子查詢先完整算完，`customer_id = 42` 只能在外層當 Filter，所以先掃了 11 萬多列再丟掉，buffers 從 98 變成 1,554，時間約 **220–370 倍**（相對 0.055／0.033 ms）。

### 補充：VIEW 的另一個價值——權限邊界與 `security_invoker`

PG 15 起可以對 VIEW 設定 `security_invoker`。我們建了只擁有 VIEW `SELECT` 權限、沒有底層表權限的角色 `m6_reader`：

- `security_invoker = false`（預設，以 VIEW 擁有者權限執行）：回傳 **58** 筆。
- `security_invoker = true`（以呼叫者權限執行）：**ERROR 42501，對資料表 orders_m6 的權限不足**——RLS 與欄位權限會跟著呼叫者走。
- 開啟 `security_invoker` 之後，同一個查詢的計畫沒有變：仍是 Bitmap Index Scan，**0.077 ms、98 buffers**。

## 3. 視覺化對照圖

![迷思六：普通 VIEW 被展開，只有圍牆 VIEW 會退化成 Seq Scan](/images/posts/db-myths/myth-06-view-merging.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **把 VIEW 當介面層與權限邊界使用**：隱藏欄位、固定業務條件、讓應用程式不必知道底層表結構，這些都不會拖慢查詢。
2. **懷疑慢時看 `EXPLAIN (ANALYZE, BUFFERS)`，不要看 VIEW 的名字**：如果計畫裡出現 `Subquery Scan on 你的VIEW名`，就代表有圍牆；沒有，就是被展開了。
3. **VIEW 內避免不必要的 `OFFSET`、`LIMIT`**（本篇只實測 `OFFSET 0`；`DISTINCT`、`GROUP BY`、視窗函數也可能影響條件下推，請對你的實際寫法用 `EXPLAIN` 驗證）。
4. **需要用呼叫者身分檢查權限／RLS 時，開 `security_invoker = true`**，並記得替呼叫者授權底層表。
5. **疊層數不是重點，可讀性才是**：能展開的 VIEW 疊三層和疊一層的計畫通常一樣，但每多一層，維運者就多一層要追的邏輯。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

延伸：[迷思十：SELECT * 與 VIEW 欄位凍結](/posts/db-myth-10-select-star-harmless/)一起看，會更清楚 VIEW 的「介面」特性。

*資料來源：`查證資料/db-myths-06-10/results_rocky2_pg19.txt`（Exp #6）；重現腳本在 `查證資料/db-myths-06-10/scripts/`。Verified 2026-12-13。*
