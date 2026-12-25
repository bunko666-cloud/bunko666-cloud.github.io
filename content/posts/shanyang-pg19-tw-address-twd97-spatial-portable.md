---
title: "台灣長鬃山羊 shanyang 與可攜版 shanyang_portable 0.1.0：台灣門牌正規化、TWD97 座標轉換與免 PostGIS 輕量空間運算"
date: 2026-12-19T21:30:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "shanyang", "台灣長鬃山羊", "shanyang_portable", "台灣門牌", "TWD97", "WGS84", "Geohash", "空間運算", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 9 號成員台灣長鬃山羊 shanyang 0.1.0（Rust/pgrx）與純 SQL/PL/pgSQL 可攜版 shanyang_portable 0.1.0 成對發布。全數 16 支 IMMUTABLE STRICT PARALLEL SAFE 純函式涵蓋台灣門牌拆解與正規化、TWD97 TM2 與 WGS84 雙向高精度轉換、Haversine 距離、方位角、外接矩形、點在多邊形內與 Geohash；零 PostGIS 依賴，通過 PG 19.0 三方對照 37,212 × 3 零失敗驗證與 PG 14–19 全矩陣 18 種組合 CI 測試。"
cover:
  image: "/images/shanyang-hero.png"
  alt: "台灣長鬃山羊 shanyang 與可攜版 shanyang_portable：PostgreSQL 台灣門牌正規化、TWD97 座標轉換與免 PostGIS 輕量空間運算"
---

![台灣長鬃山羊 shanyang Logo](/images/shanyang-logo.png)

在台灣做電商物流、地政資料清理、門市據點分析或政府開放資料整合時，資料庫裡經常同時卡著兩類最常見的雜訊：一邊是寫法五花八門的台灣門牌（「台北市」與「臺北市」、全形與半形數字、改制前的「台北縣板橋市」與現制的「新北市板橋區」、「忠孝東路4段」與「忠孝東路四段」、「B1」與「地下一樓」），導致同一地址跨表 JOIN 永遠對不起來；另一邊是政府與測量圖資慣用的 TWD97 二度分帶（TM2 121°／119°）座標，與 App／地圖使用的 WGS84 經緯度混在一起，加上只需要算兩點距離、半徑框選、判斷點是否在配送區多邊形內或編碼 Geohash，卻往往為了這幾個基本運算，得在主機上硬裝一整套龐大的 PostGIS，或者把幾十萬筆資料拉出資料庫到應用層算完再寫回去。

台灣野生動物 PostgreSQL 擴充家族迎來第 9 號成員——**台灣長鬃山羊（`shanyang`）0.1.0**，延續成對發布傳統，一次推出原生 Rust 版與純 SQL 可攜版：

- **原生 Rust 版 [bunko666-cloud/shanyang](https://github.com/bunko666-cloud/shanyang)（`v0.1.0`）**：以 Rust 與 `pgrx 0.19.5` 撰寫，針對 PostgreSQL 19 自建主機提供原生執行效能，完全不依賴 PostGIS、PROJ 或 GDAL。
- **純 SQL / PL/pgSQL 可攜版 [bunko666-cloud/shanyang_portable](https://github.com/bunko666-cloud/shanyang_portable)（`v0.1.0`）**：不需編譯、不需 superuser、免 PostGIS 也免 `pgcrypto`，支援 PostgreSQL 14–19 的 plain SQL、`CREATE EXTENSION` 與 `pg_tle` 三種安裝方式，可直接部署於 Amazon RDS、Aurora、Google Cloud SQL、Azure Database for PostgreSQL、Supabase 與 Neon 等託管環境。

兩套實作共享 100% 相同的 16 支公開函式名稱、參數簽章、預設值、屬性與錯誤碼（`22023`）。

## 核心哲學：純函式運算貼近資料，免為輕量需求硬裝 PostGIS

台灣野生動物 PostgreSQL 擴充家族從雲豹、石虎、台灣黑熊、台灣藍鵲、台灣梅花鹿、穿山甲、櫻花鉤吻鮭、白鼻心一路到第 9 號的台灣長鬃山羊，始終堅持同一個設計理念：**以函數式純函式觀念（`IMMUTABLE`、`PARALLEL SAFE`、`STRICT`），讓運算直接在 PostgreSQL 記憶體裡貼近資料執行**。

套用在門牌整理與輕量地理運算上，這套觀念帶來三個立即可見的工程優勢：

1. **免把資料搬出資料庫**：不必把數十萬筆地址與座標序列化送往應用層正規化或做投影轉換再寫回；所有邏輯都在 SQL 查詢管線內就地完成，跨服務、跨團隊共用同一套標準語意。
2. **原生支援 Generated Column、Expression Index 與 Parallel Query**：全部 16 支公開函式在 `pg_proc` 中皆標記為 `provolatile = 'i'`（`IMMUTABLE`）、`proparallel = 's'`（`PARALLEL SAFE`）與 `proisstrict = true`（`STRICT`）。你可以直接把 `shanyang_tw_address_key(addr)` 設為 `GENERATED ALWAYS AS (...) STORED` 生成欄位，或在 `shanyang_normalize_tw_address(addr)` 與 `shanyang_geohash_encode(lat, lon, 7)` 上建立 B-tree 運算式索引，並由最佳化器安心啟用平行掃描。
3. **精準覆蓋 80% 日常地理需求而不扛 PostGIS 重擔**：如果你需要複雜拓撲分析、柵格資料或空間索引 GiST/SP-GiST，PostGIS 仍是無可取代的標準答案；但若你的系統只需要「TWD97 ↔ WGS84 座標互轉 + 球面距離／方位角 + 外接矩形粗篩 + 點在多邊形內 + Geohash」，`shanyang` 與 `shanyang_portable` 讓你用極低維運成本把這 16 支常用函式直接裝進任何一座 PostgreSQL。

## 三層架構、16 支純函式完整清單

### 第一層：台灣門牌拆解、正規化與中文數字（6 支）

| # | 函式簽章 | 輸入範例 | 輸出結果 |
|---:|---|---|---|
| 1 | `shanyang_tw_cn_to_int(val text) -> integer` | `'三百零五'` / `'廿一'` / `'B1'` / `'地下二'` | `305` / `21` / `-1` / `-2` |
| 2 | `shanyang_tw_int_to_cn(val integer) -> text` | `21` / `105` / `-1` | `'二十一'` / `'一百零五'` / `'地下一'` |
| 3 | `shanyang_tw_city_normalize(val text) -> text` | `'台北市'` / `'台北縣板橋市'` / `'桃園縣中壢市'` | `'臺北市'` / `'新北市板橋區'` / `'桃園市中壢區'` |
| 4 | `shanyang_parse_tw_address(addr text) -> jsonb` | `'106台北市大安區復興南路1段390號2樓之1'` | 固定 16 鍵 JSONB（`zip`、`city`、`district`、`road`、`section`、`number`、`floor`、`floor_sub` 等） |
| 5 | `shanyang_normalize_tw_address(addr text) -> text` | `'台北市忠孝東路4段216巷27弄1號3樓之2'` | `'臺北市忠孝東路四段216巷27弄1號3樓之2'` |
| 6 | `shanyang_tw_address_key(addr text) -> text` | `'臺北市大安區復興南路１段３９０號２樓之１'` | `'臺北市\|大安區\|復興南路\|1\|\|\|\|390\|\|2\|1\|'` |

門牌模組特別針對台灣真實資料的棘手邊角做了細緻處理：

- **內政部正式寫法與改制舊縣市對照**：統一轉為 `臺北市`、`臺中市`、`臺南市`、`臺東縣`，並自動將改制前的 `台北縣板橋市`、`桃園縣中壢市`、`高雄縣鳳山市` 等轉為現制直轄市與行政區。
- **行政區切分與分隔符保護**：正確辨識 `前鎮區`、`新市區` 等易誤切地名；遇到 `號之２，５樓` 時保留逗號與空白作為分隔符，避免黏成 `25樓`；支援 3／5／6 碼郵遞區號、村里鄰、`3-2號`、`3F-2`、`B1`、`地下二樓` 與室別，且正規化結果滿足冪等性（重複執行結果完全相同）。

### 第二層：TWD97 TM2 ↔ WGS84 座標轉換與度分秒（4 支）

| # | 函式簽章 | 輸入範例 | 輸出結果 |
|---:|---|---|---|
| 7 | `shanyang_twd97_to_wgs84(x float8, y float8, zone int DEFAULT 121) -> jsonb` | `(306962.3199, 2769658.2227, 121)` | `{"lat": 25.033964, "lon": 121.564468, "zone": 121}` |
| 8 | `shanyang_wgs84_to_twd97(lat float8, lon float8, zone int DEFAULT 121) -> jsonb` | `(25.033964, 121.564468, 121)` | `{"x": 306962.3199, "y": 2769658.2227, "zone": 121}` |
| 9 | `shanyang_tw_in_bounds(lat float8, lon float8) -> boolean` | `(25.033964, 121.564468)` / `(121.56, 25.03)` | `true` / `false` |
| 10 | `shanyang_dms_to_dd(dms text) -> float8` | `'25°02''02.3"N'` | `25.0339722...` |

TWD97 採 GRS80 橢球體橫麥卡托投影（中央經線本島 `121°` 對應 EPSG:3826、澎金馬 `119°` 對應 EPSG:3825，比例因子 `0.9999`、東移 `250,000` m）。反算在標準 Snyder 級數之後再以正算為基準做最多 3 次牛頓修正，把原本約 `5e-5` m 的來回誤差壓到 `< 1e-6` m；在全台灣 11 × 11 網格與 PostGIS 3.7.0 `ST_Transform` 交叉比對中，台北 101 座標 `x = 306962.3199, y = 2769658.2227` 與金門（zone 119）`x = 180908.144` 皆與 PostGIS 一致。非法分帶一律回報 SQLSTATE `22023`。

### 第三層：免 PostGIS 輕量空間運算（6 支）

| # | 函式簽章 | 說明與實測輸出 |
|---:|---|---|
| 11 | `shanyang_haversine_m(lat1, lon1, lat2, lon2) -> float8` | Haversine 球面距離（公尺）；台北 101 ↔ 高雄 85 大樓為 `298,472.143 m`（PostGIS 球面為 `298,472.142 m`） |
| 12 | `shanyang_bearing_deg(lat1, lon1, lat2, lon2) -> float8` | 初始方位角（0–360°，正北為 0°）；台北 101 → 高雄 85 大樓為 `205.784°` |
| 13 | `shanyang_bbox_deg(lat, lon, radius_m) -> jsonb` | 給定中心點與半徑（公尺）回傳 `min_lat` / `max_lat` / `min_lon` / `max_lon`，適合搭配 B-tree 索引先做矩形粗篩 |
| 14 | `shanyang_point_in_polygon(lat, lon, polygon jsonb) -> boolean` | Ray-Casting 點在多邊形內判斷，完整處理邊界、頂點、閉環與凹多邊形；結構異常回 `22023` |
| 15 | `shanyang_geohash_encode(lat, lon, precision int DEFAULT 7) -> text` | Base32 Geohash 編碼（1–12 碼）；台北 101 為 `wsqqqm2`（7 碼）／`wsqqqm293`（9 碼） |
| 16 | `shanyang_geohash_decode(hash text) -> jsonb` | Geohash 解碼回中心點（`lat`、`lon`）與邊界框，接受大小寫輸入 |

## 實戰 SQL：生成欄位、運算式索引與兩階段附近門市查詢

下面這段 SQL 可以直接在安裝了 `shanyang` 或 `shanyang_portable` 的 PostgreSQL 裡執行：

```sql
-- 1. 用生成欄位與運算式索引把門牌去重和 Geohash 空間前綴收進資料表定義
CREATE TABLE stores (
  id          serial PRIMARY KEY,
  name        text NOT NULL,
  raw_addr    text NOT NULL,
  lat         double precision NOT NULL,
  lon         double precision NOT NULL,
  addr_key    text GENERATED ALWAYS AS (shanyang_tw_address_key(raw_addr)) STORED,
  geohash7    text GENERATED ALWAYS AS (shanyang_geohash_encode(lat, lon, 7)) STORED
);

CREATE INDEX idx_stores_addr_key ON stores (addr_key);
CREATE INDEX idx_stores_lat_lon  ON stores (lat, lon);
CREATE INDEX idx_stores_geohash7 ON stores (geohash7);

-- 2. 兩階段「半徑 2 公里內門市」查詢：先用 bbox 吃 B-tree 索引，再用 Haversine 精算距離與方位
WITH q AS (
  SELECT 25.033964 AS lat, 121.564468 AS lon,
         shanyang_bbox_deg(25.033964, 121.564468, 2000) AS box
)
SELECT
  s.id,
  s.name,
  shanyang_normalize_tw_address(s.raw_addr) AS norm_addr,
  round(shanyang_haversine_m(q.lat, q.lon, s.lat, s.lon)::numeric, 1) AS dist_m,
  round(shanyang_bearing_deg(q.lat, q.lon, s.lat, s.lon)::numeric, 1) AS bearing_deg
FROM stores s
CROSS JOIN q
WHERE s.lat BETWEEN (q.box->>'min_lat')::float8 AND (q.box->>'max_lat')::float8
  AND s.lon BETWEEN (q.box->>'min_lon')::float8 AND (q.box->>'max_lon')::float8
  AND shanyang_haversine_m(q.lat, q.lon, s.lat, s.lon) <= 2000
ORDER BY dist_m;
```

## 可攜版如何做到與 Rust 版 37,212 × 3 三方對照零失敗

把 Rust 邏輯逐條移植到純 SQL / PL/pgSQL 時，最容易藏在細節裡的是 PostgreSQL 與 Rust 在底層語意上的微小差別。我們在 PostgreSQL 19.0（Debian 13 x86_64）上建立了 **37,212 個對照案例**，同時對 `shanyang_portable` 的三種安裝方式（plain SQL、filesystem `CREATE EXTENSION`、`pg_tle`）與 Rust `shanyang` 0.1.0 執行 **37,212 × 3 = 111,636 次比對**，過程中揪出並修正了 7 項關鍵細節：

1. **銀行家捨入 vs 遠離零捨入**：PostgreSQL 的 `round(float8)` 採銀行家捨入（round half to even），Rust `f64::round` 則是 `.5` 遠離零；可攜版自行實作遠離零捨入並把 `-0` 正規化為 `+0`。
2. **JSONB 整數浮點格式**：PostgreSQL `jsonb_build_object` 會把浮點數 `250000.0` 序列化成 `250000`，而 Rust `serde_json` 保留 `250000.0`；可攜版改以文字組合 JSONB 並為整數值補上 `.0`。
3. **PostgreSQL 判定 `NaN = NaN` 為真**：導致 `bbox_deg` 的 `NaN` 半徑未被一般數值比較擋下；可攜版改以文字判斷 `NaN` 與 `Infinity`。
4. **度分秒方向字元 `S`**：秒記號原本誤把尾端南半球字元 `S` 吃掉，修正為與 Rust 相同不把 `S` 視為秒記號。
5. **超出 `float8` 範圍的多邊形 JSON 數值**：多邊形含 `1e400` 時 Rust 在 `pgrx` 參數反序列化階段回報 `XX000`；可攜版先檢查數值溢位並回報相同 SQLSTATE。
6. **浮點取模**：PostgreSQL 沒有 `float8 % float8` 運算子，`bearing_deg` 改以 `trunc` 實作 `fmod`。
7. **保留字**：PL/pgSQL 區域變數 `by` 是保留字，改名為 `byy`。

修正完成後，最終三方對照結果如下：

- **plain SQL**：37,212 / 37,212 通過（37,208 筆逐位元／文字完全相同，0 失敗）
- **filesystem `CREATE EXTENSION`**：37,212 / 37,212 通過（37,208 筆逐位元／文字完全相同，0 失敗）
- **`pg_tle`**：37,212 / 37,212 通過（37,208 筆逐位元／文字完全相同，0 失敗）

唯一非逐位元相同的 4 筆全部落在 `shanyang_bearing_deg`，來自 PostgreSQL 與 Rust 底層 `atan2` 實作最後 2 個 ULP 的微小差異，最大絕對差僅 `5.68e-14` 度（遠小於 `1e-9` 度容許值）；其餘 15 支函式（包含 TWD97 正反算、Haversine、外接矩形、DMS、Geohash 與全部門牌函式）皆 100% 逐位元一致。

## PostgreSQL 14–19 全矩陣 CI 驗證結果

兩個儲存庫皆已透過 GitHub Actions 完成自動化驗證：

- **Rust 原生版 `shanyang` v0.1.0**：在 Ubuntu 24.04 安裝 PostgreSQL 19 開發標頭並執行 `cargo metadata` 與 `cargo test --lib`（26 / 26 單元測試全數通過）；本機 PostgreSQL 19.0 執行 `tests/verify.sql` 178 / 178 通過。
- **可攜版 `shanyang_portable` v0.1.0**：在 GitHub Actions 上針對 **PostgreSQL 14、15、16、17、18、19** 六個主版本，逐一驗證 `tools/generate.py` 與 `sql/` 同步，並實測 **plain SQL、filesystem `CREATE EXTENSION`、`pg_tle` 1.5.3** 三種安裝模式（共 **18 / 18 種組合全數通過**），每種組合皆跑完獨立測試集 `tests/verify_portable.sql`（179 / 179 項，含 Catalog 屬性、免 PostGIS 與生成欄位／索引驗證）與乾淨解除安裝檢查。

## 相關連結

- Rust 原生版（PostgreSQL 19）：[github.com/bunko666-cloud/shanyang](https://github.com/bunko666-cloud/shanyang)（Release [v0.1.0](https://github.com/bunko666-cloud/shanyang/releases/tag/v0.1.0)）
- 純 SQL / PL/pgSQL 可攜版（PostgreSQL 14–19 + `pg_tle`）：[github.com/bunko666-cloud/shanyang_portable](https://github.com/bunko666-cloud/shanyang_portable)（Release [v0.1.0](https://github.com/bunko666-cloud/shanyang_portable/releases/tag/v0.1.0)）
- Python 版（同一組 16 支函式，不依賴 PostgreSQL）：[github.com/bunko666-cloud/shanyang_python](https://github.com/bunko666-cloud/shanyang_python)（Release [v0.1.0](https://github.com/bunko666-cloud/shanyang_python/releases/tag/v0.1.0)）· [專文介紹](/posts/shanyang-python-tw-address-twd97-spatial/)
- 配套小說：[第九部：合歡線上的兩張地圖](/novel/shanyang-mountain-dispatch/)
- 台灣野生動物 PostgreSQL 擴充全系列總覽：[開源與作品](/projects/)
