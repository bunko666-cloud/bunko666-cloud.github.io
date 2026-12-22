---
title: "台灣熊鷹 xiongying 0.1.0：在 PostgreSQL 19 記憶體內完成 SPC 良率管制、右設限 Weibull 剩餘壽命與產線最佳排程，四擴充單一 SQL CTE 貫通智慧工廠閉環"
date: 2026-12-22T11:10:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "SPC", "Weibull", "OEE", "產線排程", "台灣熊鷹", "xiongying", "寬尾鳳蝶", "綠蠵龜", "台灣紫斑蝶"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 27 號純 Rust 擴充套件台灣熊鷹（xiongying 0.1.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 xy_* 純函式，在 PostgreSQL 19 記憶體內直接運算製程能力 Cp/Cpk/Pp/Ppk/Cpm、Xbar-R、EWMA、CUSUM、Western Electric 異常規則、OEE、右設限 Weibull 可靠度與 RUL、MTBF 可用度、Johnson 雙機排程、單機派工、RPW 產線平衡與報廢碳排財務衝擊。"
cover:
  image: "/images/xiongying/xiongying-hero.jpg"
  alt: "台灣熊鷹 xiongying：PostgreSQL 19 純 Rust 製造 SPC 良率、Weibull 可靠度與產線排程引擎"
---

在謙哥帶領下陸續完成第 23 號**寬尾鳳蝶（`kuanwei`）**多階 BOM 與標準成本滾算、第 24 號**台灣紫斑蝶（`zibandie`）**產品碳足跡與 EU CBAM 試算，以及第 25 號**綠蠵龜（`luxigui`）**安全庫存、多倉調撥與台灣多站 CVRP 派車之後，台灣製造與半導體業還缺最硬核的一層：**工廠現場的製程良率監控（SPC）、設備可靠度預測（Weibull RUL）與產線排程（Scheduling）**。

實務上，工廠現場的 MES 量測值、機台停機紀錄與工單派工表早已落地在 PostgreSQL，但品管工程師仍必須把資料匯出到 Minitab 算 Cpk 與管制圖，設備工程師另開 Weibull 軟體估計主軸剩餘壽命，生管人員再用試算表人工調整雙機換線順序，導致品質、維修、排程與財務碳排四張報表永遠各算各的。**台灣熊鷹（`xiongying`）0.1.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 27 號成員（系列累計 **27 隻台灣野生動物、641 支函式**），取名自盤旋在台灣中海拔原始林上空、以銳利鷹眼俯瞰山谷的留鳥猛禽台灣熊鷹，將製造現場三大核心引擎收斂為 15 支純 Rust 記憶體內函式：

- **`xiongying-core`**：純 Rust 零外部數學庫實作，內建 Abramowitz-Stegun 常態 CDF、Acklam 逆常態（精度優於 1.15e-9）、Lanczos Gamma 函式、Johnson 序號調整與 Bernard 中位秩右設限 Weibull 迴歸、卡方 95% 信賴區間，以及 Kahn 拓撲環路偵測與 Helgeson-Birnie RPW 產線平衡。
- **`xiongying-pg`**（`pgrx 0.19.5`，`xiongying.so` 3.7 MiB）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `xy_*` 純函式；非法上下界、子群超界、循環相依工序、無效派工規則或不足 2 筆非設限失效點，一律拋出標準 PostgreSQL SQLSTATE `22023`。
- **`xiongying-cli`**（獨立執行檔 `xiongying` 1.3 MiB）：與 PG 19 共用同一顆 `xiongying-core`，15 支函式與 PostgreSQL 19.0 實測輸出 **15 / 15 位元一致**；兩者經 `ldd` 驗證僅動態連結 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![台灣熊鷹 xiongying Logo](/images/xiongying/xiongying-logo.png)

## 四大模組與 15 支純函式（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果，15 支 `xy_*` 函式全數通過純度與平行安全驗證：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 版本識別 | `xy_version() → text` | 回傳核心版本號（`xiongying 0.1.0`） |
| 2 | 統計製程管制 SPC | `xy_capability(values float8[], lsl, usl, subgroup_size int4) → jsonb` | 計算 Cp、Cpk、Pp、Ppk、Taguchi Cpm、組內與整體標準差 σ、預期不良率 PPM、良率百分比與等級 |
| 3 | 統計製程管制 SPC | `xy_xbar_r(subgroups_json jsonb) → jsonb` | 支援子群大小 n = 2 至 10 的標準 ASTM/AIAG 常數（A2、D3、D4、d2），輸出雙圖控制界線、σ 估計與超界索引 |
| 4 | 統計製程管制 SPC | `xy_ewma(values float8[], target, sigma, lambda, l_factor) → jsonb` | 精確時變控制界線指數加權移動平均管制圖，快速偵測 0.5σ 至 1.5σ 微小製程飄移 |
| 5 | 統計製程管制 SPC | `xy_cusum(values float8[], target, sigma, k_slack, h_limit) → jsonb` | 雙側表格型累積和管制圖（C+ 與 C-），輸出首次偏移點、偏移方向（upward／downward／both）與最大累積量 |
| 6 | 統計製程管制 SPC | `xy_we_rules(values float8[], cl, sigma) → jsonb` | Western Electric Rules 1 至 4 逐條違規偵測（±3σ、2/3 超 ±2σ、4/5 超 ±1σ、連 8 點同側）與不重複告警索引 |
| 7 | 設備效率與六標準差 | `xy_oee(planned_min, downtime_min, ideal_cycle_sec, total_units, good_units) → jsonb` | 設備綜合效率 OEE 拆解（稼動率 × 性能率 × 良率）、報廢率與三大損失分鐘數 |
| 8 | 設備可靠度 Weibull | `xy_weibull_fit(failure_times float8[], censored_flags bool[]) → jsonb` | 兩參數 Weibull 擬合（支援右設限未失效機台），輸出形狀參數 β、特徵壽命 η、MTTF、B10、B50、R² 與失效模式 |
| 9 | 設備可靠度 Weibull | `xy_weibull_rul(beta, eta, current_age, target_reliability) → jsonb` | 給定已運轉時數之條件存活率、中位剩餘壽命（median RUL）、達目標可靠度時間、瞬時失效率與保養建議 |
| 10 | 設備可靠度 Weibull | `xy_mtbf_availability(uptime_hours float8[], downtime_hours float8[]) → jsonb` | 平均故障間隔 MTBF、平均修復時間 MTTR、固有可用度、失效率與卡方 95% 雙側信賴區間 |
| 11 | 產線排程與平衡 | `xy_flowshop_johnson(jobs_json jsonb) → jsonb` | Johnson 雙機最佳排程演算法，最小化總完工時間 makespan，回傳 M2 閒置時間、雙機稼動率與逐工單起迄甘特表 |
| 12 | 產線排程與平衡 | `xy_dispatch_schedule(jobs_json jsonb, rule text) → jsonb` | 單機派工規則（SPT、EDD、WSPT、CR），計算平均流程時間、總延遲、加權完工時間、遲交筆數與準時達交率 OTD |
| 13 | 產線排程與平衡 | `xy_line_balance(tasks_json jsonb, takt_time float8) → jsonb` | RPW 產線平衡含前後工序 DAG 環路偵測，輸出工作站配置、理論最少站數、平衡效率、平衡延遲與平滑指數 |
| 14 | 設備效率與六標準差 | `xy_dpmo_sigma(defects int8, units int8, opportunities_per_unit int4) → jsonb` | 六標準差 DPU、DPO、DPMO、滾動直通率 RTY、短期與 1.5σ 位移西格瑪等級（3.4 DPMO 對應 6.0σ） |
| 15 | 品質成本與碳排衝擊 | `xy_scrap_carbon_impact(good_units, scrap_units, unit_cost_twd, unit_co2e_kg, rework_rate, rework_cost_twd) → jsonb` | 直通良率 FPY、重工後有效良率、報廢與重工金額、浪費碳排 kgCO2e，以及良率改善 50% 可省金額與減碳量 |

## PostgreSQL 19.0 4-Worker 平行查詢實測效能

由於 15 支函式皆標記為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 查詢最佳化器可直接啟動 `Parallel Seq Scan` 與 `Gather (Workers Launched: 4)`。我們在 `UNLOGGED TABLE` 上以 5 次中位數實測單工（`max_parallel_workers_per_gather = 0`）與 4-Worker 平行查詢對比：

| 運算項目 | 資料規模 | 單核（0 Workers） | 4-Worker 平行查詢 | 實測加速倍率 |
|---|---:|---:|---:|---:|
| `xy_capability` | 50,000 批（每批 15 至 25 筆） | 539.27 ms | 114.62 ms | **4.70×** |
| `xy_weibull_fit` + `xy_weibull_rul` | 10,000 台機台 | 163.19 ms | 39.92 ms | **4.09×** |
| `xy_flowshop_johnson` | 10,000 組雙機工單 | 181.14 ms | 46.43 ms | **3.90×** |

![台灣熊鷹 PostgreSQL 19.0 4-Worker 平行加速實測](/images/xiongying/xiongying-bench-chart.png)

## 四擴充單一 SQL CTE 實戰：工廠現場到歐盟 CBAM 端到端閉環

這正是台灣野生動物系列「原生 `jsonb` 匯流排」的實戰威力：從多階 BOM 成本滾算（#23 寬尾鳳蝶 `kuanwei`）與產品碳足跡（#24 台灣紫斑蝶 `zibandie`）出發，直接流入工廠現場的排程、SPC 良率、Weibull 預防保養、OEE 與報廢財務／碳排衝擊（#27 台灣熊鷹 `xiongying`），再銜接成品安全庫存與台灣五站 CVRP 派車（#25 綠蠵龜 `luxigui`）與歐盟 CBAM 碳費結算，**全程在 PostgreSQL 19.0 記憶體內一條 SQL CTE 完成**：

```sql
WITH shared_bom AS (
  SELECT '[
    {"parent":"EV-PACK","child":"MOD-CELL","qty":4,"scrap_rate":0.02,"eff_from":"2026-01-01","eff_to":"2026-12-31"},
    {"parent":"EV-PACK","child":"WIRE-CU","qty":2,"scrap_rate":0.05,"eff_from":"2026-01-01","eff_to":"2026-12-31"},
    {"parent":"MOD-CELL","child":"CELL-LFP","qty":12,"scrap_rate":0.00,"eff_from":"2026-01-01","eff_to":"2026-12-31"}
  ]'::jsonb AS bom
),
kw_cost AS (
  SELECT kw_cost_rollup(
    b.bom,
    '[{"item":"CELL-LFP","material":100,"currency":"TWD","commodity":"LITHIUM"},
      {"item":"WIRE-CU","material":20,"currency":"TWD","commodity":"COPPER"},
      {"item":"EV-PACK","subcontract":150,"currency":"TWD","list_price":7500}]'::jsonb,
    '[{"item":"MOD-CELL","work_center":"WC-WELD","run_hours_per_unit":0.5,"labor_rate":80,"overhead_rate":40},
      {"item":"EV-PACK","work_center":"WC-ASSY","run_hours_per_unit":1.0,"labor_rate":100,"overhead_rate":50}]'::jsonb,
    DATE '2026-12-22', '{}'::jsonb
  )->'items'->'EV-PACK' AS ev_cost
  FROM shared_bom b
),
zbd_pcf AS (
  SELECT zbd_bom_pcf(
    b.bom,
    '[{"item":"CELL-LFP","material_ef":8.5,"process_kwh":1.2,"grid_ef":0.494},
      {"item":"WIRE-CU","material_ef":3.2},
      {"item":"MOD-CELL","process_kwh":4.0,"grid_ef":0.494,"process_co2e":1.5},
      {"item":"EV-PACK","material_ef":42.0,"process_kwh":12.0,"grid_ef":0.494,"process_co2e":4.5}]'::jsonb
  )->'items'->'EV-PACK' AS ev_pcf
  FROM shared_bom b
),
xy_ops AS (
  SELECT
    xy_flowshop_johnson('[
      {"id":"WO-A1","m1":4.5,"m2":6.0},{"id":"WO-A2","m1":7.0,"m2":3.5},
      {"id":"WO-A3","m1":2.5,"m2":5.5},{"id":"WO-A4","m1":8.0,"m2":4.0},
      {"id":"WO-A5","m1":5.0,"m2":7.5},{"id":"WO-A6","m1":6.5,"m2":2.0}
    ]'::jsonb) AS flowshop,
    xy_capability(
      ARRAY[2.01,1.99,2.02,2.00,1.98,2.01,2.00,1.99,2.03,2.01,1.99,2.00,2.02,1.98,2.01,2.00,2.01,1.99,2.02,2.00],
      1.92, 2.08, 5
    ) AS spc_cap,
    xy_weibull_fit(
      ARRAY[820.0,1040.0,1210.0,1380.0,1510.0,1640.0,1790.0,1960.0],
      ARRAY[false,false,true,false,false,true,false,false]
    ) AS weib_fit,
    xy_oee(480.0, 36.0, 24.0, 1000, 956) AS shift_oee
),
xy_rul_and_scrap AS (
  SELECT
    o.*,
    xy_weibull_rul((o.weib_fit->>'beta')::float8, (o.weib_fit->>'eta')::float8, 1350.0, 0.90) AS weib_rul,
    xy_scrap_carbon_impact(
      956, (o.shift_oee->>'scrap_units')::bigint,
      (c.ev_cost->>'total_unit_cost')::float8,
      (p.ev_pcf->>'unit_pcf_kg_co2e')::float8, 0.25, 650.0
    ) AS scrap_impact
  FROM xy_ops o, kw_cost c, zbd_pcf p
),
lxg_dist AS (
  SELECT
    lxg_safety_stock(180, 28, 3, 0.5, 0.95) AS ss,
    lxg_vrp_clarke_wright(
      '{"id":"TXG-DC","lat":24.1477,"lon":120.6736}'::jsonb,
      '[{"id":"TPE","lat":25.0330,"lon":121.5654,"weight_kg":950},
        {"id":"TYN","lat":24.9936,"lon":121.3010,"weight_kg":650},
        {"id":"HSZ","lat":24.8138,"lon":120.9675,"weight_kg":550},
        {"id":"TNN","lat":22.9999,"lon":120.2269,"weight_kg":850},
        {"id":"KHH","lat":22.6273,"lon":120.3014,"weight_kg":1100}]'::jsonb,
      2500, 650
    ) AS vrp
),
zbd_cbam AS (
  SELECT zbd_cbam_calc(jsonb_build_object(
    'product', 'EV-PACK', 'export_tonnes', 2000,
    'direct_embedded_tco2e_per_t', round(((p.ev_pcf->>'unit_pcf_kg_co2e')::numeric / 250.0) * 0.80, 4),
    'indirect_embedded_tco2e_per_t', round(((p.ev_pcf->>'unit_pcf_kg_co2e')::numeric / 250.0) * 0.20, 4),
    'eu_benchmark_tco2e_per_t', 1.20, 'cbam_phase_in_pct', 0.025,
    'eu_ets_price_eur', 75.0, 'origin_carbon_price_twd', 100.0,
    'fx_twd_per_eur', 35.0, 'include_indirect', true
  )) AS cbam
  FROM zbd_pcf p
)
SELECT c.ev_cost->>'total_unit_cost' AS unit_cost, x.flowshop->>'makespan' AS makespan,
       x.spc_cap->>'cpk' AS cpk, x.weib_rul->>'recommended_action' AS pm_action,
       x.shift_oee->>'oee_pct' AS oee_pct, x.scrap_impact->>'total_quality_loss_twd' AS quality_loss_twd,
       l.vrp->>'total_distance_km' AS vrp_km, z.cbam->>'net_cbam_payable_twd' AS cbam_twd
FROM kw_cost c, xy_rul_and_scrap x, lxg_dist l, zbd_cbam z;
```

本機 PostgreSQL 19.0 實機輸出關鍵結果如下：

1. **第一棒：寬尾鳳蝶（`kuanwei` #23）與台灣紫斑蝶（`zibandie` #24）** — 同一張 `EV-PACK` BOM 滾算出單位標準成本 **5,482.80 TWD**、單位搖籃到大門碳足跡 **518.71 kgCO2e**。
2. **第二棒：台灣熊鷹（`xiongying` #27）** —
   - **Johnson 雙機排程**（`xy_flowshop_johnson`）：6 張工單最佳排序 `WO-A3 → WO-A1 → WO-A5 → WO-A4 → WO-A2 → WO-A6`，總完工時間 **35.5 hr**、M2 閒置 **7.0 hr**、雙機利用率 **87.32%**。
   - **製程能力 SPC**（`xy_capability`）：雷射焊道量測 20 筆算出 **Cp = 1.6540、Cpk = 1.5920**（`capable`），預期不良率僅 **0.0131 PPM**。
   - **右設限 Weibull 與 RUL**（`xy_weibull_fit` + `xy_weibull_rul`）：擬合出磨耗型曲線 **β = 3.3306、η = 1,698.74 hr、B10 = 864.35 hr（R² = 0.9853）**；主軸運轉至 1,350 hr 時存活率 **62.80%**、中位剩餘壽命 **425.39 hr**、90% 條件可靠度剩餘視窗 **85.34 hr**，系統自動標記 **`schedule_pm`** 觸發預防保養。
   - **OEE 與報廢碳排衝擊**（`xy_oee` + `xy_scrap_carbon_impact`）：當班稼動率 **92.50%** × 性能率 **90.09%** × 良率 **95.60%** = **OEE 79.67%**（44 件不良中 11 件可重工、33 件最終報廢，有效良率 **96.70%**）；直吃 `kuanwei` 成本與 `zibandie` 碳足跡後，算出當班報廢成本 **180,932.40 TWD**、重工成本 **7,150.00 TWD**、品質總損失 **188,082.40 TWD** 與浪費碳排 **17,117.57 kgCO2e（17.12 tCO2e）**；若將良率損失改善 50%，單班即可省下 **94,041.20 TWD** 並減少 **8,558.79 kgCO2e**。
3. **第三棒：綠蠵龜（`luxigui` #25）** — 接手計算成品安全庫存 **168.16 件**（再訂購點 ROP **708.16 件**），並以台灣 5 站 CVRP 派車將總里程由直派 1,271.10 km 壓縮至 **630.35 km（省下 50.41%，570.44 tonne-km）**。
4. **第四棒：台灣紫斑蝶（`zibandie` #24）** — 結算 2,000 公噸出口歐盟之淨應付 CBAM 碳費 **130,564.14 EUR（4,569,744.99 TWD）**，完整閉環工廠良率、設備壽命、物流派車與跨境碳關稅。

![台灣熊鷹四擴充單一 SQL CTE 工廠現場閉環實測](/images/xiongying/xiongying-factory-chain-chart.png)

## 開源下載與驗證指令

- **GitHub 儲存庫**：[bunko666-cloud/xiongying](https://github.com/bunko666-cloud/xiongying)
- **Release 執行檔**：[xiongying v0.1.0 Release（Linux x86_64 PG 19 擴充套件與獨立 CLI）](https://github.com/bunko666-cloud/xiongying/releases/tag/v0.1.0)
- **驗證摘要**：`RUSTFLAGS="-D warnings" cargo test -p xiongying-core -p xiongying-cli` 16/16 全過；`ldd` 檢查 0 OpenSSL；`tests/pg19_verify.sql` 15/15 `IMMUTABLE + PARALLEL SAFE + STRICT` 與 6/6 SQLSTATE `22023` 全過；PG 19.0 與 `xiongying` CLI **15/15 位元一致（`PARITY_OK: 15/15`）**。

```sql
CREATE EXTENSION xiongying;
SELECT xy_version();
```
