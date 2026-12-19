---
title: "從第 1 號到第 10 號：台灣野生動物 PostgreSQL 擴充的工程方法論與三路 Test Oracle 差異比對"
date: 2026-12-19T23:03:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "Test Oracle", "Differential Testing", "差異比對", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "IMMUTABLE", "GitHub Actions", "dizhi", "shanyang", "baibixin", "台灣原生動物擴充系列"]
description: "回顧台灣野生動物 PostgreSQL 擴充家族從第 1 號做到第 10 號所累積的工程方法論：雙軌並進的 Rust pgrx 與純 PL/pgSQL + pg_tle 架構、IMMUTABLE STRICT PARALLEL SAFE 純函式契約、以 pg_proc 自動稽核目錄屬性、跨 PG 14–19 的 18 種組合 CI，以及核心的三路 Test Oracle 差異比對。以白鼻心 2,551 × 3、山羊 37,212 × 3、帝雉 1,894 × 3 的真實 PG 19.0 比對紀錄，說明如何在發布前抓出兩套實作之間的任何行為分歧。"
cover:
  image: "/images/dizhi-hero.png"
  alt: "台灣野生動物 PostgreSQL 擴充的工程方法論與三路 Test Oracle 差異比對"
---

## 前言：從第 1 號到第 10 號，為什麼我們自己長出了一套資料庫擴充工程方法論

台灣野生動物 PostgreSQL 擴充家族從雲豹、石虎、台灣黑熊、台灣藍鵲、台灣梅花鹿、穿山甲、櫻花鉤吻鮭一路做到白鼻心、台灣長鬃山羊與帝雉，今天累積到第 10 號成員。每一號處理的領域都不一樣：時序、陣列統計、雙變數統計、營業日曆、漏斗分析、JSONB、中文模糊比對、個資脫敏、台灣門牌與座標、商業帳務分攤。但回頭看，這 10 組擴充其實共享同一條主軸，也就是謙哥一再強調的核心精神：**函數式純函式觀念，讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化搬出去給應用層算完再搬回來**。

要讓這條主軸在每一號都站得住，光是「寫出能跑的函式」不夠。從第 8 號白鼻心開始，家族改成「原生 Rust 版 + 純 SQL 可攜版」成對發布，問題立刻升級：兩套用完全不同語言寫出來的實作，怎麼證明它們在每一個邊界案例、每一種錯誤輸入、每一個 NULL 上都給出一模一樣的答案。手寫幾十個單元測試案例，只能證明工程師想得到的地方沒問題。

這篇文章整理的，就是這段時間逐步成形的工程方法論，核心是**三路 Test Oracle 差異比對（Differential Testing）**，外圍搭配純函式契約稽核、跨版本 CI 矩陣與防爆測試紀律。所有數字都來自實際保存的 PG 19.0 測試紀錄。

## 先破題正名：什麼是 Test Oracle 與三路差異比對

### Test Oracle 不是 Oracle 資料庫

看到「Oracle 比對」，很多資料庫讀者第一個反應是「跟 Oracle Database 比對嗎」。這裡的 **Test Oracle** 是軟體測試領域的術語，中文常譯為「測試基準」或「測試預言機」，和 Oracle 公司的資料庫產品毫無關係。

這個詞借用古希臘神諭（oracle）的比喻：神諭給出的答案被視為可信。在測試裡，Test Oracle 指的是一個**能判斷輸出正確與否的依據**。最常見的做法，是準備一套獨立、經過嚴格驗證的參考實作，當作「標準答案產生器」。把同一組輸入同時餵給參考實作與待測實作，兩邊輸出只要有任何不同，就代表至少有一邊錯了，而且這個比對可以完全自動化。

### 手寫單元測試與差異比對的差別

| 面向 | 手寫單元測試 | 三路 Test Oracle 差異比對 |
|---|---|---|
| 案例來源 | 工程師逐一手寫輸入與預期輸出 | 固定邊界案例 + `generate_series` 系統性產生大量向量 |
| 規模 | 通常數十個 | 數千到數萬個向量 |
| 預期答案 | 人腦推算後寫死在斷言裡 | 由另一套獨立實作自動產生 |
| 容易漏掉的地方 | 工程師沒想到的組合、兩套實作的細微口徑差異 | 兩套實作「一起錯成同一個樣子」的情況（需另以官方規範向量與整合測試補強） |
| 比對內容 | 多半只看正常回傳值 | 正常值 `::text` 逐字、錯誤碼 `SQLSTATE`、`STRICT` NULL、`pg_proc` 目錄屬性 |

兩者是互補關係，不是取代。以帝雉為例，Rust 原生版另有 17 / 17 的 Rust 單元測試與 171 / 171 的 PG 19.0 整合測試，可攜版也在每種安裝後跑 171 項驗證；三路比對負責的是「兩套實作之間有沒有任何分歧」。

### 為什麼是「三路」

每一號成對擴充，實際上會以三種形式出現在使用者的資料庫裡：

- **Way 1**：Rust `pgrx` 原生擴充，以 `CREATE EXTENSION` 安裝。
- **Way 2**：純 PL/pgSQL 可攜版，以 plain SQL 直接建立函式（standalone SQL）。
- **Way 3**：同一份可攜版 SQL，改由 `pg_tle` 註冊成託管環境可用的擴充。

Way 2 和 Way 3 雖然共用同一份 SQL 原始碼，但安裝路徑不同：`pg_tle` 會把腳本存在自己的目錄表裡再安裝，schema 名稱以 `@extschema@` 佔位符替換。三路同時比對，就能確認安裝方式本身沒有悄悄改變任何行為。

### 三路比對管線

比對全程在一顆用完即丟的臨時叢集裡進行。以帝雉為例，CI 腳本用 `initdb` 建立資料目錄，啟動時掛上 `shared_preload_libraries=pg_tle`，只開 Unix socket、不監聽 TCP：

```bash
initdb -D pgdata_19 -E UTF8 --locale=C.UTF-8 --auth=trust
pg_ctl -D pgdata_19 -l postgres.log -w \
  -o "-p 55432 -k workdir -c listen_addresses='' -c shared_preload_libraries=pg_tle" start
```

```text
          臨時 initdb 叢集：PostgreSQL 19.0 + shared_preload_libraries = pg_tle
 ┌──────────────────────────────────────────────────────────────────────────┐
 │                                                                          │
 │   測試向量（固定邊界案例 + generate_series 系統性組合）                    │
 │                         │                                                │
 │          ┌──────────────┼──────────────┐                                 │
 │          ▼              ▼              ▼                                 │
 │   ┌────────────┐ ┌────────────┐ ┌────────────┐                           │
 │   │ Way 1      │ │ Way 2      │ │ Way 3      │                           │
 │   │ dizhi_rust │ │ dp_std     │ │ dp_tle     │                           │
 │   │ Rust pgrx  │ │ plain SQL  │ │ pg_tle     │                           │
 │   └─────┬──────┘ └─────┬──────┘ └─────┬──────┘                           │
 │         │ ::text       │ ::text       │ ::text                           │
 │         └──────────────┼──────────────┘                                 │
 │                        ▼                                                 │
 │   三路輸出完全相同？  ──否──▶  寫入 oracle_failures（三邊實際值並列）        │
 │                        │是                                               │
 │                        ▼                                                 │
 │   oracle_summary：正常值 / SQLSTATE 22023 / STRICT NULL / pg_proc 屬性     │
 │                        ▼                                                 │
 │   彙總 mismatches = 0 且 failures 0 列 ──▶ 通過；最後 ROLLBACK 不留痕跡   │
 └──────────────────────────────────────────────────────────────────────────┘
```

### 真實 SQL：正常值、錯誤碼與 NULL 三種比對

正常值的比對核心很短：三路各自呼叫，全部轉成 `::text` 後用字串相等判斷，任何一個字元不同都算差異。以下節錄自 `dizhi_portable/tests/oracle_3way.sql`：

```sql
v_r := dizhi_rust.dizhi_allocate_exact(v_rec.total, v_rec.weights, v_rec.sc)::text;
v_s := dp_std.dizhi_allocate_exact(v_rec.total, v_rec.weights, v_rec.sc)::text;
v_t := dp_tle.dizhi_allocate_exact(v_rec.total, v_rec.weights, v_rec.sc)::text;
IF v_r = v_s AND v_r = v_t THEN
    v_ok := v_ok + 1;
ELSE
    v_bad := v_bad + 1;
    INSERT INTO oracle_failures(category, fn_name, case_desc, rust_val, std_val, tle_val)
    VALUES ('oracle', 'dizhi_allocate_exact',
            format('total=%s w=%s sc=%s', v_rec.total, v_rec.weights, v_rec.sc), v_r, v_s, v_t);
END IF;
```

錯誤輸入同樣是行為的一部分。如果 Rust 版拒絕某個參數而可攜版默默接受，使用者換部署環境就會踩雷。所以錯誤案例用動態 SQL 分別執行三路，攔截 `SQLSTATE`，要求三者都必須是 `22023`（invalid_parameter_value）：

```sql
BEGIN EXECUTE format(v_cases[v_i][2], 'dizhi_rust'); v_r := 'NO_ERROR';
EXCEPTION WHEN OTHERS THEN v_r := SQLSTATE; END;
-- dp_std、dp_tle 以相同方式取得 v_s、v_t
IF v_r = '22023' AND v_s = '22023' AND v_t = '22023' THEN
    v_ok := v_ok + 1;
ELSE
    v_bad := v_bad + 1;
END IF;
```

`STRICT` 函式遇到 NULL 參數應直接回傳 NULL。NULL 比對用 `IS NULL` 而不是 `=`，因為 `NULL = NULL` 的結果是 NULL，不是 true：

```sql
EXECUTE format(v_null_stmts[v_i], 'dizhi_rust') INTO v_r;
EXECUTE format(v_null_stmts[v_i], 'dp_std')     INTO v_s;
EXECUTE format(v_null_stmts[v_i], 'dp_tle')     INTO v_t;
IF v_r IS NULL AND v_s IS NULL AND v_t IS NULL THEN
    v_ok := v_ok + 1;
ELSE
    v_bad := v_bad + 1;
END IF;
```

最後腳本把所有類別彙總，並列出失敗明細。帝雉在 PG 19.0 的實際輸出：

```text
 total_vectors | exact_matches | total_mismatches | total_3way_evals
---------------+---------------+------------------+------------------
          1894 |          1894 |                0 |             5682

=== Failures (should be 0 rows) ===
 id | category | fn_name | case_desc | rust_val | std_val | tle_val
----+----------+---------+-----------+----------+---------+---------
(0 rows)
```

## 真實戰績拆解：白鼻心、山羊、帝雉如何把 bug 消滅在發布前

| 編號 | 擴充 | 函式數 | 比對向量 × 路徑 | 求值次數 | 結果 | CI（PG 14–19 × 3 模式） |
|---|---|---:|---|---:|---|---|
| #8 | 白鼻心 `baibixin` × `baibixin_portable` | 15 | 2,551 × 3 | 7,653 | 0 差異 | 18 / 18 綠燈 |
| #9 | 台灣長鬃山羊 `shanyang` × `shanyang_portable` | 16 | 37,212 × 3 | 111,636 | 0 失敗（37,208 筆逐位元一致，4 筆 `bearing_deg` 在 `5.68e-14°` 內） | 18 / 18 綠燈 |
| #10 | 帝雉 `dizhi` × `dizhi_portable` | 16 | 1,894 × 3 | 5,682 | 100% `::text` 逐位元一致，不需任何容差 | 18 / 18 綠燈 |

### 白鼻心：零 `pgcrypto` 的遮罩與雜湊一致性

白鼻心處理台灣在地個資遮罩與確定性假名。難點在 RFC 2104 HMAC-SHA256：Rust 版自己實作 SHA-256 與 HMAC，可攜版則呼叫 PostgreSQL 11 以上內建於核心 `pg_catalog` 的 `sha256(bytea)`，在純 PL/pgSQL 裡完成 `ipad`（`0x36`）與 `opad`（`0x5c`）兩段雜湊，完全不依賴 `pgcrypto`。兩條路徑的底層雜湊來源不同，任何一個位元組的填充或端序處理出錯，假名就會對不上。

PG 19.0 的三方對照共 2,551 個案例，以 Rust 版為基準，同時比對 plain SQL、檔案系統 `CREATE EXTENSION` 與 `pg_tle` 三種可攜版安裝；文字逐字比對，`noise_num` 用 `float8send` 做 IEEE-754 位元級比對，錯誤案例比對 `SQLSTATE`。紀錄顯示三種可攜版目標各自 2,551 / 2,551 通過、0 失敗。

### 山羊：把浮點差異精確量化，而不是含糊帶過

台灣長鬃山羊處理門牌正規化、TWD97 / WGS84 座標轉換與免 PostGIS 的輕量空間運算。其中 `shanyang_bearing_deg` 回傳 `float8` 方位角，底層用到 `atan2` 這類三角函數。

37,212 個案例中，唯一不是逐位元相同的 4 筆全部落在 `shanyang_bearing_deg`，來自 PostgreSQL 與 Rust 底層 `atan2` 實作最後幾個 ULP 的微小差異，紀錄中的最大絕對差是 `5.684341886080802e-14` 度，遠小於事先訂好的 `1e-9` 度容許值。其餘 15 支函式全部逐位元一致。

這裡的方法論重點是：**容差必須事先定義、事後量化**。與其說「浮點本來就會有誤差」，不如把容許值寫進比對腳本，再把實際最大差如實記下來。讀者看到的不是「差不多」，而是「差多少、門檻多少」。

### 帝雉：用零相依 BigUint + BigDec 做到 0 容差

帝雉處理商業分攤、台灣營業稅、階梯費率、攤還與中文大寫金額。金額運算最不能容忍「差不多」，所以帝雉反過來選擇不使用容差：Rust 版內建零外部依賴的 base 2³² `BigUint` 與 `BigDec` 任意精度十進位核心，可攜版則直接使用 PostgreSQL 原生 `numeric`，目標是兩邊的 `::text` 輸出一字不差。

結果是 1,894 個向量、5,682 次求值全部逐位元一致，涵蓋 `dizhi_cagr` 的小數年複合成長率、`dizhi_round_half_even` 的銀行家捨入（160 個向量）、`dizhi_allocate_exact` 最大餘數法的平手分配（160 個向量），以及 `dizhi_tw_amount_upper` 支援到兆級的中文大寫金額（200 個向量）。另外 51 / 51 個錯誤案例三路都回傳 `SQLSTATE 22023`，16 / 16 支函式的 `STRICT` NULL 行為一致，`GENERATED STORED` 與 Expression Index 的 4 筆整合檢查也全部相符。

從山羊到帝雉的差別說明一件事：容差是浮點型別本質帶來的最後手段，能用精確十進位表達的商業運算，就應該追求 0 容差。

## 雙軌並進與純函式契約

### 為什麼同一份規格要維護兩套實作

原生 Rust 版以 `pgrx 0.19.5` 撰寫，適合能自行安裝擴充的自建 PostgreSQL 19 主機。但 Amazon RDS、Aurora、Supabase、AlloyDB 這類託管環境通常不允許安裝自訂的原生擴充。純 PL/pgSQL 可攜版不需編譯、不需外部擴充，可透過 plain SQL、`CREATE EXTENSION` 或 `pg_tle` 安裝，讓託管雲上的使用者和自建主機共用同一套 SQL 介面。雙軌的前提是兩套實作行為完全一致，這正是三路比對存在的理由。

### 用 pg_proc 自動稽核純函式契約

家族的純函式觀念落實成三個屬性：`IMMUTABLE`、`PARALLEL SAFE`、`STRICT`。`IMMUTABLE` 讓函式可以進入 `GENERATED ALWAYS AS (...) STORED` 生成欄位與 Expression Index；`PARALLEL SAFE` 讓它能在平行查詢的工作程序中執行；`STRICT` 則統一 NULL 語意。

這些屬性不靠人工目視檢查，而是直接查系統目錄 `pg_proc`。帝雉的三路腳本在同一顆資料庫裡比對三個 schema 的簽章與屬性：

```sql
SELECT n.nspname AS schema_name,
       count(*) AS fn_count,
       count(*) FILTER (WHERE p.provolatile = 'i') AS immutable_cnt,
       count(*) FILTER (WHERE p.proparallel = 's') AS parallel_safe_cnt,
       count(*) FILTER (WHERE p.proisstrict) AS strict_cnt
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('dizhi_rust', 'dp_std', 'dp_tle')
  AND p.proname LIKE 'dizhi\_%'
GROUP BY n.nspname
ORDER BY n.nspname;
```

```text
 schema_name | fn_count | immutable_cnt | parallel_safe_cnt | strict_cnt
-------------+----------+---------------+-------------------+------------
 dizhi_rust  |       16 |            16 |                16 |         16
 dp_std      |       16 |            16 |                16 |         16
 dp_tle      |       16 |            16 |                16 |         16
```

腳本還會用 `pg_depend` 檢查可攜版函式是否依賴 `pg_catalog` 以外的物件，帝雉與白鼻心的紀錄都是 0 筆外部依賴。每支函式另外固定 `SET search_path = pg_catalog, pg_temp`，避免呼叫者的 `search_path` 影響解析結果。屬性、依賴與搜尋路徑三者都鎖住，純函式才能安全地貼著資料在資料庫記憶體裡運算。

## 跨 6 代版本矩陣 CI 與防爆測試紀律

### PG 14–19 × 3 種安裝模式 = 18 種組合

可攜版的 GitHub Actions 以矩陣跑 PostgreSQL 14、15、16、17、18、19 六個主版本，每個版本是 1 個 job，job 內依序以 plain SQL、檔案系統 `CREATE EXTENSION`、`pg_tle 1.5.3` 三種模式安裝，因此合計 6 × 3 = 18 種組合。每次安裝後執行完整驗證與乾淨解除安裝檢查，白鼻心、山羊、帝雉三號都是 18 / 18 通過。

工作流程設定 `paths-ignore: ['**.md', 'docs/**', 'LICENSE', 'assets/**']`，只改 README、文件或圖片時不會觸發完整測試；同時用 apt `.deb` 快取減少套件下載時間。

### 每支 SQL 測試腳本開頭的兩道保險

```sql
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
```

這兩行不是形式。2026-12-14 曾經有一支沒有防護的遞迴 CTE 把測試機的暫存空間塞滿，資料庫回報 `53100`（disk_full）。之後訂下規則：每一支 SQL 測試腳本開頭都要設定 `statement_timeout` 與 `temp_file_limit`，遞迴查詢必須加上 `CYCLE` 或深度上限。`SET LOCAL` 的效果只在交易內有效，帝雉的三路腳本最後以 `ROLLBACK` 結束，比對過程不在資料庫留下任何物件。

## 結語與全系列連結

從第 1 號到第 10 號，這套方法論可以濃縮成四句話：用純函式契約讓運算貼近資料；用雙軌實作同時照顧自建主機與託管雲；用三路 Test Oracle 差異比對，把兩套實作的任何分歧擋在發布之前；用版本矩陣與防爆設定，讓每次驗證都能安全地重跑。差異比對裡的 Oracle 不是某一家資料庫產品，而是一套可以自動產生標準答案、自動抓出分歧的參考基準。

- [帝雉 dizhi 與 dizhi_portable 0.1.0：精確商業分攤、台灣營業稅與中文大寫金額](/posts/dizhi-pg19-tw-commercial-math-allocation-portable/)
- [台灣長鬃山羊 shanyang 與 shanyang_portable 0.1.0：台灣門牌、TWD97 座標與輕量空間運算](/posts/shanyang-pg19-tw-address-twd97-spatial-portable/)
- [白鼻心 baibixin 與 baibixin_portable 0.1.0：台灣在地個資遮罩與確定性假名](/posts/baibixin-pg19-tw-masking-pseudonym-portable/)
- [台灣野生動物 × PostgreSQL 擴充家族（第 1–10 號）](/projects/)
