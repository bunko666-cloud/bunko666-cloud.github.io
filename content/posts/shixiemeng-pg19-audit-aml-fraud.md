---
title: "台灣食蟹獴 shixiemeng 0.2.0：第 32 號台灣野生動物擴充，在 PostgreSQL 19 記憶體內完成內部稽核、反洗錢規則閘門與企業舞弊偵測引擎"
date: 2026-12-22T15:20:00+08:00
lastmod: 2026-12-29T20:40:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "內部稽核", "反洗錢", "AML", "舞弊偵測", "Benford", "台灣食蟹獴", "shixiemeng", "台灣飛鼠", "台灣藍腹鷴", "台灣狐蝠"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 32 號純 Rust 擴充套件台灣食蟹獴（shixiemeng 0.2.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 sxm_* 純函式與整數分（cents）守恆運算，在 PostgreSQL 19 記憶體內直接執行班佛定律一二位數檢定、重複付款與拆單規避簽核偵測、發票連號斷層掃描、整數與貼近門檻異常、外顯行事曆非上班過帳、關係人循環交易、供應商與員工帳戶撞庫、異常會計分錄、付款暴衝流速、決定性 AML 規則閘門、可解釋綜合舞弊風險評分與決定性稽核抽樣。"
cover:
  image: "/images/shixiemeng/shixiemeng-hero.jpg"
  alt: "台灣食蟹獴 shixiemeng：PostgreSQL 19 純 Rust 內部稽核、反洗錢與企業舞弊偵測引擎"
---

台灣野生動物 PostgreSQL 19 擴充套件家族來到 **第 32 號成員（系列累計 32 隻台灣野生動物擴充、716 支函式）**。當企業財務中台的成本分攤、預算差異（第 18 號**黃喉貂 `huanghoudiao`**）、集團合併（第 19 號**水獺 `shuita`**）、後量子防竄改簽章（第 20 號**台灣狐蝠 `hufu`**）、資金池與多邊淨額結算（第 26 號**台灣飛鼠 `feishu`**）、信用風險與 IFRS 9 預期信用損失（第 28 號**台灣藍腹鷴 `lanfuxian`**）、跨境關稅與移轉訂價（第 29 號**台灣白海豚 `baihaitun`**）、採購決標與專案實獲值（第 30 號**台灣山椒魚 `shanjiaoyu`**）以及營收商業定價與 IFRS 15 收益認列（第 31 號**五色鳥 `wuseniao`**）陸續串接成形後，最後一道防線——**內部稽核、反洗錢（AML）與企業舞弊偵測**——正式由 **台灣食蟹獴（`shixiemeng`）0.2.0** 補齊。

**台灣食蟹獴（`shixiemeng`）** 取名自台灣溪畔敏銳的保育類動物食蟹獴（*Herpestes urva formosanus*），善於沿著清澈溪流翻檢石縫、辨識藏匿在混濁表象底下的細微異動。與傳統把數百萬筆總帳分錄與付款流水序列化匯出至外部 Python 或 BI 腳本再逐筆掃描的做法不同，`shixiemeng` 貫徹台灣野生動物系列的函數式純函式核心精神：**讓鑑識與稽核運算直接貼近 PostgreSQL 19 記憶體內的資料列執行**，避免大量資料跨網路搬運與外掛腳本版本飄移。

![台灣食蟹獴 shixiemeng Logo](/images/shixiemeng/shixiemeng-logo.png)

## 三層純 Rust 架構與零 OpenSSL 驗證

全案沿用成熟的三層純 Rust 工作區設計，不依賴外部網路、作業系統時區或 OpenSSL：

- **`shixiemeng-core`**：純 Rust 稽核與舞弊鑑識核心。凡涉及金額之欄位一律採整數分（`i64`，累計使用 `i128` 防溢位），避開浮點誤差；非上班時間與假日過帳檢查由呼叫端顯式傳入布林行事曆旗標（`is_weekend`、`is_holiday`、`is_after_hours`），絕不讀取環境時區；抽樣模組內建決定性 SplitMix64 偽亂數產生器，相同 `seed` 在任何節點與 CLI 皆產出完全一致的抽樣清單。
- **`shixiemeng-pg`**（`pgrx 0.19.5`，`shixiemeng.so` **3.79 MiB / 3,976,768 bytes**）：導出 15 支全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `sxm_*` 純函式；凡空陣列、負金額、非法門檻、非法權重或未支援抽樣方法，一律拋出 PostgreSQL 標準 SQLSTATE `22023`（`ERRCODE_INVALID_PARAMETER_VALUE`）。
- **`shixiemeng-cli`**（獨立執行檔 `shixiemeng` **1.42 MiB / 1,489,496 bytes**）：與 PostgreSQL 19 共享同一顆 `shixiemeng-core`，經自動化測試比對 15 支函式 JSON 輸出達到 **15 / 15 位元一致（`ALL_PARITY_OK: 15/15`）**；兩支產物經 `ldd` 檢核僅相依 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，確認 **0 OpenSSL**。

## 15 支 `sxm_*` 內部稽核、反洗錢與舞弊偵測函式

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 班佛檢定 | `sxm_benford_d1(amounts_cents_json) → jsonb` | 班佛定律第一位數分布、卡方檢定（df=8）與 Nigrini MAD 符合度分級 |
| 2 | 班佛檢定 | `sxm_benford_d2(amounts_cents_json) → jsonb` | 班佛定律第二位數分布（df=9）、最大 z 分數位數與 MAD 符合度 |
| 3 | 班佛檢定 | `sxm_benford_d12(amounts_cents_json, top_n) → jsonb` | 班佛前兩位數（10–99，df=89）異常尖峰排序與前 N 名標記 |
| 4 | 付款與發票 | `sxm_duplicate_payment(payments_json, date_window_days, amount_tol_cents) → jsonb` | 完全重複、同發票異金額與日期／容差視窗內近似重複付款風險評分 |
| 5 | 付款與發票 | `sxm_structuring_detect(payments_json, approval_threshold_cents, window_days, min_split_count) → jsonb` | 針對簽核門檻的滑動視窗拆單（Structuring）與貼近門檻群聚偵測 |
| 6 | 付款與發票 | `sxm_invoice_sequence_scan(invoice_numbers_json, max_gap_list) → jsonb` | 連號發票缺號區間、重複號碼、亂序筆數與完整性比率掃描 |
| 7 | 付款與發票 | `sxm_round_threshold_flags(amounts_cents_json, threshold_cents, near_band_bps, round_unit_cents) → jsonb` | 整數金額、十倍整數與低於門檻基點帶（Just-Below-Threshold）異常旗標 |
| 8 | 付款與發票 | `sxm_offhours_posting(postings_json) → jsonb` | 依外顯週末／假日／非營業時間與手動過帳旗標計算異常曝險（零環境時區依賴） |
| 9 | 關係與分錄 | `sxm_related_party_risk(transfers_json, entities_json) → jsonb` | 關係人交易占比、高風險司法管轄區曝險與二跳／三跳循環交易環路偵測 |
| 10 | 關係與分錄 | `sxm_vendor_employee_collision(vendors_json, employees_json) → jsonb` | 供應商與員工銀行帳號、正規化地址與電話撞庫比對與嚴重度分級 |
| 11 | 關係與分錄 | `sxm_journal_anomaly(entries_json, allowed_pairs_json, late_reversal_days) → jsonb` | 異常借貸科目配對、逾期迴轉分錄與空白摘要手動分錄掃描 |
| 12 | 關係與分錄 | `sxm_payment_velocity(payments_json, window_days, burst_count_limit, burst_amount_limit_cents) → jsonb` | 依交易對手計算滑動視窗筆數與金額暴衝倍率與流速風險評分 |
| 13 | AML 與稽核 | `sxm_aml_rule_gate(profile_json, rules_json) → jsonb` | 決定性 AML 規則閘門，輸出可疑交易旗標（STR）、嚴重度與原因代碼（屬決定性規則引擎，非監理法規認證） |
| 14 | AML 與稽核 | `sxm_composite_fraud_score(signals_json, weights_json) → jsonb` | 加權綜合舞弊風險評分（0–100）、風險等級、首要驅動因子與各維度貢獻拆解 |
| 15 | AML 與稽核 | `sxm_audit_sample(population_json, sample_size, method, seed) → jsonb` | 依固定隨機種子產出決定性貨幣單位抽樣（`mus`）或風險加權抽樣（`risk_weighted`） |

需要特別說明：`sxm_aml_rule_gate` 定位為**決定性規則引擎（`deterministic_rule_engine_not_regulatory_certification`）**，負責將門檻、拆單、流速、關係人與高風險管轄區條件轉為可重現、可稽核的 `str_flag` 與 `reason_codes`，協助內部稽核與法遵團隊做初篩與舉證，本身不構成金融監理機構的合規認證。

## PostgreSQL 19.0 4-Worker 並行加速實測（Parallel Seq Scan）

由於 15 支函式全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 執行計畫器可直接啟動 4 顆背景 Worker 平行掃描大表，把班佛檢定、拆單偵測與綜合風險計算分散到多核心同步完成。本機 PostgreSQL 19.0 實測三組高負載查詢（全數經 `EXPLAIN (ANALYZE, BUFFERS)` 確認 `Workers Planned: 4`、`Workers Launched: 4` 與 `Parallel Seq Scan`）：

![台灣食蟹獴 shixiemeng 4-Worker 並行加速實測](/images/shixiemeng/shixiemeng-4worker-bench.png)

| 測試函式 | 資料量 | 1 Worker (ms) | 4 Workers (ms) | 實測加速倍率 | 執行計畫驗證 |
|---|---:|---:|---:|---:|---|
| `sxm_benford_d1` | 50,000 筆 | 1,218.189 | 256.606 | **4.75×** | `Workers Launched: 4` / `Parallel Seq Scan` |
| `sxm_structuring_detect` | 50,000 筆 | 314.906 | 75.689 | **4.16×** | `Workers Launched: 4` / `Parallel Seq Scan` |
| `sxm_composite_fraud_score` | 20,000 筆 | 354.048 | 90.833 | **3.90×** | `Workers Launched: 4` / `Parallel Seq Scan` |

## 單一 SQL CTE 串聯四擴充：從財資淨額結算到後量子稽核封存

為了驗證跨擴充在 PostgreSQL 19.0 記憶體內的零拷貝協作能力，我們以單一 SQL CTE 實測串聯 **`feishu`（#26 台灣飛鼠）× `shixiemeng`（#32 台灣食蟹獴）× `lanfuxian`（#28 台灣藍腹鷴）× `hufu`（#20 台灣狐蝠）**（註：本機 PG 19.0 環境未安裝 `baibixin`，故以已安裝的財資管理擴充 `feishu` 作為上游付款淨額來源）：

![四擴充單一 SQL CTE 稽核與反洗錢閉環架構](/images/shixiemeng/shixiemeng-cte-architecture.png)

1. **`feishu`（#26 財資淨額結算）**：`fs_intercompany_netting` 彙總五筆跨公司美元付款（折合總額 **TWD 13,600,000**），壓縮後淨額僅 **TWD 224,000**（淨額壓縮率 **98.352941%**、守恆殘差 **0**）。極高壓縮率在財資帳上雖然平帳，卻同時指向潛在三方循環資金流。
2. **`shixiemeng`（#32 內部稽核與 AML）**：在同一查詢中直接針對該組付款跑出多維度鑑識：
   - `sxm_structuring_detect` 偵測到連續三日三筆貼近 USD 50,000 門檻的拆單（合計 **14,500,000 cents**，風險分 **100.0**）；
   - `sxm_related_party_risk` 抓出 1 組三方循環環路（`TW-HQ → KY-HOLD → SG-TRD → TW-HQ`，循環量 **13,800,000 cents**）；
   - `sxm_vendor_employee_collision` 比對出供應商與內部員工銀行帳號及地址撞庫（風險分 **75.0**）；
   - `sxm_aml_rule_gate` 觸發 6 條規則（`AML_CUMULATIVE_LIMIT`、`AML_STRUCTURING`、`AML_VELOCITY_BURST`、`AML_CIRCULAR_RELATED_PARTY`、`AML_HIGH_RISK_JURISDICTION`、`AML_ROUND_CASH_PATTERN`），輸出 `str_flag = true`、嚴重度 **CRITICAL**；
   - `sxm_composite_fraud_score` 產出綜合風險分 **67.7489**（**HIGH**，首要驅動因子 `structuring_score`）。
3. **`lanfuxian`（#28 信用風險與 IFRS 9）**：因 `str_flag = true`，同一條 SQL 立即將該交易對手信用分期升為 **Stage 2**，並由 `lfx_ecl_loan` 核算存續期間預期信用損失 **TWD 451,782.4766**。
4. **`hufu`（#20 後量子加密與不可否認簽章）**：最後以 `hfu_chain_link` 將稽核結果接上防竄改雜湊鏈（`80861fb5947c54e1ee121f2b4c647424f43bf0361b41eb739bb8ad0195d48095`），再以 `hfu_sign` 與 `hfu_verify` 完成 ML-DSA 後量子簽章與驗簽（`hufu_pqc_verified = true`）。

## 驗證紀錄與開源下載

- **GitHub 儲存庫**：[bunko666-cloud/shixiemeng](https://github.com/bunko666-cloud/shixiemeng)（MIT 授權）
- **0.2.0 變更**：0.2.0 起，JSON 參數裡出現不認得的鍵會以 SQLSTATE 22023 報錯，訊息指出鍵名和可用的鍵；0.1.0 會默默忽略。從 0.1.0 升級：先換上 0.2.0 的檔案，再執行 ALTER EXTENSION shixiemeng UPDATE TO '0.2.0';（沒有 SQL 物件變更）。
- **Release v0.2.0**：[shixiemeng v0.2.0](https://github.com/bunko666-cloud/shixiemeng/releases/tag/v0.2.0)（提供 Linux x86_64 PostgreSQL 19 擴充壓縮包、獨立 CLI 執行檔與 SHA-256 校驗檔共 4 件資產）
- **完整實測紀錄**：見儲存庫 `docs/pg19_verification_log.txt` 與 `docs/cte_4ext_output.json`（15/15 屬性檢核、8/8 SQLSTATE `22023`、15/15 PG 與 CLI 位元一致、6/6 `cargo test` 零警告通過）。
