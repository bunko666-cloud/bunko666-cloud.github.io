---
title: "五色鳥 wuseniao 0.1.0：第 31 號台灣野生動物擴充，在 PostgreSQL 19 記憶體內完成商業定價、IFRS 15 收益認列與訂閱制 SaaS 單位經濟引擎"
date: 2026-12-22T14:50:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "IFRS 15", "ASC 606", "商業定價", "SaaS", "MRR", "NRR", "LTV", "CAC", "五色鳥", "wuseniao", "黃喉貂", "台灣藍腹鷴", "水獺"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 31 號純 Rust 擴充套件五色鳥（wuseniao 0.1.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 wsn_* 純函式與 i128 定點運算，在 PostgreSQL 19 記憶體內直接執行多階梯定價、組合套裝分攤、促銷衝突仲裁、IFRS 15 五步驟合約評估、SSP 單獨售價分攤、遞延收入排程、合約資產與負債滾動、變動對價約束、返利追補調整、跨月營收切帳，以及 MRR/ARR 瀑布、NRR/GRR、LTV、CAC 回收期與同期群留存分析。"
cover:
  image: "/images/wuseniao/wuseniao-hero.jpg"
  alt: "五色鳥 wuseniao：PostgreSQL 19 純 Rust 商業定價、IFRS 15 收益認列與 SaaS 單位經濟引擎"
---

台灣野生動物 PostgreSQL 19 擴充套件家族邁入 **第 31 號成員（系列累計 31 隻台灣野生動物擴充、701 支函式）**。在成本分攤、預算編列與差異（第 18 號**黃喉貂 `huanghoudiao`**）、集團合併與外幣換算（第 19 號**水獺 `shuita`**）、資金池與淨額結算（第 27 號**飛鼠 `feishu`**）、信用風險與 IFRS 9（第 28 號**台灣藍腹鷴 `lanfuxian`**）、跨境關稅與移轉訂價（第 29 號**白海豚 `baihaitun`**）以及採購決標與專案實獲值（第 30 號**台灣山椒魚 `shanjiaoyu`**）相繼到位後，企業財務中台最核心的一塊拼圖——**營收側的商業定價、IFRS 15 / ASC 606 收益認列與訂閱制 SaaS 單位經濟**——正式由 **五色鳥（`wuseniao`）0.1.0** 補齊。

**五色鳥（`wuseniao`）** 取名自台灣特有種五色鳥（*Psilopogon nuchalis*），羽色分明涵蓋翠綠、湛藍、明黃、朱紅與墨黑五色，正如 IFRS 15 收益認列五步驟模型（辨認合約、辨認履約義務、決定交易價格、分攤交易價格、於滿足履約義務時認列收入）環環相扣、界線分明。全案採三層純 Rust 工作區架構：

- **`wuseniao-core`**：純 Rust 零外部數學庫實作；所有金額一律採用 `i128` 定點分（cents）與基點（bps）半數遠離零四捨五入，並內建**最大餘數法（Largest-Remainder / Hamilton Method）整數分配置器**，保證 SSP 分攤、組合定價、遞延收入攤銷與跨月切帳之各期加總與總額分毫不差（0 尾差）。
- **`wuseniao-pg`**（`pgrx 0.19.5`，`wuseniao.so` **3.73 MiB / 3,915,912 bytes**）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `wsn_*` 純函式；凡數量非正、階梯不連續、促銷種類非法、機率加總不等於 10,000 bps、起訖日顛倒或同時傳入正值合約資產與負債等不合法輸入，一律拋出 PostgreSQL 標準 SQLSTATE `22023`（`ERRCODE_INVALID_PARAMETER_VALUE`）。
- **`wuseniao-cli`**（獨立執行檔 `wuseniao` **1.39 MiB / 1,460,536 bytes**）：與 PostgreSQL 19 共享同一顆 `wuseniao-core`，經自動化比對 15 支函式輸出達到 **15 / 15 位元一致（`PARITY_OK: 15/15`）**；兩支產物經 `ldd` 驗證僅連結 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![五色鳥 wuseniao Logo](/images/wuseniao/wuseniao-logo.png)

## 15 支 `wsn_*` 純函式總覽

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 商業定價 | `wsn_tier_price(quantity, tiers_json, mode) → jsonb` | 多階梯／用量定價（`graduated`、`volume`、`stairstep`），回傳總額、有效單價、邊際單價與各級距明細 |
| 2 | 商業定價 | `wsn_bundle_allocate(bundle_price_cents, items_json) → jsonb` | 組合與套裝價格依牌價比例分攤，最大餘數法零尾差配置與混合折扣率 |
| 3 | 商業定價 | `wsn_promo_resolve(base_price_cents, promos_json) → jsonb` | 促銷規則衝突決定性仲裁（優先權、可否疊加、互斥群組、最低消費與折扣上限） |
| 4 | IFRS 15 | `wsn_ifrs15_assess(contract_json) → jsonb` | IFRS 15 五步驟合約評估摘要（IFRS 15.9 五要件檢核、履約義務統計、交易價格與認列資格判定） |
| 5 | IFRS 15 | `wsn_ssp_allocate(transaction_price_cents, obligations_json) → jsonb` | IFRS 15.73–76 單獨售價（SSP）交易價格分攤（`observable`／`adjusted_market`／`cost_plus`／`residual`） |
| 6 | IFRS 15 | `wsn_rev_schedule(allocated_cents, periods, pattern, recognition_period, weights_json) → jsonb` | 遞延收入與認列排程：隨時間（`straight_line`／`usage_weighted`／`cost_to_cost`）或某一時點（`point_in_time`） |
| 7 | IFRS 15 | `wsn_contract_balance(opening_asset_cents, opening_liability_cents, recognized_rev_cents, billed_cents, cash_collected_cents) → jsonb` | IFRS 15.105–109 合約資產／合約負債淨額滾動與應收帳款淨變動 |
| 8 | IFRS 15 | `wsn_var_consideration(scenarios_json, method, constraint_prob_bps) → jsonb` | IFRS 15.50–58 變動對價估計（期望值／最可能金額）與高度很有可能不致重大迴轉之約束上限 |
| 9 | IFRS 15 | `wsn_rebate_trueup(ytd_billed_cents, ytd_recognized_cents, prior_rebate_accrual_cents, rebate_tiers_json) → jsonb` | 追溯性銷量返利累計追補調整（IFRS 15.87–88）與退款負債核算 |
| 10 | IFRS 15 | `wsn_rev_cutoff(amount_cents, start_date, end_date) → jsonb` | 跨月服務期間營收切帳（精確格里曆含閏年天數比例、零尾差分配至各 `YYYY-MM` 月份） |
| 11 | SaaS 經濟 | `wsn_mrr_waterfall(prev_mrr_json, curr_mrr_json, reactivated_ids_json) → jsonb` | MRR／ARR 變動瀑布（新增、回流、擴張、收縮、流失、淨新增與 Quick Ratio） |
| 12 | SaaS 經濟 | `wsn_nrr_grr(beginning_mrr_cents, expansion_mrr_cents, contraction_mrr_cents, churn_mrr_cents) → jsonb` | 淨營收留存率（NRR）、總營收留存率（GRR）、淨美元流失率與 12 個月複利年化 NRR |
| 13 | SaaS 經濟 | `wsn_customer_ltv(arpa_monthly_cents, gross_margin_bps, monthly_churn_bps, discount_rate_annual_bps) → jsonb` | 客戶終身價值（簡單 LTV 與折現 DCF LTV）與預期留存月數 |
| 14 | SaaS 經濟 | `wsn_cac_payback(sales_marketing_cents, new_customers, arpa_monthly_cents, gross_margin_bps, monthly_churn_bps) → jsonb` | 獲客成本（CAC）、毛利回收期（月）、LTV／CAC 比率與健康分級 |
| 15 | SaaS 經濟 | `wsn_cohort_retention(cohort_mrr_json) → jsonb` | 同期群（Cohort）客戶留存率、營收留存率、各期流失率、累計營收與隱含留存期數 |

## PostgreSQL 19.0 4-Worker 並行加速實測（Parallel Seq Scan）

由於 15 支函式全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 查詢最佳化器可直接把大表定價、IFRS 15 分攤與訂閱制瀑布下推至 4 顆背景 Worker 同步計算。在本機 PostgreSQL 19.0 實測三組高負載場景（皆經 `EXPLAIN (ANALYZE)` 確認 `Workers Launched: 4` 與 `Parallel Seq Scan`）：

![五色鳥 wuseniao 4-Worker 並行加速實測](/images/wuseniao/wuseniao-4worker-bench.png)

| 測試函式 | 資料量 | 1 Worker (ms) | 4 Workers (ms) | 實測加速倍率 | 執行計畫驗證 |
|---|---:|---:|---:|---:|---|
| `wsn_tier_price` | 50,000 筆階梯定價 | 393.917 | 87.664 | **4.49×** | `Parallel Seq Scan`（4 Workers Launched） |
| `wsn_ssp_allocate` | 50,000 筆 IFRS 15 分攤 | 506.582 | 120.587 | **4.20×** | `Parallel Seq Scan`（4 Workers Launched） |
| `wsn_mrr_waterfall` | 20,000 筆訂閱制瀑布 | 173.687 | 42.631 | **4.07×** | `Parallel Seq Scan`（4 Workers Launched） |

在 4-Worker 並行下，50,000 筆三級距階梯報價僅需 **87.66 ms**，50,000 筆三履約義務 IFRS 15 SSP 分攤僅需 **120.59 ms**，20,000 筆跨期客戶訂閱制 MRR 瀑布計算也只花了 **42.63 ms**。

## 單一 SQL CTE 四擴充即時閉環實測（`wuseniao #31 × huanghoudiao #18 × lanfuxian #28 × shuita #19`）

為驗證營收認列與既有企業財務擴充的無縫銜接，我們在 PostgreSQL 19.0 上以**單一 SQL `WITH` CTE** 串聯四個擴充套件（因本機 PG 19.0 未安裝 `meihualu`，改以已安裝且與應收帳款減損直接相連的 `lanfuxian #28` 銜接 IFRS 9 預期信用損失）：

![四擴充單一 SQL CTE 營收會計閉環](/images/wuseniao/wuseniao-cte-architecture.png)

1. **五色鳥 `wuseniao #31`（定價與 IFRS 15 認列）**：
   - 250 席企業版階梯報價（`wsn_tier_price`）：毛報價 **2,625,000 分**（USD 26,250.00／季）。
   - 促銷仲裁（`wsn_promo_resolve`）：採 `best_non_stackable` 策略由 `PARTNER15`（15%）勝出，淨報價 **2,231,250 分**（USD 22,312.50／季）。
   - 變動對價約束（`wsn_var_consideration`）：期望值 187,500 分受 80% 不致重大迴轉門檻約束為 **150,000 分**（USD 1,500.00）。
   - 年度交易價格 **9,075,000 分**（USD 90,750.00），經 `wsn_ssp_allocate`（總 SSP 12,000,000 分、折扣 2,438 bps）零尾差分攤為：`SAAS` **6,806,250 分**、`IMPL` **1,361,250 分**、`SUP` **907,500 分**（三項加總精確等於 9,075,000 分）。
   - 經 `wsn_rev_schedule` 與 `wsn_contract_balance` 計算：Q1 認列收入 **3,289,689 分**（USD 32,896.89）、期末合約負債（遞延收入）**5,785,311 分**（USD 57,853.11）、期末應收帳款 **2,268,750 分**（USD 22,687.50）；同時 `wsn_nrr_grr` 給出 **NRR 112.9412%** 與 **GRR 93.5294%**。
2. **黃喉貂 `huanghoudiao #18`（`hhd_variance_pvm` 預算差異分析）**：
   - Q1 預算 USD 38,500.00 對比實際認列 USD 32,896.89，總差異 **-5,603.11 USD**，拆解為量差 **+5,250.00 USD**、價差 **-9,550.7368 USD**、交互差 **-1,302.3732 USD**，殘差 **0.0**。
3. **台灣藍腹鷴 `lanfuxian #28`（`lfx_ar_aging_ecl` IFRS 9 應收帳款減損）**：
   - 針對 Q1 期末應收帳款 USD 22,687.50（70% 屬 0–30 天 1.2%、30% 屬 31–60 天 4.5%），計算預期信用損失備抵 **496.8563 USD**（加權覆蓋率 **2.19%**），得應收帳款淨額 **USD 22,190.64**。
4. **水獺 `shuita #19`（`sht_translate_ias21` IAS 21 外幣換算）**：
   - 以損益平均匯率 32.10 與資產負債期末匯率 32.45 換算為新台幣集團報表金額：`4100-REV` 營收 **TWD 1,055,990.17**、`2200-DEFERRED` 遞延收入 **TWD 1,877,333.42**、`1120-AR-NET` 應收帳款淨額 **TWD 720,086.27**。

## 驗證摘要與開源連結

- **單元測試與編譯**：`RUSTFLAGS="-D warnings" cargo test -p wuseniao-core -p wuseniao-cli` 全數通過、0 警告。
- **系統目錄檢核**：`pg_proc` 驗證 15/15 函式皆為 `IMMUTABLE + PARALLEL SAFE + STRICT`；8/8 非法參數情境拋出 SQLSTATE `22023`。
- **位元一致比對**：`tests/parity_check.py` 驗證 PostgreSQL 19.0 與獨立 CLI 15/15 JSON 輸出完全一致。
- **GitHub 儲存庫**：[bunko666-cloud/wuseniao](https://github.com/bunko666-cloud/wuseniao)（MIT 授權，[v0.1.0 Release](https://github.com/bunko666-cloud/wuseniao/releases/tag/v0.1.0)）
