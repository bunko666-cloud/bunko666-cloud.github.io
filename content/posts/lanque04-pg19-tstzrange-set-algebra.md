---
title: "台灣藍鵲（lanque）× PG 19 實戰（四）：tstzrange[] 掃描線集合代數——合併、差集、空窗與重疊秒數"
date: 2026-12-18T07:33:00+08:00
draft: false
tags: ["PostgreSQL 19", "lanque", "台灣藍鵲", "tstzrange", "掃描線", "排班"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/lanque-hero.png"
  alt: "台灣藍鵲 lanque tstzrange[] 掃描線集合代數"
---

排班表、機台稼動率、雲端 SLA 可用率扣除計畫維護時段、以及會議室空檔搜尋，本質上都是同一套問題：**對一組或多組時間區間（`tstzrange[]`）做集合運算**。PostgreSQL 14+ 雖然導入了 `tstzmultirange`，但在每一列都存有 `tstzrange[]` 陣列時，若要寫「從排班區間扣掉維護區間、找出 24 小時內的空窗、再算兩組團隊的重疊總秒數」，往往得寫出三層 `unnest` → `range_agg` → `unnest` → `EXTRACT(EPOCH FROM upper(r) - lower(r))`。

`lanque` 提供 5 個直接吃 `tstzrange[]` 的純 Rust 掃描線函式，一行 SQL 就能表達完整意圖：

- `lanque_range_merge(ranges)`：把重疊或相鄰區間合併為排序且互斥的 `[lower, upper)` 陣列。
- `lanque_range_subtract(base, cuts)`：從一個 `tstzrange` 扣掉一組 `tstzrange[]`，得到差集 `base \ cuts`（例如「排班時間扣掉停機維護」）。
- `lanque_range_gaps(ranges, bounds)`：找出目標視窗 `bounds`（一個 `tstzrange`）內未被覆蓋的空窗。
- `lanque_range_total_seconds(ranges)`：計算聯集總秒數（自動去重，重疊區間不重複計費）。
- `lanque_range_overlap_seconds(a, b)`：以雙指標 `O(n + m)` 算出兩組時間區間的交集總秒數。

## 實戰範例：維護扣除與空窗偵測

```sql
WITH data AS (
    SELECT
        ARRAY[
            '[2025-03-01 08:00+08, 2025-03-01 12:00+08)'::tstzrange,
            '[2025-03-01 11:00+08, 2025-03-01 17:00+08)'::tstzrange
        ] AS shifts,
        ARRAY[
            '[2025-03-01 12:00+08, 2025-03-01 13:00+08)'::tstzrange,
            '[2025-03-01 15:30+08, 2025-03-01 16:00+08)'::tstzrange
        ] AS maint
)
SELECT
    -- 合併重疊排班 -> {[08:00, 17:00)}
    lanque_range_merge(shifts) AS merged_shifts,
    -- 扣掉維護時段 -> {[08:00, 12:00), [13:00, 15:30), [16:00, 17:00)}
    lanque_range_subtract((lanque_range_merge(shifts))[1], maint) AS net_shifts,
    -- 淨運作秒數 = 7.5 小時 = 27000 秒
    lanque_range_total_seconds(lanque_range_subtract((lanque_range_merge(shifts))[1], maint)) AS net_seconds,
    -- 在 06:00-20:00 視窗內哪些時段沒排班？
    lanque_range_gaps(shifts, tstzrange('2025-03-01 06:00+08', '2025-03-01 20:00+08')) AS uncovered_gaps,
    -- 排班與維護重疊幾秒？ = 5400 秒 (1.5 小時)
    lanque_range_overlap_seconds(shifts, maint) AS maint_impact_seconds
FROM data;
```

## 誠實的效能比較：何時跟原生 `multirange` 打平、何時勝出？

PostgreSQL 19 內建的 C 語言 `tstzmultirange`（`range_agg`）本身就是高效率的 C 實作。在 2 萬列 × 每列 12 個區間的單核實測中：

- **單組區間合併與總秒數（Q3）**：`lanque_range_total_seconds` 為 **22.20 ms**，純 SQL `range_agg` 為 **22.90 ms**（**1.03×**，幾乎打平，但 SQL 精簡許多）。
- **兩組區間重疊總秒數（Q4，2 萬列 × 12×12 區間）**：`lanque_range_overlap_seconds` 走排序＋雙指標掃描只需 **39.45 ms**，純 SQL 需要兩次 `range_agg` 加 `*` 交集再 `unnest`（**57.89 ms**），`lanque` 勝出 **1.47×**。

實務上，當區間直接以 `tstzrange[]` 存在資料列或 JSON/應用層傳入時，`lanque` 同時帶來更乾淨的 SQL 語義與更低的記憶體分配成本。
