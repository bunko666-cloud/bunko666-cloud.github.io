---
title: "寬尾鳳蝶 kuanwei 0.2.0：在 PostgreSQL 19 記憶體內完成多階 BOM 展算、四桶標準成本滾算、分期 MRP 淨需求與三擴充財會直連"
date: 2026-12-22T07:10:00+08:00
lastmod: 2026-12-29T20:40:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "BOM", "標準成本滾算", "MRP", "製造業", "寬尾鳳蝶", "kuanwei", "黃喉貂", "水獺"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 23 號純 Rust 擴充套件寬尾鳳蝶（kuanwei 0.2.0），以 100% i128 定點引擎與 14 支 IMMUTABLE + PARALLEL SAFE 的 kw_* 純函式，在 PostgreSQL 19 記憶體內完成多階 BOM 展算、四桶標準成本滾算、分期 MRP 與 RCCP 瓶頸檢核、製造差異拆解，並在單一 SQL CTE 內無縫串接第 18 號黃喉貂（PVM 差異橋接）與第 19 號水獺（集團未實現毛利沖銷）。"
cover:
  image: "/images/kuanwei-hero.jpg"
  alt: "寬尾鳳蝶 kuanwei：PostgreSQL 19 純 Rust 多階 BOM 展算、標準成本滾算與分期 MRP 引擎"
---

製造業 ERP 與成本會計系統裡，最常把資料庫與應用層同時拖垮的四件日常工作是：**多階 BOM 展算與生效日切換**、**自底向上標準成本滾算（Standard Cost Rollup）**、**依低階碼（Low-Level Code）逐階扣除庫存與安全庫存的分期 MRP 淨需求**，以及**月底工單結算的製造差異拆解（PPV／用料量差／良率差異／途程效率差異）**。

傳統做法往往寫成數百行遞迴 `WITH RECURSIVE` 搭配應用層浮點迴圈，或是把整張料表搬出資料庫交給外部排程伺服器算完再寫回。這不僅在 5 萬筆料號規模下產生龐大的 I/O 與序列化開銷，更常因為 IEEE-754 雙精度浮點數在四層、五層 BOM 的損耗與單價連乘中累積尾差，導致月底財務對帳時出現「差異分項加總不等於總差異」的幽靈分差。

**寬尾鳳蝶（`kuanwei`）0.2.0** 是台灣野生動物 PostgreSQL 19 擴充套件家族的第 23 號成員（台灣國寶級特有蝶類 *Papilio maraho*，象徵多階 BOM 如蝶翼層層展開的精密結構）。我們延續全系列「純函式、讓運算直接貼近 PostgreSQL 記憶體裡的資料執行」的核心設計，以三層純 Rust 工作區封裝：

- **`kuanwei-core`**：100% 採用 `i128` 定點精確運算（`SCALE = 1_000_000`，6 位小數明確 Half-Up 進位），多階展算、良率損耗與成本滾算零浮點誤差。
- **`kuanwei-pg`**（`pgrx 0.19.5`，`kuanwei.so` 4.1 MiB）：導出 14 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `kw_*` 純函式，非法參數（循環 BOM、負數量、無效良率 `≥ 1.0`、非法日期或 JSON）一律回傳標準 SQLSTATE `22023`。
- **`kuanwei-cli`**（獨立單檔執行檔 `kuanwei` 1.8 MiB）：與 PG 19 共用同一顆 `kuanwei-core`，輸出 100% 位元一致 JSON，兩者經 `ldd` 實測均僅相依 `libc.so.6` 與 `libgcc_s.so.1`，**0 OpenSSL、0 外部服務**。

![寬尾鳳蝶架構與跨擴充匯流排](/images/kuanwei-architecture-diagram.png)

## 14 支純函式一覽（14 / 14 `IMMUTABLE + PARALLEL SAFE + STRICT`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果：

```text
 total_funcs | immutable_cnt | parallel_safe_cnt | strict_cnt
-------------+---------------+-------------------+------------
          14 |            14 |                14 |         14
```

| 編號 | 函式簽章 | 核心能力 |
|---:|---|---|
| 1 | `kw_version() → text` | 回傳擴充版本號（`0.2.0`） |
| 2 | `kw_validate_bom(bom jsonb) → jsonb` | DFS 偵測循環引用並回傳完整環路（如 `["A","B","C","A"]`）、重複邊、負數量與非法日期／損耗 |
| 3 | `kw_low_level_codes(bom jsonb) → jsonb` | Kahn 拓撲排序計算 MRP 必備低階碼（`0` 為終端成品，`max(parent + 1)`） |
| 4 | `kw_explode(bom, root, qty, as_of, opts) → jsonb` | 縮排式多階 BOM 展算，支援生效／失效日（`eff_from` / `eff_to`）、`additive`（`q × (1 + s)`）與 `yield`（`q ÷ (1 - s)`）損耗口徑、虛擬件（`is_phantom`）穿透 |
| 5 | `kw_summarize_bom(bom, root, qty, as_of, opts) → jsonb` | 跨所有路徑彙總每個半成品與葉節點總需求量 |
| 6 | `kw_where_used(bom, component, as_of, opts) → jsonb` | 單階與多階反向母件追蹤，缺料或停產時毫秒定位所有受影響半成品與終端機種 |
| 7 | `kw_bom_diff(bom_old, bom_new, root, as_of) → jsonb` | ECN 工程變更比對：新增／移除邊、用量或損耗異動與葉節點淨差額 |
| 8 | `kw_cost_rollup(bom, costs, routing, as_of, opts) → jsonb` | 自底向上四桶標準成本滾算（`material`／`labor`／`overhead`／`subcontract`），同時拆出 `this_level`（本階附加）與 `lower_level`（下階累計） |
| 9 | `kw_cost_shock(bom, costs, routing, shocks, as_of, opts) → jsonb` | What-If 漲價／匯率敏感度試算（依料號、原物料大類 `commodity` 或幣別 `currency`），回報單位成本增幅與毛利率侵蝕（bps） |
| 10 | `kw_mrp_net(bom, demand, inventory, lead_times, lot_rules, opts) → jsonb` | 依低階碼由上而下分期 MRP 淨需求計算，涵蓋在途量、安全庫存、L4L／FOQ／MOQ+包裝倍數與前置時間倒推（WO／PO） |
| 11 | `kw_capacity_load(planned_orders, routing, calendars) → jsonb` | 粗略產能規劃（RCCP），依工作中心與期別彙總整備與加工工時，自動標記超載瓶頸（&gt;100%） |
| 12 | `kw_manufacturing_variance(std_bom, std_costs, actual_consumption, actual_output) → jsonb` | 精確拆解採購價差（PPV）、用料量差、良率／報廢差異與途程效率差異，保證 `total_variance = ppv + usage + yield + routing` |
| 13 | `kw_alternate_substitute(bom, inventory, alternates, root, qty, as_of) → jsonb` | 主料庫存不足時依優先序與換算比自動分配替代料並回報剩餘缺料 |
| 14 | `kw_bom_explain(bom, costs, routing, root, as_of) → jsonb` | 稽核級結構成本拆解樹與關鍵成本驅動主因（佔總單位成本比例排序） |

## 關鍵設計：為什麼堅持 `i128` 定點運算與四桶雙層滾算

在多階製造業裡，同一顆銅線（`WIRE-CU`）可能同時出現在虛擬線束（`PHANTOM-HARNESS`，損耗 5%）與電池模組（`MOD-CELL`）兩條不同路徑下；而 `MOD-CELL` 又有自己的焊接途程（人工費率 80、製造費用 40），頂層 `EV-PACK` 另有組裝途程與委外加工 150。

`kw_cost_rollup` 先以 Kahn 拓撲排序算出所有料件的 Low-Level Code，再依 **LLC 由大到小（自底向上）** 單次線性掃描滾算，每顆料件同時保留四個成本桶（`material`、`labor`、`overhead`、`subcontract`）以及 `this_level`（本階加工與委外）與 `lower_level`（下階捲入）兩層結構。所有乘法與除法都走 `i128` 定點精確進位（`SCALE = 1_000_000`），徹底杜絕 `0.1 + 0.2 = 0.30000000000000004` 之類的浮點漂移。

## 單一 SQL 實戰：寬尾鳳蝶（#23）× 黃喉貂（#18）× 水獺（#19）端到端串接

這正是整個台灣野生動物系列「原生 `jsonb` 匯流排」的威力所在：從製造端的標準成本滾算與工單差異，一路無縫送進管理會計（#18 黃喉貂 `hhd_variance_bridge`）與跨國集團合併報表（#19 水獺 `sht_unrealized_profit`），**全程在 PostgreSQL 19.0 記憶體內一條 SQL CTE 完成，完全不必搬動資料**：

```sql
WITH bom_data AS (
  SELECT
    '[
      {"parent":"EV-PACK","child":"MOD-CELL","qty":4,"scrap_rate":0},
      {"parent":"MOD-CELL","child":"CELL-LFP","qty":12,"scrap_rate":0.02},
      {"parent":"MOD-CELL","child":"WIRE-CU","qty":0.5,"scrap_rate":0.05}
    ]'::jsonb AS bom,
    '[
      {"item":"CELL-LFP","material":100,"currency":"USD","commodity":"LITHIUM"},
      {"item":"WIRE-CU","material":20,"currency":"TWD","commodity":"COPPER"},
      {"item":"EV-PACK","subcontract":150,"currency":"TWD","list_price":7500}
    ]'::jsonb AS costs,
    '[
      {"item":"MOD-CELL","work_center":"WC-WELD","run_hours_per_unit":0.5,"labor_rate":80,"overhead_rate":40},
      {"item":"EV-PACK","work_center":"WC-ASSY","run_hours_per_unit":1.0,"labor_rate":100,"overhead_rate":50}
    ]'::jsonb AS routing
),
kw_rolled AS (
  SELECT
    kw_cost_rollup(bom, costs, routing, DATE '2026-06-01', '{}'::jsonb) AS rollup,
    kw_manufacturing_variance(
      bom,
      costs,
      '[{"item":"CELL-LFP","actual_qty":520,"actual_unit_cost":105},{"item":"WIRE-CU","actual_qty":23,"actual_unit_cost":19}]'::jsonb,
      '{"root":"EV-PACK","good_qty":10,"scrap_qty":1,"as_of":"2026-06-01"}'::jsonb
    ) AS mfg_var
  FROM bom_data
),
hhd_bridge AS (
  SELECT
    (rollup->'items'->'EV-PACK'->>'total_unit_cost')::double precision AS kw_std_unit_cost,
    (mfg_var->>'total_ppv')::double precision AS kw_ppv,
    (mfg_var->>'total_usage_variance')::double precision AS kw_usage_var,
    (mfg_var->>'total_yield_variance')::double precision AS kw_yield_var,
    (mfg_var->>'total_variance')::double precision AS kw_total_var,
    hhd_variance_bridge(
      jsonb_build_array(
        jsonb_build_object(
          'item', 'CELL-LFP',
          'base_qty', (mfg_var->'components'->0->>'std_qty_good')::double precision,
          'base_price', (mfg_var->'components'->0->>'std_unit_cost')::double precision,
          'actual_qty', (mfg_var->'components'->0->>'actual_qty')::double precision,
          'actual_price', (mfg_var->'components'->0->>'actual_unit_cost')::double precision
        ),
        jsonb_build_object(
          'item', 'WIRE-CU',
          'base_qty', (mfg_var->'components'->1->>'std_qty_good')::double precision,
          'base_price', (mfg_var->'components'->1->>'std_unit_cost')::double precision,
          'actual_qty', (mfg_var->'components'->1->>'actual_qty')::double precision,
          'actual_price', (mfg_var->'components'->1->>'actual_unit_cost')::double precision
        )
      )
    ) AS pvm_bridge
  FROM kw_rolled
)
SELECT
  kw_std_unit_cost,
  kw_ppv,
  kw_usage_var,
  kw_yield_var,
  kw_total_var,
  (pvm_bridge->>'total_variance')::numeric AS hhd_total_var,
  sht_unrealized_profit(
    1000 * 7500.0,
    1000 * kw_std_unit_cost,
    0.30,
    0.20,
    'downstream',
    0.80
  ) AS shuita_upii
FROM hhd_bridge;
```

本機 PostgreSQL 19.0 實機輸出（三套擴充完全零尾差對齊）：

- **寬尾鳳蝶 `kw_cost_rollup`**：滾算出 `EV-PACK` 單位標準成本 = **`5,478` TWD**（`CELL-LFP` 材料 4,896 + `WIRE-CU` 材料 42 + `MOD-CELL` 焊接途程 240 + `EV-PACK` 組裝與委外 300）。
- **寬尾鳳蝶 `kw_manufacturing_variance`**：實際產出 10 台良品與 1 台報廢品，拆解出 `PPV = 2,577`、`用料量差 = -1,858`、`良率差異 = 4,938`，總差異 = **`5,657`**（`2,577 - 1,858 + 4,938 = 5,657`，`reconciled = true`）。
- **#18 黃喉貂 `hhd_variance_bridge`**：直吃 `kuanwei` 產出的差異明細，給出 `Price = 2,577.0`、`Volume = 3,133.396`、`Mix = -53.396`、總差異 = **`5,657.0`**、殘差 `residual = 0.0`。
- **#19 水獺 `sht_unrealized_profit`**：以 `kuanwei` 滾算出的 5,478 TWD 作為台灣廠售予海外子公司 1,000 台（售價 7,500）之內部銷貨成本（5,478,000），假設期末 30% 未對外售出、稅率 20%（順流交易），自動算出毛利率 **`26.96%`**、未實現毛利 **`606,600`**、遞延所得稅資產（IAS 12 DTA）**`121,320`** 與母公司淨沖銷額 **`485,280`**。

## PostgreSQL 19.0 50,000 筆平行查詢實測基準

因為 14 支 `kw_*` 函式全數宣告為 `IMMUTABLE + PARALLEL SAFE + STRICT`，PostgreSQL 19.0 查詢最佳化器可直接啟動 `Parallel Seq Scan` 與 `Gather (Workers Planned: 4, Workers Launched: 4)`。我們在 50,000 筆多階 SKU 的 `UNLOGGED TABLE` 上以 `EXPLAIN ANALYZE` 實測單核（`max_parallel_workers_per_gather = 0`）與 4-Worker 平行查詢對比：

| 運算項目 | 資料規模 | 單核（0 Workers） | 4-Worker 平行查詢 | 加速倍率 | 4-Worker 實測吞吐量 |
|---|---:|---:|---:|---:|---:|
| `kw_cost_rollup` | 50,000 SKUs | 2,034.760 ms | 431.025 ms | **4.72×** | 116,002 筆/秒 |
| `kw_explode` | 50,000 SKUs | 1,054.013 ms | 230.219 ms | **4.58×** | 217,184 筆/秒 |
| `kw_mrp_net` | 10,000 SKUs × 4 期 | 892.018 ms | 195.708 ms | **4.56×** | 51,096 筆/秒 |

![寬尾鳳蝶 PostgreSQL 19.0 實機效能基準](/images/kuanwei-pg19-benchmark.png)

## 獨立 CLI 與 PG 19 位元一致性驗證

同一份輸入 JSON 同時餵給 PostgreSQL 19.0 的 `kw_cost_rollup`、`kw_explode`（`yield` 口徑）與 `kw_low_level_codes`，以及獨立純 Rust CLI `kuanwei`（1.8 MiB），經自動化比對結果 **100% 位元一致**。這讓開發團隊在 CI/CD 管線或無資料庫的測試機上，就能用單一執行檔先跑 ECN 變更檢查與漲價敏感度試算，再放心部署到正式 PostgreSQL 19 叢集。

## 專案與發行連結

- **GitHub 原始碼**：[bunko666-cloud/kuanwei](https://github.com/bunko666-cloud/kuanwei)
- **0.2.0 變更**：0.2.0 起，JSON 參數（含 opts）裡出現不認得的鍵會以 SQLSTATE 22023 報錯，訊息指出鍵名和可用的鍵；0.1.0 會默默忽略。從 0.1.0 升級：先換上 0.2.0 的檔案，再執行 ALTER EXTENSION kuanwei UPDATE TO '0.2.0';（沒有 SQL 物件變更）。
- **v0.2.0 Release（PG 19 Linux x86_64 擴充包與獨立 CLI）**：[bunko666-cloud/kuanwei v0.2.0](https://github.com/bunko666-cloud/kuanwei/releases/tag/v0.2.0)
- **授權條款**：Apache License, Version 2.0
