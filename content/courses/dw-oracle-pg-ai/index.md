---
title: "系列二｜Oracle 26ai × PG19 × R × 資料倉儲 × AI Agent（5 模組 21 章）"
weight: 20
description: "L2 → L3｜同時駕馭最新版 Oracle AI Database 26ai 與 PostgreSQL 19，搭配開源好工具，從公司基本 BI 一步步長成預測分析與可稽核 AI 戰情室。"
layout: "single"
ShowToc: true
TocOpen: false
hideMeta: true
---

| 難度級距 | 先備條件 | 課程規模 | 課程總覽 |
|---|---|---|---|
| **L2 → L3**（進階工程 → 架構與 AI 落地） | 熟悉 SQL 與基本 Linux 操作 | 5 模組 21 章＋19 支終端機實測影片（完整一套一次貫穿） | [← 返回全系列總覽](/courses/) |

{{< youtube id="8wn1xg5cUbY" title="Oracle 26ai × PostgreSQL 19 × R × 資料倉儲 × AI Agent 戰情室 60 秒實戰預告" >}}


![系列二｜Oracle 26ai × PG 19 × R × DW × AI Agent 實測總覽](/images/posts/series-overviews/series2-dw-ai-overview.png)
## 從公司基本 BI 一路長到 AI：最新版雙庫 × 開源工具整合

這是一門**非常深入的完整實戰課程，相當於一位資深顧問直接帶著你做一整套系統**——不是只講突發救火或單點語法，而是一段跟著公司資料能力一起長大的完整實戰路線。

以同一套「台灣智慧零售 × 冷鏈物流」示範情境（`tw_supply_dw`，百萬列 `fact_sales` 虛構資料）貫穿 **5 大模組、21 章、19 支終端機實測影片**，這門課直接**大放送同時帶你實跑最新版的 Oracle AI Database 26ai Free 與 PostgreSQL 19.0**——讓你一次學會兩套最新版、幫想**從 Oracle 移轉到 PostgreSQL** 的團隊建立真實可對照的效能與語法依據，由 Oracle 與 PostgreSQL 都深入的專家直接現身說法帶你實作。

搭配一整套好用、輕量的**開源工具**（R、Quarto、R Shiny、DuckDB、Harlequin、VisiData、Evidence.dev、Python Textual TUI），我們從最基本的公司 BI 報表起步，一路長出異常偵測、銷量預測、配送路網、混合檢索（Hybrid RAG / GraphRAG）與有護欄的唯讀 AI Agent 戰情室——最後再用一場雙 11 冷鏈風暴做壓軸總驗收。

想先看完整成長脈絡，可以先讀這篇導讀：[從基本 BI 一路長到 AI：同時駕馭最新版 Oracle 26ai 與 PostgreSQL 19，串起開源工具打造企業戰情室](/posts/oracle26ai-pg19-bi-to-ai-growth-story/)。

所有章節秉持「先實跑、再寫講義」原則，雙庫執行計畫、誤差核對與踩坑紀錄皆保留逐字驗證 log，以完整課程一次帶你從公司基本 BI 到 AI 戰情室全程貫穿。

## 五大模組 21 章完整課綱

### 模組一｜資料倉儲核心與語意層（4 章・L2）

1. 星狀模型與物流雙事實表建模（PG 19／Oracle 26ai 同源確定性載入，百萬列金額逐分一致）
2. 範圍分區與分區剪枝實戰（PG `8.15 ms` vs `66.57 ms`；Oracle `948` vs `8,178` buffers）
3. Cube 物化視圖、`GROUPING` 位元遮罩、Oracle `QSM-01361` 查詢改寫排障與 Analytic View
4. 語意 View 接口與唯讀角色安全邊界（底表讀取與寫入雙層攔截）

### 模組二｜進階分析 SQL 與時序處理（4 章・L2）

1. 台灣假日曆與時間序列缺日補齊（雙 11 暴增 `4.53×` 列數／`5.61×` 金額）
2. 冷鏈超溫與 OTIF 連跌偵測（Oracle `MATCH_RECOGNIZE` vs PG Window 函式，抓出 `N01-A1-CH` 連跌 6 天 `0.9500 → 0.2000`）
3. 補貨試算與 BOM 斷料衝擊（Oracle `MODEL` vs 遞迴 CTE，8,400 列跨庫逐列一致）
4. 感測器與出貨時序對齊（DuckDB `ASOF JOIN` `26 ms` vs PG `LATERAL` `193 ms`，14,060 站點完全一致）

### 模組三｜資料庫內分析（PL/R、PL/Python、OML4SQL）與配送路網（5 章・L2 → L3）

1. PG 19 `PL/R` 資料庫內統計與冷鏈異常偵測（40,368 車時 MAD 抓出 28 異常時段、7 天銷量預測 MAPE `2.56%`）
2. Oracle 26ai `OML4SQL` 庫內建模（指數平滑 MAPE `3.5%`、One-Class SVM）與外部 R SQL-first 協作架構
3. PG 19 PostGIS 與 `pgRouting` 物流配送路徑規劃（14 門市 TSP 路線 `217.66 km → 80.77 km`）
4. Oracle 26ai `SQL/PGQ` 屬性圖供應鏈網路與斷鏈繞道（主倉 `WH-N01` 斷線，100 家主配門市中 94 家斷鏈、僅 6 家可經中倉繞道）
5. PG 19 `PL/Python`（`plpython3u`）資料庫內分析與 `PL/R` 橫向對比（MAD 與預測逐列對齊、`untrusted` 安全邊界實測、`pgvector` 批次餘弦與 `scikit-learn` IsolationForest）

### 模組四｜語意層護欄與混合檢索（Hybrid RAG / GraphRAG，4 章・L3）

1. 語意層與「View 即接口」對抗失控 Text-to-SQL（實測全表加總 Cube MV 未鎖 `grp_mask` 營收灌水 **32.00 倍**）
2. PG 19 `pgvector` HNSW ＋ `pg_trgm` 繁中 Hybrid RAG（RRF 融合與 SQL 前置過濾）
3. Oracle 26ai 原生 `VECTOR` HNSW AI Vector Search（2,000 支 FLOAT32 向量逐位元一致，40/40 Top-10 精確餘弦跨庫吻合）
4. GraphRAG：`SQL/PGQ` ＋ 向量檢索多跳根因追溯（精算斷鏈日均衝擊 `229,694.61` 元＝`31.09%`）

### 模組五｜AI Agent 唯讀工具契約與開源多前端戰情室（Capstone，4 章・L3）

1. AI Agent 唯讀工具契約與 MCP 安全架構（4 支工具 PG／Oracle 輸出逐字一致，5 類寫入／越權攻擊全數攔截）
2. Quarto 單檔管理層簡報與 R Shiny 互動式戰情儀表板
3. Harlequin 與 VisiData 終端機 SQL／CSV 現場排查工作流
4. Evidence.dev SQL 報表與 Python Textual TUI 戰情室

## 適合對象

- **資料倉儲工程師／DBA／正在評估 Oracle 移轉 PG 的團隊**：一次掌握 Oracle 26ai 與 PG 19 兩個最新版，拿到真實可對照的語法、執行計畫、分區與物化視圖實測依據，不用只看文件紙上談兵。
- **想從基本 BI 升級到 AI 的團隊與技術主管**：想用開源好工具把現有報表一路升級到統計預測、RAG、GraphRAG 與有護欄的 AI Agent。
- **資料科學家／分析師**：想善用 `PL/R`、`PL/Python`、`OML4SQL`、DuckDB、Quarto 與 R Shiny，把模型與戰情看板直接接在資料庫邊界。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
