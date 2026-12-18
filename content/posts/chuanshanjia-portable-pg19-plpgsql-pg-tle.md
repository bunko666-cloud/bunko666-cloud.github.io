---
title: "穿山甲可攜版 chuanshanjia_portable：在 Amazon RDS 與 Cloud SQL 上用純 SQL / PL/pgSQL 跑齊 19 個 JSONB 統計、Diff 與淨化函式"
date: 2026-12-18T20:54:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "chuanshanjia", "穿山甲", "chuanshanjia_portable", "可攜版", "PL/pgSQL", "pg_tle", "Amazon RDS", "Cloud SQL", "JSONB", "台灣原生動物擴充系列"]
description: "Amazon RDS、GCP Cloud SQL、Supabase 與 Neon 無法載入自編 Rust 擴充。穿山甲可攜版 chuanshanjia_portable 用純 SQL 與 PL/pgSQL 重寫 chuanshanjia v0.1.0 全部 19 個 JSONB 函式，涵蓋陣列統計、遞迴 Diff、Deep Merge、空值淨化、白名單遮罩與扁平化；在 PostgreSQL 14–19 三種安裝模式（18 組合）與三方差分對照全數通過。"
cover:
  image: "/images/posts/chuanshanjia-portable-pg19-plpgsql-pg-tle/chuanshanjia-portable-hero.png"
  alt: "穿山甲可攜版 chuanshanjia_portable：純 SQL / PL/pgSQL · portable · pg_tle"
---

小安在一家電商平台負責訂單與稽核系統，整套資料庫跑在 Amazon RDS 上。每筆訂單的購物車明細、促銷快照與設定檔都存成 `jsonb`，她看了[穿山甲（chuanshanjia）](/posts/chuanshanjia01-pg19-jsonb-deep-processing/)的系列文章，覺得裡面的 `csj_array_stats`、`csj_array_group_sum`、遞迴 `csj_diff`、`csj_deep_merge` 和 `csj_strip_empty` 剛好能幫團隊少寫一大堆重複的 `LATERAL` 與應用層比對程式。可是實際評估時遇到同一個門檻：託管 PostgreSQL 不能上傳自行編譯的 Rust `.so` 擴充。

這篇文章要交代的就是：**不用伺服器 root 權限、不編譯 C/Rust，只靠每一台 PostgreSQL 14–19 都內建的 SQL 與 PL/pgSQL，也能把穿山甲全部 19 個 JSONB 函式原封不動搬上託管資料庫。**

這就是穿山甲可攜版 `chuanshanjia_portable` 0.1.0：與 Rust 版 `chuanshanjia` v0.1.0 維持 **19/19 公開函式同名、同簽章、同預設值、同屬性（`IMMUTABLE STRICT PARALLEL SAFE`）**，支援三種安裝方式，並在 PostgreSQL 14–19 全部 18 組環境下完成驗證。

## 白話版：同一把 JSONB 瑞士刀，換成資料庫內建語言

如果把 Rust 版的穿山甲想像成「直接伸手進 PostgreSQL 二進位 `JsonbContainer` 挖資料的專屬工具」，優點是零展開、極速，但前提是你能把 `.so` 放進資料庫主機。

可攜版則是把這 19 個常用動作，完整封裝成純 SQL 與 PL/pgSQL 函式庫：

- **開發者體驗完全一致**：函式名稱、參數順序、預設參數（例如 `csj_strip_nulls_deep(doc)` 預設移除陣列裡的 `null`、`csj_flatten(doc)` 預設用 `'.'` 分隔）與回傳欄位完全相同。
- **未來遷移無痛**：今天在 RDS / Cloud SQL / Supabase / Neon 用可攜版，哪天業務量放大搬回自建主機換裝 Rust 版 `chuanshanjia`，應用程式的 SQL 查詢幾乎一行都不用改。
- **零外部相依**：只依賴 PostgreSQL 標準內建的 `jsonb` 函式與 `LANGUAGE sql` / `LANGUAGE plpgsql`。

三種安裝方式，依資料庫權限任選一種：

| 安裝方式 | 需要的權限 | 適合的環境 |
|---|---|---|
| `install_plain.sql` 純 SQL 腳本 | 能在資料庫建立 schema | 任何託管服務（含沒有 `pg_tle` 的 GCP Cloud SQL、Supabase、Neon） |
| `pg_tle` | `pgtle_admin` 角色，且已載入 `pg_tle` | 支援 Trusted Language Extensions 的服務（如 Amazon RDS / Aurora） |
| 檔案系統 `CREATE EXTENSION` | 可寫入 `pg_config --sharedir` 的 `extension/` 目錄 | 自建 PostgreSQL 14–19 主機或容器 |

## 五分鐘上手：安裝與實戰範例

### 安裝（以最通用的純 SQL 為例）

```bash
psql -X -d your_db -f install_plain.sql
```

若使用支援 `pg_tle` 的託管服務：

```bash
psql -X -d your_db -c "CREATE EXTENSION IF NOT EXISTS pg_tle;"
psql -X -d your_db -f pgtle_install_chuanshanjia_portable.sql
psql -X -d your_db -c "CREATE SCHEMA chuanshanjia_portable; CREATE EXTENSION chuanshanjia_portable SCHEMA chuanshanjia_portable;"
```

### 範例一：JSONB 訂單明細統計、加權與分類加總

```sql
SET search_path = chuanshanjia_portable, public;

-- 一口氣算出筆數、總和、平均、樣本標準差、最小、中位數、最大
SELECT * FROM csj_array_stats(
    '[{"price":120,"qty":2,"meta":{"cost":80}},
      {"price":250,"qty":1,"meta":{"cost":140}},
      {"price":90,"qty":3,"meta":{"cost":50}}]'::jsonb,
    'price'
);

-- 支援點路徑（meta.cost）與加權總和（price × qty）
SELECT csj_array_sum(
    '[{"price":120,"meta":{"cost":80}},{"price":250,"meta":{"cost":140}}]'::jsonb,
    'meta.cost'
) AS total_cost,
csj_array_weighted_sum(
    '[{"price":120,"qty":2},{"price":250,"qty":1},{"price":90,"qty":3}]'::jsonb,
    'price', 'qty'
) AS gross_amount;

-- 依分類加總（支援中文 key、布林與數字鍵）
SELECT csj_array_group_sum(
    '[{"cat":"茶飲","price":65},{"cat":"點心","price":90},{"cat":"茶飲","price":55}]'::jsonb,
    'cat', 'price'
);
-- 結果：{"點心": 90, "茶飲": 120}
```

### 範例二：設定檔稽核 Diff、Deep Merge 與淨化

```sql
-- 遞迴 Diff：逐一列出 added / removed / changed 路徑與新舊值
SELECT * FROM csj_diff(
    '{"name":"A","price":100,"tags":["x","y"],"meta":{"active":true}}'::jsonb,
    '{"name":"A","price":120,"tags":["x","z"],"meta":{"active":true,"tier":2}}'::jsonb
);

-- 遞迴合併 + 連鎖清除空物件與空字串
SELECT csj_deep_merge('{"a":{"x":1,"y":2}}'::jsonb, '{"a":{"y":20,"z":30}}'::jsonb);
SELECT csj_strip_empty('{"a":"","b":[],"c":{},"d":{"e":null},"keep":42}'::jsonb);
-- 結果：{"keep": 42}
```

---

## 硬核篇：19 個函式的語意對齊細節

把 Rust 擴充改寫成純 SQL / PL/pgSQL，最容易翻車的地方不在正常資料，而在「邊界條件的微妙差異」。這次實作特別逐一對齊了七個關鍵細節：

1. **點路徑只進物件、不進陣列**：PostgreSQL 原生 `#>` 運算子遇到路徑段 `'0'` 時會順手鑽進 JSON 陣列第 0 個元素；但 Rust 版底層呼叫 `findJsonbValueFromContainer(..., JB_FOBJECT, ...)`，嚴格只查物件鍵。可攜版因此獨立寫了 `chuanshanjia_portable_find_path`，每步都先檢查 `jsonb_typeof(cur) = 'object'`，確保 `a.0` 在 `{"a":[10,20]}` 回傳 `NULL`，只在 `{"a":{"0":99}}` 命中。
2. **超大數字（如 `1e400`）不爆錯**：`jsonb` 內部以 `numeric` 儲存，像 `1e400` 轉成 `double precision` 會觸發 `numeric_value_out_of_range`。Rust 版的萬進位快路徑將溢位視為非有限值並略過；可攜版在 `chuanshanjia_portable_to_f64` 內攔截 `numeric_value_out_of_range` 與 `NaN` / `±Infinity`，同樣優雅略過而非中斷查詢。
3. **空鍵名 `""`**：當鍵名沒有 `'.'` 時直接走 `obj -> key_path`，避開 `string_to_array('', '.')` 回傳空陣列的陷阱，確保 `[{"":42}]` 查 `''` 能正確加總。
4. **`csj_diff` 與 `csj_changed_keys` 的鍵序與型別對齊**：所有鍵序統一使用 `COLLATE "C"`（UTF-8 位元組序），與 Rust `BTreeSet` 完全一致；數值比較也比照 `serde_json::Value` 區分整數 `1` 與浮點 `1.0`。
5. **`csj_flatten` 的空物件與鍵名覆寫順序**：依 `COLLATE "C"` 走訪並在 PL/pgSQL 迴圈中以 `||` 累加，完整對齊 Rust 版「空物件 `{}` 產生 `{"": {}}`、展開後鍵名碰撞時後者覆蓋前者」的語意。
6. **`csj_pick` / `csj_omit` 的陣列 `NULL` 防護**：比照 Rust `pgrx` 的 `Vec<String>` 行為，當 `keys` 陣列內含 SQL `NULL`（例如 `ARRAY['id', NULL]`）時明確拋出 `array contains NULL` 錯誤，不讓 SQL 三值邏輯悄悄吃掉資料。
7. **所有內部遞迴與輔助函式皆顯式加上 `@extschema@.`**：`control` 檔設定 `relocatable = false`，即使呼叫端 `search_path` 未包含擴充 schema，也能穩定執行。

## 驗證結果：三方對照 × PG 14–19 全綠

本次依固定驗證流程跑完三層測試（皆為功能驗證，並全程加上 `statement_timeout = '60s'` 與 `temp_file_limit = '512MB'`）：

1. **PG 19 Catalog 完全一致（`tests/07_compare_catalog.sql`）**：19/19 個公開函式在參數名稱與型別、預設值、回傳型別、`IMMUTABLE`、`PARALLEL SAFE`、`STRICT` 全部與 Rust `chuanshanjia` 0.1.0 一致（另含 7 個 `chuanshanjia_portable_` 內部輔助函式）。
2. **PG 19 三方差分對照（`tests/oracle_chuanshanjia.py`）**：獨立 Python 參考實作 vs Rust `chuanshanjia` 0.1.0 vs `chuanshanjia_portable` 0.1.0，橫跨全部 19 個函式共 **88 個測試案例**：
   - Python vs Rust：**88 / 88 PASS**（0 個 Rust 錯誤）
   - Python vs 可攜版：**88 / 88 PASS**
   - Rust vs 可攜版：**88 / 88 PASS**
3. **PostgreSQL 14–19 × 三種安裝模式（18 組合）**：本機與 GitHub Actions CI 均在 PG 14、15、16、17、18、19 分別實測 `plain`、`fs` 與 `pg_tle 1.5.3` 安裝、88/88 差分對照與完整反安裝（`DROP SCHEMA` / `DROP EXTENSION` / `pgtle.uninstall_extension`），**18 / 18 全數通過**。

## 相關連結

- **GitHub 儲存庫**：[bunko666-cloud/chuanshanjia_portable](https://github.com/bunko666-cloud/chuanshanjia_portable)（PostgreSQL License）
- **v0.1.0 Release 與安裝檔**：[v0.1.0 Release](https://github.com/bunko666-cloud/chuanshanjia_portable/releases/tag/v0.1.0)
- **GitHub Actions PG 14–19 CI**：[PostgreSQL 14-19 tests](https://github.com/bunko666-cloud/chuanshanjia_portable/actions/workflows/test.yml)
- **Rust 原生版**：[bunko666-cloud/chuanshanjia](https://github.com/bunko666-cloud/chuanshanjia)（[系列文章首篇](/posts/chuanshanjia01-pg19-jsonb-deep-processing/)）
