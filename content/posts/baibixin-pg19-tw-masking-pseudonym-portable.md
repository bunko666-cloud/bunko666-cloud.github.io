---
title: "白鼻心 baibixin 與可攜版 baibixin_portable 0.1.0：台灣個資原位脫敏、確定性假名與 JSONB 批次遮罩"
date: 2026-12-19T20:20:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "baibixin", "白鼻心", "baibixin_portable", "資料脫敏", "去識別化", "HMAC-SHA256", "JSONB", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 8 號成員白鼻心 baibixin 0.1.0（Rust/pgrx）與純 SQL/PL/pgSQL 可攜版 baibixin_portable 0.1.0 成對發布。全數 15 支 IMMUTABLE PARALLEL SAFE 純函式涵蓋台灣在地個資遮罩、RFC 2104 HMAC-SHA256 確定性假名、日期與數值泛化、確定性加噪及 JSONB 規則驅動批次脫敏；可攜版零 pgcrypto 依賴，通過 PG 19.0 三方對照 2,551/2,551 × 3 零差異驗證與 PG 14–19 全矩陣 18 種組合 CI 測試。"
cover:
  image: "/images/baibixin-hero.png"
  alt: "白鼻心 baibixin 與可攜版 baibixin_portable：PostgreSQL 台灣個資原位脫敏與確定性假名"
---

<p align="center">
  <img src="/images/baibixin-logo.png" alt="白鼻心 baibixin Logo" width="200" />
</p>

企業在做測試環境建置、資料分析、跨部門報表或客服查詢時，經常面臨同一個兩難：正式庫裡有大量姓名、手機、地址、統一編號、卡號與 JSONB 紀錄，把原始資料直接匯給分析端或測試環境會有個資法合規風險；但如果先透過 ETL 把上百萬筆資料序列化搬出資料庫、在應用層跑完遮罩再寫回新表，不僅多出一層網路傳輸與記憶體開銷，而且不同系統各自寫一套遮罩規則，往往連「複姓該遮哪個字」或「跨表 JOIN 怎麼對起來」都不一致。

台灣野生動物 PostgreSQL 擴充家族迎來第 8 號成員——**白鼻心（`baibixin`）0.1.0**，這次直接以「原生 Rust 版 + 純 SQL 可攜版」成對發布：

- **原生 Rust 版 [bunko666-cloud/baibixin](https://github.com/bunko666-cloud/baibixin)（`v0.1.0`）**：以 Rust 與 `pgrx 0.19.5` 撰寫，針對 PostgreSQL 19 自建主機提供原生速度與零外部加密套件依賴。
- **純 SQL / PL/pgSQL 可攜版 [bunko666-cloud/baibixin_portable](https://github.com/bunko666-cloud/baibixin_portable)（`v0.1.0`）**：不需編譯、不需 superuser、不依賴 `pgcrypto`，支援 PostgreSQL 14–19 的 plain SQL、`CREATE EXTENSION` 與 `pg_tle` 三種安裝方式，專為 Amazon RDS、Aurora、GCP Cloud SQL、Azure、Supabase 等託管環境設計。

兩套實作共享 100% 相同的 15 支公開函式名稱、參數簽章、預設值、錯誤碼（`22023`）與語意。

## 核心哲學：純函式運算貼近資料

整個台灣野生動物 PostgreSQL 擴充家族（從雲豹、石虎、台灣黑熊、台灣藍鵲、台灣梅花鹿、穿山甲、櫻花鉤吻鮭到白鼻心）都貫徹同一個工程原則：**以函數式純函式觀念（`IMMUTABLE` + `PARALLEL SAFE`），讓運算直接在 PostgreSQL 記憶體中貼近資料執行，不必把大量資料序列化搬出資料庫算完再搬回來**。

把這套哲學套在個資脫敏上，會帶來三個直接好處：

1. **原位脫敏不落地**：直接在 `VIEW`、物化檢視或 `COPY TO` 查詢中套用遮罩與假名化，原始欄位留在受控資料表裡，下游查詢只看到已去識別化的輸出。
2. **可平行化與可快取**：全部 15 支公開函式在 `pg_proc` 中皆標記為 `provolatile = 'i'`（`IMMUTABLE`）與 `proparallel = 's'`（`PARALLEL SAFE`），查詢最佳化器可以安心啟用 Parallel Scan，也能穩定建立運算式索引或快取結果。
3. **不產生任何有效身分證號**：本套件定位為合規去識別化與格式遮罩工具，刻意不提供「產生可通過檢核碼的假身分證號」功能；跨表 `JOIN` 與 `GROUP BY` 一律由 `baibixin_pseudonym` 的確定性 HMAC-SHA256 假名完成。

## 三層架構、15 支純函式完整清單

以下範例皆使用明確的合成測試資料。

### 第一層：台灣在地與通用個資格式遮罩（10 支）

| # | 函式簽章 | 合成輸入範例 | 輸出結果 |
|---:|---|---|---|
| 1 | `baibixin_mask_tw_id(val text)` | `'A100000000'` | `A1******00` |
| 2 | `baibixin_mask_tw_name(val text)` | `'張小明'` / `'歐陽修'` / `'范姜志明'` / `'John Smith'` | `張○明` / `歐陽○` / `范姜○明` / `J*** S****` |
| 3 | `baibixin_mask_tw_phone(val text)` | `'0912-345-678'` / `'+886-912-345-678'` / `'02-2345-6789'` | `0912-***-678` / `+886-912-***-678` / `02-****-6789` |
| 4 | `baibixin_mask_tw_address(val text, keep_level text DEFAULT 'district')` | `'台北市大安區忠孝東路四段100號'` | `台北市***`（city）/ `台北市大安區***`（district）/ `台北市大安區忠孝東路四段***`（road） |
| 5 | `baibixin_mask_email(val text)` | `'someone@example.com'` | `so***@example.com` |
| 6 | `baibixin_mask_card(val text)` | `'4111-1111-1111-1234'` | `4111-****-****-1234` |
| 7 | `baibixin_mask_bank_account(val text)` | `'004-1234-5678-9012'` | `004-****-****-9012` |
| 8 | `baibixin_mask_tw_plate(val text)` | `'ABC-1234'` | `AB*-**34` |
| 9 | `baibixin_mask_tw_carrier(val text)` | `'/AB12+CD'` | `/AB***CD` |
| 10 | `baibixin_mask_tw_tax_id(val text)` | `'12345678'` | `12****78` |

在細節處理上，這 10 支函式針對台灣實務資料做了幾項關鍵考量：

- **42 個台灣常見複姓與冠夫姓**：支援歐陽、司徒、諸葛、范姜、張簡、陳林等複姓；遇到「複姓 + 單字名」（如 `歐陽修`）會正確遮罩最後一字為 `歐陽○`，避免把名字整個露出來。
- **保留原始分隔符與全形數字字形**：台灣電話常見全形數字、`+886` 國碼與 `#` 分機，遮罩時保留原格式結構與分機資訊，不破壞前端排版。
- **銀行代碼前綴判別**：`baibixin_mask_bank_account` 要求以 3 碼數字加 `-` 開頭且至少有 2 個 `-` 才視為銀行代碼保留，避免把一般 2 段式短帳號誤認為銀行代碼。

### 第二層：確定性去識別化、泛化與加噪（4 支）

| # | 函式簽章 | 說明與合成範例 |
|---:|---|---|
| 11 | `baibixin_pseudonym(val text, secret_key text, prefix text DEFAULT 'PSEUDO_')` | 以 RFC 2104 HMAC-SHA256 產生 16 碼十六進位假名，同值同金鑰必得同結果，支援跨表 `JOIN`；空金鑰回傳 SQLSTATE `22023` |
| 12 | `baibixin_generalize_date(val date, granularity text DEFAULT 'month')` | 依 `month` / `quarter` / `year` / `decade` 泛化至該區間起始日，`±infinity` 原樣保留 |
| 13 | `baibixin_generalize_num(val float8, bucket_size float8)` | 左閉右開區間分桶：`baibixin_generalize_num(65432, 10000)` → `[60000,70000)` |
| 14 | `baibixin_noise_num(val float8, scale float8, secret_key text, record_id text)` | 由 HMAC-SHA256 推導兩個均勻亂數合成 `[-1, +1]` 三角分布並乘上 `scale`，同一 `record_id` 永遠得到相同擾動量，查詢可重現且滿足 `IMMUTABLE` |

### 第三層：JSONB 規則驅動批次脫敏（1 支）

| # | 函式簽章 | 說明 |
|---:|---|---|
| 15 | `baibixin_mask_jsonb(doc jsonb, rules jsonb, secret_key text DEFAULT NULL)` | 規則即資料（Rule-as-Data）：遞迴走訪任意層數（上限 100 層）的 JSONB 物件與陣列，命中 `rules` 鍵名時套用對應遮罩、假名、分桶或 `redact`（整段換成 `"***"`） |

`baibixin_mask_jsonb` 是唯一非 `STRICT` 的函式，因為不需要 `pseudonym` 規則時可以省略 `secret_key` 或傳入 `NULL`；其餘 14 支皆為 `STRICT`。若傳入未知規則名稱、`rules` 不是 JSON 物件、或使用 `pseudonym` 規則卻未提供金鑰，一律拋出 `22023`（`invalid_parameter_value`），寧可中止也不靜默洩漏原值。

## 五分鐘複製即跑的實戰範例

```sql
-- 1. 單欄脫敏與確定性假名
SELECT
  baibixin_mask_tw_name('范姜志明')                                       AS masked_name,
  baibixin_mask_tw_phone('0912-345-678')                                  AS masked_phone,
  baibixin_mask_tw_address('台北市大安區忠孝東路四段100號', 'district')    AS masked_addr,
  baibixin_pseudonym('SYNTH-0001', 'demo-key')                            AS pseudo_id,
  baibixin_generalize_num(65432, 10000)                                   AS salary_band;

-- 2. JSONB 規則驅動批次脫敏（含巢狀物件與陣列）
SELECT baibixin_mask_jsonb(
  '{
    "customer": {
      "code": "SYNTH-0001",
      "name": "歐陽修",
      "phone": "0912-345-678",
      "address": "台北市大安區忠孝東路四段100號"
    },
    "salary": 65432,
    "contacts": [
      {"name": "張小明", "email": "someone@example.com"}
    ]
  }'::jsonb,
  '{
    "code": "pseudonym",
    "name": "tw_name",
    "phone": "tw_phone",
    "address": "tw_address:district",
    "email": "email",
    "salary": "generalize_num:10000"
  }'::jsonb,
  'demo-key'
);
```

## 零 `pgcrypto` 依賴的 RFC 2104 HMAC-SHA256

在設計 `baibixin` 與 `baibixin_portable` 時，我們特別要求兩邊都不能引入額外相依套件：

- **Rust 版 `baibixin`**：以純 Rust 實作標準 SHA-256（NIST 向量驗證）與 RFC 2104 HMAC-SHA256（RFC 4231 Case 1、2、3、6 標準向量驗證），不引入外部 crypto crate，輸出與 PostgreSQL `pgcrypto` 的 `encode(hmac(val, key, 'sha256'), 'hex')` 前 16 碼完全一致。
- **可攜版 `baibixin_portable`**：直接呼叫 PostgreSQL 11 以上內建於核心 `pg_catalog` 的 `pg_catalog.sha256(bytea)`，在純 PL/pgSQL 裡完成 RFC 2104 的 `ipad`（`0x36`）與 `opad`（`0x5c`）兩段雜湊。這讓 `baibixin_portable` 在未安裝或無法啟用 `pgcrypto` 的環境裡依然可以完整運作。

## 三方對照實測抓出的 8 類微妙邊界差異

為了確保純 SQL / PL/pgSQL 可攜版不是「差不多一樣」，而是跟 Rust 原生版在所有邊界案例上 **100% 一致**，我們在 PostgreSQL 19.0 建立了一套 **2,551 個對照案例** 的三方比對腳本（同時比對 Rust `baibixin`、plain SQL、filesystem extension 與 `pg_tle`；文字逐字比對、`noise_num` 用 `float8send` 做 IEEE-754 位元級比對、錯誤案例比對 SQLSTATE）。

在跑這 2,551 個邊界案例的過程中，系統抓出 8 類 PostgreSQL 與 Rust 之間的底層語意差異，並全部在 `baibixin_portable` 中精準對齊：

1. **C.UTF-8 Locale 下的正規式字元類**：在 C.UTF-8 資料庫裡，PostgreSQL 正規式 `[0-9]` 與 `[A-Z]` 會一併匹配全形數字與全形字母；可攜版改用明確的 ASCII 碼位範圍判斷，避免與 Rust `is_ascii_digit()` 行為分歧。
2. **全形數字的 fallback 位置計算**：銀行帳號與 8 碼統編的 fallback 邏輯需與 Rust 的半形／全形數字位置計算對齊。
3. **Unicode 大小寫展開**：PostgreSQL 內建 `upper()` 不會展開 `ß`（`SS`）等 102 個字元，`lower()` 也不會展開 `U+0130`；可攜版補齊對應映射，與 Rust `to_uppercase()` / `to_lowercase()` 一致。
4. **浮點數轉文字的最短往返表示**：PostgreSQL `float8::text` 與 Rust `Display` 在最短表示等距時的四捨五入取捨不同；可攜版直接依 IEEE-754 位元精確計算最短往返十進位表示。
5. **JSONB 數值文字正規化**：Rust 經由 `serde_json` 讀寫 JSONB 時會將 `1.50` 重新格式化為 `1.5`；可攜版重現相同格式化規則。
6. **極大 JSONB 數值範圍檢查**：針對 `DBL_MAX` 完整十進位這類極端 JSONB 數值，可攜版同步檢查並回傳與 Rust 相同的 SQLSTATE `XX000`。
7. **浮點除法下溢保護**：PostgreSQL 浮點除法下溢會直接拋錯，而 Rust 會回傳次正規數或 `0`；`baibixin_generalize_num` 以精確運算補齊保護。
8. **極端日期與西元 0 年**：PostgreSQL `date + interval` 會先轉成 `timestamp` 而在極端年份溢位，且曆法不存在西元 0 年；可攜版改用 `make_date` 並對西元 0 年統一回傳 `22023`。

修正完上述 8 類差異後，最終三方對照結果為：

- **plain SQL**：2,551 / 2,551 通過，0 差異
- **filesystem `CREATE EXTENSION`**：2,551 / 2,551 通過，0 差異
- **`pg_tle`**：2,551 / 2,551 通過，0 差異

## PostgreSQL 14–19 全矩陣 CI 驗證結果

兩個專案皆已透過 GitHub Actions 完成自動化驗證：

- **Rust 原生版 `baibixin` v0.1.0**：以 PostgreSQL 19 開發標頭編譯執行 `cargo test --lib`（15 / 15 單元測試全過，含 NIST SHA-256 與 RFC 4231 HMAC-SHA256 標準向量），本機 PG 19.0 `tests/verify.sql` 119 / 119 全過。
- **可攜版 `baibixin_portable` v0.1.0**：在 GitHub Actions 上針對 **PostgreSQL 14、15、16、17、18、19** 六個主版本，逐一實測 **plain SQL、filesystem `CREATE EXTENSION`、`pg_tle` 1.5.3** 三種安裝與完整解除安裝（共 18 種組合），全部 18 / 18 通過，且在零 `pgcrypto` 環境下完成驗證。

## 相關連結

- Rust 原生版（PostgreSQL 19）：[github.com/bunko666-cloud/baibixin](https://github.com/bunko666-cloud/baibixin)（Release [v0.1.0](https://github.com/bunko666-cloud/baibixin/releases/tag/v0.1.0)）
- 純 SQL / PL/pgSQL 可攜版（PostgreSQL 14–19 + `pg_tle`）：[github.com/bunko666-cloud/baibixin_portable](https://github.com/bunko666-cloud/baibixin_portable)（Release [v0.1.0](https://github.com/bunko666-cloud/baibixin_portable/releases/tag/v0.1.0)）
- 台灣野生動物 PostgreSQL 擴充全系列總覽：[開源與作品](/projects/)
