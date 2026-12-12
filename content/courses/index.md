---
title: "一對一實戰課"
description: "謙哥一對一實戰教學：預錄操作示範教材＋一對一線上現場陪跑。涵蓋「雙北 3D 地理資訊服務（7 階段 42 單元）」與「Oracle 26ai × PG19 × R × DW × AI Agent（5 模組 21 章）」。"
layout: "single"
ShowToc: true
TocOpen: false
hideMeta: true
---

{{< youtube id="eLrwNDHpR5E" title="雙北 3D 地理資訊服務 60 秒精華預告" >}}

## 不用被商業地圖 API 綁住：從零自建台灣 3D 地理資訊服務

在實務開發裡，只要系統碰到門牌定位、周邊設施搜尋、向量圖磚或 3D 地形渲染，這樣的地理服務往往都需要付費——不是綁定商業地圖 API 按量計費，就是定期支付圖資授權與託管費用。流量一上來，長期開銷相當可觀，資料主導權與查詢彈性也受制於外部平台。

{{< cta href="https://bunko666-cloud.github.io/twgeo-demo/" label="開啟 3D 互動展示站（台灣空間資料・Astro＋MapLibre）" note="想先看成果？第二站「台灣空間資料 3D 互動展示站」已上線：雙北 1,512 村里服務缺口、pgRouting 真實步行等時圈與信義區 OSM 3D 建物，直接在瀏覽器操作，零商業地圖 API。" >}}

這門課帶你走另一條路：**100% 使用台灣政府開放資料（OGDL-TW-1.0）搭配開源技術堆疊（PostgreSQL 19、PostGIS、Rust Martin、MapLibre GL JS）**，從零把雙北 733,848 筆真實門牌、27,187 處官方設施、1,512 個村里 3D 建築與陽明山真實地形，親手架在自己的機器上，實測 Martin 圖磚吞吐可達 4,901 req/s（比 Python 快 78.7 倍）。

## 為什麼是「預錄示範 ＋ 一對一實戰」

授課模式是**標準預錄操作教材（課前預習／課後複習）＋ 謙哥一對一線上現場實戰陪跑**。不講書本語法，直接用真實政府公開資料與學員自己的業務資料，手把手跑出可上線的清洗流程、空間查詢與效能調校成果。

- **課前看示範先動手**：基礎安裝、練習包匯入與標準指令都有終端機示範影片與 SQL 腳本，每個單元都附可重跑的 SQL／程式碼練習包，不把一對一時間浪費在裝環境或等人打字。
- **現場時間 100% 用在刀口上**：謙哥直接看你寫的 SQL、帶你讀 `EXPLAIN ANALYZE` 抓瓶頸、拆解真實髒資料與異常案例，後半段可直接切入你自己工作上的資料或題目。
- **結業帶得走成品**：每個階段都有明確交付物（可重跑 SQL、自動驗收閘門、效能實測對照表或原型服務），不是只拿一份投影片。

## 七階段 42 個實戰單元

共七階段，每階段 6 個單元，合計 42 個實戰單元。可依需求分階段學習。

### 階段一｜雙北真實公開資料匯入與清理

PostgreSQL 實戰基本功：Staging、異體字與字元陷阱、複合地址拆解、視窗函式去重、主檔檢核、一鍵可重跑＋自動驗收。

1. 環境就緒與「先原樣進 Staging，別急著改原檔」
2. 肉眼看不出的字元陷阱（編碼、全半形、異體字「巿」vs「市」）
3. 一地址多門牌、樓層、括號與舊地名拆解
4. 重複資料與「合併門牌」的取捨（`GROUP BY`、視窗函式）
5. 對照主檔抓鬼與資料品質分級（QA Tag／Confidence）
6. 把整套清洗整理成「一鍵可重跑＋自動驗收」的 SQL 流程

### 階段二｜PostGIS 空間資料與跨縣市查詢

1. PostGIS 啟用與 4326／3826 空間表
2. 座標系統與真實公尺距離（WGS84／TWD97）
3. 落點判區 `ST_Contains`：點落哪一里
4. 半徑搜尋 `ST_DWithin` 與跨縣市生活圈
5. 最近鄰居 KNN `<->` 與毫秒實測
6. 綜合實戰：雙北 4 個熱區選址評比＋自動驗收閘門

### 階段三｜百萬級效能調校與地址比對

1. 讀懂 `EXPLAIN (ANALYZE, BUFFERS)` 與無索引 `Seq Scan`
2. B-Tree 複合索引、`text_pattern_ops` 與 `LIKE '%...%'` 陷阱（462×）
3. `pg_trgm` GIN 三字元索引與中文地址模糊比對排序（143×）
4. PostGIS GiST 空間索引與兩大常見反模式實測對照（13.7×）
5. 全臺 568 萬門牌只讀實測與三源設施信心分級解剖
6. 索引體積與維護成本盤點＋階段三自動驗收閘門

### 階段四｜只讀安全 API 與空間專題原型

1. 最小權限只讀角色與 API 視圖介面
2. 安全參數化地址搜尋與半徑查詢 SQL 函式
3. PostGIS 原生 `ST_AsMVT` 向量圖磚即時產生
4. 零框架單檔 Python 只讀 API ＋ MVT 端到端實測（防 SQL Injection）
5. 全臺 568 萬筆 `geo63` 正式只讀服務實測對照
6. 寫入攔截與階段四自動驗收閘門

### 階段五｜互動地圖前端與 3D 向量圖磚視覺化

MapLibre GL JS 2D／3D 一鍵切換、村里立體柱塊、陽明山真實地形與跨市 3D 導覽。

1. 雙北 1,512 村里熱區物化視圖與 `ST_AsMVT` 多邊形圖磚
2. 7 大類 32 子類設施圖例配色視圖與雙圖磚核對
3. 零框架純 HTML 串接 MapLibre GL JS 與國土測繪中心底圖
4. `zoom 12–14` 多層級向量圖磚體積與多邊形簡化實測
5. 地圖網頁、圖例 API 與雙 MVT 圖磚端到端 HTTP 實測
6. 只讀角色執行階段五自動驗收閘門

### 階段六｜商業級上線部署與圖磚快取交付

1. Martin 自動發布 PostGIS 圖磚函式與快取冷熱對照
2. Python 手刻圖磚（無快取）vs Martin 快取命中壓測對照（4,901 req/s vs 62.3 req/s，78.7×；Martin 2.1.0 預設 256 MB 圖磚快取）
3. Nginx 反向代理磁碟快取、限流與 `systemd` 服務範本
4. OGDL-TW-1.0 商業授權顯名、只讀權限與零機密自動稽核
5. 一鍵啟動／健康檢查／優雅停止腳本實測
6. 商業交付總驗收閘門

### 階段七｜雙北 3D 地形 DEM 與建物立體化實戰

1. 自架 20 m DEM 轉 Terrarium 地形圖磚（不依賴外部地形服務）
2. OSM 雙北建物 129,317 棟萃取、高度推估與清理
3. 建物立體 MVT 圖磚函式（`fill-extrusion` 用）
4. MapLibre 3D 地形＋建物擠出前端
5. 視角預設與圖磚效能實測
6. 階段七自動驗收閘門

## 選修單元：QGIS 直連 PostGIS＋Martin 桌面視覺化與報告出圖

網頁地圖給外部與一般同仁看，桌面版 QGIS 給分析師、顧問與講師做深度探索、空間除錯與印刷級出圖，兩邊共用同一套 PostgreSQL＋PostGIS。

1. **只讀直連 PostGIS**：用階段四只讀帳號 `twgeo_s4_api` 載入雙北 1,512 村里與 26,352 筆設施，開 3 個圖層 0.113 s；QGIS 端與 PostgreSQL 端兩道牆都擋住寫入。
2. **直掛 Martin 向量圖磚＋NLSC WMTS 底圖**：不開資料庫埠，QGIS 畫信義區 MVT 0.057 s。
3. **分色、Print Layout 出圖與 `.qgz` 交付**：村里設施密度 7 級分色、設施 7 組分類，輸出 300 dpi A4 PNG／PDF 報告（快取後地圖渲染 0.34–0.36 s）。

QGIS 為 GPLv2+ 自由軟體，分析、教學、出圖給客戶皆可免費使用。實測細節見 [實戰文章：QGIS 3.40 直連 PostGIS＋Martin 向量圖磚實戰](/posts/qgis-postgis-martin-workflow/)。

## 旗艦系列二：Oracle 26ai Free × PostgreSQL 19 × R × Data Warehouse × AI Agent {#dw-ai-series}

除了地理資訊服務之外，另一條旗艦實戰路線瞄準企業資料倉儲與 AI 落地：以同一套「台灣智慧零售 × 冷鏈物流」資料模型（`tw_supply_dw`，百萬列 `fact_sales` 虛構示範資料）貫穿 **5 大模組、21 章、19 支終端機實測示範影片**，在 **PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙資料庫**上同題實跑，從資料倉儲核心一路串到語意層護欄、Hybrid RAG、GraphRAG 與唯讀 AI Agent 戰情室。

所有章節秉持「先實跑、再寫講義」原則，雙庫執行計畫、誤差核對與踩坑紀錄皆保留逐字驗證 log，可單選模組或完整陪跑：

### 模組一｜資料倉儲核心與語意層（4 章）

1. 星狀模型與物流雙事實表建模（PG 19／Oracle 26ai 同源確定性載入，百萬列金額逐分一致）
2. 範圍分區與分區剪枝實戰（PG `8.15 ms` vs `66.57 ms`；Oracle `948` vs `8,178` buffers）
3. Cube 物化視圖、`GROUPING` 位元遮罩、Oracle `QSM-01361` 查詢改寫排障與 Analytic View
4. 語意 View 接口與唯讀角色安全邊界（底表讀取與寫入雙層攔截）

### 模組二｜進階分析 SQL 與時序處理（4 章）

1. 台灣假日曆與時間序列缺日補齊（雙 11 暴增 `4.53×` 列數／`5.61×` 金額）
2. 冷鏈超溫與 OTIF 連跌偵測（Oracle `MATCH_RECOGNIZE` vs PG Window 函式，抓出 `N01-A1-CH` 連跌 6 天 `0.9500 → 0.2000`）
3. 補貨試算與 BOM 斷料衝擊（Oracle `MODEL` vs 遞迴 CTE，8,400 列跨庫逐列一致）
4. 感測器與出貨時序對齊（DuckDB `ASOF JOIN` `26 ms` vs PG `LATERAL` `193 ms`，14,060 站點完全一致）

### 模組三｜資料庫內分析（PL/R、PL/Python、OML4SQL）與配送路網（5 章）

1. PG 19 `PL/R` 資料庫內統計與冷鏈異常偵測（40,368 車時 MAD 抓出 28 異常時段、7 天銷量預測 MAPE `2.56%`）
2. Oracle 26ai `OML4SQL` 庫內建模（指數平滑 MAPE `3.5%`、One-Class SVM）與外部 R SQL-first 協作架構
3. PG 19 PostGIS 與 `pgRouting` 物流配送路徑規劃（14 門市 TSP 路線 `217.66 km → 80.77 km`）
4. Oracle 26ai `SQL/PGQ` 屬性圖供應鏈網路與斷鏈繞道（主倉 `WH-N01` 斷線，100 家主配門市中 94 家斷鏈、僅 6 家可經中倉繞道）
5. PG 19 `PL/Python`（`plpython3u`）資料庫內分析與 `PL/R` 橫向對比（MAD 與預測逐列對齊、`untrusted` 安全邊界實測、`pgvector` 批次餘弦與 `scikit-learn` IsolationForest）

### 模組四｜語意層護欄與混合檢索（Hybrid RAG / GraphRAG，4 章）

1. 語意層與「View 即接口」對抗失控 Text-to-SQL（實測未鎖 `grp_mask` 直接加總 Cube MV 會讓營收灌水 **32.00 倍**）
2. PG 19 `pgvector` HNSW ＋ `pg_trgm` 繁中 Hybrid RAG（RRF 融合與 SQL 前置過濾）
3. Oracle 26ai 原生 `VECTOR` HNSW AI Vector Search（2,000 支 FLOAT32 向量逐位元一致，40/40 Top-10 精確餘弦跨庫吻合）
4. GraphRAG：`SQL/PGQ` ＋ 向量檢索多跳根因追溯（精算斷鏈日均衝擊 `229,694.61` 元＝`31.09%`）

### 模組五｜AI Agent 唯讀工具契約與多前端戰情室（Capstone，4 章）

1. AI Agent 唯讀工具契約與 MCP 安全架構（4 支工具 PG／Oracle 輸出逐字一致，5 類寫入／越權攻擊全數攔截）
2. Quarto 單檔管理層簡報與 R Shiny 互動式戰情儀表板
3. Harlequin 與 VisiData 終端機 SQL／CSV 現場排查工作流
4. Evidence.dev SQL 報表與 Python Textual TUI 戰情室

## 適合對象

- **後端／資料工程師**：會寫基本 SQL，但碰到真實髒資料、PostGIS 或百萬筆效能就卡關，想少走彎路。
- **資料分析師／BI 人員**：想把地址、門市、客群或政府開放資料整理成可分析、可畫圖的乾淨資料庫，不再靠 Excel 手工苦撐。
- **技術主管／接案開發者**：公司有地址定位、選址、派工或自建地圖需求，不想長期付費受制於商業地理 API。
- **資料倉儲／DBA／AI 應用工程師**：要在 PostgreSQL 與 Oracle 之間做架構選型、建置語意層護欄、或把 RAG 與唯讀 AI Agent 真正安全接上企業資料庫。

## 上課邊界

1. **範圍明確**：本課程為一對一實戰教學與陪跑，核心是帶學員自己做會、建立可維護能力，非代工外包。
2. **資料保密**：若學員帶入公司真實資料，建議先以去識別化／脫敏樣本練習；若有需要可簽署簡易保密協議（NDA）。

## 預約 15 分鐘免費課前確認 {#apply}

初次對談約 15 分鐘，免費。會先問三個問題：

1. 您目前在工作上最想解決哪一個具體問題？（資料太亂、查詢太慢、要做地圖／選址、還是地址清洗？）
2. 您目前的資料規模大概幾萬到幾百萬筆？平常寫 SQL 的熟練度到哪裡？
3. 上完這幾週後，您最希望手上多出哪一樣「回去就能用」的成果？

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
