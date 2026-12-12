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

{{< youtube id="ZANwdHd9fxw" title="雙北 3D 地理資訊服務 5 分鐘完整展示" >}}

第二站「台灣空間資料 3D 互動展示站」（Astro＋MapLibre 3D）已上線，可直接在網頁上操作地圖：

- [https://bunko666-cloud.github.io/twgeo-demo/](https://bunko666-cloud.github.io/twgeo-demo/)

## 企業資料倉儲 × AI Agent 雙庫實戰系列（Oracle 26ai Free × PostgreSQL 19）

以統一的「台灣智慧零售 × 冷鏈物流」虛構示範資料模型（`tw_supply_dw`，百萬列 `fact_sales`）貫穿 **5 大模組、21 章、19 支終端機實測影片**，在 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙資料庫上同題實跑，涵蓋分區剪枝、物化視圖改寫、`MATCH_RECOGNIZE`／`MODEL`／DuckDB `ASOF JOIN`、`PL/R` vs `PL/Python`、`SQL/PGQ`＋Vector GraphRAG、唯讀 MCP Agent 契約與輕量戰情室。

- 完整課程大綱：[一對一實戰課・旗艦系列二（5 模組 21 章）](/courses/#dw-ai-series)
- 實戰文章（6 篇全系列）：
  - [別再讓 AI 直接寫 Text-to-SQL：一個漏掉的 grp_mask，怎麼讓營收灌水 32 倍？](/posts/dw-semantic-layer-ai-agent-guardrails/)
  - [PostgreSQL 19 庫內分析選 R 還是 Python？PL/R vs PL/Python 同題實測與 untrusted 安全邊界](/posts/pg19-plr-vs-plpython-indb-analytics/)
  - [Oracle 26ai vs PostgreSQL 19 進階分析 SQL 實戰：MATCH_RECOGNIZE、MODEL 與 DuckDB ASOF JOIN](/posts/oracle26ai-pg19-analytical-sql-duckdb-asof/)
  - [備援表看起來都在，為什麼主倉一倒 100 家門市還是斷了 94 家？SQL/PGQ＋Vector GraphRAG 實戰](/posts/sql-pgq-vector-graphrag-supply-chain/)
  - [百萬列資料倉儲雙庫實測：範圍分區剪枝與 Oracle QSM-01361 物化視圖改寫排障](/posts/dw-partition-pruning-oracle-qsm-01361/)
  - [不養笨重 BI 伺服器：Quarto、R Shiny、Harlequin、VisiData 與 Textual TUI 輕量戰情室實戰](/posts/lightweight-dw-warroom-quarto-shiny-textual/)
