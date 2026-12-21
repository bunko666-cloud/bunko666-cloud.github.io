---
title: "黃喉貂 huanghoudiao 0.1.0：在 PostgreSQL 19 記憶體內打造原生 EPM 經營規劃、循環分攤與四因子差異橋接核心"
date: 2026-12-21T08:25:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "EPM", "Hyperion", "成本分攤", "差異分析", "黃喉貂", "huanghoudiao", "八色鳥", "baseniao"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 18 號純 Rust 擴充套件 huanghoudiao 0.1.0，以 14 支 IMMUTABLE + PARALLEL SAFE 函式將科目樹捲動、最大餘數法分攤、互惠循環分攤線性求解、四因子量價組合匯差橋接與自上而下預算鎖定拆解直接搬進 PostgreSQL 19，並與八色鳥 baseniao 無縫串聯產出純 SQL 圖表。"
cover:
  image: "/images/huanghoudiao-hero.jpg"
  alt: "黃喉貂 huanghoudiao：PostgreSQL 19 原生 EPM 經營規劃、循環分攤與差異橋接核心"
---

過去企業要做財務規劃、部門費用分攤、預算版本試算與營收差異拆解，往往得把 ERP 與總帳資料透過排程每天搬出關聯式資料庫，倒進昂貴又封閉的 EPM（企業績效管理，如當年的 Hyperion Essbase / Planning / PCM）或一堆散落的 Excel 活頁簿，算完再人工對帳寫回報表。這套做法不只授權費高昂，資料一旦離開資料庫，單一資料源與稽核可追溯性也就跟著斷裂。

**黃喉貂（`huanghoudiao`）0.1.0** 是台灣野生動物系列的第 18 號 PostgreSQL 19 純 Rust 擴充套件。黃喉貂體型輕巧卻極其靈活強悍，也是台灣少數懂得團隊分工協作的哺乳動物；我們把這個意象放進設計裡——不做臃腫的前端表單，也不造炫技用的自訂二進位 Cube 型態，而是將關聯式 SQL 最難寫、最容易算錯的 **EPM 硬計算核心** 提煉成 14 支 `IMMUTABLE` 且 `PARALLEL SAFE` 的純函式，直接貼近總帳原表在 PostgreSQL 19 記憶體裡運算，同時編譯出 1.4 MiB 的零依賴獨立 CLI。

## 設計取捨：用 PG 原生型別當動物之間的通用匯流排

在規劃這個高階應用型擴充時，我們堅持「合理取捨」的架構分層：

- **只吃吐 PostgreSQL 原生標準型別**：`double precision[]`、`text[]`、`boolean[]`、`jsonb`。沒有強迫綁定的自訂型態，也沒有把基礎動物綁死在 `.control` 的硬依賴鏈上。
- **零外部執行期依賴**：`huanghoudiao-core` 為純 Rust 零 `unsafe` 計算核心，`huanghoudiao.so`（3.9 MiB）與獨立 CLI `huanghoudiao`（1.4 MiB）共用同一套核心，資料庫內與本機試算結果完全一致。
- **天然可串接其他動物**：算完的差異橋接表與敏感度矩陣，直接用一條 SQL CTE 就能交給**八色鳥（`baseniao`）**繪製成繁體中文 PNG 圖表，或再交給**領角鴞（`lingjiaoxiao`）**合成管理報表 PDF。

## 四大核心模組與 PostgreSQL 19.0 實測

以下所有範例皆在本機 PostgreSQL 19.0（`huanghoudiao` 0.1.0）實際執行驗證，14 / 14 函式全數確認為 `provolatile = 'i'`（`IMMUTABLE`）與 `proparallel = 's'`（`PARALLEL SAFE`）。

### 1. 帶正負號與比率節點的科目樹捲動（Signed Hierarchy Roll-up）

損益表與資產負債表不是簡單的 `SUM`：子科目有加項（`+`）、減項（`-`）、備忘不捲入（`~`），更有像毛利率、營益率這類**絕不能直接把子部門比率相加**的比率節點（`ratio`）。`hhd_hierarchy_rollup` 先由底向上完成所有加減權重捲動，再於每一層用捲動後的分子與分母精準重算比率，並提供 `hhd_hierarchy_validate` 攔截循環引用與孤兒節點，以及 `hhd_hierarchy_explain` 展開稽核公式：

```sql
WITH pnl(nodes, leaves) AS (
    VALUES (
        '[
            {"id":"op_inc","parent":null,"op":"+","label":"營業利益"},
            {"id":"gp","parent":"op_inc","op":"+","label":"營業毛利"},
            {"id":"rev","parent":"gp","op":"+","label":"營業收入"},
            {"id":"rev_tw","parent":"rev","op":"+","label":"台灣營收"},
            {"id":"rev_jp","parent":"rev","op":"+","label":"日本營收"},
            {"id":"cogs","parent":"gp","op":"-","label":"營業成本"},
            {"id":"opex","parent":"op_inc","op":"-","label":"營業費用"},
            {"id":"headcount","parent":"op_inc","op":"~","label":"備忘人數"},
            {"id":"gm_pct","parent":"gp","op":"ratio","label":"毛利率","numerator":"gp","denominator":"rev"},
            {"id":"om_pct","parent":"op_inc","op":"ratio","label":"營益率","numerator":"op_inc","denominator":"rev"}
        ]'::jsonb,
        '{"rev_tw":8200000,"rev_jp":3800000,"cogs":7200000,"opex":2400000,"headcount":185}'::jsonb
    )
)
SELECT
    hhd_hierarchy_validate(nodes) ->> 'valid' AS valid_ok,
    (SELECT elem ->> 'value' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'op_inc') AS op_inc,
    (SELECT elem ->> 'ratio_pct' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'gm_pct') AS gm_pct,
    (SELECT elem ->> 'ratio_pct' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'om_pct') AS om_pct,
    hhd_hierarchy_explain(nodes, leaves, 'op_inc') ->> 'formula' AS op_inc_formula
FROM pnl;
```

實測輸出：`valid_ok = true`、`op_inc = 2,400,000`、`gm_pct = 40.0%`、`om_pct = 20.0%`，備忘人數 `185` 自動排除於金額捲動之外，`op_inc_formula` 回傳 `+ gp(4800000) - opex(2400000)`。

### 2. 嚴格守恆分攤、多層瀑布分攤與互惠循環分攤線性求解

會計分攤最忌諱四捨五入後差 0.01 元，以及支援部門互相提供服務（例如 IT、HR、總務彼此支援）造成的循環依賴。`huanghoudiao` 一次提供三層工具：

- **`hhd_allocate`**：採最大餘數法（Hamilton Method），`hhd_allocate(100.0, ARRAY[1,1,1], 2)` 回傳 `{33.34, 33.33, 33.33}`，加總精準為 `100`、零尾差。
- **`hhd_allocate_waterfall`**：多層瀑布式分攤（如總部 → 區域 → 事業部），保留每層明細且 `conservation_diff = 0.0`。
- **`hhd_allocate_reciprocal`**：面對 IT、HR、Admin 三部門互惠服務，直接以高斯消去法＋部分選主元求解聯立線性方程組 `(I − Pᵀ)x = b`，一步給出精確閉式解，不需要手動猜迭代次數：

```sql
SELECT hhd_allocate_reciprocal(
    '{"IT":120000,"HR":90000,"Admin":60000,"Sales":500000,"Factory":700000}'::jsonb,
    '{
        "IT":{"HR":0.15,"Admin":0.05,"Sales":0.45,"Factory":0.35},
        "HR":{"IT":0.10,"Admin":0.10,"Sales":0.30,"Factory":0.50},
        "Admin":{"IT":0.10,"HR":0.10,"Sales":0.40,"Factory":0.40}
    }'::jsonb,
    2
);
```

實測一次收斂出三個支援部門的互惠總成本（IT `139,772.73`、HR `118,853.31`、Admin `78,873.97`），並全數精準轉入營運部門（Sales `630,103.31`、Factory `839,896.69`），總直接成本與最終承接總額皆為 `1,470,000.0`，`conservation_diff = 0.0`。

### 3. 嚴格守恆的四因子差異橋接（Volume + Mix + Price + FX）

經營會議最常問「這季營收多了 113.88 萬元，到底是因為賣得多、產品組合變好、漲價，還是匯率幫忙」。`hhd_variance_bridge` 採嚴格伸縮恆等式拆解四因子，保證 `基準營收 + 量差 + 組合差 + 價差 + 匯差 = 實際營收`（`residual = 0.0`），並直接輸出 `waterfall_steps` 供下游繪圖。

### 4. 自上而下預算鎖定拆解、敏感度試算與財年指標

- **`hhd_spread_topdown`**：年度目標 `12,000,000` 依季節權重 `[20, 25, 25, 30]` 拆到四季，若鎖定 Q1 為 `2,800,000`，自動重算其餘三季為 `{2800000, 2875000, 2875000, 3450000}`，加總嚴格等於 `12,000,000`。
- **`hhd_whatif_sensitivity`**：依銷量、價格、匯率與變動成本率變動區間，一次產出多維情境比較矩陣。
- **`hhd_period_rollup`**：支援任意財年起月（如 1 月曆年制或 4 月財年制），一次算齊 YTD、QTD、MAT（滾動 12 月）、MoM 與 YoY。

## 跨動物實戰：一條 SQL 串聯「黃喉貂 × 八色鳥」原地出圖

因為黃喉貂與八色鳥都使用 PostgreSQL 原生標準型別，下面這兩張 1920×960 高解析度繁體中文 PNG 圖表完全沒有經過 Python、Node 或外部 BI，直接由一條 SQL 在 PostgreSQL 19.0 記憶體裡從差異計算一路渲染完成（兩張合計耗時不到 340 ms）：

### 圖一：四因子營收差異橋接（`hhd_variance_bridge` → `baseniao_bar_svg` → `baseniao_svg_to_png`）

![黃喉貂 × 八色鳥：四因子營收差異橋接（萬元 NTD）](/images/hhd-baseniao-variance-bridge.png)

### 圖二：營業利益敏感度熱力圖（`hhd_whatif_sensitivity` → `baseniao_heatmap_svg` → `baseniao_svg_to_png`）

![黃喉貂 × 八色鳥：營業利益敏感度試算（萬元 NTD）](/images/hhd-baseniao-whatif-heatmap.png)

## PostgreSQL 19.0 平行查詢效能實測

在 50,000 筆正規資料表上執行 `hhd_allocate(total, weights, 2)` 並彙總結果：

- **平行查詢（4 Parallel Workers）**：**15.702 ms**
- **單執行緒（Serial）**：**27.770 ms**

## 取得與安裝

- GitHub 原始碼與預編譯跨平台 CLI（macOS ARM64 / x86_64、Linux x86_64）：[bunko666-cloud/huanghoudiao](https://github.com/bunko666-cloud/huanghoudiao)
- 完整本機 PG 19.0 驗證腳本：[tests/pg19_verify.sql](https://github.com/bunko666-cloud/huanghoudiao/blob/main/tests/pg19_verify.sql)
