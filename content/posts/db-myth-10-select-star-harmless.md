---
title: "資料庫迷思破解 10｜SELECT * 只是多打幾個字，反正沒差？覆蓋索引、TOAST 與 VIEW 欄位凍結"
date: 2026-12-13T17:49:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "SELECT *", "TOAST", "Index Only Scan", "覆蓋索引", "VIEW", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "10 萬篇文章（內文 4,000 字元、TOAST 503 MB）取最新 50 篇：只選 title 走 Index Only Scan，輸出 1kB、0.023 ms；SELECT * 輸出 199kB、0.168 ms，序列化階段多讀 221 個 buffer。用戶端 50 筆回傳 701 bytes 對 202,502 bytes。另外，CREATE VIEW AS SELECT * 之後新增的欄位不會出現在 VIEW 裡。"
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
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - **迷思十：SELECT * 只是多打幾個字，反正沒差？**（本篇）
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

「`SELECT *` 只是少打幾個字，小表而已，有差嗎？」在小表開發時確實沒差；但資料表長大、欄位變多、出現大文字欄位之後，`SELECT *` 會同時讓三件事變糟。這篇用 PostgreSQL 19.0 全部量出來。

## 1. 迷思說法：為什麼大家相信「SELECT * 沒差」

- 開發階段的資料表小、欄位少，慢不到哪去。
- 看一般 `EXPLAIN ANALYZE` 的時間，`SELECT *` 與只選欄位似乎差不多（後面會看到為什麼這是錯覺）。
- 欄位變多、加了大欄位以後，沒有人回頭把 `SELECT *` 改掉。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux，kernel 6.12）獨立 PostgreSQL 19.0，`shared_buffers=128MB`、`work_mem=4MB`；資料以 `setseed` 固定亂數產生，每個計時查詢連跑兩次、取第二次的熱快取數字。全部是同機的**相對量測**，不是通用基準。用戶端計時用 psycopg 走本機 Unix socket，7 輪取中位數。

**測試設計**：`articles_m10` 10 萬列，`pg` 類別 20,000 列；每列 `body_text` 4,000 字元，表本體 9,008 kB，TOAST 503 MB。覆蓋索引 `(category, created_at DESC) INCLUDE (title)`，大小 4,864 kB；`VACUUM ANALYZE` 後測「`pg` 類最新 50 篇」。

### 差異一：覆蓋索引 vs 回表＋解 TOAST

| 查詢 | 計畫 | Execution Time（第 2 次） | 序列化輸出 |
|---|---|---:|---:|
| `SELECT title …` | **Index Only Scan**（7 buffers） | **0.023 ms** | **1kB** |
| `SELECT * …` | Index Scan＋回表（計畫 6 buffers） | **0.168 ms** | **199kB**，序列化階段另讀 **221** buffers |
| 對照：一般 `EXPLAIN ANALYZE` 的 `SELECT *` | 同上，**不解 TOAST** | 0.014 ms | （不計） |

這張表有兩個值得注意的地方：

- **一般 `EXPLAIN ANALYZE` 會騙人**：它不會真的把大欄位從 TOAST 取出來，所以 `SELECT *` 看起來只要 0.014 ms。加上 `EXPLAIN (ANALYZE, SERIALIZE)` 後才看得到真正「搬資料」的成本——輸出 199kB 與額外的 221 個 buffer。
- **Index Only Scan 這次的 `Heap Fetches` 是 50，不是 0**。即使事先跑過 `VACUUM ANALYZE`，這 50 列還是回了表確認可見性，代表可見性對應表（visibility map）當時沒有完全標好（本次沒有追查原因）。所以 Index Only Scan 的好處**取決於可見性狀態**，不是「寫了覆蓋索引就保證 0 次回表」；但即使這樣，輸出 1kB 對 199kB 的差距依然存在。

### 差異二：用戶端真正收到的資料量

| 查詢（50 筆） | 用戶端中位數（7 輪） | 回傳資料量 |
|---|---:|---:|
| `SELECT title` | **0.247 ms** | 701 bytes（0.7 KiB） |
| `SELECT *` | **1.206 ms** | 202,502 bytes（197.8 KiB），約 **289 倍** |

用戶端時間約 4.9 倍；而這是本機 Unix socket，沒有網路頻寬的限制。實際跨網路時，多出的 197 KiB（每次請求）會直接變成頻寬與記憶體壓力。

### 差異三：VIEW 的欄位清單會「凍結」

```sql
CREATE VIEW v_art AS SELECT * FROM articles_m10;
ALTER TABLE articles_m10 ADD COLUMN subtitle text;
\d v_art
```

`\d v_art` 只有 **5 欄**：`id`、`category`、`created_at`、`title`、`body_text`。新增的 `subtitle` **不在 VIEW 裡**；`pg_get_viewdef` 也顯示 `SELECT *` 在建立 VIEW 時就被展開成固定的欄位清單。反過來，嘗試 `ALTER TABLE articles_m10 DROP COLUMN body_text` 會被擋下：**ERROR 2BP01，VIEW v_art 依存於該欄位**。

## 3. 視覺化對照圖

![迷思十：SELECT * 讓覆蓋索引、TOAST 與 VIEW 欄位都出問題](/images/posts/db-myths/myth-10-select-star-toast.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **應用程式查詢一律明確列出欄位**，尤其是有大文字、JSON、bytea 欄位的表。
2. **熱門查詢設計覆蓋索引（`INCLUDE`）**，並用 `EXPLAIN (ANALYZE, BUFFERS)` 檢查 `Heap Fetches`；`VACUUM` 正常運作才能讓 Index Only Scan 發揮。
3. **量測有大欄位的查詢，加上 `SERIALIZE` 選項**（`EXPLAIN (ANALYZE, BUFFERS, SERIALIZE)`），不要被一般 `EXPLAIN ANALYZE` 的低時間誤導。
4. **VIEW 裡不要用 `SELECT *`**：明確列欄位，新增欄位要更新 VIEW 時才是有意識的決定。
5. **探索資料用 `SELECT *` 沒問題**，加上 `LIMIT`；只是不要把這個寫法帶進正式程式碼。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)

延伸：[迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)——VIEW 本身不慢，但它的欄位清單要自己管。

*資料來源：`查證資料/db-myths-06-10/results_rocky2_pg19.txt`（Exp #10，EXPLAIN SERIALIZE 與 psycopg 用戶端 7 輪計時）；重現腳本在 `查證資料/db-myths-06-10/scripts/`。Verified 2026-12-13。*
