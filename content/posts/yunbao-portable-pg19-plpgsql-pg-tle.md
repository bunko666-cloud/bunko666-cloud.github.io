---
title: "雲豹可攜版 yunbao_portable：在 Amazon RDS 與 Cloud SQL 上用純 SQL / PL/pgSQL 跑齊時序聚合、狀態計時與 64-bit 計數器"
date: 2026-12-18T15:52:16+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "yunbao_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "時間序列", "時序分析", "台灣原生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL 無法安裝自行編譯的 Rust 擴充，也沒有 PL/Python、PL/R。雲豹可攜版 yunbao_portable 用純 SQL 與 PL/pgSQL 重寫雲豹 v0.4.0 的全部 5 個狀態型別、29 個聚合與 63 個公開函式，並與 Rust 版達到雙向 JSON wire-compatible；在 PostgreSQL 14–19 三種安裝模式（18 組）通過 Python/NumPy 差分對照與全部 21 個實戰情境。"
cover:
  image: "/images/posts/yunbao-portable-pg19-plpgsql-pg-tle/yunbao-portable-hero.jpg"
  alt: "雲豹可攜版 yunbao_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

阿明在一家能源管理公司負責智慧電錶與冷鏈監控平台，整套資料庫都跑在 Amazon RDS 上。他看了[雲豹（yunbao）](/posts/yunbao01-pg19-smart-meter-tou/)的系列文章，覺得裡面的時間電價切桶（`bucket_usage_ranges`）、64-bit 網卡計數器精確累加（`counter_agg`）、冷鏈溫度區間計時（`time_in_range`）和主機狀態區段（`state_episodes`）正好命中痛點。結果一查就碰壁：RDS 不讓上傳自己編譯的 Rust `.so` 擴充，也沒有開放 PL/Python 或 PL/R。

這篇文章要回答的就是：**如果團隊碰不到伺服器的檔案系統，只能用託管 PostgreSQL，雲豹這整套時序分析工具還能不能用？**

答案是雲豹可攜版 `yunbao_portable` 0.1.0：完全只用 PostgreSQL 內建的 SQL 與 PL/pgSQL，把 Rust 版雲豹 `v0.4.0` 的 **5 個自訂狀態型別、29 個聚合函式、63 個公開函式（51 個不重複公開名稱、92 個多載）** 全部搬上來，名稱、簽章與語意維持一致，而且**狀態格式與 Rust 版雙向 JSON 相容**。

## 白話版：同一套時序工具，換成資料庫原生語言寫

如果把 Rust 版的雲豹想像成「工廠預製的專用零件」，效能好，但必須擁有伺服器的管理權才能裝進伺服器的擴充目錄。託管服務為了安全，把這道門鎖起來了。

可攜版則是「用標準積木現場拼出同一套工具」：只用每一台 PostgreSQL 14–19 都內建的 SQL 和 PL/pgSQL。對寫查詢的工程師來說，函式名稱、參數順序、輸出欄位一模一樣；原本為雲豹寫好的 21 個實戰情境腳本（S01–S21），**一行都不用改**就能直接跑過。

三種安裝方式，依環境挑一種：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務（含沒有 pg_tle 的 GCP Cloud SQL、Supabase、Neon） |
| `pg_tle` | `pgtle_admin` 角色，且已載入 pg_tle | 支援 Trusted Language Extensions 的服務（例如 Amazon RDS / Aurora） |
| 檔案系統 `CREATE EXTENSION` | 能把 `.control` 與 `.sql` 放進伺服器的 extension 目錄 | 自建 PostgreSQL |

> **先講清楚範圍**：本次驗證只做功能正確性與跨版本相容性（PostgreSQL 14–19），確認可攜版與 Python/NumPy 參考實作、Rust 雲豹 0.4.0 結果一致。沒有做任何效能基準測試，本文也不比較速度。

## 先看一眼：時間電價、64-bit 計數器與冷鏈越界

### 1. 智慧電錶時間電價（TOU）

把一整天的電錶讀數收進 `counter_series_agg`，再用 `bucket_usage_ranges` 按離峰／尖峰時段切桶，系統會自動在邊界線性內插，不漏算也不重複算：

```sql
WITH meter_kwh(ts, kwh) AS (
  VALUES
    ('2026-12-01 00:00+08'::timestamptz, 100.0::float8),
    ('2026-12-01 07:30+08', 115.0),
    ('2026-12-01 22:30+08', 175.0),
    ('2026-12-02 00:00+08', 180.0)
),
s AS (SELECT yunbao_portable.counter_series_agg(ts, kwh) AS st FROM meter_kwh)
SELECT idx, bucket_start AT TIME ZONE 'Asia/Taipei' AS local_start,
       usage, status
FROM s, yunbao_portable.bucket_usage_ranges(
  s.st,
  ARRAY[
    tstzrange('2026-12-01 00:00+08', '2026-12-01 07:30+08', '[)'),
    tstzrange('2026-12-01 07:30+08', '2026-12-01 22:30+08', '[)'),
    tstzrange('2026-12-01 22:30+08', '2026-12-02 00:00+08', '[)')
  ]
);
```

三段加總剛好等於 `80 kWh`，與 `delta(counter_agg(ts, kwh))` 完全守恆。

### 2. 大於 2⁵³ 的 64-bit 網卡計數器（零浮點誤差）

高流量網卡的累積位元組數超過 2⁵³（9,007,199,254,740,992）之後，如果轉成 `double precision` 再相減，個位數會被捨入掉。可攜版的 `bigint` 多載在內部改用 PostgreSQL 精確 `numeric` 累加，和 Rust 版的 `i128` 一樣分毫不差：

```sql
SELECT yunbao_portable.delta(yunbao_portable.counter_agg(ts, rx_bytes)) AS exact_bytes
FROM (VALUES
  ('2026-12-01 00:00+00'::timestamptz, 9007199254740993::bigint),
  ('2026-12-01 00:01+00', 9007199254740996::bigint)
) t(ts, rx_bytes);
-- exact_bytes = 3（若用 float8 會被捨入成 4）
```

### 3. 一鍵檢視狀態（固定輸出 UTC）

任何一個聚合狀態都可以交給 `explain()` 轉成易讀的 UTC `jsonb`，不受連線時區影響：

```sql
SELECT yunbao_portable.explain(yunbao_portable.counter_agg(ts, kwh))
FROM (VALUES
  ('2026-12-01 00:00+08'::timestamptz, 100.0::float8),
  ('2026-12-01 01:00+08', 105.0)
) v(ts, kwh);
```

---

## 硬核篇：如何在 pg_tle 限制下重現 5 個自訂型別與 29 個聚合

前面幾套可攜版都是純無狀態的標量／陣列函式；雲豹則是我們第一套包含**自訂狀態型別、多載聚合函式、與 `anyelement / anycompatible` 多型聚合**的可攜版。在純 SQL / PL/pgSQL（且必須通過 `pg_tle` 審查）的限制下，有三個關鍵設計決定了它能不能真正「無痛替換」Rust 版：

### 1. 為什麼用 `DOMAIN AS jsonb` / `DOMAIN AS json`，而不是直接用 Composite Type？

`pg_tle` 禁止建立 C 語言的 base type（因為需要 C 語言的 I/O 函式），也禁止聚合使用 `STYPE = internal`。一開始我們曾嘗試把五個狀態型別做成複合型別（composite type），結果跑雲豹原本的 21 個情境腳本時立刻撞到兩個實務問題：

1. 在 PL/pgSQL 寫 `SELECT yunbao.series_agg(ts, v) INTO s` 時，PostgreSQL 遇到複合型別變數會試圖把查詢欄位「拆開」塞進複合型別的各個屬性，導致 8 個情境腳本報錯。
2. 情境 S09 直接把舊版 v1 JSON 字串轉型成 `'{"v":1,...}'::counter_state`，複合型別無法吃 JSON 文字。

改成 `CREATE DOMAIN` 之後，這兩個問題一次解決——而且我們還刻意做了一個小分流：

- `counter_state`、`series_state`、`state_state`、`counter_series_state` 定義為 `DOMAIN AS jsonb`
- `icounter_state` 定義為 `DOMAIN AS json`

為什麼 `icounter_state` 要用 `json` 而不是 `jsonb`？因為在 PostgreSQL 的多載解析規則裡，兩個建立在同一個基底型別（`jsonb`）上的 DOMAIN，遇到未標註型別的字面常數（例如 `rollup(cs, 'skip_identical', NULL)` 中的 `unknown`）時會被視為潛在可互轉，造成「function rollup is not unique」的歧義。把 `icounter_state` 放在 `json` 上（PostgreSQL 沒有 `json` ↔ `jsonb` 的隱式轉型），所有多載立刻零歧義解析。

聚合過程中，內部的過渡狀態（`yb_points_acc`、`yb_ipoints_acc`、`yb_state_acc`、`yb_rollup_acc`）仍然使用原生複合型別，並實作 `COMBINEFUNC` 支援 `PARALLEL = SAFE`，只在 `FINALFUNC` 打包成 JSONB/JSON 一次，兼顧結構清晰與雙向相容。實測證明：**Rust 雲豹 0.4.0 產出的狀態轉成 `text` 後可直接轉型給 `yunbao_portable` 讀取，反之亦然，且兩者的 `explain()` 輸出完全相等。**

### 2. `arg_max(anyelement, anycompatible)` 與 `arg_min` 的純 PL/pgSQL 多型實作

Rust 版是用 C V1 函式直接查 `lookup_type_cache` 取得 btree 比較器。在可攜版裡，我們用複合過渡狀態 `yb_arg_acc(arg_text, val_text, arg_type, val_type)` 搭配 `FINALFUNC_EXTRA`，在 `SFUNC` 與 `COMBINEFUNC` 透過 `EXECUTE format(...)` 執行型別安全的比較，保留與 Rust 版完全相同的規則（忽略 NULL、同值時取較小的 `arg` 以確保與輸入順序無關），同時維持 `PARALLEL = SAFE`。

### 3. 與 Rust 雲豹 0.4.0 的已知差異（誠實紀錄）

| 項目 | Rust 雲豹 0.4.0 | 雲豹可攜版 0.1.0 |
|---|---|---|
| 狀態型別實作 | C base type（JSON 文字 I/O） | `DOMAIN AS jsonb`（`icounter_state` 為 `DOMAIN AS json`），與 Rust 版雙向 JSON 相容 |
| 整數計數器 `delta` 內部型別 | Rust `i128`（回傳 `numeric`） | PostgreSQL `numeric`（回傳 `numeric`，涵蓋並超過 `i128` 精確範圍） |
| `time_bucket_rs` / `time_bucket_range_rs` | Rust 時區轉換快取 | 轉呼叫純 PL/pgSQL `time_bucket` / `time_bucket_range`（原本即為雲豹主實作） |
| `arg_max` / `arg_min` | C V1 `STYPE = internal` | PL/pgSQL `FINALFUNC_EXTRA` + 動態型別比較 |
| 版本與錯誤碼 | `yunbao_version() = '0.4.0'`，錯誤碼 `XX000` | `yunbao_version() = '0.1.0'`，錯誤碼 `P0001` |

---

## 驗證結果：三方差分對照與 PG 14–19 全矩陣

### 驗證環境

- 本機驗證環境：Debian GNU/Linux 13 (trixie)，`x86_64`，PostgreSQL 14.25 / 15.20 / 16.16 / 17.12 / 18.7 / 19.0（PGDG），`pg_tle` 1.5.3，Python 3.13.5 + NumPy 2.5.5。
- GitHub Actions CI 環境：Ubuntu 24.04，`x86_64`，PostgreSQL 14–19 + `pg_tle` 1.5.3。

### 1. 三方差分對照（PostgreSQL 19.0：Python/NumPy vs Rust 0.4.0 vs 可攜版 0.1.0）

以獨立 Python/NumPy 參考實作，涵蓋全部 51 個不重複公開函式名稱（92 個多載），加上 NULL、間斷缺口（`max_gap` / `on_gap`）、亂序與重複時間戳、歐美日台 DST 切換、計數器歸零與 32/64-bit 溢位、`epoch_change`、`±infinity` 與 `NaN` 拒絕、平行聚合（`COMBINEFUNC`）以及雙向 JSON wire-compatibility 測試：

| 測試類別 | 案例數 | Python vs Rust | Python vs 可攜版 | Rust vs 可攜版 |
|---|---:|---:|---:|---:|
| `series_integral_range`（積分、TWA、區間計時、分桶） | 10 | 10/10 | 10/10 | 10/10 |
| `series_resample_asof`（重採樣、`value_at` / `values_at`） | 8 | 8/8 | 8/8 | 8/8 |
| `series_trend_lttb_ohlc`（OLS 趨勢、預測、LTTB、OHLC、TWA 標準差） | 8 | 8/8 | 8/8 | 8/8 |
| `counter_float8`（float8 計數器、policy、epoch、rollup） | 10 | 10/10 | 10/10 | 10/10 |
| `icounter_exact`（大於 2⁵³ 64-bit / 32-bit 整數計數器與 wrap） | 6 | 6/6 | 6/6 | 6/6 |
| `counter_series_usage`（snap、`bucket_usage` / `ranges` / `demand`） | 1 | 1/1 | 1/1 | 1/1 |
| `state_analytics`（狀態持續時間、分桶、`state_at`、`state_episodes`） | 6 | 6/6 | 6/6 | 6/6 |
| `quality_arg_explain`（`quality_agg`、`arg_max`/`arg_min`、`explain`） | 1 | 1/1 | 1/1 | 1/1 |
| `time_bucket_dst`（柏林／紐約／臺北／UTC DST 與月份切桶） | 6 | 6/6 | 6/6 | 6/6 |
| `edge_nulls` / `edge_errors`（全 NULL、±infinity、NaN、衝突重複、負值） | 11 | 11/11 | 11/11 | 11/11 |
| `parallel_combine` / `catalog_audit` / `wire_compat_json` | 3 | 3/3 | 3/3 | 3/3 |
| **總計** | **70** | **70/70** | **70/70** | **70/70** |

本次三方對照未發現 Rust 版雲豹 `v0.4.0` 的新 bug。

### 2. PostgreSQL 14–19 × 三種安裝模式（18 組合全數通過）

| PG 版本 | `install_plain.sql` | 檔案系統 `CREATE EXTENSION` | `pg_tle` 1.5.3 |
|---|---|---|---|
| PostgreSQL 14.25 | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS |
| PostgreSQL 15.20 | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS |
| PostgreSQL 16.16 | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS |
| PostgreSQL 17.12 | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS |
| PostgreSQL 18.7 | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS |
| PostgreSQL 19.0 | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS | 69/69 oracle + 21/21 情境 PASS |

## 取得與連結

- GitHub 原始碼與 CI：[github.com/bunko666-cloud/yunbao_portable](https://github.com/bunko666-cloud/yunbao_portable)
- 發行版下載（v0.1.0）：[github.com/bunko666-cloud/yunbao_portable/releases/tag/v0.1.0](https://github.com/bunko666-cloud/yunbao_portable/releases/tag/v0.1.0)
- GitHub Actions（PostgreSQL 14–19 矩陣）：[test.yml](https://github.com/bunko666-cloud/yunbao_portable/actions/workflows/test.yml)
- Rust 原版雲豹：[github.com/bunko666-cloud/yunbao](https://github.com/bunko666-cloud/yunbao)
