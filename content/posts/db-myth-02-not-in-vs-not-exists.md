---
title: "資料庫迷思破解 02｜NOT IN 和 NOT EXISTS 結果都一樣？一個 NULL 讓整批結果歸零"
date: 2026-12-13T17:22:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "NOT IN", "NOT EXISTS", "Anti Join", "NULL", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "黑名單 2 萬筆裡只混進 1 個 NULL，NOT IN 就安靜地回傳 0 筆，NOT EXISTS 正確回傳 180,001 筆；欄位可為 NULL 時，NOT IN 也無法改寫成 Anti Join，外層 2,000 列 × 子查詢 100 萬列要 49,949 ms，NOT EXISTS 只要 39.9 ms。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - **迷思二：NOT IN 和 NOT EXISTS 結果都一樣？**（本篇）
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

「排除黑名單」「找出沒下過單的會員」這類排除查詢，幾乎每個系統都有。很多人覺得 `NOT IN` 好讀又好寫，和 `NOT EXISTS` 只是風格差異。我們在 PostgreSQL 19.0 上實測後的結論很直接：**兩者不只是風格，NOT IN 有一個正確性陷阱，和一個效能斷崖。**

## 1. 迷思說法：為什麼大家覺得沒差

- 在資料乾淨、沒有 NULL 的測試庫裡，兩種寫法的結果真的一模一樣。
- `NOT IN (...)` 讀起來就像中文「不在名單裡」，新手最先學到。
- 很多文章說「現代最佳化器會自動改寫」，於是大家以為效能也一定一樣。

## 2. 實機實測：數字與執行計畫說話

### 正確性：一個 NULL，0 筆

> **環境說明**：`rocky2` 獨立 PostgreSQL 19.0，`customers` 20 萬列、`refund_blacklist` 2 萬列，其中**刻意放 1 個 NULL**。熱快取。

```sql
BEGIN;
-- 寫法 A：NOT IN
SELECT count(*) FROM customers
WHERE customer_id NOT IN (SELECT customer_id FROM refund_blacklist);

-- 寫法 B：NOT EXISTS
SELECT count(*) FROM customers c
WHERE NOT EXISTS (SELECT 1 FROM refund_blacklist r
                  WHERE r.customer_id = c.customer_id);
COMMIT;
```

| 寫法 | 執行計畫 | 結果 | Execution Time |
|---|---|---:|---:|
| `NOT IN` | Parallel Seq Scan + `Filter: (NOT (ANY (customer_id = (hashed SubPlan any_1).col1)))`，`Rows Removed by Filter: 100000`（每個 worker） | **0 筆** | 12.167 ms |
| `NOT EXISTS` | **Hash Anti Join**（Hash 只放進 19,999 列，NULL 自然不參與比對） | **180,001 筆** | 19.741 ms |

原因是 SQL 的三值邏輯：`x NOT IN (1, 2, NULL)` 等於 `x <> 1 AND x <> 2 AND x <> NULL`，最後一項永遠是 UNKNOWN，於是整個條件不可能為真。**沒有錯誤訊息、沒有警告，報表只是安靜地少了 18 萬筆。** 這裡 NOT IN 看起來還「比較快」，正好說明只看速度會被騙。

### 效能：可為 NULL 的 NOT IN 不會變成 Anti Join

> **環境說明**：Rocky VM 上的 PostgreSQL 19.0（`perf48`），外層 `orders` 100 萬列，筆電效能模式，熱快取，`EXPLAIN ANALYZE` 3 次取中位數。

PG 19 在**兩邊都宣告 `NOT NULL`** 時，會把 NOT IN 改寫成 Anti Join；但只要子查詢欄位**可能是 NULL**，計畫只剩兩種：hashed SubPlan，或記憶體不夠時的**非 hashed SubPlan（逐列重掃）**。為了量得到斷崖，把外層縮到 2,000 列、`work_mem=64kB`：

| 子查詢列數 | NOT IN（非 hashed SubPlan） | NOT EXISTS（Hash Right Anti Join） |
|---|---:|---:|
| 1 萬 | 647.3 ms | 0.8 ms |
| 10 萬 | 6,407 ms | 4.5 ms |
| 100 萬 | 49,949 ms（只跑 1 次） | 39.9 ms |

外層回到 100 萬列時，子查詢 10 萬列 @ `work_mem=1MB`、子查詢 100 萬列 @ 1MB／4MB／16MB 的 NOT IN **全部撞上 `statement_timeout = 120s`**。調大 `work_mem` 只是把斷崖往後推：子查詢 100 萬列時，要 `work_mem` 約 **29,860 kB**（`hash_mem_multiplier=2`）以上才會變回 hashed SubPlan。而子查詢內補上 `WHERE ... IS NOT NULL`、或改寫成 `NOT EXISTS`／`LEFT JOIN ... IS NULL`，在所有 `work_mem` 與大小下都是 Hash Anti Join。

## 3. 視覺化對照圖

![迷思二：NOT IN 的 NULL 陷阱與效能斷崖](/images/posts/db-myths/myth-02-not-in-null-trap.png)

## 4. 實務決策清單：什麼時候該怎麼選？

1. **排除查詢預設寫 `NOT EXISTS`**（或 `LEFT JOIN ... WHERE r.id IS NULL`），正確性與計畫都穩定。
2. **非用 `NOT IN` 不可時**：子查詢加上 `WHERE col IS NOT NULL`，或把兩邊欄位宣告為 `NOT NULL`。
3. **Code Review 時把 `NOT IN (SELECT ...)` 列為必查項**，特別是子查詢欄位來自外部匯入、可為 NULL 的表。
4. **看計畫找關鍵字**：出現 `SubPlan`（尤其不是 hashed）就要警覺；`Anti Join` 才是你要的形狀。
5. **資料驗收別只比筆數是否「合理」**：0 筆是最危險的結果，因為它看起來像「今天剛好沒有」。
6. 常數清單 `NOT IN (1, 2, 3)` 只要清單裡沒有 NULL 就沒問題；陷阱在**子查詢**。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思五：shared_buffers 調大就會飛？](/posts/db-myth-05-bigger-shared-buffers-faster/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

延伸深度文：[PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點](/posts/pg19-perf-tuning-lock-sql-lab/)。想從 `NULL` 與 `COALESCE` 基礎打底，可看免費課程 [《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)。

*資料來源：`課程/pg19-perf-tuning-lock-sql/verification/results/exp2_sql_index_showdowns.txt`（2B 段）；`查證資料/48-sqlperf-paging-notin/結果.md`（第 2 節）。Verified 2026-12-13。*
