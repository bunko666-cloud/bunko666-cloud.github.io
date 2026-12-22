---
title: "台灣藍腹鷴 lanfuxian 0.1.0：在 PostgreSQL 19 記憶體內完成 IFRS 9 預期信用損失、Basel III IRB 風險加權資產與 Vasicek Credit VaR，四擴充單一 SQL CTE 貫通跨國信用風控閉環"
date: 2026-12-22T12:30:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "IFRS 9", "ECL", "Basel III", "Vasicek", "信用風險", "精算", "台灣藍腹鷴", "lanfuxian", "台灣飛鼠", "水獺", "台灣狐蝠"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 28 號純 Rust 擴充套件台灣藍腹鷴（lanfuxian 0.1.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 lfx_* 純函式，在 PostgreSQL 19 記憶體內直接運算 IFRS 9 Stage 1/2/3 分級、12 個月與全期折現 ECL、多情境機率加權 ECL、多期 Markov 遷移矩陣、Vasicek PiT/TTC PD 轉換、Basel III IRB RWA、投資組合 Credit VaR 與 Expected Shortfall、Vintage 違約曲線、滾動率矩陣、應收帳款帳齡備抵、Workout LGD、生命表年金精算現值、WOE×β 信用評分卡與 HHI/Gini 集中度稽核。"
cover:
  image: "/images/lanfuxian/lanfuxian-hero.jpg"
  alt: "台灣藍腹鷴 lanfuxian：PostgreSQL 19 純 Rust 信用風險、精算與 IFRS 9 預期信用損失引擎"
---

在謙哥帶領下陸續完成第 19 號**水獺（`shuita`）**集團合併報表與少數股權調整、第 20 號**台灣狐蝠（`hufu`）**後量子 ML-DSA 數位簽章，以及第 26 號**台灣飛鼠（`feishu`）**跨國資金池與遠期外匯避險之後，金融與大型跨國集團的財會風控拼圖還缺最關鍵的一塊：**直接在資料庫記憶體內執行的信用風險、精算折現與 IFRS 9 預期信用損失（ECL）引擎**。

實務上，企業與金融機構的放款帳冊、應收帳款帳齡、歷史逾期滾動紀錄與總經情境權重早已集中在 PostgreSQL，但風險與精算團隊仍被迫把數萬筆曝險匯出到 SAS、R 或巨型試算表，分別計算 IFRS 9 Stage 分級、12 個月與全期折現 ECL、Basel III IRB 資本計提與 Vasicek 投資組合 Credit VaR，再人工回寫合併報表。**台灣藍腹鷴（`lanfuxian`）0.1.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 28 號成員（系列累計 **28 隻台灣野生動物擴充、656 支函式**），取名自棲息在台灣中低海拔原始闊葉林、羽色深藍華美且警覺沉穩的特有種鳥類台灣藍腹鷴，將信用風險、精算與資本適足三大核心收斂為 15 支純 Rust 記憶體內函式：

- **`lanfuxian-core`**：純 Rust 零外部數學庫實作，內建高精度常態累積分布 `Φ(x)`、Acklam 逆常態加上 Halley 牛頓迭代精化 `Φ⁻¹(p)`、二進位矩陣快速冪 `P^k`、64 點中點數值積分計算 Vasicek Expected Shortfall，以及精算生命表生存機率 `tpx` 與折現因子。
- **`lanfuxian-pg`**（`pgrx 0.19.5`，`lanfuxian.so` 3.7 MiB）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `lfx_*` 純函式；任何機率越界、權重加總不等於 1、非方陣遷移矩陣、無效曝險類別或負天數輸入，一律拋出標準 PostgreSQL SQLSTATE `22023`。
- **`lanfuxian-cli`**（獨立執行檔 `lanfuxian` 1.5 MiB）：與 PG 19 共用同一顆 `lanfuxian-core`，15 支函式與 PostgreSQL 19.0 實測輸出 **15 / 15 位元一致（`PARITY_OK: 15/15`）**；兩者經 `ldd` 驗證僅連結 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![台灣藍腹鷴 lanfuxian Logo](/images/lanfuxian/lanfuxian-logo.png)

## 15 支 `lfx_*` 純函式全覽（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果，15 支 `lfx_*` 函式全數通過 `provolatile = 'i'`、`proparallel = 's'` 與 `proisstrict = true` 驗證：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 版本識別 | `lfx_version() -> text` | 回傳擴充核心版本號（`0.1.0`） |
| 2 | IFRS 9 分級 | `lfx_ifrs9_stage(dpd, pd_orig, pd_curr, sicr_ratio, sicr_abs_bps, is_impaired) -> jsonb` | 判定 Stage 1/2/3、12 個月或全期備抵期間，以及 30 日／90 日／SICR 倍率與絕對 bps 觸發清單 |
| 3 | 放款 ECL | `lfx_ecl_loan(ead, pd_12m, pd_lifetime, lgd, eir, stage, remaining_months) -> jsonb` | 依 Stage 以月度生存違約機率與有效利率 `EIR` 折現計算 ECL、折現影響與覆蓋率 % |
| 4 | 多情境加權 | `lfx_ecl_scenario_weighted(scenarios_json) -> jsonb` | Upside / Base / Downside 機率加權 ECL、權重加總守恆檢核、極值區間與下行壓力增幅 % |
| 5 | 信用遷移 | `lfx_markov_transition(matrix_json, steps) -> jsonb` | 多期 Markov 遷移矩陣 `P^k`、各評等累積 PD、升評／維持／降評機率與列守恆誤差 |
| 6 | 景氣 PD 轉換 | `lfx_pd_pit_ttc(ttc_pd, asset_corr, macro_z) -> jsonb` | Vasicek 單因子模型 `Φ((Φ⁻¹(PD) - √ρ × Z) / √(1 - ρ))` 轉換 TTC PD 為 PiT PD |
| 7 | Basel III IRB | `lfx_basel_rwa(ead, pd, lgd, maturity_years, exposure_class) -> jsonb` | 計算 `corporate` / `sme` / `retail_mortgage` / `retail_revolving` 之 RWA、資本率 K、相關係數 R、到期調整與 8% 最低資本 |
| 8 | 投組 Credit VaR | `lfx_credit_var_vasicek(portfolio_json, confidence, asset_corr) -> jsonb` | ASRF / Vasicek 投資組合 EL、Credit VaR、非預期損失 UL 與 64 點數值積分 Expected Shortfall |
| 9 | Vintage 世代 | `lfx_vintage_curve(cohorts_json) -> jsonb` | 核貸世代 MOB 累積違約曲線、峰值月份、年化損失率與最差／最佳世代對比 |
| 10 | 滾動率矩陣 | `lfx_roll_rate(balances_json) -> jsonb` | 逾期階段 Current → 30 → 60 → 90 → Default 前滾率、治癒率、鏈式流向違約率與 12 期違約機率 |
| 11 | 應收帳款簡化法 | `lfx_ar_aging_ecl(buckets_json, loss_rates float8[]) -> jsonb` | IFRS 9 簡化法帳齡準備矩陣、各分桶備抵、總 ECL 與加權提存覆蓋率 % |
| 12 | 經濟 LGD | `lfx_lgd_workout(ead, recoveries_json, direct_cost, discount_rate) -> jsonb` | 違約後多期回收現金流折現扣除直接追償成本，計算經濟 Workout LGD 與平均回收月數 |
| 13 | 精算生命表 | `lfx_annuity_actuarial(age, term_years, payment, interest_rate, mortality_qx float8[]) -> jsonb` | 依生命表 `q_x` 計算即期年金、期初年金與定期壽險精算現值 APV、生存機率 `tpx` 與預期餘命 `e_x` |
| 14 | 信用評分卡 | `lfx_credit_scorecard(features_json, base_score, pdo, base_odds) -> jsonb` | WOE × β 邏輯斯評分卡 PDO 計分、隱含勝算比、校準 PD 與風險等級 A–E |
| 15 | 集中度稽核 | `lfx_concentration_hhi(exposures float8[]) -> jsonb` | 投資組合 HHI、等效曝險家數 `1/HHI`、Top-1/5/10 佔比 %、Gini 係數與四級集中度警示 |

## PostgreSQL 19.0 4-Worker 並行實測

由於全部 15 支函式均宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19 查詢最佳化器可直接啟用 `Parallel Seq Scan + Gather` 將大量授信試算平行分攤至多顆 CPU 核心。以下為本機 PostgreSQL 19.0 實測中位數延遲（3 回合中位數，比較 `max_parallel_workers_per_gather = 0` 與 `4`）：

![lanfuxian PG 19 並行加速實測](/images/lanfuxian/lanfuxian-bench-chart.png)

| 測試項目 | 資料規模 | 1 Worker (ms) | 4 Workers (ms) | 加速倍數 | Parallel Plan |
|---|---|---:|---:|---:|---|
| `lfx_ecl_loan` | 50,000 筆放款 | 266.61 | 86.92 | **3.07×** | Parallel Seq Scan |
| `lfx_basel_rwa` | 50,000 筆授信 | 322.03 | 94.47 | **3.41×** | Parallel Seq Scan |
| `lfx_markov_transition`（5 期遷移） | 10,000 組評等矩陣 | 187.87 | 67.40 | **2.79×** | Parallel Seq Scan |

50,000 筆放款的 IFRS 9 折現 ECL 與 Basel III IRB 風險加權資產試算皆可在 100 毫秒內完成，讓季底結帳與每日盤後壓力測試能直接在核心資料庫內即時重算。

## 四擴充單一 SQL CTE 閉環實測：`feishu` × `shuita` × `lanfuxian` × `hufu`

為了驗證跨國集團在財資、合併報表、信用風控與稽核簽章四個面向的端到端貫通能力，我們在本機 PostgreSQL 19.0 以**單一 SQL CTE** 同時串聯四隻台灣野生動物擴充：

1. **台灣飛鼠 `feishu`（#26）**：對 TW-HQ、JP-SUB、VN-SUB、EU-SUB 四地帳戶執行零餘額資金池歸集（`fs_cash_pool_zba`，總資金守恆 `74,500,000`，主帳戶期末餘額 `44,500,000`），並以 `fs_fx_forward_pv` 評估 12,000,000 遠期外匯賣匯避險之本幣現值（`-1,428,301.27`）。
2. **水獺 `shuita`（#19）**：以 `sht_nci_split` 拆分日本（80%）與越南（75%）子公司順流未實現損益調整後之母公司淨利歸屬（分別為 `21,840,000` 與 `10,312,500`）。
3. **台灣藍腹鷴 `lanfuxian`（#28）**：同步試算 73,000,000 跨國應收帳款簡化法備抵（`2,321,000`），以及四筆跨國企業與中小企業授信（總 EAD `69,000,000`，涵蓋 Stage 1、Stage 2 與 Stage 3）的 Upside / Base / Downside 三情境機率加權 ECL（`8,784,838.40`），得出合併 IFRS 9 總備抵 `11,105,838.40`、Basel III IRB 總 RWA `71,895,125.61`（8% 最低法定資本 `5,751,610.05`）、99.9% Vasicek Credit VaR `12,460,755.45`、Expected Shortfall `13,416,280.04`，以及 HHI 集中度指數 `2,683.85`（`CRITICAL` 警示）。
4. **台灣狐蝠 `hufu`（#20）**：即時產生 ML-DSA 後量子金鑰對（`hfu_sign_keygen`），將整包風控結帳 JSON 摘要執行後量子簽章（`hfu_sign`，簽章長度 4,543 字元）並在同一條查詢內完成原位驗簽（`hfu_verify = true`）。

![四擴充跨國信用風控與資本適足閉環實測](/images/lanfuxian/lanfuxian-risk-chain-chart.png)

## 開源專案與 Release 資產

- **GitHub 儲存庫**：[bunko666-cloud/lanfuxian](https://github.com/bunko666-cloud/lanfuxian)
- **Release v0.1.0**：[lanfuxian v0.1.0（Linux x86_64 PG 19 擴充套件＋獨立 CLI＋SHA-256 校驗檔）](https://github.com/bunko666-cloud/lanfuxian/releases/tag/v0.1.0)
- **授權條款**：Apache-2.0
