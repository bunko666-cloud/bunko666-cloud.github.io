---
title: "不只是報表：用 Oracle 26ai × PostgreSQL 19 拆解銷售口徑陷阱、RoaringBitmap 58 倍加速與可稽核 AI 歸因"
date: 2026-12-12T18:45:00+08:00
draft: false
description: "以 120 萬列雙庫實跑數據說話：揭開雙 11 跨月退貨、同店成長灌水與促銷假繁榮三大陷阱，實測 pg_roaringbitmap 最高 58.3 倍加速與有唯讀護欄的 Hybrid RAG 銷售歸因。"
tags: ["Oracle 26ai", "PostgreSQL 19", "銷售分析", "RoaringBitmap", "DuckDB", "Hybrid RAG", "一對一教學"]
ShowToc: true
TocOpen: false
---

{{< youtube id="1uejf_PETnk" title="系列三｜Oracle 26ai × PostgreSQL 19 銷售分析實戰 60 秒預告" >}}

很多團隊以為「銷售分析」就是把訂單表倒進 BI 工具、拉幾張折線圖跟圓餅圖。直到某天週會上，財務部跟電商部報出來的毛利率差了 5 個百分點、促銷檔期業績創高卻發現月底現金流反而變薄，大家才驚覺：**問題從來不是圖表不夠漂亮，而是底層口徑、效能與歸因機制根本沒站穩。**

在[系列三｜Oracle 26ai × PG19 銷售分析實戰](/courses/sales-analytics-oracle-pg/)裡，我們用虛構品牌「台味選物 OmniSales TW」（官網／App／24 家實體門市／B2B 通路）的確定性資料集 `tw_sales_dw`（`1,200,756` 筆訂單明細、淨營收 `11.48 億`、毛利 `4.60 億`），在 **PostgreSQL 19.0** 與 **Oracle AI Database 26ai Free** 兩套最新版資料庫上同步真機實跑、逐分對帳 **0.00 誤差**，把銷售分析最痛的四道關卡一次拆穿。


![系列三｜Oracle 26ai × PG 19 銷售分析實戰總覽](/images/posts/series-overviews/series3-sales-overview.png)
## 一、別再被「表面營收」騙了：三個最常見的銷售口徑陷阱

在模組一（Ch01–Ch04），我們刻意在資料裡埋了真實零售業每季都在發生的三個陷阱，用雙庫 SQL 逐筆對帳：

1. **雙 11 跨月退貨失真**：如果退貨直接認在「退貨發生月」，11 月表面退貨率只有 `2.65%`，看起來一片祥和，結果 12 月退貨率瞬間暴衝到 `11.80%`；把退貨正確歸回原訂單月後，才看見真相——11 月真實退貨率其實高達 **`7.97%`**，12 月則是 **`5.16%`**。
2. **新展店灌水同店成長（SSSG）**：把 4 家新開門市也一起算進實體總營收，上半年成長率看起來有 `+25.52%`；嚴格鎖定同店名單（comp20）重算，真實同店成長其實只有 **`+10.64%`**。
3. **促銷 26 的假繁榮與檔後宿醉**：檔期日均營收衝上 `160.5 萬`（對比基準 `+57.57%`），表面營收成長 `+10.36%`，但扣除折扣毛利侵蝕（`-67.15%`）與檔後 3 週顯著透支（以 PG `PL/R`、`PL/Python` 與 Oracle `STATS_T_TEST` 做 Welch t 檢定，`p = 0.000302`），這檔活動實際淨損 **`-205.3 萬`**（ROI `-135.53%`）。在 Ch19 的 R Shiny What-If 模擬器裡一拉滑桿就更清楚：這檔促銷必須做到 **`162.96%`** 的量增才能打平。

## 二、精確去重與跨品類共購：`pg_roaringbitmap` 實機跑出 58.3 倍，也誠實攤開成本

做會員留存（DAU / WAU / MAU、新客／留存／回流／流失拆解）或 6×6 跨品類共購矩陣時，傳統 `COUNT(DISTINCT customer_id)` 一遇到多月或多品類交叉就會變慢；而改用近似演算法（像 Oracle `APPROX_COUNT_DISTINCT`），在我們 30 個月實測裡雖然跑得較快，卻有 **`-2.60% ~ +6.08%`** 的漂移（沒有任何一個月精確命中）。

在 Ch08 與 Ch10，我們在 rocky2 真機實測了 PostgreSQL 的 **`pg_roaringbitmap`**（熱快取 5 輪中位數，所有精確法結果 0 誤差）：

- **Ch10-A（15 組跨品類共購買家數）**：PG RoaringBitmap **`9.89 ms`** vs Oracle SQL `305.42 ms`（`30.9×`）vs PG SQL `575.98 ms`（**`58.3×`**）。
- **Ch8-B（18 個月買家生命週期拆解）**：PG RoaringBitmap **`27.63 ms`** vs Oracle SQL `512.82 ms`（`18.6×`）vs PG SQL `1,506.07 ms`（**`54.5×`**）。
- **Ch8-A2（30 個月精確 MAU）**：PG RoaringBitmap **`27.11 ms`** vs PG SQL `389.23 ms`（`14.4×`）。

但實戰課不能只報喜不報憂，我們把代價跟邊界也一起量出來：

- **空間與寫入代價**：預聚合表 `agg_daily_customer_rb` 僅 **`4.27 MiB`**（主表 `248.5 MiB` 的 `1.72%`），全量重建 **`391.8 ms`**，雙 11 單日增量寫入 **`1.535 ms`**。
- **適用邊界**：在 Ch10-B 圈選 `8,891` 位特定 SKU 跨售受眾時，因為沒有另建 SKU 級 bitmap 表，加速倍率就收斂為 **`2.5×`**（`19.73 ms` vs `49.74 ms`）。知道什麼時候該用、什麼時候不該過度設計，才是工程判斷。

## 三、雙庫 0.00 誤差對照＋開源輕量戰情室

跟系列二一樣，系列三直接把 **Oracle 26ai Free** 與 **PostgreSQL 19.0** 並排實跑：

- Oracle `MATCH_RECOGNIZE` vs PG Window（抓出 `299/300` 連續退貨異常戶）
- Oracle `OML4SQL` Apriori vs PG SQL（挖出咖啡豆＋濾紙＋保溫杯 Lift `54.26`）
- Oracle `MODEL ... ITERATE` vs PG `PL/R` Holt 與 **DuckDB 2.0** 本地高速切片（月底達標推估誤差 `+0.47%`）

前端不綁任何昂貴商業授權，全部接上輕量開源工具：**Quarto** 單檔管理層週月報、**VisiData／Harlequin** 終端現場排查、**Evidence.dev** SQL-as-Code 自助看板，以及 **R Shiny** 促銷 What-If 模擬器。

## 四、壓軸：讓 AI 在唯讀護欄裡給出「附單號的可稽核歸因」

最後一章（Ch20），我們回答主管最常問的問題：「**為什麼 2026 Q1 咖啡品類毛利率從 40.73% 掉到 33.02%？**」

這套 Hybrid RAG 歸因顧問不讓 LLM 自由發揮寫 SQL，而是走三層嚴格契約：

1. **結構化 SQL 證據**：鎖定語意層 View，確認毛利驟降與 `1,523` 筆 `LEAK` 原因退貨高度吻合。
2. **向量語意檢索**：用 PG `pgvector` HNSW 與 Oracle 原生 `VECTOR` 同步比對 `12,000` 筆客訴，雙庫 Top-20 逐字完全一致，直接抓出 `375` 筆杯蓋漏水客訴與原始單號。
3. **唯讀資料庫護欄**：全程以最小權限帳號 `sales_ro`／`SALES_RO` 執行，實測 **9/9 注入 DML／DDL 攻擊在兩套資料庫全數攔截**。

## 預約 15 分鐘免費課前確認

完整的 5 大模組 20 章課綱與實測明細，都整理在 **[系列三｜Oracle 26ai × PG19 銷售分析實戰](/courses/sales-analytics-oracle-pg/)**。如果你正想把公司銷售報表升級到財務級口徑、高速去重與可稽核 AI 分析，歡迎先約 15 分鐘免費課前確認，直接聊聊你手上的資料與題目。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
