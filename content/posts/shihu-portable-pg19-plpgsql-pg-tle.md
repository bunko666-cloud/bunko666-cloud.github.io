---
title: "石虎可攜版 shihu_portable：RDS 上裝不了 Rust 擴充？用純 SQL / PL/pgSQL 把石虎的 91 個陣列統計函式搬上託管服務"
date: 2026-12-18T12:40:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shihu", "石虎", "shihu_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "陣列統計", "台灣野生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL 無法安裝自行編譯的 Rust 擴充，也沒有 PL/Python、PL/R。石虎可攜版 shihu_portable 用純 SQL 與 PL/pgSQL 重寫石虎的 91 個公開函式，名稱與簽章完全相同，可用 psql 腳本、CREATE EXTENSION 或 pg_tle 安裝；在 PostgreSQL 19.0 上以 1,532 個案例對照 Python 與 Base R 參考實作。"
cover:
  image: "/images/posts/shihu-portable-pg19-plpgsql-pg-tle/shihu-portable-hero.png"
  alt: "石虎可攜版 shihu_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

小陳的團隊把分析資料庫放在 Amazon RDS 上。上週他看了[石虎（shihu）](/posts/shihu01-pg19-zero-unnest-array-stats/)的文章，很想用 `shihu_median`、`shihu_mad` 直接對每一列的陣欄位算統計，結果第一步就卡住：RDS 不允許安裝自己編譯的 Rust 擴充。他想到改用 PL/Python 或 PL/R 重寫，一查文件，這兩個語言在 RDS 和 Cloud SQL 上也都沒有開放。

這篇文章要解決的就是這個問題：**如果使用者碰不到伺服器的檔案系統，石虎的函式還能不能用？** 答案是石虎可攜版 `shihu_portable`：只用 PostgreSQL 內建的 SQL 與 PL/pgSQL，把石虎的函式一個一個重寫，名稱、參數、回傳型別全部維持不變。

## 白話版：同一套函式，換一種做法

可以把石虎想成一道菜的「招牌做法」：用 Rust 寫成擴充，要先編譯，再放進伺服器的擴充目錄。託管服務不讓你放自己的檔案，所以招牌做法上不了桌。

可攜版是「同一道菜的家常做法」：只用資料庫本來就會的 SQL 和 PL/pgSQL 寫出來。菜名一樣、盤子一樣，點餐的方式（函式名稱與參數）也一樣。原本寫好的查詢，只要換掉 schema 前綴，或把 `search_path` 設好，就能照原樣執行。

三種安裝方式，依環境挑一種：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務，包括沒有 pg_tle 的 GCP Cloud SQL |
| 檔案系統 `CREATE EXTENSION` | 能把檔案放進伺服器的 extension 目錄 | 自行管理的 PostgreSQL |
| `pg_tle` | `pgtle_admin` 角色，且已載入 pg_tle | 提供 pg_tle 的服務，例如 Amazon RDS |

> **先講清楚範圍**：這次只做功能驗證，確認可攜版算出來的結果和 Rust 版、Python 與 R 參考實作一致。沒有做任何效能測試，本文也不做速度比較。

## 先看一眼：裝好之後怎麼用

用純 SQL 腳本安裝後，函式都在 `shihu_portable` schema 裡。拿石虎番外篇那間小茶飲店的點單金額來試：

```sql
SELECT shihu_portable.shihu_median(ARRAY[50, 60, 60, 70, 200]::numeric[]) AS 中位數,
       round(shihu_portable.shihu_mean(ARRAY[50, 60, 60, 70, 200]::numeric[]), 1) AS 平均,
       shihu_portable.shihu_mad(ARRAY[50, 60, 60, 70, 200]::numeric[]) AS mad;
```

```text
 中位數 | 平均 | mad 
--------+------+-----
     60 | 88.0 |  10
(1 row)
```

和 Rust 版一樣，那筆 200 元的大單把平均拉到 88.0，中位數仍是 60，MAD 是 10。

如果習慣不加前綴，可以設定搜尋路徑：

```sql
SET search_path = shihu_portable, public;
SELECT * FROM shihu_summary(ARRAY[50, 60, 60, 70, 80]::float8[]);
```

```text
 count | null_count | sum | mean |    stddev_samp    | min | q1 | median | q3 | max 
-------+------------+-----+------+-------------------+-----+----+--------+----+-----
     5 |          0 | 320 |   64 | 11.40175425099138 |  50 | 60 |     60 | 70 |  80
(1 row)
```

跨列彙總的聚合函式也在：

```sql
SELECT shihu_concat_agg(p) FROM (VALUES (ARRAY[1,2]::int[]), (ARRAY[3]::int[])) v(p);
```

```text
 shihu_concat_agg 
------------------
 {1,2,3}
(1 row)
```

---

## 硬核驗證：安裝、簽章與對照測試

以下驗證環境為 **Rocky Linux 10.3 aarch64（ARM64）測試 VM + PostgreSQL 19.0**，對照的 Rust 版石虎為 commit `9246228`。原始碼與安裝檔在 [github.com/bunko666-cloud/shihu_portable](https://github.com/bunko666-cloud/shihu_portable)。

### 1. 三種安裝方式

**純 SQL 腳本**（建立 schema `shihu_portable`，不註冊成 extension）：

```bash
psql -X -d DB -f install_plain.sql
# 解除安裝
psql -X -d DB -f uninstall_plain.sql
```

**檔案系統 `CREATE EXTENSION`**：把 `shihu_portable.control` 與 `shihu_portable--0.1.0.sql` 放到 `pg_config --sharedir` 下的 `extension/`，然後：

```sql
CREATE SCHEMA shihu_portable;
CREATE EXTENSION shihu_portable SCHEMA shihu_portable;
```

**pg_tle**：

```bash
psql -X -d DB -f pgtle_install_shihu_portable.sql
```

```sql
CREATE EXTENSION shihu_portable;
```

建議 psql 一律加 `-X`，避免 `~/.psqlrc` 的設定（例如關閉自動提交）影響安裝。

### 2. 為什麼 control 檔寫 `relocatable = false`

擴充腳本用 `@extschema@.` 限定內部輔助函式。PostgreSQL 只在**非 relocatable** 的擴充裡把 `@extschema@` 換成目標 schema，relocatable 擴充不會替換。所以檔案系統安裝必須 `relocatable = false`，安裝時用 `SCHEMA` 指定 schema。pg_tle 一律把擴充寫成 `relocatable = false`，因此 pg_tle 這條路也會正確替換。

另外，pg_tle 註冊的擴充名稱不能和 extension 目錄裡已有的 `.control` 同名，所以同一台伺服器不能同時安裝檔案系統版和 pg_tle 版的 `shihu_portable`。

### 3. pg_tle 支援到哪個版本

pg_tle 1.5.3 的 release notes 與 CI 測試矩陣涵蓋 PostgreSQL 12 到 19。我們在 PostgreSQL 19.0 正式版上實際編譯 pg_tle 1.5.3，`CREATE EXTENSION pg_tle`、`pgtle.install_extension` 與 `CREATE EXTENSION shihu_portable` 都成功，所以不需要退回 PG 18。

| PG 主版本 | 實測版本 | pg_tle | 編譯 | 安裝 | 經 pg_tle 安裝 shihu_portable | 對照測試 |
|---|---|---|---|---|---|---|
| 19 | 19.0 | 1.5.3 | 成功 | 成功 | 成功 | Python 參考 vs 可攜版 1532/1532 |

### 4. 函式清單：91 個公開物件逐一對齊

| 項目 | 結果 |
|---|---|
| 公開物件 | 91 個（90 個函式 + 聚合 `shihu_concat_agg`），與 Rust 版一致 |
| 簽章與回傳型別 | 逐一比對一致，皆無預設參數 |
| 屬性 | 90 個函式皆 IMMUTABLE、STRICT、PARALLEL SAFE；聚合 IMMUTABLE、非 STRICT、PARALLEL UNSAFE，與 Rust 版相同 |
| 實作語言 | 81 個 LANGUAGE sql、9 個 LANGUAGE plpgsql |
| 內部輔助函式 | 32 個，名稱以 `shihu_portable_` 開頭 |

用 plpgsql 寫的 9 個是 `shihu_sum(numeric[])`、`shihu_mean(numeric[])`、`shihu_mode(numeric[])`、`shihu_range(numeric[])` 和 5 個 `shihu_weighted_mean` 多載。它們需要先檢查 NaN、Infinity、長度與權重再計算；純 SQL 函式裡的 CASE 或沒被引用的子查詢，仍可能執行到錯誤分支，所以改用 plpgsql 的 `PERFORM` 明確依序檢查。

### 5. 對照測試：1,532 個案例

對照方法沿用石虎系列的做法：另外寫一套**純 Python 參考實作**和一套 **Base R 參考實作**，同一批案例分別丟給 Python、R、Rust 版與可攜版，再逐一比對。案例涵蓋 NULL、空陣列、單一元素、陣列內的 NULL、NaN 與 ±Infinity、奇偶長度、眾數平手、帶正負號的零、多維陣列、非 1 的下界等。

三種安裝方式（純 SQL 腳本、pg_tle、檔案系統 `CREATE EXTENSION`）的逐函式比較表完全相同：

| 比較 | 通過 / 案例 |
|---|---|
| Python 參考 vs 可攜版 | 1532 / 1532 |
| Python 參考 vs Rust 版 | 1531 / 1532 |
| Base R vs 可攜版 | 1506 / 1528 |
| Base R vs Rust 版 | 1505 / 1528 |

Rust 版與可攜版逐案比較：

| 結果 | 案例數 |
|---|---|
| 完全相同 | 1385 |
| 只差 PL/pgSQL 的 CONTEXT 行 | 136 |
| 數值在 1e-12 相對誤差內 | 10 |
| 實際差異 | 1 |

### 6. 已知差異

**（1）唯一的實際差異：極小 numeric 的直方圖分組。** 輸入是 `ARRAY['1e-20','3e-20','2e-20']::numeric[]`，切成 4 組。Rust 版把 numeric 轉成 float8 時，在這類約 1e-20 的值上差了 1 ulp，使一個值落到隔壁組：Rust 版第 2 組 0 筆、第 3 組 1 筆；可攜版第 2 組 1 筆、第 3 組 0 筆，和 Python、R 參考一致。

```text
 bin_index | bin_low              | bin_high             | count | proportion
-----------+----------------------+----------------------+-------+-------------------
         1 | 1e-20                | 1.4999999999999998e-20 | 1   | 0.3333333333333333
         2 | 1.4999999999999998e-20 | 2.0000000000000002e-20 | 1 | 0.3333333333333333
         3 | 2.0000000000000002e-20 | 2.5e-20              | 0   | 0
         4 | 2.5e-20              | 3e-20                | 1   | 0.3333333333333333
```

（上表為可攜版輸出。）

**（2）1 ulp 等級的數值差。** 同樣來自極小 numeric 轉 float8，出現在 numeric 的 mad、percentile、percentiles、var_samp、var_pop、stddev_samp、histogram、summary，共 10 個案例，最大相對差約 3e-16，遠小於 1e-12。

**（3）錯誤訊息多了 CONTEXT 行。** 錯誤內容與 SQLSTATE 相同，只是 PL/pgSQL 會附上呼叫堆疊：

```text
ERROR:  shihu does not accept NaN values in numeric array statistics
DETAIL:  Filter out NaN values before calling shihu_* functions.
CONTEXT:  PL/pgSQL function shihu_portable.shihu_portable_err_nan_f64() line 1 at RAISE
```

**（4）Base R 的差異來自 R 本身。** ±Infinity 參與計算時，石虎依設計回傳 NaN，R 則給 ±Inf；R 不區分 -0 與 0；R 的整數以 double 表示，bigint 極值會失去精度。`shihu_concat_agg` 的 4 個案例沒有在 R 中重算。

## 小結

- 託管服務裝不了 Rust 擴充，也不提供 PL/Python、PL/R，但可以用純 SQL 與 PL/pgSQL 提供同一套函式。
- `shihu_portable` 0.1.0 的 91 個公開物件與 Rust 版同名、同簽章、同屬性，三種安裝方式都通過 1532/1532 的 Python 對照。
- 唯一的實際差異出現在約 1e-20 的 numeric 直方圖分組，可攜版與 Python、R 參考一致。
- 本文沒有做效能測試；要在正式環境採用前，請自行評估可攜版在你的資料量下的表現。

原始碼：[shihu_portable](https://github.com/bunko666-cloud/shihu_portable) · Rust 版：[shihu](https://github.com/bunko666-cloud/shihu) · 延伸閱讀：[石虎 × PG 19（六）雙引擎差分驗證](/posts/shihu06-pg19-dual-oracle-benchmark-guide/)、[石虎 × PG 19（番外）5 分鐘入門](/posts/shihu07-pg19-five-minute-mini-example/)
