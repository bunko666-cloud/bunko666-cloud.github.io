---
title: "台灣野生動物 × PG 19 跨擴充實戰（二）：跨春節的工單，SLA 是 2,700 分鐘還是 300 分鐘？B2B 廠商履約稽核與工時回歸"
date: 2026-12-18T11:09:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "lanque", "guimeiyu", "heixiong", "SLA", "台灣行事曆", "線性回歸", "台灣野生動物擴充系列", "跨擴充實戰"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/wildlife-hero.png"
  alt: "台灣野生動物 × PG 19 跨擴充實戰系列：7 隻 Rust（pgrx）擴充套件與 4 套真實業務情境"
---

二月底，採購和廠商對帳時吵了起來。一張 2 月 13 日下午開出、2 月 23 日上午才結案的工單，系統算出廠商花了 2,700 分鐘的工作時間，遠遠超過合約 SLA。廠商的窗口回了一句：「那段時間是過年啊。」

他說得沒錯。2026 年農曆春節連假就落在這段期間。如果 SLA 只扣掉週六、週日，卻把春節假期都算成工作時間，廠商當然會被冤枉。反過來，如果合約寫的是「日曆天」，數字又不一樣。

這是「台灣野生動物 × PG 19 跨擴充實戰」系列的第二篇。我們把三隻擴充接起來：先統一廠商名稱，再用台灣行事曆計算 SLA 工作分鐘，最後看工單複雜度和處理工時之間的關係。上一篇在[這裡](/posts/wildlife01-pg19-crm-dedup-funnel/)。

## 白話版：對帳前要先做對三件事

1. **廠商名稱要先統一（櫻花鉤吻鮭 `guimeiyu`）。** 「台灣積體電路製造股份有限公司」和「臺灣積體電路製造(股)公司」是同一家；「中華電信股份有限公司」和「中華電信公司」也是。名稱不統一，依廠商彙總的工時就會被拆散。順便用 `guimeiyu_tw_tax_id_valid` 檢查統一編號。
2. **SLA 要用對的行事曆（台灣藍鵲 `lanque`）。** `lanque_sla_minutes` 計算兩個時間點之間落在上班時間內的分鐘數，預設上班 09:00–18:00、午休 12:00–13:00。但它的 `holidays` 參數**預設是空陣列**，也就是只排除週末。要套用台灣國定假日，必須明確傳入 `lanque_tw_holidays(2026)`，補班日則傳 `lanque_tw_makeup_days(2026)`。等待客戶回覆的暫停時段，用 `lanque_range_merge` 合併後換算成分鐘扣除。
3. **複雜度和工時的關係（台灣黑熊 `heixiong`）。** 用相關係數和最小平方法（OLS）回歸，看工單越複雜，淨工作分鐘是否越長。

### 實測看到什麼

4 張工單的小資料集：

- 跨春節的第 1 張工單，從開單到結案共 14,160 個日曆分鐘。只扣週末時是 **2,700** 個工作分鐘；套用台灣行事曆後只剩 **300** 個工作分鐘。
- 其他 3 張工單沒有跨國定假日，兩種算法結果相同。
- 依正規化後的廠商彙總：中華電信 2 張、淨工作 1,680 分鐘；台灣積體電路製造 2 張、淨工作 1,050 分鐘。
- 複雜度與淨工作分鐘的相關係數 r = 0.9963，R² = 0.9927。**注意：只有 4 張工單，這些統計數字只是示範計算流程，不能當作任何結論。**

## 硬核驗證：SQL 與完整輸出

驗證環境與[第一篇](/posts/wildlife01-pg19-crm-dedup-funnel/)相同：**Rocky Linux release 10.3 (Red Quartz)，aarch64（ARM64）** 測試 VM、PostgreSQL 19.0、rustc／cargo 1.100.1、cargo-pgrx 0.19.5、pgrx 0.19.5。只做功能驗證，沒有效能測試。

### 準備資料

```sql
SET statement_timeout = '30s';
SET temp_file_limit = '512MB';

DROP SCHEMA IF EXISTS sc02_sla CASCADE;
CREATE SCHEMA sc02_sla;
SET search_path = sc02_sla, public;

CREATE TABLE tickets (
    ticket_id      int PRIMARY KEY,
    vendor_name    text NOT NULL,
    vendor_tax_id  text NOT NULL,
    complexity     float8 NOT NULL,
    opened_at      timestamptz NOT NULL,
    closed_at      timestamptz NOT NULL,
    hold_ranges    tstzrange[] NOT NULL
);

INSERT INTO tickets VALUES
(1, '台灣積體電路製造股份有限公司', '22099131', 2.0,
 '2026-02-13 15:00:00+08', '2026-02-23 11:00:00+08',
 ARRAY[tstzrange('2026-02-23 09:30:00+08', '2026-02-23 10:00:00+08')]),
(2, '臺灣積體電路製造(股)公司', '22099131', 5.0,
 '2026-02-23 09:00:00+08', '2026-02-24 15:00:00+08',
 ARRAY[]::tstzrange[]),
(3, '中華電信股份有限公司', '96979933', 3.5,
 '2026-02-23 10:30:00+08', '2026-02-24 11:30:00+08',
 ARRAY[tstzrange('2026-02-23 14:00:00+08', '2026-02-23 15:00:00+08')]),
(4, '中華電信公司', '96979933', 7.0,
 '2026-02-24 09:00:00+08', '2026-02-26 14:00:00+08',
 ARRAY[]::tstzrange[]);
```

### 逐張工單稽核

同一張視圖裡同時算出「只扣週末」和「台灣行事曆」兩種 SLA，方便對照：

```sql
CREATE VIEW v_audited AS
SELECT
    ticket_id,
    vendor_name,
    guimeiyu_normalize_tw_company(vendor_name) AS vendor,
    vendor_tax_id,
    guimeiyu_tw_tax_id_valid(vendor_tax_id)    AS tax_valid,
    complexity,
    round((extract(epoch FROM closed_at - opened_at) / 60.0)::numeric) AS calendar_min,
    lanque_sla_minutes(opened_at, closed_at)   AS sla_min_weekend_only,
    lanque_sla_minutes(opened_at, closed_at,
                       holidays    => lanque_tw_holidays(2026),
                       makeup_days => lanque_tw_makeup_days(2026)) AS sla_min_tw_calendar,
    lanque_range_total_seconds(lanque_range_merge(hold_ranges)) / 60.0 AS hold_min
FROM tickets;

SELECT ticket_id, vendor_name, vendor, vendor_tax_id, tax_valid, complexity,
       calendar_min, sla_min_weekend_only, sla_min_tw_calendar, hold_min,
       greatest(0.0, sla_min_tw_calendar - hold_min) AS net_work_min
FROM v_audited ORDER BY ticket_id;
```

```text
 ticket_id |         vendor_name          |      vendor      | vendor_tax_id | tax_valid | complexity | calendar_min | sla_min_weekend_only | sla_min_tw_calendar | hold_min | net_work_min
-----------+------------------------------+------------------+---------------+-----------+------------+--------------+----------------------+---------------------+----------+--------------
         1 | 台灣積體電路製造股份有限公司 | 台灣積體電路製造 | 22099131      | t         |          2 |        14160 |                 2700 |                 300 |       30 |          270
         2 | 臺灣積體電路製造(股)公司     | 台灣積體電路製造 | 22099131      | t         |          5 |         1800 |                  780 |                 780 |        0 |          780
         3 | 中華電信股份有限公司         | 中華電信         | 96979933      | t         |        3.5 |         1500 |                  540 |                 540 |       60 |          480
         4 | 中華電信公司                 | 中華電信         | 96979933      | t         |          7 |         3180 |                 1200 |                1200 |        0 |         1200
(4 rows)
```

第 1 張工單扣掉 30 分鐘暫停時段後，淨工作時間是 270 分鐘。

### 廠商歸戶彙總

```sql
SELECT vendor, vendor_tax_id, bool_and(tax_valid) AS tax_valid, count(*) AS tickets,
       sum(greatest(0.0, sla_min_tw_calendar - hold_min)) AS net_work_min
FROM v_audited GROUP BY vendor, vendor_tax_id ORDER BY vendor;
```

```text
      vendor      | vendor_tax_id | tax_valid | tickets | net_work_min
------------------+---------------+-----------+---------+--------------
 中華電信         | 96979933      | t         |       2 |         1680
 台灣積體電路製造 | 22099131      | t         |       2 |         1050
(2 rows)
```

### 複雜度 vs 淨工作分鐘

```sql
WITH net_sla AS (
    SELECT ticket_id, complexity,
           greatest(0.0, sla_min_tw_calendar - hold_min) AS net_work_min
    FROM v_audited
    WHERE tax_valid
)
SELECT
    count(*) AS ticket_cnt,
    round(heixiong_corr(array_agg(complexity), array_agg(net_work_min))::numeric, 4)      AS pearson_r,
    round(heixiong_ols_slope(array_agg(net_work_min), array_agg(complexity))::numeric, 2) AS min_per_complexity,
    round(heixiong_ols_intercept(array_agg(net_work_min), array_agg(complexity))::numeric, 2) AS intercept_min,
    round(heixiong_ols_r2(array_agg(net_work_min), array_agg(complexity))::numeric, 4)    AS r2
FROM net_sla;
```

```text
 ticket_cnt | pearson_r | min_per_complexity | intercept_min |   r2
------------+-----------+--------------------+---------------+--------
          4 |    0.9963 |             188.22 |       -140.96 | 0.9927
(1 row)
```

再次提醒：4 個樣本的回歸只是示範，不能用來推論。

## 踩坑紀錄

**1. `lanque_sla_minutes` 預設不含國定假日。** 實測簽章如下，`holidays` 與 `makeup_days` 預設都是空陣列：

```text
lanque_sla_minutes(start_ts timestamptz, end_ts timestamptz,
    work_start time DEFAULT '09:00', work_end time DEFAULT '18:00',
    lunch_start time DEFAULT '12:00', lunch_end time DEFAULT '13:00',
    holidays date[] DEFAULT ARRAY[]::date[], makeup_days date[] DEFAULT ARRAY[]::date[],
    tz_name text DEFAULT 'Asia/Taipei') -> double precision
```

函式不會報錯，只是安靜地用「只扣週末」的行事曆計算。跨連假的工單就會像第 1 張一樣，從 300 分鐘變成 2,700 分鐘。

**2. `heixiong_ols_*` 的參數順序是 `(y, x)`，寫反也不會報錯。** 最初的草稿寫成 `heixiong_ols_slope(array_agg(complexity), array_agg(net_work_min))`，把 x 和 y 對調了，得到的結果是：

```text
 ticket_cnt | pearson_r | min_per_complexity |   r2
------------+-----------+--------------------+--------
          4 |   -0.5020 |               0.00 | 0.2520
```

斜率變成 0.00，R² 變成 0.2520。草稿同時用了只扣週末的 SLA，所以相關係數也不同。這類「不報錯、只給錯答案」的問題最難發現。實測簽章：

```text
heixiong_ols_slope(y double precision[], x double precision[]) -> double precision
heixiong_corr(x double precision[], y double precision[]) -> double precision
```

注意 `heixiong_corr` 是對稱的，順序不影響結果；OLS 則不對稱。修正後斜率為每個複雜度單位 188.22 分鐘，R² = 0.9927。

## 小結

- SLA 稽核一定要講清楚用哪一種行事曆：日曆時間、只扣週末，或台灣國定假日加補班日。
- `lanque` 的行事曆參數要明確傳入，預設值不會自動套用台灣假日。
- 呼叫統計函式前先查簽章，尤其是 `(y, x)` 這種容易寫反的順序。

延伸閱讀：[藍鵲（二）台灣連假與補班日](/posts/lanque02-pg19-tw-business-calendar/)、[藍鵲（三）SLA 工作分鐘數](/posts/lanque03-pg19-sla-working-minutes/)、[黑熊（三）OLS 回歸](/posts/heixiong03-pg19-ols-regression-numeric-fast-path/)、[櫻花鉤吻鮭（四）統編檢核](/posts/guimeiyu04-pg19-tw-tax-national-id-validation/)。

下一篇：[智慧工廠的機台異常偵測，以及保養日為什麼不能排在 2 月 16 日](/posts/wildlife03-pg19-smart-factory-maintenance/)
