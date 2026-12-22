---
title: "台灣白海豚 baihaitun 0.1.0：在 PostgreSQL 19 記憶體內完成跨境關稅瀑布、OECD 移轉訂價 IQR／TNMM、Pillar Two 15% 最低稅負與台灣法定薪酬試算，四擴充單一 SQL CTE 貫通跨境稅務與資金閉環"
date: 2026-12-22T13:20:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "關稅", "移轉訂價", "IQR", "Pillar Two", "CBAM", "IAS 12", "台灣白海豚", "baihaitun", "寬尾鳳蝶", "台灣紫斑蝶", "台灣飛鼠"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 29 號純 Rust 擴充套件台灣白海豚（baihaitun 0.1.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 bht_* 純函式與 i128 定點運算，在 PostgreSQL 19 記憶體內直接執行累進稅率、台灣勞健退法定薪酬、關稅完稅成本瀑布、FTA 原產地規則 RVC、OECD 移轉訂價四分位距 IQR 與 TNMM 調整、跨境扣繳稅與租稅協定、境外稅額扣抵、IAS 12 遞延所得稅、Pillar Two GloBE 15% 補充稅、營業稅留抵退稅、稅務折舊表、資本弱化 30% EBITDA 利息上限與關稅加 EU CBAM 整合試算。"
cover:
  image: "/images/baihaitun/baihaitun-hero.jpg"
  alt: "台灣白海豚 baihaitun：PostgreSQL 19 純 Rust 跨境關稅、移轉訂價、Pillar Two 與薪酬稅務引擎"
---

在謙哥帶領下陸續完成第 23 號**寬尾鳳蝶（`kuanwei`）**多階 BOM 成本展開、第 24 號**台灣紫斑蝶（`zibandie`）**產品碳足跡與 EU CBAM 憑證計算，以及第 26 號**台灣飛鼠（`feishu`）**多邊淨額結算與零餘額資金池之後，跨國製造與貿易集團從工廠出貨到總部資金歸集之間，還缺最關鍵的一層邊境與稅務核心：**直接在 PostgreSQL 19 記憶體內執行的跨境關稅、移轉訂價（IQR／TNMM）、OECD Pillar Two 15% 最低稅負與薪酬稅務引擎**。

實務上，報關單明細、各國子公司營業利益率、跨國權利金付款、員工薪資清冊與固定資產台帳早已集中在資料庫，但關務、稅務與人資團隊仍得把資料分批匯出到不同試算表或單機套裝軟體，逐筆計算累進稅率、勞健退級距、MFN／反傾銷／營業稅瀑布、移轉訂價四分位距與 Pillar Two 補充稅，不僅難以對帳，也無法在同一個 SQL 交易內連動 BOM 成本與集團資金池。**台灣白海豚（`baihaitun`）0.1.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 29 號成員（系列累計 **29 隻台灣野生動物擴充、671 支函式**），取名自巡游於台灣西岸海域、標誌著跨海航道與邊境水域的特有亞種台灣白海豚，將跨境關稅、移轉訂價、國際租稅與台灣法定薪酬收斂為 15 支純 Rust 記憶體內函式：

- **`baihaitun-core`**：純 Rust 零外部數學庫實作，採用 `i128` 定點運算（`SCALE = 10_000`、稅率精度 `1_000_000`）搭配四捨五入半數遠離零規則，杜絕浮點數在累進級距、關稅瀑布與台灣法定薪酬整數進位中的累積誤差。
- **`baihaitun-pg`**（`pgrx 0.19.5`，`baihaitun.so` 3.6 MiB）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `bht_*` 純函式；任何負薪資、非嚴格遞增級距、少於 4 筆可比較樣本、非法所得類別或除以零風險，一律拋出標準 PostgreSQL SQLSTATE `22023`。
- **`baihaitun-cli`**（獨立執行檔 `baihaitun` 1.3 MiB）：與 PG 19 共用同一顆 `baihaitun-core`，15 支函式與 PostgreSQL 19.0 實測輸出 **15 / 15 位元一致（`PARITY_OK: 15/15`）**；兩者經 `ldd` 驗證僅連結 `libc.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![台灣白海豚 baihaitun Logo](/images/baihaitun/baihaitun-logo.png)

## 15 支 `bht_*` 純函式全覽（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果，15 支 `bht_*` 函式全數通過 `provolatile = 'i'`、`proparallel = 's'` 與 `proisstrict = true` 驗證：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 版本識別 | `bht_version() → text` | 回傳核心版本號（`0.1.0`） |
| 2 | 薪酬與境內稅務 | `bht_progressive_tax(taxable_income, brackets_json) → jsonb` | `i128` 定點精準累進稅率計算：總稅額、稅後所得、有效稅率 %、邊際稅率 % 與各級距明細 |
| 3 | 薪酬與境內稅務 | `bht_tw_payroll_statutory(monthly_salary, voluntary_pension_pct, dependents) → jsonb` | 台灣法定薪酬勞保（上限 45,800）、健保（上限 313,000）、勞退 6% 雇主加自提（上限 150,000）與薪資扣繳：員工實領淨額與雇主總用人成本 |
| 4 | 跨境關稅與原產地 | `bht_customs_landed_cost(cif_value, mfn_rate, antidumping_rate, countervailing_rate, vat_rate, excise_rate, brokerage_fee) → jsonb` | 關稅完稅成本瀑布：MFN 關稅、反傾銷稅、平衡稅、貨物稅、進口營業稅、到岸總成本與有效邊境稅率 % |
| 5 | 跨境關稅與原產地 | `bht_rules_of_origin(fob_value, non_originating_materials, rvc_threshold_pct, method) → jsonb` | FTA 原產地規則 RVC 計算（支援 `build_down`／`build_up`／`net_cost`），回傳 `rvc_pct`、`qualifies` 與門檻餘裕 `margin_pct` |
| 6 | 移轉訂價 | `bht_transfer_pricing_iqr(tested_margin, comparables) → jsonb` | OECD 常規交易四分位距（R-7 線性內插 Q1／Median／Q3）、`in_range` 判定、中位數調整 bps 與百分位排名 |
| 7 | 移轉訂價 | `bht_tp_tnmm_adjustment(revenue, actual_op_profit, comparables_om) → jsonb` | TNMM 營業利潤率檢定，落出 IQR 區間時自動計算調回中位數之課稅所得調整額 |
| 8 | 國際租稅 | `bht_withholding_tax(gross_amount, income_type, statutory_rate, treaty_rate, gross_up) → jsonb` | 跨境股利／利息／權利金／技術服務費扣繳稅、租稅協定減免與稅負由付款方承擔之 gross-up 還原 |
| 9 | 國際租稅 | `bht_foreign_tax_credit(foreign_income, foreign_tax_paid, domestic_taxable_income, domestic_rate) → jsonb` | 境外稅額扣抵上限、實際可扣抵額、超限遞延額與境內淨應納稅額 |
| 10 | 財稅差異 | `bht_ias12_deferred_tax(carrying_amount, tax_base, item_type, enacted_rate) → jsonb` | IAS 12 資產／負債暫時性差異自動判別應課稅或可減除，計算遞延所得稅資產 DTA 與負債 DTL |
| 11 | 全球最低稅負 | `bht_pillar2_globe_etr(globe_income, covered_taxes, payroll_carveout, tangible_carveout, min_rate) → jsonb` | OECD Pillar Two GloBE 15% 最低稅負：有效稅率 ETR、實質排除額 SBIE、超額利潤與補充稅 Top-Up Tax |
| 12 | 營業稅 | `bht_vat_credit_netting(output_vat_sales, zero_rated_exports, input_vat_deductible, vat_rate, prior_credit) → jsonb` | 營業稅銷項／進項／前期留抵互抵與零稅率外銷退稅上限試算：應納、應退與次期留抵 |
| 13 | 財稅差異 | `bht_tax_depreciation_schedule(cost, salvage, useful_life_years, method) → jsonb` | 稅務折舊表（`straight_line`／`double_declining`／`sum_of_years_digits`），末期精確吸收尾差並驗證 `salvage_conserved = true` |
| 14 | 利息費用限制 | `bht_thin_cap_interest_limit(ebitda, interest_expense, debt, equity, ebitda_cap_pct, de_ratio_cap) → jsonb` | 資本弱化負債權益比與 BEPS Action 4 30% EBITDA 雙重利息上限、可列支額、遞延額與瓶頸條件判別 |
| 15 | 邊境碳關稅整合 | `bht_cbam_customs_bundle(cif_value, mfn_rate, embedded_co2e_tonnes, eu_ets_price_eur, origin_carbon_price_eur, fx_eur_twd) → jsonb` | 關稅 MFN 與 EU CBAM 整合試算：扣抵原產地碳價後淨 CBAM、EUR／TWD 總邊境稅負與等效從價稅率 % |

## PostgreSQL 19.0 平行運算實測（1-Worker vs 4-Worker）

受惠於 15 支函式全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 查詢最佳化器能直接對大規模薪資冊、報關單與移轉訂價檢定表啟動 `Parallel Seq Scan` 與 4 個背景工作行程（`Workers Launched: 4`）：

| 測試負載 | 資料規模 | 1-Worker（ms） | 4-Worker（ms） | 實測加速比 | 查詢計畫 |
| --- | ---: | ---: | ---: | ---: | --- |
| `bht_tw_payroll_statutory`（台灣法定薪酬） | 50,000 名員工 | 408.32 | 93.72 | **4.36×** | Parallel Seq Scan |
| `bht_customs_landed_cost`（關稅完稅瀑布） | 50,000 筆報關單 | 275.43 | 66.98 | **4.11×** | Parallel Seq Scan |
| `bht_transfer_pricing_iqr`（移轉訂價 IQR） | 20,000 筆檢定 | 105.73 | 26.93 | **3.93×** | Parallel Seq Scan |

![台灣白海豚 PG19 平行運算實測](/images/baihaitun/baihaitun-bench-chart.png)

50,000 名員工的台灣勞健退法定薪酬與 50,000 筆跨境報關單完稅瀑布均可在 **100 毫秒內** 完成平行彙總，20,000 筆移轉訂價常規交易四分位距檢定僅需 **26.93 毫秒**。

## 四擴充單一 SQL CTE 閉環實測：`kuanwei` × `zibandie` × `baihaitun` × `feishu`

為了驗證跨國製造集團從多階 BOM 成本、產品碳足跡與 EU CBAM、FTA 原產地規則、移轉訂價調整、跨境權利金扣繳與 Pillar Two 補充稅，一路貫通到集團淨額結算與零餘額資金池的端到端能力，我們在本機 PostgreSQL 19.0 以**單一 SQL CTE** 串聯四隻台灣野生動物擴充：

1. **寬尾鳳蝶 `kuanwei`（#23）**：對出口歐盟子公司（EU-SUB）的 2,000 組 `EV-PACK` 執行多階 BOM 成本展開（`kw_cost_rollup`），得出單位製造成本 `5,482.80` TWD（其中下階材料成本 `4,938.00` TWD）。
2. **台灣紫斑蝶 `zibandie`（#24）**：共用同一份 BOM 計算搖籃到大門產品碳足跡（`zbd_bom_pcf`，單位 PCF `518.7143` kg CO2e），並以 `zbd_cbam_calc` 試算 500 公噸歐盟出口所需 CBAM 憑證 `452.45` tCO2e（扣抵台灣每公噸 300 TWD 碳費後，淨應繳 `34,523.90` EUR）。
3. **台灣白海豚 `baihaitun`（#29）**：在同一條查詢內同步完成五項邊境與國際稅務運算：
   - **FTA 原產地規則（`bht_rules_of_origin`）**：FOB 單價 `7,500.00` TWD、進口非原產電芯材料 `2,715.90` TWD → 區域產值含量 RVC `63.788%` ≥ `55.0%`（`qualifies = true`，安全餘裕 `+8.788%`）。
   - **TNMM 移轉訂價檢定（`bht_tp_tnmm_adjustment`）**：EU-SUB 營收 `22,000,000` TWD、實際營業利益 `660,000` TWD（營業利潤率 `3.0%` 低於 8 家可比較公司 Q1 `5.025%`），自動調回中位數 `6.40%`（目標營業利益 `1,408,000` TWD），課稅所得調整額 `+748,000` TWD。
   - **關稅加 CBAM 整合（`bht_cbam_customs_bundle`）**：CIF `434,782.61` EUR、MFN 4.5% 關稅 `19,565.22` EUR、淨 CBAM `34,523.88` EUR（已扣抵原產地碳價抵減 `3,934.37` EUR），總邊境稅負 `54,089.10` EUR（`1,866,073.95` TWD），等效從價稅率 `12.4405%`（其中 CBAM 占比 `63.8278%`）。
   - **跨境權利金扣繳（`bht_withholding_tax`）**：EU-SUB 支付 TW-HQ 智慧財產權利金 `1,500,000` TWD，法定扣繳率 20% 經租稅協定降至 10% → 扣繳稅額 `150,000` TWD、淨匯出 `1,350,000` TWD、協定節稅 `150,000` TWD。
   - **Pillar Two 15% 全球最低稅負（`bht_pillar2_globe_etr`）**：低稅區 SG-HOLD GloBE 所得 `40,000,000` TWD、涵蓋稅額 `3,600,000` TWD（ETR `9.0%` < `15.0%`），扣除實質排除額 SBIE `4,000,000` TWD 後超額利潤 `36,000,000` TWD → 補充稅 Top-Up Tax `2,160,000` TWD，稅後有效稅率拉升至 `14.40%`。
4. **台灣飛鼠 `feishu`（#26）**：承接上述貨款、權利金淨匯款、邊境稅負與 Pillar Two 補充稅現金流，先以 `fs_intercompany_netting` 將 4 筆關係人跨國移轉（毛額 `20,376,073.95` TWD）壓縮為 2 筆淨額結算（`14,483,926.05` TWD，節省移轉流量 `5,892,147.90` TWD、效率 `28.92%`、殘差 `0`），再以 `fs_cash_pool_zba` 將 EU-SUB 與 SG-HOLD 稅後餘額歸集至 TW-HQ 主帳戶（歸集 `16,323,926.05` TWD，TW-HQ 期末餘額 `48,323,926.05` TWD，集團總現金 `58,323,926.05` TWD 完整守恆、殘差 `0`）。

![四擴充跨境關稅、移轉訂價與資金結算閉環實測](/images/baihaitun/baihaitun-tax-chain-chart.png)

## 開源專案與 Release 資產

- **GitHub 原始碼**：[bunko666-cloud/baihaitun](https://github.com/bunko666-cloud/baihaitun)
- **v0.1.0 Release 預編譯資產**：[v0.1.0 Release](https://github.com/bunko666-cloud/baihaitun/releases/tag/v0.1.0)（提供 `baihaitun-v0.1.0-pg19-linux-x86_64.tar.gz`、`baihaitun-v0.1.0-cli-linux-x86_64.tar.gz` 與對應 `.sha256` 校驗檔，全數 0 OpenSSL）
- **授權條款**：Apache-2.0
