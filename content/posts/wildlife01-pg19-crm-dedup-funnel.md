---
title: "台灣野生動物 × PG 19 跨擴充實戰（一）：同一家客戶被建了兩次檔，成交的漏斗就消失了——CRM 主檔歸戶 × windowFunnel"
date: 2026-12-18T11:08:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "guimeiyu", "meihualu", "chuanshanjia", "CRM", "主檔清洗", "windowFunnel", "台灣野生動物擴充系列", "跨擴充實戰"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/wildlife-hero.png"
  alt: "台灣野生動物 × PG 19 跨擴充實戰系列：7 隻 Rust（pgrx）擴充套件與 4 套真實業務情境"
---

業務主管在週會上皺著眉頭：「台積電這條線，上個月明明有下單，為什麼漏斗報表上顯示他們停在報價？」

資料庫裡一查，答案很尷尬：官網自己註冊的是「臺灣積體電路製造股份有限公司」，業務後來又手動建了一筆「　台灣積體電路製造(股)公司　」。同一家公司、同一個統一編號，卻是兩個 `lead_id`。瀏覽和報價記在第一筆，下單記在第二筆。分開看，第一筆只走到「報價」，第二筆連「瀏覽」都沒有，於是兩筆都不是完整成交。

這種問題不是漏斗演算法的錯，而是**客戶主檔沒有先歸戶**。這一篇是「台灣野生動物 × PG 19 跨擴充實戰」系列的第一篇：把三隻台灣野生動物擴充串成一條管線，先把重複的客戶合併，再算真正的轉換漏斗。

## 系列介紹：7 隻台灣野生動物，4 套真實業務情境

過去幾週，我們陸續發布了 7 個以台灣原生動物命名的 PostgreSQL 19 Rust（`pgrx`）擴充套件，每一隻負責一種資料分析能力：

| 擴充 | 版本 | 負責的能力 | 系列文章 |
|---|---|---|---|
| 雲豹 `yunbao` | 0.4.0 | 時間序列、狀態與補值 | [雲豹（一）](/posts/yunbao01-pg19-smart-meter-tou/) |
| 石虎 `shihu` | 0.1.0 | 陣列統計（中位數、MAD、平均） | [石虎（一）](/posts/shihu01-pg19-zero-unnest-array-stats/) |
| 台灣黑熊 `heixiong` | 0.1.0 | 雙變數統計、相關、回歸、異常偵測 | [黑熊（一）](/posts/heixiong01-pg19-bivariate-array-stats/) |
| 穿山甲 `chuanshanjia` | 0.1.0 | JSONB 深度處理、Diff、陣列彙總 | [穿山甲（一）](/posts/chuanshanjia01-pg19-jsonb-deep-processing/) |
| 台灣藍鵲 `lanque` | 0.1.0 | 台灣行事曆、SLA 工作時間、區間代數 | [藍鵲（一）](/posts/lanque01-pg19-business-calendar-sla-overview/) |
| 台灣梅花鹿 `meihualu` | 0.1.0 | 漏斗、Session 切分、路徑 | [梅花鹿（一）](/posts/meihualu01-pg19-windowfunnel-session-path-overview/) |
| 櫻花鉤吻鮭 `guimeiyu` | 0.1.0 | CJK 模糊比對、台灣主檔正規化與去重 | [櫻花鉤吻鮭（一）](/posts/guimeiyu01-pg19-cjk-fuzzy-architecture/) |

單一擴充各自解決一個問題；但真實的業務報表，幾乎都需要好幾種能力接力。這個系列用 4 套情境示範它們怎麼合作：

1. **（本篇）電商／CRM**：主檔歸戶後再算轉換漏斗
2. [**B2B 客服**](/posts/wildlife02-pg19-b2b-sla-audit/)：廠商 SLA 履約稽核與工時回歸
3. [**智慧工廠**](/posts/wildlife03-pg19-smart-factory-maintenance/)：感測時序異常與台灣工作日保養排程
4. [**SaaS**](/posts/wildlife04-pg19-saas-config-session/)：JSONB 設定變更追蹤與 Session 分析

## 白話版：三隻動物，三個步驟

把這條管線想成一條資料清洗生產線：

1. **穿山甲 `chuanshanjia`** 從每筆 lead 的 JSONB 訂單明細裡，把各品項金額加總起來。
2. **櫻花鉤吻鮭 `guimeiyu`** 把公司名稱和地址正規化：「臺」變「台」、去掉全形空白、拿掉「股份有限公司」或「(股)公司」這類後綴、中文數字門牌改成阿拉伯數字。接著用 Union-Find 分群，把正規化後相同或高度相似的名稱歸成同一個客戶群。它也順便檢查統一編號是否合法。
3. **台灣梅花鹿 `meihualu`** 用 `windowFunnel` 計算每個客戶在一天（86,400 秒）內依序走完「瀏覽 → 報價 → 下單」的第幾步。

關鍵在順序：**先歸戶，再算漏斗**。歸戶之前以 `lead_id` 當客戶，歸戶之後以客戶群 `cluster_id` 當客戶。

### 實測看到什麼

用 4 筆 lead、6 筆事件的小資料集實測：

- 正規化後，兩筆台積電 lead 的公司名稱都變成「台灣積體電路製造」，地址也都變成「台北市信義區松仁路3段12號5樓-3」，被分到同一個群組。
- **歸戶前**：台積電的兩筆 lead，漏斗分別停在第 **2** 步和第 **0** 步。
- **歸戶後**：合併起來的事件路徑是 `visit → quote → order`，走到第 **3** 步，合併訂單金額 **35,500**（20,500 + 15,000）。
- 聯發科技那筆的統一編號 `12345678` 檢核結果為不合法，可以當成資料品質旗標，提醒人工確認。

換句話說，只因為重複建檔，一個已經成交的客戶在報表上變成兩個「沒成交」的客戶。

## 硬核驗證：環境、SQL 與完整輸出

### 驗證環境

- **Rocky Linux release 10.3 (Red Quartz)，aarch64（ARM64）** 測試 VM，8 核心
- PostgreSQL 19.0
- rustc／cargo 1.100.1、cargo-pgrx 0.19.5、pgrx 0.19.5
- 7 隻擴充全部編譯 **0 warnings**；4 套跨擴充情境全部 **0 errors**

本系列只做**功能驗證**，沒有做效能測試，因此文中不會出現任何速度數字。資料集刻意做得很小，方便逐列核對。

```sql
SELECT extname, extversion, extnamespace::regnamespace AS schema
FROM pg_extension ORDER BY extname;
--  chuanshanjia | 0.1.0 | public
--  guimeiyu     | 0.1.0 | public
--  heixiong     | 0.1.0 | public
--  lanque       | 0.1.0 | public
--  meihualu     | 0.1.0 | public
--  shihu        | 0.1.0 | public
--  yunbao       | 0.4.0 | yunbao
```

### 準備資料

每支 SQL 腳本開頭都先設定 `statement_timeout` 與 `temp_file_limit`，避免查詢失控。

```sql
SET statement_timeout = '30s';
SET temp_file_limit = '512MB';

DROP SCHEMA IF EXISTS sc01_crm CASCADE;
CREATE SCHEMA sc01_crm;
SET search_path = sc01_crm, public;

CREATE TABLE raw_leads (
    lead_id    int PRIMARY KEY,
    raw_name   text NOT NULL,
    raw_addr   text NOT NULL,
    tax_id     text NOT NULL,
    payload    jsonb NOT NULL
);

INSERT INTO raw_leads VALUES
(1, '臺灣積體電路製造股份有限公司', '臺北市信義區松仁路三段十二號五樓之三', '22099131',
 '{"items":[{"sku":"A1","amount":12000},{"sku":"A2","amount":8500}],"channel":"web"}'),
(2, '　台灣積體電路製造(股)公司　', '台北市信義區松仁路3段12號5樓-3', '22099131',
 '{"items":[{"sku":"A3","amount":15000}],"channel":"sales"}'),
(3, '鴻海精密工業股份有限公司', '新北市土城區自由街二號', '04541302',
 '{"items":[{"sku":"B1","amount":9000}],"channel":"web"}'),
(4, '聯發科技（股）公司', '新竹市東區篤行一路一號', '12345678',
 '{"items":[{"sku":"C1","amount":22000}],"channel":"partner"}');

CREATE TABLE raw_events (
    lead_id int NOT NULL,
    ts      timestamptz NOT NULL,
    ev      text NOT NULL
);

INSERT INTO raw_events VALUES
(1, '2026-12-10 09:00:00+08', 'visit'),
(1, '2026-12-10 09:12:00+08', 'quote'),
(2, '2026-12-10 10:05:00+08', 'order'),  -- 同一家客戶用重複建檔的 lead_id=2 下單
(3, '2026-12-10 11:00:00+08', 'visit'),
(3, '2026-12-10 11:20:00+08', 'quote'),
(4, '2026-12-10 14:00:00+08', 'visit');
```

### 步驟 1：JSON 金額抽取、統編檢核與正規化

```sql
CREATE VIEW v_cleaned AS
SELECT
    lead_id,
    raw_name,
    guimeiyu_normalize_tw_company(raw_name) AS norm_company,
    guimeiyu_normalize_tw_address(raw_addr) AS norm_addr,
    tax_id,
    guimeiyu_tw_tax_id_valid(tax_id)        AS tax_ok,
    csj_array_sum(payload -> 'items', 'amount') AS order_total
FROM raw_leads;

SELECT lead_id, raw_name, norm_company, norm_addr, tax_id, tax_ok, order_total
FROM v_cleaned ORDER BY lead_id;
```

```text
 lead_id |           raw_name           |   norm_company   |           norm_addr            |  tax_id  | tax_ok | order_total
---------+------------------------------+------------------+--------------------------------+----------+--------+-------------
       1 | 臺灣積體電路製造股份有限公司 | 台灣積體電路製造 | 台北市信義區松仁路3段12號5樓-3 | 22099131 | t      |       20500
       2 | 　台灣積體電路製造(股)公司　 | 台灣積體電路製造 | 台北市信義區松仁路3段12號5樓-3 | 22099131 | t      |       15000
       3 | 鴻海精密工業股份有限公司     | 鴻海精密工業     | 新北市土城區自由街2號          | 04541302 | t      |        9000
       4 | 聯發科技（股）公司           | 聯發科技         | 新竹市東區篤行一路1號          | 12345678 | f      |       22000
(4 rows)
```

### 步驟 2：Union-Find 歸戶

`guimeiyu_dedup_clusters` 吃一整個文字陣列，回傳同樣長度的群組編號陣列。用 `unnest(ids, cids)` 同時展開兩個陣列，就能把群組編號接回每一筆 lead。

```sql
CREATE VIEW v_clustered AS
SELECT c.*, u.cluster_id
FROM (
    SELECT array_agg(lead_id ORDER BY lead_id) AS ids,
           guimeiyu_dedup_clusters(array_agg(norm_company ORDER BY lead_id), 0.85) AS cids
    FROM v_cleaned
) g
CROSS JOIN LATERAL unnest(g.ids, g.cids) AS u(lead_id, cluster_id)
JOIN v_cleaned c USING (lead_id);

SELECT lead_id, norm_company, cluster_id FROM v_clustered ORDER BY lead_id;
```

```text
 lead_id |   norm_company   | cluster_id
---------+------------------+------------
       1 | 台灣積體電路製造 |          1
       2 | 台灣積體電路製造 |          1
       3 | 鴻海精密工業     |          2
       4 | 聯發科技         |          3
(4 rows)
```

### 步驟 3：歸戶前後的漏斗比較

```sql
-- 歸戶前：每個 lead_id 各自算
SELECT
    l.lead_id,
    l.norm_company,
    meihualu_window_funnel(86400, array_agg(e.ts ORDER BY e.ts), array_agg(e.ev ORDER BY e.ts),
                           ARRAY['visit','quote','order']) AS funnel_stage
FROM v_cleaned l
JOIN raw_events e USING (lead_id)
GROUP BY l.lead_id, l.norm_company
ORDER BY l.lead_id;
```

```text
 lead_id |   norm_company   | funnel_stage
---------+------------------+--------------
       1 | 台灣積體電路製造 |            2
       2 | 台灣積體電路製造 |            0
       3 | 鴻海精密工業     |            2
       4 | 聯發科技         |            1
(4 rows)
```

`lead_id = 2` 只有一筆 `order` 事件，沒有 `visit` 作為起點，所以漏斗是 0。

歸戶後，**金額和事件要分開彙總**：

```sql
WITH acct_amount AS (
    SELECT cluster_id,
           min(norm_company) AS canonical_company,
           sum(order_total)  AS total_amount,
           bool_and(tax_ok)  AS all_tax_valid,
           count(*)          AS lead_rows
    FROM v_clustered
    GROUP BY cluster_id
),
acct_events AS (
    SELECT cl.cluster_id,
           array_agg(e.ts ORDER BY e.ts) AS ts_arr,
           array_agg(e.ev ORDER BY e.ts) AS ev_arr
    FROM v_clustered cl
    JOIN raw_events e USING (lead_id)
    GROUP BY cl.cluster_id
)
SELECT
    a.cluster_id,
    a.canonical_company,
    a.lead_rows,
    a.all_tax_valid,
    a.total_amount,
    ev.ev_arr AS merged_event_path,
    meihualu_window_funnel(86400, ev.ts_arr, ev.ev_arr, ARRAY['visit','quote','order']) AS funnel_stage
FROM acct_amount a
JOIN acct_events ev USING (cluster_id)
ORDER BY a.cluster_id;
```

```text
 cluster_id | canonical_company | lead_rows | all_tax_valid | total_amount |  merged_event_path  | funnel_stage
------------+-------------------+-----------+---------------+--------------+---------------------+--------------
          1 | 台灣積體電路製造  |         2 | t             |        35500 | {visit,quote,order} |            3
          2 | 鴻海精密工業      |         1 | t             |         9000 | {visit,quote}       |            2
          3 | 聯發科技          |         1 | f             |        22000 | {visit}             |            1
(3 rows)
```

## 踩坑紀錄：這次實測修正了什麼

**1. `meihualu_window_funnel` 的第一個參數是時間窗。** 最初的草稿把參數寫成 `(ts, events, steps, 86400, 0)`，執行時直接報錯：

```text
ERROR:  function meihualu_window_funnel(timestamp with time zone[], text[], text[], integer, integer) does not exist
```

實測記錄的簽章是：

```text
meihualu_window_funnel(window_secs double precision, ts timestamp with time zone[],
                       events text[], steps text[], mode text DEFAULT 'default') -> integer
```

正確寫法是 `meihualu_window_funnel(86400, ts_arr, ev_arr, ARRAY['visit','quote','order'])`。

**2. JOIN 放大（fan-out）會讓金額重複加總。** 如果先把 lead 和事件 JOIN 起來，再 `sum(order_total)`，一筆 lead 有幾個事件，金額就會被算幾次。正確做法是像上面那樣，在 lead 層先把金額彙總成 `acct_amount`，事件另外彙總成 `acct_events`，最後才用 `cluster_id` 接起來。

**3. `psql` 的 `~/.psqlrc` 可能悄悄復原 `CREATE EXTENSION`。** 如果 `~/.psqlrc` 裡關掉了自動提交（`AUTOCOMMIT`），你在 `psql` 裡執行的 `CREATE EXTENSION` 看起來成功，離開時卻會被整批復原，下一個連線就找不到函式。用 `psql -X` 啟動可以略過 `~/.psqlrc`，排除這個干擾。

## 小結

- 漏斗算不準，常常不是漏斗的問題，而是客戶主檔沒有歸戶。
- `guimeiyu` 負責把「同一家公司的不同寫法」收斂成同一個群組，`meihualu` 再以群組為單位算漏斗。
- 金額與事件分開彙總，避開 JOIN 放大。

延伸閱讀：[櫻花鉤吻鮭（三）台灣公司與地址正規化](/posts/guimeiyu03-pg19-tw-company-address-normalization/)、[櫻花鉤吻鮭（五）批次配對與去重分群](/posts/guimeiyu05-pg19-batch-matching-dedup-clusters/)、[梅花鹿（二）windowFunnel 四種模式](/posts/meihualu02-pg19-windowfunnel-and-retention/)。

下一篇：[B2B 客服工單的 SLA 稽核——跨春節的工單，只扣週末和套用台灣行事曆差了多少？](/posts/wildlife02-pg19-b2b-sla-audit/)
