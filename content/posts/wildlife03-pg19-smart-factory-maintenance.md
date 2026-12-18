---
title: "台灣野生動物 × PG 19 跨擴充實戰（三）：保養日排在 2 月 16 日？那天工廠沒人——感測時序補值、MAD 異常偵測與台灣工作日排程"
date: 2026-12-18T11:10:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "yunbao", "shihu", "heixiong", "lanque", "IoT", "異常偵測", "LOCF", "台灣野生動物擴充系列", "跨擴充實戰"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/wildlife-hero.png"
  alt: "台灣野生動物 × PG 19 跨擴充實戰系列：7 隻 Rust（pgrx）擴充套件與 4 套真實業務情境"
---

設備工程師在 2 月 12 日下午巡線時發現 CNC-01 的溫度一路往上爬，震動也跟著變大。系統建議「兩個工作天後」安排保養，排出來的日子是 2 月 16 日。問題是，那幾天剛好是農曆春節，工廠根本沒人。

另一個小麻煩是資料本身：早上 9 點那筆溫度讀值是空的。感測器偶爾漏傳很正常，但如果直接把空值丟掉，後面的統計就會少一筆；如果補 0，又會把平均值拉歪。

這是「台灣野生動物 × PG 19 跨擴充實戰」系列的第三篇，一次串起四隻擴充：補值、健壯統計、異常偵測，最後排出避開台灣假期的保養日。前兩篇：[第一篇 CRM 歸戶與漏斗](/posts/wildlife01-pg19-crm-dedup-funnel/)、[第二篇 B2B SLA 稽核](/posts/wildlife02-pg19-b2b-sla-audit/)。

## 白話版：四個步驟，四隻動物

1. **補值（雲豹 `yunbao`）：** 用「前一筆有效讀值」補上空洞，這種方法叫 LOCF（Last Observation Carried Forward）。9 點的溫度缺值，就沿用 8 點的 42 度。
2. **健壯統計（石虎 `shihu`）：** 用中位數和 MAD（中位數絕對偏差）描述溫度分布。這兩個統計量比較不受極端值影響，適合用來判斷「什麼叫做異常」。
3. **相關、回歸與異常偵測（台灣黑熊 `heixiong`）：** 看溫度與震動是否一起變化，並用 MAD 方法找出震動的異常點。
4. **排程（台灣藍鵲 `lanque`）：** 用 `lanque_add_business_days` 往後推 2 個工作天，並傳入台灣國定假日與補班日，避免排到連假。

### 實測看到什麼

一台機台、6 筆每小時讀值的小資料集：

- 09:00 的溫度原本是空值，補值後為 **42**，也就是 08:00 的讀值。
- 補值後溫度的中位數 **46.75**、MAD **4.75**。
- 溫度與震動的相關係數 **0.9931**。
- MAD 異常偵測抓到第 **6** 筆震動 **3.85**，修正 Z 分數 **4.71**，超過門檻 3.5。
- 最後一筆讀值是 2026-02-12。往後 2 個工作天，只跳週末會排到 **2026-02-16**；套用台灣行事曆後改排到 **2026-02-23**。

**注意：只有 6 筆讀值，相關係數與斜率只用來示範流程。**

## 硬核驗證：SQL 與完整輸出

驗證環境與系列其他篇相同：**Rocky Linux release 10.3 (Red Quartz)，aarch64（ARM64）** 測試 VM、PostgreSQL 19.0、rustc／cargo 1.100.1、cargo-pgrx 0.19.5、pgrx 0.19.5。只做功能驗證，沒有效能測試。

### 準備資料

`yunbao` 的函式位於 `yunbao` schema，所以 `search_path` 要把它加進來。

```sql
SET statement_timeout = '30s';
SET temp_file_limit = '512MB';

DROP SCHEMA IF EXISTS sc03_iot CASCADE;
CREATE SCHEMA sc03_iot;
SET search_path = sc03_iot, public, yunbao;

CREATE TABLE machine_readings (
    machine_id text NOT NULL,
    ts         timestamptz NOT NULL,
    temp_c     float8,
    vib_mm_s   float8
);

INSERT INTO machine_readings VALUES
('CNC-01', '2026-02-12 08:00+08', 42.0, 1.10),
('CNC-01', '2026-02-12 09:00+08', NULL, 1.25),
('CNC-01', '2026-02-12 10:00+08', 45.5, 1.40),
('CNC-01', '2026-02-12 11:00+08', 48.0, 1.62),
('CNC-01', '2026-02-12 12:00+08', 53.0, 2.05),
('CNC-01', '2026-02-12 13:00+08', 68.0, 3.85); -- 異常溫升與震動
```

### 步驟 1：yunbao LOCF 補值

先只用非 NULL 的讀值，以 `yunbao.series_agg` 建立時序狀態；再對每一筆原始讀值的時間點呼叫 `yunbao.value_at(..., 'locf')`，取該時間點或之前最近的有效值。

```sql
CREATE VIEW v_filled AS
WITH series AS (
    SELECT machine_id, yunbao.series_agg(ts, temp_c) AS s
    FROM machine_readings
    WHERE temp_c IS NOT NULL
    GROUP BY machine_id
)
SELECT m.machine_id, m.ts, m.temp_c AS temp_raw,
       yunbao.value_at(s.s, m.ts, 'locf') AS temp_filled,
       m.vib_mm_s
FROM machine_readings m
JOIN series s USING (machine_id);

SELECT machine_id, ts, temp_raw, temp_filled, vib_mm_s FROM v_filled ORDER BY machine_id, ts;
```

```text
 machine_id |           ts           | temp_raw | temp_filled | vib_mm_s
------------+------------------------+----------+-------------+----------
 CNC-01     | 2026-02-12 08:00:00+08 |       42 |          42 |      1.1
 CNC-01     | 2026-02-12 09:00:00+08 |          |          42 |     1.25
 CNC-01     | 2026-02-12 10:00:00+08 |     45.5 |        45.5 |      1.4
 CNC-01     | 2026-02-12 11:00:00+08 |       48 |          48 |     1.62
 CNC-01     | 2026-02-12 12:00:00+08 |       53 |          53 |     2.05
 CNC-01     | 2026-02-12 13:00:00+08 |       68 |          68 |     3.85
(6 rows)
```

### 步驟 2～4：統計、異常與排程

```sql
WITH agg AS (
    SELECT
        machine_id,
        max(ts)::date AS last_date,
        array_agg(temp_filled ORDER BY ts) AS temps,
        array_agg(vib_mm_s    ORDER BY ts) AS vibs
    FROM v_filled
    GROUP BY machine_id
)
SELECT
    machine_id,
    temps,
    round(shihu_median(temps)::numeric, 2)             AS median_temp,
    round(shihu_mad(temps)::numeric, 2)                AS mad_temp,
    round(heixiong_corr(temps, vibs)::numeric, 4)      AS temp_vib_corr,
    round(heixiong_ols_slope(vibs, temps)::numeric, 4) AS vib_per_deg,
    (SELECT jsonb_agg(jsonb_build_object('idx', o.idx, 'val', o.val, 'mod_z', round(o.mod_zscore::numeric, 2)) ORDER BY o.idx)
       FROM heixiong_outliers_mad(vibs, 3.5) o)        AS vib_outliers_mad,
    lanque_add_business_days(last_date, 2)             AS maint_day_weekend_only,
    lanque_add_business_days(last_date, 2,
                             lanque_tw_holidays(2026) || lanque_tw_holidays(2027),
                             lanque_tw_makeup_days(2026) || lanque_tw_makeup_days(2027)) AS next_tw_maint_day
FROM agg;
```

```text
 machine_id |         temps         | median_temp | mad_temp | temp_vib_corr | vib_per_deg |             vib_outliers_mad             | maint_day_weekend_only | next_tw_maint_day
------------+-----------------------+-------------+----------+---------------+-------------+------------------------------------------+------------------------+-------------------
 CNC-01     | {42,42,45.5,48,53,68} |       46.75 |     4.75 |        0.9931 |      0.1030 | [{"idx": 6, "val": 3.85, "mod_z": 4.71}] | 2026-02-16             | 2026-02-23
(1 row)
```

`heixiong_ols_slope(vibs, temps)` 的第一個參數是 y（震動）、第二個是 x（溫度），所以斜率 0.1030 代表溫度每上升 1 度，震動大約增加 0.1030。

## 踩坑紀錄

**1. `yunbao` 沒有 `yb_locf` 視窗函式。** 最初的草稿寫了：

```sql
yb_locf(temp_c) OVER (PARTITION BY machine_id ORDER BY ts)
```

結果是：

```text
ERROR:  function yb_locf(double precision) does not exist
```

改用 `yunbao.series_agg` 加上 `yunbao.value_at(..., 'locf')` 之後補值成功。寫跨擴充查詢前，先用 `\df yunbao.*` 確認實際存在的函式名稱，比憑印象猜可靠。

**2. `heixiong_outliers_mad` 回傳的是資料表，不是陣列。** 簽章是：

```text
heixiong_outliers_mad(arr double precision[], threshold double precision DEFAULT 3.5)
    -> TABLE(idx integer, val double precision, mod_zscore double precision)
```

所以要用子查詢 `FROM heixiong_outliers_mad(vibs, 3.5) o` 取出每一列，再用 `jsonb_agg` 收成一欄。這裡的 `idx` 從 1 開始，第 6 筆就是 13:00 那筆。

**3. `lanque_add_business_days` 的假日參數預設也是空陣列。** 和第二篇的 `lanque_sla_minutes` 一樣，不傳假日就只跳週末。簽章：

```text
lanque_add_business_days(d date, n integer, holidays date[] DEFAULT ARRAY[]::date[],
                         makeup_days date[] DEFAULT ARRAY[]::date[]) -> date
```

## 小結

- 缺值先用 LOCF 補齊，後面的統計才不會因為少一筆或補 0 而失真。
- MAD 類的健壯統計適合用在可能含有異常值的感測資料。
- 排程函式和 SLA 函式一樣，台灣行事曆要自己明確傳入；跨年度的排程記得把兩年的假日串起來。

延伸閱讀：[雲豹（二）ASOF JOIN 與重採樣](/posts/yunbao02-pg19-asof-join-resample/)、[石虎（三）中位數與百分位數](/posts/shihu03-pg19-median-percentiles-histogram/)、[黑熊（六）Z 分數、IQR 與 MAD 異常偵測](/posts/heixiong06-pg19-outliers-zscore-iqr-mad-benchmark/)、[藍鵲（二）台灣連假與補班日](/posts/lanque02-pg19-tw-business-calendar/)。

下一篇：[SaaS 使用者改了哪些設定？JSON 差異、Session 切分與行為路徑](/posts/wildlife04-pg19-saas-config-session/)
