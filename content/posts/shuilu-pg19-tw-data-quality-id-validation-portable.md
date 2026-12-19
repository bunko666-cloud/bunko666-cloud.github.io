---
title: "台灣水鹿 shuilu 與可攜版 shuilu_portable 0.1.0：台灣官方證號、2023 新制統編、發票載具、條碼、NCC 電話正規化與宣告式資料品質閘門"
date: 2026-12-20T07:10:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shuilu", "台灣水鹿", "shuilu_portable", "資料品質", "統一編號", "身分證字號", "居留證", "電子發票", "手機條碼", "GTIN", "Luhn", "E.164", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 12 號成員台灣水鹿 shuilu 0.1.0（Rust/pgrx 0.19.5）與純 SQL/PL/pgSQL 可攜版 shuilu_portable 0.1.0 成對發布。全數 16 支 IMMUTABLE STRICT PARALLEL SAFE 純函式可直接進入 CHECK 約束、GENERATED ALWAYS AS (...) STORED 與 Expression Index，涵蓋台灣身分證、新舊居留證、財政部 2023 新制模 5 與第 7 碼為 7 統編對照、統一發票字軌與手機條碼／愛心碼／自然人憑證、Luhn／GTIN 國際條碼、12 個 NCC 區碼市話與手機 E.164 正規化、Email 語法與拼字建議、文字潔淨度以及宣告式 JSONB 資料品質閘門與加權分數；通過 PG 19.0 + pg_tle 1.5.3 真三路 Test Oracle 1,536 × 3 = 4,608 次 100% 位元一致驗證與 PG 14–19 全矩陣 18 種組合 CI 測試。"
cover:
  image: "/images/shuilu-hero.png"
  alt: "台灣水鹿 shuilu 與可攜版 shuilu_portable：PostgreSQL 台灣官方證號、2023 新制統編與宣告式資料品質閘門"
---

![台灣水鹿 shuilu Logo](/images/shuilu-logo.png)

在台灣建置電商結帳、ERP 客戶主檔、CRM 會員註冊、電子發票開立或資料倉儲 Staging 入庫流程時，最容易在深夜對帳與報稅前夕引爆地雷的，往往不是複雜的分散式架構，而是最表層的「資料品質」：前台表單收進了少一碼的舊式身分證、2023 年 4 月財政部改採模 5 規則後新核發的統一編號被舊系統的模 10 邏輯擋在門外、電子發票手機條碼混進小寫字母或空白、客戶備註夾帶零寬空白（U+200B）與全形英數導致 `JOIN` 永遠對不上，或是電話欄位同時存在 `+886 912-345-678`、`+8860912345678`、`(02) 2345-6789 轉 123` 與 `0836-22345 ext. 9` 等十多種寫法。

許多團隊的標準做法，是把資料先原封不動倒進資料庫，再由 Python、Go、Java 或 Node.js 批次把整張主檔 `SELECT` 拉到應用層逐筆檢核、清洗、算分後再寫回資料庫。這種作法除了在百萬列資料表上帶來龐大的網路往返與序列化成本，更致命的是「驗證規則散落各處」：API 閘道寫一套、批次 ETL 寫一套、後台人工修資料時卻完全繞過檢核，最後資料庫裡依然堆滿不合法的統編與殘缺載具。

台灣野生動物 PostgreSQL 擴充家族迎來第 12 號成員——以台灣體型最大原生鹿科動物命名的**台灣水鹿（`shuilu`，*Rusa unicolor swinhoei*）**，同步成對發布原生 Rust / `pgrx 0.19.5` 擴充 [`shuilu 0.1.0`](https://github.com/bunko666-cloud/shuilu) 與純 SQL / PL/pgSQL + `pg_tle` 可攜版 [`shuilu_portable 0.1.0`](https://github.com/bunko666-cloud/shuilu_portable)。

## 核心哲學：以純函式讓資料品質閘門在 PostgreSQL 記憶體內貼近資料執行

台灣野生動物 PostgreSQL 擴充家族的核心設計哲學始終一致：**將確定性計算收斂為 `IMMUTABLE` + `PARALLEL SAFE` + `STRICT` 純函式，直接在 PostgreSQL 記憶體內貼近資料執行，不必為了檢核與正規化把大批資料搬出資料庫到應用層。**

當每一支驗證、正規化與品質閘門函式都嚴格遵守純函式契約時，PostgreSQL 原生引擎的四大能力就會自動打開：

1. **寫入即守門（`CHECK` 約束）**：不合法的身分證號、居留證或 2023 新制統編在 `INSERT`／`UPDATE` 瞬間即觸發 `check_violation`，不論資料來自 API、批次匯入還是 DBA 臨時修正都無從繞過。
2. **實體化正規化欄位（`GENERATED ALWAYS AS (...) STORED`）**：原始輸入原樣保留以利稽核，同時由引擎自動維護正規化後的 E.164 電話或潔淨化備註，查詢端直接讀取而不必重複計算。
3. **表達式索引（Expression Index）**：對 `(shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10')` 這類衍生屬性直接建立 B-Tree 索引，快速鎖定 2023 新制核發統編或特定資料品質異常列。
4. **平行查詢（Parallel Query）**：對數百萬筆歷史主檔執行全表資料品質掃描與加權計分時，查詢規劃器可直接調度多個 Parallel Worker 分攤計算。

在 PostgreSQL 19.0 實測的系統目錄 `pg_proc` 驗證結果中，`shuilu 0.1.0` 與 `shuilu_portable 0.1.0`（standalone 與 `pg_tle`）全部 16 支公開函式皆達到 `16/16` `IMMUTABLE`、`PARALLEL SAFE`、`STRICT`，且可攜版具有 **0 個非 `pg_catalog` 外部依賴**。

## 16 支公開函式架構總覽

### A. 台灣官方證號與統一編號（5 支）

| 函式簽章 | 回傳型別 | 說明 |
|---|---|---|
| `shuilu_tw_national_id_valid(val text)` | `boolean` | 台灣國民身分證字號格式與加權檢核（自動去除前後空白並轉大寫） |
| `shuilu_tw_national_id_parse(val text)` | `jsonb` | 解析身分證號，回傳正規化字串、26 縣市代碼與名稱（含歷史縣市碼）、性別與失敗原因 |
| `shuilu_tw_arc_valid(val text)` | `boolean` | 台灣外來人口統一證號／居留證檢核（支援 2021 新制第 2 碼 `8`／`9` 與舊制 `A`–`D`） |
| `shuilu_tw_ubn_valid(val text)` | `boolean` | 台灣營利事業統一編號檢核（採財政部 2023 年 4 月新制模 5 與第 7 碼為 7 特例） |
| `shuilu_tw_ubn_check(val text)` | `jsonb` | 新舊制統編詳細對照（`valid_2023_mod5`、`valid_legacy_mod10`、`seventh_digit_rule_used`、`checksum`） |

### B. 發票、雲端載具與國際條碼（6 支）

| 函式簽章 | 回傳型別 | 說明 |
|---|---|---|
| `shuilu_tw_invoice_valid(val text)` | `boolean` | 統一發票號碼格式檢核（2 碼英文字軌 + 8 碼數字，容許單一連字號） |
| `shuilu_tw_mobile_barcode_valid(val text)` | `boolean` | 電子發票手機條碼檢核（嚴格大寫：`/` 開頭加 7 碼大寫英數或 `.`、`-`、`+`） |
| `shuilu_tw_donate_code_valid(val text)` | `boolean` | 社福團體愛心碼／捐贈碼檢核（3 至 7 碼純數字） |
| `shuilu_tw_natural_person_cert_valid(val text)` | `boolean` | 自然人憑證條碼檢核（嚴格大寫：2 碼英文字母 + 14 碼數字） |
| `shuilu_luhn_valid(val text)` | `boolean` | ISO/IEC 7812 Luhn 模 10 檢核（支援連字號與空白分隔之卡號／識別碼） |
| `shuilu_gtin_valid(val text)` | `boolean` | GS1 GTIN 條碼檢核（涵蓋 EAN-8、UPC-A 12 碼、EAN-13、GTIN-14） |

### C. 電話、Email、文字潔淨度與宣告式品質閘門（5 支）

| 函式簽章 | 回傳型別 | 說明 |
|---|---|---|
| `shuilu_tw_phone_normalize(val text)` | `jsonb` | 台灣行動電話與全 12 個 NCC 市話區碼（含 `082` 金門、`0836` 馬祖）正規化為 E.164 與分機解析 |
| `shuilu_email_check(val text)` | `jsonb` | Email 語法檢核、小寫正規化、常見網域拼字建議（如 `gmial.com` → `gmail.com`）與免洗信箱偵測 |
| `shuilu_text_hygiene(val text)` | `jsonb` | 全形英數轉半形、移除不可見零寬字元與控制字元、空白正規化並回報 4 類問題清單 |
| `shuilu_jsonb_gate(doc jsonb, rules jsonb)` | `jsonb` | 宣告式 JSONB 資料品質閘門，支援型別、必填、CJK 字元長度、數值範圍、列舉與內建驗證器 |
| `shuilu_record_dq_score(checks jsonb)` | `numeric` | 單筆紀錄加權資料品質分數計算（回傳精確兩位小數 `0.00` 至 `100.00`） |

## PostgreSQL 19.0 實戰查詢範例

以下範例皆對應通過 PostgreSQL 19.0 實測驗證套件（`tests/verify.sql`）與三路 Test Oracle（`tests/oracle_3way.sql`）的真實行為。

### 1. 身分證解析（含 26 個現行與歷史縣市碼）與新舊居留證

```sql
SELECT shuilu_tw_national_id_parse(' a123456789 ');
-- valid = true, normalized = 'A123456789', area_code = 'A', area_name = '臺北市', gender = 'male', reason = null

SELECT shuilu_tw_national_id_parse('Y200000001');
-- valid = false, area_name = '陽明山管理局', gender = 'female', reason = 'invalid_checksum'

SELECT shuilu_tw_arc_valid('A800000005') AS arc_2021_new,
       shuilu_tw_arc_valid('AC00000003') AS arc_legacy;
-- true, true
```

### 2. 財政部 2023 新制統編（模 5 與第 7 碼為 7 特例）新舊制對照

2023 年 4 月財政部將統一編號邏輯檢核除數由 10 調整為 5，以擴充可用配號空間。透過 `shuilu_tw_ubn_check` 可以一眼辨識該統編屬於新制模 5 專用配號，以及是否觸發第 7 碼為 7 的特例規則：

```sql
-- 2023 新制模 5 合法、舊制模 10 不合法（checksum = 35）
SELECT shuilu_tw_ubn_check('04595252');
-- valid = true, valid_2023_mod5 = true, valid_legacy_mod10 = false, seventh_digit_rule_used = false, checksum = 35

-- 第 7 碼為 7 特例：原始乘積和 34，觸發減 1 後為 33（另計分枝可整除 5）
SELECT shuilu_tw_ubn_check('10458579');
-- valid = true, valid_2023_mod5 = true, valid_legacy_mod10 = false, seventh_digit_rule_used = true, checksum = 34
```

### 3. NCC 市話與行動電話 E.164 正規化與分機解析

```sql
SELECT shuilu_tw_phone_normalize('+886 912-345-678');
-- valid = true, kind = 'mobile', e164 = '+886912345678', display = '0912-345-678', area_code = null

SELECT shuilu_tw_phone_normalize('(02) 2345-6789 轉 123');
-- valid = true, kind = 'landline', area_code = '02', e164 = '+886223456789', display = '02-2345-6789', extension = '123'

SELECT shuilu_tw_phone_normalize('0836-22345 ext. 9');
-- valid = true, kind = 'landline', area_code = '0836', extension = '9'
```

### 4. Email 語法檢核、拼字建議與文字潔淨度

```sql
SELECT shuilu_email_check('alice@gmial.com')->>'suggested_domain' AS suggestion,
       (shuilu_email_check('bob@mailinator.com')->>'is_disposable')::boolean AS disposable;
-- suggestion = 'gmail.com', disposable = true

SELECT shuilu_text_hygiene(E'  \u200BＡＢＣ　１２３\x07  \nline2  ');
-- clean = false
-- cleaned = E'ABC 123 \nline2'
-- issues = ["control_chars","extra_whitespace","fullwidth_ascii","invisible_chars"]
-- removed_count = 2
```

### 5. 宣告式 JSONB 資料品質閘門與加權計分

```sql
SELECT shuilu_jsonb_gate(
    '{"z_field": "", "a_num": 1.0, "m_age": 12}'::jsonb,
    '{
        "z_field": {"required": true},
        "a_num": {"type": "integer", "in": [1, 2, 3]},
        "m_age": {"type": "integer", "min": 18}
    }'::jsonb
);
-- valid = false, checked_fields = 3, passed_fields = 1, error_count = 2, score = 33.33
-- errors 依欄位名稱確定性排序：先 m_age，後 z_field

SELECT shuilu_record_dq_score(
    '[{"passed": true, "weight": 2.5}, {"passed": false, "weight": 1.5}]'::jsonb
);
-- 62.50
```

### 6. DDL 整合實戰：`CHECK` + `GENERATED STORED` + Expression Index

```sql
CREATE TABLE shuilu_customers (
    id serial PRIMARY KEY,
    national_id text NOT NULL CHECK (shuilu_tw_national_id_valid(national_id)),
    ubn text NOT NULL CHECK (shuilu_tw_ubn_valid(ubn)),
    phone_raw text NOT NULL,
    phone_e164 text GENERATED ALWAYS AS (shuilu_tw_phone_normalize(phone_raw)->>'e164') STORED,
    raw_note text NOT NULL,
    clean_note text GENERATED ALWAYS AS (shuilu_text_hygiene(raw_note)->>'cleaned') STORED
);

CREATE INDEX idx_shuilu_customers_ubn_2023
    ON shuilu_customers ((shuilu_tw_ubn_check(ubn)->>'valid_legacy_mod10'));

INSERT INTO shuilu_customers (national_id, ubn, phone_raw, raw_note)
VALUES
    ('a123456789', '22099131', '+886 912-345-678', E'  \u200BＴＳＭＣ  '),
    ('F200000008', '04595252', '(02) 2345-6789 轉 88', 'Clean Note');

-- 寫入即完成正規化：phone_e164 = '+886912345678'，clean_note = 'TSMC'
-- 透過 Expression Index 查出 2023 新制專用統編：1 筆（04595252）
-- 若寫入非法統編 04595253，立即由 CHECK 約束以 check_violation 攔截
```

## PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 驗證（1,536 × 3 = 4,608 次 0 誤差）

為了確保原生 Rust 擴充與純 SQL / PL/pgSQL 可攜版在邊界輸入、錯誤碼與系統目錄屬性上毫無分歧，我們在同一顆 PostgreSQL 19.0 實例（載入 `shared_preload_libraries = pg_tle`）上，將 **1,536 組測試向量**同時送入三套獨立安裝實作比對（總計 **4,608 次求值**）：

- **Way 1**：原生 Rust / `pgrx 0.19.5` 擴充（`shuilu 0.1.0`）
- **Way 2**：純 PL/pgSQL standalone 安裝（`sql/shuilu_portable--0.1.0.sql`）
- **Way 3**：`pg_tle 1.5.3` 託管擴充安裝（`sql/shuilu_portable_pgtle.sql`）

| 檢核類別 | 向量數 | 三路求值總次數 | 驗證結果 |
|---|---:|---:|---|
| 16 支公開函式正常值與邊界（`::text` 位元比對） | 1,486 | 4,458 | **100% 位元一致（0 差異）** |
| `SQLSTATE '22023'` 錯誤碼一致性（`jsonb_gate` 14 + `dq_score` 11） | 25 | 75 | **25 / 25 一致** |
| `STRICT` NULL 傳播一致性（全 16 函式／17 呼叫） | 17 | 51 | **17 / 17 一致** |
| `CHECK` + `GENERATED ALWAYS AS (...) STORED` + Expression Index | 5 | 15 | **5 / 5 一致** |
| `pg_proc` 目錄屬性（`IMMUTABLE` / `PARALLEL SAFE` / `STRICT`） | 3 | 9 | **16/16 × 3 schema 一致** |
| **合計** | **1,536** | **4,608** | **1,536 / 1,536 通過，0 失敗** |

此外，`shuilu_portable 0.1.0` 在 GitHub Actions 上涵蓋 **PostgreSQL 14、15、16、17、18、19 × 3 種安裝模式（Plain SQL、檔案系統 `CREATE EXTENSION`、`pg_tle 1.5.3`）= 18 種組合**全數通過安裝、31 組功能斷言與完整解除安裝驗證；原生 `shuilu 0.1.0` 亦通過 Rust 單元測試（8/8）與 PG 19.0 整合驗證（31 組核心斷言 + E1–E3 DDL 整合）。

## 專案與發版連結

- **原生 Rust / pgrx 擴充**：[bunko666-cloud/shuilu](https://github.com/bunko666-cloud/shuilu) · [Release `v0.1.0`](https://github.com/bunko666-cloud/shuilu/releases/tag/v0.1.0)
- **純 SQL / PL/pgSQL + `pg_tle` 可攜版**：[bunko666-cloud/shuilu_portable](https://github.com/bunko666-cloud/shuilu_portable) · [Release `v0.1.0`](https://github.com/bunko666-cloud/shuilu_portable/releases/tag/v0.1.0)
- **開源與作品總覽**：[台灣野生動物 PostgreSQL 擴充家族（第 1 至 12 號成員）](/projects/)
