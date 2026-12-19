\set ON_ERROR_STOP on
\pset pager off
\pset border 2
\pset null '(null)'

-- ============================================================================
-- PostgreSQL 19.0 + pilu_portable 0.1.0 八大實戰場景驗證腳本
-- 場景背景：台南安平「海港醫院」急診、病房排班、跨夜工時與勞基法合規稽核
-- ============================================================================

SELECT version();

-- ----------------------------------------------------------------------------
-- 場景 1：急診護理師雙重支援重疊區間合併與實際工時
-- 涵蓋函式：pilu_interval_merge, pilu_interval_total_seconds
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

WITH raw_punches AS (
  SELECT ARRAY[
    tstzrange('2026-11-16 08:00:00+08', '2026-11-16 16:00:00+08', '[)'),
    tstzrange('2026-11-16 10:30:00+08', '2026-11-16 13:00:00+08', '[)'),
    tstzrange('2026-11-16 15:30:00+08', '2026-11-16 18:30:00+08', '[)')
  ] AS punches
)
SELECT
  'SCENARIO_1' AS scenario,
  (SELECT round(sum(extract(epoch FROM upper(r) - lower(r))) / 3600.0, 2) FROM unnest(punches) AS r) AS naive_sum_hours,
  pilu_interval_merge(punches) AS merged_intervals,
  pilu_interval_total_seconds(punches) AS actual_seconds,
  round(pilu_interval_total_seconds(punches) / 3600.0, 2) AS actual_hours
FROM raw_punches;
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 2：24 小時病房排班空窗與覆蓋率抓漏
-- 涵蓋函式：pilu_interval_gaps, pilu_coverage_ratio
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

WITH ward_6b AS (
  SELECT
    tstzrange('2026-11-16 00:00:00+08', '2026-11-17 00:00:00+08', '[)') AS day_window,
    ARRAY[
      tstzrange('2026-11-16 00:00:00+08', '2026-11-16 07:45:00+08', '[)'),
      tstzrange('2026-11-16 08:00:00+08', '2026-11-16 16:00:00+08', '[)'),
      tstzrange('2026-11-16 16:00:00+08', '2026-11-16 23:30:00+08', '[)')
    ] AS shifts
)
SELECT
  'SCENARIO_2' AS scenario,
  pilu_interval_gaps(shifts, day_window) AS uncovered_gaps,
  pilu_interval_total_seconds(pilu_interval_gaps(shifts, day_window)) / 60 AS total_gap_minutes,
  pilu_coverage_ratio(shifts, day_window) AS coverage_ratio
FROM ward_6b;
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 3：扣除法定休息／院內課程與兩班重疊交接秒數
-- 涵蓋函式：pilu_interval_subtract, pilu_interval_intersect, pilu_overlap_seconds
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

WITH shift_ops AS (
  SELECT
    ARRAY[
      tstzrange('2026-11-16 08:00:00+08', '2026-11-16 17:30:00+08', '[)')
    ] AS base_duty,
    ARRAY[
      tstzrange('2026-11-16 12:00:00+08', '2026-11-16 12:45:00+08', '[)'),
      tstzrange('2026-11-16 15:00:00+08', '2026-11-16 15:30:00+08', '[)')
    ] AS non_duty_cuts,
    tstzrange('2026-11-16 08:00:00+08', '2026-11-16 16:20:00+08', '[)') AS day_nurse,
    tstzrange('2026-11-16 15:50:00+08', '2026-11-16 23:50:00+08', '[)') AS evening_nurse
)
SELECT
  'SCENARIO_3' AS scenario,
  pilu_interval_subtract(base_duty, non_duty_cuts) AS net_duty_segments,
  pilu_interval_total_seconds(pilu_interval_subtract(base_duty, non_duty_cuts)) / 60 AS net_duty_minutes,
  pilu_interval_intersect(ARRAY[day_nurse], ARRAY[evening_nurse]) AS handover_window,
  pilu_overlap_seconds(day_nurse, evening_nurse) AS handover_overlap_seconds
FROM shift_ops;
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 4：急診尖峰同時在線人力掃描線
-- 涵蓋函式：pilu_peak_concurrency, pilu_concurrency_timeline
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

WITH er_friday_evening AS (
  SELECT ARRAY[
    tstzrange('2026-11-20 16:00:00+08', '2026-11-21 00:00:00+08', '[)'),
    tstzrange('2026-11-20 16:00:00+08', '2026-11-21 00:00:00+08', '[)'),
    tstzrange('2026-11-20 18:00:00+08', '2026-11-20 22:00:00+08', '[)'),
    tstzrange('2026-11-20 18:30:00+08', '2026-11-20 21:30:00+08', '[)'),
    tstzrange('2026-11-20 19:00:00+08', '2026-11-20 22:00:00+08', '[)'),
    tstzrange('2026-11-20 22:30:00+08', '2026-11-21 06:30:00+08', '[)')
  ] AS er_shifts
)
SELECT
  'SCENARIO_4' AS scenario,
  jsonb_pretty(pilu_peak_concurrency(er_shifts)) AS peak_info,
  jsonb_pretty(pilu_concurrency_timeline(er_shifts)) AS timeline_info
FROM er_friday_evening;
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 5：跨午夜大夜班 UTC+8 拆日、22:00–06:00 夜間工時與扣除用餐淨工時
-- 涵蓋函式：pilu_split_by_day, pilu_night_seconds, pilu_net_work_minutes
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

WITH night_shift AS (
  SELECT
    tstzrange('2026-11-16 23:00:00+08', '2026-11-17 08:30:00+08', '[)') AS shift,
    ARRAY[
      tstzrange('2026-11-17 03:00:00+08', '2026-11-17 03:45:00+08', '[)')
    ] AS breaks
)
SELECT
  'SCENARIO_5' AS scenario,
  jsonb_pretty(pilu_split_by_day(shift, 480)) AS split_days,
  pilu_night_seconds(shift, 22, 6, 480) AS night_seconds,
  round(pilu_night_seconds(shift, 22, 6, 480) / 3600.0, 2) AS night_hours,
  pilu_net_work_minutes(shift, breaks) AS net_work_minutes,
  round(pilu_net_work_minutes(shift, breaks) / 60.0, 2) AS net_work_hours
FROM night_shift;
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 6：勞基法平日與休息日加班分段與 exact_fraction vs decimal_134 差異對帳
-- 涵蓋函式：pilu_tw_overtime_split, pilu_tw_overtime_pay
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT
  'SCENARIO_6A_SPLIT' AS scenario,
  day_type,
  work_hours,
  pilu_tw_overtime_split(work_hours, day_type) AS split_json
FROM (VALUES
  ('weekday', 11.0::numeric),
  ('rest_day', 10.0::numeric),
  ('holiday', 10.0::numeric),
  ('regular_off', 8.0::numeric)
) AS v(day_type, work_hours);

SELECT
  'SCENARIO_6B_PAY' AS scenario,
  day_type,
  work_hours,
  rate_mode,
  round_mode,
  pilu_tw_overtime_pay(250, work_hours, day_type, rate_mode, round_mode) AS pay_json
FROM (VALUES
  ('weekday', 11.0::numeric, 'exact_fraction', 'ceil_twd'),
  ('weekday', 11.0::numeric, 'decimal_134',    'ceil_twd'),
  ('weekday', 11.0::numeric, 'exact_fraction', 'round_twd'),
  ('weekday', 11.0::numeric, 'exact_fraction', 'exact_2'),
  ('rest_day', 10.0::numeric, 'exact_fraction', 'ceil_twd'),
  ('rest_day', 10.0::numeric, 'decimal_134',    'ceil_twd'),
  ('rest_day', 10.0::numeric, 'exact_fraction', 'exact_2'),
  ('rest_day', 10.0::numeric, 'decimal_134',    'exact_2')
) AS v(day_type, work_hours, rate_mode, round_mode);
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 7：跨夜完整班次一步到位加班費計算
-- 涵蓋函式：pilu_tw_shift_overtime
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

WITH long_night AS (
  SELECT
    tstzrange('2026-11-16 20:00:00+08', '2026-11-17 07:30:00+08', '[)') AS shift,
    ARRAY[
      tstzrange('2026-11-16 23:30:00+08', '2026-11-17 00:00:00+08', '[)'),
      tstzrange('2026-11-17 03:30:00+08', '2026-11-17 04:00:00+08', '[)')
    ] AS breaks
)
SELECT
  'SCENARIO_7' AS scenario,
  'exact_fraction' AS mode,
  jsonb_pretty(pilu_tw_shift_overtime(shift, breaks, 'weekday', 250, 'exact_fraction', 'ceil_twd')) AS result_json
FROM long_night
UNION ALL
SELECT
  'SCENARIO_7' AS scenario,
  'decimal_134' AS mode,
  jsonb_pretty(pilu_tw_shift_overtime(shift, breaks, 'weekday', 250, 'decimal_134', 'ceil_twd')) AS result_json
FROM long_night;
COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 8：勞基法第 34 條 11 小時輪班間隔合規稽核 + GENERATED STORED 與 Expression Index
-- 涵蓋函式：pilu_tw_rest_compliance
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL TIME ZONE 'Asia/Taipei';

CREATE TEMP TABLE nurse_shift_roster (
  nurse_id   text PRIMARY KEY,
  nurse_name text NOT NULL,
  ward       text NOT NULL,
  shifts     tstzrange[] NOT NULL,
  rest_audit jsonb GENERATED ALWAYS AS (pilu_tw_rest_compliance(shifts, 11)) STORED
);

CREATE INDEX idx_roster_noncompliant
  ON nurse_shift_roster (((rest_audit->>'compliant')::boolean))
  WHERE (rest_audit->>'compliant')::boolean = false;

INSERT INTO nurse_shift_roster (nurse_id, nurse_name, ward, shifts) VALUES
(
  'N-1042', '林宛庭', 'ER',
  ARRAY[
    tstzrange('2026-11-16 08:00:00+08', '2026-11-16 16:00:00+08', '[)'),
    tstzrange('2026-11-17 16:00:00+08', '2026-11-18 00:15:00+08', '[)'),
    tstzrange('2026-11-18 11:00:00+08', '2026-11-18 19:00:00+08', '[)')
  ]
),
(
  'N-1088', '周怡君', '6B',
  ARRAY[
    tstzrange('2026-11-16 16:00:00+08', '2026-11-17 00:00:00+08', '[)'),
    tstzrange('2026-11-17 11:00:00+08', '2026-11-17 19:00:00+08', '[)'),
    tstzrange('2026-11-18 08:00:00+08', '2026-11-18 16:00:00+08', '[)')
  ]
),
(
  'N-1105', '吳家豪', 'ICU',
  ARRAY[
    tstzrange('2026-11-16 23:00:00+08', '2026-11-17 07:30:00+08', '[)'),
    tstzrange('2026-11-17 18:00:00+08', '2026-11-18 02:00:00+08', '[)')
  ]
);

SELECT
  'SCENARIO_8_ALL' AS scenario,
  nurse_id,
  nurse_name,
  ward,
  jsonb_pretty(rest_audit) AS rest_audit
FROM nurse_shift_roster
ORDER BY nurse_id;

SET LOCAL enable_seqscan = off;
EXPLAIN (COSTS OFF)
SELECT nurse_id, nurse_name, ward, rest_audit->>'min_gap_hours' AS min_gap_hours
FROM nurse_shift_roster
WHERE (rest_audit->>'compliant')::boolean = false;

SELECT
  'SCENARIO_8_VIOLATIONS' AS scenario,
  nurse_id,
  nurse_name,
  ward,
  rest_audit->>'compliant' AS compliant,
  rest_audit->>'violation_count' AS violation_count,
  rest_audit->>'min_gap_hours' AS min_gap_hours
FROM nurse_shift_roster
WHERE (rest_audit->>'compliant')::boolean = false
ORDER BY nurse_id;
COMMIT;
