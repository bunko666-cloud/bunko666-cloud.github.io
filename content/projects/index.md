---
title: "開源與作品"
description: "謙哥的開源專案與實戰作品。"
layout: "single"
hideMeta: true
ShowToc: false
---

## pg_nanotime

PostgreSQL 擴充。原始碼：

- [github.com/bunko666-cloud/pg_nanotime](https://github.com/bunko666-cloud/pg_nanotime)

## 雙北 3D 地理資訊服務

用 100% 台灣政府開放資料（OGDL-TW-1.0）與開源堆疊（PostgreSQL 19、PostGIS、Rust Martin、MapLibre GL JS）從零架起的雙北地理資訊服務：733,848 筆門牌、27,187 筆官方設施、1,512 個村里多邊形，含 3D 地形與村里立體柱塊。

- 60 秒精華預告：[https://youtu.be/eLrwNDHpR5E](https://youtu.be/eLrwNDHpR5E)
- 5 分鐘完整展示：[https://youtu.be/ZANwdHd9fxw](https://youtu.be/ZANwdHd9fxw)
- 介紹文章：[不用被商業地圖 API 綁住：從零自建台灣 3D 地理資訊服務](/posts/twgeo-3d-self-hosted-gis/)
- 完整課程大綱：[系列一｜台灣 3D 地理資訊服務（L1→L2・7 階段 42 單元）](/courses/twgeo-3d-gis/)

{{< youtube id="ZANwdHd9fxw" title="雙北 3D 地理資訊服務 5 分鐘完整展示" >}}

第二站「台灣空間資料 3D 互動展示站」（Astro＋MapLibre 3D）已上線，可直接在網頁上操作地圖：

- [https://bunko666-cloud.github.io/twgeo-demo/](https://bunko666-cloud.github.io/twgeo-demo/)

## 企業資料倉儲 × AI Agent 雙庫實戰系列（Oracle 26ai Free × PostgreSQL 19）

以統一的「台灣智慧零售 × 冷鏈物流」虛構示範資料模型（`tw_supply_dw`，百萬列 `fact_sales`）貫穿 **5 大模組、21 章、19 支終端機實測影片**，在 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙資料庫上同題實跑，涵蓋分區剪枝、物化視圖改寫、`MATCH_RECOGNIZE`／`MODEL`／DuckDB `ASOF JOIN`、`PL/R` vs `PL/Python`、`SQL/PGQ`＋Vector GraphRAG、唯讀 MCP Agent 契約與輕量戰情室。

- 完整課程大綱：[系列二｜Oracle 26ai × PG19 × R × 資料倉儲 × AI Agent（L2→L3・5 模組 21 章）](/courses/dw-oracle-pg-ai/)

## 銷售分析雙庫實戰系列（Oracle 26ai × PostgreSQL 19 × RoaringBitmap × Hybrid RAG）

以虛構品牌「台味選物 OmniSales TW」（`tw_sales_dw`，`1,200,756` 列訂單明細）貫穿 **5 大模組、20 章**，在 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙庫全量實跑、逐分對帳 `0.00` 誤差；涵蓋雙 11 跨月退貨與 SSSG 口徑對帳、`pg_roaringbitmap` 實機基準（最高 `58.3×`）、`MATCH_RECOGNIZE`／`OML4SQL`／`PL/R`／DuckDB 2.0、Quarto／Evidence／R Shiny 戰情室與唯讀護欄 Hybrid RAG 歸因顧問。

- 60 秒精華預告：[https://youtu.be/NKJhqAJ_7u4](https://youtu.be/NKJhqAJ_7u4)
- 導讀文章：[不只是報表：用 Oracle 26ai × PostgreSQL 19 拆解銷售口徑陷阱、RoaringBitmap 58 倍加速與可稽核 AI 歸因](/posts/oracle26ai-pg19-sales-analytics-roaringbitmap-rag/)
- 完整課程大綱：[系列三｜Oracle 26ai × PG19 銷售分析實戰（L2→L3・5 模組 20 章）](/courses/sales-analytics-oracle-pg/)

{{< youtube id="NKJhqAJ_7u4" title="系列三｜Oracle 26ai × PostgreSQL 19 銷售分析實戰 60 秒預告" >}}
