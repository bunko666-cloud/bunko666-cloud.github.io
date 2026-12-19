-- ============================================================================
-- 《董事會前的七十二小時》（PostgreSQL 19 台灣企業實戰：行為篇）
-- Reproducible SQL Verification Suite
-- Extensions: Rust native meihualu 0.1.1 + lanque 0.1.0 on PostgreSQL 19.0
-- ============================================================================
\set ON_ERROR_STOP on
\timing on

SET statement_timeout = '30s';
SET temp_file_limit = '256MB';
SET timezone = 'Asia/Taipei';

CREATE EXTENSION IF NOT EXISTS meihualu;
CREATE EXTENSION IF NOT EXISTS lanque;

SELECT version() AS pg_version;
SELECT extname, extversion FROM pg_extension WHERE extname IN ('meihualu', 'lanque') ORDER BY extname;

DROP SCHEMA IF EXISTS chingu_ins CASCADE;
CREATE SCHEMA chingu_ins;
SET search_path TO chingu_ins, public;

-- 1. 數位投保行為事件表（青嶼產險線上旅平險與車險投保流程，2026-03-25 ~ 2026-04-02）
CREATE TABLE user_events (
    event_id   BIGSERIAL PRIMARY KEY,
    user_id    TEXT NOT NULL,
    channel    TEXT NOT NULL,
    event_ts   TIMESTAMPTZ NOT NULL,
    event_name TEXT NOT NULL
);

INSERT INTO user_events (user_id, channel, event_ts, event_name) VALUES
-- U01: 完整轉換（30 分鐘窗內順暢走完 5 步，且第 2 天與第 5 天有回訪查保單）
('U01', 'web', '2026-03-25 10:00:00+08', 'quote_start'),
('U01', 'web', '2026-03-25 10:02:10+08', 'form_fill'),
('U01', 'web', '2026-03-25 10:03:00+08', 'otp_verify'),
('U01', 'web', '2026-03-25 10:03:45+08', 'underwrite_ok'),
('U01', 'web', '2026-03-25 10:05:30+08', 'pay_done'),
('U01', 'web', '2026-03-27 09:15:00+08', 'policy_view'),
('U01', 'web', '2026-03-30 14:20:00+08', 'policy_view'),

-- U02: 完整轉換（App 通道，順暢走完 5 步，第 1 天與第 3 天回訪查保單）
('U02', 'app', '2026-03-26 14:00:00+08', 'quote_start'),
('U02', 'app', '2026-03-26 14:01:40+08', 'form_fill'),
('U02', 'app', '2026-03-26 14:02:20+08', 'otp_verify'),
('U02', 'app', '2026-03-26 14:03:05+08', 'underwrite_ok'),
('U02', 'app', '2026-03-26 14:04:50+08', 'pay_done'),
('U02', 'app', '2026-03-27 15:10:00+08', 'policy_view'),
('U02', 'app', '2026-03-29 11:00:00+08', 'policy_view'),

-- U03: 第一個 Session 單點跳出，隔天第二個 Session 完整轉換並第 4 天回訪
('U03', 'web', '2026-03-26 21:00:00+08', 'quote_start'),
('U03', 'web', '2026-03-27 11:00:00+08', 'quote_start'),
('U03', 'web', '2026-03-27 11:02:00+08', 'form_fill'),
('U03', 'web', '2026-03-27 11:02:50+08', 'otp_verify'),
('U03', 'web', '2026-03-27 11:03:30+08', 'underwrite_ok'),
('U03', 'web', '2026-03-27 11:05:10+08', 'pay_done'),
('U03', 'web', '2026-03-31 16:40:00+08', 'policy_view'),

-- U04: 簡訊 OTP 閘道尖峰延遲受害者（填表後等 OTP 重試 480 秒，終於驗證通過後放棄）
('U04', 'web', '2026-03-28 20:00:00+08', 'quote_start'),
('U04', 'web', '2026-03-28 20:02:00+08', 'form_fill'),
('U04', 'web', '2026-03-28 20:06:00+08', 'otp_retry'),
('U04', 'web', '2026-03-28 20:10:00+08', 'otp_verify'),

-- U05: 簡訊 OTP 閘道尖峰延遲受害者（填表後等 OTP 重試兩次耗時 540 秒，最後放棄）
('U05', 'app', '2026-03-29 20:15:00+08', 'quote_start'),
('U05', 'app', '2026-03-29 20:16:30+08', 'form_fill'),
('U05', 'app', '2026-03-29 20:21:00+08', 'otp_retry'),
('U05', 'app', '2026-03-29 20:25:30+08', 'otp_verify'),

-- U06: 跨窗亂序假陽性（先試算跳出，隔天直接開舊書籤填表但沒重新試算，嚴格漏斗只算第 1 步）
('U06', 'web', '2026-03-30 09:00:00+08', 'quote_start'),
('U06', 'web', '2026-03-30 09:05:00+08', 'form_fill'),
('U06', 'web', '2026-03-30 09:05:00+08', 'otp_verify'),

-- U07: 單純比價跳出（只做試算，兩個不同天的單點 Session，跳出率 100%）
('U07', 'web', '2026-03-31 12:10:00+08', 'quote_start'),
('U07', 'web', '2026-04-01 18:45:00+08', 'quote_start'),

-- U08: 試算後填表，但核保前就離開（停在第 2 步）
('U08', 'app', '2026-04-01 15:00:00+08', 'quote_start'),
('U08', 'app', '2026-04-01 15:03:20+08', 'form_fill');

-- 2. 企業團險大客戶爭議理賠 SLA 工單表（橫跨 2026-04-03 ~ 04-06 清明四天連假）
CREATE TABLE claim_tickets (
    ticket_id      TEXT PRIMARY KEY,
    client_name    TEXT NOT NULL,
    opened_at      TIMESTAMPTZ NOT NULL,
    closed_at      TIMESTAMPTZ NOT NULL,
    sla_target_min DOUBLE PRECISION NOT NULL,
    penalty_twd    NUMERIC(12,2) NOT NULL,
    pause_ranges   TSTZRANGE[] NOT NULL
);

INSERT INTO claim_tickets (ticket_id, client_name, opened_at, closed_at, sla_target_min, penalty_twd, pause_ranges) VALUES
-- CLM-2026-0401: 連假前最後一天 16:30 進件，連假後首日 10:30 結案 -> 表面 114 小時，實質僅 150 分鐘（合規）
('CLM-2026-0401', '兆豐微電團險', '2026-04-02 16:30:00+08', '2026-04-07 10:30:00+08', 240, 900000, '{}'),

-- CLM-2026-0402: 連假前 11:00 進件，午休 12:00-13:30，下午 16:00 結案 -> 表面 300 分鐘，扣午休實質 210 分鐘（合規）
('CLM-2026-0402', '兆豐微電團險', '2026-04-02 11:00:00+08', '2026-04-02 16:00:00+08', 240, 900000, '{}'),

-- CLM-2026-0403: 4/02 14:00 進件，4/07 11:30 結案，但期間有兩段重疊的「等客戶補診斷書」暫停（含連假前與連假後）
-- 實質營業工時 360 分鐘，扣除客戶補件重疊暫停 150 分鐘的營業工時 -> 淨工時 210 分鐘（合規）
('CLM-2026-0403', '兆豐微電團險', '2026-04-02 14:00:00+08', '2026-04-07 11:30:00+08', 240, 900000,
 ARRAY[
   tstzrange('2026-04-02 15:00:00+08', '2026-04-02 17:00:00+08', '[)'),
   tstzrange('2026-04-02 16:00:00+08', '2026-04-02 17:30:00+08', '[)')
 ]),

-- CLM-2026-0404: 4/01 10:00 進件，4/02 10:30 結案（無補件暫停）-> 實質營業工時 450 分鐘，確實超時 210 分鐘（真違約！）
('CLM-2026-0404', '兆豐微電團險', '2026-04-01 10:00:00+08', '2026-04-02 10:30:00+08', 240, 900000, '{}');

-- ============================================================================
-- Q1: 表面報表的雙重幻覺（粗算步驟人次與日曆時差）
-- ============================================================================
\echo '=== Q1: Naive Marketing Funnel vs Naive Wall-Clock SLA ==='
SELECT
    event_name,
    COUNT(DISTINCT user_id) AS naive_users
FROM user_events
WHERE event_name IN ('quote_start', 'form_fill', 'otp_verify', 'underwrite_ok', 'pay_done')
GROUP BY event_name
ORDER BY naive_users DESC, event_name;

SELECT
    ticket_id,
    ROUND((EXTRACT(EPOCH FROM (closed_at - opened_at)) / 60.0)::NUMERIC, 1) AS naive_wall_minutes,
    ROUND((EXTRACT(EPOCH FROM (closed_at - opened_at)) / 3600.0)::NUMERIC, 2) AS naive_wall_hours,
    sla_target_min,
    (EXTRACT(EPOCH FROM (closed_at - opened_at)) / 60.0 > sla_target_min) AS naive_breached
FROM claim_tickets
ORDER BY ticket_id;

-- ============================================================================
-- Q2: 台灣梅花鹿 Session 切分（30 分鐘逾時：Session 數、長度與跳出率）
-- ============================================================================
\echo '=== Q2: Meihualu Sessionization (1800s Timeout) ==='
WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
)
SELECT
    user_id,
    meihualu_session_count(ts_arr, 1800) AS sessions,
    meihualu_session_durations(ts_arr, 1800) AS session_durations_sec,
    ROUND((meihualu_session_bounce_rate(ts_arr, 1800) * 100.0)::NUMERIC, 1) AS bounce_rate_pct
FROM per_user
ORDER BY user_id;

-- ============================================================================
-- Q3: 台灣梅花鹿 30 分鐘嚴格漏斗（default vs strict_order vs strict_increase）
-- ============================================================================
\echo '=== Q3: Meihualu Window Funnel Modes & Aggregate Step Counts ==='
WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
),
scored AS (
    SELECT
        user_id,
        meihualu_window_funnel(1800, ts_arr, ev_arr,
            ARRAY['quote_start','form_fill','otp_verify','underwrite_ok','pay_done'], 'default') AS step_default,
        meihualu_window_funnel(1800, ts_arr, ev_arr,
            ARRAY['quote_start','form_fill','otp_verify','underwrite_ok','pay_done'], 'strict_order') AS step_strict_order,
        meihualu_window_funnel(1800, ts_arr, ev_arr,
            ARRAY['quote_start','form_fill','otp_verify','underwrite_ok','pay_done'], 'strict_increase') AS step_strict_increase
    FROM per_user
)
SELECT * FROM scored ORDER BY user_id;

WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
),
scored AS (
    SELECT
        meihualu_window_funnel(1800, ts_arr, ev_arr,
            ARRAY['quote_start','form_fill','otp_verify','underwrite_ok','pay_done'], 'strict_increase') AS step_inc
    FROM per_user
)
SELECT
    meihualu_funnel_counts(5, ARRAY_AGG(step_inc)) AS strict_increase_counts
FROM scored;

-- ============================================================================
-- Q4: 台灣梅花鹿各步驟耗時剖析（揪出簡訊 OTP 閘道 480 秒與 540 秒延遲）
-- ============================================================================
\echo '=== Q4: Meihualu Funnel Step Times & Event-to-Event Latency ==='
WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
)
SELECT
    user_id,
    meihualu_funnel_step_times(1800, ts_arr, ev_arr,
        ARRAY['quote_start','form_fill','otp_verify','underwrite_ok','pay_done']) AS step_times_sec,
    meihualu_time_between_events(ts_arr, ev_arr, 'form_fill', 'otp_verify', 'first') AS form_to_otp_sec,
    meihualu_time_between_events(ts_arr, ev_arr, 'otp_verify', 'underwrite_ok', 'first') AS otp_to_uw_sec
FROM per_user
ORDER BY user_id;

-- ============================================================================
-- Q5: 台灣梅花鹿路徑壓縮、轉移邊與序列模式比對
-- ============================================================================
\echo '=== Q5: Meihualu Path Compact, Transitions & Sequence Match ==='
WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
)
SELECT
    user_id,
    meihualu_path_compact(ts_arr, ev_arr, 10, true) AS compact_path,
    meihualu_sequence_match(ts_arr, ev_arr, ARRAY['form_fill','otp_retry','otp_verify'], 600) AS hit_otp_retry_loop
FROM per_user
ORDER BY user_id;

WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
),
edges AS (
    SELECT UNNEST(meihualu_path_transitions(ts_arr, ev_arr, 1800, true)) AS edge
    FROM per_user
)
SELECT edge, COUNT(*) AS freq
FROM edges
GROUP BY edge
ORDER BY freq DESC, edge;

-- ============================================================================
-- Q6: 台灣梅花鹿 7 日回訪留存矩陣（驗證完購客戶的真實回訪）
-- ============================================================================
\echo '=== Q6: Meihualu 7-Day Policy View Retention After pay_done ==='
WITH per_user AS (
    SELECT
        user_id,
        ARRAY_AGG(event_ts ORDER BY event_ts, event_id) AS ts_arr,
        ARRAY_AGG(event_name ORDER BY event_ts, event_id) AS ev_arr
    FROM user_events
    GROUP BY user_id
)
SELECT
    user_id,
    meihualu_retention(ts_arr, ev_arr, 'pay_done', 'policy_view', 86400, 7) AS d0_to_d6_retention
FROM per_user
WHERE 'pay_done' = ANY(ev_arr)
ORDER BY user_id;

-- ============================================================================
-- Q7: 台灣藍鵲 2026 台灣國定假日與營業日 SLA 重審（含清明連假與午休）
-- ============================================================================
\echo '=== Q7: Lanque Taiwan 2026 Holidays & Business-Hour SLA Audit ==='
SELECT
    lanque_is_business_day('2026-04-02', lanque_tw_holidays(2026), lanque_tw_makeup_days(2026)) AS apr02_biz,
    lanque_is_business_day('2026-04-03', lanque_tw_holidays(2026), lanque_tw_makeup_days(2026)) AS apr03_biz,
    lanque_is_business_day('2026-04-06', lanque_tw_holidays(2026), lanque_tw_makeup_days(2026)) AS apr06_biz,
    lanque_add_business_days('2026-04-02', 1, lanque_tw_holidays(2026), lanque_tw_makeup_days(2026)) AS next_biz_after_apr02,
    lanque_business_days_between('2026-04-02', '2026-04-07', lanque_tw_holidays(2026), lanque_tw_makeup_days(2026)) AS biz_days_apr02_to_07;

SELECT
    ticket_id,
    ROUND(lanque_sla_minutes(
        opened_at, closed_at,
        '09:00'::TIME, '17:30'::TIME, '12:00'::TIME, '13:30'::TIME,
        lanque_tw_holidays(2026), lanque_tw_makeup_days(2026), 'Asia/Taipei'
    )::NUMERIC, 1) AS gross_biz_sla_min,
    ROUND(lanque_sla_breach_minutes(
        opened_at, closed_at, sla_target_min,
        '09:00'::TIME, '17:30'::TIME, '12:00'::TIME, '13:30'::TIME,
        lanque_tw_holidays(2026), lanque_tw_makeup_days(2026), 'Asia/Taipei'
    )::NUMERIC, 1) AS gross_breach_min,
    lanque_sla_add_minutes(
        opened_at, sla_target_min,
        '09:00'::TIME, '17:30'::TIME, '12:00'::TIME, '13:30'::TIME,
        lanque_tw_holidays(2026), lanque_tw_makeup_days(2026), 'Asia/Taipei'
    ) AS gross_sla_deadline
FROM claim_tickets
ORDER BY ticket_id;

-- ============================================================================
-- Q8: 台灣藍鵲區間合併與扣除「等客戶補件暫停」後的最終淨 SLA 裁決
-- ============================================================================
\echo '=== Q8: Lanque Range Merge & Pause Subtraction -> Final Net SLA Verdict ==='
WITH pause_merged AS (
    SELECT
        ticket_id,
        opened_at,
        closed_at,
        sla_target_min,
        penalty_twd,
        lanque_range_merge(pause_ranges) AS merged_pauses
    FROM claim_tickets
),
pause_biz AS (
    SELECT
        pm.ticket_id,
        pm.opened_at,
        pm.closed_at,
        pm.sla_target_min,
        pm.penalty_twd,
        pm.merged_pauses,
        COALESCE(ROUND((lanque_range_total_seconds(pm.merged_pauses) / 60.0)::NUMERIC, 1), 0.0) AS merged_pause_wall_min,
        COALESCE((
            SELECT SUM(lanque_sla_minutes(
                lower(r), upper(r),
                '09:00'::TIME, '17:30'::TIME, '12:00'::TIME, '13:30'::TIME,
                lanque_tw_holidays(2026), lanque_tw_makeup_days(2026), 'Asia/Taipei'
            ))
            FROM UNNEST(pm.merged_pauses) AS r
        ), 0.0) AS pause_biz_min,
        lanque_sla_minutes(
            pm.opened_at, pm.closed_at,
            '09:00'::TIME, '17:30'::TIME, '12:00'::TIME, '13:30'::TIME,
            lanque_tw_holidays(2026), lanque_tw_makeup_days(2026), 'Asia/Taipei'
        ) AS gross_biz_min
    FROM pause_merged pm
)
SELECT
    ticket_id,
    ROUND(gross_biz_min::NUMERIC, 1) AS gross_biz_min,
    ROUND(pause_biz_min::NUMERIC, 1) AS pause_biz_min,
    ROUND((gross_biz_min - pause_biz_min)::NUMERIC, 1) AS net_sla_min,
    ROUND(GREATEST(0.0, (gross_biz_min - pause_biz_min) - sla_target_min)::NUMERIC, 1) AS net_breach_min,
    CASE
        WHEN (gross_biz_min - pause_biz_min) > sla_target_min THEN 'BREACHED'
        ELSE 'COMPLIANT'
    END AS final_verdict,
    CASE
        WHEN (gross_biz_min - pause_biz_min) > sla_target_min THEN penalty_twd
        ELSE 0
    END AS payable_penalty_twd
FROM pause_biz
ORDER BY ticket_id;

-- 同時驗證 CLM-2026-0403 在 4/02 下午區間扣除重疊暫停後的實際處理區間
SELECT
    lanque_range_subtract(
        tstzrange('2026-04-02 14:00:00+08', '2026-04-02 17:30:00+08', '[)'),
        lanque_range_merge(pause_ranges)
    ) AS apr02_active_handling_ranges
FROM claim_tickets
WHERE ticket_id = 'CLM-2026-0403';
