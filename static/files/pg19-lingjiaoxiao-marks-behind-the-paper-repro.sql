-- =============================================================================
-- Book 16: 第十六部：紙背後的印記 (lingjiaoxiao-marks-behind-the-paper)
-- Reproducible PostgreSQL 19.0 Verification Suite
-- Extensions: lingjiaoxiao 0.1.1 + baseniao 0.1.0 + shuilu + baibixin
-- All test PDFs are 100% synthetically generated inside PostgreSQL 19.0.
-- =============================================================================

\pset pager off
\timing on

CREATE EXTENSION IF NOT EXISTS lingjiaoxiao;
CREATE EXTENSION IF NOT EXISTS baseniao;
CREATE EXTENSION IF NOT EXISTS shuilu;
CREATE EXTENSION IF NOT EXISTS baibixin;

-- =============================================================================
-- Scenario 1: Multi-Extension Registration & lingjiaoxiao Catalog Contract
-- =============================================================================
\echo '=== SCENARIO 1: EXTENSION VERSIONS & CATALOG CONTRACT ==='
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT extname, extversion
FROM pg_extension
WHERE extname IN ('lingjiaoxiao', 'baseniao', 'shuilu', 'baibixin')
ORDER BY extname;

SELECT
  count(*) AS total_functions,
  count(*) FILTER (WHERE provolatile = 'i') AS immutable_cnt,
  count(*) FILTER (WHERE proparallel = 's') AS parallel_safe_cnt,
  count(*) FILTER (WHERE proisstrict) AS strict_cnt
FROM pg_proc
WHERE proname LIKE 'lingjiaoxiao_%';
COMMIT;

-- =============================================================================
-- Scenario 2: Synthetic Lab PDF Triage (inspect + scan_pages + fonts)
-- =============================================================================
\echo '=== SCENARIO 2: INCOMING PDF TRIAGE (TEXT VS SCAN-ONLY) ==='
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

CREATE TEMP TABLE lab_incoming (
  doc_id text PRIMARY KEY,
  category text NOT NULL,
  pdf_bytes bytea NOT NULL
);

WITH sample_chart AS (
  SELECT baseniao_svg_to_png(
    baseniao_bar_svg(
      ARRAY['pH','COD','BOD','SS'],
      ARRAY[7.1, 42.5, 18.2, 14.0],
      '{"title":"Calibration Check","theme":"okabe_ito"}'::jsonb
    ),
    2.0
  ) AS chart_png
)
INSERT INTO lab_incoming (doc_id, category, pdf_bytes)
SELECT 'CAL-2026-001', 'digital_calibration',
  lingjiaoxiao_pdf_from_text(
    'ICP-MS Calibration Certificate',
    E'Client_UBN: 24536806\nInstrument_ID: ICP-MS-04\nBatch_No: TC-202612-088\nLab_Tech: Lin Zhewei\nCalibration_Result: PASS (R2 = 0.9998)\nDetection_Limit_Pb: 0.0005 mg/L',
    '{"author":"Vendor Calibration Bot","creator":"Instrument Suite v4.2"}'::jsonb
  )
UNION ALL
SELECT 'SCAN-2026-002', 'scanned_sheet',
  lingjiaoxiao_pdf_compose(
    '{"title":"","subtitle":"","footer":"","sections":[{"type":"image","image_index":0,"width_pct":95}]}'::jsonb,
    ARRAY[chart_png]
  )
FROM sample_chart;

SELECT
  doc_id,
  category,
  octet_length(pdf_bytes) AS bytes,
  lingjiaoxiao_pdf_inspect(pdf_bytes)->>'page_count' AS pages,
  (lingjiaoxiao_pdf_scan_pages(pdf_bytes)->>'scan_only_count')::int AS scan_only_pages,
  jsonb_array_length(lingjiaoxiao_pdf_scan_pages(pdf_bytes)->'recommend_ocr_pages') AS ocr_recommended_pages,
  jsonb_array_length(lingjiaoxiao_pdf_fonts(pdf_bytes)) AS font_count,
  lingjiaoxiao_pdf_scan_pages(pdf_bytes) AS scan_detail
FROM lab_incoming
ORDER BY doc_id;
COMMIT;

-- =============================================================================
-- Scenario 3: Diagonal Watermark Detection & Stripping
-- =============================================================================
\echo '=== SCENARIO 3: WATERMARK DETECTION & STRIPPING ==='
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

WITH base_pdf AS (
  SELECT lingjiaoxiao_pdf_from_text(
    'Taichung Effluent Assay #TC-8841',
    E'Client_UBN: 53212539\nSample_Point: Outfall-B2\nCOD: 38.4 mg/L (Limit 100 mg/L)\nBOD5: 14.2 mg/L (Limit 30 mg/L)\nSuspended_Solids: 11.8 mg/L\nStatus: COMPLIANT',
    '{}'::jsonb
  ) AS clean_orig
),
watermarked AS (
  SELECT
    clean_orig,
    lingjiaoxiao_pdf_stamp(
      clean_orig,
      'INTERNAL DRAFT',
      '{"position":"diagonal","opacity":0.25,"color":"#DC2626"}'::jsonb
    ) AS wm_pdf
  FROM base_pdf
),
stripped AS (
  SELECT
    wm_pdf,
    lingjiaoxiao_pdf_strip_watermarks(wm_pdf, '{}'::jsonb) AS stripped_pdf
  FROM watermarked
)
SELECT
  octet_length(wm_pdf) AS wm_bytes,
  octet_length(stripped_pdf) AS stripped_bytes,
  lingjiaoxiao_pdf_detect_watermarks(wm_pdf)->>'has_watermark' AS has_wm_before,
  lingjiaoxiao_pdf_detect_watermarks(stripped_pdf)->>'has_watermark' AS has_wm_after,
  (lingjiaoxiao_pdf_extract_text(stripped_pdf) LIKE '%38.4 mg/L%') AS body_preserved,
  (lingjiaoxiao_pdf_extract_text(stripped_pdf) NOT LIKE '%INTERNAL DRAFT%') AS watermark_removed
FROM stripped;
COMMIT;

-- =============================================================================
-- Scenario 4: Metadata Sanitization Before External Delivery
-- =============================================================================
\echo '=== SCENARIO 4: METADATA SANITIZATION ==='
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

WITH dirty AS (
  SELECT lingjiaoxiao_pdf_from_text(
    'Client Confidential Water Report',
    E'Report_ID: CG-2026-1209\nResult: All heavy metal parameters below EPA regulatory thresholds.',
    '{"author":"Pei-Shan Tsai (Internal QA)","creator":"Chengguang-Internal-MacBookPro","subject":"Draft Review - Do Not Forward"}'::jsonb
  ) AS raw_pdf
),
cleaned AS (
  SELECT
    raw_pdf,
    lingjiaoxiao_pdf_sanitize(raw_pdf, '{}'::jsonb) AS safe_pdf
  FROM dirty
)
SELECT
  lingjiaoxiao_pdf_inspect(raw_pdf)->'metadata' AS metadata_before,
  lingjiaoxiao_pdf_inspect(safe_pdf)->'metadata' AS metadata_after,
  octet_length(raw_pdf) AS raw_bytes,
  octet_length(safe_pdf) AS safe_bytes,
  (lingjiaoxiao_pdf_extract_text(raw_pdf) = lingjiaoxiao_pdf_extract_text(safe_pdf)) AS text_unchanged
FROM cleaned;
COMMIT;

-- =============================================================================
-- Scenario 5: GENERATED ALWAYS AS STORED + KV Extraction + shuilu UBN Check
-- =============================================================================
\echo '=== SCENARIO 5: GENERATED COLUMN + KV EXTRACT + SHUILU UBN VALIDATION ==='
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

CREATE TEMP TABLE lab_archive (
  doc_id text PRIMARY KEY,
  pdf_bytes bytea NOT NULL,
  extracted_text text GENERATED ALWAYS AS (lingjiaoxiao_pdf_extract_text(pdf_bytes)) STORED
);
CREATE INDEX lab_archive_fts_idx ON lab_archive USING gin (to_tsvector('simple', extracted_text));

INSERT INTO lab_archive (doc_id, pdf_bytes) VALUES
  ('DOC-101', lingjiaoxiao_pdf_from_text(
    'Calibration Record A',
    E'Client_UBN: 24536806\nInstrument_ID: GC-MS-02\nBatch_No: B-2026-11A\nParameter: VOCs',
    '{}'::jsonb
  )),
  ('DOC-102', lingjiaoxiao_pdf_from_text(
    'Calibration Record B',
    E'Client_UBN: 53212539\nInstrument_ID: ICP-MS-04\nBatch_No: B-2026-11B\nParameter: Heavy Metals',
    '{}'::jsonb
  )),
  ('DOC-103', lingjiaoxiao_pdf_from_text(
    'Calibration Record C (Typo UBN)',
    E'Client_UBN: 12345671\nInstrument_ID: IC-01\nBatch_No: B-2026-11C\nParameter: Anions',
    '{}'::jsonb
  ));

WITH kv AS (
  SELECT
    doc_id,
    lingjiaoxiao_pdf_extract_kv(pdf_bytes, ARRAY['Client_UBN','Instrument_ID','Batch_No']) AS fields
  FROM lab_archive
)
SELECT
  doc_id,
  fields->>'Client_UBN' AS client_ubn,
  shuilu_tw_ubn_valid(fields->>'Client_UBN') AS ubn_valid,
  fields->>'Instrument_ID' AS instrument_id,
  fields->>'Batch_No' AS batch_no
FROM kv
ORDER BY doc_id;
COMMIT;

-- =============================================================================
-- Scenario 6: Multi-Extension Single-SQL Report Pipeline
--   baibixin (PII Masking) x baseniao (Okabe-Ito + Viridis 2x PNG)
--   x lingjiaoxiao (Compose + SHA-256 Stamp) + Determinism Check
-- =============================================================================
\echo '=== SCENARIO 6: BAIBIXIN x BASENIAO x LINGJIAOXIAO SINGLE-SQL REPORT ==='
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

WITH inspector_masked AS (
  SELECT
    baibixin_mask_tw_name('蔡佩珊') AS masked_name,
    baibixin_mask_tw_phone('0912-345-678') AS masked_phone,
    baibixin_mask_email('peishan.tsai@chengguang-lab.tw') AS masked_email,
    shuilu_tw_ubn_valid('24536806') AS client_ubn_ok
),
charts AS (
  SELECT
    baseniao_svg_to_png(
      baseniao_multi_line_svg(
        ARRAY['Jul','Aug','Sep','Oct','Nov','Dec'],
        '[{"name":"Outfall A (COD)","values":[46.2,44.8,41.5,39.0,37.4,35.8]},
          {"name":"Outfall B (COD)","values":[52.0,49.3,47.1,43.6,40.2,38.4]},
          {"name":"Outfall C (COD)","values":[31.5,30.2,29.8,28.4,27.9,26.5]}]'::jsonb,
        '{"title":"Taichung Industrial Park COD Trend (mg/L, Okabe-Ito)","theme":"okabe_ito","smooth":true}'::jsonb
      ),
      2.0
    ) AS cod_trend_png,
    baseniao_svg_to_png(
      baseniao_heatmap_svg(
        ARRAY['Mon','Tue','Wed','Thu','Fri'],
        ARRAY['06h','12h','18h','24h'],
        '[[11.2,14.5,18.1,12.0],[10.8,15.2,19.4,13.1],[12.4,16.8,21.0,14.2],[11.5,15.0,17.9,12.6],[10.9,14.1,16.5,11.8]]'::jsonb,
        '{"title":"Effluent Turbidity Matrix (NTU, Viridis)","theme":"viridis"}'::jsonb
      ),
      2.0
    ) AS turbidity_png
),
built AS (
  SELECT
    i.masked_name,
    i.masked_phone,
    i.masked_email,
    i.client_ubn_ok,
    octet_length(c.cod_trend_png) AS trend_png_bytes,
    octet_length(c.turbidity_png) AS heatmap_png_bytes,
    lingjiaoxiao_pdf_stamp(
      lingjiaoxiao_pdf_compose(
        jsonb_build_object(
          'title', 'Chengguang Environmental Lab - Monthly Water Quality Report',
          'subtitle', 'Taichung Industrial Park | Colorblind-Friendly Okabe-Ito & Viridis Edition',
          'footer', 'QA Sign-off: ' || i.masked_phone || ' | ' || i.masked_email,
          'sections', jsonb_build_array(
            jsonb_build_object(
              'type', 'callout',
              'title', 'Compliance Summary',
              'text', 'Client UBN 24536806 verified via shuilu. Inspector contact de-identified via baibixin. All outfalls below 100 mg/L COD regulatory threshold.'
            ),
            jsonb_build_object('type', 'heading', 'text', '1. Six-Month COD Trend (Okabe-Ito)', 'level', 1),
            jsonb_build_object('type', 'image', 'image_index', 0, 'width_pct', 92, 'caption', 'Figure 1: COD concentration across Outfalls A/B/C (2x PNG, Okabe-Ito palette).'),
            jsonb_build_object('type', 'page_break'),
            jsonb_build_object('type', 'heading', 'text', '2. Effluent Turbidity Matrix (Viridis)', 'level', 1),
            jsonb_build_object('type', 'image', 'image_index', 1, 'width_pct', 90, 'caption', 'Figure 2: Weekday turbidity profile (2x PNG, Viridis palette).')
          )
        ),
        ARRAY[c.cod_trend_png, c.turbidity_png]
      ),
      'CHENGGUANG QA ARCHIVE',
      '{"position":"footer","include_sha256":true,"include_page_numbers":true,"color":"#0F766E"}'::jsonb
    ) AS report_pdf_run1,
    lingjiaoxiao_pdf_stamp(
      lingjiaoxiao_pdf_compose(
        jsonb_build_object(
          'title', 'Chengguang Environmental Lab - Monthly Water Quality Report',
          'subtitle', 'Taichung Industrial Park | Colorblind-Friendly Okabe-Ito & Viridis Edition',
          'footer', 'QA Sign-off: ' || i.masked_phone || ' | ' || i.masked_email,
          'sections', jsonb_build_array(
            jsonb_build_object(
              'type', 'callout',
              'title', 'Compliance Summary',
              'text', 'Client UBN 24536806 verified via shuilu. Inspector contact de-identified via baibixin. All outfalls below 100 mg/L COD regulatory threshold.'
            ),
            jsonb_build_object('type', 'heading', 'text', '1. Six-Month COD Trend (Okabe-Ito)', 'level', 1),
            jsonb_build_object('type', 'image', 'image_index', 0, 'width_pct', 92, 'caption', 'Figure 1: COD concentration across Outfalls A/B/C (2x PNG, Okabe-Ito palette).'),
            jsonb_build_object('type', 'page_break'),
            jsonb_build_object('type', 'heading', 'text', '2. Effluent Turbidity Matrix (Viridis)', 'level', 1),
            jsonb_build_object('type', 'image', 'image_index', 1, 'width_pct', 90, 'caption', 'Figure 2: Weekday turbidity profile (2x PNG, Viridis palette).')
          )
        ),
        ARRAY[c.cod_trend_png, c.turbidity_png]
      ),
      'CHENGGUANG QA ARCHIVE',
      '{"position":"footer","include_sha256":true,"include_page_numbers":true,"color":"#0F766E"}'::jsonb
    ) AS report_pdf_run2
  FROM inspector_masked i CROSS JOIN charts c
)
SELECT
  masked_name,
  masked_phone,
  masked_email,
  client_ubn_ok,
  trend_png_bytes,
  heatmap_png_bytes,
  octet_length(report_pdf_run1) AS pdf_bytes,
  lingjiaoxiao_pdf_inspect(report_pdf_run1)->>'page_count' AS page_count,
  encode(sha256(report_pdf_run1), 'hex') AS sha256_run1,
  (sha256(report_pdf_run1) = sha256(report_pdf_run2)) AS deterministic_identical
FROM built;
COMMIT;

-- =============================================================================
-- Scenario 7: Parallel Query Benchmark (1,000 Synthetic Lab PDFs)
-- =============================================================================
\echo '=== SCENARIO 7: PARALLEL QUERY BENCHMARK (1,000 PDFs) ==='
CREATE UNLOGGED TABLE bench_pdfs (
  id int PRIMARY KEY,
  site text NOT NULL,
  pdf_bytes bytea NOT NULL
);

WITH templates AS (
  SELECT
    g AS tpl_id,
    lingjiaoxiao_pdf_stamp(
      lingjiaoxiao_pdf_from_text(
        'Lab Assay Report #' || g,
        E'Client_UBN: 24536806\nStation: Taichung-Outfall-' || g || E'\nCOD: ' || (25 + g)::text || E'.4 mg/L\nBOD5: 12.1 mg/L\nStatus: COMPLIANT',
        '{"author":"Lab QA Bot"}'::jsonb
      ),
      'SAMPLE',
      '{"position":"diagonal","opacity":0.2}'::jsonb
    ) AS pdf_bytes
  FROM generate_series(1, 20) AS g
)
INSERT INTO bench_pdfs (id, site, pdf_bytes)
SELECT
  n,
  'SITE-' || lpad(((n - 1) % 20 + 1)::text, 2, '0'),
  t.pdf_bytes
FROM generate_series(1, 1000) AS n
JOIN templates t ON t.tpl_id = ((n - 1) % 20 + 1);

ANALYZE bench_pdfs;

\echo '--- 7A: Single-Worker Baseline (max_parallel_workers_per_gather = 0) ---'
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL max_parallel_workers_per_gather = 0;

EXPLAIN (ANALYZE, BUFFERS)
SELECT
  count(*) AS total_docs,
  sum((lingjiaoxiao_pdf_inspect(pdf_bytes)->>'page_count')::int) AS total_pages,
  sum(length(lingjiaoxiao_pdf_extract_text(pdf_bytes))) AS total_chars
FROM bench_pdfs;
COMMIT;

\echo '--- 7B: 4 Parallel Workers (max_parallel_workers_per_gather = 4) ---'
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL max_parallel_workers_per_gather = 4;
SET LOCAL parallel_tuple_cost = 0;
SET LOCAL parallel_setup_cost = 0;
SET LOCAL min_parallel_table_scan_size = 0;

EXPLAIN (ANALYZE, BUFFERS)
SELECT
  count(*) AS total_docs,
  sum((lingjiaoxiao_pdf_inspect(pdf_bytes)->>'page_count')::int) AS total_pages,
  sum(length(lingjiaoxiao_pdf_extract_text(pdf_bytes))) AS total_chars
FROM bench_pdfs;
COMMIT;

DROP TABLE bench_pdfs;
