-- ============================================================================
-- 《超過八度的那四十七分鐘》可重現測試資料與驗證腳本
-- PostgreSQL 19 + Rust 原生版雲豹 yunbao 0.4.0 (+ lanque 0.1.0)
-- 全程決定性測試資料，無隨機亂數，任何環境重跑皆得相同結果
-- ============================================================================

SET statement_timeout = '30s';
SET temp_file_limit = '256MB';

CREATE EXTENSION IF NOT EXISTS yunbao;
CREATE EXTENSION IF NOT EXISTS lanque;

DROP SCHEMA IF EXISTS ancheng_forensics CASCADE;
CREATE SCHEMA ancheng_forensics;
SET search_path = ancheng_forensics, yunbao, public;

SELECT yunbao.yunbao_version() AS yunbao_version, current_setting('server_version') AS pg_version;

-- ============================================================================
-- 情境一（第 1～5、11 章）：生醫冷鏈 LOT-2026-0419 溫度時間軸與停靠門禁
-- ============================================================================
CREATE TABLE cold_chain_readings (
  lot_id text NOT NULL,
  ts     timestamptz NOT NULL,
  temp_c double precision NOT NULL
);

CREATE TABLE dock_events (
  lot_id     text NOT NULL,
  event_ts   timestamptz NOT NULL,
  event_type text NOT NULL,
  location   text NOT NULL
);

-- 1) 08:00~10:00 倉內密集 1 分鐘回報（121 筆，4.6~5.0°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c)
SELECT 'LOT-2026-0419',
       '2026-04-19 08:00:00+08'::timestamptz + (g || ' minutes')::interval,
       4.6 + ((g % 5) * 0.1)
FROM generate_series(0, 120) AS g;

-- 2) 10:05~10:25 車隊上路，每 5 分鐘回報（5.4~5.7°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c) VALUES
  ('LOT-2026-0419', '2026-04-19 10:05:00+08', 5.4),
  ('LOT-2026-0419', '2026-04-19 10:10:00+08', 5.5),
  ('LOT-2026-0419', '2026-04-19 10:15:00+08', 5.6),
  ('LOT-2026-0419', '2026-04-19 10:20:00+08', 5.7),
  ('LOT-2026-0419', '2026-04-19 10:25:00+08', 5.8);

-- 3) 10:30~10:36 桃園交流道短暫塞車壓縮機切換（6 分鐘短暫超溫，尖峰 9.6°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c) VALUES
  ('LOT-2026-0419', '2026-04-19 10:30:00+08', 8.4),
  ('LOT-2026-0419', '2026-04-19 10:32:00+08', 9.6),
  ('LOT-2026-0419', '2026-04-19 10:34:00+08', 8.9),
  ('LOT-2026-0419', '2026-04-19 10:36:00+08', 7.4);

-- 4) 10:40~11:40 穩定低溫行駛（每 5 分鐘，5.3~5.6°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c)
SELECT 'LOT-2026-0419',
       '2026-04-19 10:40:00+08'::timestamptz + (g * 5 || ' minutes')::interval,
       5.3 + ((g % 4) * 0.1)
FROM generate_series(0, 12) AS g;

-- 5) 11:40~11:58 地下通道無線斷訊 18 分鐘（無資料點）
-- 6) 11:58~12:10 恢復訊號、抵達客戶收貨月台並於 12:02 刷卡交接（5.8°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c) VALUES
  ('LOT-2026-0419', '2026-04-19 11:58:00+08', 5.8),
  ('LOT-2026-0419', '2026-04-19 12:05:00+08', 6.1),
  ('LOT-2026-0419', '2026-04-19 12:10:00+08', 7.2);

-- 7) 12:15~12:38 交接後遭客戶月台開門晾貨 23 分鐘（8.5~11.4°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c) VALUES
  ('LOT-2026-0419', '2026-04-19 12:15:00+08', 8.6),
  ('LOT-2026-0419', '2026-04-19 12:20:00+08', 10.2),
  ('LOT-2026-0419', '2026-04-19 12:25:00+08', 11.4),
  ('LOT-2026-0419', '2026-04-19 12:30:00+08', 10.8),
  ('LOT-2026-0419', '2026-04-19 12:35:00+08', 9.1),
  ('LOT-2026-0419', '2026-04-19 12:38:00+08', 5.4);

-- 8) 12:45~14:00 客戶終於推進冷庫（5.0~5.2°C）
INSERT INTO cold_chain_readings (lot_id, ts, temp_c)
SELECT 'LOT-2026-0419',
       '2026-04-19 12:45:00+08'::timestamptz + (g * 5 || ' minutes')::interval,
       5.0 + ((g % 3) * 0.1)
FROM generate_series(0, 15) AS g;

INSERT INTO dock_events (lot_id, event_ts, event_type, location) VALUES
  ('LOT-2026-0419', '2026-04-19 10:00:00+08', 'DEPART_WAREHOUSE', '安程林口主倉'),
  ('LOT-2026-0419', '2026-04-19 12:02:00+08', 'CUSTOMER_HANDOFF', '客戶竹北廠收貨月台'),
  ('LOT-2026-0419', '2026-04-19 12:38:00+08', 'ENTER_CUSTOMER_COLDROOM', '客戶竹北廠 B1 冷庫');

\echo '=== Q1 (Ch 1 & 3): 普通 AVG() vs 雲豹時間加權統計 ==='
WITH s AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st,
         round(avg(temp_c)::numeric, 3) AS naive_avg_c,
         count(*) AS total_rows
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
)
SELECT total_rows,
       naive_avg_c,
       round(yunbao.time_weighted_avg(st, 'linear', '10 min')::numeric, 3) AS tw_avg_linear_c,
       (yunbao.time_weighted_stats(st, 'linear', '10 min')).*
FROM s;

\echo '=== Q2 (Ch 2): 等距抽樣漏尖峰 vs 雲豹 LTTB 與 30 分鐘桶 OHLC ==='
WITH s AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
),
lttb_pts AS (
  SELECT (yunbao.lttb(st, 18)).* FROM s
)
SELECT count(*) AS lttb_points,
       round(max(val)::numeric, 2) AS lttb_max_temp_c,
       min(ts) FILTER (WHERE val >= 9.5) AS spike_ts_preserved
FROM lttb_pts;

WITH s AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
)
SELECT bucket_start AT TIME ZONE 'Asia/Taipei' AS bucket_tw,
       round(open::numeric, 2) AS o,
       round(high::numeric, 2) AS h,
       round(low::numeric, 2) AS l,
       round(close::numeric, 2) AS c
FROM s, LATERAL yunbao.bucket_ohlc(st, '2026-04-19 10:00+08', '2026-04-19 13:00+08', '30 min')
ORDER BY bucket_start;

\echo '=== Q3 (Ch 4): state_agg 拆出真實超溫 vs 斷訊 18 分鐘 + quality_agg ==='
WITH st AS (
  SELECT yunbao.state_agg(ts, CASE WHEN temp_c > 8.0 THEN 'OVER_8C' ELSE 'OK' END) AS s,
         yunbao.quality_agg(ts, temp_c, '10 min', 2.0, 'delta') AS q
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
)
SELECT 'STATE_DURATION' AS kind, d.state, round(d.duration::numeric, 2) AS minutes
FROM st, LATERAL yunbao.state_duration(s, '10 min', '1 min') AS d
ORDER BY d.state;

WITH st AS (
  SELECT yunbao.state_agg(ts, CASE WHEN temp_c > 8.0 THEN 'OVER_8C' ELSE 'OK' END) AS s
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
)
SELECT state,
       start_ts AT TIME ZONE 'Asia/Taipei' AS start_tw,
       end_ts   AT TIME ZONE 'Asia/Taipei' AS end_tw,
       round(duration::numeric, 2) AS minutes
FROM st, LATERAL yunbao.state_episodes(s, '10 min', '1 min')
WHERE state = 'OVER_8C'
ORDER BY start_ts;

WITH q AS (
  SELECT yunbao.quality_agg(ts, temp_c, '10 min', 2.0, 'delta') AS q
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
)
SELECT q AS quality_report FROM q;

\echo '=== Q4 (Ch 5 & 11): 雲豹 ASOF JOIN 對齊門禁刷卡時間（責任切分） ==='
WITH s AS (
  SELECT yunbao.series_agg(ts, temp_c) AS st
  FROM cold_chain_readings
  WHERE lot_id = 'LOT-2026-0419'
)
SELECT e.event_ts AT TIME ZONE 'Asia/Taipei' AS event_tw,
       e.event_type,
       e.location,
       round(yunbao.value_at(s.st, e.event_ts, 'linear', '10 min')::numeric, 2) AS temp_at_event_c
FROM dock_events e
CROSS JOIN s
WHERE e.lot_id = 'LOT-2026-0419'
ORDER BY e.event_ts;

-- ============================================================================
-- 情境二（第 6～7 章）：冰水主機智慧電表（抖動、換錶歸零、15 分鐘需量）
-- ============================================================================
CREATE TABLE chiller_meter_readings (
  meter_id text NOT NULL,
  epoch    bigint NOT NULL,
  ts       timestamptz NOT NULL,
  kwh      double precision NOT NULL
);

INSERT INTO chiller_meter_readings (meter_id, epoch, ts, kwh) VALUES
  ('CHILLER-01', 1, '2026-04-19 09:00:08+08', 48200.0),
  ('CHILLER-01', 1, '2026-04-19 09:14:54+08', 48218.0),
  ('CHILLER-01', 1, '2026-04-19 09:30:11+08', 48236.5),
  ('CHILLER-01', 1, '2026-04-19 09:44:57+08', 48255.0),
  -- 09:50 更換新電表（epoch=2，讀數歸零重起）
  ('CHILLER-01', 2, '2026-04-19 09:50:00+08', 0.0),
  ('CHILLER-01', 2, '2026-04-19 10:00:05+08', 12.4),
  ('CHILLER-01', 2, '2026-04-19 10:15:02+08', 31.2),
  ('CHILLER-01', 2, '2026-04-19 10:29:56+08', 49.8);

\echo '=== Q5 (Ch 6 & 7): counter_series_agg 處理換錶與抖動 vs 15 分鐘需量 ==='
WITH cs AS (
  SELECT yunbao.counter_series_agg(ts, kwh, 'reset', epoch, '15 min', '2 min') AS st
  FROM chiller_meter_readings
  WHERE meter_id = 'CHILLER-01'
)
SELECT bucket_start AT TIME ZONE 'Asia/Taipei' AS bucket_tw,
       round(usage::numeric, 2) AS kwh_15m,
       round((usage * 4.0)::numeric, 2) AS demand_kw
FROM cs, LATERAL yunbao.bucket_usage(st, '2026-04-19 09:00+08', '2026-04-19 10:30+08', '15 min', '30 min', 'interpolate')
ORDER BY bucket_start;

-- ============================================================================
-- 情境三（第 8 章）：64 位元累計計數器 > 2^53（float8 失真 vs Rust i128 零誤差）
-- ============================================================================
CREATE TABLE nic_64bit_counters (
  nic_id text NOT NULL,
  ts     timestamptz NOT NULL,
  bytes  bigint NOT NULL
);

INSERT INTO nic_64bit_counters (nic_id, ts, bytes) VALUES
  ('ETH-CORE-01', '2026-04-19 10:00:00+08', 9007199254740992),
  ('ETH-CORE-01', '2026-04-19 10:01:00+08', 9007199254740993),
  ('ETH-CORE-01', '2026-04-19 10:02:00+08', 9007199254740995),
  ('ETH-CORE-01', '2026-04-19 10:03:00+08', 9007199254740997);

\echo '=== Q6 (Ch 8): float8 精度流失 vs Rust 64-bit icounter_state (i128) ==='
SELECT
  (max(bytes::double precision) - min(bytes::double precision)) AS naive_float8_delta,
  yunbao.delta(yunbao.counter_agg(ts, bytes::double precision, 'reset')) AS yunbao_float8_delta,
  yunbao.delta(yunbao.counter_agg(ts, bytes, 'reset')) AS yunbao_bigint_i128_delta
FROM nic_64bit_counters
WHERE nic_id = 'ETH-CORE-01';

-- ============================================================================
-- 情境四（第 9 章）：美國德州中繼站夏令時間 23 小時日 + 重送批次去重
-- ============================================================================
CREATE TABLE texas_hub_readings (
  hub_id text NOT NULL,
  ts     timestamptz NOT NULL,
  temp_c double precision NOT NULL
);

-- 2026-03-08 為美國德州 (America/Chicago) 日光節約切換日，只有 23 小時
INSERT INTO texas_hub_readings (hub_id, ts, temp_c) VALUES
  ('TX-DALLAS-01', '2026-03-08 00:30:00-06', 4.8),
  ('TX-DALLAS-01', '2026-03-08 01:30:00-06', 4.9),
  -- 02:00 直接跳 03:00-05
  ('TX-DALLAS-01', '2026-03-08 03:30:00-05', 5.0),
  ('TX-DALLAS-01', '2026-03-08 03:30:00-05', 5.0), -- 重送重複列
  ('TX-DALLAS-01', '2026-03-08 23:30:00-05', 4.7);

\echo '=== Q7 (Ch 9): 德州夏令時間 23 小時日 time_bucket_range + 去重 ==='
WITH dedup AS (
  SELECT DISTINCT ON (hub_id, ts) hub_id, ts, temp_c
  FROM texas_hub_readings
  ORDER BY hub_id, ts
)
SELECT yunbao.time_bucket_range('1 day', ts, NULL, 'America/Chicago') AS local_day_range,
       extract(epoch FROM upper(yunbao.time_bucket_range('1 day', ts, NULL, 'America/Chicago'))
                        - lower(yunbao.time_bucket_range('1 day', ts, NULL, 'America/Chicago'))) / 3600.0 AS actual_hours,
       count(*) AS dedup_points,
       round(avg(temp_c)::numeric, 2) AS avg_temp_c
FROM dedup
GROUP BY 1;

-- ============================================================================
-- 情境五（第 10 章）：冰水主機震動斜率預測 + 台灣連假保養延誤（雲豹 × 藍鵲）
-- ============================================================================
CREATE TABLE chiller_vibration (
  unit_id text NOT NULL,
  ts      timestamptz NOT NULL,
  mm_s    double precision NOT NULL
);

INSERT INTO chiller_vibration (unit_id, ts, mm_s) VALUES
  ('CHILLER-01', '2026-04-12 08:00+08', 2.1),
  ('CHILLER-01', '2026-04-13 08:00+08', 2.4),
  ('CHILLER-01', '2026-04-14 08:00+08', 2.8),
  ('CHILLER-01', '2026-04-15 08:00+08', 3.1),
  ('CHILLER-01', '2026-04-16 08:00+08', 3.5),
  ('CHILLER-01', '2026-04-17 08:00+08', 3.9),
  ('CHILLER-01', '2026-04-18 08:00+08', 4.3);

\echo '=== Q8 (Ch 10): 雲豹 linear_trend / predict_at + 台灣藍鵲工作日檢查 ==='
WITH s AS (
  SELECT yunbao.series_agg(ts, mm_s) AS st
  FROM chiller_vibration
  WHERE unit_id = 'CHILLER-01'
)
SELECT round((yunbao.linear_trend(st, '1 day')).slope::numeric, 3) AS slope_mm_s_per_day,
       round((yunbao.linear_trend(st, '1 day')).r2::numeric, 4) AS r_squared,
       round(yunbao.predict_at(st, '2026-04-21 08:00+08')::numeric, 2) AS predicted_mm_s_apr21,
       public.lanque_is_business_day('2026-04-04', public.lanque_tw_holidays(2026), public.lanque_tw_makeup_days(2026)) AS apr04_is_workday,
       public.lanque_next_business_day('2026-04-04', public.lanque_tw_holidays(2026), public.lanque_tw_makeup_days(2026)) AS next_workday_after_apr04
FROM s;
