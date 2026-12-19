-- =============================================================================
-- Book 9: 《合歡線上的兩張地圖》
-- PostgreSQL 19.0 Live Verification Script
-- Extensions: shanyang 0.1.0 (public, Rust/pgrx) vs shanyang_portable 0.1.0 (sp_fs, pure PL/pgSQL)
-- =============================================================================
\pset pager off
\timing off
\set ON_ERROR_STOP on

BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

SELECT version() AS pg_version;
SELECT extname, extversion, n.nspname AS schema_name
FROM pg_extension e
JOIN pg_namespace n ON n.oid = e.extnamespace
WHERE extname IN ('shanyang', 'shanyang_portable')
ORDER BY extname;

-- Verify all 16 functions are IMMUTABLE, STRICT, PARALLEL SAFE in both schemas
SELECT n.nspname AS schema_name,
       count(*) AS fn_count,
       count(*) FILTER (WHERE p.provolatile = 'i' AND p.proparallel = 's' AND p.proisstrict) AS pure_immutable_parallel_strict
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname IN ('public', 'sp_fs')
  AND p.proname LIKE 'shanyang_%'
GROUP BY n.nspname
ORDER BY n.nspname;

-- =============================================================================
-- SCENARIO 1: Messy Taiwan mountain/rural & legacy county addresses
--   shanyang_parse_tw_address, shanyang_normalize_tw_address, shanyang_tw_address_key,
--   shanyang_tw_city_normalize, shanyang_tw_cn_to_int, shanyang_tw_int_to_cn
-- =============================================================================
\echo '=== SCENARIO 1: TW ADDRESS PARSING & NORMALIZATION ==='
WITH raw_depots(source_sys, raw_addr) AS (
  VALUES
    ('農會名冊', '南投縣仁愛鄉大同村仁和路２１０號'),
    ('車隊派單', '南投縣仁愛鄉大同村仁和路二百一十號'),
    ('水保圖資', '546南投縣仁愛鄉大同村仁和路210號'),
    ('舊制農產', '台中縣和平鄉東關路1段138號'),
    ('新制集貨', '臺中市和平區東關路一段１３８號'),
    ('離島供應', '台北縣板橋市文化路二段廿一號地下一樓'),
    ('新制供應', '新北市板橋區文化路2段21號B1'),
    ('花蓮站點', '花蓮縣秀林鄉富世村天祥路18號2樓之1')
)
SELECT
  source_sys,
  raw_addr,
  public.shanyang_normalize_tw_address(raw_addr) AS norm_addr,
  public.shanyang_tw_address_key(raw_addr) AS addr_key,
  public.shanyang_parse_tw_address(raw_addr)->>'city' AS city,
  public.shanyang_parse_tw_address(raw_addr)->>'district' AS district,
  public.shanyang_parse_tw_address(raw_addr)->>'road' AS road,
  public.shanyang_parse_tw_address(raw_addr)->>'section' AS section,
  public.shanyang_parse_tw_address(raw_addr)->>'number' AS num,
  public.shanyang_parse_tw_address(raw_addr)->>'floor' AS flr
FROM raw_depots;

-- Confirm deduplication count: 8 raw rows collapse to 4 unique physical depots
WITH raw_depots(raw_addr) AS (
  VALUES
    ('南投縣仁愛鄉大同村仁和路２１０號'),
    ('南投縣仁愛鄉大同村仁和路二百一十號'),
    ('546南投縣仁愛鄉大同村仁和路210號'),
    ('台中縣和平鄉東關路1段138號'),
    ('臺中市和平區東關路一段１３８號'),
    ('台北縣板橋市文化路二段廿一號地下一樓'),
    ('新北市板橋區文化路2段21號B1'),
    ('花蓮縣秀林鄉富世村天祥路18號2樓之1')
)
SELECT count(*) AS raw_rows,
       count(DISTINCT public.shanyang_tw_address_key(raw_addr)) AS unique_depots
FROM raw_depots;

-- =============================================================================
-- SCENARIO 2: TWD97 TM2 121° <-> WGS84 on mountain stations + 119° offshore trap
--   shanyang_wgs84_to_twd97, shanyang_twd97_to_wgs84
-- =============================================================================
\echo '=== SCENARIO 2: TWD97 TM2 121/119 <-> WGS84 CONVERSION ==='
WITH stations(code, name, lat, lon, zone) AS (
  VALUES
    ('PL01', '埔里冷鏈總站',     23.966300, 120.966900, 121),
    ('WS02', '霧社集貨站',       24.022600, 121.132800, 121),
    ('CJ03', '清境高冷蔬菜站',   24.058100, 121.162800, 121),
    ('LS04', '梨山物資中繼站',   24.256200, 121.248900, 121),
    ('TX05', '花蓮天祥防災站',   24.181800, 121.495000, 121),
    ('MG06', '澎湖馬公離島站',   23.569600, 119.566400, 119),
    ('KM07', '金門金城離島站',   24.432900, 118.318600, 119)
),
converted AS (
  SELECT
    code, name, lat, lon, zone,
    public.shanyang_wgs84_to_twd97(lat, lon, zone) AS tm2
  FROM stations
),
roundtrip AS (
  SELECT
    code, name, zone,
    lat AS orig_lat, lon AS orig_lon,
    (tm2->>'x')::float8 AS tm2_x,
    (tm2->>'y')::float8 AS tm2_y,
    public.shanyang_twd97_to_wgs84((tm2->>'x')::float8, (tm2->>'y')::float8, zone) AS back
  FROM converted
)
SELECT
  code, name, zone,
  tm2_x, tm2_y,
  (back->>'lat')::float8 AS rt_lat,
  (back->>'lon')::float8 AS rt_lon,
  round(public.shanyang_haversine_m(orig_lat, orig_lon, (back->>'lat')::float8, (back->>'lon')::float8)::numeric, 6) AS rt_err_m
FROM roundtrip
ORDER BY code;

-- Offshore 119° vs 121° zone trap demonstration (Penghu Magong & Kinmen Jincheng)
WITH offshore(code, name, lat, lon) AS (
  VALUES
    ('MG06', '澎湖馬公離島站', 23.569600, 119.566400),
    ('KM07', '金門金城離島站', 24.432900, 118.318600)
),
tm2_119 AS (
  SELECT code, name, lat, lon,
         public.shanyang_wgs84_to_twd97(lat, lon, 119) AS real_119
  FROM offshore
)
SELECT
  code, name,
  (real_119->>'x')::float8 AS tm2_119_x,
  (real_119->>'y')::float8 AS tm2_119_y,
  (public.shanyang_twd97_to_wgs84((real_119->>'x')::float8, (real_119->>'y')::float8, 121)->>'lat')::float8 AS wrong_zone121_lat,
  (public.shanyang_twd97_to_wgs84((real_119->>'x')::float8, (real_119->>'y')::float8, 121)->>'lon')::float8 AS wrong_zone121_lon,
  round(public.shanyang_haversine_m(
    lat, lon,
    (public.shanyang_twd97_to_wgs84((real_119->>'x')::float8, (real_119->>'y')::float8, 121)->>'lat')::float8,
    (public.shanyang_twd97_to_wgs84((real_119->>'x')::float8, (real_119->>'y')::float8, 121)->>'lon')::float8
  )::numeric, 1) AS drift_err_m
FROM tm2_119;

-- =============================================================================
-- SCENARIO 3: Taiwan bounds check & DMS to decimal degrees
--   shanyang_tw_in_bounds, shanyang_dms_to_dd
-- =============================================================================
\echo '=== SCENARIO 3: TAIWAN BOUNDS & DMS TO DECIMAL DEGREES ==='
WITH telemetry(truck_id, label, lat, lon) AS (
  VALUES
    ('TRK-01', '埔里總站正常',      23.966300, 120.966900),
    ('TRK-02', '金門離島正常',      24.432900, 118.318600),
    ('TRK-03', 'GPS 斷訊歸零',       0.000000,   0.000000),
    ('TRK-04', '經緯度寫反',       121.132800,  24.022600),
    ('TRK-05', '海外漂移異常',      35.676200, 139.650300)
)
SELECT
  truck_id, label, lat, lon,
  public.shanyang_tw_in_bounds(lat, lon) AS in_tw_bounds
FROM telemetry
ORDER BY truck_id;

WITH dms_notes(point_name, dms_lat, dms_lon) AS (
  VALUES
    ('合歡山武嶺觀測點', '24°08''13.2"N', '121°16''32.5"E'),
    ('霧社農會集貨點',   '24°01''21.4"N', '121°07''58.1"E')
)
SELECT
  point_name,
  dms_lat,
  dms_lon,
  round(public.shanyang_dms_to_dd(dms_lat)::numeric, 7) AS dd_lat,
  round(public.shanyang_dms_to_dd(dms_lon)::numeric, 7) AS dd_lon,
  public.shanyang_tw_in_bounds(public.shanyang_dms_to_dd(dms_lat), public.shanyang_dms_to_dd(dms_lon)) AS valid_in_tw
FROM dms_notes;

-- =============================================================================
-- SCENARIO 4: Haversine distance & bearing for mountain dispatch routing
--   shanyang_haversine_m, shanyang_bearing_deg
-- =============================================================================
\echo '=== SCENARIO 4: HAVERSINE DISTANCE & BEARING ==='
WITH routes(from_name, lat1, lon1, to_name, lat2, lon2) AS (
  VALUES
    ('埔里總站', 23.966300, 120.966900, '霧社集貨站',     24.022600, 121.132800),
    ('埔里總站', 23.966300, 120.966900, '清境高冷蔬菜站', 24.058100, 121.162800),
    ('埔里總站', 23.966300, 120.966900, '梨山物資中繼站', 24.256200, 121.248900),
    ('清境站',   24.058100, 121.162800, '花蓮天祥防災站', 24.181800, 121.495000),
    ('梨山站',   24.256200, 121.248900, '花蓮天祥防災站', 24.181800, 121.495000)
)
SELECT
  from_name, to_name,
  round(public.shanyang_haversine_m(lat1, lon1, lat2, lon2)::numeric, 2) AS dist_m,
  round((public.shanyang_haversine_m(lat1, lon1, lat2, lon2) / 1000.0)::numeric, 3) AS dist_km,
  round(public.shanyang_bearing_deg(lat1, lon1, lat2, lon2)::numeric, 2) AS bearing_deg
FROM routes;

-- =============================================================================
-- SCENARIO 5: B-tree bounding box + Generated Column + Expression Index (EXPLAIN)
--   shanyang_bbox_deg, shanyang_geohash_encode, shanyang_tw_address_key
-- =============================================================================
\echo '=== SCENARIO 5: B-TREE BBOX + GENERATED COLUMN + INDEX PLAN ==='
CREATE TEMP TABLE field_pings (
  ping_id   serial PRIMARY KEY,
  truck_id  text NOT NULL,
  raw_addr  text NOT NULL,
  lat       float8 NOT NULL,
  lon       float8 NOT NULL,
  addr_key  text GENERATED ALWAYS AS (public.shanyang_tw_address_key(raw_addr)) STORED,
  gh6       text GENERATED ALWAYS AS (public.shanyang_geohash_encode(lat, lon, 6)) STORED
);

-- Insert 50,000 simulated mountain telemetry pings around central/eastern Taiwan
INSERT INTO field_pings (truck_id, raw_addr, lat, lon)
SELECT
  'TRK-' || lpad(((g % 120) + 1)::text, 3, '0'),
  CASE (g % 3)
    WHEN 0 THEN '南投縣仁愛鄉大同村仁和路210號'
    WHEN 1 THEN '臺中市和平區東關路一段138號'
    ELSE        '花蓮縣秀林鄉富世村天祥路18號'
  END,
  23.50 + ((g * 7919) % 10000) / 10000.0 * 1.10,
  120.70 + ((g * 6271) % 10000) / 10000.0 * 0.95
FROM generate_series(1, 50000) AS g;

CREATE INDEX idx_field_pings_lat_lon ON field_pings (lat, lon);
CREATE INDEX idx_field_pings_gh6 ON field_pings (gh6);
CREATE INDEX idx_field_pings_addr_key ON field_pings (addr_key);
ANALYZE field_pings;

-- Compute 15km bounding box around Wushe (24.0226, 121.1328)
SELECT public.shanyang_bbox_deg(24.022600, 121.132800, 15000.0) AS bbox_15km;

-- Two-stage in-DB spatial query: B-tree coarse filter + exact Haversine filter
WITH b AS (
  SELECT public.shanyang_bbox_deg(24.022600, 121.132800, 15000.0) AS box
),
coarse AS (
  SELECT p.ping_id, p.truck_id, p.lat, p.lon
  FROM field_pings p, b
  WHERE p.lat BETWEEN (b.box->>'min_lat')::float8 AND (b.box->>'max_lat')::float8
    AND p.lon BETWEEN (b.box->>'min_lon')::float8 AND (b.box->>'max_lon')::float8
)
SELECT
  (SELECT count(*) FROM field_pings) AS total_pings,
  count(*) AS bbox_candidates,
  count(*) FILTER (WHERE public.shanyang_haversine_m(24.022600, 121.132800, lat, lon) <= 15000.0) AS within_15km_exact
FROM coarse;

-- Verify index scan plan on (lat, lon) B-tree with literal bbox bounds
EXPLAIN (COSTS OFF)
SELECT ping_id, truck_id
FROM field_pings
WHERE lat BETWEEN 23.887702 AND 24.157498
  AND lon BETWEEN 120.985051 AND 121.280549
  AND public.shanyang_haversine_m(24.022600, 121.132800, lat, lon) <= 15000.0;

-- =============================================================================
-- SCENARIO 6: Ray-casting point-in-polygon geofence (landslide control zone)
--   shanyang_point_in_polygon
-- =============================================================================
\echo '=== SCENARIO 6: RAY-CASTING LANDSLIDE GEOFENCE ==='
-- Define a concave landslide alert polygon along Provincial Highway 14A / Taroko ridge
WITH zone_poly AS (
  SELECT '[
    [24.0800, 121.1800],
    [24.1600, 121.1800],
    [24.1600, 121.3400],
    [24.1200, 121.2800],
    [24.0800, 121.3400]
  ]'::jsonb AS poly
),
vehicles(truck_id, location_note, lat, lon) AS (
  VALUES
    ('TRK-07', '合歡山莊管制區內',   24.1420, 121.2750),
    ('TRK-12', '大禹嶺管制區內',     24.1150, 121.2100),
    ('TRK-19', '凹口山谷安全繞道',   24.1200, 121.3200),
    ('TRK-24', '清境站安全待命',     24.0581, 121.1628),
    ('TRK-31', '警戒邊界線頂點',     24.0800, 121.1800)
)
SELECT
  v.truck_id, v.location_note, v.lat, v.lon,
  public.shanyang_point_in_polygon(v.lat, v.lon, z.poly) AS in_alert_zone
FROM vehicles v, zone_poly z
ORDER BY v.truck_id;

-- =============================================================================
-- SCENARIO 7: Geohash encode/decode for spatial grid aggregation
--   shanyang_geohash_encode, shanyang_geohash_decode
-- =============================================================================
\echo '=== SCENARIO 7: GEOHASH ENCODE/DECODE & GRID CLUSTERING ==='
WITH stations(code, name, lat, lon) AS (
  VALUES
    ('PL01', '埔里冷鏈總站',   23.966300, 120.966900),
    ('WS02', '霧社集貨站',     24.022600, 121.132800),
    ('CJ03', '清境高冷蔬菜站', 24.058100, 121.162800),
    ('LS04', '梨山物資中繼站', 24.256200, 121.248900),
    ('TX05', '花蓮天祥防災站', 24.181800, 121.495000)
)
SELECT
  code, name,
  public.shanyang_geohash_encode(lat, lon, 6) AS gh6,
  public.shanyang_geohash_encode(lat, lon, 7) AS gh7,
  public.shanyang_geohash_decode(public.shanyang_geohash_encode(lat, lon, 7)) AS decoded_gh7
FROM stations
ORDER BY code;

-- Aggregate top 5 densest Geohash-6 cells from the 50,000 simulated pings
SELECT gh6, count(*) AS ping_count
FROM field_pings
GROUP BY gh6
ORDER BY ping_count DESC, gh6
LIMIT 5;

-- =============================================================================
-- SCENARIO 8: Rust shanyang 0.1.0 (public) vs shanyang_portable 0.1.0 (sp_fs) parity
-- =============================================================================
\echo '=== SCENARIO 8: RUST SHANYANG vs SHANYANG_PORTABLE PARITY ==='
WITH parity_checks(check_name, rust_val, portable_val) AS (
  VALUES
    ('normalize_tw_address',
      public.shanyang_normalize_tw_address('台北縣板橋市文化路二段廿一號地下一樓'),
      sp_fs.shanyang_normalize_tw_address('台北縣板橋市文化路二段廿一號地下一樓')),
    ('tw_address_key',
      public.shanyang_tw_address_key('南投縣仁愛鄉大同村仁和路二百一十號'),
      sp_fs.shanyang_tw_address_key('南投縣仁愛鄉大同村仁和路二百一十號')),
    ('twd97_121_puli',
      public.shanyang_wgs84_to_twd97(23.966300, 120.966900, 121)::text,
      sp_fs.shanyang_wgs84_to_twd97(23.966300, 120.966900, 121)::text),
    ('twd97_119_magong',
      public.shanyang_wgs84_to_twd97(23.569600, 119.566400, 119)::text,
      sp_fs.shanyang_wgs84_to_twd97(23.569600, 119.566400, 119)::text),
    ('twd97_to_wgs84_119_kinmen',
      public.shanyang_twd97_to_wgs84(
        (public.shanyang_wgs84_to_twd97(24.432900, 118.318600, 119)->>'x')::float8,
        (public.shanyang_wgs84_to_twd97(24.432900, 118.318600, 119)->>'y')::float8,
        119
      )::text,
      sp_fs.shanyang_twd97_to_wgs84(
        (sp_fs.shanyang_wgs84_to_twd97(24.432900, 118.318600, 119)->>'x')::float8,
        (sp_fs.shanyang_wgs84_to_twd97(24.432900, 118.318600, 119)->>'y')::float8,
        119
      )::text),
    ('dms_to_dd_wuling',
      round(public.shanyang_dms_to_dd('24°08''13.2"N')::numeric, 7)::text,
      round(sp_fs.shanyang_dms_to_dd('24°08''13.2"N')::numeric, 7)::text),
    ('haversine_puli_lishan',
      round(public.shanyang_haversine_m(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text,
      round(sp_fs.shanyang_haversine_m(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text),
    ('bearing_puli_lishan',
      round(public.shanyang_bearing_deg(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text,
      round(sp_fs.shanyang_bearing_deg(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text),
    ('bbox_15km_wushe',
      public.shanyang_bbox_deg(24.022600, 121.132800, 15000.0)::text,
      sp_fs.shanyang_bbox_deg(24.022600, 121.132800, 15000.0)::text),
    ('point_in_polygon_concave',
      public.shanyang_point_in_polygon(24.1200, 121.3200, '[[24.08,121.18],[24.16,121.18],[24.16,121.34],[24.12,121.28],[24.08,121.34]]'::jsonb)::text,
      sp_fs.shanyang_point_in_polygon(24.1200, 121.3200, '[[24.08,121.18],[24.16,121.18],[24.16,121.34],[24.12,121.28],[24.08,121.34]]'::jsonb)::text),
    ('geohash_encode_cj',
      public.shanyang_geohash_encode(24.058100, 121.162800, 7),
      sp_fs.shanyang_geohash_encode(24.058100, 121.162800, 7)),
    ('geohash_decode_cj',
      public.shanyang_geohash_decode(public.shanyang_geohash_encode(24.058100, 121.162800, 7))::text,
      sp_fs.shanyang_geohash_decode(sp_fs.shanyang_geohash_encode(24.058100, 121.162800, 7))::text)
)
SELECT
  check_name,
  (rust_val = portable_val) AS exact_match,
  rust_val
FROM parity_checks;

SELECT
  count(*) AS total_parity_checks,
  count(*) FILTER (WHERE rust_val = portable_val) AS matched_checks
FROM (
  VALUES
    (public.shanyang_normalize_tw_address('台北縣板橋市文化路二段廿一號地下一樓'), sp_fs.shanyang_normalize_tw_address('台北縣板橋市文化路二段廿一號地下一樓')),
    (public.shanyang_tw_address_key('南投縣仁愛鄉大同村仁和路二百一十號'), sp_fs.shanyang_tw_address_key('南投縣仁愛鄉大同村仁和路二百一十號')),
    (public.shanyang_wgs84_to_twd97(23.966300, 120.966900, 121)::text, sp_fs.shanyang_wgs84_to_twd97(23.966300, 120.966900, 121)::text),
    (public.shanyang_wgs84_to_twd97(23.569600, 119.566400, 119)::text, sp_fs.shanyang_wgs84_to_twd97(23.569600, 119.566400, 119)::text),
    (round(public.shanyang_dms_to_dd('24°08''13.2"N')::numeric, 7)::text, round(sp_fs.shanyang_dms_to_dd('24°08''13.2"N')::numeric, 7)::text),
    (round(public.shanyang_haversine_m(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text, round(sp_fs.shanyang_haversine_m(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text),
    (round(public.shanyang_bearing_deg(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text, round(sp_fs.shanyang_bearing_deg(23.966300, 120.966900, 24.256200, 121.248900)::numeric, 6)::text),
    (public.shanyang_bbox_deg(24.022600, 121.132800, 15000.0)::text, sp_fs.shanyang_bbox_deg(24.022600, 121.132800, 15000.0)::text),
    (public.shanyang_point_in_polygon(24.1200, 121.3200, '[[24.08,121.18],[24.16,121.18],[24.16,121.34],[24.12,121.28],[24.08,121.34]]'::jsonb)::text, sp_fs.shanyang_point_in_polygon(24.1200, 121.3200, '[[24.08,121.18],[24.16,121.18],[24.16,121.34],[24.12,121.28],[24.08,121.34]]'::jsonb)::text),
    (public.shanyang_geohash_encode(24.058100, 121.162800, 7), sp_fs.shanyang_geohash_encode(24.058100, 121.162800, 7))
) AS t(rust_val, portable_val);

ROLLBACK;
