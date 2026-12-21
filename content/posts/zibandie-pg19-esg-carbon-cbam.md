---
title: "台灣紫斑蝶 zibandie 0.1.0：在 PostgreSQL 19 記憶體內完成 ISO 14064-1 碳盤查、多階 BOM 碳足跡、EU CBAM 與台灣碳費聯算，雙蝶直連四擴充財會核心"
date: 2026-12-22T07:30:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "ESG", "ISO 14064-1", "ISO 14067", "EU CBAM", "台灣碳費", "台灣紫斑蝶", "zibandie", "寬尾鳳蝶", "黃喉貂", "水獺"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 24 號純 Rust 擴充套件台灣紫斑蝶（zibandie 0.1.0），以 100% i128 定點毫克級引擎與 15 支 IMMUTABLE + PARALLEL SAFE 的 zbd_* 純函式，在 PostgreSQL 19 記憶體內完成 ISO 14064-1 組織碳盤查、與寬尾鳳蝶相容的多階 BOM 產品碳足跡（PCF）、2026 EU CBAM 與台灣碳費折抵聯算、集團碳邊界與 LMDI 三因子歸因、以及 PCAF DQR 與 IPCC 95% 不確定度傳播。"
cover:
  image: "/images/zibandie-hero.jpg"
  alt: "台灣紫斑蝶 zibandie：PostgreSQL 19 純 Rust 組織碳盤查、多階 BOM 碳足跡與 EU CBAM 引擎"
---

2026 年歐盟碳邊境調整機制（EU CBAM）正式邁入實質收費階段，台灣氣候變遷因應法碳費亦同步上路。對台灣製造業與出口集團而言，ESG 碳核算已不再是年底用試算表估算一頁永續報告書的公關作業，而是必須與 ERP 料表（BOM）、成本會計、毛利分析與集團合併報表對齊的**即時財務風險核心**。

然而實務上多數企業面臨四大斷層：**組織碳盤查與產品碳足跡各算各的**、**多階 BOM 良率損耗與浮點誤差導致查證對不平**、**台灣已繳碳費如何折抵 EU CBAM 憑證難以即時試算**，以及**碳成本衝擊無法直接回灌毛利率與集團合併報表**。

**台灣紫斑蝶（`zibandie`）0.1.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 24 號成員（取名自茂林紫蝶幽谷跨國遷徙蝶種，與第 23 號**寬尾鳳蝶 `kuanwei`** 組成「BOM 標準成本 × BOM 碳足跡 / CBAM」雙蝶連線）。延續全系列「純函式、讓運算貼近 PostgreSQL 記憶體內資料執行」的工程準則，採三層純 Rust 工作區封裝：

- **`zibandie-core`**：100% 採用 `i128` 定點運算（`SCALE = 1,000,000`，即 10^-6 kgCO2e = 1 mgCO2e），搭配最大餘數法（Largest-Remainder）與零殘差對帳，消除多階 BOM 滾算與聯產品分攤的浮點漂移。
- **`zibandie-pg`**（`pgrx 0.19.5`，`zibandie.so` 4.0 MB）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `zbd_*` 純函式；非法 JSON、循環 BOM、負值活動數據或超界百分比一律回傳標準 SQLSTATE `22023`。
- **`zibandie-cli`**（獨立執行檔 `zibandie` 1.5 MB）：與 PG 19 共用同一顆 `zibandie-core`，五大模組輸出 100% 位元一致 JSON；兩者經 `ldd` 實測僅相依 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

## 五大模組與 15 支純函式（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果，15 支 `zbd_*` 函式全數通過純度驗證：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 組織碳盤查 | `zbd_gwp100(gas text, mass_kg numeric) → numeric` | IPCC AR6 GWP100 精確換算（CO2=1、CH4_fossil=29.8、CH4_biogenic=27.0、N2O=273、SF6=24300、HFC134a=1530、R410A=2256、NF3=17400） |
| 2 | 組織碳盤查 | `zbd_scope1_calc(activities jsonb) → jsonb` | Scope 1 固定、移動、逸散、製程排放明細與分類彙總 |
| 3 | 組織碳盤查 | `zbd_scope2_dual(electricity jsonb) → jsonb` | Scope 2 地區別與市場別雙重報告，自動封頂 T-REC 與 PPA 綠電憑證，避免超額抵減 |
| 4 | 組織碳盤查 | `zbd_scope3_rollup(items jsonb) → jsonb` | Scope 3 類別彙總（支援採購、運輸 t-km、廢棄物）與熱點占比 |
| 5 | 組織碳盤查 | `zbd_org_inventory(payload jsonb) → jsonb` | ISO 14064-1 全範疇 S1 + S2 + S3 整合盤查、營收與單位碳強度、零殘差對帳旗標 |
| 6 | 多階 BOM 碳足跡 | `zbd_bom_pcf(bom jsonb, factors jsonb) → jsonb` | 與 `kuanwei` 相容之 DAG 多階 BOM 搖籃到大門碳足跡，精確計算 `1 / (1 - scrap_rate)` 良率放大並以 Kahn 拓撲排序偵測環路 |
| 7 | 多階 BOM 碳足跡 | `zbd_pcf_allocate(total_co2e, outputs, method) → jsonb` | ISO 14067 聯產品／副產品質量法或經濟價值法分攤，最大餘數法保證殘差恆為 0 |
| 8 | 多階 BOM 碳足跡 | `zbd_pcf_hotspots(pcf_result jsonb, top_n int) → jsonb` | 跨原物料與製程能源之碳排熱點 Pareto 排序與累積占比 |
| 9 | EU CBAM 與台灣碳費 | `zbd_cbam_calc(payload jsonb) → jsonb` | 歐盟 CBAM 直接與間接隱含排放、EU ETS 免費配額基準扣減（2026 年 2.5% 起逐年退場）、台灣已繳碳費依匯率自動折抵 |
| 10 | EU CBAM 與台灣碳費 | `zbd_tw_carbon_fee(emissions, tier, k, threshold) → jsonb` | 台灣氣候變遷因應法碳費試算（一般費率 300、自主減量計畫 B 100、計畫 A 50 TWD/tCO2e，含 25,000 tCO2e 免徵額與高碳洩漏 K 係數） |
| 11 | 集團邊界與歸因 | `zbd_group_boundary(entities jsonb, method text) → jsonb` | 營運控制權法（100% / 0%）與股權比例法集團合併碳邊界，無縫銜接 `shuita` 持股表 |
| 12 | 集團邊界與歸因 | `zbd_lmdi_bridge(base_segments, curr_segments) → jsonb` | 加法 LMDI-I 三因子拆解（營運規模 × 產品結構 × 排放強度），精確配平至 0 殘差 |
| 13 | 數據品質與查證 | `zbd_dqr_score(records jsonb) → jsonb` | PCAF / ISO 排放加權 DQR（1.0 至 5.0）分層占比與第三方查證就緒等級 |
| 14 | 數據品質與查證 | `zbd_uncertainty_95(sources jsonb) → jsonb` | IPCC Approach 1 誤差傳播，計算 95% 信賴區間上下界與各排放源變異貢獻度 |
| 15 | 版本識別 | `zbd_version() → text` | 回傳 `zibandie 0.1.0` |

## PostgreSQL 19.0 並行查詢實測效能

由於 15 支函式皆標記 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 可對 50,000 筆資料表直接啟動 4-Worker 並行掃描（`Workers Launched: 4`）：

![台灣紫斑蝶 PostgreSQL 19.0 並行查詢加速比](/images/zibandie-bench-chart.png)

| 測試項目 | 資料規模 | 單一 Worker（ms） | 4-Worker 並行（ms） | 實測加速比 | 吞吐量 |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `zbd_bom_pcf` 多階 BOM 碳足跡 | 50,000 SKUs | 2,214.120 | 477.195 | 4.64× | 104,779 SKUs/sec |
| `zbd_cbam_calc` 歐盟 CBAM 聯算 | 50,000 筆出口 | 461.702 | 99.914 | 4.62× | 500,430 筆/sec |
| `zbd_lmdi_bridge` LMDI 三因子歸因 | 10,000 事業部組 | 230.422 | 48.726 | 4.73× | 205,229 組/sec |

## 雙蝶連線：單一 SQL CTE 串通四套純 Rust 擴充

以 **寬尾鳳蝶（`kuanwei` #23）** 同一張 `EV-PACK` 多階 BOM 為起點，我們在單一 PostgreSQL 19.0 SQL CTE 內同時串接 **`kuanwei`（標準成本）× `zibandie`（BOM 碳足跡、台灣碳費與 EU CBAM）× `huanghoudiao`（毛利與 EBITDA 差異橋接）× `shuita`（集團未實現損益沖銷）**：

![雙蝶連線 EV-PACK 碳足跡熱點與 EU CBAM 毛利衝擊](/images/zibandie-integration-chart.png)

```sql
WITH
  shared_bom AS (
    SELECT '[
      {"parent":"EV-PACK","child":"MOD-CELL","qty":4,"scrap_rate":0},
      {"parent":"MOD-CELL","child":"CELL-LFP","qty":12,"scrap_rate":0.02},
      {"parent":"MOD-CELL","child":"WIRE-CU","qty":0.5,"scrap_rate":0.05}
    ]'::jsonb AS bom
  ),
  step1_cost AS (
    SELECT kw_cost_rollup(
      b.bom,
      '[{"item":"CELL-LFP","material":100,"currency":"TWD","commodity":"LITHIUM"},
        {"item":"WIRE-CU","material":20,"currency":"TWD","commodity":"COPPER"},
        {"item":"EV-PACK","subcontract":150,"currency":"TWD","list_price":7500}]'::jsonb,
      '[{"item":"MOD-CELL","work_center":"WC-WELD","run_hours_per_unit":0.5,"labor_rate":80,"overhead_rate":40},
        {"item":"EV-PACK","work_center":"WC-ASSY","run_hours_per_unit":1.0,"labor_rate":100,"overhead_rate":50}]'::jsonb,
      DATE '2026-06-01', '{}'::jsonb
    )->'items'->'EV-PACK' AS ev_cost
    FROM shared_bom b
  ),
  step2_pcf AS (
    SELECT zbd_bom_pcf(
      b.bom,
      '[{"item":"CELL-LFP","material_ef":8.5,"process_kwh":1.2,"grid_ef":0.494},
        {"item":"WIRE-CU","material_ef":3.2},
        {"item":"MOD-CELL","process_kwh":4.0,"grid_ef":0.494,"process_co2e":1.5},
        {"item":"EV-PACK","material_ef":42.0,"process_kwh":12.0,"grid_ef":0.494,"process_co2e":4.5}]'::jsonb
    ) AS pcf_all
    FROM shared_bom b
  ),
  step2_cbam AS (
    SELECT
      (p.pcf_all->'items'->'EV-PACK'->>'unit_pcf_kg_co2e')::numeric AS unit_pcf_kg,
      zbd_pcf_hotspots(p.pcf_all, 4) AS hotspots,
      zbd_tw_carbon_fee(60000, 'plan_b', 1.0, 25000) AS tw_fee,
      zbd_cbam_calc(jsonb_build_object(
        'product', 'EV-PACK',
        'export_tonnes', 2500,
        'direct_embedded_tco2e_per_t', round(((p.pcf_all->'items'->'EV-PACK'->>'unit_pcf_kg_co2e')::numeric / 250.0) * 0.80, 4),
        'indirect_embedded_tco2e_per_t', round(((p.pcf_all->'items'->'EV-PACK'->>'unit_pcf_kg_co2e')::numeric / 250.0) * 0.20, 4),
        'eu_benchmark_tco2e_per_t', 1.20,
        'cbam_phase_in_pct', 0.025,
        'eu_ets_price_eur', 75.0,
        'origin_carbon_price_twd', 100.0,
        'fx_twd_per_eur', 35.0,
        'include_indirect', true
      )) AS cbam
    FROM step2_pcf p
  ),
  step3_margin AS (
    SELECT
      (c.ev_cost->>'total_unit_cost')::numeric AS unit_std_cost_twd,
      round((cb.cbam->>'net_cbam_payable_twd')::numeric / 10000.0, 2) AS cbam_cost_per_unit_twd,
      hhd_variance_bridge(jsonb_build_array(
        jsonb_build_object(
          'item', 'EV-PACK-EU-EXPORT',
          'base_qty', 10000,
          'base_price', 7500 - (c.ev_cost->>'total_unit_cost')::numeric,
          'actual_qty', 10000,
          'actual_price', 7500 - (c.ev_cost->>'total_unit_cost')::numeric - round((cb.cbam->>'net_cbam_payable_twd')::numeric / 10000.0, 2)
        )
      )) AS margin_bridge
    FROM step1_cost c, step2_cbam cb
  ),
  step4_group AS (
    SELECT
      sht_unrealized_profit(75000000, 54780000, 0.20, 0.20, 'upstream', 0.80) AS upi,
      zbd_group_boundary('[
        {"entity_id":"HQ-TW-EV","ownership_pct":1.0,"has_operational_control":true,"scope1_tco2e":12000,"scope2_tco2e":18000,"scope3_tco2e":45000},
        {"entity_id":"SUB-CELL-80","ownership_pct":0.80,"has_operational_control":true,"scope1_tco2e":8000,"scope2_tco2e":15000,"scope3_tco2e":30000},
        {"entity_id":"JV-EU-PACK-40","ownership_pct":0.40,"has_operational_control":false,"scope1_tco2e":2000,"scope2_tco2e":3000,"scope3_tco2e":10000}
      ]'::jsonb, 'equity_share') AS eq_boundary
  )
SELECT
  m.unit_std_cost_twd,
  cb.unit_pcf_kg,
  cb.cbam->>'net_cbam_payable_eur' AS net_cbam_eur,
  cb.cbam->>'net_cbam_payable_twd' AS net_cbam_twd,
  m.cbam_cost_per_unit_twd,
  g.eq_boundary->>'total_consolidated_tco2e' AS group_eq_tco2e
FROM step2_cbam cb, step3_margin m, step4_group g;
```

實機 PostgreSQL 19.0 輸出關鍵數字如下：

1. **寬尾鳳蝶（`kuanwei` #23）**：`EV-PACK` 單位標準成本為 **5,478 TWD**，以售價 7,500 TWD 計算，出口 10,000 台之 CBAM 前毛利為 **20,220,000 TWD**（毛利率 **26.96%**）。
2. **台灣紫斑蝶（`zibandie` #24）**：同一張 BOM 算出 `EV-PACK` 單位搖籃到大門碳足跡為 **518.43 kgCO2e**，第一大減碳熱點 `CELL-LFP` 材料即佔 **80.31%**（416.33 kgCO2e）；出口歐盟 2,500 公噸需購買 **2,259.25 單位** CBAM 憑證，毛負債 **169,443.75 EUR**，自動折抵台灣自主減量計畫 B 已繳碳費 **6,455.00 EUR** 後，淨應付 EU CBAM 為 **162,988.75 EUR**（約 **5,704,606.24 TWD**，平均每台 **570.46 TWD**）。同期台灣廠區 60,000 tCO2e 依計畫 B（100 TWD/tCO2e，扣除 25,000 tCO2e 免徵門檻）之應繳台灣碳費為 **3,500,000 TWD**。
3. **黃喉貂（`huanghoudiao` #18）**：透過 `hhd_variance_bridge` 將每台 570.46 TWD 碳成本直接注入毛利橋接，10,000 台毛利由 20,220,000 TWD 壓縮至 **14,515,400 TWD**（毛利率由 **26.96%** 降至 **19.35%**，減損 **7.61 個百分點**，殘差 **0.0**）。
4. **水獺（`shuita` #19）× 台灣紫斑蝶（`zibandie` #24）**：集團內部交易未實現毛利沖銷（逆流 80% 子公司、期末存貨 20%、所得稅率 20%）算出未實現毛利 **4,044,000 TWD**、遞延所得稅資產 **808,800 TWD**、淨沖銷 **3,235,200 TWD**；同步以 `zbd_group_boundary('equity_share')` 依相同股權結構（母公司 100%、子公司 80%、歐盟合資廠 40%）合併出集團碳排總量 **123,400 tCO2e**。

## 開源與下載

- **GitHub 儲存庫**：[bunko666-cloud/zibandie](https://github.com/bunko666-cloud/zibandie)
- **v0.1.0 Release（Linux x86_64 PG 19 擴充與獨立 CLI）**：[v0.1.0 Release](https://github.com/bunko666-cloud/zibandie/releases/tag/v0.1.0)
- **授權條款**：Apache-2.0
