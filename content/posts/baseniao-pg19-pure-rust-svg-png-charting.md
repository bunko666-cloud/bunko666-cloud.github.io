---
title: "八色鳥 baseniao 0.1.0：純 Rust PostgreSQL 19 記憶體內繪圖擴充（SVG／PNG 雙軌、16 套八色鳥與日系／現代配色主題）"
date: 2026-12-20T08:55:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "baseniao", "八色鳥", "Rust", "pgrx", "SVG", "PNG", "resvg", "tiny-skia", "資料視覺化", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 14 號成員八色鳥 baseniao 0.1.0 正式發布。有別於前 13 款成對推出可攜版，八色鳥刻意只做原生 Rust / pgrx 0.19.5 版本：內建純 Rust SVG 排版引擎、resvg + tiny-skia 光柵化器與內嵌 DejaVu Sans 字型，零外部 C 與系統字型依賴即可在 PostgreSQL 記憶體內直接完成清洗、統計到出圖的最後一哩路。全數 16 支 IMMUTABLE STRICT PARALLEL SAFE 函式、16 套配色主題（4 套八色鳥羽色、6 套現代科學、6 套日系美學），通過 PG 19.0 18/18 驗證組與 5,000 條 Sparkline 4 Workers 平行查詢 10.422 ms 實測。"
cover:
  image: "/images/baseniao-hero.jpg"
  alt: "八色鳥 baseniao 0.1.0：純 Rust PostgreSQL 19 記憶體內 SVG 與 PNG 繪圖擴充套件"
---

![八色鳥 baseniao Logo](/images/baseniao-logo.jpg)

前面十三隻台灣野生動物 PostgreSQL 擴充套件（從櫻花鉤吻鮭、穿山甲、梅花鹿、台灣藍鵲、台灣黑熊、石虎、雲豹，到白鼻心、帝雉、黑面琵鷺、台灣水鹿與台灣獼猴），已經把文字清洗、JSONB 處理、漏斗路徑、工作日曆、統計檢定、陣列分析、時序降採樣、財務分攤、區間併發、台灣證號資料品質到 URL／UTM 行銷歸因，全部搬進 PostgreSQL 記憶體裡貼近資料執行。

但過去每當資料在資料庫裡算完，團隊仍然得把查詢結果序列化送給 Python（Matplotlib／Seaborn）、Node.js 或外部 BI 伺服器，才能畫出一張折線圖、箱型圖或轉換漏斗。今天正式發布第 14 號成員——**八色鳥（`baseniao 0.1.0`，*Pitta nympha*，仙八色鶇）**，補上台灣野生動物系列的最後一塊拼圖：**在 PostgreSQL 記憶體裡直接完成「清洗 → 統計 → 出圖（SVG `text` 與 PNG `bytea`）」。**

## 為什麼八色鳥刻意只做純 Rust 原生版、不做 PL/pgSQL 可攜版

前 13 款擴充套件處理的都是資料運算與規則演算法，因此能同時提供 100% 位元一致的純 SQL / PL/pgSQL 可攜版；但**繪圖與光柵化屬於 PL/pgSQL 天生跨不過去的技術邊界**：

- **向量排版與座標軸刻度計算**：自動計算友善刻度（Nice Ticks）、多序列圖例配置、文字邊界寬度估算與 XML 安全跳脫。
- **抗鋸齒光柵化與字型量測**：將 SVG 向量路徑精準光柵化為高解析度像素陣列，並處理字型微調與子像素渲染。
- **PNG 壓縮編碼與跨平台零依賴**：若用外部 C 函式庫（Cairo、Fontconfig、ImageMagick），在不同 Linux 發行版或容器環境常踩到系統字型缺漏、共享函式庫版本衝突或 ARM64 編譯問題。

因此 `baseniao 0.1.0` 採用**純 Rust 原生架構**（`pgrx 0.19.5` + `resvg 0.45` / `tiny-skia`），並在編譯期直接將開源字型 **DejaVu Sans Regular & Bold** 內嵌進單一 `8.8 MiB` 的 `baseniao.so` 檔案中。安裝後**零外部 C 函式庫依賴、零系統字型依賴**，在 `x86_64` 與 `ARM64` 上都能輸出完全一致的圖表。

## 16 支純函式契約：`IMMUTABLE`、`STRICT`、`PARALLEL SAFE`

`baseniao` 全數 **16 支公開函式**在 `pg_proc` 系統目錄中皆嚴格驗證為 `provolatile = 'i'`（`IMMUTABLE`）、`proparallel = 's'`（`PARALLEL SAFE`）與 `proisstrict = true`（`STRICT`）。這代表相同的資料與主題選項保證畫出完全一致的 SVG 或 PNG，且能直接放進：

- **`GENERATED ALWAYS AS (...) STORED` 衍生欄位**：資料寫入或更新時自動產生對應的迷你走勢圖（Sparkline SVG），查詢報表列表零重算成本。
- **平行查詢（Parallel Query）**：對數千台感測器或數萬組指標同時批量繪圖時，PostgreSQL 規劃器可安心派發多個 Parallel Worker 平行渲染。

### A. 12 支圖表產生函式（皆回傳 SVG `text`，支援 `opts jsonb` 自訂主題、標題、尺寸與座標軸）

| 函式簽章 | 說明 |
| :--- | :--- |
| `baseniao_line_svg(labels text[], values float8[], opts jsonb DEFAULT '{}')` | 單序列折線／面積走勢圖，支援格線與資料點標記 |
| `baseniao_multi_line_svg(labels text[], series jsonb, opts jsonb DEFAULT '{}')` | 多序列折線比較圖，自動排版多組圖例 |
| `baseniao_bar_svg(labels text[], values float8[], opts jsonb DEFAULT '{}')` | 垂直／水平長條圖，可選擇顯示數值標籤 |
| `baseniao_grouped_bar_svg(labels text[], series jsonb, opts jsonb DEFAULT '{}')` | 分組（grouped）或堆疊（stacked）多序列長條圖 |
| `baseniao_scatter_svg(x float8[], y float8[], opts jsonb DEFAULT '{}')` | 散佈圖，可開啟自動 OLS 線性迴歸線與 R² 標註 |
| `baseniao_hist_svg(values float8[], bins int DEFAULT 12, opts jsonb DEFAULT '{}')` | 直方圖，支援自訂分箱數與平均數／中位數參考線 |
| `baseniao_boxplot_svg(groups text[], data jsonb, opts jsonb DEFAULT '{}')` | 多組箱型圖，自動計算 Q1／中位數／Q3、1.5×IQR 鬚線與離群點 |
| `baseniao_heatmap_svg(row_labels text[], col_labels text[], matrix jsonb, opts jsonb DEFAULT '{}')` | 二維矩陣熱力圖，自動依背景亮度切換深淺數字標籤 |
| `baseniao_funnel_svg(stages text[], values float8[], opts jsonb DEFAULT '{}')` | 轉換漏斗圖，自動計算每層轉換率與總體轉換率 |
| `baseniao_pie_svg(labels text[], values float8[], opts jsonb DEFAULT '{}')` | 圓餅圖／甜甜圈圖，含比例標示與圖例 |
| `baseniao_sparkline_svg(values float8[], opts jsonb DEFAULT '{}')` | 極簡迷你走勢圖，專為表格列內嵌與 `GENERATED` 欄位設計 |
| `baseniao_timeline_svg(items jsonb, opts jsonb DEFAULT '{}')` | 區間／甘特時間軸圖 |

### B. 4 支光柵化與主題工具函式

| 函式簽章 | 回傳型別 | 說明 |
| :--- | :--- | :--- |
| `baseniao_svg_to_png(svg text, scale float8 DEFAULT 2.0)` | `bytea` | 純 Rust `resvg` + `tiny-skia` 光柵化器，預設 2 倍 Retina 解析度輸出 PNG |
| `baseniao_svg_data_uri(svg text)` | `text` | 轉為 Base64 `data:image/svg+xml;base64,...`，可直接嵌入 HTML／Markdown |
| `baseniao_palette(theme text DEFAULT 'pitta_nympha')` | `jsonb` | 查詢指定主題的完整 8 色色票與底色／文字／格線配色 |
| `baseniao_themes()` | `jsonb` | 列出全數 16 套內建配色主題的名稱、分類與中英文顯示名 |

## 16 套內建配色主題（4 大風格）

八色鳥最迷人的特色正是羽色繽紛。`baseniao 0.1.0` 內建 **16 套精心調校的配色主題**，只需在 `opts` 中傳入 `"theme": "..."` 即可一鍵切換：

- **八色鳥羽色系列（4 套）**：
  - `pitta_nympha`（預設，台灣八色鳥／仙八色鶇：暖米紙底搭配翡翠綠、孔雀藍、緋紅與栗棕）
  - `pitta_rainbow`（彩虹八色鳥：深炭黑底 `#12151C` 搭配高對比寶石綠、亮青與緋紅，適合暗色儀表板）
  - `pitta_blue_winged`（藍翅八色鳥：純白底搭配清亮鈷藍、暖赭黃與翠綠，適合明亮簡報）
  - `pitta_banded`（斑紋八色鳥：琥珀金、靛藍與炭棕的溫潤深暖配色）
- **現代視覺化與科學系列（6 套）**：
  - `seaborn_deep`、`seaborn_muted`、`seaborn_pastel`、`seaborn_dark`（經典 Seaborn 4 款風格）
  - `okabe_ito`（色盲友善科學配色）、`viridis`（感知均勻連續色階）
- **日系美學系列（6 套）**：
  - `washi`（和紙：暖米和紙底 `#FAF7F0` 搭配墨灰與朱紅／青藍／苔綠）
  - `ukiyoe`（浮世繪：普魯士藍、茜紅、淺蔥與古紙底色）
  - `matcha`（抹茶侘寂：宇治抹茶與焙茶色系）
  - `aizome`（藍染：靛藍單色漸層）
  - `sakura`（櫻吹雪：淡櫻粉底與柔和花瓣色票）
  - `sumi`（水墨朱印：極簡水墨灰階搭配單一朱印重點色）

## 資料庫裡直接出圖，實務上怎麼用？

不少人第一次聽到「在 PostgreSQL 裡直接畫 SVG 與 PNG」，最直覺的疑問通常是：繪圖本來就在應用層或 BI 工具裡做，搬進資料庫到底解決了什麼問題？在真實營運與維運現場，以下五種場景最常讓人有感：

### 1. 大量批次產出（千戶報表、每週摘要、Email／PDF 附圖）

許多團隊每週或每月都要幫幾百家合作商戶、農場或上千顆感測器各自產生一張專屬走勢圖，再塞進 Email 或 PDF 月結報表裡。傳統做法得從資料庫把大量原始列序列化拉到外部，交給 Python Matplotlib 或無頭瀏覽器（Puppeteer／Playwright）一張一張渲染，不僅網路 I/O 沉重、常踩到容器字型缺漏與記憶體洩漏（OOM），排程動輒跑上十幾分鐘。

在 PostgreSQL 19 裡，因為 `baseniao` 全數函式都是 `IMMUTABLE`、`PARALLEL SAFE`，一句 SQL 就能透過 Parallel Query 吃滿多核 CPU，幾秒內在記憶體裡把幾千張 SVG 或 PNG 一次算完；也可以直接放進 `GENERATED ALWAYS AS (...) STORED` 欄位或 Materialized View 快取，寄信與產 PDF 服務只要拿現成圖檔貼上，整套脆弱的外部繪圖微服務可以直接下線。

### 2. 終端機與 `psql` 現場即時看圖

DBA 或後端工程師排查線上異常時，往往開著 SSH 連進機房、手裡只有一個 `psql` 視窗，既不想匯出 CSV 傳回本機，手邊也沒有現成的 BI 看板。搭配支援內嵌圖片協定的現代終端機（iTerm2、Kitty、WezTerm、Ghostty 或 `imgcat`／Sixel），在終端機裡直接跑一行指令就能把高解析 PNG 畫在眼前：

```bash
psql -Atc "SELECT encode(baseniao_svg_to_png(
  baseniao_line_svg(
    ARRAY['00h','04h','08h','12h','16h','20h'],
    ARRAY[2.1,2.3,2.8,5.9,3.4,2.2],
    '{"title":"Chiller #3 Overnight Temp","theme":"okabe_ito"}'::jsonb
  ), 2.0
), 'base64')" | base64 -d | imgcat
```

不切視窗、不寫臨時腳本、不搬動敏感資料到本機，在 `psql` 現場一眼就能看懂趨勢曲線。

### 3. 列表內嵌 Sparkline 與即時警報附圖

查詢門市排行榜、冷鏈溫感器狀態或機台清單時，最後一欄可以直接呼叫 `baseniao_sparkline_svg` 或 `baseniao_svg_data_uri`，為每一列即時附上一張極簡迷你走勢圖。前端表格或 HTML Email 零 JavaScript 圖表套件就能直接呈現，也不必為了畫一百條小折線而對後端發一百次 API 請求。

當監控排程偵測到異常時，也可以直接在同一筆查詢裡呼叫 `baseniao_svg_to_png`，把過去幾小時的曲線轉成 PNG `bytea` 附在 Slack 或 LINE 通知裡。值班人員在手機上點開訊息就看得到走勢，不必先連 VPN、再一層層點開儀表板。

### 4. 不可變的視覺稽核快照

動態 BI 儀表板非常適合探索資料，卻有一個常被忽略的痛點：三個月或半年後稽核單位要求重看「當初簽核時看到的那張圖」，儀表板重開後往往因為底層補登資料、預設篩選器微調或套件改版，再也對不上當時的畫面。

因為 `baseniao` 是 `IMMUTABLE` 純函式，團隊可以在月結簽核或品管放行的那一刻，直接把當下生成的 SVG／PNG 連同 `encode(sha256(png_bytes), 'hex')` 雜湊值封存進稽核資料表。圖表本身就和帳目一樣不可變、可重現、可驗算。

### 5. 內網封閉環境與全團隊統一視覺（含色盲友善）

醫院、工廠、農產倉儲與公部門內網常常有嚴格的網路隔離，既不方便多維護一套 Superset 或 Node.js 渲染伺服器，也很難在離線容器裡補齊系統字型與 C 函式庫。`baseniao.so` 單檔內嵌開放字型、零外部 C 相依，裝進既有 PostgreSQL 就能讓最老舊的內部系統立刻輸出風格一致的現代圖表。更重要的是，只要把全單位預設主題設成 `okabe_ito`（多類別色盲友善）與 `viridis`（感知均勻連續色階），就能照顧到團隊裡有紅綠色弱的同仁，不再讓人在會議裡默默對著紅綠折線猜哪一條是哪一台機台。

## PostgreSQL 19.0 實測出圖畫廊（6 張原生 PNG 實景）

以下 6 張 PNG 全部是在 `PostgreSQL 19.0 (Debian 19.0-2.pgdg13+1)`（`x86_64`）裡直接執行 `baseniao_svg_to_png(baseniao_*_svg(...), 2.0)` 匯出，未經任何外部繪圖程式加工。

### 1. 多序列折線圖 — `pitta_nympha`（台灣八色鳥預設主題）

![台灣季節氣溫多序列折線圖（pitta_nympha 主題）](/images/baseniao-gallery/01_pitta_nympha_multi_line.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_multi_line_svg(
    ARRAY['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'],
    '[
      {"name":"Taipei Station","values":[16.1,16.5,18.5,21.9,25.2,27.7,29.6,29.2,27.4,24.5,21.5,17.9]},
      {"name":"Alishan Forest","values":[6.2,7.2,9.3,11.4,12.9,14.2,14.6,14.4,13.7,12.3,10.3,7.3]},
      {"name":"Kenting Coast","values":[20.7,21.4,23.2,25.2,27.0,28.0,28.4,28.1,27.5,26.3,24.3,21.7]}
    ]'::jsonb,
    '{
      "title":"Taiwan Seasonal Temperature Profiles (2026)",
      "subtitle":"Pure-Rust SVG + PNG rendered directly inside PostgreSQL 19.0  |  Theme: pitta_nympha",
      "theme":"pitta_nympha",
      "x_label":"Month",
      "y_label":"Temperature (°C)"
    }'::jsonb
  ),
  2.0
);
```

### 2. 暗色分組長條圖 — `pitta_rainbow`（彩虹八色鳥暗色主題）

![管線階段吞吐量分組長條圖（pitta_rainbow 主題）](/images/baseniao-gallery/02_pitta_rainbow_grouped_bar.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_grouped_bar_svg(
    ARRAY['Ingestion','Transform','Analytics','Export','ML Prep'],
    '[
      {"name":"Rust pgrx (In-DB)","values":[94,88,96,91,85]},
      {"name":"Python ETL","values":[42,51,63,48,58]},
      {"name":"Legacy BI","values":[28,33,45,39,24]}
    ]'::jsonb,
    '{
      "title":"Throughput Index by Pipeline Stage",
      "subtitle":"Dark-mode high-contrast jewel palette  |  Theme: pitta_rainbow",
      "mode":"grouped",
      "theme":"pitta_rainbow",
      "show_values":true,
      "x_label":"Pipeline Stage",
      "y_label":"Throughput Index"
    }'::jsonb
  ),
  2.0
);
```

### 3. 散佈圖與自動 OLS 線性迴歸 — `washi`（日系和紙主題）

![快取命中率與查詢吞吐量散佈圖（washi 主題）](/images/baseniao-gallery/03_washi_scatter_regression.png)

開啟 `"regression": true` 後，`baseniao_scatter_svg` 會在記憶體內直接計算 OLS 線性迴歸方程式（`y = 1.205x + 10.254`）與決定係數（`R² = 0.9994`），並繪製迴歸虛線與副標註記：

```sql
SELECT baseniao_svg_to_png(
  baseniao_scatter_svg(
    ARRAY[10.0,20.0,30.0,40.0,50.0,60.0,70.0,80.0,90.0,98.0],
    ARRAY[22.0,34.8,46.1,58.5,70.4,82.9,94.6,106.8,118.2,128.9],
    '{
      "title":"Cache Hit Ratio vs Query Throughput",
      "subtitle":"Warm Japanese rice-paper aesthetic  |  Theme: washi",
      "regression":true,
      "theme":"washi",
      "x_label":"Shared Buffers Warmth (%)",
      "y_label":"Queries / sec (×100)"
    }'::jsonb
  ),
  2.0
);
```

### 4. 二維矩陣熱力圖 — `ukiyoe`（日系浮世繪主題）

![每週叢集負載強度熱力圖（ukiyoe 主題）](/images/baseniao-gallery/04_ukiyoe_heatmap.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_heatmap_svg(
    ARRAY['Mon','Tue','Wed','Thu','Fri','Sat','Sun'],
    ARRAY['00h','04h','08h','12h','16h','20h'],
    '[[14,9,52,88,76,61],[16,11,58,94,82,65],[15,10,61,91,85,68],[18,12,64,96,89,72],[21,14,60,92,95,84],[35,22,38,74,81,90],[29,18,31,68,75,79]]'::jsonb,
    '{
      "title":"Weekly Cluster Load Intensity",
      "subtitle":"Prussian blue & aged cream woodblock gradient  |  Theme: ukiyoe",
      "theme":"ukiyoe"
    }'::jsonb
  ),
  2.0
);
```

### 5. 多組箱型圖（IQR 與離群值）— `seaborn_deep`

![執行計畫節點延遲分佈箱型圖（seaborn_deep 主題）](/images/baseniao-gallery/05_seaborn_deep_boxplot.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_boxplot_svg(
    ARRAY['Seq Scan','Index Scan','Bitmap Heap','Parallel Agg','JIT HashJoin'],
    '[
      [18,21,23,24,25,27,28,31,46],
      [2.1,2.4,2.8,3.0,3.2,3.5,3.9,4.1,8.5],
      [6.5,7.2,8.0,8.4,9.1,9.8,10.5,11.2,19.0],
      [9.0,10.2,11.0,11.5,12.1,12.8,13.4,14.0,22.5],
      [12.0,13.5,14.2,15.0,15.8,16.9,17.4,18.2,29.0]
    ]'::jsonb,
    '{
      "title":"Execution Latency Distribution by Plan Node",
      "subtitle":"IQR boxes, 1.5×IQR whiskers & outlier markers  |  Theme: seaborn_deep",
      "theme":"seaborn_deep",
      "x_label":"PostgreSQL Plan Strategy",
      "y_label":"Latency (ms)"
    }'::jsonb
  ),
  2.0
);
```

### 6. 轉換漏斗圖 — `matcha`（日系抹茶侘寂主題）

![開發者採用轉換漏斗圖（matcha 主題）](/images/baseniao-gallery/06_matcha_funnel.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_funnel_svg(
    ARRAY['Landing Visit','Docs Viewed','Extension Installed','Query Executed','Production Deploy'],
    ARRAY[48500.0, 29100.0, 14200.0, 8950.0, 4120.0],
    '{
      "title":"Developer Adoption Funnel (Q4 2026)",
      "subtitle":"Wabi-sabi Uji matcha & hojicha palette  |  Theme: matcha",
      "theme":"matcha"
    }'::jsonb
  ),
  2.0
);
```

## 色盲友善與無障礙視覺設計：`okabe_ito` 與 `viridis` 實測展示

八色鳥的羽色繽紛漂亮，但我們也希望這份漂亮能被每一位讀者看見。根據統計，大約每 12 位男性就有 1 位、每 200 位女性就有 1 位有某種程度的色覺差異；而正式報表也常常被印成黑白稿在會議桌上傳閱。一張作者自己看起來很清楚的圖，對同事、客戶或稽核人員來說，可能剛好把兩條線或兩塊區域看成同一個顏色。因此 `baseniao 0.1.0` 特別準備了兩套以無障礙為核心的科學配色：**`okabe_ito` 負責多類別的資料序列，`viridis` 負責連續數值的色階**。以下兩張圖同樣是在 `PostgreSQL 19.0` 裡以 `scale = 2.0` 直接匯出的原生 PNG。

### 7. 多序列折線圖 — `okabe_ito`（色盲友善類別配色）

Okabe–Ito 配色刻意避開傳統「紅配綠」的組合，改用**藍、橘、藍綠與朱紅**來區分序列。對最常見的綠色盲（deuteranopia）與紅色盲（protanopia）讀者來說，藍色與橘色依然清楚分開；對藍黃色盲（tritanopia）讀者來說，這四個顏色也保有足夠的差異。圖中北、中、南、東四個區域的延遲曲線各自清楚可循，圖例色塊也與線條完全一致。

![四區域 API p95 延遲多序列折線圖（okabe_ito 色盲友善主題）](/images/baseniao-gallery/07_okabe_ito_multi_line.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_multi_line_svg(
    ARRAY['00:00','02:00','04:00','06:00','08:00','10:00','12:00','14:00','16:00','18:00','20:00','22:00'],
    '[
      {"name":"Taipei","values":[42,38,35,40,68,95,112,108,120,134,98,61]},
      {"name":"Taichung","values":[30,27,25,29,52,74,81,79,88,97,72,45]},
      {"name":"Kaohsiung","values":[55,51,48,53,70,83,90,86,92,101,110,78]},
      {"name":"Hualien","values":[18,16,15,17,26,38,44,47,45,41,33,24]}
    ]'::jsonb,
    '{"theme":"okabe_ito","title":"Regional API p95 Latency (Okabe-Ito, Colorblind-Safe)","subtitle":"Four regions stay distinct for deuteranopia, protanopia and tritanopia readers","x_label":"Hour of Day","y_label":"p95 Latency (ms)","width":860,"height":480}'::jsonb
  ),
  2.0
);
```

### 8. 二維矩陣熱力圖 — `viridis`（感知均勻連續色階）

Viridis 從深紫經過藍、綠一路過渡到亮黃，**亮度單調遞增**。因為高低順序主要靠明暗而不是單靠色相來表達，不論讀者屬於哪一種色覺類型，低負載與高負載的格子都會維持相同的順序；即使報表被印成黑白或影印，從深到淺的層次依然一目了然。每個格子同時印出數值，並依底色自動選擇對比清楚的文字顏色，讓資料不必只依賴顏色來傳達。

![每週售票網站各時段負載熱力圖（viridis 感知均勻主題）](/images/baseniao-gallery/08_viridis_heatmap.png)

```sql
SELECT baseniao_svg_to_png(
  baseniao_heatmap_svg(
    ARRAY['Mon','Tue','Wed','Thu','Fri','Sat','Sun'],
    ARRAY['00-03','03-06','06-09','09-12','12-15','15-18','18-21','21-24'],
    '[
      [12, 8, 35, 72, 64, 78, 91, 48],
      [14, 9, 38, 75, 66, 80, 94, 51],
      [13, 8, 36, 74, 68, 82, 96, 53],
      [15, 10, 39, 77, 70, 84, 98, 55],
      [17, 11, 41, 79, 73, 88, 100, 62],
      [22, 15, 28, 58, 76, 90, 97, 70],
      [20, 13, 24, 52, 71, 85, 89, 60]
    ]'::jsonb,
    '{"theme":"viridis","title":"Weekly Ticket-Site Load by Time Block (Viridis)","subtitle":"Perceptually uniform luminance stays ordered for every color vision and in grayscale print","x_label":"Time Block","color_bar":true,"width":860,"height":480}'::jsonb
  ),
  2.0
);
```

色盲友善不是附加的裝飾，而是讓圖表在真實工作環境裡對每個人都公平、可靠的基本設計。只要在 `opts` 裡寫上 `"theme":"okabe_ito"` 或 `"theme":"viridis"`，任何一張 `baseniao` 圖表都能直接套用這份貼心。

## PostgreSQL 19.0 實測環境與驗證紀錄

- **實測環境**：`PostgreSQL 19.0 (Debian 19.0-2.pgdg13+1)`、`x86_64`、`pgrx 0.19.5`、釋出版 `baseniao.so`（`8.8 MiB`，LTO thin）
- **Rust 單元測試**：`cargo test --manifest-path rust/Cargo.toml --lib` **7/7 全數通過**（0.11s）
- **PG 19.0 核心驗證（`tests/verify.sql`）**：**18/18 驗證組全數通過**，涵蓋 16 支函式正常與邊界輸入、`baseniao_svg_to_png` PNG 魔術位元組檢核、`baseniao_svg_data_uri` 編碼驗證與錯誤契約
- **衍生欄位整合**：`GENERATED ALWAYS AS (baseniao_sparkline_svg(...)) STORED` 實測通過（2/2 筆自動寫入合法 SVG）
- **平行查詢效能**：5,000 筆資料列執行 `baseniao_sparkline_svg` 聚合查詢，PostgreSQL 規劃器成功啟動 **4 個 Parallel Workers**（`Workers Planned: 4, Workers Launched: 4`），總執行時間 **10.422 ms**（Planning Time `0.080 ms`）

## 開源倉庫與後續方向

- **GitHub 倉庫**：[bunko666-cloud/baseniao](https://github.com/bunko666-cloud/baseniao)（`v0.1.0`，Apache-2.0，含 DejaVu Sans 字型授權聲明 `THIRD_PARTY_NOTICES.md`）
- **開源作品總覽**：[台灣野生動物 PostgreSQL 擴充家族全覽（已達 14 款）](/projects/)

八色鳥 `0.1.0` 讓 PostgreSQL 19 不只是資料儲存與運算引擎，更能在記憶體內直接完成高品質 SVG 與 PNG 視覺化輸出，把前面十三款野生動物擴充套件算出的洞察即時變成可嵌入網頁、報表與儀表板的圖表。
