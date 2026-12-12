---
title: "系列三｜Oracle 26ai × PG19 銷售分析實戰（5 模組 20 章）"
weight: 30
description: "L2 → L3｜從財務口徑對帳、雙 11 跨月退貨陷阱與 pg_roaringbitmap 實機加速 58.3 倍，到 Quarto／Evidence／R Shiny 戰情室與可稽核 Hybrid RAG 銷售歸因。"
layout: "single"
ShowToc: true
TocOpen: false
hideMeta: true
---

| 難度級距 | 先備條件 | 課程規模 | 課程總覽 |
|---|---|---|---|
| **L2 → L3**（進階工程 → 架構與 AI 落地） | 熟悉 SQL 與基本資料分析經驗 | 5 模組 20 章（雙庫全量實跑・0.00 誤差對帳） | [← 返回全系列總覽](/courses/) |

{{< youtube id="1uejf_PETnk" title="系列三｜Oracle 26ai × PostgreSQL 19 銷售分析實戰 60 秒預告" >}}


![系列三｜Oracle 26ai × PG 19 銷售分析實戰總覽](/images/posts/series-overviews/series3-sales-overview.png)
## 不只是畫圖表：把銷售分析的口徑、效能與 AI 歸因一次做到可稽核

多數公司的銷售報表看起來很熱鬧，但只要財務、營運、電商主管坐在一起對數字，立刻就卡關：**退貨到底認在退貨月還是原訂單月？新開門市算不算同店成長？大檔促銷業績衝高了，扣除毛利侵蝕跟檔後透支到底有沒有賺？**

這門**[系列三｜銷售分析實戰課](/courses/sales-analytics-oracle-pg/)**以虛構品牌「台味選物 OmniSales TW」（官網／App／24 家實體門市／B2B 通路）為貫穿案例，將同一份確定性產生的 `tw_sales_dw`（13 張表、`1,200,756` 筆訂單明細、淨營收 `11.48 億`、毛利 `4.60 億`）同時載入 **PostgreSQL 19.0** 與 **Oracle AI Database 26ai Free**，**20 章全部雙庫真機實跑、逐列逐欄對帳 0.00 誤差**。

想先看完整案例脈絡與實測數字拆解，可以先讀這篇導讀：[不只是報表：用 Oracle 26ai × PostgreSQL 19 拆解銷售口徑陷阱、RoaringBitmap 58 倍加速與可稽核 AI 歸因](/posts/oracle26ai-pg19-sales-analytics-roaringbitmap-rag/)。

## 實機基準亮點：`pg_roaringbitmap` vs 雙庫 SQL（熱快取 5 輪中位數）

為了讓學員看見真實取捨而不只聽口號，本系列在 rocky2 實機完整量測了 Ch08 與 Ch10 的精確去重與跨品類共購（所有精確法結果 `0` 誤差；Oracle `APPROX_COUNT_DISTINCT` 誤差 `-2.60% ~ +6.08%`）：

| 實測場景 | PG `pg_roaringbitmap` | PG 19 SQL | Oracle 26ai SQL | Bitmap 加速倍率 |
|---|---:|---:|---:|---|
| **Ch10-A｜6×6 品類 15 組共購買家數** | **9.89 ms** | 575.98 ms | 305.42 ms | **58.3×** vs PG / **30.9×** vs Oracle |
| **Ch8-B｜18 個月買家生命週期拆解** | **27.63 ms** | 1,506.07 ms | 512.82 ms | **54.5×** vs PG / **18.6×** vs Oracle |
| **Ch8-A2｜30 個月精確 MAU** | **27.11 ms** | 389.23 ms | 251.54 ms | **14.4×** vs PG / **9.3×** vs Oracle |
| **Ch10-B｜8,891 人受眾圈選（無 SKU bitmap）** | **19.73 ms** | 49.74 ms | 123.59 ms | **2.5×** vs PG / **6.3×** vs Oracle（誠實揭露適用邊界） |

公平計入維護成本：預聚合表 `agg_daily_customer_rb` 僅佔 **`4.27 MiB`**（主表 `248.5 MiB` 的 `1.72%`），全量重建 **`391.8 ms`**（加主鍵 `5.1 ms`），雙 11 單日增量寫入僅 **`1.535 ms`**。

## 五大模組 20 章完整課綱

### 模組一｜銷售口徑與財務對帳（Ch01–Ch04・L2）

1. **Ch01 銷售星狀模型與雙庫確定性建置**：36 個月範圍分區剪枝、13 張表雙庫載入 67/67 鍵 `0.00` 誤差、`FLOAT` 浮點數精度漂移實證
2. **Ch02 退貨折讓、跨月沖銷與真實毛利**：揭穿雙 11 跨月退貨失真（11 月退貨率表面 `2.65%` → 歸回原訂單月真實 **`7.97%`**；12 月 `11.80%` → `5.16%`）與 Oracle 26ai 原生 `FILTER (WHERE ...)`
3. **Ch03 促銷折扣分攤與多維度彙總**：價量結構拆解（PVM）與促銷 26 假繁榮真相（營收 `+10.36%`、毛利反跌 **`-67.15%`**、ROI **`-135.53%`**）
4. **Ch04 商業日曆與成長率口徑**：剔除新展店灌水算出真同店成長 SSSG（**`+10.64%`** vs 表面 `+25.52%`），建立 `v_sales_kpi_month` 與 `mv_sales_cat_month` 語意層

### 模組二｜會員價值與留存（Ch05–Ch08・L2）

5. **Ch05 RFM 會員分層與價值矩陣**：拆解 `NTILE(5)` 同分漂移陷阱（影響 `22,654` 位會員）與確定性分桶設計
6. **Ch06 Cohort 同期群留存與回購週期**：避免舊會員邊界誤算首購月，建立可跨庫核對的留存矩陣
7. **Ch07 行為模式偵測：`MATCH_RECOGNIZE` vs PG Window**：雙庫精準抓出 `299/300` 位連續退貨異常戶，逐列 0 誤差
8. **Ch08 可加總的精確不重複買家數（DAU / WAU / MAU）**：`pg_roaringbitmap` 精確去重與 18 個月生命週期拆解（對照 Oracle `APPROX_COUNT_DISTINCT` 漂移與實機效能基準）

### 模組三｜購物籃、品類與促銷真偽（Ch09–Ch12・L2 → L3）

9. **Ch09 購物籃關聯規則與 `OML4SQL` 對照**：挖出明星組合「咖啡豆＋濾紙＋保溫杯」（`28,781` 筆訂單、Lift **`54.26`**），對照 Oracle `OML4SQL` Apriori 與 PG SQL
10. **Ch10 `roaringbitmap` 跨品類共購與受眾圈選**：15 組品類共購 `9.89 ms`（**58.3×**），精準圈出 `8,891` 位高潛力跨售名單並剖析 SKU 級邊界
11. **Ch11 ABC-XYZ 品類九宮格與長尾診斷**：實測動態分類與靜態標籤僅 `162/600` 相符，避免靠過時分類誤判庫存
12. **Ch12 促銷真偽檢驗與增量毛利分析**：用 PG `PL/R`、`PL/Python` 與 Oracle `STATS_T_TEST` 做 Welch t 檢定，證實促銷 26 檔後 3 週顯著透支（`p = 0.000302`）

### 模組四｜漏斗、達標與預測（Ch13–Ch16・L2 → L3）

13. **Ch13 電商轉換漏斗與流失斷點分析**：定位 `mobile_web` 結帳漏水斷點與裝置轉換落差
14. **Ch14 B2B 商機漏斗與業務配額達成**：解開簽約達標率 `118.51%` 與實際出貨僅 `14.70%` 的結構性落差
15. **Ch15 月底達標推估與滾動營收預測**：結合去年同期月內佔比做 Pace-to-Target（誤差僅 **`+0.47%`**），並對照 PG `PL/R` Holt 與 Oracle `MODEL ... ITERATE`
16. **Ch16 DuckDB 本地高速切片與跨庫對帳**：用 DuckDB 2.0 直連 PG `ATTACH` 與 CSV 切片，10/10 檢查鍵 0.00 誤差

### 模組五｜開源銷售戰情室與可稽核 AI 歸因（Ch17–Ch20・L3）

17. **Ch17 Quarto 自動化週月報與終端查數**：單檔 HTML 主管簡報＋VisiData／Harlequin 現場 SQL 秒查異常
18. **Ch18 Evidence.dev 自助 SQL 銷售看板**：SQL-as-Code 網頁看板建置，與 PG 語意 View 全量對帳 0.00 誤差
19. **Ch19 R Shiny 促銷與毛利 What-If 模擬器**：互動試算損益平衡（促銷 26 需增幅 `162.96%` 才打平，實績僅 `57.57%`，淨損 `-205.3 萬`），9/9 數學核對一致
20. **Ch20 可稽核 AI 銷售歸因顧問（Hybrid RAG ＋ 唯讀護欄）**：串連結構化 SQL（咖啡毛利率 `40.73% → 33.02%`、`1,523` 筆 `LEAK` 退貨）與向量客訴檢索（雙庫 Top-20 逐字吻合、`375` 筆漏水客訴），並以唯讀角色 `sales_ro`／`SALES_RO` 實測 **9/9 注入 DML/DDL 全數攔截**

## 適合對象

- **銷售／營運／商業分析師與 BI 工程師**：受夠各部門口徑打架、想建立可稽核財務級銷售模型與自動化開源戰情室。
- **資料工程師／DBA／雙庫評估團隊**：想一次上手最新 **Oracle 26ai** 與 **PostgreSQL 19** 的分析 SQL、`pg_roaringbitmap`、庫內統計與 DuckDB 協作。
- **想把 AI 安全接上銷售數據的技術主管**：希望 AI 不只會聊天，而是在嚴格語意層與唯讀護欄內產出附原始單號與證據鏈的歸因報告。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
