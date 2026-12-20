---
title: "台灣獼猴 mihou 與可攜版 mihou_portable 0.1.0：URL／UTM 行銷歸因、台灣與國際網域及 User-Agent 解析、Snowflake／ULID／UUIDv7 識別碼解碼"
date: 2026-12-20T08:10:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "mihou", "台灣獼猴", "mihou_portable", "URL解析", "UTM歸因", "Public Suffix", "User-Agent", "Snowflake", "ULID", "UUIDv7", "PL/pgSQL", "pg_tle", "Rust", "pgrx", "台灣原生動物擴充系列"]
description: "台灣野生動物 PostgreSQL 擴充家族第 13 號成員台灣獼猴 mihou 0.1.0（Rust / pgrx 0.19.5）與純 SQL / PL/pgSQL 可攜版 mihou_portable 0.1.0 成對發布。全數 16 支 IMMUTABLE STRICT PARALLEL SAFE 純函式可直接進入 CHECK 約束、GENERATED ALWAYS AS (...) STORED 與 Expression Index，涵蓋 URL 拆解與正規化、查詢參數與 UTM／點擊識別碼解析、10 類行銷管道與 Referrer 歸因、台灣與國際多層網域 Public Suffix 解析、User-Agent 裝置與爬蟲偵測，以及 Snowflake／ULID／UUIDv7 時間戳解碼；通過 PG 19.0 + pg_tle 1.5.3 真三路 Test Oracle 1,616 × 3 = 4,848 次 100% 位元一致驗證與 PG 14–19 全矩陣 18 種組合 CI 測試。"
cover:
  image: "/images/mihou-hero.jpg"
  alt: "台灣獼猴 mihou 與可攜版 mihou_portable：PostgreSQL URL／UTM 行銷歸因、網域與 User-Agent 解析、Snowflake／ULID／UUIDv7 識別碼解碼"
---

![台灣獼猴 mihou Logo](/images/mihou-logo.jpg)

在電商流量分析、廣告歸因報表、反爬蟲風控與分散式事件流（Clickstream / Audit Log）系統中，資料表裡最常堆積大量「半結構化字串與時間排序識別碼」：帶著大小寫混雜與重複查詢參數的原始落地頁 URL、五花八門的 `utm_source`／`utm_medium` 與 `gclid`／`fbclid`、台灣常見的 `.com.tw`／`.gov.tw`／`.edu.tw` 多層網域、夾雜 LINE 內建瀏覽器與 AI 爬蟲（如 GPTBot）的 User-Agent，以及同時混用 Snowflake、ULID 與 RFC 9562 UUIDv7 的事件主鍵。

過去團隊往往得把數千萬筆事件從 PostgreSQL 序列化搬運到應用層或 ETL Worker，用 Python／Node.js／Go 逐筆拆解後再批次寫回資料庫；只要行銷管道分類規則調整或需要補算某段時間的 Referrer 歸因，就得重跑整條管線。

今天我們正式成對發布台灣野生動物 PostgreSQL 擴充家族第 13 號成員——**台灣獼猴（`mihou 0.1.0`，*Macaca cyclopis*）**原生 Rust / `pgrx 0.19.5` 擴充套件，以及 100% API 相容、0 個非 `pg_catalog` 依賴的純 SQL / PL/pgSQL + `pg_tle` 可攜版 **`mihou_portable 0.1.0`**。

## 核心哲學：以純函式讓運算在 PostgreSQL 記憶體內貼近資料執行

台灣野生動物擴充系列始終貫徹同一個工程核心：**用函數式純函式觀念，讓資料解析與歸因運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把大量資料序列化傳出去給應用層算完再搬回來。**

`mihou` 與 `mihou_portable` 全數 **16 支公開函式**在系統目錄 `pg_proc` 中皆嚴格標記為 `IMMUTABLE`、`PARALLEL SAFE` 與 `STRICT`：

- **直接進入資料表結構**：可直接作為 `CHECK` 約束、`GENERATED ALWAYS AS (...) STORED` 衍生欄位與 Expression Index 的運算式，資料寫入瞬間即完成正規化 URL、台灣網域判定、裝置分類與識別碼型別標記。
- **完整支援平行查詢（Parallel Query）**：對數千萬筆歷史點擊紀錄執行即時 UTM 管道聚合或爬蟲過濾時，PostgreSQL 規劃器可安心派發 Parallel Worker 平行掃描。
- **確定性錯誤契約**：非法 URL、網域或 ULID／UUIDv7 輸入會回傳結構化 `valid: false` 與 `reason` 以便整批掃描不中斷；涉及非法數值參數（如 Snowflake 負值 `id` 或負值 `epoch_ms`）則統一拋出標準 `SQLSTATE '22023'`（`invalid_parameter_value`）。

## 16 支公開函式架構總覽

### A. URL 解析、正規化與 UTM 行銷歸因（6 支）

| 函式簽章 | 回傳型別 | 說明 |
|---|---|---|
| `mihou_url_parse(url text)` | `jsonb` | 拆解 URL 之 `scheme`、`userinfo`、`host`、`port`、`path`、`query`、`fragment`（支援 IPv6 literal；非法輸入回傳 `valid: false` 與 `reason`） |
| `mihou_url_normalize(url text)` | `text` | URL 正規化：小寫化、移除預設埠（`http:80`、`https:443`、`ws:80`、`wss:443`、`ftp:21`）、解析 `.`／`..`、查詢參數排序、移除 fragment（非法回傳 `NULL`） |
| `mihou_query_params(url text)` | `jsonb` | 解析完整 URL 或查詢字串，支援 UTF-8 解碼、`+` 轉空白、重複鍵轉有序陣列，並安全保留無效 `%00`／`%FF` 序列 |
| `mihou_utm_parse(url text)` | `jsonb` | 萃取 `utm_source`／`medium`／`campaign`／`term`／`content`／`id` 與點擊識別碼（`gclid`、`fbclid` 等），鍵名不分大小寫且首值優先 |
| `mihou_utm_source_group(source text, medium text)` | `text` | 歸類至 10 大行銷管道：`direct`、`organic_search`、`paid_search`、`paid_social`、`organic_social`、`email`、`affiliate`、`display`、`referral`、`other` |
| `mihou_referrer_classify(referrer text, landing_url text)` | `jsonb` | 比對來源網址與落地頁之可註冊網域，判定 `internal`／`external`／`direct`／`invalid` 與推論行銷管道 |

### B. 網域與 User-Agent 解析（5 支）

| 函式簽章 | 回傳型別 | 說明 |
|---|---|---|
| `mihou_domain_parse(host text)` | `jsonb` | 解析主機名稱之 `public_suffix`、`registrable_domain`、`subdomain` 與 `is_ip`（內建台灣 `.com.tw`／`.org.tw`／`.gov.tw`／`.edu.tw`／`.net.tw`／`.idv.tw` 與國際 `.co.uk`／`.com.au`／`.co.jp`／`github.io` 等多層尾碼） |
| `mihou_domain_is_tw(host text)` | `boolean` | 判定主機名稱是否為合法 `.tw` 網域（精準排除 `tw.example.com`、IP 位址與非法主機名） |
| `mihou_ua_parse(ua text)` | `jsonb` | 解析瀏覽器、版本、作業系統、裝置類型與爬蟲旗標（涵蓋 Chrome、Edge、Firefox、Safari、LINE 內建瀏覽器、iOS／iPadOS／Android） |
| `mihou_ua_is_bot(ua text)` | `boolean` | 偵測搜尋引擎爬蟲、AI 爬蟲（如 Googlebot、GPTBot）與 CLI／程式庫工具（如 `curl`、`python-requests`） |
| `mihou_ua_device_type(ua text)` | `text` | 判定裝置類型：`desktop`、`mobile`、`tablet`、`bot` 或 `other` |

### C. 分散式識別碼解碼（5 支）

| 函式簽章 | 回傳型別 | 說明 |
|---|---|---|
| `mihou_snowflake_decode(id bigint, epoch_ms bigint DEFAULT 1288834974657)` | `jsonb` | 解碼 64-bit Snowflake ID 之 `timestamp_ms`、UTC `timestamp`、`datacenter_id`、`worker_id`、`machine_id` 與 `sequence`（支援自訂 `epoch_ms`） |
| `mihou_ulid_decode(ulid text)` | `jsonb` | 解碼 26 碼 Crockford Base32 ULID（不分大小寫）之 48-bit 毫秒時間戳、UTC 時間與 80-bit `randomness_hex` |
| `mihou_uuid_version(id uuid)` | `integer` | 取得 UUID 版本號 |
| `mihou_uuidv7_decode(id uuid)` | `jsonb` | 解碼 RFC 9562 UUIDv7 之 48-bit 毫秒時間戳、UTC 時間與亂數區段（非 v7 回傳 `valid: false` 與 `reason: "not_version_7"`） |
| `mihou_id_type(val text)` | `text` | 以確定性優先序自動辨識 5 類識別碼：`uuidv7`、`uuid`、`ulid`、`snowflake`、`unknown` |

## PostgreSQL 19.0 實戰查詢範例

以下範例均於 `PostgreSQL 19.0 (Debian 19.0-2.pgdg13+1)`（`x86_64-pc-linux-gnu`）實測驗證通過：

### 1. URL 正規化、UTF-8 查詢參數與 UTM／Referrer 歸因

```sql
-- URL 正規化：小寫化、移除預設埠 :443、消除 .. 與 .、排序查詢參數並移除 #frag
SELECT mihou_url_normalize('HTTPS://Example.COM.TW.:443/a/b/../c/./%7e?z=9&a=2&a=1#frag');
-- => 'https://example.com.tw/a/c/~?a=1&a=2&z=9'

-- UTM 與點擊識別碼萃取（不分大小寫，重複鍵採首值優先）
SELECT mihou_utm_parse(
    'https://shop.example.com.tw/p?UTM_SOURCE=Google&utm_medium=cpc&utm_campaign=spring_2026&gclid=GCL123&fbclid=FB999'
);
-- utm_source = 'Google', utm_medium = 'cpc', utm_campaign = 'spring_2026', gclid = 'GCL123', fbclid = 'FB999'

-- 10 類行銷管道與站內／站外 Referrer 判定
SELECT
    mihou_utm_source_group('google', 'cpc') AS paid_ch,
    mihou_utm_source_group('dcard', 'social') AS tw_social,
    mihou_referrer_classify('https://www.google.com.tw/search?q=mihou', 'https://shop.example.com.tw/p/1')->>'channel_group' AS ref_ch,
    mihou_referrer_classify('https://blog.example.com.tw/article', 'https://shop.example.com.tw/buy')->>'relation' AS sibling_rel;
-- paid_ch = 'paid_search', tw_social = 'organic_social', ref_ch = 'organic_search', sibling_rel = 'internal'
```

### 2. 台灣多層網域與 User-Agent 裝置／爬蟲解析

```sql
-- 台灣 .com.tw / .edu.tw / .gov.tw 與國際 .co.uk 多層 Public Suffix 解析
SELECT
    mihou_domain_parse('csie.ntu.edu.tw')->>'registrable_domain' AS ntu_reg,
    mihou_domain_parse('a.b.bbc.co.uk.')->>'public_suffix' AS uk_psl,
    mihou_domain_is_tw('shop.example.com.tw') AS is_tw_shop,
    mihou_domain_is_tw('tw.example.com') AS is_tw_fake;
-- ntu_reg = 'ntu.edu.tw', uk_psl = 'co.uk', is_tw_shop = true, is_tw_fake = false

-- User-Agent 裝置分類與爬蟲偵測（支援 LINE 內建瀏覽器與 AI 爬蟲）
SELECT
    mihou_ua_parse('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36')->>'browser' AS browser,
    mihou_ua_device_type('Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/130.0.0.0 Mobile Safari/537.36 Line/14.18.0') AS line_dev,
    mihou_ua_is_bot('Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; GPTBot/1.2)') AS gpt_bot,
    mihou_ua_device_type('curl/8.5.0') AS curl_dev;
-- browser = 'Chrome', line_dev = 'mobile', gpt_bot = true, curl_dev = 'bot'
```

### 3. Snowflake、ULID 與 RFC 9562 UUIDv7 即時解碼

```sql
-- Snowflake（預設 Twitter epoch 1288834974657，亦可傳入自訂 epoch_ms）
SELECT mihou_snowflake_decode(4194717738);
-- timestamp = '2010-11-04T01:42:55.657Z', datacenter_id = 3, worker_id = 5, machine_id = 101, sequence = 42

-- ULID（Crockford Base32，自動去除前後空白並轉大寫）
SELECT mihou_ulid_decode('  01arz3ndektsv4rrffq69g5fav  ');
-- normalized = '01ARZ3NDEKTSV4RRFFQ69G5FAV', timestamp = '2016-07-30T23:54:10.259Z', randomness_hex = 'd6764c61efb99302bd5b'

-- RFC 9562 UUIDv7 與自動型別辨識
SELECT
    mihou_uuidv7_decode('017f22e2-79b0-7cc3-98c4-dc0c0c07398f'::uuid)->>'timestamp' AS v7_ts,
    mihou_id_type('017f22e2-79b0-7cc3-98c4-dc0c0c07398f') AS kind_v7,
    mihou_id_type('01ARZ3NDEKTSV4RRFFQ69G5FAV') AS kind_ulid,
    mihou_id_type('175928847299117063') AS kind_sf;
-- v7_ts = '2022-02-22T19:22:22.000Z', kind_v7 = 'uuidv7', kind_ulid = 'ulid', kind_sf = 'snowflake'
```

### 4. DDL 整合實戰：`CHECK` + `GENERATED STORED` + Expression Index

```sql
CREATE EXTENSION mihou;

CREATE TABLE mihou_events (
    event_id        text NOT NULL CHECK (mihou_id_type(event_id) IN ('uuidv7', 'ulid', 'snowflake')),
    raw_url         text NOT NULL,
    host            text NOT NULL,
    user_agent      text NOT NULL,
    utm_source      text NOT NULL,
    utm_medium      text NOT NULL,
    id_kind         text GENERATED ALWAYS AS (mihou_id_type(event_id)) STORED,
    norm_url        text GENERATED ALWAYS AS (mihou_url_normalize(raw_url)) STORED,
    is_tw_domain    boolean GENERATED ALWAYS AS (mihou_domain_is_tw(host)) STORED,
    device_type     text GENERATED ALWAYS AS (mihou_ua_device_type(user_agent)) STORED
);

CREATE INDEX idx_mihou_events_norm_url ON mihou_events (mihou_url_normalize(raw_url));
CREATE INDEX idx_mihou_events_channel  ON mihou_events (mihou_utm_source_group(utm_source, utm_medium));
CREATE INDEX idx_mihou_events_bot      ON mihou_events (mihou_ua_is_bot(user_agent));
CREATE INDEX idx_mihou_events_id_kind  ON mihou_events (mihou_id_type(event_id));
```

資料寫入 `mihou_events` 的當下，資料庫即自動產出 `id_kind`、`norm_url`、`is_tw_domain` 與 `device_type` 並維護 Expression Index；無效主機名或非法識別碼亦能直接由 `CHECK` 約束在寫入層攔截。

## PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 驗證（1,616 × 3 = 4,848 次 0 誤差）

為了確保原生 Rust 擴充與純 SQL / PL/pgSQL 可攜版在每一組邊界輸入、錯誤碼與目錄屬性上毫無分歧，我們在同一顆 `PostgreSQL 19.0 (Debian 19.0-2.pgdg13+1)`（`x86_64`，載入 `shared_preload_libraries = pg_tle`）實例上，將 **1,616 組測試向量**同時送入三套獨立安裝實作比對（總計 **4,848 次求值**）：

- **Way 1**：原生 Rust / `pgrx 0.19.5` 擴充（`mihou 0.1.0`）
- **Way 2**：純 PL/pgSQL standalone 安裝（`sql/mihou_portable--0.1.0.sql`，0 個非 `pg_catalog` 依賴）
- **Way 3**：`pg_tle 1.5.3` 託管擴充安裝（`sql/mihou_portable_pgtle.sql`）

| 檢核類別 | 向量數 | 三路求值總次數 | 驗證結果 |
|---|---:|---:|---|
| Group A：URL 解析、正規化與 UTM／Referrer 歸因（6 支） | 610 | 1,830 | **100% 位元一致（0 差異）** |
| Group B：網域與 User-Agent 解析（5 支） | 310 | 930 | **100% 位元一致（0 差異）** |
| Group C：Snowflake／ULID／UUIDv7 識別碼解碼（5 支） | 165 | 495 | **100% 位元一致（0 差異）** |
| 確定性程序掃描（Deterministic Procedural Sweep） | 500 | 1,500 | **100% 位元一致（0 差異）** |
| `SQLSTATE '22023'` 錯誤碼一致性 | 7 | 21 | **7 / 7 一致** |
| `STRICT` NULL 傳播一致性（全 16 函式／19 呼叫） | 19 | 57 | **19 / 19 一致** |
| `CHECK` + `GENERATED ALWAYS AS (...) STORED` + Expression Index | 2 | 6 | **2 / 2 一致** |
| `pg_proc` 目錄屬性（`IMMUTABLE` / `PARALLEL SAFE` / `STRICT`） | 3 | 9 | **16/16 × 3 schema 一致** |
| **合計** | **1,616** | **4,848** | **1,616 / 1,616 通過，0 失敗** |

此外，`mihou_portable 0.1.0` 在 GitHub Actions 上涵蓋 **PostgreSQL 14、15、16、17、18、19 × 3 種安裝模式（Plain SQL、檔案系統 `CREATE EXTENSION`、`pg_tle 1.5.3`）= 18 種組合**全數綠燈通過；原生 `mihou 0.1.0` 亦通過 Rust 單元測試（9/9）與 PG 19.0 整合驗證（32 組核心斷言 + Group E 4 組 DDL 整合）。

## 專案與發版連結

- **原生 Rust / pgrx 擴充**：[bunko666-cloud/mihou](https://github.com/bunko666-cloud/mihou) · [Release `v0.1.0`](https://github.com/bunko666-cloud/mihou/releases/tag/v0.1.0)
- **純 SQL / PL/pgSQL + `pg_tle` 可攜版**：[bunko666-cloud/mihou_portable](https://github.com/bunko666-cloud/mihou_portable) · [Release `v0.1.0`](https://github.com/bunko666-cloud/mihou_portable/releases/tag/v0.1.0)
- **開源與作品總覽**：[台灣野生動物 PostgreSQL 擴充家族（第 1 至 13 號成員）](/projects/)
