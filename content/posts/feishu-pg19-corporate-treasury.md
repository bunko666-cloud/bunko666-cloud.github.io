---
title: "台灣飛鼠 feishu 0.2.0：在 PostgreSQL 19 記憶體內完成 13 週現金流、ZBA 資金池、多邊淨額結算、IFRS 9 避險與 IFRS 16 租賃攤銷，四擴充單一 SQL CTE 補齊 CFO 財資閉環"
date: 2026-12-22T09:50:00+08:00
lastmod: 2026-12-29T20:40:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "企業財資", "資金池", "IFRS 9", "IFRS 16", "台灣飛鼠", "feishu", "黃喉貂", "水獺", "台灣狐蝠"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 26 號純 Rust 擴充套件台灣飛鼠（feishu 0.2.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 fs_* 純函式與 i128 定點守恆引擎，在 PostgreSQL 19 記憶體內完成 13 週現金流預測、CCC 與流動性覆蓋天數、ZBA 零餘額歸集、多邊淨額結算、名義資金池最大餘數分攤、多幣別匯率曝險與 IFRS 9 避險有效性檢定、債券評價／YTM／循環額度，以及 IFRS 16 零尾差租賃攤銷。"
cover:
  image: "/images/feishu/feishu-hero.jpg"
  alt: "台灣飛鼠 feishu：PostgreSQL 19 純 Rust 企業資金管理與財資引擎"
---

在謙哥帶領下陸續完成第 18 號**黃喉貂（`huanghoudiao`）**EPM 預算編列與差異拆解、第 19 號**水獺（`shuita`）**集團合併報表與 IAS 21 外幣換算，以及第 20 號**台灣狐蝠（`hufu`）**後量子數位簽章與雜湊鏈封存之後，財務長（CFO）視角還差最後一塊關鍵拼圖：**企業資金管理與財資調度（Corporate Treasury）**。

跨國集團日常面對的財資作業往往四分五裂：13 週滾動現金流留在試算表、零餘額資金池（ZBA）靠銀行端報表隔日核對、多邊淨額結算（Multilateral Netting）用人工彙總跨境電匯、IFRS 9 避險有效性與 IFRS 16 租賃負債攤銷交給獨立顧問軟體，最後永遠對不上總帳尾差。**台灣飛鼠（`feishu`）0.2.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 26 號成員（系列累計 **26 隻台灣野生動物、626 支函式**），取名自台灣中高海拔林間精準滑翔、跨枝儲糧的大赤鼯鼠，將五大財資核心收斂為 15 支純 Rust 記憶體內函式：

- **`feishu-core`**：核心數值與守恆邏輯全面採用 `i128` 六位小數定點算術（`SCALE = 1,000,000`，half-up 進位），涵蓋最大餘數法（Hamilton Apportionment）零尾差利息分攤、確定性多邊淨額撮合、Newton-Raphson 加二分保護 YTM 求解，以及 IFRS 16 末期精準吸收尾差歸零機制。
- **`feishu-pg`**（`pgrx 0.19.5`，`feishu.so` 3.8 MiB）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `fs_*` 純函式；非法 JSON、遺漏母戶、負金額、無效計息基準或非法計息週期一律拋出標準 PostgreSQL SQLSTATE `22023`。
- **`feishu-cli`**（獨立執行檔 `feishu` 1.7 MiB）：與 PG 19 共用同一顆 `feishu-core`，15 支函式與 PostgreSQL 19.0 實測輸出 **100% 位元一致**；兩者經 `ldd` 驗證僅動態連結 `libc.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![台灣飛鼠 feishu Logo](/images/feishu/feishu-logo.png)

## 五大模組與 15 支純函式（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果，15 支 `fs_*` 函式全數通過純度與平行安全驗證：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 版本識別 | `fs_version() → text` | 回傳核心版本號（`0.2.0`） |
| 2 | 13 週現金流與流動性 | `fs_cashflow_13w(opening_cash, inflows_json, outflows_json, min_cash_buffer) → jsonb` | 13 週（最多 52 週）滾動現金流預測、最低水位週次、短融缺口與現金守恆稽核 |
| 3 | 13 週現金流與流動性 | `fs_working_capital_ccc(inventory, ar, ap, cogs, revenue, period_days) → jsonb` | 計算 DIO、DSO、DPO、現金轉換週期 CCC（`DIO + DSO - DPO`）與每縮短 1 天釋放現金 |
| 4 | 13 週現金流與流動性 | `fs_liquidity_ratios(cash, marketable_sec, ar, current_assets, current_liabilities, daily_burn) → jsonb` | 流動比率、速動比率、現金比率、淨營運資金與流動性覆蓋天數（Cash Runway Days） |
| 5 | 集團資金池與淨額結算 | `fs_cash_pool_zba(accounts_json, master_account, target_balance) → jsonb` | 零餘額歸集（ZBA）跨子公司掃帳調撥、集團內部往來部位，嚴格驗證總現金 100% 守恆 |
| 6 | 集團資金池與淨額結算 | `fs_intercompany_netting(invoices_json, fx_rates_json, base_currency) → jsonb` | 多幣別內部往來多邊淨額結算，壓縮跨境電匯筆數與金額並輸出 Netting Efficiency % |
| 7 | 集團資金池與淨額結算 | `fs_notional_pool_interest(balances_json, credit_rate, debit_rate, pool_credit_rate, pool_debit_rate, days) → jsonb` | 名義資金池獨立計息 vs 池化計息對比，最大餘數法零尾差分攤集團總利差節約 |
| 8 | 多幣別匯率與 IFRS 9 | `fs_fx_exposure_matrix(positions_json, spot_rates_json, base_currency) → jsonb` | 依幣別彙總多頭／空頭／淨曝險、避險比率、未避險敞口與風險集中度 |
| 9 | 多幣別匯率與 IFRS 9 | `fs_fx_forward_pv(notional, spot_rate, forward_rate, domestic_rate, foreign_rate, tenor_days, direction) → jsonb` | 依利率平價（IRP）計算理論遠期匯率、換匯點（Swap Points）與本幣折現 MTM 公允價值 |
| 10 | 多幣別匯率與 IFRS 9 | `fs_hedge_effectiveness(hedged_changes_json, hedging_changes_json) → jsonb` | IFRS 9 Dollar-Offset 80%–125% 門檻檢定、OCI 有效部分／P&L 無效部分拆解、回歸斜率與 R 平方 |
| 11 | 多幣別匯率與 IFRS 9 | `fs_fx_stress_var(exposures_json, shocks_json) → jsonb` | 多幣別情境壓力測試損益衝擊、分幣別明細與最差情境（Worst-Case Loss） |
| 12 | 債券與循環信用額度 | `fs_bond_pricing(face_value, coupon_rate, ytm, periods, freq) → jsonb` | 固定利率債券理論價格、現時殖利率、Macaulay／Modified Duration、Convexity 與 DV01 |
| 13 | 債券與循環信用額度 | `fs_bond_ytm(face_value, coupon_rate, market_price, periods, freq) → jsonb` | 確定性 Newton-Raphson 加二分保護求解 YTM、迭代次數與定價殘差 |
| 14 | 債券與循環信用額度 | `fs_revolver_cost(credit_limit, draws_json, base_rate, spread, commitment_fee_rate, day_count) → jsonb` | 銀行循環信用額度分段利息、未動用承諾費、加權平均動用率與年化有效資金成本 |
| 15 | IFRS 16 租賃會計 | `fs_ifrs16_schedule(payment, periods, discount_rate, initial_direct_cost, lease_incentive, payment_timing) → jsonb` | 支援期初／期末付款，初認 ROU 資產與租賃負債、逐期利息本金折舊攤銷並嚴格歸零守恆 |

## PostgreSQL 19.0 平行效能實測（1-Worker vs 4-Worker）

所有 15 支函式均標註 `PARALLEL SAFE`，在本機 PostgreSQL 19.0 以 `EXPLAIN ANALYZE` 實測單核心（`max_parallel_workers_per_gather = 0`）與四工作程序平行掃描（`max_parallel_workers_per_gather = 4`，`Workers Launched: 4`）：

| 實測項目 | 資料量 | 1-Worker 耗時 | 4-Worker 耗時 | 平行加速比 | 4-Worker 吞吐量 |
|---|---:|---:|---:|---:|---:|
| `fs_cash_pool_zba` | 10,000 組資金池 | 166.29 ms | 43.04 ms | **3.86×** | 232,353 組／秒 |
| `fs_bond_pricing` | 50,000 檔債券 | 459.97 ms | 131.69 ms | **3.49×** | 379,691 檔／秒 |
| `fs_ifrs16_schedule` | 10,000 份租約 | 1,594.40 ms | 369.54 ms | **4.31×** | 27,061 份／秒 |

![台灣飛鼠 feishu PostgreSQL 19.0 平行效能基準](/images/feishu/feishu-bench-chart.png)

## 四擴充單一 SQL CTE 財資閉環實測（`huanghoudiao × shuita × feishu × hufu`）

在 PostgreSQL 19.0 中，我們以一條標準 SQL CTE 直接串連四套台灣野生動物擴充套件，從預算差異、合併報表匯兌、集團財資調度一路封存到後量子簽章底稿，全程記憶體內零暫存表、零尾差：

1. **第一棒：黃喉貂（`huanghoudiao` #18）** — `hhd_variance_fx` 拆解美國子公司美元預算 79,500,000 TWD 與實際 92,625,000 TWD 之間的總差異 +13,125,000 TWD（本幣量差 +11,130,000 TWD、匯率差異 **+1,995,000 TWD**，殘差 `0.0`）。
2. **第二棒：水獺（`shuita` #19）** — `sht_fx_cta_explain` 依 IAS 21 展開美國子公司外幣換算調整 CTA **+1,377,000 TWD**（期初淨資產匯差 +1,260,000、本期淨利 +147,000、股利 -30,000，殘差 `0.0`）。
3. **第三棒：台灣飛鼠（`feishu` #26）** — 同一條 SQL 一次完成五大財資核心運算：
   - **ZBA 資金池歸集**（`fs_cash_pool_zba`）：4 戶總現金 59,000,000 TWD 100% 守恆，母戶 `TW-HQ` 由 42,000,000 TWD 歸集至 **50,000,000 TWD**，各子戶精準釘住目標餘額 3,000,000 TWD。
   - **多邊淨額結算**（`fs_intercompany_netting`）：6 筆跨子公司美元發票（總匯款額 68,575,000 TWD）壓縮為 **2 筆** 淨額結算（11,050,000 TWD），省下 4 筆跨境電匯與 57,525,000 TWD 現金流轉，**淨額壓縮率高達 83.89%**（`netting_conserved = true`）。
   - **名義資金池利息分攤**（`fs_notional_pool_interest`）：90 天獨立計息淨支出 -355,438.36 TWD 轉為池化淨息 +108,493.15 TWD，集團淨省息 **+463,931.51 TWD**，最大餘數法零尾差分攤守恆（`allocation_conserved = true`）。
   - **遠期外匯與 IFRS 9 避險有效性**（`fs_fx_forward_pv` + `fs_hedge_effectiveness`）：90 天 1,500,000 美元遠期盯市公允價值 **+123,055.59 TWD**；累計 Dollar-Offset 抵銷率 **98.04%**，通過 80%–125% 門檻（`is_effective_80_125 = true`）。
   - **IFRS 16 租賃會計**（`fs_ifrs16_schedule`）：36 期月付 320,000 TWD，初認租賃負債 10,709,080.28 TWD、ROU 資產 10,799,080.28 TWD、總利息 810,919.72 TWD，第 36 期期末負債與 ROU 雙雙精準歸零（`liability_conserved = true`）。
4. **第四棒：台灣狐蝠（`hufu` #20）** — `hfu_chain_link` 與 `hfu_sign`／`hfu_verify` 將上述財資結案 JSON 封存為防竄改雜湊鏈（`da6299e7b5bdd1d20af32272423fda0da541bf6694c4f37833e6d4fa5b6237fc`）並完成後量子 ML-DSA 數位簽章即時驗簽（`hufu_sig_verified = true`）。

![台灣飛鼠四擴充單一 SQL CTE 財資閉環實測](/images/feishu/feishu-treasury-chain-chart.png)

## 開源下載與驗證指令

- **GitHub 儲存庫**：[bunko666-cloud/feishu](https://github.com/bunko666-cloud/feishu)
- **0.2.0 變更**：0.2.0 起，JSON 參數裡出現不認得的鍵會以 SQLSTATE 22023 報錯，訊息指出鍵名和可用的鍵；0.1.0 會默默忽略。從 0.1.0 升級：先換上 0.2.0 的檔案，再執行 ALTER EXTENSION feishu UPDATE TO '0.2.0';（沒有 SQL 物件變更）。
- **Release 執行檔**：[feishu v0.2.0 Release（Linux x86_64 PG 19 擴充套件與獨立 CLI）](https://github.com/bunko666-cloud/feishu/releases/tag/v0.2.0)
- **驗證摘要**：`RUSTFLAGS="-D warnings" cargo test -p feishu-core -p feishu-cli` 全過；`ldd` 檢查 0 OpenSSL；`tests/pg19_verify.sql` 15/15 `IMMUTABLE + PARALLEL SAFE + STRICT` 與 6/6 SQLSTATE `22023` 全過；PG 19.0 與 `feishu` CLI **15/15 位元一致（`PARITY_OK: 15/15`）**。

```sql
CREATE EXTENSION feishu;
SELECT fs_version();
```
