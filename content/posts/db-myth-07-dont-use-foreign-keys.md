---
title: "資料庫迷思破解 07｜不要建外鍵，靠程式檢查比較快？真正拖慢 DELETE 的是子表沒建索引"
date: 2026-12-13T17:46:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "外鍵", "Foreign Key", "索引", "資料完整性", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "子表 20 萬列、外鍵欄位沒建索引時，刪一位沒有訂單的客戶，外鍵觸發器要 3.706 ms；補上索引後降到 0.034 ms（約 109 倍）。外鍵本身的寫入成本很小：單列 INSERT 的 pgbench 平均延遲 0.331–0.359 ms 對 0.331–0.341 ms，差異落在雜訊內。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
> - [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
> - [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
> - [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
> - **迷思七：不要建外鍵，靠程式檢查比較快？**（本篇）
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

「外鍵會拖慢寫入，高流量系統不要建，在程式裡檢查就好。」這句話有一半是真的：外鍵確實要付成本。但在 PostgreSQL 19.0 實測，**成本主要不在「有外鍵」，而在「子表的外鍵欄位沒有索引」；而「靠程式檢查」換來的，是一個隨時會出現孤兒資料的資料庫。**

## 1. 迷思說法：為什麼大家相信「外鍵要避開」

- 外鍵每次寫入都要多做檢查，直覺上「一定比較慢」。
- 刪除父表資料突然變得很慢，大家就把罪魁禍首指向「外鍵」，其實是「被外鍵檢查的那一端沒有索引」。
- 以為「程式都會檢查」，卻忘了批次腳本、手動修資料、不同服務各自寫入，都可能繞過程式。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：`rocky2`（Rocky Linux，kernel 6.12）獨立 PostgreSQL 19.0，`shared_buffers=128MB`、`work_mem=4MB`；資料以 `setseed` 固定亂數產生，每個計時查詢連跑兩次、取第二次的熱快取數字。全部是同機的**相對量測**，不是通用基準。

**測試設計**：`customers_m7` 1 萬列（主鍵 `id`），`orders_m7` 20 萬列（`customer_id REFERENCES customers_m7(id)`）。我們刪除 `id = 9999`——這位客戶沒有訂單，刪除不會違反外鍵，每次都包在 `BEGIN; … ROLLBACK;` 裡。

### 沒索引時：每次刪父表，都要掃整張子表

| 情境 | Trigger for constraint orders_m7_customer_id_fkey | Execution Time |
|---|---:|---:|
| 子表 `customer_id` **沒有索引**，刪 1 位客戶 | **3.706 ms**（calls=1） | 3.735 ms |
| 同上，一次刪 2 位客戶 | **7.806 ms**（calls=2） | 7.843 ms |
| `CREATE INDEX ... ON orders_m7(customer_id)` 之後，刪 1 位 | **0.034 ms**（calls=1） | 0.046 ms |
| 有索引，刪 2 位 | **0.036 ms**（calls=2） | 0.048 ms |

`DELETE` 本身是主鍵 Index Scan（3 個 buffer），**時間幾乎全部花在外鍵觸發器**（3.706 ms 佔了總時間 3.735 ms 的絕大部分）：沒有索引時，它要為每一位被刪的客戶掃一次 20 萬列子表；補上索引後，同樣的工作從 3.706 ms 降到 0.034 ms，約 **109 倍**。（第一次執行分別是 3.981 ms 與 0.171 ms，差距方向一致。）

### 外鍵本身的寫入成本：很小，而且你換到了保護

| 測試 | 有外鍵 | 無外鍵 |
|---|---:|---:|
| 一次 `INSERT … SELECT` 1,000 列（第 2 輪，`EXPLAIN ANALYZE`） | **2.688 ms**（觸發器 1.113 ms／1,000 次，約每列 1 µs） | **1.495 ms** |
| 1,000 次單列 INSERT，pgbench 單連線，3 輪交替的平均延遲 | **0.349 / 0.359 / 0.331 ms** | **0.337 / 0.331 / 0.341 ms** |
| pgbench tps（3 輪） | 2,863 / 2,789 / 3,025 | 2,970 / 3,024 / 2,933 |

一次塞 1,000 列時，外鍵多花約 1.2 ms；一列一列寫、每次都是獨立交易時，這個差距被往返與提交成本淹沒，**兩組數字交錯重疊，看不出差別**。

換到的保護也用同一組資料驗證了：

- 刪除還有 11 筆訂單的客戶（`id = 42`）→ **ERROR 23503**，外鍵拒絕。
- 插入不存在的客戶（`customer_id = 123456`）→ **ERROR 23503**。
- 沒有外鍵的對照表同樣插入 `123456`：**成功**，之後查到 **1** 筆孤兒訂單。

## 3. 視覺化對照圖

![迷思七：子表外鍵欄位沒有索引才是 DELETE 變慢的主因](/images/posts/db-myths/myth-07-foreign-key-index.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **預設就建外鍵**。資料完整性交給資料庫，比每個服務、每支腳本各自檢查可靠得多。
2. **PostgreSQL 不會自動替子表的外鍵欄位建索引**（父表的主鍵有，子表那一側沒有）。建完外鍵，順手檢查子表欄位有沒有索引。
3. **這個索引通常不是白建的**：它同時服務「由父找子」的 JOIN／查詢，以及父表 `DELETE`／`UPDATE` 時的外鍵檢查。
4. **大量匯入才考慮暫時處理外鍵**（例如先載入再建立約束），並在流程結束前驗證沒有孤兒資料；平常的線上寫入不需要為了這點成本拿掉保護。
5. **要用 `ON DELETE CASCADE` 前先確認子表有索引**，否則一次刪父表會連帶觸發大範圍掃描。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

*資料來源：`查證資料/db-myths-06-10/results_rocky2_pg19.txt`（Exp #7，含 pgbench 3 輪交替）；重現腳本在 `查證資料/db-myths-06-10/scripts/`。Verified 2026-12-13。*
