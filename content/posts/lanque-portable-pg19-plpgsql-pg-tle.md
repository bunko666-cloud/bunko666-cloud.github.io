---
title: "台灣藍鵲可攜版 lanque_portable：RDS 上裝不了 Rust 擴充？用純 SQL / PL/pgSQL 把台灣營業日曆與 SLA 工時搬上託管服務"
date: 2026-12-18T13:10:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "lanque", "台灣藍鵲", "lanque_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "營業日曆", "SLA", "台灣原生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL 無法安裝自行編譯的 Rust 擴充，也沒有 PL/Python、PL/R。台灣藍鵲可攜版 lanque_portable 用純 SQL 與 PL/pgSQL 重寫 lanque 的 17 個公開函式，名稱與簽章完全相同，可用 psql 腳本、CREATE EXTENSION 或 pg_tle 安裝；在 PostgreSQL 19.0 上以 20,314 個案例對照 Python 與 Base R 參考實作。"
cover:
  image: "/images/posts/lanque-portable-pg19-plpgsql-pg-tle/lanque-portable-hero.png"
  alt: "台灣藍鵲可攜版 lanque_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

小林在一家客服系統公司，團隊的資料庫放在 Amazon RDS 上。客服單有「四個工作小時內回覆」的 SLA，但農曆年連假、補班的週六都不能算進去。他看到[台灣藍鵲（lanque）](/posts/lanque01-pg19-business-calendar-sla-overview/)的文章，裡面的 `lanque_sla_add_minutes`、`lanque_add_business_days` 正好會處理台灣假日與午休，結果第一步就卡住：RDS 不允許安裝自己編譯的 Rust 擴充。他想改用 PL/Python 或 PL/R 重寫，一查文件，這兩個語言在 RDS 和 Cloud SQL 上也都沒有開放。

這篇文章要解決的就是這個問題：**如果使用者碰不到伺服器的檔案系統，藍鵲的台灣營業日曆與 SLA 函式還能不能用？** 答案是台灣藍鵲可攜版 `lanque_portable`：只用 PostgreSQL 內建的 SQL 與 PL/pgSQL，把藍鵲的 17 個函式一個一個重寫，名稱、參數、預設值、回傳型別全部維持不變。

## 白話版：同一套函式，換一種做法

可以把藍鵲想成一道菜的「招牌做法」：用 Rust 寫成擴充，要先編譯，再放進伺服器的擴充目錄。託管服務不讓你放自己的檔案，所以招牌做法上不了桌。

可攜版是「同一道菜的家常做法」：只用資料庫本來就會的 SQL 和 PL/pgSQL 寫出來。菜名一樣、盤子一樣，點餐的方式（函式名稱與參數）也一樣。原本照藍鵲寫好的查詢，只要加上 schema 前綴，或把 `search_path` 設好，就能照原樣執行。

三種安裝方式，依環境挑一種：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務，包括沒有 pg_tle 的 GCP Cloud SQL |
| 檔案系統 `CREATE EXTENSION` | 能把檔案放進伺服器的 extension 目錄 | 自行管理的 PostgreSQL |
| `pg_tle` | `pgtle_admin` 角色，且已載入 pg_tle | 提供 pg_tle 的服務，例如 Amazon RDS |

> **先講清楚範圍**：這次只做功能驗證，確認可攜版算出來的結果和 Rust 版、Python 與 R 參考實作一致。沒有做任何效能測試，本文也不做速度比較。

## 先看一眼：農曆年前的 SLA

用純 SQL 腳本安裝後，函式都在 `lanque_portable` schema 裡。2026 年農曆年假是 2 月 16 日到 2 月 20 日，前後接兩個週末。先看看 2 月 13 日（週五）到 2 月 23 日（週一）之間哪些天是營業日：

```sql
SELECT d::date AS day, to_char(d, 'Dy') AS dow,
       lanque_portable.lanque_is_business_day(d::date, lanque_portable.lanque_tw_holidays(2026)) AS business_day
FROM generate_series(DATE '2026-02-13', DATE '2026-02-23', interval '1 day') d;
```

```text
    day     | dow | business_day 
------------+-----+--------------
 2026-02-13 | Fri | t
 2026-02-14 | Sat | f
 2026-02-15 | Sun | f
 2026-02-16 | Mon | f
 2026-02-17 | Tue | f
 2026-02-18 | Wed | f
 2026-02-19 | Thu | f
 2026-02-20 | Fri | f
 2026-02-21 | Sat | f
 2026-02-22 | Sun | f
 2026-02-23 | Mon | t
```

2 月 13 日（週五）之後，要到 2 月 23 日（週一）才是下一個營業日。如果 2 月 13 日要「三個營業日後」到期：

```sql
SELECT lanque_portable.lanque_add_business_days(DATE '2026-02-13', 3,
         lanque_portable.lanque_tw_holidays(2026),
         lanque_portable.lanque_tw_makeup_days(2026)) AS due_date;
```

```text
  due_date  
------------
 2026-02-25
```

回到小林的 SLA：2 月 13 日 16:00 開的單，要在四個工作小時內回覆。

```sql
SELECT lanque_portable.lanque_sla_add_minutes(TIMESTAMPTZ '2026-02-13 16:00+08', 240,
         holidays => lanque_portable.lanque_tw_holidays(2026)) AS sla_due;
```

```text
        sla_due         
------------------------
 2026-02-23 11:00:00+08
```

16:00 到 18:00 只有兩個工作小時，剩下兩個小時從 2 月 23 日 09:00 開始算，所以期限是 2 月 23 日 11:00。反過來算兩個時刻之間實際用掉的工作分鐘數：

```sql
SELECT lanque_portable.lanque_sla_minutes(TIMESTAMPTZ '2026-02-13 16:00+08', TIMESTAMPTZ '2026-02-23 10:00+08',
         holidays => lanque_portable.lanque_tw_holidays(2026)) AS sla_minutes;
```

```text
 sla_minutes 
-------------
         180
```

`tstzrange[]` 的區間合併也在：

```sql
SELECT lanque_portable.lanque_range_merge(ARRAY['[2026-01-05 09:00+08,2026-01-05 12:00+08)'::tstzrange,
                                               '[2026-01-05 11:00+08,2026-01-05 14:00+08)'::tstzrange,
                                               '[2026-01-05 16:00+08,2026-01-05 17:00+08)'::tstzrange]) AS merged;
```

```text
                                                        merged                                                         
-----------------------------------------------------------------------------------------------------------------------
 {"[\"2026-01-05 09:00:00+08\",\"2026-01-05 14:00:00+08\")","[\"2026-01-05 16:00:00+08\",\"2026-01-05 17:00:00+08\")"}
```

---

## 硬核驗證：安裝、簽章與對照測試

以下驗證環境為 **Debian GNU/Linux 13 (trixie)、x86_64、PostgreSQL 19.0**，對照的 Rust 版藍鵲為 commit `0ac7873`。原始碼與安裝檔在 [github.com/bunko666-cloud/lanque_portable](https://github.com/bunko666-cloud/lanque_portable)。

### 1. 三種安裝方式

**純 SQL 腳本**（建立 schema `lanque_portable`，不註冊成 extension）：

```bash
psql -X -d DB -f install_plain.sql
# 解除安裝
psql -X -d DB -f uninstall_plain.sql
```

**檔案系統 `CREATE EXTENSION`**：把 `lanque_portable.control` 與 `lanque_portable--0.1.0.sql` 放到 `pg_config --sharedir` 下的 `extension/`，然後：

```sql
CREATE SCHEMA lp;
CREATE EXTENSION lanque_portable SCHEMA lp;
```

**pg_tle**：

```bash
psql -X -d DB -f pgtle_install_lanque_portable.sql
```

```sql
CREATE EXTENSION lanque_portable;
```

建議 psql 一律加 `-X`，避免 `~/.psqlrc` 的設定影響安裝。

### 2. 為什麼 control 檔寫 `relocatable = false`

擴充腳本用 `@extschema@.` 限定內部輔助函式與時區對照表。PostgreSQL 只在**非 relocatable** 的擴充裡把 `@extschema@` 換成目標 schema，relocatable 擴充不會替換。所以檔案系統安裝必須 `relocatable = false`，安裝時用 `SCHEMA` 指定 schema。pg_tle 一律把擴充寫成 `relocatable = false`，因此 pg_tle 這條路也會正確替換。

另外有兩點要注意：

- Rust 版 `lanque` 和 `lanque_portable` 的公開函式同名，不能裝在同一個 schema。要並存對照時，把可攜版裝到另一個 schema，例如上面的 `lp`。
- pg_tle 註冊的擴充名稱不能和 extension 目錄裡已有的 `.control` 同名，所以同一台伺服器不能同時安裝檔案系統版和 pg_tle 版的 `lanque_portable`。

### 3. pg_tle 支援到哪個版本

pg_tle 1.5.3 的 release notes 與 CI 測試矩陣涵蓋 PostgreSQL 12 到 19。我們在 PostgreSQL 19.0 正式版上編譯 pg_tle 1.5.3，`CREATE EXTENSION pg_tle`、`pgtle.install_extension` 與 `CREATE EXTENSION lanque_portable` 都成功。

| PG 主版本 | 實測版本 | pg_tle | 編譯 | 安裝 | 經 pg_tle 安裝 lanque_portable | 對照測試 |
|---|---|---|---|---|---|---|
| 19 | 19.0 | 1.5.3 | 成功 | 成功 | 成功 | Python 參考 vs 可攜版 20314/20314 |

### 4. 函式清單：17 個公開函式逐一對齊

| 群組 | 函式 |
|---|---|
| 營業日曆 | `lanque_is_business_day`、`lanque_add_business_days`、`lanque_business_days_between`、`lanque_next_business_day`、`lanque_month_end_business_day`、`lanque_business_days_series` |
| 內建假日 | `lanque_tw_holidays`、`lanque_tw_makeup_days` |
| SLA 工時 | `lanque_sla_minutes`、`lanque_sla_add_minutes`、`lanque_is_working_time`、`lanque_sla_breach_minutes` |
| 區間集合 | `lanque_range_merge`、`lanque_range_subtract`、`lanque_range_gaps`、`lanque_range_total_seconds`、`lanque_range_overlap_seconds` |

| 項目 | 結果 |
|---|---|
| 公開函式 | 17 個，與 Rust 版一致 |
| 簽章、預設值、回傳型別 | 逐一比對一致 |
| 屬性 | 17 個皆 IMMUTABLE、PARALLEL SAFE；7 個 STRICT、10 個非 STRICT，與 Rust 版相同 |
| 實作語言 | 10 個 LANGUAGE sql、7 個 LANGUAGE plpgsql |
| 內部輔助函式 | 28 個，名稱以 `lanque_portable_` 開頭；另有時區對照表 `lanque_portable_tz` |
| 內建假日資料 | 逐年比對 -5000 到 5000 共 10001 個年份，假日與補班日全部相同 |

### 5. 對照測試：20,314 個案例

另外寫一套**純 Python 參考實作**和一套 **Base R 參考實作**，同一批案例分別丟給 Python、R、Rust 版與可攜版，再逐一比對。案例涵蓋週末、農曆年假與補班日、上下班時間外開始或結束、下班早於上班、同一時刻、NULL、NULL 陣列元素、空／重疊／相鄰區間、區間邊界開閉、無界區間、Asia/Taipei 與其他時區（含日光節約時間的空檔與重複時段、時區別名）、session TimeZone 切換、跨年、BC 與極端年份、負月份、NaN 與 ±Infinity 等。

三種安裝方式（純 SQL 腳本、pg_tle、檔案系統 `CREATE EXTENSION`）的逐函式比較表完全相同：

| 函式 | 案例 | Python vs Rust | Python vs portable | Rust vs portable | Base R vs portable |
|---|---|---|---|---|---|
| `lanque_is_business_day` | 606 | 606 | 606 | 606 | 606 |
| `lanque_add_business_days` | 3194 | 3194 | 3194 | 3194 | 3194 |
| `lanque_business_days_between` | 5446 | 5446 | 5446 | 5446 | 5446 |
| `lanque_next_business_day` | 551 | 551 | 551 | 551 | 551 |
| `lanque_month_end_business_day` | 233 | 233 | 233 | 233 | 233 |
| `lanque_business_days_series` | 71 | 71 | 71 | 71 | 71 |
| `lanque_tw_holidays` | 17 | 17 | 17 | 17 | 17 |
| `lanque_tw_makeup_days` | 17 | 17 | 17 | 17 | 17 |
| `lanque_sla_minutes` | 3279 | 3279 | 3279 | 3279 | 3279 |
| `lanque_sla_add_minutes` | 3851 | 3851 | 3851 | 3851 | 3851 |
| `lanque_is_working_time` | 1391 | 1391 | 1391 | 1391 | 1391 |
| `lanque_sla_breach_minutes` | 406 | 406 | 406 | 406 | 406 |
| `lanque_range_merge` | 58 | 58 | 58 | 58 | 58 |
| `lanque_range_subtract` | 160 | 160 | 160 | 160 | 160 |
| `lanque_range_gaps` | 159 | 159 | 159 | 159 | 159 |
| `lanque_range_total_seconds` | 58 | 58 | 58 | 58 | 58 |
| `lanque_range_overlap_seconds` | 817 | 817 | 817 | 817 | 817 |
| **合計** | **20314** | **20314** | **20314** | **20314** | **20314** |

所有比較的最大絕對誤差都是 0。

### 6. 時區與假日資料怎麼對齊

SLA 函式依 `tz_name` 參數計算，session 的 `TimeZone` 只影響顯示，這點與 Rust 版相同。

Rust 版內建 chrono-tz 0.10.4 的 597 個時區名稱。可攜版建立對照表 `lanque_portable_tz`，把每個 chrono-tz 名稱對應到 PostgreSQL 認得、而且規則相同的時區名稱，所以 `Asia/Calcutta`、`US/Eastern`、`Japan`、`Singapore` 這類別名也和 Rust 版一致。日光節約時間的重複時段取較早的時刻、不存在的時段以 UTC 解讀，都比照 Rust 版使用的 chrono 規則，而不是 PostgreSQL `AT TIME ZONE` 的規則。不認得的名稱回報 `lanque: unknown timezone '<name>'`。

內建假日與 Rust 版相同：2024 年 14 天（補班 2024-02-17）、2025 年 17 天（補班 2025-02-08）、2026 年 20 天、2027 年 18 天；其他年份 `lanque_tw_holidays` 回傳空陣列。其他年份或自訂假日，請自行傳入 `holidays` 與 `makeup_days`。

### 7. 已知差異

差異只出現在 `infinity` / `-infinity` 這類極端輸入，20,314 個對照案例不含這些輸入：

- **無限日期**：Rust 版把 `infinity` 當成一般整數處理，部分結果會溢位繞回；可攜版用 PostgreSQL 日期運算，超出範圍就報錯或得到不同結果。例如 `lanque_is_business_day('infinity')` 在 Rust 版是 `true`、可攜版是 `false`；`lanque_next_business_day('infinity')` 在 Rust 版是 `infinity`、可攜版是 `-infinity`；`lanque_add_business_days('infinity', -1)` 在 Rust 版回傳 `5881610-07-10`，可攜版回報 `date out of range`。
- **無限時間戳**：`lanque_sla_minutes('2026-01-05', 'infinity')` 在 Rust 版有回傳值，可攜版回報 `bigint out of range`。
- **無限區間的序列**：`lanque_business_days_series` 以 `infinity` 為上界時，測試中後端因記憶體耗盡被終止。請勿使用無限端點。
- **錯誤訊息多了 CONTEXT 行**：錯誤內容與 SQLSTATE 相同，只是 PL/pgSQL 會附上呼叫堆疊。

## 小結

- 託管服務裝不了 Rust 擴充，也不提供 PL/Python、PL/R，但可以用純 SQL 與 PL/pgSQL 提供同一套台灣營業日曆與 SLA 函式。
- `lanque_portable` 0.1.0 的 17 個公開函式與 Rust 版同名、同簽章、同預設值、同屬性，三種安裝方式都通過 20314/20314 的 Python、Rust 與 Base R 對照。
- 已知差異只在 `infinity` 這類極端輸入；一般的日期、時間戳與區間輸入結果一致。
- 本文沒有做效能測試；要在正式環境採用前，請自行評估可攜版在你的資料量下的表現。

原始碼：[lanque_portable](https://github.com/bunko666-cloud/lanque_portable) · Rust 版：[lanque](https://github.com/bunko666-cloud/lanque) · 延伸閱讀：[台灣藍鵲（lanque）× PG 19 實戰（一）](/posts/lanque01-pg19-business-calendar-sla-overview/)、[（三）SLA 工作分鐘數](/posts/lanque03-pg19-sla-working-minutes/)
