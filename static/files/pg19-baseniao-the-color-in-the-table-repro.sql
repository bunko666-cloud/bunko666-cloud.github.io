-- ============================================================================
-- PostgreSQL 19.0 實戰技術小說 第十五部《表裡長出來的顏色》
-- 可重現測試套件：青川冷鏈（雲林斗六／彰化員林農產溫控倉儲與冷鏈物流）
-- 擴充套件：八色鳥 baseniao 0.1.0（純 Rust / pgrx 0.19.5，零外部 C 與系統字型依賴）
-- 涵蓋：7 大故事場景 × 16 支 IMMUTABLE STRICT PARALLEL SAFE 函式 × 4 Workers 平行出圖
-- ============================================================================
\set ON_ERROR_STOP on
\pset pager off

BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

CREATE EXTENSION IF NOT EXISTS baseniao;

-- 確認版本與 16 支函式契約（IMMUTABLE + STRICT + PARALLEL SAFE）
SELECT version();

SELECT count(*) AS total_functions,
       count(*) FILTER (WHERE provolatile = 'i' AND proparallel = 's' AND proisstrict) AS contract_ok
  FROM pg_proc
 WHERE proname LIKE 'baseniao_%';

-- ============================================================================
-- 場景 1：四座冷藏庫每週溫感器趨勢（baseniao_multi_line_svg + baseniao_svg_to_png）
-- 對照標準主題 pitta_nympha 與色盲友善主題 okabe_ito（scale = 2.0），檢核 PNG 魔術位元組
-- ============================================================================
WITH weekly_temps AS (
    SELECT
        ARRAY['Mon','Tue','Wed','Thu','Fri','Sat','Sun'] AS days,
        '[
          {"name":"Chiller-01 (Douliu Leafy)","values":[2.1,2.2,2.4,2.3,2.5,2.2,2.1]},
          {"name":"Chiller-02 (Yuanlin Fruit)","values":[4.0,4.2,4.1,4.3,4.4,4.2,4.0]},
          {"name":"Chiller-03 (Root Crops)","values":[2.8,3.0,3.1,5.8,3.6,2.9,2.7]},
          {"name":"Chiller-04 (Quick Freeze)","values":[-18.2,-18.0,-18.1,-17.8,-18.0,-18.3,-18.1]}
        ]'::jsonb AS series
),
rendered AS (
    SELECT
        'pitta_nympha' AS theme,
        baseniao_multi_line_svg(
            days, series,
            '{"title":"Qingchuan Cold-Room Weekly Temp (pitta_nympha)","x_label":"Day","y_label":"Temp (C)","theme":"pitta_nympha","width":860,"height":460}'::jsonb
        ) AS svg
      FROM weekly_temps
    UNION ALL
    SELECT
        'okabe_ito' AS theme,
        baseniao_multi_line_svg(
            days, series,
            '{"title":"Qingchuan Cold-Room Weekly Temp (Okabe-Ito Colorblind-Safe)","x_label":"Day","y_label":"Temp (C)","theme":"okabe_ito","width":860,"height":460}'::jsonb
        ) AS svg
      FROM weekly_temps
)
SELECT
    theme,
    length(svg) AS svg_chars,
    octet_length(baseniao_svg_to_png(svg, 2.0)) AS png_bytes_2x,
    encode(substring(baseniao_svg_to_png(svg, 2.0) FROM 1 FOR 4), 'hex') AS png_magic_hex,
    encode(substring(baseniao_svg_to_png(svg, 2.0) FROM 1 FOR 4), 'hex') = '89504e47' AS is_valid_png
  FROM rendered
 ORDER BY theme;

-- ============================================================================
-- 場景 2：碼頭開門頻率與庫位負載熱力圖（baseniao_heatmap_svg：viridis vs ukiyoe）
-- 驗證感知均勻連續色階 viridis（色盲與黑白列印皆保持單調明暗順序）與浮世繪風格 ukiyoe
-- ============================================================================
WITH bay_load AS (
    SELECT
        ARRAY['Mon','Tue','Wed','Thu','Fri','Sat','Sun'] AS row_labels,
        ARRAY['00-04','04-08','08-12','12-16','16-20','20-24'] AS col_labels,
        '[
          [14, 62, 88, 54, 71, 22],
          [12, 65, 91, 58, 74, 24],
          [15, 68, 95, 61, 79, 26],
          [18, 72, 98, 66, 84, 30],
          [20, 76, 99, 70, 90, 35],
          [25, 58, 74, 49, 62, 28],
          [11, 34, 45, 31, 40, 18]
        ]'::jsonb AS matrix
)
SELECT
    t.theme,
    length(svg) AS svg_chars,
    octet_length(baseniao_svg_to_png(svg, 2.0)) AS png_bytes_2x,
    position('<svg' IN svg) = 1 AND right(svg, 6) = '</svg>' AS valid_svg
  FROM bay_load,
       LATERAL (VALUES
           ('viridis', baseniao_heatmap_svg(row_labels, col_labels, matrix, '{"title":"Cold-Bay Door & Load Intensity (Viridis)","theme":"viridis","color_bar":true,"width":840,"height":460}'::jsonb)),
           ('ukiyoe',  baseniao_heatmap_svg(row_labels, col_labels, matrix, '{"title":"Cold-Bay Door & Load Intensity (Ukiyoe)","theme":"ukiyoe","color_bar":true,"width":840,"height":460}'::jsonb))
       ) AS t(theme, svg);

-- ============================================================================
-- 場景 3：合作農場每週出貨量、車隊分布、驗收漏斗與冷鏈車班時間軸
-- 涵蓋：baseniao_bar_svg, baseniao_grouped_bar_svg, baseniao_pie_svg,
--       baseniao_funnel_svg, baseniao_timeline_svg
-- ============================================================================
WITH charts AS (
    SELECT 'bar' AS chart_type, 'pitta_blue_winged' AS theme,
           baseniao_bar_svg(
               ARRAY['Xiluo','Douliu','Yuanlin','Erlin','Gukeng'],
               ARRAY[42.5, 31.8, 28.4, 24.0, 19.6],
               '{"title":"Weekly Produce Shipments by Township (Tons)","theme":"pitta_blue_winged","show_values":true}'::jsonb
           ) AS svg
    UNION ALL
    SELECT 'grouped_bar', 'washi',
           baseniao_grouped_bar_svg(
               ARRAY['W45','W46','W47','W48'],
               '[
                 {"name":"Supermarket Chain","values":[64,68,72,75]},
                 {"name":"Wholesale Market","values":[48,45,50,52]},
                 {"name":"Direct Farm Box","values":[18,21,24,29]}
               ]'::jsonb,
               '{"title":"Weekly Tonnage by Channel","mode":"grouped","theme":"washi","show_values":true}'::jsonb
           )
    UNION ALL
    SELECT 'pie', 'matcha',
           baseniao_pie_svg(
               ARRAY['Chilled 2-4C','Frozen -18C','Ambient Produce','Mixed Multi-Temp'],
               ARRAY[52.0, 24.0, 14.0, 10.0],
               '{"title":"Fleet Dispatch Share by Temp Zone","theme":"matcha","donut":true}'::jsonb
           )
    UNION ALL
    SELECT 'funnel', 'seaborn_muted',
           baseniao_funnel_svg(
               ARRAY['Farm Harvest Logged','Pre-Cool Accepted','Temp-Sealed Dispatch','Store Dock Scan','Zero-Claim Closed'],
               ARRAY[1240.0, 1198.0, 1185.0, 1169.0, 1154.0],
               '{"title":"Cold-Chain Quality Pass Funnel (Weekly Lots)","theme":"seaborn_muted"}'::jsonb
           )
    UNION ALL
    SELECT 'timeline', 'sumi',
           baseniao_timeline_svg(
               '[
                 {"label":"Xiluo Pre-Cool","start":4.0,"end":6.5,"group":"Origin"},
                 {"label":"Douliu Hub Sort","start":6.5,"end":9.0,"group":"Hub"},
                 {"label":"Taichung Route A","start":9.0,"end":12.5,"group":"Delivery"},
                 {"label":"Taipei Night Trunk","start":10.5,"end":15.5,"group":"Delivery"}
               ]'::jsonb,
               '{"title":"Daily Cold-Chain Dispatch Timeline (Hour)","theme":"sumi"}'::jsonb
           )
)
SELECT
    chart_type,
    theme,
    length(svg) AS svg_chars,
    octet_length(baseniao_svg_to_png(svg, 1.5)) AS png_bytes_1_5x,
    position('<svg' IN svg) = 1 AND right(svg, 6) = '</svg>' AS valid_svg
  FROM charts
 ORDER BY chart_type;

-- ============================================================================
-- 場景 4：庫溫與壓縮機耗電迴歸、開門回溫直方圖、四座冷庫箱型圖
-- 涵蓋：baseniao_scatter_svg (regression: true), baseniao_hist_svg, baseniao_boxplot_svg
-- ============================================================================
WITH diag_charts AS (
    SELECT 'scatter_ols' AS chart_type, 'washi' AS theme,
           baseniao_scatter_svg(
               ARRAY[18.0,20.5,22.0,24.0,26.5,28.0,30.0,31.5,33.0,34.5],
               ARRAY[112.0,121.5,129.0,138.4,151.2,160.8,172.5,180.1,189.4,198.0],
               '{"title":"Ambient Temp vs Chiller Power Draw (OLS)","x_label":"Ambient Temp (C)","y_label":"Power (kW)","regression":true,"theme":"washi"}'::jsonb
           ) AS svg
    UNION ALL
    SELECT 'histogram', 'aizome',
           baseniao_hist_svg(
               ARRAY[1.8,2.0,2.1,2.2,2.2,2.3,2.4,2.5,2.5,2.6,2.7,2.8,2.9,3.1,3.2,3.4,3.8,4.1,5.6,5.8],
               8,
               '{"title":"Chiller-03 Hourly Temperature Distribution (C)","theme":"aizome"}'::jsonb
           )
    UNION ALL
    SELECT 'boxplot', 'seaborn_deep',
           baseniao_boxplot_svg(
               ARRAY['Bay-A','Bay-B','Bay-C','Bay-D'],
               '[
                 [2.0,2.1,2.2,2.3,2.3,2.4,2.5,2.6,3.4],
                 [2.2,2.4,2.5,2.6,2.7,2.8,3.0,3.1,4.8],
                 [1.9,2.0,2.1,2.1,2.2,2.3,2.4,2.5,2.9],
                 [2.5,2.7,2.8,2.9,3.0,3.2,3.5,3.8,5.8]
               ]'::jsonb,
               '{"title":"Cold-Bay Temperature Spread (IQR & Outliers)","y_label":"Temp (C)","theme":"seaborn_deep"}'::jsonb
           )
)
SELECT
    chart_type,
    theme,
    length(svg) AS svg_chars,
    position('R²' IN svg) > 0 OR position('R^2' IN svg) > 0 OR position('y =' IN svg) > 0 AS has_regression_label,
    octet_length(baseniao_svg_to_png(svg, 2.0)) AS png_bytes_2x
  FROM diag_charts
 ORDER BY chart_type;

-- ============================================================================
-- 場景 5：GENERATED ALWAYS AS STORED 迷你走勢圖、Data URI 與不可變 SHA-256 視覺稽核快照
-- 涵蓋：baseniao_sparkline_svg, baseniao_svg_data_uri, baseniao_line_svg, baseniao_svg_to_png
-- ============================================================================
CREATE TEMP TABLE cold_room_audit (
    room_code text PRIMARY KEY,
    report_week text NOT NULL,
    readings float8[] NOT NULL,
    sparkline_svg text GENERATED ALWAYS AS (
        baseniao_sparkline_svg(readings, '{"variant":"area","theme":"okabe_ito","width":140,"height":36}'::jsonb)
    ) STORED,
    sparkline_data_uri text GENERATED ALWAYS AS (
        baseniao_svg_data_uri(
            baseniao_sparkline_svg(readings, '{"variant":"line","theme":"okabe_ito","width":140,"height":36}'::jsonb)
        )
    ) STORED,
    audit_png bytea GENERATED ALWAYS AS (
        baseniao_svg_to_png(
            baseniao_line_svg(
                ARRAY['00h','04h','08h','12h','16h','20h'],
                readings,
                '{"title":"Signed QA Temp Snapshot","theme":"okabe_ito","width":640,"height":320}'::jsonb
            ),
            2.0
        )
    ) STORED,
    audit_sha256 text GENERATED ALWAYS AS (
        encode(
            sha256(
                baseniao_svg_to_png(
                    baseniao_line_svg(
                        ARRAY['00h','04h','08h','12h','16h','20h'],
                        readings,
                        '{"title":"Signed QA Temp Snapshot","theme":"okabe_ito","width":640,"height":320}'::jsonb
                    ),
                    2.0
                )
            ),
            'hex'
        )
    ) STORED
);

INSERT INTO cold_room_audit (room_code, report_week, readings)
VALUES
    ('DL-01', '2026-W48', ARRAY[2.1, 2.2, 2.3, 2.4, 2.2, 2.1]),
    ('DL-03', '2026-W48', ARRAY[2.6, 2.8, 3.1, 5.8, 3.4, 2.7]),
    ('YL-02', '2026-W48', ARRAY[4.0, 4.1, 4.2, 4.3, 4.1, 4.0]);

SELECT
    room_code,
    report_week,
    length(sparkline_svg) AS sparkline_chars,
    left(sparkline_data_uri, 26) AS data_uri_prefix,
    octet_length(audit_png) AS audit_png_bytes,
    left(audit_sha256, 16) AS sha256_prefix
  FROM cold_room_audit
 ORDER BY room_code;

-- 驗證 IMMUTABLE 確定性：重算 DL-03 雜湊值與封存快照完全一致
SELECT
    room_code,
    audit_sha256 = encode(
        sha256(
            baseniao_svg_to_png(
                baseniao_line_svg(
                    ARRAY['00h','04h','08h','12h','16h','20h'],
                    readings,
                    '{"title":"Signed QA Temp Snapshot","theme":"okabe_ito","width":640,"height":320}'::jsonb
                ),
                2.0
            )
        ),
        'hex'
    ) AS snapshot_reproducible
  FROM cold_room_audit
 WHERE room_code = 'DL-03';

-- ============================================================================
-- 場景 6：終端機 psql 一行看圖驗證（base64 PNG 輸出）與主題探索
-- 涵蓋：baseniao_themes(), baseniao_palette('okabe_ito'), baseniao_line_svg + baseniao_svg_to_png
-- ============================================================================
WITH term_png AS (
    SELECT encode(
        baseniao_svg_to_png(
            baseniao_line_svg(
                ARRAY['00h','02h','04h','06h','08h','10h','12h'],
                ARRAY[2.4, 2.5, 2.7, 5.8, 4.9, 3.3, 2.6],
                '{"title":"Chiller DL-03 Overnight Spike (psql imgcat)","theme":"pitta_rainbow","width":720,"height":360}'::jsonb
            ),
            2.0
        ),
        'base64'
    ) AS b64
)
SELECT
    length(b64) AS base64_chars,
    left(b64, 16) AS base64_png_header,
    left(b64, 11) = 'iVBORw0KGgo' AS valid_png_base64
  FROM term_png;

SELECT
    jsonb_array_length(baseniao_themes()) AS total_themes,
    baseniao_palette('okabe_ito')->>'name' AS theme_name,
    baseniao_palette('okabe_ito')->'palette'->>0 AS color_0,
    baseniao_palette('okabe_ito')->'palette'->>1 AS color_1,
    baseniao_palette('okabe_ito')->'palette'->>2 AS color_2,
    baseniao_palette('okabe_ito')->'palette'->>3 AS color_3;

-- ============================================================================
-- 場景 7：大量批次平行出圖（5,000 顆溫感器 Sparkline × 4 Parallel Workers + 批次 PNG）
-- 實測 PostgreSQL 19.0 記憶體內多核平行繪圖效能
-- ============================================================================
CREATE UNLOGGED TABLE sensor_batch_5000 AS
SELECT
    g AS sensor_id,
    'SENSOR-' || lpad(g::text, 4, '0') AS sensor_code,
    ARRAY[
        round((2.2 + sin(g * 0.13) * 0.8)::numeric, 2)::float8,
        round((2.4 + cos(g * 0.17) * 0.9)::numeric, 2)::float8,
        round((2.6 + sin(g * 0.21) * 1.1)::numeric, 2)::float8,
        round((2.8 + cos(g * 0.11) * 1.3)::numeric, 2)::float8,
        round((2.5 + sin(g * 0.19) * 0.7)::numeric, 2)::float8,
        round((2.3 + cos(g * 0.23) * 0.6)::numeric, 2)::float8
    ] AS readings
  FROM generate_series(1, 5000) AS g;

ANALYZE sensor_batch_5000;

SET LOCAL parallel_setup_cost = 0;
SET LOCAL parallel_tuple_cost = 0;
SET LOCAL min_parallel_table_scan_size = 0;
SET LOCAL max_parallel_workers_per_gather = 4;

EXPLAIN (ANALYZE, COSTS OFF)
SELECT
    count(*) AS total_sparklines,
    sum(length(baseniao_sparkline_svg(readings, '{"variant":"area","theme":"okabe_ito"}'::jsonb))) AS total_svg_chars
  FROM sensor_batch_5000;

-- 批次產生 60 家合作農場每週 PNG 報表圖（4 Parallel Workers）
EXPLAIN (ANALYZE, COSTS OFF)
SELECT
    count(*) AS total_farm_pngs,
    sum(octet_length(
        baseniao_svg_to_png(
            baseniao_line_svg(
                ARRAY['Mon','Tue','Wed','Thu','Fri','Sat'],
                readings,
                '{"title":"Weekly Farm Cold-Chain Temp","theme":"okabe_ito","width":600,"height":300}'::jsonb
            ),
            1.5
        )
    )) AS total_png_bytes
  FROM sensor_batch_5000
 WHERE sensor_id <= 60;

ROLLBACK;
