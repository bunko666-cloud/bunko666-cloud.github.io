---
title: "中小團隊需要 Hadoop/Spark 嗎？PostgreSQL 19 + DuckDB 2.0 + Iceberg / DuckLake 1.1 兩百萬筆冷熱分層實機對決"
date: 2026-12-12T19:55:00+08:00
draft: false
description: "不靠感覺吹牛，直接拿 200 萬筆 5 年電商訂單在單台 Linux 主機同機實測：PG 19 熱表 vs pg_lake 3.8 Iceberg vs pg_duckdb 1.2.2 vs DuckLake 1.1，公開壓縮比（10.79×）、四查詢延遲與 50 次小寫入對決結果。"
tags: ["PostgreSQL 19", "DuckDB", "Apache Iceberg", "DuckLake", "pg_lake", "pg_duckdb", "SeaweedFS", "Lakehouse", "一對一教學"]
ShowToc: true
TocOpen: false
---

{{< youtube id="heMaJQQZRmw" title="系列四｜PG 19 + DuckDB 2.0 + Iceberg 冷熱分層 Lakehouse 實戰 60 秒預告" >}}

幾乎每一個用 PostgreSQL 撐起核心業務的中小團隊，到第 3–5 年都會撞上同一面牆：歷史訂單越積越肥，B-Tree 索引吃爆記憶體、`VACUUM` 越跑越沉重，分析師或 AI Agent 隨手一條跨 5 年全表聚合就能把線上結帳拖慢。

但為了解決這件事去養一套 Hadoop / Spark 叢集，或把資料全部搬上按量計費的商業雲端數倉，對多數中小團隊來說根本是殺雞用牛刀。

在最新完工的[系列四｜PostgreSQL 19 + DuckDB 2.0 + Iceberg 冷熱分層 Lakehouse 實戰](/courses/pg19-duckdb-iceberg-lakehouse/)裡，我們直接用 **100% 零授權開源元件**——**PostgreSQL 19.0**、**SeaweedFS 4.57**（取代已封存官方免費二進位的 MinIO，單檔內建 S3 Gateway 與 Iceberg REST Catalog）、**`pg_lake 3.8`**、**`pg_duckdb 1.2.2`** 與 **DuckDB 2.0.1 / `DuckLake 1.1`**——在單台 6 vCPU / 7.5 GiB RAM 的 Rocky Linux 10.3 主機上跑完 200 萬筆 5 年電商訂單實機對決，這篇直接把最關鍵的實測數據攤開來看。


![系列四｜PG 19 + DuckDB 2.0 + Iceberg 冷熱分層 Lakehouse 實測總覽](/images/posts/series-overviews/series4-lakehouse-overview.png)
## 一、磁碟空間壓縮比：搬進冷層直接省下 90.7%

我們建立了一組 **2,000,000 筆**橫跨 2022–2026 年的確定性電商訂單，分別存進 PG 19 原生熱表（含主鍵與 `(order_date, category)` 複合索引並執行 `ANALYZE`）、`pg_lake 3.8` Iceberg 冷表與 `DuckLake 1.1`（PG 19 Catalog），三份資料先做全量對帳，筆數與總淨額 **`10,300,537,258.00`** 完全 **0.00 誤差**。

空間佔用差距一量出來非常直觀：

| 引擎／格式 | 實體配置 | 佔用空間 | 與 PG 19 相比 |
|---|---|---:|---:|
| **PG 19 原生熱表** | Heap `173.6 MiB` + B-Tree Indexes `57.2 MiB` | **`230.9 MiB`** | 基準 (`1.00×`) |
| **`pg_lake 3.8`（Apache Iceberg）** | 1 份 Parquet 檔 | **`21.4 MiB`** | 壓縮 **`10.79×`**（省 **90.7%**） |
| **`DuckLake 1.1`（PG 19 Catalog）** | 1 份 Parquet 檔 | **`21.7 MiB`** | 壓縮 **`10.64×`**（省 **90.6%**） |

光把 90 天前的歷史訂單歸檔到地端 S3 物件儲存，就能把原本佔在資料庫熱碟上的體積壓到原來的 **十分之一**，而且熱表分區還能配合 PostgreSQL 19 全新的 **`REPACK (CONCURRENTLY)`** 不鎖表重整（10 萬筆教學熱分區實測僅 **`17.655 ms`**）。

## 二、200 萬筆四引擎 × 四查詢實機對決

接著我們在同一台機器、同一條連線內，對四套引擎各跑 4 輪（記錄第 1 輪首跑延遲，後 3 輪熱跑取中位數，單位 ms）：

| 查詢模式 | PG 19 原生熱表 | `pg_lake 3.8` Iceberg | `pg_duckdb 1.2.2` Iceberg | `DuckLake 1.1` (PG 19) |
|---|---:|---:|---:|---:|
| **`Q1` 跨 5 年全表聚合** (`GROUP BY year, category`) | `128.47` *(123.33)* | `31.78` *(48.35)* | **`10.91`** *(102.77)* | `13.00` *(71.00)* |
| **`Q2` 條件裁剪過濾** (`2024` + `3C` + `COMPLETED`) | `26.10` *(45.16)* | `16.37` *(36.07)* | **`9.25`** *(104.84)* | `11.00` *(64.00)* |
| **`Q3` 高選擇度單筆點查** (`WHERE order_id = 1234567`) | **`0.04`** *(0.62)* | `9.17` *(17.81)* | `6.23` *(86.73)* | `9.00` *(52.00)* |
| **`Q4` 視窗排名** (`ROW_NUMBER()` 各品類 Top 3 門市) | `79.41` *(82.08)* | `24.93` *(29.44)* | **`11.13`** *(93.14)* | `13.00` *(61.00)* |

這張表直接講透了「為什麼要冷熱分層，而不是把所有東西全塞進單一引擎」：
1. **OLTP 點查（`Q3`）是 PG 19 的絕對主場**：`0.04 ms` 對上 `6.23–9.17 ms`，PG 19 B-Tree 快了 **155 到 229 倍**。近 90 天高頻訂單查詢與異動，絕對要留在 PG 19。
2. **OLAP 聚合與視窗排名（`Q1`、`Q4`）是 DuckDB 2.0 欄式引擎的主場**：`pg_duckdb 1.2.2`（`10.91 ms`）與 `DuckLake 1.1`（`13.00 ms`）比 PG 19 快了 **7 到 12 倍**。
3. **`pg_lake 3.8` 的價值在「交易安全與隔離」**：雖然 `pg_lake` 因走獨立 `pgduck_server` 行程多了一層約 `15–20 ms` 的 IPC 開銷，但它完整參與 PostgreSQL 交易（`ROLLBACK` 可撤銷 Iceberg 寫入、支援單交易 `DELETE ... RETURNING` 原子搬遷與事後退貨 `UPDATE`），還能隔離分析查詢記憶體，不讓報表拖垮線上結帳。

## 三、Iceberg vs `DuckLake 1.1`：50 次小批量寫入同機對決

很多團隊在 2026 年都在問：**冷層到底該選 Apache Iceberg 還是 DuckLake 1.1？**

我們直接做了一組單連線同機實測——連續 50 次獨立提交（每次寫入 10 筆，共 500 筆）：

| 指標 | `pg_lake 3.8`（Apache Iceberg） | `DuckLake 1.1`（PG 19 Catalog） |
|---|---:|---:|
| **50 次提交總耗時** | `1,725.1 ms`（均 `34.5 ms/commit`） | **`445.4 ms`**（均 `8.9 ms/commit`，快 **3.87×**） |
| **S3 上新增 Parquet 檔案數** | `50` 個小檔（`16,500 B`） | **`0` 個檔案**（全數 Data Inlining 進 PG 19 Catalog） |

結論非常務實：
- **要跨多種引擎共用（Spark / Trino / Snowflake / DuckDB）或走每日批次歸檔**：選 **`pg_lake 3.8` + Apache Iceberg**（記得排程 `VACUUM FULL` 做 Compaction；我們實測 94,957 筆含 15 筆 delete 標記的冷表，`151.572 ms` 就合併回單一乾淨 Parquet 檔）。
- **分析主力就是 DuckDB，且有高頻小批量寫入**：選 **`DuckLake 1.1` + PG 19 Catalog**，直接靠 Data Inlining 消滅小檔案地獄。

## 四、最後一哩路：統一語意層 View 與 AI Agent 唯讀護欄

架構拆成熱冷兩層後，千萬別讓 BI 或 AI Agent 自己去 `UNION` 底層表。在課程的 Ch10，我們只暴露一張語意層 View `v_sales_unified` 給專用唯讀角色 `lake_agent_ro`：
- 查 `v_sales_unified`：透明合併近 90 天熱表＋5 年冷表，5 年總計回傳 `99,996` 筆（`42.326 ms`）。
- 嘗試直查底層熱表 `orders_hot`：立刻被 PostgreSQL 權限核心擋下（`ERROR: 42501: permission denied for table orders_hot`），徹底封死 AI 幻覺改表或越權讀取的風險。

如果你想把這整套零授權冷熱分層架構搬回自家團隊落地，歡迎看看[系列四完整 15 章課綱](/courses/pg19-duckdb-iceberg-lakehouse/)，或直接預約 15 分鐘免費課前確認，帶上你目前的資料庫規模來聊聊。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
