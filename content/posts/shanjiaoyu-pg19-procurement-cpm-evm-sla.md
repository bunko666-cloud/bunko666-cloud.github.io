---
title: "台灣山椒魚 shanjiaoyu 0.1.0：第 30 號台灣野生動物里程碑，在 PostgreSQL 19 記憶體內完成供應商 AHP／TOPSIS／TCO 評選、CPM／PERT／EVM 專案排程與合約 SLA 違約金核算"
date: 2026-12-22T14:20:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "供應商評選", "AHP", "TOPSIS", "TCO", "CPM", "PERT", "EVM", "SLA", "台灣山椒魚", "shanjiaoyu", "寬尾鳳蝶", "台灣鹿溪龜", "台灣藍腹鷴"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 30 號里程碑純 Rust 擴充套件台灣山椒魚（shanjiaoyu 0.1.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 sjy_* 純函式與 i128 定點運算，在 PostgreSQL 19 記憶體內直接執行 AHP 權重與一致性檢定、TOPSIS 供應商排序、總擁有成本 TCO、供應商計分卡、跨幣別與國貿條規招標正規化、關鍵路徑法 CPM、PERT 三點估算、實獲值管理 EVM、資源平整化尖峰分析、合約里程碑計價、SLA 違約金、逾期違約金 LD、變更單衝擊、物價調整公式與供應商集中度 HHI 風險評估。"
cover:
  image: "/images/shanjiaoyu/shanjiaoyu-hero.jpg"
  alt: "台灣山椒魚 shanjiaoyu：PostgreSQL 19 純 Rust 供應商評選、CPM／PERT／EVM 專案管理與合約 SLA 引擎"
---

台灣野生動物 PostgreSQL 19 擴充套件家族正式跨越 **第 30 隻里程碑（累計 30 隻台灣野生動物擴充、686 支函式）**。在謙哥帶領下，我們已經把後端的製造 BOM 展開（第 23 號**寬尾鳳蝶 `kuanwei`**）、多倉儲安全庫存與運輸排程（第 25 號**台灣鹿溪龜 `luxigui`**），以及信用風險與 IFRS 9 預期信用損失（第 28 號**台灣藍腹鷴 `lanfuxian`**）全數收斂進 PostgreSQL 19 記憶體內。而企業營運最前端、也是最容易落入多套試算表與人工對帳黑洞的最後一塊拼圖，正是**採購招標評選、大型建廠／導入專案排程控制，以及合約里程碑與 SLA 違約金履約結算**。

**台灣山椒魚（`shanjiaoyu`）0.1.0** 取名自棲息於台灣高海拔冰河孑遺溪流、對水質與環境基準極度敏感的特有種台灣山椒魚（*Hynobius formosanus*），象徵企業在採購源頭、專案關鍵路徑與合約條款履約上毫不妥協的精度基準。全案採三層純 Rust 工作區架構：

- **`shanjiaoyu-core`**：純 Rust 零外部數學庫與零外部密碼學依賴實作；凡涉及金額、關稅、保留款、SLA 罰款、逾期違約金（LD）與 EVM 預算變異，一律採用 `i128` 定點分（cents）與基點（bps）四捨五入半數遠離零運算，徹底杜絕浮點數尾差。
- **`shanjiaoyu-pg`**（`pgrx 0.19.5`，`shanjiaoyu.so` **3.7 MiB / 3,863,552 bytes**）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `sjy_*` 純函式；任何維度非法、矩陣不互反、CPM 環路依賴、PERT 順序顛倒、里程碑權重加總不等於 10,000 bps 或零分母輸入，一律拋出標準 PostgreSQL SQLSTATE `22023`（`ERRCODE_INVALID_PARAMETER_VALUE`）。
- **`shanjiaoyu-cli`**（獨立執行檔 `shanjiaoyu` **1.3 MiB / 1,360,704 bytes**）：與 PostgreSQL 19 共享同一顆 `shanjiaoyu-core`，經自動化腳本逐一比對 15 支函式輸出達到 **15 / 15 位元一致（`PARITY_OK: 15/15`）**；兩支產物經 `ldd` 驗證僅連結 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![台灣山椒魚 shanjiaoyu Logo](/images/shanjiaoyu/shanjiaoyu-logo.png)

## 15 支 `sjy_*` 純函式全覽（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 系統目錄稽核，15 支 `sjy_*` 函式全數通過 `provolatile = 'i'`、`proparallel = 's'` 與 `proisstrict = true` 驗證（`ATTRIBUTES_OK: 15/15`），且 8 項非法輸入回歸測試全數精準回報 SQLSTATE `22023`（`SQLSTATE_22023_OK: 8/8`）：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 採購評選 | `sjy_ahp_weights(matrix_json text) → jsonb` | AHP 層級分析法主特徵向量權重（冪次法收斂至 1e-12）、最大特徵值、CI 與 Saaty 一致性比率 CR（< 0.10 檢定） |
| 2 | 採購評選 | `sjy_topsis_rank(alternatives_json text, weights_json text, is_benefit_json text) → jsonb` | TOPSIS 多準則供應商排序：向量正規化、正負理想解歐氏距離、相對貼近度與決標名次 |
| 3 | 採購評選 | `sjy_supplier_tco(unit_price_cents, annual_qty, freight_cents, tariff_bps, defect_ppm, rework_cost_cents, payment_days, wacc_bps) → jsonb` | `i128` 定點總擁有成本（採購額 + 運費 + 關稅 + 預期品質重工成本 − 應付帳期營運資金效益）與有效單位 TCO |
| 4 | 採購評選 | `sjy_supplier_scorecard(otd_rate, defect_ppm, price_var_pct, responsiveness_score, esg_score, weights_json) → jsonb` | 供應商加權綜合績效計分卡、等級判定（A／B／C／D）與矯正措施（CAR）觸發旗標 |
| 5 | 採購評選 | `sjy_bid_normalization(bids_json, fx_rates_json, incoterm_adj_json) → jsonb` | 多幣別與多國貿條規（EXW／FOB／CIF／DDP）招標報價正規化至基準幣別、價差百分比與離群報價偵測 |
| 6 | 專案排程 | `sjy_cpm_schedule(tasks_json text) → jsonb` | 關鍵路徑法（CPM）：Kahn 拓撲排序、環路依賴偵測（SQLSTATE 22023）、ES／EF／LS／LF、總浮時、自由浮時與關鍵路徑清單 |
| 7 | 專案排程 | `sjy_pert_estimate(optimistic, most_likely, pessimistic, target_duration) → jsonb` | PERT 三點工期期望值 (O + 4M + P) / 6、標準差 (P − O) / 6、變異數、Z 分數與常態累積完工機率 |
| 8 | 專案排程 | `sjy_evm_metrics(bac_cents, pv_cents, ev_cents, ac_cents) → jsonb` | 實獲值管理（EVM）：CV、SV、CPI、SPI、典型與複合 EAC、ETC、VAC、TCPI(BAC) 與四象限狀態分級 |
| 9 | 專案排程 | `sjy_resource_leveling_peak(tasks_json, capacity_limit) → jsonb` | 分期資源需求直方圖、尖峰需求期別、利用率、超載期數清單與工期內平整化可行性判定 |
| 10 | 合約履約 | `sjy_milestone_billing(contract_value_cents, milestones_json, retention_bps, completed_pct) → jsonb` | `i128` 定點合約里程碑分期計價、工程保留款扣留、累計應付淨額與未請款合約餘額 |
| 11 | 合約履約 | `sjy_sla_penalty(contract_fee_cents, target_sla_pct, actual_sla_pct, tiers_json, cap_bps) → jsonb` | 分級 SLA 服務抵減與違約金核算、合約上限封頂判定與淨應付費用 |
| 12 | 合約履約 | `sjy_liquidated_damages(contract_value_cents, delay_days, grace_days, daily_rate_bps, max_cap_bps) → jsonb` | `i128` 定點逾期違約金（LD）：寬限期扣除、計費延遲天數、每日基點費率與最高封頂上限 |
| 13 | 合約履約 | `sjy_change_order_impact(base_budget_cents, base_days, changes_json, contingency_bps) → jsonb` | 累計變更單（Change Order）預算與工期衝擊、預備金消耗率與高層核決門檻觸發 |
| 14 | 合約履約 | `sjy_contract_escalation(base_amount_cents, index_base, index_current, weight_fixed, weight_index, floor_bps, ceiling_bps) → jsonb` | 固定比例加物價指數連動調價公式與上下限區間（Floor／Ceiling Collar）裁切 |
| 15 | 合約履約 | `sjy_vendor_concentration_risk(spend_json text) → jsonb` | 採購支出赫芬達爾指數（HHI）、前 1 與前 3 大供應商占比、等效家數（10,000 / HHI）與單一來源風險警報 |

## PostgreSQL 19.0 4-Worker 並行加速實測（Parallel Seq Scan）

由於 15 支函式全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 查詢最佳化器可直接把大表聚合下推給多顆背景 Worker 同步計算。在本機 PostgreSQL 19.0 實測三組高計算量場景（皆經 `EXPLAIN (ANALYZE)` 確認 `Workers Launched: 4` 與 `Parallel Seq Scan`）：

![台灣山椒魚 shanjiaoyu 4-Worker 並行加速實測](/images/shanjiaoyu/shanjiaoyu-4worker-bench.png)

| 測試函式 | 資料量 | 1 Worker (ms) | 4 Workers (ms) | 實測加速倍率 | 執行計畫驗證 |
|---|---:|---:|---:|---:|---|
| `sjy_supplier_tco` | 50,000 筆報價 | 158.018 | 37.708 | **4.19×** | `Parallel Seq Scan`（4 Workers Launched） |
| `sjy_evm_metrics` | 50,000 筆 WBS | 271.561 | 60.415 | **4.49×** | `Parallel Seq Scan`（4 Workers Launched） |
| `sjy_cpm_schedule` | 20,000 座專案網圖 | 466.345 | 111.120 | **4.20×** | `Parallel Seq Scan`（4 Workers Launched） |

在 4-Worker 並行下，50,000 筆供應商總擁有成本僅需 **37.71 ms**（每秒逾 132 萬筆），50,000 筆專案實獲值工作包僅需 **60.42 ms**，即便是內含拓撲排序、前推後推與浮時演算的 20,000 座 6 節點 CPM 專案網圖，也只花了 **111.12 ms**。

## 單一 SQL CTE 四擴充即時閉環實測（`shanjiaoyu #30 × kuanwei #23 × luxigui #25 × lanfuxian #28`）

為了驗證第 30 號擴充與既有家族的零往返整合能力，我們在 PostgreSQL 19.0 直接執行單一 SQL CTE（完整腳本收錄於 `tests/cte_4ext.sql`），一次串起四隻台灣野生動物擴充：

![單一 SQL CTE 四擴充即時閉環架構](/images/shanjiaoyu/shanjiaoyu-cte-architecture.png)

1. **`shanjiaoyu #30`（採購決標、建廠排程與履約違約）**：
   - `sjy_ahp_weights` 對品質、單位 TCO、交期可靠度與 ESG 四準則求出權重，一致性比率 `CR = 0.007826`（`consistent = true`）。
   - `sjy_topsis_rank` 評選三家電池模組供應商，由 **`SUP-TW-ALPHA`** 以相對貼近度 **`0.700114`** 奪冠決標。
   - `sjy_supplier_tco` 試算年採購 12,000 組之總擁有成本為 **`155,673,485` 分**，換算有效單位 TCO 為 **`12,973` 分（129.73 TWD／組）**。
   - `sjy_cpm_schedule` 展開 6 道建廠導入工序，鎖定關鍵路徑 **`SPEC → TOOLING → QUALIFY → PILOT → MASS-PROD`**，總工期 **`54.0` 天**。
   - `sjy_evm_metrics` 於中期查核（BAC 1.6 億分、PV 9,600 萬分、EV 8,800 萬分、AC 9,200 萬分）算出 `CPI = 0.956522`、`SPI = 0.916667`、典型完工估算 `EAC = 167,272,727` 分，狀態判定 **`CRITICAL`**。
   - `sjy_liquidated_damages` 針對模具延遲 9 天（寬限 3 天、計費 6 天、每日 25 bps）自動扣除逾期違約金 **`2,400,000` 分**，合約淨應付金額為 **`157,600,000` 分（1,576,000 TWD）**。
   - `sjy_vendor_concentration_risk` 核算採購組合集中度 `HHI = 4,200.0`，觸發 **`HIGH`** 集中風險警示。
2. **`kuanwei #23`（多階 BOM 標準成本滾算）**：
   - 將決標有效單位 TCO（`129.73 TWD`）直接注入 `kw_cost_rollup` 計算 `EV-PACK-30` 電池包四桶標準成本，產出總單位成本 **`8,729.596608 TWD`**（其中材料成本桶 `8,111.896608 TWD`）。
3. **`luxigui #25`（交期偏移下的安全庫存與經濟訂購量）**：
   - 將 6 天計費延遲直接併入前置期（14 天偏移為 20 天），以 `lxg_safety_stock` 重算 95% 服務水準安全庫存為 **`237.6799` 件**、再訂購點 **`1,037.6799` 件**，並以 `lxg_eoq` 求出經濟訂購量 **`948.6833` 件**。
4. **`lanfuxian #28`（供應商履約淨暴險與 IFRS 9 ECL 準備金）**：
   - 將扣除 LD 後的合約淨暴險 **`1,576,000 TWD`** 送入 `lfx_ifrs9_stage`（判定 **Stage 1**）與 `lfx_ecl_loan`（PD 2.1%、LGD 45%、EIR 5.5%），即時提列 IFRS 9 預期信用損失準備金 **`14,470.5583 TWD`**（覆蓋率 **`0.9182%`**）。

```sql
WITH
ahp AS (
    SELECT sjy_ahp_weights('[[1,2,3,5],[0.5,1,2,4],[0.333333,0.5,1,2],[0.2,0.25,0.5,1]]') AS res
),
topsis AS (
    SELECT sjy_topsis_rank(
        '[{"id":"SUP-TW-ALPHA","scores":[96,12850,95,88]},{"id":"SUP-JP-BETA","scores":[98,13900,97,92]},{"id":"SUP-VN-GAMMA","scores":[84,11600,82,74]}]',
        (SELECT (res->'weights')::text FROM ahp),
        '[true,false,true,true]'
    ) AS res
),
awarded_tco AS (
    SELECT sjy_supplier_tco(12500, 12000, 3600000, 250, 450, 32000, 60, 750) AS res
),
ld AS (
    SELECT sjy_liquidated_damages(160000000, 9, 3, 25, 500) AS res
),
bom_cost AS (
    SELECT kw_cost_rollup(
        '[{"parent":"EV-PACK-30","child":"MOD-CELL","qty":4,"scrap_rate":0.01},{"parent":"MOD-CELL","child":"CELL-LFP","qty":12,"scrap_rate":0.02},{"parent":"MOD-CELL","child":"BMS-CTRL","qty":1,"scrap_rate":0.0}]'::jsonb,
        jsonb_build_array(
            jsonb_build_object('item','CELL-LFP','material', ROUND(((SELECT (res->>'effective_unit_tco_cents')::numeric FROM awarded_tco) / 100.0), 2),'currency','TWD','commodity','LITHIUM'),
            jsonb_build_object('item','BMS-CTRL','material', 420.0,'currency','TWD','commodity','IC'),
            jsonb_build_object('item','EV-PACK-30','subcontract', 180.0,'currency','TWD','list_price', 9800.0)
        ),
        '[{"item":"MOD-CELL","work_center":"WC-WELD","run_hours_per_unit":0.5,"labor_rate":90,"overhead_rate":45},{"item":"EV-PACK-30","work_center":"WC-ASSY","run_hours_per_unit":1.0,"labor_rate":110,"overhead_rate":55}]'::jsonb,
        DATE '2026-12-22',
        '{}'::jsonb
    )->'items'->'EV-PACK-30' AS res
),
inv_policy AS (
    SELECT
        lxg_safety_stock(40, 8, 14 + (SELECT (res->>'chargeable_days')::numeric FROM ld), 3.5, 0.95) AS ss,
        lxg_eoq(12000, 1800, 48, ROUND(((SELECT (res->>'effective_unit_tco_cents')::numeric FROM awarded_tco) / 100.0), 2)) AS eoq
),
credit_ecl AS (
    SELECT
        lfx_ifrs9_stage(9, 0.012, 0.021, 2.0, 100, false) AS stage,
        lfx_ecl_loan((SELECT (res->>'net_contract_payable_cents')::double precision / 100.0 FROM ld), 0.021, 0.072, 0.45, 0.055, 1, 18) AS ecl
)
SELECT
    (SELECT res->>'best_id' FROM topsis) AS winner,
    (SELECT res->>'total_unit_cost' FROM bom_cost) AS ev_pack_unit_cost,
    (SELECT ss->>'safety_stock' FROM inv_policy) AS shifted_safety_stock,
    (SELECT ecl->>'ecl' FROM credit_ecl) AS ifrs9_ecl_reserve;
```

## 開源專案與發佈資訊

- **GitHub 原始碼**：[bunko666-cloud/shanjiaoyu](https://github.com/bunko666-cloud/shanjiaoyu)（MIT 授權）
- **v0.1.0 Release 預編譯二進位**：[v0.1.0 Release（Linux x86_64 PostgreSQL 19 `.so` 套件 ＋ 獨立 CLI ＋ SHA-256 校驗檔）](https://github.com/bunko666-cloud/shanjiaoyu/releases/tag/v0.1.0)
- **品質驗證總結**：`cargo test` 16 / 16 通過（0 warnings）、`pg_proc` 15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`、非法參數 8 / 8 SQLSTATE `22023`、PG 19.0 與 CLI 15 / 15 位元一致、`ldd` 0 OpenSSL。
