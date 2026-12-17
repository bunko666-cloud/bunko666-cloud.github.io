---
title: "台灣藍鵲（lanque）× PG 19 實戰（五）：一行 i64::from(t) 快 10 倍，以及抓出基準測試裡的 Memoize 陷阱"
date: 2026-12-18T07:34:00+08:00
draft: false
tags: ["PostgreSQL 19", "lanque", "台灣藍鵲", "效能調校", "EXPLAIN ANALYZE", "pgrx"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/lanque-hero.png"
  alt: "台灣藍鵲 lanque 效能解剖與 Memoize 陷阱"
---

這篇記錄我們在開發 `lanque v0.1.0` 基準測試時，連續抓出的兩個極具代表性的 PostgreSQL 實戰教訓。如果你也在寫 `pgrx` 擴充或做資料庫基準測試，這兩個坑非常值得記下來。

## 坑一：`Time::to_hms_micro()` 讓 `O(1)` 函式慢了將近 10 倍

第一版 `lanque_sla_minutes` 寫完後，我們滿懷信心跑了 5 萬筆工單基準測試，結果竟跑出 **199.34 ms**——平均每呼叫一次要 4 微秒，比 `lanque_business_days_between`（0.2 微秒）慢了足足 20 倍！

排查兩個函式的差異，只多出四個 `pgrx::datum::Time` 參數（`work_start`, `work_end`, `lunch_start`, `lunch_end`）。原本的轉換寫法是：

```rust
// 慢：每列呼叫 4 次 to_hms_micro()，5 萬列共 20 萬次 FFI 轉換
pub fn pg_time_to_micros(t: pgrx::datum::Time) -> i64 {
    let (h, m, s, us) = t.to_hms_micro();
    ((h as i64) * 3600 + (m as i64) * 60 + (s as i64)) * 1_000_000 + (us as i64)
}
```

但 PostgreSQL 底層的 `TimeADT` 本身就是「自午夜起算的 `int64` 微秒數」！改成零複製的直接讀取後：

```rust
// 快：直接取出底層 TimeADT (i64 微秒)，零 FFI 開銷
#[inline]
pub fn pg_time_to_micros(t: pgrx::datum::Time) -> i64 {
    i64::from(t)
}
```

只改這一行，`lanque_sla_minutes` 在完全相同的 5 萬列資料上立刻從 **199.34 ms → 20.90 ms**，直接快了 **9.5×**！

## 坑二：基準測試資料沒用互質模數，PG `Memoize` 偷偷幫純 SQL 跳過了 86%–99% 的列

改完 `i64::from(t)` 後，我們看到一個更诡異的現象：Q1 純 SQL `generate_series` 居然只花了 14 ms？立刻對純 SQL 跑 `EXPLAIN (ANALYZE, BUFFERS)`，真相大白：

```text
-> Memoize (actual time=0.001..0.001 rows=1.00 loops=50000)
     Cache Key: t.end_ts, t.start_ts
     Hits: 42800  Misses: 7200  Memory Usage: 821kB
```

原來第一版測試資料用 `((g * 17) % 300)` 與 `((g * 7) % 60)` 產生起訖日，因為 `gcd(300, 60) = 60`，整張 5 萬列的資料表裡竟然只有 **300 組**不重複的 `(d1, d2)`！PostgreSQL 19 聰明的 `Memoize` 節點直接快取結果，讓 `generate_series` 實際上只算了 300 次而不是 50,000 次。

把日期與時間戳生成器改成互質模數（`% 730` 與 `% 127`，以及每秒遞增的 5 萬筆獨立工單）後，我們才看到真實世界裡「每筆訂單／工單時間皆獨立」的誠實數據：

| 測試項目 | `lanque` (ms) | Pure SQL (ms) | 加速倍數 | Checksum |
|---|---:|---:|---:|:---:|
| Q1 兩日之間營業日數（5 萬組不重複日期） | **18.90** | 873.32 | **46.22×** | EXACT |
| Q2 SLA 工作分鐘數（5 萬筆獨立工單） | **21.58** | 211.24 | **9.79×** | EXACT |
| Q3 區間合併與總秒數（2 萬列 × 12 區間） | **22.20** | 22.90 | **1.03×** | EXACT |
| Q4 兩組區間重疊總秒數（2 萬列 × 12×12 區間） | **39.45** | 57.89 | **1.47×** | EXACT |

## 結語

「永遠看 `EXPLAIN (ANALYZE, BUFFERS)`，永遠別相信沒驗過執行計畫的基準數字。」這不只是我們測試 `lanque` 時的心得，也是整個台灣野生動物 PostgreSQL 19 擴充系列一貫的工程紀律。歡迎到 [GitHub bunko666-cloud/lanque](https://github.com/bunko666-cloud/lanque) 下載試用 `v0.1.0`，或回到 [開源專案總覽](/projects/) 看看其他已經上線的台灣動物擴充！
