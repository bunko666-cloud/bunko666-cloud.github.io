---
title: "帝雉 dizhi 與可攜版 dizhi_portable 0.1.0：精確商業分攤、台灣營業稅、累進階梯費率、等額本息攤還與中文大寫金額"
date: 2026-12-19T22:55:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "dizhi", "帝雉", "dizhi_portable", "商業分攤", "營業稅", "累進費率", "等額本息", "NPV", "CAGR", "中文大寫金額", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 10 號成員帝雉 dizhi 0.1.0（Rust/pgrx，零浮點誤差 BigUint+BigDec 核心）與純 SQL/PL/pgSQL 可攜版 dizhi_portable 0.1.0 成對發布。全數 16 支 IMMUTABLE STRICT PARALLEL SAFE 純函式涵蓋最大餘數法精確分攤、銀行家捨入、台灣 5% 營業稅拆算與外加、累進階梯費率、等額本息攤還、NPV/CAGR、台灣中文大寫金額、對帳差異與按日比例計費；通過 PG 19.0 三路對照 1,894 × 3 = 5,682 次 100% 位元一致驗證與 PG 14–19 全矩陣 18 種組合 CI 測試。"
cover:
  image: "/images/dizhi-hero.png"
  alt: "帝雉 dizhi 與可攜版 dizhi_portable：PostgreSQL 精確商業分攤、台灣營業稅、累進費率與中文大寫金額"
---

![帝雉 dizhi Logo](/images/dizhi-logo.png)

在台灣做電商結帳分帳、SaaS 訂閱按日計費、ERP 進銷項營業稅拆算、平台累進抽成或分期貸款試算時，帳務系統裡最常冒出來的不是高深演算法問題，而是一連串「少 1 元、多 1 分」的尾差與口徑分歧：把 1,000 元按 `1:2:3` 分給三個門市或折抵三件商品，逐項四捨五入完加總變成 999 或 1,001；含稅發票拆出未稅額與 5% 營業稅，應用層用 `float` 算完跟會計總帳差了 1 元；階梯手續費、等額本息末期調平、支票與三聯式發票的中文大寫金額，在前端、後端微服務與報表排程裡各自寫了一套略微不同的版本，每到月底關帳就得花半天人工對帳。

台灣野生動物 PostgreSQL 擴充家族迎來第 10 號成員——以千元鈔背面守護神鳥命名的**帝雉（`dizhi`，*Syrmaticus mikado*）0.1.0**，延續成對發布傳統，一次推出原生 Rust 版與純 SQL 可攜版：

- **原生 Rust 版 [bunko666-cloud/dizhi](https://github.com/bunko666-cloud/dizhi)（[`v0.1.0`](https://github.com/bunko666-cloud/dizhi/releases/tag/v0.1.0)）**：以 Rust 與 `pgrx 0.19.5` 撰寫，內建零外部依賴的 base 2³² `BigUint` + `BigDec` 任意精度十進位核心，完全杜絕 IEEE-754 浮點誤差，針對 PostgreSQL 19 自建主機提供原生執行效能。
- **純 SQL / PL/pgSQL 可攜版 [bunko666-cloud/dizhi_portable](https://github.com/bunko666-cloud/dizhi_portable)（[`v0.1.0`](https://github.com/bunko666-cloud/dizhi_portable/releases/tag/v0.1.0)）**：不需編譯、不需任何外部擴充、免 superuser（plain SQL／`pg_tle` 模式），支援 PostgreSQL 14–19 的 plain SQL、`CREATE EXTENSION` 與 `pg_tle` 三種安裝方式，可直接部署於 Amazon RDS、Aurora、Google Cloud SQL、AlloyDB、Azure Database for PostgreSQL、Supabase 與 Neon 等託管環境。

兩套實作共享 100% 相同的 16 支公開函式名稱、參數簽章、預設值、`IMMUTABLE STRICT PARALLEL SAFE` 屬性、JSONB 鍵名與 `SQLSTATE 22023` 錯誤契約。

## 核心哲學：讓精確帳務運算在 PostgreSQL 記憶體內貼近資料執行

台灣野生動物 PostgreSQL 擴充家族走過雲豹、石虎、台灣黑熊、台灣藍鵲、台灣梅花鹿、穿山甲、櫻花鉤吻鮭、白鼻心與台灣長鬃山羊，來到第 10 號成員帝雉，始終維持同一條主軸：**以函數式純函式觀念（`IMMUTABLE`、`PARALLEL SAFE`、`STRICT`），讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化搬出去給應用層算完再寫回來**。

放在商業財務與帳務系統裡，這套原則帶來三個實戰價值：

1. **全公司單一帳務口徑**：不論是訂單系統、結算排程、BI 報表還是稽核查詢，只要呼叫同一組 SQL 純函式，分攤尾差規則、稅額四捨五入、末期餘額歸零與中文大寫補零永遠一致，徹底消除「後端算一套、報表算另一套」的對帳黑洞。
2. **原生支援 Generated Column、Expression Index 與 Parallel Query**：全部 16 支函式在 `pg_proc` 中皆為 `provolatile = 'i'`（`IMMUTABLE`）、`proparallel = 's'`（`PARALLEL SAFE`）與 `proisstrict = true`（`STRICT`）。你可以直接把含稅發票的營業稅額與中文大寫金額宣告為 `GENERATED ALWAYS AS (...) STORED` 生成欄位，或在未稅金額、大寫字串上建立運算式索引，並由最佳化器安全啟用平行查詢。
3. **零浮點漂移（Zero-Float `BigUint` + `BigDec`）**：原生版不借道 `f64` 近似，而是直接在記憶體裡用任意精度十進位處理加減乘除、最大餘數排序、階梯累進與等額本息逐期扣減；可攜版則全數建構於 PostgreSQL 原生任意精度 `numeric` 之上，兩邊在三路比對中達成 100% `::text` 位元一致。

## 四大分組、16 支純函式完整規格

### Group A：精確商業分攤與捨入（4 支）

| # | 函式簽章 | 驗證輸入範例 | PG 19.0 實測輸出 |
|---:|---|---|---|
| 1 | `dizhi_allocate_exact(total numeric, weights numeric[], scale int DEFAULT 0) -> numeric[]` | `(1000, ARRAY[1,2,3], 0)` | `{167,333,500}` |
| 2 | `dizhi_allocate_equal(total numeric, parts int, scale int DEFAULT 0) -> numeric[]` | `(100, 3, 2)` | `{33.34,33.33,33.33}` |
| 3 | `dizhi_round_half_even(val numeric, scale int DEFAULT 0) -> numeric` | `(2.5)` / `(3.5)` / `(-2.5)` | `2` / `4` / `-2` |
| 4 | `dizhi_round_tw_tax(val numeric) -> bigint` | `(2.5)` / `(-2.5)` / `(2.49999999)` | `3` / `-3` / `2` |

`dizhi_allocate_exact` 採用最大餘數法（Hamilton / Largest Remainder Method），確保分攤後的每一項加總恆等於原始 `total`（包含負數退款分攤，例如 `dizhi_allocate_exact(-100, ARRAY[1,1,1], 0)` 回傳 `{-34,-33,-33}`），且在 `scale` 0 至 6 之間精確控制最小貨幣單位。

### Group B：台灣營業稅與累進階梯費率（4 支）

| # | 函式簽章 | 驗證輸入範例 | PG 19.0 實測輸出 |
|---:|---|---|---|
| 5 | `dizhi_tw_vat_split(gross_amount numeric, tax_rate numeric DEFAULT 0.05) -> jsonb` | `(1050)` | `{"net": 1000, "tax": 50, "rate": 0.05, "gross": 1050}` |
| 6 | `dizhi_tw_vat_add(net_amount numeric, tax_rate numeric DEFAULT 0.05) -> jsonb` | `(100)` | `{"net": 100, "tax": 5, "rate": 0.05, "gross": 105}` |
| 7 | `dizhi_tiered_fee(amount numeric, brackets numeric[], rates numeric[]) -> numeric` | `(3000, ARRAY[1000,5000], ARRAY[0.01,0.02,0.03])` | `50.000000` |
| 8 | `dizhi_effective_rate(amount numeric, brackets numeric[], rates numeric[]) -> numeric` | `(3000, ARRAY[1000,5000], ARRAY[0.01,0.02,0.03])` | `0.016667` |

營業稅拆算遵守台灣實務規則：稅額採元位四捨五入（`dizhi_round_tw_tax`），並強制保持 `gross = net + tax` 帳面平衡。累進階梯費率則將 `brackets` 切點與 `rates` 費率直接以陣列傳入，適用於電商平台成交手續費、業務階梯獎金與累進稅率計算。

### Group C：分期攤還與投資現值報酬（5 支）

| # | 函式簽章 | 驗證輸入範例 | PG 19.0 實測輸出 |
|---:|---|---|---|
| 9 | `dizhi_pmt(principal numeric, annual_rate numeric, periods int, scale int DEFAULT 0) -> numeric` | `(1000000, 0.024, 12, 0)` | `84421` |
| 10 | `dizhi_amortize_summary(principal numeric, annual_rate numeric, periods int, scale int DEFAULT 0) -> jsonb` | `(1000000, 0.024, 12, 0)` | `{"pmt": 84421, "periods": 12, "last_payment": 84415, "total_payment": 1013046, "total_interest": 13046}` |
| 11 | `dizhi_amortize_period(principal numeric, annual_rate numeric, periods int, target_period int, scale int DEFAULT 0) -> jsonb` | `(1000000, 0.024, 12, 12, 0)` | 末期 `remaining_balance = 0`，自動尾差調平 |
| 12 | `dizhi_npv(rate numeric, cashflows numeric[]) -> numeric` | `(0.10, ARRAY[-1000, 500, 600, 300])` | `175.807663` |
| 13 | `dizhi_cagr(begin_val numeric, end_val numeric, years numeric) -> numeric` | `(100, 121, 2)` / `(100, 200, 2.5)` | `0.100000` / `0.319508` |

在等額本息攤還中，`dizhi_amortize_summary` 與 `dizhi_amortize_period` 會逐期精確扣減本金並在最後一期自動吸收累積捨入尾差（例如上例第 1 至 11 期每期 84,421 元，第 12 期自動調為 84,415 元，使各期本金加總恆等於本金 1,000,000 元、剩餘本金精確歸零）。

### Group D：台灣中文大寫金額、對帳與按日計費（3 支）

| # | 函式簽章 | 驗證輸入範例 | PG 19.0 實測輸出 |
|---:|---|---|---|
| 14 | `dizhi_tw_amount_upper(amount bigint) -> text` | `(1234500)` / `(1050)` / `(0)` | `'壹佰貳拾參萬肆仟伍佰元整'` / `'壹仟零伍拾元整'` / `'零元整'` |
| 15 | `dizhi_reconcile_diff(expected numeric, actual numeric, tolerance numeric DEFAULT 0) -> jsonb` | `(100.00, 100.01, 0.01)` | `status = 'MATCH'`、`within_tolerance = true` |
| 16 | `dizhi_prorate_days(amount numeric, used_days int, total_days int, scale int DEFAULT 0) -> numeric` | `(1000, 10, 30, 2)` | `333.33` |

## PostgreSQL 19.0 實測：Generated Column 與 Expression Index

以下為實際在 PostgreSQL 19.0 執行並通過驗證的整合範例，直接把台灣 5% 營業稅稅額與支票中文大寫金額宣告為資料表的 `GENERATED ALWAYS AS (...) STORED` 生成欄位，並建立運算式索引：

```sql
CREATE TABLE invoices (
  id serial PRIMARY KEY,
  gross_amount bigint NOT NULL,
  vat_tax bigint GENERATED ALWAYS AS ((dizhi_tw_vat_split(gross_amount)->>'tax')::bigint) STORED,
  upper_text text GENERATED ALWAYS AS (dizhi_tw_amount_upper(gross_amount)) STORED
);

CREATE INDEX idx_invoices_upper ON invoices (dizhi_tw_amount_upper(gross_amount));
CREATE INDEX idx_invoices_vat_net ON invoices (((dizhi_tw_vat_split(gross_amount)->>'net')::bigint));

INSERT INTO invoices (gross_amount) VALUES (1050), (10500), (123456), (9999999);

SELECT id, gross_amount, vat_tax, upper_text FROM invoices ORDER BY id;
```

實測輸出：

```text
 id | gross_amount | vat_tax |           upper_text
----+--------------+---------+--------------------------------
  1 |         1050 |      50 | 壹仟零伍拾元整
  2 |        10500 |     500 | 壹萬零伍佰元整
  3 |       123456 |    5879 | 壹拾貳萬參仟肆佰伍拾陸元整
  4 |      9999999 |  476190 | 玖佰玖拾玖萬玖仟玖佰玖拾玖元整
```

## 三路 Oracle 驗證：1,894 × 3 = 5,682 次 100% 位元一致

為了確保原生 Rust 版與可攜版在各種極端金額、小數位數、負數、邊界切點與錯誤輸入下完全一致，我們在同一個 PostgreSQL 19.0 + `pg_tle 1.5.3` 實例中同時載入三條路徑：

1. **Rust 原生擴充 `dizhi 0.1.0`**（schema `dizhi_rust`）
2. **檔案系統 `CREATE EXTENSION dizhi_portable 0.1.0`**（schema `dp_std`）
3. **`pg_tle 1.5.3` 託管擴充 `dizhi_portable 0.1.0`**（schema `dp_tle`）

執行三路對照測試（`tests/oracle_3way.sql`），將三者輸出轉為 `::text` 逐字比對：

| 測試類別 | 函式 / 項目 | 測試向量數 | 三路完全一致 | 差異數 |
|---|---|---:|---:|---:|
| Catalog 屬性 | `pg_proc` 16 支全 `IMMUTABLE STRICT PARALLEL SAFE` | 3 | 3 | 0 |
| Group A | `dizhi_allocate_exact` / `equal` / `round_half_even` / `round_tw_tax` | 540 | 540 | 0 |
| Group B | `dizhi_tw_vat_split` / `add` / `tiered_fee` / `effective_rate` | 460 | 460 | 0 |
| Group C | `dizhi_pmt` / `amortize_summary` / `period` / `npv` / `cagr` | 440 | 440 | 0 |
| Group D | `dizhi_tw_amount_upper` / `reconcile_diff` / `prorate_days` | 380 | 380 | 0 |
| 錯誤契約 | `SQLSTATE 22023` 不合法參數一致拋錯 | 51 | 51 | 0 |
| NULL 契約 | 全 16 支 `STRICT` NULL 輸入回傳 NULL | 16 | 16 | 0 |
| PG 整合特性 | `GENERATED STORED` 與 Expression Index | 4 | 4 | 0 |
| **合計** | **全量三路對照（共 5,682 次求值）** | **1,894** | **1,894** | **0** |

此外，原生版通過 Rust 單元測試 17 / 17 與 PG 19.0 整合測試 171 / 171（0 失敗）；可攜版則在 GitHub Actions 上針對 **PostgreSQL 14、15、16、17、18、19** 六個主版本 × 三種安裝模式（plain SQL、`CREATE EXTENSION`、`pg_tle 1.5.3`）共 **18 種組合**全數綠燈通過，包含每次安裝後的 171 項驗證與乾淨解除安裝檢查。

## 專案連結與下載

- **原生 Rust 版（PostgreSQL 19）**：[bunko666-cloud/dizhi](https://github.com/bunko666-cloud/dizhi) · [Release `v0.1.0`](https://github.com/bunko666-cloud/dizhi/releases/tag/v0.1.0)
- **純 SQL / PL/pgSQL 可攜版（PostgreSQL 14–19，支援 `pg_tle`）**：[bunko666-cloud/dizhi_portable](https://github.com/bunko666-cloud/dizhi_portable) · [Release `v0.1.0`](https://github.com/bunko666-cloud/dizhi_portable/releases/tag/v0.1.0)
- **開源與作品總覽**：[台灣野生動物 × PostgreSQL 擴充家族（第 1–10 號）](/projects/)
