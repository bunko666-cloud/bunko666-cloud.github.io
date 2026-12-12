---
title: "系列一｜台灣 3D 地理資訊服務（7 階段 42 單元）"
weight: 10
description: "L1 → L2｜100% 台灣政府開放資料＋PostgreSQL 19、PostGIS、Rust Martin、MapLibre GL JS，從零自建雙北 3D 地理資訊服務，附 QGIS 選修。"
layout: "single"
ShowToc: true
TocOpen: false
hideMeta: true
---

| 難度級距 | 先備條件 | 規模與切分彈性 | 課程總覽 |
|---|---|---|---|
| **L1 → L2**（基礎實戰 → 進階工程） | 會基本 `SELECT / JOIN / GROUP BY` 即可 | 7 階段 42 單元＋QGIS 選修，可依需求單選階段 | [← 返回全系列總覽](/courses/) |

{{< youtube id="eLrwNDHpR5E" title="雙北 3D 地理資訊服務 60 秒精華預告" >}}


![系列一｜台灣 3D 地理資訊服務實測總覽](/images/posts/series-overviews/series1-twgeo-overview.png)
## 不用被商業地圖 API 綁住：從零自建台灣 3D 地理資訊服務

在實務開發裡，只要系統碰到門牌定位、周邊設施搜尋、向量圖磚或 3D 地形渲染，這樣的地理服務往往都需要付費——不是綁定商業地圖 API 按量計費，就是定期支付圖資授權與託管費用。流量一上來，長期開銷相當可觀，資料主導權與查詢彈性也受制於外部平台。

{{< cta href="https://bunko666-cloud.github.io/twgeo-demo/" label="開啟 3D 互動展示站（台灣空間資料・Astro＋MapLibre）" note="想先看成果？第二站「台灣空間資料 3D 互動展示站」已上線：雙北 1,512 村里服務缺口、pgRouting 真實步行等時圈與信義區 OSM 3D 建物，直接在瀏覽器操作，零商業地圖 API。" >}}

這門課帶你走另一條路：**100% 使用台灣政府開放資料（OGDL-TW-1.0）搭配開源技術堆疊（PostgreSQL 19、PostGIS、Rust Martin、MapLibre GL JS）**，從零把雙北 733,848 筆真實門牌、27,187 處官方設施、1,512 個村里 3D 建築與陽明山真實地形，親手架在自己的機器上，實測 Martin 圖磚吞吐可達 4,901 req/s（比 Python 快 78.7 倍）。

## 七階段 42 個實戰單元

共七階段，每階段 6 個單元，合計 42 個實戰單元。可依需求從任一階段切入學習。

### 階段一｜雙北真實公開資料匯入與清理（L1）

PostgreSQL 實戰基本功：Staging、異體字與字元陷阱、複合地址拆解、視窗函式去重、主檔檢核、一鍵可重跑＋自動驗收。

1. 環境就緒與「先原樣進 Staging，別急著改原檔」
2. 肉眼看不出的字元陷阱（編碼、全半形、異體字「巿」vs「市」）
3. 一地址多門牌、樓層、括號與舊地名拆解
4. 重複資料與「合併門牌」的取捨（`GROUP BY`、視窗函式）
5. 對照主檔抓鬼與資料品質分級（QA Tag／Confidence）
6. 把整套清洗整理成「一鍵可重跑＋自動驗收」的 SQL 流程

### 階段二｜PostGIS 空間資料與跨縣市查詢（L1 → L2）

1. PostGIS 啟用與 4326／3826 空間表
2. 座標系統與真實公尺距離（WGS84／TWD97）
3. 落點判區 `ST_Contains`：點落哪一里
4. 半徑搜尋 `ST_DWithin` 與跨縣市生活圈
5. 最近鄰居 KNN `<->` 與毫秒實測
6. 綜合實戰：雙北 4 個熱區選址評比＋自動驗收閘門

### 階段三｜百萬級效能調校與地址比對（L2）

1. 讀懂 `EXPLAIN (ANALYZE, BUFFERS)` 與無索引 `Seq Scan`
2. B-Tree 複合索引、`text_pattern_ops` 與 `LIKE '%...%'` 陷阱（462×）
3. `pg_trgm` GIN 三字元索引與中文地址模糊比對排序（143×）
4. PostGIS GiST 空間索引與兩大常見反模式實測對照（13.7×）
5. 全臺 568 萬門牌只讀實測與三源設施信心分級解剖
6. 索引體積與維護成本盤點＋階段三自動驗收閘門

### 階段四｜只讀安全 API 與空間專題原型（L2）

1. 最小權限只讀角色與 API 視圖介面
2. 安全參數化地址搜尋與半徑查詢 SQL 函式
3. PostGIS 原生 `ST_AsMVT` 向量圖磚即時產生
4. 零框架單檔 Python 只讀 API ＋ MVT 端到端實測（防 SQL Injection）
5. 全臺 568 萬筆 `geo63` 正式只讀服務實測對照
6. 寫入攔截與階段四自動驗收閘門

### 階段五｜互動地圖前端與 3D 向量圖磚視覺化（L2）

MapLibre GL JS 2D／3D 一鍵切換、村里立體柱塊、陽明山真實地形與跨市 3D 導覽。

1. 雙北 1,512 村里熱區物化視圖與 `ST_AsMVT` 多邊形圖磚
2. 7 大類 32 子類設施圖例配色視圖與雙圖磚核對
3. 零框架純 HTML 串接 MapLibre GL JS 與國土測繪中心底圖
4. `zoom 12–14` 多層級向量圖磚體積與多邊形簡化實測
5. 地圖網頁、圖例 API 與雙 MVT 圖磚端到端 HTTP 實測
6. 只讀角色執行階段五自動驗收閘門

### 階段六｜商業級上線部署與圖磚快取交付（L2）

1. Martin 自動發布 PostGIS 圖磚函式與快取冷熱對照
2. Python 手刻圖磚（無快取）vs Martin 快取命中壓測對照（4,901 req/s vs 62.3 req/s，78.7×；Martin 2.1.0 預設 256 MB 圖磚快取）
3. Nginx 反向代理磁碟快取、限流與 `systemd` 服務範本
4. OGDL-TW-1.0 商業授權顯名、只讀權限與零機密自動稽核
5. 一鍵啟動／健康檢查／優雅停止腳本實測
6. 商業交付總驗收閘門

### 階段七｜雙北 3D 地形 DEM 與建物立體化實戰（L2）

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

## 適合對象

- **後端／資料工程師**：會寫基本 SQL，但碰到真實髒資料、PostGIS 或百萬筆效能就卡關，想少走彎路。
- **資料分析師／BI 人員**：想把地址、門市、客群或政府開放資料整理成可分析、可畫圖的乾淨資料庫，不再靠 Excel 手工苦撐。
- **技術主管／接案開發者**：公司有地址定位、選址、派工或自建地圖需求，不想長期付費受制於商業地理 API。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
