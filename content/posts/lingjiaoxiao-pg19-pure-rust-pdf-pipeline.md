---
title: "領角鴞 lingjiaoxiao 0.1.0：純 Rust PostgreSQL 19 記憶體內 PDF 解析、去浮水印、淨化與原生成頁擴充"
date: 2026-12-20T10:00:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "lingjiaoxiao", "領角鴞", "baseniao", "Rust", "pgrx", "PDF", "lopdf", "資料清洗", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 15 號成員領角鴞 lingjiaoxiao 0.1.0 正式發布。比照第 14 號成員八色鳥 baseniao，刻意只做純 Rust 原生版本（pgrx 0.19.5 + lopdf + png + flate2，零外部 C 函式庫依賴），提供 16 支 IMMUTABLE STRICT PARALLEL SAFE 純函式，涵蓋 PDF 體檢、純掃描頁辨識、文字清洗與鍵值擷取、浮水印偵測與物件樹移除、Metadata 淨化、切頁合併，以及與八色鳥串接單條 SQL 直出內嵌 PNG 圖表的正式報表 PDF。通過 PG 19.0 8/8 核心驗證組、GENERATED ALWAYS AS (...) STORED 與 1,000 份 PDF 4 Workers 平行查詢 33.183 ms 實測。"
cover:
  image: "/images/lingjiaoxiao-hero.jpg"
  alt: "領角鴞 lingjiaoxiao 0.1.0：純 Rust PostgreSQL 19 記憶體內 PDF 解析、去浮水印與原生成頁擴充套件"
---

![領角鴞 lingjiaoxiao Logo](/images/lingjiaoxiao-logo.jpg)

在企業實務裡，PDF 幾乎是所有資料庫團隊最頭痛的「黑盒子」。合約、報價單、出貨單、檢驗報告、公文附件一份份存進 `bytea` 或物件儲存，看似歸檔完成，真正要查的時候卻處處卡關：

- **文字擷取滿是雜訊**：抽出來夾雜零寬字元、全形空白、跨行斷字連字號（`Auto-\nmatic`），還有每一頁重複出現的頁首頁尾與 `CONFIDENTIAL DRAFT` 斜向浮水印。
- **掃描檔與文字檔混在一起**：上萬份 PDF 裡到底哪些是原生文字檔、哪些只是影印機掃進來的純圖片檔需要送 OCR，往往得寫外掛 Python 批次腳本逐檔下載掃描。
- **對外分享暗藏 Metadata 外洩風險**：檔案裡的 `Author`、`Creator`、`Producer`、編輯時間戳與註解常意外暴露內部人員帳號與軟體版本。
- **產出報表被迫維護沉重的外部管線**：資料明明都在 PostgreSQL 裡，卻為了產出一份含統計表格與圖表的 PDF 報表，還得額外養一套 Headless Chrome、WeasyPrint、ReportLab 或 Node.js Puppeteer 微服務，把大量資料序列化搬出去、轉完再搬回來。

今天正式發布台灣野生動物 PostgreSQL 擴充家族第 15 號成員——**領角鴞（`lingjiaoxiao 0.1.0`，*Otus lettia*）**。如同夜間視力極佳、能無聲穿透林間雜訊精準鎖定目標的領角鴞，這款擴充套件把 **PDF 體檢、文字清洗、浮水印偵測與移除、Metadata 淨化，以及原生 PDF 成頁與圖表嵌入**，全部搬進 PostgreSQL 19 的記憶體裡貼近資料執行。

## 為什麼領角鴞刻意只做純 Rust 原生版、不做 PL/pgSQL 可攜版

台灣野生動物系列的核心精神，一直是**用函數式純函式（`IMMUTABLE / PARALLEL SAFE / STRICT`）讓運算直接留在 PostgreSQL 記憶體內貼近資料執行，而不是把大量 `bytea` 與資料列序列化傳出去給應用層算完再搬回來**。

前 13 款擴充套件處理的是純演算法與文字／數值運算，因此我們為它們成對打造了 100% 位元一致的 PL/pgSQL 可攜版；但與第 14 號成員 **八色鳥（`baseniao`）** 一樣，**第 15 號成員領角鴞（`lingjiaoxiao 0.1.0`）刻意只做純 Rust 原生版（`pgrx 0.19.5`）**：

- **二進位物件樹與壓縮串流解析**：PDF 內部是由交叉引用表（xref）、間接物件圖（Indirect Objects）、Content Stream 繪圖運算子、字型字典與 FlateDecode zlib 壓縮串流組成的二進位格式，這屬於 PL/pgSQL 天生不適合處理的領域。
- **記憶體安全且零外部 C 依賴**：`lingjiaoxiao` 採用純 Rust 生態系（`lopdf 0.34` + `png 0.17` + `flate2` + `sha2`），不依賴 Poppler、MuPDF、Ghostscript 或 Cairo 等外部系統 C 函式庫，在 Linux 容器與跨架構環境下部署單純，也不會有 C 指標溢位帶崩 PostgreSQL Backend 的風險。
- **與八色鳥無縫串接**：`baseniao` 在資料庫記憶體裡產出 PNG `bytea` 圖表，`lingjiaoxiao` 直接在同一條 SQL 查詢中把該 `bytea` 以原生 FlateDecode RGB XObject 嵌入 PDF 頁面，全程零檔案落地、零網路搬運。

## 16 支純函式全覽（4 大功能群組）

`lingjiaoxiao 0.1.0` 全數 **16 支公開函式**在 `pg_proc` 系統目錄中均驗證為 `provolatile = 'i'`（`IMMUTABLE`）、`proparallel = 's'`（`PARALLEL SAFE`）與 `proisstrict = true`（`STRICT`）。相同輸入保證產出位元一致的結果，所有非法 PDF 或越界參數皆明確拋出標準 `SQLSTATE 22023`（`invalid_parameter_value`）。

### A. 體檢與診斷（4 支）

| 函式簽章 | 回傳型別 | 說明 |
| :--- | :--- | :--- |
| `lingjiaoxiao_pdf_inspect(pdf bytea)` | `jsonb` | 檢查 PDF 版本、總頁數、文字頁／掃描頁計數、加密旗標、Metadata 與浮水印嫌疑狀態 |
| `lingjiaoxiao_pdf_fonts(pdf bytea)` | `jsonb` | 列出檔案中所有字型名稱、子型別與編碼資訊 |
| `lingjiaoxiao_pdf_scan_pages(pdf bytea)` | `jsonb` | 逐頁分析字元數與圖片數，精準標記哪些頁屬於純掃描圖檔（scan-only） |
| `lingjiaoxiao_pdf_detect_watermarks(pdf bytea)` | `jsonb` | 綜合透明度 `ExtGState`、斜向旋轉文字、Form XObject 與跨頁重複字串等訊號偵測浮水印 |

### B. 文字擷取與清洗（4 支）

| 函式簽章 | 回傳型別 | 說明 |
| :--- | :--- | :--- |
| `lingjiaoxiao_pdf_extract_text(pdf bytea, opts jsonb DEFAULT '{}')` | `text` | 擷取全檔清洗後文字，可自動抑制浮水印、重複頁首與頁尾雜訊 |
| `lingjiaoxiao_pdf_extract_pages(pdf bytea, opts jsonb DEFAULT '{}')` | `jsonb` | 以陣列回傳逐頁頁碼、清洗後本文與字元數 |
| `lingjiaoxiao_pdf_clean_text(raw text, opts jsonb DEFAULT '{}')` | `text` | 純文字正規化：清除零寬字元、統一全形空白與換行、接合跨行連字號、過濾指定浮水印樣式 |
| `lingjiaoxiao_pdf_extract_kv(pdf bytea, keys text[])` | `jsonb` | 從 PDF 文字中直接擷取指定鍵名的 `Key: Value` 結構化 JSON（缺漏鍵回傳 `null`） |

### C. 去浮水印、淨化與頁級操作（4 支）

| 函式簽章 | 回傳型別 | 說明 |
| :--- | :--- | :--- |
| `lingjiaoxiao_pdf_strip_watermarks(pdf bytea, opts jsonb DEFAULT '{}')` | `bytea` | 直接改寫 PDF 物件樹與 Content Stream 移除指定浮水印層，保留正文與排版 |
| `lingjiaoxiao_pdf_sanitize(pdf bytea, opts jsonb DEFAULT '{}')` | `bytea` | 清除 `Info` 字典（Title／Author／Creator／Producer）、XMP 串流與註解，降低外洩風險 |
| `lingjiaoxiao_pdf_slice(pdf bytea, pages int[])` | `bytea` | 依 1-based 頁碼陣列抽取或重排頁面，產出合法新 PDF |
| `lingjiaoxiao_pdf_merge(pdfs bytea[])` | `bytea` | 將多份 PDF `bytea` 合併為單一具決定性的 PDF 檔案 |

### D. 原生 PDF 排版成頁與蓋章（4 支）

| 函式簽章 | 回傳型別 | 說明 |
| :--- | :--- | :--- |
| `lingjiaoxiao_pdf_from_text(title text, body text, opts jsonb DEFAULT '{}')` | `bytea` | 由標題、副標與純文字自動分頁產生乾淨的決定性 PDF |
| `lingjiaoxiao_pdf_from_table(title text, headers text[], rows jsonb, opts jsonb DEFAULT '{}')` | `bytea` | 將 SQL 查詢結果直接渲染為自動換頁、重複表頭的報表表格 PDF |
| `lingjiaoxiao_pdf_compose(doc jsonb, images bytea[] DEFAULT '{}')` | `bytea` | 以宣告式 JSON 組合多節文件（Callout 摘要框、階層標題、段落、表格、強制分頁與內嵌 PNG 圖表） |
| `lingjiaoxiao_pdf_stamp(pdf bytea, label text, opts jsonb DEFAULT '{}')` | `bytea` | 在每頁疊加斜向浮水印或頁尾稽核戳記（支援自動附帶內容 SHA-256 雜湊摘要） |

## 資料庫裡直接處理與產出 PDF，實務上怎麼用？

以下四種實務場景皆已在 PostgreSQL 19.0 實測通過，並直接將資料庫產出的 PDF 轉出預覽圖供檢視。

### 模式一：八色鳥 `baseniao` × 領角鴞 `lingjiaoxiao` 單條 SQL 直出圖表報表 PDF

這是台灣野生動物系列第 14 號與第 15 號成員的聯手示範：先用 `baseniao` 以色盲友善的 `okabe_ito`（多序列折線圖）與感知均勻的 `viridis`（時段偵測熱力圖）畫出 2 倍解析度 PNG，再直接交給 `lingjiaoxiao_pdf_compose` 排進含 KPI 表格與摘要框的雙頁報表，最後由 `lingjiaoxiao_pdf_stamp` 壓上附帶 SHA-256 雜湊的頁尾稽核章——全程只是一條 `SELECT`：

```sql
WITH charts AS (
  SELECT
    baseniao_svg_to_png(
      baseniao_multi_line_svg(
        ARRAY['Jan','Feb','Mar','Apr','May','Jun'],
        '[{"name":"Taipei","values":[82,88,91,95,104,112]},
          {"name":"Taichung","values":[64,70,74,79,85,93]},
          {"name":"Kaohsiung","values":[58,61,67,72,78,84]}]'::jsonb,
        '{"title":"Regional Sensor Throughput (Okabe-Ito)","theme":"okabe_ito","smooth":true}'::jsonb
      ),
      2.0
    ) AS trend_png,
    baseniao_svg_to_png(
      baseniao_heatmap_svg(
        ARRAY['Mon','Tue','Wed','Thu','Fri'],
        ARRAY['00h','06h','12h','18h'],
        '[[12,18,24,15],[14,22,31,19],[16,25,35,22],[13,20,29,18],[15,24,33,21]]'::jsonb,
        '{"title":"Hourly Detection Density (Viridis)","theme":"viridis"}'::jsonb
      ),
      2.0
    ) AS heatmap_png
)
SELECT lingjiaoxiao_pdf_stamp(
  lingjiaoxiao_pdf_compose(
    '{
      "title": "PostgreSQL Native Analytics & PDF Pipeline",
      "subtitle": "End-to-End baseniao 0.1.0 (Charts) x lingjiaoxiao 0.1.0 (PDF Composition)",
      "footer": "Generated directly inside PostgreSQL 19.0",
      "sections": [
        {"type":"callout","title":"Executive Summary","text":"Both charts below were rendered from SQL using baseniao with colorblind-safe Okabe-Ito and Viridis palettes, then embedded natively as FlateDecode RGB XObjects by lingjiaoxiao."},
        {"type":"heading","text":"1. Key Performance Indicators","level":1},
        {"type":"table","headers":["Metric","Q3 2026","Q4 2026","YoY Delta"],"rows":[["Active Stations","128","156","+21.9%"],["Median Latency","6.8 ms","4.2 ms","-38.2%"],["PDF Throughput","1,420/min","3,850/min","+171.1%"]]},
        {"type":"heading","text":"2. Regional Trend (Okabe-Ito Palette)","level":1},
        {"type":"image","image_index":0,"width_pct":92,"caption":"Figure 1: Multi-line trend rendered via baseniao_multi_line_svg (okabe_ito, 2x PNG)"},
        {"type":"page_break"},
        {"type":"heading","text":"3. Detection Heatmap (Viridis Palette)","level":1},
        {"type":"paragraph","text":"Perceptually uniform Viridis colormaps preserve monotonicity for both full-color and color-vision-deficient readers."},
        {"type":"image","image_index":1,"width_pct":90,"caption":"Figure 2: Matrix heatmap rendered via baseniao_heatmap_svg (viridis, 2x PNG)"}
      ]
    }'::jsonb,
    ARRAY[trend_png, heatmap_png]
  ),
  'OFFICIAL ARCHIVE COPY',
  '{"position":"footer","include_sha256":true,"color":"#0F766E"}'::jsonb
) AS report_pdf
FROM charts;
```

以下兩張是 PostgreSQL 19.0 實際輸出該 PDF 後直接轉檔的頁面預覽：

![baseniao 與 lingjiaoxiao 單條 SQL 直出報表第 1 頁：KPI 表格與 Okabe-Ito 折線圖](/images/lingjiaoxiao/01_report_p1.png)

![baseniao 與 lingjiaoxiao 單條 SQL 直出報表第 2 頁：Viridis 熱力圖與 SHA-256 頁尾稽核戳記](/images/lingjiaoxiao/02_report_p2.png)

### 模式二：浮水印偵測與物件樹移除（前後對照）

過去處理帶有斜向 `CONFIDENTIAL DRAFT` 浮水印的內部草稿或轉正文件，若只做純文字取代，視覺頁面上依然留著紅色大字。`lingjiaoxiao_pdf_detect_watermarks` 會先檢查透明度與旋轉矩陣訊號，再由 `lingjiaoxiao_pdf_strip_watermarks` 直接改寫 PDF 物件樹與 Content Stream，把浮水印圖層清乾淨、同時完整保留正文內容：

```sql
-- 1. 偵測浮水印訊號
SELECT lingjiaoxiao_pdf_detect_watermarks(raw_pdf) FROM draft_docs WHERE id = 42;

-- 2. 從 PDF 物件樹移除指定浮水印並驗證
UPDATE draft_docs
   SET clean_pdf = lingjiaoxiao_pdf_strip_watermarks(
         raw_pdf,
         '{"watermark_patterns":["CONFIDENTIAL DRAFT"]}'::jsonb
       )
 WHERE id = 42;
```

左圖為壓有紅色斜向 `CONFIDENTIAL DRAFT` 浮水印的原檔，右圖為經 `lingjiaoxiao_pdf_strip_watermarks()` 處理後的實測頁面預覽（移除後重新執行 `lingjiaoxiao_pdf_detect_watermarks` 確認 `suspected = false`）：

![去浮水印前：頁面帶有斜向 CONFIDENTIAL DRAFT 浮水印](/images/lingjiaoxiao/03_watermark_before.png)

![去浮水印後：經 lingjiaoxiao_pdf_strip_watermarks 移除浮水印並完整保留正文](/images/lingjiaoxiao/04_watermark_after.png)

### 模式三：對外交付前的 Metadata 淨化與防偽 SHA-256 戳記

法務或客服系統在把內部 PDF 透過 API 或 Email 寄給外部客戶前，可以在資料庫輸出視圖或查詢層串接 `lingjiaoxiao_pdf_sanitize` 與 `lingjiaoxiao_pdf_stamp`：先把 `Title`、`Author`、`Creator`、`Producer` 與註解徹底清零，再壓上包含檔案 SHA-256 雜湊的頁尾存證章，確保外送檔案乾淨且可稽核。

### 模式四：用 `GENERATED ALWAYS AS (...) STORED` 自動建立全文索引與掃描檔分流

因為 16 支函式全部滿足 `IMMUTABLE` 契約，檔案表可以直接宣告衍生欄位，寫入 PDF 的當下自動完成文字清洗、頁數解析與純掃描檔辨識：

```sql
CREATE TABLE pdf_archive (
    id         bigint PRIMARY KEY,
    raw_pdf    bytea NOT NULL,
    clean_text text GENERATED ALWAYS AS (lingjiaoxiao_pdf_extract_text(raw_pdf)) STORED,
    page_cnt   int  GENERATED ALWAYS AS ((lingjiaoxiao_pdf_inspect(raw_pdf)->>'page_count')::int) STORED,
    scan_cnt   int  GENERATED ALWAYS AS ((lingjiaoxiao_pdf_scan_pages(raw_pdf)->>'scan_only_count')::int) STORED
);
```

從此全文檢索直接查詢 `clean_text`，而 `WHERE scan_cnt > 0` 就能一秒撈出真正需要排程送 OCR 的純掃描文件，不必再對整批檔案盲目重跑 OCR。

## PostgreSQL 19.0 實測驗證與平行查詢數據

本次發布於本機 PostgreSQL 19.0 環境完成全套驗證：

- **Rust 單元測試**：`cargo test --lib` **8/8 通過**（0 警告）。
- **系統目錄契約**：`pg_proc` 確認 **16/16** 函式皆為 `IMMUTABLE`、`STRICT`、`PARALLEL SAFE`。
- **核心功能驗證套件（`tests/verify.sql`）**：**8/8 核心驗證組全數通過**，涵蓋決定性位元一致、`STRICT` NULL 傳播、`SQLSTATE 22023` 邊界防呆、浮水印往返移除、表格自動分頁、切頁合併、Metadata 淨化與 `baseniao × lingjiaoxiao` 端到端合成。
- **`GENERATED ALWAYS AS (...) STORED` 實測**：成功建立含 `lingjiaoxiao_pdf_extract_text` 與 `lingjiaoxiao_pdf_inspect` 的儲存衍生欄位並驗證自動寫入結果。
- **平行查詢實測（1,000 份 PDF 同步執行體檢與全文擷取）**：
  - **4/4 Parallel Workers**：**33.183 ms**（`Workers Planned: 4`、`Workers Launched: 4`、`shared hit=192`）
  - **單一 Worker 基準**：**114.994 ms**（平行加速約 **3.47 倍**）

## v0.1.1 實戰補強與獨立 CLI（含 `batch` 批次目錄處理）

發布 `0.1.0` 後，我們拿一份真實世界常見的 10 頁 RC4 128-bit 加密 PDF（含權限保護空密碼、斜向對角浮水印與自訂編碼子集字型）進 PostgreSQL 19.0 實測，順手補齊了三項實務關鍵細節，並把核心拆成零 `pgrx` 依賴的 `lingjiaoxiao-core`，正式推出獨立單檔 `lingjiaoxiao` CLI（含平行 `batch` 批次目錄模式）：

1. **空密碼加密 PDF 自動解密**：許多商業出版或表單系統產出的 PDF 會加上限制列印／複製的權限密碼（使用者開啟密碼為空字串）。`0.1.1` 在載入時自動以空密碼解密物件樹與內容串流；真正需要使用者密碼才能開啟的檔案則維持乾淨報錯（SQLSTATE `22023` 或 CLI 錯誤）。
2. **`/ToUnicode` CMap 與自訂 `/Encoding` 解碼**：完整解析子集嵌入字型的 `beginbfchar`／`beginbfrange` CMap 與 `/Differences`、MacRoman、WinAnsi 對應表，並清除 NUL 位元組以確保 PostgreSQL UTF-8 `text` 寫入安全。
3. **多串流頁面安全 `Q\nQ` 序列化**：針對多段內容串流拼接與移除浮水印後的運算子重編碼補上安全空白分隔，確保重寫後的 PDF 在 Poppler（`pdftoppm`）與各式檢視器中零錯誤渲染。
4. **共用純 Rust 核心與獨立 `lingjiaoxiao` CLI**：Workspace 拆為 `lingjiaoxiao-core`、`lingjiaoxiao-pg` 與 `lingjiaoxiao-cli` 三個 crate，本機終端機、CI 管線與 PostgreSQL 19.0 執行完全同一套純 Rust 核心（同一份 10 頁加密 PDF 實測 `strip-watermarks`、`sanitize`、`slice` 產出與 PG 19.0 達成 100% SHA-256 位元一致）。

### 獨立 CLI 單檔管線與 `batch` 批次目錄處理

```bash
# 安裝獨立單檔 CLI（不需要 PostgreSQL 標頭檔）
cargo install --path crates/lingjiaoxiao-cli

# 單檔檢視、管線串接與去浮水印
cat incoming.pdf | lingjiaoxiao inspect -
lingjiaoxiao extract-text incoming.pdf -o incoming.txt
lingjiaoxiao strip-watermarks incoming.pdf -o clean.pdf

# 遞迴多核批次處理整個目錄，保留原本子目錄階層並輸出結構化 JSON 報表
# 單一損毀檔會紀錄於 failed 而不中斷其餘有效檔案（另提供 --fail-fast）
lingjiaoxiao batch strip-watermarks ./incoming \
  --recursive \
  --output-dir ./cleaned \
  --jobs 4 \
  --report-json ./strip_report.json

# 批次擷取文字或批次壓上頁尾 SHA-256 存證章
lingjiaoxiao batch extract-text ./incoming --recursive --output-dir ./texts --jobs 4
lingjiaoxiao batch stamp ./cleaned --recursive --output-dir ./stamped \
  --label "ARCHIVED" --position footer --include-sha256 --jobs 4
```


## `0.2.0` 重大升級：純 Rust Excel（`.xlsx`）／CSV 套件、`-p`／`--pattern` 防呆與 90° 橫向頁保護

延續台灣野生動物家族「15 隻封頂、職責收斂」的架構原則，`lingjiaoxiao 0.2.0` 將所有辦公室文件與報表能力集中於領角鴞：在原有 16 支 PDF 純函式之外，正式新增 **Group E（8 支純 Rust Excel `.xlsx` 與 CSV 函式）**，全套累計 **24 支 `IMMUTABLE / PARALLEL SAFE` 純函式**，並同步強化 PDF 實戰去浮水印與獨立 CLI 的批次處理體驗。

### 1. PDF 實戰強化：90°／270° 橫向圖表頁保護、Form XObject 掃描與 `--opts` 防呆

- **90°／270° 橫向圖表頁保護（Landscape Exhibit / Table Fix）**：先前僅檢查 `Tm` 旋轉矩陣的 `b`／`c` 非零值，容易把 90° 或 270° 軸對齊的橫向表格正文誤判為斜向浮水印。`0.2.0` 在 `modify`、`inspect` 與 `extract` 全面改採正規化軸對齊判斷，只對真正的斜角浮水印（如 30°／45°／60°）與低透明度圖層動手，橫向表格頁 100% 完整保留。
- **Form XObject 內層文字區塊掃描**：指定 `watermark_patterns` 時，同步遞迴掃描頁面參考的 Form XObject（`/Subtype /Form`），精準移除符合關鍵字的 `BT ... ET` 區塊，不影響未命中的其他 Form XObject。
- **嚴格 `--opts` 鍵名檢查（SQLSTATE `22023`）**：在 PostgreSQL 與 CLI 皆會檢查 JSON 選項鍵名，若誤打成 `"patterns"` 等不存在的鍵名，立即回報 `unknown option 'patterns' (did you mean 'watermark_patterns'?)` 並列出合法選項清單，不再靜默忽略。
- **CLI 可重複 `-p`／`--pattern` 參數**：`strip-watermarks` 與 `batch strip-watermarks` 皆可直接重複傳入 `-p "頁尾字樣"`，自動與 `--opts.watermark_patterns` 合併，不必在終端機手打 JSON 跳脫字元。

### 2. Group E：8 支純 Rust Excel（`.xlsx`）與 CSV 純函式（`calamine` + `rust_xlsxwriter` + `encoding_rs`）

| 函式 | 用途 |
| --- | --- |
| `lingjiaoxiao_xlsx_inspect(xlsx)` | 檢視工作表清單、行列維度、非空儲存格數、大小與 SHA-256 |
| `lingjiaoxiao_xlsx_read_sheet(xlsx, sheet_name, opts)` | 讀取指定或首張工作表為結構化 JSON（支援 `has_header`、`max_rows`、`trim`） |
| `lingjiaoxiao_xlsx_to_csv(xlsx, sheet_name, opts)` | 轉出 RFC 4180 UTF-8 CSV（支援自訂 `delimiter` 與 `include_bom`） |
| `lingjiaoxiao_csv_clean(raw, opts)` | 自動偵測並修復 Big5／UTF-8 BOM／UTF-16LE／UTF-16BE／Windows-1252 CSV，清除隱形字元並正規化換行 |
| `lingjiaoxiao_xlsx_from_json(rows, opts)` | 直接由 JSON 陣列產出帶標題色帶、凍結首列、自動篩選與 CJK 欄寬的 `.xlsx`（位元決定性輸出） |
| `lingjiaoxiao_xlsx_compose(spec, images)` | 組裝多工作表主管報表（標題橫幅、KPI 卡片、資料表），並直接內嵌 `baseniao v0.2.0` PNG 圖表與 TWQR 碼 |
| `lingjiaoxiao_xlsx_merge(workbooks, opts)` | 將多份 `.xlsx` 合併為單一多工作表檔案並自動去重工作表名稱 |
| `lingjiaoxiao_xlsx_diff(xlsx_a, xlsx_b, sheet_name)` | 儲存格級差異比對，回傳精確 A1 座標、前後值與新增／刪除／變更統計 |

### 3. 跨擴充實戰：單條 SQL 以 `baseniao v0.2.0` × `lingjiaoxiao v0.2.0` 直出圖文 Excel

```sql
SELECT lingjiaoxiao_xlsx_compose(
  '{
    "title": "2026-12 Executive Report",
    "accent_color": "#0F766E",
    "sheets": [{
      "name": "Executive",
      "title": "Monthly Monitoring & Billing",
      "kpis": [
        {"label": "Stations", "value": "3", "delta": "+1"},
        {"label": "Avg Temp", "value": "26.3 C", "delta": "+0.4 C"}
      ],
      "headers": ["Station", "Temp C", "Status"],
      "rows": [["Taipei", 24.5, "OK"], ["Taichung", 26.0, "OK"], ["Kaohsiung", 28.5, "WARN"]],
      "images": [
        {"image_index": 0, "row": 11, "col": 0, "scale": 0.65},
        {"image_index": 1, "row": 11, "col": 5, "scale": 0.65}
      ]
    }]
  }'::jsonb,
  ARRAY[
    baseniao_svg_to_png(
      baseniao_bar_svg(ARRAY['Taipei','Taichung','Kaohsiung'], ARRAY[24.5, 26.0, 28.5], '{"title":"Station Temp"}'::jsonb),
      2.0
    ),
    baseniao_twqr_png('004', '123456789012', 1680, 'LAB-2026-12', '{}'::jsonb)
  ]
);
```

### 4. CLI 新增子命令與實測數據（PG 19.0 + 獨立多核 CLI）

```bash
# 免寫 JSON：直接用 -p 移除水平頁尾字樣
lingjiaoxiao strip-watermarks input.pdf -o clean.pdf \
  -p "Internal Review Footer" -p "DO NOT DISTRIBUTE"

# 目錄批次修復 Big5 CSV 與 .xlsx 轉 CSV
lingjiaoxiao batch csv-clean ./legacy_csv -r -o ./clean_utf8_csv --report-json ./csv_report.json
lingjiaoxiao batch xlsx-to-csv ./raw_xlsx -r -o ./out_csv --report-json ./xlsx_report.json

# 兩份 .xlsx 儲存格級差異比對（回傳 A1 座標）
lingjiaoxiao xlsx-diff v1.xlsx v2.xlsx --pretty
```

- **`pg_proc` 稽核與升級路徑**：24/24 支函式皆為 `IMMUTABLE` + `PARALLEL SAFE`；`ALTER EXTENSION lingjiaoxiao UPDATE TO '0.2.0'` 由 16 支無縫升級為 24 支。
- **跨擴充 ZIP 媒體驗證**：`lingjiaoxiao_xlsx_compose` 內嵌 `baseniao v0.2.0` 長條圖 PNG 與 TWQR PNG 後，實測 ZIP 內完整寫入 `xl/media/image1.png` 與 `xl/media/image2.png`（合計 71,255 bytes）。
- **PostgreSQL 19.0 平行查詢實測（1,000 筆 `lingjiaoxiao_xlsx_from_json`）**：4 Workers 平行執行 **117.820 ms**，對比單工 **451.595 ms**（**3.83× 加速**）。
- **CLI 與 PG 19.0 100% SHA-256 位元一致**：`.xlsx` 與 `.pdf`（含 `-p` 頁尾清除）皆實測達成位元級完全相同。
- **獨立 CLI 200 檔多核批次實測（8 執行緒）**：`batch xlsx-to-csv` **6 ms**、`batch csv-clean`（Big5 → UTF-8）**5 ms**、`batch strip-watermarks -p` **13 ms**。

## 開源專案連結

- **GitHub 原始碼**：[bunko666-cloud/lingjiaoxiao](https://github.com/bunko666-cloud/lingjiaoxiao)
- **Release**：[v0.2.0](https://github.com/bunko666-cloud/lingjiaoxiao/releases/tag/v0.2.0)（含 macOS arm64／x86_64 與 Linux x86_64 預編譯 CLI、Excel／CSV 套件與 `-p`／`--pattern` 防呆）
- **搭配繪圖擴充**：[八色鳥 baseniao 0.1.0 專文介紹](/posts/baseniao-pg19-pure-rust-svg-png-charting/)
