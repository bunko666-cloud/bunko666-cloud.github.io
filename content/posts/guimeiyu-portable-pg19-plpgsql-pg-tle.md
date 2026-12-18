---
title: "櫻花鉤吻鮭可攜版 guimeiyu_portable：純 SQL / PL/pgSQL 跑齊 16 個 CJK 模糊比對與台灣主檔清洗函式，拼齊 7/7 野生動物可攜版拼圖"
date: 2026-12-18T21:11:12+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "guimeiyu", "櫻花鉤吻鮭", "guimeiyu_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "CJK", "模糊比對", "台灣原生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL、Supabase 與 Neon 無法載入自編 Rust 擴充。櫻花鉤吻鮭可攜版 guimeiyu_portable 用純 SQL 與 PL/pgSQL 重寫 guimeiyu v0.1.0 全部 16 個函式，涵蓋 Unicode/CJK 編輯距離、Jaro-Winkler、n-gram、台灣公司與地址正規化、統一編號（含 2023 新規）與身分證／新式統一證號驗證及去重分群；PostgreSQL 14–19 三種安裝模式（18 組合）與 150 筆三方差分對照全數通過，正式完成台灣野生動物可攜版 7/7 全家福。"
cover:
  image: "/images/posts/guimeiyu-portable-pg19-plpgsql-pg-tle/guimeiyu-portable-hero.png"
  alt: "櫻花鉤吻鮭可攜版 guimeiyu_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

阿明在一家全台連鎖通路負責會員與供應商主檔治理，系統資料庫跑在 Amazon RDS 上。每逢月底對帳，各分店匯入的廠商名稱與門市地址總是五花八門——同一家公司一下叫「臺灣積體電路製造股份有限公司」，一下叫「台灣積體電路製造（股）公司」；同一個地址一下寫「臺北市信義區松仁路二段三十五巷十二弄八號之三 10F」，一下寫「台北市信義區松仁路2段35巷12弄8號之三10樓」；偶爾還混著全形數字、多餘空白、甚至打錯字的統一編號。

他看了[櫻花鉤吻鮭（guimeiyu）](/posts/guimeiyu01-pg19-cjk-fuzzy-architecture/)系列文章，很想直接在資料庫裡用 `guimeiyu_normalize_tw_company`、`guimeiyu_normalize_tw_address`、`guimeiyu_tw_tax_id_valid` 和 `guimeiyu_dedup_clusters` 把這些髒資料清乾淨，卻碰到託管 PostgreSQL 的老問題：不能把自行編譯的 Rust `.so` 擴充傳上資料庫主機。

這篇文章的主角 **`guimeiyu_portable` 0.1.0（櫻花鉤吻鮭可攜版）**，就是把整套 `guimeiyu` v0.1.0 的 **16 個公開函式** 全部用 PostgreSQL 內建的純 SQL 與 PL/pgSQL 原汁原味重寫出來，**不需 root 權限、不編譯 C/Rust、零外部相依**，支援 PostgreSQL 14–19 的三種安裝方式。

同時，隨著 `guimeiyu_portable` v0.1.0 發布，台灣原生動物 PostgreSQL 擴充系列的 **7 套可攜版拼圖（7 / 7）** 也全部補齊：石虎 `shihu_portable`、台灣黑熊 `heixiong_portable`、台灣藍鵲 `lanque_portable`、台灣梅花鹿 `meihualu_portable`、雲豹 `yunbao_portable`、穿山甲 `chuanshanjia_portable`，以及最後一塊櫻花鉤吻鮭 `guimeiyu_portable`。

## 白話版：主檔清洗與中文模糊比對，直接交給資料庫內建語言

Rust 版的 `guimeiyu` 適合超高吞吐、百萬筆等級的自建主機批次比對；而多數託管服務（Amazon RDS、Aurora、GCP Cloud SQL、Azure Database for PostgreSQL、Supabase、Neon）的中小型主檔清理、入庫檢核與即時查詢，其實只需要一套行為完全一致、開箱即用的 SQL / PL/pgSQL 函式庫：

- **100% 同名同簽章**：16 個公開函式的名稱、參數型別、預設值（例如 `guimeiyu_jaro_winkler` 的 `prefix_scale DEFAULT 0.1`、`guimeiyu_ngram_dice` 的 `n DEFAULT 2`、`guimeiyu_dedup_clusters` 的 `threshold DEFAULT 0.85`）、回傳型別與 `IMMUTABLE PARALLEL SAFE` 屬性，與 Rust 版完全一致。
- **未來升級零痛點**：今天先在 RDS / Cloud SQL 上用 `guimeiyu_portable` 上線，日後資料量放大搬到自建機台改裝 Rust 版 `guimeiyu`，原本的 SQL 查詢幾乎不必改寫。
- **三種安裝方式任選**：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務（含沒有 `pg_tle` 的 GCP Cloud SQL、Supabase、Neon） |
| `pg_tle` | `pgtle_admin` 角色，且已載入 `pg_tle` | 支援 Trusted Language Extensions 的服務（如 Amazon RDS / Aurora） |
| 檔案系統 `CREATE EXTENSION` | 可寫入 `pg_config --sharedir` 的 `extension/` 目錄 | 自建 PostgreSQL 14–19 主機或容器 |

## 16 個公開函式總覽

| 分類 | 函式 | 功能說明 |
|---|---|---|
| **字串距離與相似度** | `guimeiyu_levenshtein(a, b, max_dist DEFAULT NULL)` | Unicode 字元級 Levenshtein 距離，支援 `max_dist` 提早剪枝（超過回傳 `-1`） |
| | `guimeiyu_damerau_levenshtein(a, b)` | 完整無限制 Damerau-Levenshtein（Lowrance-Wagner 演算法，非僅限相鄰一次轉置） |
| | `guimeiyu_levenshtein_sim(a, b)` | 正規化 Levenshtein 相似度（範圍 `[0.0, 1.0]`） |
| | `guimeiyu_jaro(a, b)` | Unicode 字元級 Jaro 相似度 |
| | `guimeiyu_jaro_winkler(a, b, prefix_scale DEFAULT 0.1)` | Jaro-Winkler 相似度（`prefix_scale` 夾限於 `[0.0, 0.25]`，前綴上限 4 字元） |
| | `guimeiyu_ngram_jaccard(a, b, n DEFAULT 2)` | 相異字元 n-gram Jaccard 相似度（`n` 下限為 1） |
| | `guimeiyu_ngram_dice(a, b, n DEFAULT 2)` | 相異字元 n-gram Sørensen-Dice 相似度（`n` 下限為 1） |
| **CJK 與台灣主檔正規化** | `guimeiyu_normalize_cjk(s)` | 全形 ASCII 轉半形、13 組台灣常見異體字統一（`臺→台`、`峯→峰`、`舘→館` 等）、轉小寫、去雜訊標點並折疊 Unicode 空白 |
| | `guimeiyu_normalize_tw_company(name)` | 移除括號附註（`()`、`（）`、`[]`、`【】`）、CJK 正規化並循環剝除公司法律後綴（`股份有限公司`、`有限公司`、`企業社`、`coltd`、`inc` 等） |
| | `guimeiyu_normalize_tw_address(addr)` | CJK 正規化、`段/巷/弄/號/樓/室/鄰/之` 前中文數字轉阿拉伯數字、數字後 `F` 轉 `樓`、數字間 `之` 轉 `-` |
| **台灣證號檢核** | `guimeiyu_tw_tax_id_valid(tax_id)` | 台灣 8 碼統一編號檢核（含 2023 年財政部新規：總和可被 5 整除，以及第 7 碼為 7 之例外規則） |
| | `guimeiyu_tw_national_id_valid(id)` | 台灣 10 碼身分證字號與新式外來人口統一證號（第 2 碼 `8/9`）檢核 |
| **批次比對與去重分群** | `guimeiyu_best_match(query, candidates, min_sim DEFAULT 0.0)` | 以 Jaro-Winkler + bigram Dice 綜合分數找出高於門檻的最佳候選字串 |
| | `guimeiyu_best_match_score(query, candidates)` | 回傳候選陣列中的最高綜合相似度分數（空陣列回傳 `0.0`） |
| | `guimeiyu_fuzzy_match_company(a, b)` | 先做台灣公司名稱正規化再計算綜合相似度 |
| | `guimeiyu_dedup_clusters(items, threshold DEFAULT 0.85)` | 透過 Union-Find 傳遞閉包做去重分群，依首次出現順序回傳 1 起算群組編號陣列 |

## 五秒上手範例

```sql
SET search_path = guimeiyu_portable, public;

-- 1. 台灣公司名稱正規化與模糊比對
SELECT guimeiyu_normalize_tw_company('臺灣積體電路製造（股）股份有限公司') AS norm_name,
       guimeiyu_fuzzy_match_company('台灣積體電路製造股份有限公司', '臺灣積體電路製造(股)公司') AS sim;

-- 2. 台灣地址正規化（中文數字、樓層 F、異體字一次收斂）
SELECT guimeiyu_normalize_tw_address('臺北市信義區松仁路二段三十五巷十二弄八號之三 10F');

-- 3. 台灣統一編號（含 2023 新規）與身分證／新式統一證號檢核
SELECT guimeiyu_tw_tax_id_valid('22099131') AS tsmc_tax_ok,
       guimeiyu_tw_tax_id_valid('10458575') AS rule2023_ok,
       guimeiyu_tw_national_id_valid('A123456789') AS citizen_ok,
       guimeiyu_tw_national_id_valid('A800000014') AS resident_ok;

-- 4. 主檔去重分群
SELECT guimeiyu_dedup_clusters(
    ARRAY['臺北市信義區', '台北市信義區', '高雄市前鎮區', '高雄前鎮區'],
    0.85
);
```

---

## 硬核實作與對照驗證細節

把 Rust 字串演算法翻成純 SQL / PL/pgSQL 時，魔鬼全藏在 Unicode 邊界與 SQL 型別語意裡。這次在設計與對照過程中特別補齊了五個關鍵細節：

### 1. Unicode 空白與 `[[:alnum:]]` 的行為對齊

Rust 的 `char::is_whitespace()` 對應完整的 25 個 Unicode `White_Space` 字元（包含不換行空白 `U+00A0` 與全形空白 `U+3000`），但在 PostgreSQL `C.UTF-8` locale 下，正規表示式 `[[:space:]]` 並不會把 `U+00A0` 視為空白。

因此 `guimeiyu_normalize_cjk` 直接用 PostgreSQL C 層實作的 `translate()`，一次完成「全形 ASCII `！..～` 轉半形 + 13 組台灣異體字轉換 + 全部 25 個 Unicode 空白轉成半形空白」，再搭配 `[^[:alnum:] -]+`（注意不是 `\w`，因為 `\w` 會誤留底線 `_`，而 Rust 的 `is_alphanumeric()` 會移除底線）與 `btrim`、`lower`。整個 `guimeiyu_normalize_cjk` 是純 `LANGUAGE sql` 函式，不僅語意 100% 對齊（含補充平面漢字 `𠀀` 與移除 emoji `😀`），執行速度也相當輕快。

### 2. 完整無限制 Damerau-Levenshtein（Lowrance-Wagner）

Rust 版的 `guimeiyu_damerau_levenshtein` 採用的是無限制的 Lowrance-Wagner 演算法（例如 `'ca'` 到 `'abc'` 距離為 `2`，而不是 OSA 的 `3`）。PL/pgSQL 版以扁平一維 `integer[]` 存儲 `(m + 2) × (n + 2)` DP 表，並用 `jsonb` 紀錄每個字元最後出現的列號（透過 `da || jsonb_build_object(ch, i)` 更新，可安全容納雙引號、反斜線、點號與任意 Unicode 字元）。

### 3. `NaN` 與 `LEAST` / `GREATEST` 的陷阱

在 PostgreSQL 裡，`LEAST('NaN'::float8, 0.25)` 會回傳 `0.25`（因為 PG 排序把 `NaN` 視為大於任何有限數），但 Rust 的 `f64::NAN.clamp(0.0, 0.25)` 會回傳 `NaN`。`guimeiyu_jaro_winkler` 在進入夾限前先顯式檢查 `IF prefix_scale = 'NaN'::double precision THEN RETURN 'NaN'::double precision; END IF;`，讓浮點特殊值行為與 Rust 版完全一致。

### 4. `guimeiyu_levenshtein` 的非 `STRICT` 屬性與錯誤碼

在 Rust `guimeiyu` 0.1.0 中，其餘 15 個函式都是 `IMMUTABLE STRICT PARALLEL SAFE`，唯獨 `guimeiyu_levenshtein(a, b, max_dist DEFAULT NULL)` 因為第 3 個參數為 `Option<i32>`，在 `pgrx` 產生的 SQL 定義裡為非 `STRICT`，當 `a` 或 `b` 傳入 `NULL` 時會拋出 `XX000`（`argument 0/1 must not be null`）。可攜版刻意保留完全相同的非 `STRICT` catalog 屬性與 `XX000` 錯誤行為，讓 catalog 與錯誤處理雙重一致。

### 5. 三方差分對照（150/150）與 PostgreSQL 14–19 矩陣（18/18）

- **Catalog 一致性（PostgreSQL 19）**：16 / 16 公開函式在參數清單、回傳型別、`IMMUTABLE`、`PARALLEL SAFE`、`STRICT` 全部一致（另含 2 個內部輔助函式 `guimeiyu_portable_combined_similarity` 與 `guimeiyu_portable_zh_num_to_int`）。
- **3-way 獨立 Python 參考實作 vs Rust `guimeiyu` 0.1.0 vs `guimeiyu_portable` 0.1.0**：涵蓋所有 16 個函式、正常與邊界輸入、全形／異體字／補充平面字元／emoji、台灣公司與地址規則、2023 統編新規、新式統一證號、`NULL` 陣列元素、同分 tie-breaker 與 Union-Find 傳遞閉包，共 **150 / 150 全數通過**（Rust 版 0 個 bug）。
- **PostgreSQL 14–19 × 三種安裝模式（18 組合）**：在 PostgreSQL 14、15、16、17、18、19 上逐一驗證 `install_plain.sql`、檔案系統 `CREATE EXTENSION` 與 `pg_tle 1.5.3` 安裝、150 筆對照測試與完整解除安裝，本機 **18 / 18 PASS**，GitHub Actions CI **6 / 6 全綠**。

## 相關連結

- **GitHub 儲存庫**：[bunko666-cloud/guimeiyu_portable](https://github.com/bunko666-cloud/guimeiyu_portable)（[v0.1.0 Release](https://github.com/bunko666-cloud/guimeiyu_portable/releases/tag/v0.1.0) · [PG 14–19 CI](https://github.com/bunko666-cloud/guimeiyu_portable/actions/workflows/test.yml)）
- **對應 Rust 原版**：[bunko666-cloud/guimeiyu](https://github.com/bunko666-cloud/guimeiyu)（[實戰系列第 1 篇](/posts/guimeiyu01-pg19-cjk-fuzzy-architecture/)）
- **台灣野生動物擴充家族總覽**：[/projects/](/projects/)（7 / 7 原版與可攜版全數到齊）
