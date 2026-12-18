---
title: "台灣梅花鹿可攜版 meihualu_portable：RDS 上也能做事件漏斗、Session 切分與路徑分析"
date: 2026-12-18T15:41:39+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "meihualu", "台灣梅花鹿", "meihualu_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "windowFunnel", "事件漏斗", "Session", "台灣原生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL 無法安裝自行編譯的 Rust 擴充，也沒有 PL/Python、PL/R。台灣梅花鹿可攜版 meihualu_portable 用純 SQL 與 PL/pgSQL 重寫 meihualu 的 14 個公開函式（windowFunnel 事件漏斗、留存、Session 切分、路徑轉換），名稱與簽章完全相同，可用 psql 腳本、CREATE EXTENSION 或 pg_tle 安裝；在 PostgreSQL 14–19 上以 3,203 個案例對照 Python 參考實作與 Rust 版。"
cover:
  image: "/images/posts/meihualu-portable-pg19-plpgsql-pg-tle/meihualu-portable-hero.png"
  alt: "台灣梅花鹿可攜版 meihualu_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

小美在一家電商公司負責產品分析，想知道使用者從「瀏覽商品」到「加入購物車」、「結帳」、「付款」各流失多少人。她看到[台灣梅花鹿（meihualu）](/posts/meihualu01-pg19-windowfunnel-session-path-overview/)的文章，裡面的 `meihualu_window_funnel` 正好就是 ClickHouse 風格的事件漏斗，另外還有 Session 切分和行為路徑分析。可是公司的資料庫放在 Amazon RDS 上，RDS 不允許安裝自己編譯的 Rust 擴充。她想用 PL/Python 或 PL/R 重寫，一查文件，這兩個語言在 RDS 和 Cloud SQL 上也沒有開放。

這篇文章要解決的就是這個問題：**如果使用者碰不到伺服器的檔案系統，梅花鹿的事件漏斗與行為分析函式還能不能用？** 答案是台灣梅花鹿可攜版 `meihualu_portable`：只用 PostgreSQL 內建的 SQL 與 PL/pgSQL，把梅花鹿的 14 個函式一個一個重寫，名稱、參數、預設值、回傳型別全部維持不變。

## 白話版：同一套函式，換一種做法

可以把梅花鹿想成一道菜的「招牌做法」：用 Rust 寫成擴充，要先編譯，再放進伺服器的擴充目錄。託管服務不讓你放自己的檔案，所以招牌做法上不了桌。

可攜版是「同一道菜的家常做法」：只用資料庫本來就會的 SQL 和 PL/pgSQL 寫出來。菜名一樣、盤子一樣，點餐的方式（函式名稱與參數）也一樣。原本照梅花鹿寫好的查詢，只要加上 schema 前綴，或把 `search_path` 設好，就能照原樣執行。

三種安裝方式，依環境挑一種：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務，包括沒有 pg_tle 的 GCP Cloud SQL |
| 檔案系統 `CREATE EXTENSION` | 能把檔案放進伺服器的 extension 目錄 | 自行管理的 PostgreSQL |
| `pg_tle` | `pgtle_admin` 角色，且已載入 pg_tle | 提供 pg_tle 的服務，例如 Amazon RDS |

> **先講清楚範圍**：這次只做功能驗證，確認可攜版算出來的結果和 Rust 版、Python 參考實作一致。沒有做任何效能測試，本文也不做速度比較。

## 先看一眼：三位使用者的購物漏斗

假設事件表裡有三位使用者的行為：

```text
 uid |           ts           |  event   
-----+------------------------+----------
 amy | 2026-03-01 10:00:00+08 | view
 amy | 2026-03-01 10:03:00+08 | cart
 amy | 2026-03-01 10:20:00+08 | checkout
 amy | 2026-03-01 10:25:00+08 | pay
 bob | 2026-03-01 11:00:00+08 | view
 bob | 2026-03-01 11:10:00+08 | cart
 bob | 2026-03-01 15:00:00+08 | checkout
 cat | 2026-03-01 09:00:00+08 | view
 cat | 2026-03-01 09:30:00+08 | view
 cat | 2026-03-01 09:40:00+08 | cart
```

用純 SQL 腳本安裝後，函式都在 `meihualu_portable` schema 裡。先問：每位使用者在一小時內依序走完漏斗的第幾步？

```sql
SET search_path = meihualu_portable, public;

SELECT uid,
       meihualu_window_funnel(3600, array_agg(ts ORDER BY ts), array_agg(event ORDER BY ts),
                              ARRAY['view','cart','checkout','pay']) AS steps_reached
FROM ev GROUP BY uid ORDER BY uid;
```

```text
 uid | steps_reached 
-----+---------------
 amy |             4
 bob |             2
 cat |             2
```

amy 在 25 分鐘內走完四步；bob 雖然最後有結帳，但結帳離加入購物車已經超過一小時，所以只算到第 2 步；cat 停在加入購物車。把每位使用者到達的步數交給 `meihualu_funnel_counts`，就得到每一層還剩幾個人：

```sql
SELECT s AS reached_step, c AS users
FROM unnest(meihualu_funnel_counts(4, ARRAY(
       SELECT meihualu_window_funnel(3600, array_agg(ts ORDER BY ts), array_agg(event ORDER BY ts),
                                     ARRAY['view','cart','checkout','pay'])
       FROM ev GROUP BY uid))) WITH ORDINALITY AS f(c, s);
```

```text
 reached_step | users 
--------------+-------
            1 |     3
            2 |     3
            3 |     1
            4 |     1
```

三個人都到了第 2 步，只有一個人走到結帳與付款。

再看 Session：如果 30 分鐘（1800 秒）沒有動作就算一次新的造訪。

```sql
SELECT uid, meihualu_session_count(array_agg(ts), 1800) AS sessions,
       meihualu_session_durations(array_agg(ts), 1800) AS durations_secs
FROM ev GROUP BY uid ORDER BY uid;
```

```text
 uid | sessions | durations_secs 
-----+----------+----------------
 amy |        1 | {1500}
 bob |        2 | {600,0}
 cat |        1 | {2400}
```

bob 的 11:10 和 15:00 之間隔了將近四小時，所以被切成兩次 Session；第二次只有一筆事件，持續時間 0 秒。每個 Session 的起訖時間可以用 `tstzrange[]` 取出：

```sql
SELECT uid, meihualu_session_bounds(array_agg(ts), 1800) AS session_bounds
FROM ev GROUP BY uid ORDER BY uid;
```

```text
 uid |                                                    session_bounds                                                     
-----+-----------------------------------------------------------------------------------------------------------------------
 amy | {"[\"2026-03-01 10:00:00+08\",\"2026-03-01 10:25:00+08\"]"}
 bob | {"[\"2026-03-01 11:00:00+08\",\"2026-03-01 11:10:00+08\"]","[\"2026-03-01 15:00:00+08\",\"2026-03-01 15:00:00+08\"]"}
 cat | {"[\"2026-03-01 09:00:00+08\",\"2026-03-01 09:40:00+08\"]"}
```

最後是行為路徑。`meihualu_path_compact` 把一個人的事件串成一條路徑（預設會把連續重複的事件合併），`meihualu_path_transitions` 則列出每一步的轉換：

```sql
SELECT uid, meihualu_path_compact(array_agg(ts), array_agg(event), 10, true) AS path
FROM ev GROUP BY uid ORDER BY uid;

SELECT uid, meihualu_path_transitions(array_agg(ts), array_agg(event)) AS transitions
FROM ev GROUP BY uid ORDER BY uid;
```

```text
 uid |              path               
-----+---------------------------------
 amy | view -> cart -> checkout -> pay
 bob | view -> cart -> checkout
 cat | view -> cart

 uid |                      transitions                      
-----+-------------------------------------------------------
 amy | {"view -> cart","cart -> checkout","checkout -> pay"}
 bob | {"view -> cart","cart -> checkout"}
 cat | {"view -> cart"}
```

---

## 硬核驗證：安裝、簽章與對照測試

以下驗證環境為 **Debian GNU/Linux 13 (trixie)、x86_64、PostgreSQL 19.0**，另以 PGDG 套件的 PostgreSQL 14.25、15.20、16.16、17.12、18.7 測試；對照的 Rust 版梅花鹿為 commit `0d4cf8f`（v0.1.0）。原始碼與安裝檔在 [github.com/bunko666-cloud/meihualu_portable](https://github.com/bunko666-cloud/meihualu_portable)。

### 1. 三種安裝方式

**純 SQL 腳本**（建立 schema `meihualu_portable`，不註冊成 extension）：

```bash
psql -X -d DB -f install_plain.sql
# 解除安裝
psql -X -d DB -f uninstall_plain.sql
```

**檔案系統 `CREATE EXTENSION`**：把 `meihualu_portable.control` 與 `meihualu_portable--0.1.0.sql` 放到 `pg_config --sharedir` 下的 `extension/`，然後：

```sql
CREATE SCHEMA mp;
CREATE EXTENSION meihualu_portable SCHEMA mp;
```

**pg_tle**：

```bash
psql -X -d DB -f pgtle_install_meihualu_portable.sql
```

```sql
CREATE EXTENSION meihualu_portable;
```

建議 psql 一律加 `-X`，避免 `~/.psqlrc` 的設定影響安裝。三種方式都已在 PostgreSQL 14 到 19 實際安裝、對照並解除安裝。

### 2. 為什麼 control 檔寫 `relocatable = false`

擴充腳本用 `@extschema@.` 限定內部輔助函式。PostgreSQL 只在**非 relocatable** 的擴充裡把 `@extschema@` 換成目標 schema，relocatable 擴充不會替換。所以檔案系統安裝必須 `relocatable = false`，安裝時用 `SCHEMA` 指定 schema。pg_tle 一律把擴充寫成 `relocatable = false`，因此 pg_tle 這條路也會正確替換。

另外有兩點要注意：

- Rust 版 `meihualu` 和 `meihualu_portable` 的公開函式同名，不能裝在同一個 schema。要並存對照時，把可攜版裝到另一個 schema，例如上面的 `mp`。本次驗證就是在同一個資料庫裡讓 Rust 版位於 `public`、可攜版位於 `mp`。
- pg_tle 註冊的擴充名稱不能和 extension 目錄裡已有的 `.control` 同名，所以同一台伺服器不能同時安裝檔案系統版和 pg_tle 版的 `meihualu_portable`。

### 3. 函式清單：14 個公開函式逐一對齊

| 群組 | 函式 |
|---|---|
| 事件漏斗 | `meihualu_window_funnel`（文字）、`meihualu_window_funnel_i32`（整數）、`meihualu_funnel_step_times`、`meihualu_funnel_counts` |
| 留存 | `meihualu_retention` |
| Session 切分 | `meihualu_session_ids`、`meihualu_session_count`、`meihualu_session_durations`、`meihualu_session_bounds`、`meihualu_session_bounce_rate` |
| 路徑與序列 | `meihualu_path_transitions`、`meihualu_path_compact`、`meihualu_sequence_match`、`meihualu_time_between_events` |

在 PostgreSQL 19.0 上，以系統目錄逐一比對 Rust 版與三種安裝方式的可攜版：

| 項目 | 結果 |
|---|---|
| 公開函式 | 14 個，與 Rust 版一致 |
| 簽章、預設值、回傳型別 | 逐一比對一致 |
| 屬性 | 14 個皆 IMMUTABLE、PARALLEL SAFE；12 個 STRICT，`meihualu_path_transitions` 與 `meihualu_sequence_match` 非 STRICT，與 Rust 版相同 |
| 實作語言 | 14 個皆 LANGUAGE plpgsql |
| 內部輔助函式 | 15 個，名稱以 `meihualu_portable_` 開頭 |

### 4. 對照測試：3,203 個案例

另外寫一套**純 Python 參考實作**，以精確的整數微秒計算，同一批案例分別丟給 Python、Rust 版與可攜版，再逐一比對。梅花鹿原本的 526 案例對照測試沒有隨原始碼公開，所以這次重新建立了獨立的參考與案例集。案例涵蓋隨機事件序列、亂序事件、相同時間戳、NULL 陣列元素、NULL 參數、空陣列、長度不等的陣列、多維陣列、非 1 起始的陣列下標、四種漏斗模式與無效模式、負值／NaN／±Infinity 參數、微秒級時間差、不同時區位移、BC 日期、遠未來日期、含逗號／引號／空白／中文的事件名稱，以及含 `infinity` / `-infinity` 時間戳的案例。

PostgreSQL 19.0 的結果（三種安裝方式的逐函式比較表完全相同）：

| 函式 | 案例 | Python vs Rust | Python vs portable | Rust vs portable 輸出相同 |
|---|---|---|---|---|
| `meihualu_window_funnel` | 1168 | 1130 | 1130 | 1168 |
| `meihualu_funnel_step_times` | 99 | 91 | 91 | 99 |
| `meihualu_window_funnel_i32` | 97 | 89 | 89 | 97 |
| `meihualu_retention` | 192 | 192 | 192 | 192 |
| `meihualu_session_ids` | 147 | 138 | 138 | 147 |
| `meihualu_session_count` | 145 | 136 | 136 | 145 |
| `meihualu_session_durations` | 145 | 130 | 130 | 145 |
| `meihualu_session_bounds` | 145 | 136 | 136 | 145 |
| `meihualu_session_bounce_rate` | 145 | 136 | 136 | 145 |
| `meihualu_path_transitions` | 191 | 185 | 185 | 191 |
| `meihualu_path_compact` | 187 | 187 | 187 | 187 |
| `meihualu_sequence_match` | 285 | 281 | 281 | 285 |
| `meihualu_time_between_events` | 235 | 233 | 233 | 235 |
| `meihualu_funnel_counts` | 22 | 22 | 22 | 22 |
| **合計** | **3203** | **3086** | **3086** | **3203** |

重點是最後一欄：**Rust 版與可攜版的 3,203 個輸出（含錯誤的 SQLSTATE 與訊息）全部相同**。Python 參考與兩者不同的 117 個案例，全部是含 `infinity` / `-infinity` 時間戳的案例，原因見下一節。

### 5. PostgreSQL 14–19

| PG 主版本 | 實測版本 | plain | 檔案系統 `CREATE EXTENSION` | pg_tle 1.5.3 |
|---|---|---|---|---|
| 14 | 14.25 | 3086/3203 | 3086/3203 | 3086/3203 |
| 15 | 15.20 | 3086/3203 | 3086/3203 | 3086/3203 |
| 16 | 16.16 | 3086/3203 | 3086/3203 | 3086/3203 |
| 17 | 17.12 | 3086/3203 | 3086/3203 | 3086/3203 |
| 18 | 18.7 | 3086/3203 | 3086/3203 | 3086/3203 |
| 19 | 19.0 | 3086/3203 | 3086/3203 | 3086/3203 |

表中是 Python 參考 vs 可攜版的通過數，每一格沒通過的都是同樣那 117 個無限時間戳案例。18 組的可攜版輸出逐案例完全相同。Rust 版梅花鹿只支援 PostgreSQL 19，所以 Rust 對照只在 19.0 進行。GitHub Actions 也對 PostgreSQL 14–19 持續執行同樣的三種安裝與對照：[run 50249825976](https://github.com/bunko666-cloud/meihualu_portable/actions/runs/50249825976) 的 6 個 job 全部成功。

### 6. 對照測試抓到的 Rust 版問題

1. **`infinity` / `-infinity` 時間戳**：Rust 版把時間戳轉成 64 位元整數微秒，`infinity` 變成整數最大值、`-infinity` 變成整數最小值，之後的時間差相減會溢位繞回。例如：

```sql
SELECT meihualu_session_durations(ARRAY['-infinity','infinity']::timestamptz[], 30);
-- {-1e-06}
SELECT meihualu_session_ids(ARRAY['-infinity','2026-03-01 00:00+08']::timestamptz[], 30);
-- {1,1}
SELECT meihualu_time_between_events(ARRAY['-infinity','infinity']::timestamptz[], ARRAY['a','b'], 'a', 'b');
-- -1e-06
```

   負的持續時間、相隔無限久的兩筆事件被算成同一個 Session，都不是合理的結果。可攜版為了和 Rust 版保持一致，刻意重現同樣的繞回。
2. **`meihualu_funnel_counts` 的超大 `max_steps`**：Rust 版執行 `meihualu_funnel_counts(2147483647, ARRAY[1])` 時，因為記憶體配置失敗而中止後端程序，連線中斷，伺服器重新初始化。可攜版在 `max_steps` 大於 10000000 時改為回報可以攔截的錯誤（SQLSTATE `54000`）。

這兩個問題都只回報，沒有修改 Rust 版；要不要修、怎麼修，需要另行決定。

### 7. 其他差異

- **錯誤訊息多了 CONTEXT 行**：錯誤內容與 SQLSTATE 相同，只是 PL/pgSQL 會附上呼叫堆疊。

## 小結

- 託管服務裝不了 Rust 擴充，也不提供 PL/Python、PL/R，但可以用純 SQL 與 PL/pgSQL 提供同一套事件漏斗、留存、Session 與路徑分析函式。
- `meihualu_portable` 0.1.0 的 14 個公開函式與 Rust 版同名、同簽章、同預設值、同屬性；在 PostgreSQL 19.0 上與 Rust 版 3203/3203 輸出相同，在 PostgreSQL 14–19 三種安裝方式的結果一致。
- 對照測試同時抓到 Rust 版在 ±infinity 時間戳與超大 `max_steps` 的問題。
- 本文沒有做效能測試；要在正式環境採用前，請自行評估可攜版在你的資料量下的表現。

原始碼：[meihualu_portable](https://github.com/bunko666-cloud/meihualu_portable) · Rust 版：[meihualu](https://github.com/bunko666-cloud/meihualu) · 延伸閱讀：[台灣梅花鹿（meihualu）× PG 19 實戰（一）](/posts/meihualu01-pg19-windowfunnel-session-path-overview/)、[（二）windowFunnel 四種模式與多期留存分析](/posts/meihualu02-pg19-windowfunnel-and-retention/)
