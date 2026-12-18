---
title: "台灣黑熊可攜版 heixiong_portable：RDS 上裝不了 Rust 擴充？用純 SQL / PL/pgSQL 把台灣黑熊的 38 個雙變量統計函式搬上託管服務"
date: 2026-12-18T12:30:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "heixiong", "台灣黑熊", "heixiong_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "雙變量統計", "台灣野生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL 無法安裝自行編譯的 Rust 擴充，也沒有 PL/Python、PL/R。台灣黑熊可攜版 heixiong_portable 用純 SQL 與 PL/pgSQL 重寫台灣黑熊的 38 個公開函式，名稱、簽章與預設值完全相同，可用 psql 腳本、CREATE EXTENSION 或 pg_tle 安裝；在 PostgreSQL 19.0 上以 1,458 個案例對照 Python 與 Base R 參考實作。"
cover:
  image: "/images/posts/heixiong-portable-pg19-plpgsql-pg-tle/heixiong-portable-hero.png"
  alt: "台灣黑熊可攜版 heixiong_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

小美的團隊把行銷資料放在 GCP Cloud SQL 上。她讀了[台灣黑熊（heixiong）](/posts/heixiong01-pg19-bivariate-array-stats/)的文章，想直接用 `heixiong_corr`、`heixiong_ols_slope` 算廣告費和營收的關係，結果和許多人一樣卡在第一步：Cloud SQL 不允許安裝自己編譯的 Rust 擴充。改用 PL/Python 或 PL/R 重寫？這兩個語言在 Cloud SQL 和 Amazon RDS 上都沒有開放。

這篇文章要解決的就是這個問題：**如果使用者碰不到伺服器的檔案系統，台灣黑熊的函式還能不能用？** 答案是台灣黑熊可攜版 `heixiong_portable`：只用 PostgreSQL 內建的 SQL 與 PL/pgSQL，把台灣黑熊的 38 個函式重寫一遍，名稱、參數、預設值、回傳型別全部維持不變。做法和[石虎可攜版 shihu_portable](/posts/shihu-portable-pg19-plpgsql-pg-tle/) 相同。

## 白話版：同一套函式，換一種做法

可以把台灣黑熊想成一道菜的「招牌做法」：用 Rust 寫成擴充，要先編譯，再放進伺服器的擴充目錄。託管服務不讓你放自己的檔案，所以招牌做法上不了桌。

可攜版是「同一道菜的家常做法」：只用資料庫本來就會的 SQL 和 PL/pgSQL 寫出來。菜名一樣、盤子一樣，點餐的方式（函式名稱與參數）也一樣。原本寫好的查詢，只要換掉 schema 前綴，或把 `search_path` 設好，就能照原樣執行。

三種安裝方式，依環境挑一種：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務，包括沒有 pg_tle 的 GCP Cloud SQL |
| 檔案系統 `CREATE EXTENSION` | 能把檔案放進伺服器的 extension 目錄 | 自行管理的 PostgreSQL |
| `pg_tle` | `pgtle_admin` 角色，且已載入 pg_tle | 提供 pg_tle 的服務，例如 Amazon RDS |

> **先講清楚範圍**：這次只做功能驗證，確認可攜版算出來的結果和 Rust 版、Python 與 R 參考實作一致。沒有做任何效能測試，本文也不做速度比較。

## 先看一眼：裝好之後怎麼用

用純 SQL 腳本安裝後，函式都在 `heixiong_portable` schema 裡。拿台灣黑熊番外篇的「讀書時間與考分」迷你案例來試：

```sql
WITH study(student, hours, scores) AS (
    VALUES
        ('小明', ARRAY[1, 2, 3, 4]::float8[], ARRAY[60, 70, 80, 90]::float8[]),
        ('小華', ARRAY[1, 2, 3, 4]::float8[], ARRAY[62, 68, 79, 91]::float8[]),
        ('小美', ARRAY[1, 2, 3, 4]::float8[], ARRAY[90, 80, 70, 60]::float8[])
)
SELECT
    student,
    round(heixiong_portable.heixiong_corr(hours, scores)::numeric, 4)             AS pearson_r,
    round(heixiong_portable.heixiong_ols_slope(scores, hours)::numeric, 4)        AS slope,
    round(heixiong_portable.heixiong_ols_intercept(scores, hours)::numeric, 4)    AS intercept,
    round(heixiong_portable.heixiong_ols_r2(scores, hours)::numeric, 4)           AS r2,
    round(heixiong_portable.heixiong_ols_predict(scores, hours, 5.0)::numeric, 2) AS pred_5h
FROM study;
```

```text
 student | pearson_r |  slope   | intercept |   r2   | pred_5h 
---------+-----------+----------+-----------+--------+---------
 小明    |    1.0000 |  10.0000 |   50.0000 | 1.0000 |  100.00
 小華    |    0.9899 |   9.8000 |   50.5000 | 0.9800 |   99.50
 小美    |   -1.0000 | -10.0000 |  100.0000 | 1.0000 |   50.00
(3 rows)
```

結果和番外篇用 Rust 版跑出來的完全一樣。注意 OLS 系列的參數順序是 **(y, x)**，也就是 `heixiong_ols_slope(scores, hours)`：第一個參數是分數。

如果習慣不加前綴，可以設定搜尋路徑，再試試 Welch's t 檢定和 MAD 離群值：

```sql
SET search_path = heixiong_portable, public;
SELECT * FROM heixiong_welch_t(ARRAY[12, 15, 14, 13, 16]::float8[], ARRAY[20, 22, 19, 25, 21]::float8[]);
```

```text
 n1 | n2 | mean1 | mean2 |        diff        |       t_stat       |        df        |        p_value        
----+----+-------+-------+--------------------+--------------------+------------------+-----------------------
  5 |  5 |    14 |  21.4 | -7.399999999999999 | -5.924741690788223 | 7.08677926616191 | 0.0005582963398909674
(1 row)
```

```sql
SELECT * FROM heixiong_outliers_mad(ARRAY[1.0, 2.0, 3.0, 4.0, 5.0, 100.0, NULL, -50.0]::float8[]);
```

```text
 idx | val |     mod_zscore      
-----+-----+---------------------
   6 | 100 |   32.71275288450996
   8 | -50 | -17.873978380196164
(2 rows)
```

`idx` 是原始陣列裡的位置（從 1 開始，NULL 也算一個位置），所以 -50 的位置是 8 而不是 7。

---

## 硬核驗證：安裝、簽章與對照測試

以下驗證環境為 **Debian GNU/Linux 13 (trixie)，x86_64，PostgreSQL 19.0 (Debian 19.0-2.pgdg13+1)**，pg_tle 1.5.3；對照的 Rust 版台灣黑熊為 commit `525a13c`。原始碼與安裝檔在 [github.com/bunko666-cloud/heixiong_portable](https://github.com/bunko666-cloud/heixiong_portable)。

### 1. 三種安裝方式

**純 SQL 腳本**（建立 schema `heixiong_portable`，不註冊成 extension）：

```bash
psql -X -d DB -f install_plain.sql
# 解除安裝
psql -X -d DB -f uninstall_plain.sql
```

**檔案系統 `CREATE EXTENSION`**：把 `heixiong_portable.control` 與 `heixiong_portable--0.1.0.sql` 放到 `pg_config --sharedir` 下的 `extension/`，然後：

```sql
CREATE SCHEMA heixiong_portable;
CREATE EXTENSION heixiong_portable SCHEMA heixiong_portable;
```

**pg_tle**：

```bash
psql -X -d DB -f pgtle_install_heixiong_portable.sql
```

```sql
CREATE EXTENSION heixiong_portable;
```

三種方式的解除安裝都已實測：純 SQL 腳本用 `uninstall_plain.sql` 刪掉整個 schema（含 89 個函式）；extension 版用 `uninstall_extension.sql`；pg_tle 版再執行 `SELECT pgtle.uninstall_extension('heixiong_portable');` 取消註冊。

建議 psql 一律加 `-X`，避免 `~/.psqlrc` 的設定（例如關閉自動提交）影響安裝。

### 2. 為什麼 control 檔寫 `relocatable = false`

擴充腳本用 `@extschema@.` 限定內部輔助函式。PostgreSQL 只在**非 relocatable** 的擴充裡把 `@extschema@` 換成目標 schema，relocatable 擴充不會替換。所以檔案系統安裝必須 `relocatable = false`，安裝時用 `SCHEMA` 指定 schema。pg_tle 一律把擴充寫成 `relocatable = false`，因此 pg_tle 這條路也會正確替換。

另外，pg_tle 註冊的擴充名稱不能和 extension 目錄裡已有的 `.control` 同名（`control file already exists for the heixiong_portable extension`），所以同一台伺服器不能同時安裝檔案系統版和 pg_tle 版的 `heixiong_portable`。

### 3. pg_tle 支援到哪個版本

pg_tle 1.5.3 的 release notes 與 CI 測試矩陣涵蓋 PostgreSQL 12 到 19。我們在 PostgreSQL 19.0 上以 pg_tle 1.5.3 實測 `CREATE EXTENSION pg_tle`、`pgtle.install_extension` 與 `CREATE EXTENSION heixiong_portable` 都成功，所以不需要退回 PG 18。

| PG 主版本 | 實測版本 | pg_tle | 安裝 | 經 pg_tle 安裝 heixiong_portable | 對照測試 |
|---|---|---|---|---|---|
| 19 | 19.0 | 1.5.3 | 成功 | 成功 | Python 參考 vs 可攜版 1458/1458 |

### 4. 函式清單：38 個公開函式逐一對齊

| 項目 | 結果 |
|---|---|
| 公開函式 | 38 個，與 Rust 版一致 |
| 簽章、預設值與回傳型別 | 逐一比對一致（`outliers_iqr` 預設 k = 1.5，`outliers_mad` 預設 threshold = 3.5） |
| 屬性 | 全部 IMMUTABLE、STRICT、PARALLEL SAFE，與 Rust 版相同 |
| 實作語言 | 公開函式 38 個皆 LANGUAGE plpgsql |
| 內部輔助函式 | 51 個（40 個 plpgsql、11 個 sql），名稱以 `heixiong_portable_` 開頭 |

| 類別 | 函式 |
|---|---|
| 共變異與相關 | `heixiong_covar_samp`、`heixiong_covar_pop`、`heixiong_corr`、`heixiong_spearman`、`heixiong_kendall` |
| 向量距離與相似度 | `heixiong_dot`、`heixiong_l2_distance`、`heixiong_l1_distance`、`heixiong_cosine_sim` |
| OLS 回歸 | `heixiong_ols`、`heixiong_ols_slope`、`heixiong_ols_intercept`、`heixiong_ols_r2`、`heixiong_ols_predict` |
| 假設檢定 | `heixiong_welch_t`、`heixiong_mann_whitney` |
| 標準化與離群值 | `heixiong_zscore`、`heixiong_outliers_iqr`、`heixiong_outliers_mad` |

以上每個函式都有 `float8[]` 與 `numeric[]` 兩個多載。

移植時最花工夫的是浮點數行為。中間結果溢位、下溢或除以零時，PostgreSQL 的 float8 運算會直接報錯，而 Rust 的 f64 會得到 Inf、NaN 或 0。可攜版因此內建一組模擬 IEEE 754 行為的輔助函式（乘、除、加、減、開根號、對數、指數），並處理 PostgreSQL 的 `greatest`/`least` 會忽略 NaN、而 Rust 的 clamp 會保留 NaN 的差別。

### 5. 對照測試：1,458 個案例

對照方法沿用台灣黑熊系列的做法：另外寫一套**純 Python 參考實作**和一套 **Base R 參考實作**，同一批案例分別丟給 Python、R、Rust 版與可攜版，再逐一比對。案例涵蓋 NULL、空陣列、長度 0 到 4、長度不一致、常數 x 或 y、NaN 與 ±Infinity、numeric 超出 float8 範圍、極大與極小值、排名平手、帶正負號的零等。

三種安裝方式（純 SQL 腳本、pg_tle、檔案系統 `CREATE EXTENSION`）的逐函式比較表完全相同：

| 比較 | 通過 / 案例 |
|---|---|
| Python 參考 vs 可攜版 | 1458 / 1458 |
| Python 參考 vs Rust 版 | 1457 / 1458 |
| Base R vs 可攜版 | 1450 / 1458 |
| Base R vs Rust 版 | 1449 / 1458 |

Rust 版與可攜版逐案比較：

| 結果 | 案例數 |
|---|---|
| 完全相同 | 899 |
| 只差 PL/pgSQL 的 CONTEXT 行 | 478 |
| 數值在 1e-12 相對誤差內 | 80 |
| 實際差異 | 1 |

### 6. 已知差異

**（1）唯一的實際差異：帶正負號的零與 Kendall τb。** Rust 版排序時把 -0 排在 +0 前面，但判斷平手時用 `==`（而 -0 等於 +0），所以當 -0 與 +0 同時出現時，Rust 版的結果可能和輸入順序有關：

```sql
SELECT heixiong_portable.heixiong_kendall(ARRAY['-0'::float8, 0, 1, 2], ARRAY[3, 2, 1, 0]::float8[]) AS portable_kendall,
       public.heixiong_kendall(ARRAY['-0'::float8, 0, 1, 2], ARRAY[3, 2, 1, 0]::float8[]) AS rust_kendall;
```

```text
  portable_kendall   | rust_kendall 
---------------------+--------------
 -0.9128709291752769 |           -1
(1 row)
```

把兩個零對調成 `ARRAY[0::float8, '-0', 1, 2]`，Rust 版也得到 -0.9128709291752769。可攜版把 -0 與 +0 視為平手，兩種輸入都得到 -0.9128709291752769，和 Python、Base R 參考一致。numeric 版本沒有這個問題。

**（2）錯誤訊息多了 CONTEXT 行。** 錯誤內容與 SQLSTATE 相同，只是 PL/pgSQL 會附上呼叫堆疊：

```text
ERROR:  heixiong does not accept NaN or Infinity values in array statistics
DETAIL:  Filter out NaN/Infinity values before calling heixiong_* functions.
CONTEXT:  PL/pgSQL function heixiong_portable_err_nonfinite() line 2 at RAISE
```

**（3）Base R 的差異來自 R 本身的算法。** `corr` 與 `cosine_sim`（float8、numeric 各 2 個案例）在極大值（約 1e150）或極小值（約 1e-150）資料上，heixiong 依 IEEE 行為在中間平方溢位或下溢時回傳 NULL，Base R 的 `cor` 用較穩定的算法仍算出數值。這些案例中 Rust 版與可攜版都回傳 NULL。

## 小結

- 託管服務裝不了 Rust 擴充，也不提供 PL/Python、PL/R，但可以用純 SQL 與 PL/pgSQL 提供同一套函式。
- `heixiong_portable` 0.1.0 的 38 個公開函式與 Rust 版同名、同簽章、同預設值、同屬性，三種安裝方式都通過 1458/1458 的 Python 對照。
- 唯一的實際差異出現在 float8 的 Kendall τb 同時遇到 -0 與 +0 時，可攜版與 Python、R 參考一致。
- 本文沒有做效能測試；要在正式環境採用前，請自行評估可攜版在你的資料量下的表現。

原始碼：[heixiong_portable](https://github.com/bunko666-cloud/heixiong_portable) · Rust 版：[heixiong](https://github.com/bunko666-cloud/heixiong) · 延伸閱讀：[台灣黑熊 × PG 19（六）離群值與雙引擎驗證](/posts/heixiong06-pg19-outliers-zscore-iqr-mad-benchmark/)、[台灣黑熊 × PG 19（番外）5 分鐘入門](/posts/heixiong07-pg19-five-minute-mini-example/)
