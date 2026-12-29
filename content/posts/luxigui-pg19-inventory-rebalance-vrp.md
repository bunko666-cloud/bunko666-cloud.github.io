---
title: "綠蠵龜 luxigui 0.2.0：在 PostgreSQL 19 記憶體內完成安全庫存、多倉調撥與台灣多站 CVRP 路徑規劃，四擴充單一 SQL CTE 打通供應鏈成本與碳排閉環"
date: 2026-12-22T09:15:00+08:00
lastmod: 2026-12-29T20:40:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "庫存優化", "VRP", "供應鏈", "綠蠵龜", "luxigui", "寬尾鳳蝶", "台灣紫斑蝶", "黃喉貂"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 25 號純 Rust 擴充套件綠蠵龜（luxigui 0.2.0），以 15 支全數 IMMUTABLE + PARALLEL SAFE + STRICT 的 lxg_* 純函式與 i128 定點守恆引擎，在 PostgreSQL 19 記憶體內完成安全庫存與 ROP、Wilson EOQ、ABC/XYZ 九格矩陣、FIFO/FEFO 庫齡、最低成本多倉調撥、Clarke-Wright + 2-opt 台灣多站 CVRP 配送路徑（直出 ISO 14083 載重延噸公里）與長鞭效應壓力測試。"
cover:
  image: "/images/luxigui/luxigui-hero.jpg"
  alt: "綠蠵龜 luxigui：PostgreSQL 19 純 Rust 庫存優化、多倉調撥與 CVRP 配送路徑引擎"
---

在謙哥帶領下完成第 23 號**寬尾鳳蝶（`kuanwei`）**多階 BOM 與分期 MRP，以及第 24 號**台灣紫斑蝶（`zibandie`）**ESG 碳盤查與 EU CBAM 聯算之後，製造業與配銷業現場還差最後一塊關鍵拼圖：**貨做出來之後，安全庫存要留多少、各區域倉庫怎麼最低成本調撥、貨車怎麼排台灣多站配送路線，以及每一趟車的實際載重延噸公里如何無縫回灌 Scope 3 碳排與損益表**。

傳統做法往往把 MRP 留在 ERP、安全庫存交給 Excel、多倉調撥靠人工經驗、配送路徑外包給昂貴的雲端派車 API，最後運費與 Scope 3 碳排永遠對不起來。**綠蠵龜（`luxigui`）0.2.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 25 號成員（累計 25 隻台灣野生動物、611 支函式），取名自跨海精準導航的小琉球與澎湖綠蠵龜，將整套庫存優化、多倉調撥與有容量限制車輛路徑問題（CVRP）收斂成 15 支純 Rust 記憶體內函式：

- **`luxigui-core`**：核心數值與守恆邏輯採 `i128` 六位小數定點算術（`SCALE = 1,000,000`，half-up 進位），搭配 Acklam 高精度逆常態分位數、確定性最低成本跨倉調撥、最大餘數法（Largest-Remainder）缺貨比例分攤，以及 Clarke-Wright Savings 加 2-opt 路徑優化。
- **`luxigui-pg`**（`pgrx 0.19.5`，`luxigui.so` 4.0 MiB）：導出 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `lxg_*` 純函式；非法 JSON、負需求、超界服務水準、單站超載或超里程等異常一律拋出標準 SQLSTATE `22023`。
- **`luxigui-cli`**（獨立執行檔 `luxigui` 1.6 MiB）：與 PG 19 共用同一顆 `luxigui-core`，15 支函式與 PostgreSQL 19.0 實測輸出 **100% 位元一致**；兩者經 `ldd` 驗證僅動態連結 `libc.so.6`、`libm.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

## 五大模組與 15 支純函式（15 / 15 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果，15 支 `lxg_*` 函式全數通過純度與平行安全驗證：

| 編號 | 模組 | 函式簽章 | 核心能力 |
|---:|---|---|---|
| 1 | 安全庫存與補貨 | `lxg_safety_stock(demand_mean, demand_std, lead_time_days, lead_time_std, service_level) → jsonb` | Acklam 精確逆常態 z-score（服務水準 0.5 至 0.9999）、需求與交期雙重變異安全庫存、ROP 與單週期預期缺貨量 |
| 2 | 安全庫存與補貨 | `lxg_eoq(annual_demand, ordering_cost, holding_cost_per_unit, unit_price) → jsonb` | Wilson 經濟訂購量 EOQ、年訂購次數、補貨週期天數與訂購／持有／採購總成本拆解 |
| 3 | 安全庫存與補貨 | `lxg_rop_policy(sku_payload jsonb) → jsonb` | 支援 `(s, Q)` 連續盤點與 `(R, S)` 定期盤點，計算淨庫存部位、補貨觸發與 MOQ／倍數取整建議量 |
| 4 | ABC/XYZ 與庫齡 | `lxg_abc_xyz(items jsonb) → jsonb` | Pareto 80/95/100 價值分級 × 變異係數 CV（0.5 / 1.0）九格矩陣 `AX` 至 `CZ` 與對應補貨策略 |
| 5 | ABC/XYZ 與庫齡 | `lxg_inventory_aging(lots jsonb, as_of_date text, buckets_days jsonb) → jsonb` | 自訂天數區間（如 `[30, 60, 90, 180]`）FIFO/FEFO 批次庫齡、加權平均庫齡、呆滯／過期／30 天內到期風險金額 |
| 6 | ABC/XYZ 與庫齡 | `lxg_turnover_metrics(cogs, avg_inventory, period_days) → jsonb` | 存貨週轉率、年化週轉次數、存貨週轉天數 DIO 與 GMROI 換算係數 |
| 7 | 多倉調撥與分攤 | `lxg_rebalance_warehouses(warehouses jsonb, transfer_costs jsonb) → jsonb` | 確定性最低單位運費跨倉調撥，嚴格保證全網總庫存 `i128` 守恆（`inventory_conserved = true`）並計算調撥前後覆蓋率 |
| 8 | 多倉調撥與分攤 | `lxg_alloc_shortage(available_qty, orders jsonb, rule text) → jsonb` | 缺貨分攤支援 `priority` 嚴格順位、`due_date` 最早交期與 `proportional` 最大餘數整數守恆分攤 |
| 9 | CVRP 路徑與裝載 | `lxg_haversine_km(lat1, lon1, lat2, lon2) → numeric` | WGS-84 地球平均半徑 6371.0088 km 大圓距離，確定性定點輸出 |
| 10 | CVRP 路徑與裝載 | `lxg_vrp_clarke_wright(depot, stops, vehicle_capacity, max_route_km) → jsonb` | Clarke-Wright Savings + 2-opt 路徑優化，自動擇優卸貨方向並輸出 ISO 14083 載重延噸公里 `total_tonne_km` |
| 11 | CVRP 路徑與裝載 | `lxg_route_eta(route jsonb, avg_speed_kmh, stop_service_min) → jsonb` | 逐站累積到達／離開分鐘數、返倉距離與總工時估算 |
| 12 | CVRP 路徑與裝載 | `lxg_bin_pack_3d_weight(items jsonb, max_weight_kg, max_volume_l) → jsonb` | First-Fit Decreasing 重量與容積雙重限制棧板／貨車裝載規劃與雙維利用率 |
| 13 | 供應鏈壓力測試 | `lxg_bullwhip_index(demand_series jsonb, order_series jsonb) → jsonb` | 長鞭效應變異放大倍率 `Var(orders) / Var(demand)`、CV 比值與風險分級 |
| 14 | 供應鏈壓力測試 | `lxg_supply_risk_score(suppliers jsonb) → jsonb` | 供應商採購集中度 HHI、單一來源警戒、加權 OTIF 達交率、交期波動與 0 至 100 綜合風險分數 |
| 15 | 版本識別 | `lxg_version() → text` | 回傳 `luxigui 0.2.0` |

## PostgreSQL 19.0 平行查詢實測效能

由於 15 支函式全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 在實機掃描 50,000 筆 SKU、10,000 組多倉網路與 2,000 批次台灣 15 站 VRP 時，能直接啟動 4-Worker Gather 平行計畫（`Workers Launched: 4`）：

![綠蠵龜 PostgreSQL 19.0 平行查詢實測效能基準](/images/luxigui/luxigui-bench-chart.png)

| 測試項目 | 資料規模 | 1-Worker（ms） | 4-Worker 並行（ms） | 實測加速比 | 吞吐量 |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `lxg_safety_stock` 安全庫存與 ROP | 50,000 SKUs | 333.809 | 81.053 | 4.12× | 616,880 SKUs/sec |
| `lxg_rebalance_warehouses` 多倉調撥 | 10,000 多倉網路 | 259.956 | 59.610 | 4.36× | 167,757 網路/sec |
| `lxg_vrp_clarke_wright` 台灣 15 站 VRP | 2,000 批次（30,000 站次） | 106.440 | 27.877 | 3.82× | 71,744 批次/sec |

## 四擴充單一 SQL CTE：寬尾鳳蝶 × 綠蠵龜 × 台灣紫斑蝶 × 黃喉貂

為了驗證實戰串接能力，我們直接在 PostgreSQL 19.0 用**同一條 SQL CTE** 串起四套純 Rust 擴充：先由 **寬尾鳳蝶（`kuanwei` #23）** 算出 `EV-PACK` 淨需求 160 組（展算 `MOD-CELL` 計畫訂單 600、`CELL-LFP` 計畫訂單 6,400），接著交給 **綠蠵龜（`luxigui` #25）** 算出安全庫存 57.0031 單位、將台中總倉 110 單位跨倉調撥至台北與高雄（覆蓋率由 58.49% 升至 100%，全網總庫存嚴格守恆 335 = 335），再以台中總倉（`TXG-DC`）為起點規劃新竹、桃園、台北、台南、高雄 5 站 CVRP 配送路線，直接把精確載重延噸公里 **570.44 tonne-km** 餵給 **台灣紫斑蝶（`zibandie` #24）** 計算 Scope 3 貨運碳排 **54.76224 kgCO2e**，最後由 **黃喉貂（`huanghoudiao` #18）** 輸出零殘差財務差異瀑布：

![綠蠵龜台灣 VRP 配送路徑與四擴充供應鏈財務碳排閉環](/images/luxigui/luxigui-vrp-chain-chart.png)

```sql
WITH
mrp AS (
  SELECT kw_mrp_net(
    '[{"parent":"EV-PACK","child":"MOD-CELL","qty":4},{"parent":"MOD-CELL","child":"CELL-LFP","qty":12}]'::jsonb,
    '[{"item":"EV-PACK","period":"2026-W52","qty":200}]'::jsonb,
    '[{"item":"EV-PACK","on_hand":40},{"item":"MOD-CELL","on_hand":100},{"item":"CELL-LFP","on_hand":800}]'::jsonb,
    '[{"item":"EV-PACK","lead_time_periods":1},{"item":"MOD-CELL","lead_time_periods":1},{"item":"CELL-LFP","lead_time_periods":1}]'::jsonb,
    '[{"item":"EV-PACK","policy":"L4L"},{"item":"MOD-CELL","policy":"FOQ","fixed_qty":200}]'::jsonb,
    '{"periods":["2026-W49","2026-W50","2026-W51","2026-W52"]}'::jsonb
  ) AS res
),
ss AS (
  SELECT lxg_safety_stock(50, 12, 4, 0.5, 0.95) AS res
),
rebal AS (
  SELECT lxg_rebalance_warehouses(
    '[{"warehouse_id":"WH-TPE","on_hand":30,"min_stock":90,"target_stock":110},
      {"warehouse_id":"WH-TXG","on_hand":260,"min_stock":80,"target_stock":120},
      {"warehouse_id":"WH-KHH","on_hand":45,"min_stock":95,"target_stock":115}]'::jsonb,
    '[{"from_wh":"WH-TXG","to_wh":"WH-TPE","unit_cost":14},
      {"from_wh":"WH-TXG","to_wh":"WH-KHH","unit_cost":16}]'::jsonb
  ) AS res
),
vrp AS (
  SELECT lxg_vrp_clarke_wright(
    '{"id":"TXG-DC","lat":24.1477,"lon":120.6736}'::jsonb,
    '[{"id":"TPE","lat":25.0330,"lon":121.5654,"weight_kg":950},
      {"id":"TYN","lat":24.9936,"lon":121.3010,"weight_kg":650},
      {"id":"HSZ","lat":24.8138,"lon":120.9675,"weight_kg":550},
      {"id":"TNN","lat":22.9999,"lon":120.2269,"weight_kg":850},
      {"id":"KHH","lat":22.6273,"lon":120.3014,"weight_kg":1100}]'::jsonb,
    2500, 650
  ) AS res
),
carbon AS (
  SELECT zbd_scope3_rollup(
    jsonb_build_array(
      jsonb_build_object(
        'item_id', 'VRP-TW-DIST',
        'category', 'Cat4_Upstream_Distribution',
        'activity_qty', (vrp.res->>'total_tonne_km')::numeric,
        'emission_factor', 0.096,
        'unit', 'tonne-km'
      )
    )
  ) AS res FROM vrp
),
bridge AS (
  SELECT hhd_variance_bridge(
    jsonb_build_array(
      jsonb_build_object('item', 'Linehaul_Freight_km', 'base_qty', (vrp.res->>'naive_distance_km')::numeric, 'actual_qty', (vrp.res->>'total_distance_km')::numeric, 'base_price', 35, 'actual_price', 35),
      jsonb_build_object('item', 'Lateral_Transshipment_units', 'base_qty', 110, 'actual_qty', (rebal.res->>'total_transferred_qty')::numeric, 'base_price', 22, 'actual_price', round(((rebal.res->>'total_transfer_cost')::numeric / NULLIF((rebal.res->>'total_transferred_qty')::numeric, 0)), 4)),
      jsonb_build_object('item', 'Safety_Stock_Carrying_units', 'base_qty', 80, 'actual_qty', (ss.res->>'safety_stock')::numeric, 'base_price', 220, 'actual_price', 220),
      jsonb_build_object('item', 'Scope3_Freight_CO2e_kg', 'base_qty', round(((vrp.res->>'naive_distance_km')::numeric * 0.45 * 0.096), 2), 'actual_qty', (carbon.res->>'total_kg_co2e')::numeric, 'base_price', 3.0, 'actual_price', 3.0)
    )
  ) AS res FROM ss, rebal, vrp, carbon
)
SELECT mrp.res, ss.res, rebal.res, vrp.res, carbon.res, bridge.res
FROM mrp, ss, rebal, vrp, carbon, bridge;
```

實機執行關鍵結果如下：

- **台灣雙線 CVRP 派車**：北區線（`TXG-DC → HSZ → TYN → TPE → TXG-DC`，279.44 km、2,150 kg、裝載率 86%、259.86 tonne-km）與南區線（`TXG-DC → TNN → KHH → TXG-DC`，350.91 km、1,950 kg、裝載率 78%、310.58 tonne-km），合計里程 **630.35 km**（較點對點直派 1,271.10 km 省下 **640.75 km / 50.41%**），平均裝載率 **82%**。
- **貨運碳排直連**：`zbd_scope3_rollup` 吃下 `570.44 tonne-km` 精確載重延噸公里，算出 Scope 3 Cat.4 上游運輸碳排 **54.76224 kgCO2e**（`0.054762 tCO2e`）。
- **零殘差財務瀑布**：`hhd_variance_bridge` 顯示原計畫物流與持有總成本 **64,673.23 NTD** 經多倉調撥與 VRP 優化後降至 **36,407.22 NTD**，淨降本 **-28,266.01 NTD（-43.71%）**，且 `residual = 0.0` 完全配平。

## 專案資源與下載

- **GitHub 原始碼**：[bunko666-cloud/luxigui](https://github.com/bunko666-cloud/luxigui)
- **0.2.0 變更**：0.2.0 起，JSON 參數裡出現不認得的鍵會以 SQLSTATE 22023 報錯，訊息指出鍵名和可用的鍵；0.1.0 會默默忽略。從 0.1.0 升級：先換上 0.2.0 的檔案，再執行 ALTER EXTENSION luxigui UPDATE TO '0.2.0';（沒有 SQL 物件變更）。
- **v0.2.0 預編譯版本（PG 19 擴充 + 獨立 CLI）**：[GitHub Release v0.2.0](https://github.com/bunko666-cloud/luxigui/releases/tag/v0.2.0)
- **完整開源家族總覽**：[開源與作品（25 隻台灣野生動物 PG 19 擴充 + 2 款台灣花卉）](/projects/)
