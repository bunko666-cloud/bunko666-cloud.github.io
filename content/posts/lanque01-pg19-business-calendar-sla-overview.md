---
title: "台灣藍鵲（lanque）× PG 19 實戰（一）：為什麼 SQL 寫營業日與 SLA 工時總是又慢又錯？"
date: 2026-12-18T07:30:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "lanque", "台灣藍鵲", "SLA", "營業日曆"]
categories: ["PostgreSQL 擴充實戰"]
cover:
  image: "/images/lanque-hero.png"
  alt: "台灣藍鵲 lanque — PostgreSQL 營業日曆、SLA 工時與時間區間擴充"
---

星期五下午四點半，客服主管走過來問：「這批跨農曆年與 2 月 8 日週六補班日的 5 萬張工單，到底哪幾張超過 8 小時工作時間 SLA？」如果你手邊只有純 SQL，大概會寫出一段 `CROSS JOIN LATERAL generate_series(...)` 加 `EXTRACT(ISODOW ...)` 再對照一張假日表——查詢跑了將近一秒不說，只要遇上週六補班日或跨午休 12:00–13:00，寫法立刻膨脹成幾十行嵌套子查詢，稍微漏掉一個邊界條件就多算或少算一天。

**[台灣藍鵲（lanque）](https://github.com/bunko666-cloud/lanque)** 是我們為 PostgreSQL 19 打造的開源 Rust（`pgrx 0.19.5`）擴充，把企業系統裡最常寫錯、也最難重用的三大時間引擎，收斂成 **17 個零 SPI、`IMMUTABLE PARALLEL SAFE` 函式**：

1. **營業日曆（8 個函式）**：內建 2024–2027 台灣國定假日與週六補班日，支援營業日判斷、加減營業日、區間營業日數、下個營業日、月底營業日與營業日序列。
2. **SLA 工時引擎（4 個函式）**：直接支援上下班時段、可選午休扣除、自訂假日與補班日，以及任意 IANA 時區（對 `Asia/Taipei`、`UTC`、`Asia/Tokyo` 等固定偏移時區走 `O(1)` 整數快路徑）。
3. **`tstzrange[]` 集合代數（5 個函式）**：用掃描線（sweep-line）實作區間合併、差集、空窗偵測、聯集總秒數與兩組區間重疊總秒數。

## 五分鐘上手

```sql
CREATE EXTENSION lanque;

-- 確認 2025 春節初一與 2/8 週六補班日
SELECT lanque_is_business_day('2025-01-29', lanque_tw_holidays(2025), lanque_tw_makeup_days(2025)); -- false
SELECT lanque_is_business_day('2025-02-08', lanque_tw_holidays(2025), lanque_tw_makeup_days(2025)); -- true

-- 計算跨午休與週末的精確工作分鐘數
SELECT lanque_sla_minutes(
    '2025-03-07 11:30:00+08',
    '2025-03-10 10:15:00+08',
    '09:00', '18:00', '12:00', '13:00',
    lanque_tw_holidays(2025), lanque_tw_makeup_days(2025),
    'Asia/Taipei'
); -- 405.0
```

## 驗證與單核實測總覽

在 Rocky Linux 10.3 (`x86_64`)、PostgreSQL 19.0、Rust `1.100.1`、`pgrx 0.19.5`、`max_parallel_workers_per_gather = 0` 下，獨立 Python `zoneinfo` Oracle **356 / 356 項全數通過**（`max_abs_err = 0.000e+00`），5 次中位數單核實測結果如下：

| 測試項目 | `lanque` (ms) | Pure SQL (ms) | 加速倍數 | Checksum |
|---|---:|---:|---:|:---:|
| Q1 兩日之間營業日數（5 萬組不重複日期） | **18.90** | 873.32 | **46.22×** | EXACT |
| Q2 SLA 工作分鐘數（5 萬筆獨立工單，含午休與連假） | **21.58** | 211.24 | **9.79×** | EXACT |
| Q3 區間合併與總秒數（2 萬列 × 12 區間） | **22.20** | 22.90 | **1.03×** | EXACT |
| Q4 兩組區間重疊總秒數（2 萬列 × 12×12 區間） | **39.45** | 57.89 | **1.47×** | EXACT |

接下來的四篇文章，我們會逐篇拆解台灣營業日曆、SLA 工時與午休／時區陷阱、`tstzrange[]` 掃描線集合代數，以及最後一篇的效能解剖——包含一行 `i64::from(t)` 讓 SLA 函式快了近 10 倍，以及我們怎麼抓出基準測試裡 PG `Memoize` 吃掉 86% 列數的陷阱。
