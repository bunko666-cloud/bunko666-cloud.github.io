-- ============================================================================
-- 《蝕刻腔體裡的羅生門》（PostgreSQL 19 台灣企業實戰：統計篇）
-- 可重現測試資料與 SQL 實測套件
-- 環境需求：PostgreSQL 19.0 + Rust 原生擴充 shihu 0.1.0 + heixiong 0.1.0
-- ============================================================================

SET statement_timeout = '30s';
SET temp_file_limit = '256MB';

CREATE EXTENSION IF NOT EXISTS shihu;
CREATE EXTENSION IF NOT EXISTS heixiong;

DROP SCHEMA IF EXISTS fab_yield CASCADE;
CREATE SCHEMA fab_yield;
SET search_path = fab_yield, public;

-- 1. 腔體量測批次表（每腔體一筆 24 片晶圓平均深度陣列，規格 120.0 ± 3.5 nm）
CREATE TABLE chamber_runs (
    chamber_id   text PRIMARY KEY,
    chem_batch   text NOT NULL,
    depths_nm    double precision[] NOT NULL,
    rf_reflect_w double precision[] NOT NULL
);

INSERT INTO chamber_runs (chamber_id, chem_batch, depths_nm, rf_reflect_w) VALUES
-- Chamber-1：原廠 A 批化學液，正常穩定
('CH-1', 'CHEM-A',
 ARRAY[119.8, 120.1, 119.9, 120.3, 120.0, 119.7, 120.2, 120.1, 119.9, 120.4, 120.0, 119.8,
       120.2, 120.1, 119.9, 120.0, 120.3, 119.8, 120.1, 120.0, 119.9, 120.2, 120.0, 120.1],
 ARRAY[1.2, 1.3, 1.1, 1.4, 1.2, 1.1, 1.3, 1.2, 1.2, 1.4, 1.3, 1.1,
       1.3, 1.2, 1.2, 1.3, 1.4, 1.1, 1.2, 1.3, 1.2, 1.3, 1.2, 1.3]),

-- Chamber-2：原廠 A 批化學液，表面均值還行，但後半批因 RF 匹配箱反射功率上升出現右偏超標尾巴
('CH-2', 'CHEM-A',
 ARRAY[119.5, 119.7, 119.8, 119.9, 120.0, 120.1, 120.2, 120.3, 120.4, 120.6, 120.8, 121.0,
       121.3, 121.6, 122.0, 122.4, 122.8, 123.3, 123.9, 124.4, 124.9, 125.5, 126.1, 126.8],
 ARRAY[1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.8, 1.9, 2.1, 2.3, 2.5, 2.8,
       3.1, 3.5, 3.9, 4.4, 4.9, 5.5, 6.2, 6.9, 7.7, 8.6, 9.6, 10.7]),

-- Chamber-3：日系 B 批化學液，本體完全正常，但第 7 片與第 19 片探針接觸不良打出 158.2 / 161.6 nm 髒值
('CH-3', 'CHEM-B',
 ARRAY[120.0, 120.2, 119.9, 120.1, 120.3, 119.8, 158.2, 120.1, 120.0, 120.2, 119.9, 120.1,
       120.0, 120.3, 119.8, 120.1, 120.2, 119.9, 161.6, 120.0, 120.1, 120.2, 119.9, 120.0],
 ARRAY[1.2, 1.3, 1.2, 1.3, 1.4, 1.1, 1.3, 1.2, 1.2, 1.3, 1.1, 1.3,
       1.2, 1.4, 1.1, 1.3, 1.3, 1.2, 1.2, 1.3, 1.2, 1.3, 1.1, 1.2]),

-- Chamber-4：日系 B 批化學液，正常穩定
('CH-4', 'CHEM-B',
 ARRAY[120.1, 119.9, 120.2, 120.0, 120.3, 119.8, 120.1, 120.0, 120.2, 119.9, 120.1, 120.0,
       120.2, 119.8, 120.1, 120.0, 120.3, 119.9, 120.1, 120.2, 120.0, 119.9, 120.1, 120.0],
 ARRAY[1.2, 1.1, 1.3, 1.2, 1.4, 1.1, 1.2, 1.2, 1.3, 1.1, 1.2, 1.2,
       1.3, 1.1, 1.2, 1.2, 1.4, 1.1, 1.2, 1.3, 1.2, 1.1, 1.2, 1.2]);

-- 2. 12 點晶圓徑向剖面指紋庫（中心到邊緣 12 個量測點偏差值 nm）
CREATE TABLE fault_fingerprints (
    signature_id text PRIMARY KEY,
    description  text NOT NULL,
    profile_nm   double precision[] NOT NULL
);

INSERT INTO fault_fingerprints VALUES
('OBS_CH2_FAIL',    '本次 CH-2 異常批 12 點徑向剖面',
 ARRAY[0.2, 0.3, 0.5, 0.8, 1.2, 1.7, 2.3, 3.0, 3.8, 4.6, 5.5, 6.4]),
('RF_MATCHER_DRIFT','歷史故障：RF 匹配箱電容老化（邊緣電場過強）',
 ARRAY[0.2, 0.3, 0.5, 0.9, 1.3, 1.8, 2.4, 3.1, 3.9, 4.7, 5.6, 6.5]),
('GAS_FLOW_CLOG',   '歷史故障：氣體噴淋頭堵塞（中心偏深、邊緣偏淺）',
 ARRAY[5.8, 5.2, 4.5, 3.6, 2.7, 1.9, 1.2, 0.7, 0.4, 0.2, 0.1, 0.1]),
('CHUCK_TEMP_TILT', '歷史故障：靜電吸盤溫控傾斜（對稱雙端微飄）',
 ARRAY[2.5, 1.8, 1.1, 0.6, 0.3, 0.2, 0.3, 0.6, 1.1, 1.8, 2.5, 3.2]);

-- 3. CH-2 更換 RF 匹配箱電容後複測（24 片）
CREATE TABLE ch2_post_fix (
    depths_nm double precision[] NOT NULL,
    zone_weights double precision[] NOT NULL
);

INSERT INTO ch2_post_fix VALUES (
 ARRAY[120.0, 120.1, 119.9, 120.2, 120.0, 119.8, 120.1, 120.0, 119.9, 120.2, 120.1, 120.0,
       119.9, 120.1, 120.2, 120.0, 119.8, 120.1, 120.0, 119.9, 120.1, 120.0, 120.2, 120.0],
 ARRAY[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0,
       1.5, 1.5, 1.5, 1.5, 1.5, 1.5, 2.0, 2.0, 2.0, 2.0, 2.0, 2.0]
);

\echo '=== Q1: shihu_summary / trimmed_mean / iqr / mad — 平均數在說謊 ==='
SELECT
    c.chamber_id,
    c.chem_batch,
    round(s.mean::numeric, 3) AS mean_nm,
    round(s.median::numeric, 3) AS median_nm,
    round(shihu_trimmed_mean(c.depths_nm, 0.1)::numeric, 3) AS trimmed10_nm,
    round(s.stddev_samp::numeric, 3) AS stddev_nm,
    round(shihu_iqr(c.depths_nm)::numeric, 3) AS iqr_nm,
    round(shihu_mad(c.depths_nm)::numeric, 3) AS mad_nm,
    round(s.max::numeric, 2) AS max_nm
FROM chamber_runs c
CROSS JOIN LATERAL shihu_summary(c.depths_nm) s
ORDER BY c.chamber_id;

\echo '=== Q2: heixiong_outliers_iqr & heixiong_outliers_mad — 抓出 CH-3 探針髒值 ==='
SELECT 'IQR' AS method, idx, round(val::numeric, 2) AS val_nm, bound AS detail
FROM chamber_runs, LATERAL heixiong_outliers_iqr(depths_nm, 1.5)
WHERE chamber_id = 'CH-3'
UNION ALL
SELECT 'MAD' AS method, idx, round(val::numeric, 2) AS val_nm,
       'mod_z=' || round(mod_zscore::numeric, 2) AS detail
FROM chamber_runs, LATERAL heixiong_outliers_mad(depths_nm, 3.5)
WHERE chamber_id = 'CH-3'
ORDER BY method, idx;

\echo '=== Q3: heixiong_welch_t vs heixiong_mann_whitney — 還日系 B 批化學液清白 ==='
WITH cleaned AS (
    SELECT
        (SELECT depths_nm FROM chamber_runs WHERE chamber_id = 'CH-1') AS chem_a_ch1,
        (SELECT depths_nm FROM chamber_runs WHERE chamber_id = 'CH-3') AS chem_b_ch3_raw,
        (SELECT array_agg(v ORDER BY ord)
         FROM chamber_runs, unnest(depths_nm) WITH ORDINALITY AS t(v, ord)
         WHERE chamber_id = 'CH-3' AND v < 150.0) AS chem_b_ch3_clean
)
SELECT 'CH-1(A) vs CH-3(B) 含髒值 Welch t' AS test_case,
       round(mean1::numeric, 3) AS m1, round(mean2::numeric, 3) AS m2,
       round(t_stat::numeric, 3) AS stat, round(p_value::numeric, 4) AS p_val
FROM cleaned, LATERAL heixiong_welch_t(chem_a_ch1, chem_b_ch3_raw)
UNION ALL
SELECT 'CH-1(A) vs CH-3(B) 含髒值 Mann-Whitney' AS test_case,
       n1::numeric, n2::numeric,
       round(z_stat::numeric, 3), round(p_value::numeric, 4)
FROM cleaned, LATERAL heixiong_mann_whitney(chem_a_ch1, chem_b_ch3_raw)
UNION ALL
SELECT 'CH-1(A) vs CH-3(B) 去髒值 Welch t' AS test_case,
       round(mean1::numeric, 3), round(mean2::numeric, 3),
       round(t_stat::numeric, 3), round(p_value::numeric, 4)
FROM cleaned, LATERAL heixiong_welch_t(chem_a_ch1, chem_b_ch3_clean);

\echo '=== Q4: shihu_percentiles & shihu_histogram — 抓出 CH-2 右偏超標尾巴 ==='
SELECT
    chamber_id,
    ARRAY(SELECT round(x::numeric, 2) FROM unnest(shihu_percentiles(depths_nm, ARRAY[0.05, 0.25, 0.50, 0.75, 0.95])) x) AS p05_25_50_75_95
FROM chamber_runs
ORDER BY chamber_id;

SELECT bin_index, round(bin_low::numeric, 2) AS low_nm, round(bin_high::numeric, 2) AS high_nm,
       count, round(proportion::numeric, 3) AS prop
FROM chamber_runs, LATERAL shihu_histogram(depths_nm, 5, 119.5, 127.0)
WHERE chamber_id = 'CH-2'
ORDER BY bin_index;

\echo '=== Q5: Pearson vs Spearman vs Kendall — 鎖定 CH-2 RF 反射功率單調漂移 ==='
WITH ch2_plus_noise AS (
    -- 模擬原始報表裡混入 2 筆極端雜訊時，Pearson 被拉歪但 Spearman/Kendall 依然穩如泰山
    SELECT
        depths_nm,
        rf_reflect_w,
        depths_nm || ARRAY[119.6, 119.8] AS depths_noisy,
        rf_reflect_w || ARRAY[28.0, 32.0] AS rf_noisy
    FROM chamber_runs WHERE chamber_id = 'CH-2'
)
SELECT
    round(heixiong_corr(rf_reflect_w, depths_nm)::numeric, 4) AS clean_pearson,
    round(heixiong_spearman(rf_reflect_w, depths_nm)::numeric, 4) AS clean_spearman,
    round(heixiong_kendall(rf_reflect_w, depths_nm)::numeric, 4) AS clean_kendall,
    round(heixiong_corr(rf_noisy, depths_noisy)::numeric, 4) AS noisy_pearson,
    round(heixiong_spearman(rf_noisy, depths_noisy)::numeric, 4) AS noisy_spearman,
    round(heixiong_kendall(rf_noisy, depths_noisy)::numeric, 4) AS noisy_kendall
FROM ch2_plus_noise;

\echo '=== Q6: heixiong_ols & heixiong_ols_predict — 反推 RF 反射功率紅線 ==='
SELECT
    o.n,
    round(o.slope::numeric, 4) AS slope_nm_per_w,
    round(o.intercept::numeric, 3) AS intercept_nm,
    round(o.r2::numeric, 4) AS r2,
    round(o.residual_stddev::numeric, 3) AS resid_sd,
    round(heixiong_ols_predict(c.depths_nm, c.rf_reflect_w, 5.5)::numeric, 2) AS pred_at_5_5w,
    round(heixiong_ols_predict(c.depths_nm, c.rf_reflect_w, 6.0)::numeric, 2) AS pred_at_6_0w,
    round(((123.5 - o.intercept) / o.slope)::numeric, 2) AS spec_limit_rf_w
FROM chamber_runs c
CROSS JOIN LATERAL heixiong_ols(c.depths_nm, c.rf_reflect_w) o
WHERE c.chamber_id = 'CH-2';

\echo '=== Q7: heixiong_cosine_sim & heixiong_l2_distance — 12 點徑向指紋比對 ==='
WITH obs AS (
    SELECT profile_nm FROM fault_fingerprints WHERE signature_id = 'OBS_CH2_FAIL'
)
SELECT
    f.signature_id,
    f.description,
    round(heixiong_cosine_sim(obs.profile_nm, f.profile_nm)::numeric, 6) AS cosine_sim,
    round(heixiong_l2_distance(obs.profile_nm, f.profile_nm)::numeric, 3) AS l2_dist
FROM fault_fingerprints f, obs
WHERE f.signature_id <> 'OBS_CH2_FAIL'
ORDER BY l2_dist ASC;

\echo '=== Q8: 更換 RF 匹配箱電容後複測（shihu_weighted_mean + heixiong_mann_whitney） ==='
SELECT
    round(shihu_mean(p.depths_nm)::numeric, 3) AS post_mean_nm,
    round(shihu_weighted_mean(p.depths_nm, p.zone_weights)::numeric, 3) AS post_weighted_nm,
    round(shihu_median(p.depths_nm)::numeric, 3) AS post_median_nm,
    round(shihu_iqr(p.depths_nm)::numeric, 3) AS post_iqr_nm,
    round(mw.z_stat::numeric, 3) AS pre_vs_post_mw_z,
    round(mw.p_value::numeric, 6) AS pre_vs_post_mw_p
FROM ch2_post_fix p
JOIN chamber_runs c ON c.chamber_id = 'CH-2'
CROSS JOIN LATERAL heixiong_mann_whitney(c.depths_nm, p.depths_nm) mw;
