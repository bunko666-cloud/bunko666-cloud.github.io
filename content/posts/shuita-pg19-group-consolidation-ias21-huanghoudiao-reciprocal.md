---
title: "水獺 shuita 0.1.0 × 黃喉貂 huanghoudiao：在 PostgreSQL 19 記憶體內串聯多廠區互惠分攤與 IFRS 10 跨幣別集團合併報表"
date: 2026-12-21T13:20:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "IFRS 10", "IAS 21", "集團合併報表", "互惠分攤", "水獺", "shuita", "黃喉貂", "huanghoudiao"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 19 號純 Rust 擴充套件水獺（shuita 0.1.0），以 12 支 IMMUTABLE + PARALLEL SAFE 的 sht_* 純函式在 PostgreSQL 19 記憶體內完成多層交互持股求解、IAS 21 外幣換算與 CTA 拆解、關係人內部交易沖銷、未實現毛利、商譽與 NCI 分拆，並在一條 SQL 內無縫串接黃喉貂（huanghoudiao）的多廠區互惠成本分攤。"
cover:
  image: "/images/shuita-hero.jpg"
  alt: "水獺 shuita：PostgreSQL 19 原生 IFRS 10 集團合併報表與 IAS 21 外幣換算引擎"
---

跨國製造與多廠區集團每逢月結與季結，財務團隊通常會遇到兩道彼此糾纏的硬牆：

1. **對內的管理會計深水區**：總部資訊中心（`HQ_IT`）與模具中心（`Mold_Shop`）彼此互相提供服務，同時又分別支援台灣廠（`Plant_TW`）與越南廠（`Plant_VN`）。這類雙向互惠分攤無法靠單向瀑布式分攤硬湊，必須解聯立線性方程組才能讓每一塊錢精準守恆。
2. **對外的集團合併報表深水區**：當總部把分攤後的跨廠服務費正式向海外子公司開帳，緊接著就必須面對多層與交互持股有效股權求解、日圓與越盾對新台幣的 **IAS 21** 外幣換算與累積換算調整數（CTA）拆解、雙邊關係人內部交易（IC）對帳與自動沖銷、期末存貨未實現毛利（UPII）與遞延所得稅資產（IAS 12 DTA）、**IFRS 3** 商譽與非控制權益（NCI）分拆，最後彙總成一張資產負債恆等差為 `0.0` 的集團合併試算表。

過去這兩段工作幾乎總是被迫把總帳資料從關聯式資料庫倒出來，分別塞進昂貴的外部 EPM 系統、巨型 Excel 活頁簿與外掛腳本，來回序列化搬運，既慢又容易在版本切換之間產生對帳落差。

**水獺（`shuita`）0.1.0** 是台灣野生動物系列的第 19 號 PostgreSQL 19 純 Rust 擴充套件（歐亞水獺 / Eurasian Otter）。水獺常年守護河口與支流匯聚之處，擅長把多條支流匯整成清澈有序的主河道；這正是集團合併報表的本質。我們延續整個系列「**純函式觀念、讓運算直接貼近 PostgreSQL 記憶體裡的資料執行，而不把大量資料序列化搬出去給應用層算完再搬回來**」的核心精神，將 12 支 `IMMUTABLE` 且 `PARALLEL SAFE` 的合併會計核心封裝成 `shuita.so`（3.7 MiB）與獨立 CLI `shuita`（1.5 MiB）。

## 為什麼選擇 `sht_` 函式前綴與原生 `jsonb` 匯流排

在設計第十九隻動物時，有兩個看似細微、卻在生產環境極為關鍵的取捨：

- **主動避開 PostGIS 命名空間**：水獺的拼音縮寫本來容易想到 `st_`，但任何裝有 PostGIS 的資料庫都已經佈滿 `ST_*` 空間函式。因此 `shuita` 全面採用 **`sht_`** 前綴，與 PostGIS 及前 18 隻台灣野生動物共存零衝突。
- **只靠 PostgreSQL 原生型別串接**：與第十八隻**黃喉貂（`huanghoudiao`）**一樣，`shuita` 只吃吐標準 `jsonb`、`double precision` 與 `text`，沒有強迫綁定的自訂二進位型別。管理會計的互惠分攤結果與財務會計的集團沖銷分錄，可以直接在同一個 SQL `WITH` CTE 裡完成端到端傳遞。

## 12 支純函式一覽（12 / 12 `IMMUTABLE + PARALLEL SAFE`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果：

```text
 total_funcs | immutable_count | parallel_safe_count
-------------+-----------------+---------------------
          12 |              12 |                  12
```

| 函式 | 模組 | 核心用途 |
|---|---|---|
| `sht_version()` / `sht_info()` | 系統資訊 | 回傳版本號與五大模組中繼資料 |
| `sht_ownership_effective(edges, parent_id)` | 股權矩陣 | 高斯消去法求解多層與交互持股 `(I − A_subᵀ) x = direct`，自動分類 `parent` / `full` / `equity` / `cost` |
| `sht_translate_ias21(accounts, rates)` | IAS 21 換算 | 資產負債採期末匯率、損益採平均匯率、權益採歷史匯率，自動求算精確 CTA（恆等差 `0.0`） |
| `sht_fx_cta_explain(...)` | CTA 橋接 | 三因子拆解期初淨資產匯差、本期淨利匯差與股利匯差（殘差 `0.0`） |
| `sht_ic_match(entries, tolerance)` | 內部對帳 | 雙邊關係人交易比對，標記時間差、匯差與未匹配項目 |
| `sht_ic_eliminate(entries, policy)` | 自動沖銷 | 依 `seller_wins` / `buyer_wins` / `lower_of` 產出借貸必平衡之沖銷分錄（`imbalance = 0.0`） |
| `sht_unrealized_profit(...)` | 存貨未實現毛利 | 計算順流／逆流期末存貨未實現毛利、IAS 12 DTA 及母公司與 NCI 歸屬分拆 |
| `sht_goodwill_calc(...)` | IFRS 3 商譽 | 支援比例份額法（`proportionate`）與公允價值法（`full`），並自動辨識廉價購買利益 |
| `sht_nci_split(...)` | 非控制權益 | 依有效持股與逆流未實現毛利精準分拆母公司與 NCI 淨利與權益（守恆差 `0.0`） |
| `sht_consolidate_tb(entities, eliminations)` | 集團合併 | 彙總全額合併與權益法子公司試算表與沖銷分錄，同步稽核會計恆等式 |
| `sht_balance_check(tb, tolerance)` | 試算稽核 | 獨立檢核單體或合併試算表 `Assets = Liabilities + Equity + Net Income + CTA` |

## PostgreSQL 19.0 實戰：多廠區互惠分攤直通集團沖銷

下面這段 SQL 直接在 PostgreSQL 19.0 同時掛載 **`huanghoudiao`** 與 **`shuita`**。先由 `hhd_allocate_reciprocal` 解出總部資訊中心（`HQ_IT`，直屬成本 6,000,000）與模具中心（`Mold_Shop`，直屬成本 4,000,000）之間的雙向互惠服務（`HQ_IT` 提供 20% 給 `Mold_Shop`，`Mold_Shop` 回頭提供 10% 給 `HQ_IT`），並將剩餘比例分攤至台灣廠（`Plant_TW`）與越南廠（`Plant_VN`）；接著在同一條 SQL 裡把分攤給越南廠的跨廠服務費直接餵給 `sht_ic_eliminate`，立刻產出借貸平衡的集團內部沖銷分錄：

```sql
WITH plant_pool AS (
    SELECT hhd_allocate_reciprocal(
        '{"HQ_IT": 6000000, "Mold_Shop": 4000000, "Plant_TW": 20000000, "Plant_VN": 15000000}'::jsonb,
        '{
          "HQ_IT":     {"Mold_Shop": 0.20, "Plant_TW": 0.50, "Plant_VN": 0.30},
          "Mold_Shop": {"HQ_IT":     0.10, "Plant_TW": 0.55, "Plant_VN": 0.35}
        }'::jsonb,
        2
    ) AS alloc
),
ic_charge AS (
    SELECT
        round((alloc->'final_operating_costs'->>'Plant_TW')::numeric, 2) AS tw_total_cost,
        round((alloc->'final_operating_costs'->>'Plant_VN')::numeric, 2) AS vn_total_cost,
        round((alloc->'final_operating_costs'->>'Plant_VN')::numeric - 15000000, 2) AS hq_ic_charge_to_vn
    FROM plant_pool
)
SELECT
    tw_total_cost,
    vn_total_cost,
    hq_ic_charge_to_vn,
    jsonb_pretty(
        sht_ic_eliminate(
            jsonb_build_array(
                jsonb_build_object(
                    'entity', 'HoldCo_TW', 'counterparty', 'Plant_VN',
                    'pair_type', 'REV_COGS', 'side', 'seller',
                    'amount', hq_ic_charge_to_vn::float8
                ),
                jsonb_build_object(
                    'entity', 'Plant_VN', 'counterparty', 'HoldCo_TW',
                    'pair_type', 'REV_COGS', 'side', 'buyer',
                    'amount', hq_ic_charge_to_vn::float8
                )
            ),
            'seller_wins'
        )
    ) AS auto_elimination_journal
FROM ic_charge;
```

PostgreSQL 19.0 實跑結果：

- `Plant_TW` 分攤後總成本：`26,183,673.47`
- `Plant_VN` 分攤後總成本：`18,816,326.53`（兩廠加總 `45,000,000.00`，`conservation_diff = 0.0`）
- 跨廠服務費 `hq_ic_charge_to_vn`：`3,816,326.53`
- `sht_ic_eliminate` 自動產出分錄：借 `HoldCo_TW / IC_REVENUE` `3,816,326.53`、貸 `Plant_VN / IC_COGS` `3,816,326.53`，`total_dr = 3,816,326.53`、`total_cr = 3,816,326.53`、`imbalance = 0.0`。

## 交互持股求解、IAS 21 換算與集團試算表合併實測

### 1. 交互持股矩陣求解

當台灣母公司（`HoldCo_TW`）持有日本子公司（`Sub_JP`）80%、`Sub_JP` 持有越南廠（`Plant_VN`）70%，而 `Plant_VN` 又回頭持有 `Sub_JP` 10% 時，傳統遞迴展開會陷入無窮迴圈。`sht_ownership_effective` 直接透過高斯消去法求得閉式精確解：

```sql
SELECT jsonb_pretty(
    sht_ownership_effective(
        '[
          {"investor":"HoldCo_TW","investee":"Plant_TW","pct":1.0},
          {"investor":"HoldCo_TW","investee":"Sub_JP","pct":0.80},
          {"investor":"Sub_JP","investee":"Plant_VN","pct":0.70},
          {"investor":"Plant_VN","investee":"Sub_JP","pct":0.10},
          {"investor":"HoldCo_TW","investee":"Assoc_MY","pct":0.30},
          {"investor":"HoldCo_TW","investee":"Fin_US","pct":0.12}
        ]'::jsonb,
        'HoldCo_TW'
    )
);
```

PG 19.0 回傳 `has_cross_holding: true`，`Sub_JP` 有效持股精準收斂至 `0.860215`（`0.80 ÷ (1 − 0.07)`）、`Plant_VN` 為 `0.602151`，兩者自動判定為 `full`（全額合併）；馬來西亞關聯企業 `Assoc_MY`（30%）判定為 `equity`（權益法）；美國財務投資 `Fin_US`（12%）判定為 `cost`（成本法）。

### 2. 全額合併 + 權益法 + 沖銷分錄彙總

將台灣母公司、已依 IAS 21 換算完成的日本子公司（含 CTA `2,200,000`）與權益法關聯企業 `Assoc_MY`（淨利 `5,000,000 × 30% = 1,500,000`），連同內部銷貨沖銷、應收付沖銷與逆流存貨未實現毛利（稅後淨額 `720,000`）一次交給 `sht_consolidate_tb`：

```text
{
    "assets": 547880000.0,
    "liabilities": 192700000.0,
    "equity": 308000000.0,
    "cta": 2200000.0,
    "revenue": 334200000.0,
    "expenses": 290720000.0,
    "equity_method_income": 1500000.0,
    "consolidated_net_income": 44980000.0,
    "parent_net_income": 44140000.0,
    "nci_net_income": 840000.0,
    "balanced": true,
    "balance_equation_diff": 0.0
}
```

整張合併試算表從資產負債到母公司／NCI 淨利歸屬一次閉合，`balance_equation_diff = 0.0`。

## PostgreSQL 19.0 平行查詢實測（50,000 筆逆流未實現毛利）

因為 12 支函式全部標記為 `IMMUTABLE + PARALLEL SAFE`，PostgreSQL 19.0 查詢最佳化器可以放心地把大批量跨公司存貨毛利計算拆派到多個背景 Worker 平行執行。以下為本機 PG 19.0 對 50,000 筆關係人交易執行 `sht_unrealized_profit(ic_sales, ic_cogs, end_pct, 0.20, 'upstream', 0.80)` 的 `EXPLAIN (ANALYZE, TIMING OFF)` 實測數據：

| 執行模式 | Workers Launched | Execution Time | 加速比 |
|---|---:|---:|---:|
| Serial（`max_parallel_workers_per_gather = 0`） | 0 | `267.445 ms` | 1.00× |
| Parallel（`max_parallel_workers_per_gather = 4`） | 4 | **`59.131 ms`** | **4.52×** |

## 開源專案與三平台 CLI 下載

- **原始碼與完整 PG 19.0 驗證腳本**：[bunko666-cloud/shuita](https://github.com/bunko666-cloud/shuita)（Apache-2.0，附 `tests/pg19_verify.sql`）
- **預編譯三平台 CLI（v0.1.0）**：[Release v0.1.0](https://github.com/bunko666-cloud/shuita/releases/tag/v0.1.0)（`linux-x86_64`、`macos-arm64`、`macos-x86_64` 與 `SHA256SUMS.txt`）
- **搭配使用**：[黃喉貂 huanghoudiao 0.1.0 技術介紹](/posts/huanghoudiao-pg19-epm-planning-allocation-variance/)

從第十八隻黃喉貂的企業內部經營規劃與互惠分攤，到第十九隻水獺的跨國集團合併報表與外幣換算，兩隻動物在 PostgreSQL 19 記憶體裡直接以純 SQL 接力，讓複雜的集團財務工程重新回到單一、可稽核、可重現的關聯式資料核心之上。
