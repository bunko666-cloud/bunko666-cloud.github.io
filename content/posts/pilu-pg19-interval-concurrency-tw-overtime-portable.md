---
title: "黑面琵鷺 pilu 與可攜版 pilu_portable 0.1.0：時間區間集合代數、掃描線併發峰值、跨日切分與台灣勞基法加班／輪班合規"
date: 2026-12-20T05:50:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "pilu", "黑面琵鷺", "pilu_portable", "tstzrange", "時間區間", "併發峰值", "掃描線", "勞基法", "加班費", "輪班間隔", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 11 號成員黑面琵鷺 pilu 0.1.0（Rust/pgrx 0.19.5）與純 SQL/PL/pgSQL 可攜版 pilu_portable 0.1.0 成對發布。全數 16 支 IMMUTABLE STRICT PARALLEL SAFE 純函式不依賴 session TimeZone，涵蓋 tstzrange 集合代數（合併、空檔、差集、交集、總秒數）、掃描線同時段併發峰值與時間軸、固定時區偏移跨日切分、夜間時段秒數、淨工時，以及台灣《勞動基準法》加班分段、法定分數（4/3、5/3、8/3）與業界小數（1.34、1.67、2.67）加班費試算與第 34 條 11 小時輪班間隔合規稽核；通過 PG 19.0 + pg_tle 1.5.3 真三路 Test Oracle 1,505 × 3 = 4,515 次 100% 位元一致驗證與 PG 14–19 全矩陣 18 種組合 CI 測試。"
cover:
  image: "/images/pilu-hero.png"
  alt: "黑面琵鷺 pilu 與可攜版 pilu_portable：PostgreSQL 時間區間集合代數、併發峰值與台灣勞基法加班輪班合規"
---

![黑面琵鷺 pilu Logo](/images/pilu-logo.png)

在台灣做人資考勤薪資、客服／醫療／餐飲輪班排班、機房維護視窗 SLA 統計，或會議室與設備預約系統時，資料庫裡最常出現一類看似簡單、實作起來卻處處是坑的時間區間運算：十筆交錯重疊的預約或打卡紀錄要合併算淨覆蓋秒數與空檔、某時段內最高同時在線人數（Peak Concurrency）究竟是幾人、跨午夜 22:00 到隔天 06:00 的大夜班如何按臺北時間 UTC+8 切出逐日工時與夜間時數，以及台灣《勞動基準法》平日／休息日／國定假日／例假日的加班分段、法定分數（`4/3`、`5/3`、`8/3`）對上業界小數（`1.34`、`1.67`、`2.67`）的尾差與第 34 條輪班間隔 11 小時合規檢查。

多數系統習慣把整張 `tstzrange` 班表或事件紀錄全數 `SELECT` 拉回應用層，在 Java、Go、Python 或 Node.js 裡跑排序掃描線與加班費計算，算完再寫回資料庫。一旦連線時區（`TimeZone`）設定漂移、浮點數處理 `4/3` 出現捨入誤差，或者報表排程與薪資系統各自維護一套邏輯，月底發薪與勞檢稽核就會對不起來。

台灣野生動物 PostgreSQL 擴充家族迎來第 11 號成員——以台南七股曾文溪口冬候鳥命名的**黑面琵鷺（`pilu`，*Platalea minor*）0.1.0**，延續成對發布標準，同步推出原生 Rust 版與純 SQL 可攜版：

- **原生 Rust 版 [bunko666-cloud/pilu](https://github.com/bunko666-cloud/pilu)（[`v0.1.0`](https://github.com/bunko666-cloud/pilu/releases/tag/v0.1.0)）**：以 Rust 與 `pgrx 0.19.5` 撰寫，內建零外部依賴十進位與分數核心，針對 PostgreSQL 19 自建主機提供原生掃描線與高精度運算效能。
- **純 SQL / PL/pgSQL 可攜版 [bunko666-cloud/pilu_portable](https://github.com/bunko666-cloud/pilu_portable)（[`v0.1.0`](https://github.com/bunko666-cloud/pilu_portable/releases/tag/v0.1.0)）**：免編譯、零外部擴充依賴、免 superuser（plain SQL / `pg_tle` 模式），支援 PostgreSQL 14–19 的 plain SQL、`CREATE EXTENSION` 與 `pg_tle` 三種安裝方式，可直接部署於 Amazon RDS、Aurora、Google Cloud SQL、AlloyDB、Azure Database for PostgreSQL、Supabase 與 Neon 等託管環境。

兩套實作共享 100% 相同的 16 支公開函式名稱、參數簽章、預設值、`IMMUTABLE STRICT PARALLEL SAFE` 屬性、JSONB 鍵名與 `SQLSTATE '22023'` 錯誤契約。

## 核心哲學：以純函式讓時間區間與班表合規在 PostgreSQL 記憶體內貼近資料執行

台灣野生動物 PostgreSQL 擴充系列從雲豹、石虎、台灣黑熊、台灣藍鵲、台灣梅花鹿、穿山甲、櫻花鉤吻鮭、白鼻心、台灣長鬃山羊、帝雉，一路推進到第 11 號黑面琵鷺，始終堅持同一個核心精神：**以函數式純函式觀念（`IMMUTABLE`、`PARALLEL SAFE`、`STRICT`），讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化傳出去給應用層算完再搬回來**。

把這套原則落實到時間區間與台灣勞基法運算，特別解決了三個長期痛點：

1. **徹底切斷 Session `TimeZone` 耦合**：PostgreSQL 內建許多時間轉換會受 session `TimeZone` 影響而無法宣告為 `IMMUTABLE`。黑面琵鷺所有跨日切分與夜間時段函式皆以顯式 `tz_offset_mins`（預設 `480`，即臺北 UTC+8）搭配 UTC 絕對微秒邊界運算，因此全數 16 支函式在 `pg_proc` 目錄下皆為 `provolatile = 'i'`（`IMMUTABLE`）、`proparallel = 's'`（`PARALLEL SAFE`）與 `proisstrict = true`（`STRICT`）。
2. **原生進入 Generated Column、Expression Index 與 Parallel Query**：淨工時分鐘數、夜間秒數可以直接宣告為 `GENERATED ALWAYS AS (...) STORED` 實體衍生欄位，加班費總額也能直接建立 Expression Index，讓月底結薪與勞檢異常查詢走索引掃描，不必每次全表重算。
3. **單一合規口徑**：考勤寫入、排班預檢、薪資結算與 BI 報表呼叫同一組 SQL 純函式，無論地端主庫跑 Rust `pilu`，或是雲端分析庫跑 `pilu_portable`，輸出結果逐字元一致。

## 16 支公開函式架構總覽

黑面琵鷺依業務情境分為四個模組，共 16 支純函式：

### A. 時間區間集合代數（5 支）

| 函式 | 回傳型別 | 用途說明 |
|---|---|---|
| `pilu_interval_merge(ranges tstzrange[])` | `tstzrange[]` | 合併重疊與相鄰區間、過濾空區間並依起點排序，統一規範為 `[lo, hi)` |
| `pilu_interval_gaps(ranges tstzrange[], window_range tstzrange)` | `tstzrange[]` | 計算指定視窗內未被覆蓋的所有空檔／缺口區間 |
| `pilu_interval_subtract(base_ranges tstzrange[], cut_ranges tstzrange[])` | `tstzrange[]` | 集合差集（從服務或班次區間扣除休息、請假或停機視窗） |
| `pilu_interval_intersect(ranges_a tstzrange[], ranges_b tstzrange[])` | `tstzrange[]` | 集合交集（兩組時間區間的共同重疊時段） |
| `pilu_interval_total_seconds(ranges tstzrange[])` | `numeric` | 先合併重疊再計算精確總覆蓋秒數，杜絕重複計時 |

### B. 同時段併發與覆蓋分析（4 支）

| 函式 | 回傳型別 | 用途說明 |
|---|---|---|
| `pilu_peak_concurrency(ranges tstzrange[])` | `jsonb` | 掃描線計算最大同時段併發數（`peak`）、尖峰區間陣列與尖峰總秒數 |
| `pilu_concurrency_timeline(ranges tstzrange[])` | `jsonb` | 輸出完整階梯狀併發時間軸陣列 |
| `pilu_overlap_seconds(range_a tstzrange, range_b tstzrange)` | `numeric` | 兩區間精確重疊秒數 |
| `pilu_coverage_ratio(ranges tstzrange[], window_range tstzrange)` | `numeric` | 區間集合於視窗內的覆蓋率（`0` 至 `1`，四捨五入至 6 位小數） |

### C. 跨日切分、夜間時段與淨工時（3 支）

| 函式 | 回傳型別 | 用途說明 |
|---|---|---|
| `pilu_split_by_day(shift tstzrange, tz_offset_mins integer DEFAULT 480)` | `jsonb` | 依固定時區偏移（預設 UTC+8）將跨午夜班次切為逐日區段與工時 |
| `pilu_night_seconds(shift tstzrange, night_start_hour integer DEFAULT 22, night_end_hour integer DEFAULT 6, tz_offset_mins integer DEFAULT 480)` | `numeric` | 計算班次落入夜間時段（預設 22:00–06:00）的總秒數 |
| `pilu_net_work_minutes(shift tstzrange, breaks tstzrange[])` | `numeric` | 扣除重疊休息區間後的實際淨工時（分鐘） |

### D. 台灣勞基法加班分段與輪班合規（4 支）

| 函式 | 回傳型別 | 用途說明 |
|---|---|---|
| `pilu_tw_overtime_split(work_hours numeric, day_type text)` | `jsonb` | 依台灣《勞基法》拆解 `weekday`、`rest_day`、`holiday`、`regular_off` 各倍率段工時 |
| `pilu_tw_overtime_pay(hourly_rate numeric, work_hours numeric, day_type text, rate_mode text DEFAULT 'exact_fraction', round_mode text DEFAULT 'ceil_twd')` | `jsonb` | 計算各倍率段與總加班費，支援 `exact_fraction`（`4/3`、`5/3`、`8/3`）與 `decimal_134`（`1.34`、`1.67`、`2.67`），以及 `ceil_twd`、`round_twd`、`exact_2` |
| `pilu_tw_shift_overtime(shift tstzrange, breaks tstzrange[], day_type text, hourly_rate numeric, rate_mode text DEFAULT 'exact_fraction', round_mode text DEFAULT 'ceil_twd')` | `jsonb` | 整合打卡區間、休息區間、日別與時薪，一次輸出淨工時、分段與加班費 |
| `pilu_tw_rest_compliance(shifts tstzrange[], min_rest_hours numeric DEFAULT 11)` | `jsonb` | 依《勞基法》第 34 條檢查輪班間隔（預設 11 小時，可改 8 小時），抓出間隔不足與班次重疊違規明細 |

## PostgreSQL 19.0 實戰查詢範例

以下查詢全數在本地 PostgreSQL 19.0 實例實測通過，並確認 Rust `pilu 0.1.0` 與 `pilu_portable 0.1.0` 輸出完全一致。

### 1. 空檔缺口與視窗覆蓋率

```sql
SELECT pilu_interval_gaps(
    ARRAY[
        '[2026-12-20 01:00:00Z, 2026-12-20 03:00:00Z)'::tstzrange,
        '[2026-12-20 02:30:00Z, 2026-12-20 04:00:00Z)'::tstzrange,
        '[2026-12-20 06:00:00Z, 2026-12-20 08:00:00Z)'::tstzrange
    ],
    '[2026-12-20 00:00:00Z, 2026-12-20 09:00:00Z)'::tstzrange
) AS gaps,
pilu_coverage_ratio(
    ARRAY[
        '[2026-12-20 01:00:00Z, 2026-12-20 03:00:00Z)'::tstzrange,
        '[2026-12-20 02:30:00Z, 2026-12-20 04:00:00Z)'::tstzrange,
        '[2026-12-20 06:00:00Z, 2026-12-20 08:00:00Z)'::tstzrange
    ],
    '[2026-12-20 00:00:00Z, 2026-12-20 09:00:00Z)'::tstzrange
) AS coverage_ratio;
```

實測結果（重疊的 01:00–03:00 與 02:30–04:00 先合併為 3 小時，加上 06:00–08:00 共 5 小時，於 9 小時視窗覆蓋率為 `5 ÷ 9 ≈ 0.555556`）：

```text
                                         gaps                                          | coverage_ratio
---------------------------------------------------------------------------------------+----------------
 {"["2026-12-20 00:00:00+00","2026-12-20 01:00:00+00")",
  "["2026-12-20 04:00:00+00","2026-12-20 06:00:00+00")",
  "["2026-12-20 08:00:00+00","2026-12-20 09:00:00+00")"}                           |       0.555556
```

### 2. 掃描線同時段併發峰值

```sql
SELECT pilu_peak_concurrency(ARRAY[
    '[2026-12-20 01:00:00Z, 2026-12-20 04:00:00Z)'::tstzrange,
    '[2026-12-20 02:00:00Z, 2026-12-20 06:00:00Z)'::tstzrange,
    '[2026-12-20 03:00:00Z, 2026-12-20 05:00:00Z)'::tstzrange
]);
```

實測輸出：

```json
{
  "peak": 3,
  "peak_ranges": [
    {"start": "2026-12-20T03:00:00Z", "end": "2026-12-20T04:00:00Z", "seconds": 3600}
  ],
  "peak_seconds": 3600,
  "total_intervals": 3
}
```

### 3. 跨午夜班次按 UTC+8 切分逐日工時

```sql
SELECT pilu_split_by_day('[2026-12-20 14:00:00Z, 2026-12-20 22:00:00Z)'::tstzrange);
```

臺北時間 2026-12-20 22:00 至 2026-12-21 06:00 自動沿 2026-12-20 16:00:00Z（臺北午夜 00:00）切為 2 小時與 6 小時兩段：

```json
[
  {"local_date": "2026-12-20", "start": "2026-12-20T14:00:00Z", "end": "2026-12-20T16:00:00Z", "seconds": 7200, "hours": 2},
  {"local_date": "2026-12-21", "start": "2026-12-20T16:00:00Z", "end": "2026-12-20T22:00:00Z", "seconds": 21600, "hours": 6}
]
```

### 4. 台灣勞基法加班費：法定分數 `exact_fraction` vs 業界小數 `decimal_134`

台灣人資實務最常遇到的口徑差異，是《勞基法》第 24 條明定的法定分數倍率（`4/3`、`5/3`、`8/3`）與部分薪資系統採用的業界簡化小數（`1.34`、`1.67`、`2.67`）。黑面琵鷺一次內建兩種模式，並支援 `ceil_twd`（無條件進位至元）、`round_twd` 與 `exact_2`：

```sql
-- 平日 11 小時（時薪 200 元）：法定分數 vs 業界小數
SELECT rate_mode,
       pilu_tw_overtime_pay(200, 11, 'weekday', rate_mode, 'ceil_twd')->>'raw_total_pay' AS raw_pay,
       pilu_tw_overtime_pay(200, 11, 'weekday', rate_mode, 'ceil_twd')->>'total_overtime_pay' AS ceil_twd
  FROM (VALUES ('exact_fraction'), ('decimal_134')) AS t(rate_mode);

-- 休息日 10 小時（時薪 200 元）：法定分數 vs 業界小數
SELECT rate_mode,
       pilu_tw_overtime_pay(200, 10, 'rest_day', rate_mode, 'ceil_twd')->>'raw_total_pay' AS raw_pay,
       pilu_tw_overtime_pay(200, 10, 'rest_day', rate_mode, 'ceil_twd')->>'total_overtime_pay' AS ceil_twd
  FROM (VALUES ('exact_fraction'), ('decimal_134')) AS t(rate_mode);
```

實測結果清楚呈現兩種口徑的差額（平日 11 小時相差 3 元，休息日 10 小時相差 8 元）：

```text
   rate_mode    | raw_pay  | ceil_twd
----------------+----------+----------
 exact_fraction | 866.6667 | 867
 decimal_134    | 870      | 870

   rate_mode    | raw_pay | ceil_twd
----------------+---------+----------
 exact_fraction | 3600    | 3600
 decimal_134    | 3608    | 3608
```

### 5. 《勞基法》第 34 條 11 小時輪班間隔合規檢查

```sql
SELECT pilu_tw_rest_compliance(ARRAY[
    '[2026-12-20 00:00:00Z, 2026-12-20 08:00:00Z)'::tstzrange,
    '[2026-12-20 18:00:00Z, 2026-12-21 02:00:00Z)'::tstzrange
], 11);
```

兩班間隔僅 10 小時，立刻標記 `compliant: false` 與違規索引明細：

```json
{
  "compliant": false,
  "shift_count": 2,
  "min_rest_hours": 11,
  "min_gap_hours": 10,
  "violation_count": 1,
  "violations": [
    {
      "type": "insufficient_rest",
      "index_prev": 0,
      "index_next": 1,
      "prev_end": "2026-12-20T08:00:00Z",
      "next_start": "2026-12-20T18:00:00Z",
      "gap_hours": 10
    }
  ]
}
```

### 6. Generated Column 與 Expression Index 實戰

```sql
CREATE TABLE pilu_shift_demo (
    id serial PRIMARY KEY,
    emp_name text NOT NULL,
    shift_span tstzrange NOT NULL,
    break_spans tstzrange[] NOT NULL,
    net_mins numeric GENERATED ALWAYS AS (pilu_net_work_minutes(shift_span, break_spans)) STORED,
    night_secs numeric GENERATED ALWAYS AS (pilu_night_seconds(shift_span, 22, 6, 480)) STORED
);

CREATE INDEX idx_pilu_shift_ot_pay
    ON pilu_shift_demo (((pilu_tw_shift_overtime(shift_span, break_spans, 'weekday', 250)->'pay'->>'total_overtime_pay')::numeric));

INSERT INTO pilu_shift_demo (emp_name, shift_span, break_spans) VALUES
    ('Alice', '[2026-12-20 01:00:00Z, 2026-12-20 12:00:00Z)', ARRAY['[2026-12-20 04:00:00Z, 2026-12-20 05:00:00Z)'::tstzrange]),
    ('Bob',   '[2026-12-20 14:00:00Z, 2026-12-20 22:00:00Z)', ARRAY['[2026-12-20 18:00:00Z, 2026-12-20 18:30:00Z)'::tstzrange]);

SELECT emp_name, net_mins, night_secs,
       (pilu_tw_shift_overtime(shift_span, break_spans, 'weekday', 250)->'pay'->>'total_overtime_pay')::numeric AS ot_pay
  FROM pilu_shift_demo
 ORDER BY id;
```

實測結果（Alice 淨工時 600 分鐘即 10 小時、平日加班費 667 元；Bob 跨午夜大夜班淨工時 450 分鐘、夜間時數 28,800 秒即 8 小時）：

```text
 emp_name | net_mins | night_secs | ot_pay
----------+----------+------------+--------
 Alice    |      600 |          0 |    667
 Bob      |      450 |      28800 |      0
```

## PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 驗證（1,505 × 3 = 4,515 次 0 誤差）

為了確保原生 Rust 擴充與純 SQL 可攜版在每一組時間區間、掃描線端點、跨午夜邊界與勞基法分數捨入上完全沒有行為分歧，我們在同一顆 PostgreSQL 19.0 實例（載入 `shared_preload_libraries = pg_tle`）上執行了真三路 Test Oracle 差異比對（Differential Testing）：

- **Way 1**：原生 Rust / `pgrx 0.19.5` 擴充（`pilu 0.1.0`）
- **Way 2**：純 PL/pgSQL standalone 安裝（`pilu_portable--0.1.0.sql`）
- **Way 3**：`pg_tle 1.5.3` 託管擴充安裝（`pilu_portable_pgtle.sql`）

| 類別 | 函式／檢核項目 | 測試向量數 | 三路一致數 | 差異數 |
|---|---|---:|---:|---:|
| `catalog` | `pg_proc` 屬性稽核（16/16 `IMMUTABLE` / `PARALLEL SAFE` / `STRICT`） | 3 | 3 | 0 |
| `error_parity` | `SQLSTATE '22023'` 錯誤碼一致性 | 54 | 54 | 0 |
| `strict_null` | 全數 16 支函式 `STRICT` NULL 傳播 | 16 | 16 | 0 |
| `pg_features` | `GENERATED STORED` 與 Expression Index | 4 | 4 | 0 |
| `oracle` | 模組 A–C 12 支區間／併發／跨日／夜間／淨工時函式（各 80 組） | 960 | 960 | 0 |
| `oracle` | `pilu_tw_overtime_split` | 100 | 100 | 0 |
| `oracle` | `pilu_tw_overtime_pay` | 144 | 144 | 0 |
| `oracle` | `pilu_tw_shift_overtime` | 144 | 144 | 0 |
| `oracle` | `pilu_tw_rest_compliance` | 80 | 80 | 0 |
| **合計** | **1,505 組測試向量 × 3 套實作 = 4,515 次求值** | **1,505** | **1,505** | **0** |

在 4,515 次三路求值中，所有正常輸出 `::text` 達到 **100% 位元一致（0 誤差）**，54 組非法參數全數精準回傳 `SQLSTATE '22023'`，16 支函式 `STRICT` NULL 行為完全對齊。此外，`pilu_portable` 亦通過 GitHub Actions **PostgreSQL 14–19 × 3 種安裝模式（plain SQL、filesystem `CREATE EXTENSION`、`pg_tle 1.5.3`）= 18 種組合**全矩陣 CI 驗證。

## 專案與發版連結

- **原生 Rust 版**：[bunko666-cloud/pilu](https://github.com/bunko666-cloud/pilu) · Release [`v0.1.0`](https://github.com/bunko666-cloud/pilu/releases/tag/v0.1.0)
- **純 SQL / `pg_tle` 可攜版**：[bunko666-cloud/pilu_portable](https://github.com/bunko666-cloud/pilu_portable) · Release [`v0.1.0`](https://github.com/bunko666-cloud/pilu_portable/releases/tag/v0.1.0)
- **全系列目錄**：[開源與作品（台灣野生動物 PostgreSQL 擴充家族 11 號全覽）](/projects/)
