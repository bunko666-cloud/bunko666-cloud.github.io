-- ============================================================================
-- PostgreSQL 19.0 台灣實戰技術小說第十四部：《網址後面的那條尾巴》
-- 台灣獼猴 mihou 0.1.0 × mihou_portable 0.1.0 實戰驗證套件（海風票務）
-- 涵蓋全部 16 支 IMMUTABLE / PARALLEL SAFE / STRICT 函式與七大真實營運場景
-- ============================================================================

\pset pager off
\pset border 2
\timing off

-- ----------------------------------------------------------------------------
-- 場景 1：URL 解析、正規化與中文參數解碼
-- 涵蓋：mihou_url_parse, mihou_url_normalize, mihou_query_params
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 1: URL PARSE, NORMALIZE & QUERY PARAMS ===' AS section;

CREATE TEMP TABLE raw_landing_urls (
    row_id   int PRIMARY KEY,
    label    text NOT NULL,
    raw_url  text NOT NULL
);

INSERT INTO raw_landing_urls (row_id, label, raw_url) VALUES
(1, 'PTT 樂團版貼文（大小寫混用+預設埠+片斷）',
 'HTTPS://Tickets.Haifeng.COM.TW:443/events/2026/../2026/harbor-rock?UTM_SOURCE=PTT&utm_medium=Social&band=%E6%B5%B7%E9%A2%A8%E6%A8%82%E5%9C%98&fbclid=IwAR3xyz#tickets'),
(2, 'Dcard 追星版轉貼（參數順序不同+中文舞台）',
 'https://tickets.haifeng.com.tw/events/2026/harbor-rock?stage=%E5%A4%A7%E6%B8%AF%E7%A2%BC%E9%A0%AD&band=%E6%B5%B7%E9%A2%A8%E6%A8%82%E5%9C%98&utm_source=Dcard'),
(3, 'LINE 群組轉發（同一頁面但帶末尾斜線與重複參數）',
 'https://tickets.haifeng.com.tw/events/2026/harbor-rock?band=%E6%B5%B7%E9%A2%A8%E6%A8%82%E5%9C%98&stage=%E5%A4%A7%E6%B8%AF%E7%A2%BC%E9%A0%AD&utm_source=Dcard#top'),
(4, '市集攤主手打貼錯的無效網址（缺協定）',
 'tickets.haifeng.com.tw/markets/salt-field'),
(5, '合作廠商匯入的損毀網址（含空白）',
 'https://tickets.haifeng.com.tw/events/bad link');

SELECT
    row_id,
    label,
    (mihou_url_parse(raw_url)->>'valid')::boolean AS is_valid,
    mihou_url_parse(raw_url)->>'reason'           AS invalid_reason,
    mihou_url_parse(raw_url)->>'host'             AS host,
    mihou_url_parse(raw_url)->>'path'             AS path,
    mihou_url_normalize(raw_url)                  AS normalized_url,
    mihou_query_params(raw_url)->>'band'          AS band_name,
    mihou_query_params(raw_url)->>'stage'         AS stage_name
FROM raw_landing_urls
ORDER BY row_id;

-- 正規化後，Dcard (row 2) 與 LINE 轉發 (row 3) 自動收斂成同一條標準網址
SELECT
    mihou_url_normalize(raw_url) AS canonical_url,
    count(*)                     AS raw_variants
FROM raw_landing_urls
WHERE (mihou_url_parse(raw_url)->>'valid')::boolean
GROUP BY 1
ORDER BY raw_variants DESC, canonical_url;

COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 2：UTM 歸因、點擊追蹤碼與台灣社群來源分群
-- 涵蓋：mihou_utm_parse, mihou_utm_source_group, mihou_referrer_classify
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 2: UTM ATTRIBUTION & REFERRER CLASSIFICATION ===' AS section;

CREATE TEMP TABLE campaign_clicks (
    click_id    int PRIMARY KEY,
    referrer    text NOT NULL,
    landing_url text NOT NULL,
    tickets_qty int  NOT NULL
);

INSERT INTO campaign_clicks (click_id, referrer, landing_url, tickets_qty) VALUES
(1, 'https://www.ptt.cc/bbs/nmsmusic/M.1765000000.A.html',
    'https://tickets.haifeng.com.tw/events/harbor-rock?UTM_SOURCE=PTT&UTM_MEDIUM=Social&utm_campaign=harbor_2026', 4),
(2, 'https://www.dcard.tw/f/music/p/257890123',
    'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=dcard&utm_medium=referral&utm_campaign=harbor_2026', 3),
(3, 'https://www.plurk.com/p/3g9x12ab',
    'https://tickets.haifeng.com.tw/events/harbor-rock', 2),
(4, '',
    'https://tickets.haifeng.com.tw/events/harbor-rock?UTM_SOURCE=LINE&UTM_MEDIUM=Share&utm_campaign=earlybird_2026', 6),
(5, 'https://l.instagram.com/',
    'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=instagram&utm_medium=paid_social&fbclid=IwAR3abc', 5),
(6, 'https://www.google.com/',
    'https://tickets.haifeng.com.tw/events/harbor-rock?gclid=Cj0KCQ_harbor', 3),
(7, 'https://blog.haifeng.com.tw/lineup-2026',
    'https://tickets.haifeng.com.tw/events/harbor-rock', 2),
(8, '',
    'https://tickets.haifeng.com.tw/events/harbor-rock', 1);

WITH parsed AS (
    SELECT
        click_id,
        tickets_qty,
        mihou_utm_parse(landing_url)                     AS utm,
        mihou_referrer_classify(referrer, landing_url)   AS ref
    FROM campaign_clicks
)
SELECT
    click_id,
    ref->>'relation'                                      AS ref_relation,
    ref->>'referrer_domain'                               AS ref_domain,
    ref->>'channel_group'                                 AS ref_only_channel,
    utm->>'utm_source'                                    AS utm_source,
    utm->>'utm_medium'                                    AS utm_medium,
    (utm->>'has_click_id')::boolean                       AS has_click_id,
    CASE
        WHEN (utm->>'has_utm')::boolean
            THEN mihou_utm_source_group(utm->>'utm_source', COALESCE(utm->>'utm_medium', ''))
        WHEN (utm->>'has_click_id')::boolean AND utm->>'gclid' IS NOT NULL
            THEN 'paid_search'
        WHEN (utm->>'has_click_id')::boolean AND utm->>'fbclid' IS NOT NULL
            THEN 'paid_social'
        ELSE ref->>'channel_group'
    END                                                   AS final_channel,
    tickets_qty
FROM parsed
ORDER BY click_id;

WITH parsed AS (
    SELECT
        tickets_qty,
        mihou_utm_parse(landing_url)                   AS utm,
        mihou_referrer_classify(referrer, landing_url) AS ref
    FROM campaign_clicks
)
SELECT
    CASE
        WHEN (utm->>'has_utm')::boolean
            THEN mihou_utm_source_group(utm->>'utm_source', COALESCE(utm->>'utm_medium', ''))
        WHEN (utm->>'has_click_id')::boolean AND utm->>'gclid' IS NOT NULL
            THEN 'paid_search'
        WHEN (utm->>'has_click_id')::boolean AND utm->>'fbclid' IS NOT NULL
            THEN 'paid_social'
        ELSE ref->>'channel_group'
    END               AS final_channel,
    count(*)          AS clicks,
    sum(tickets_qty)  AS total_tickets
FROM parsed
GROUP BY 1
ORDER BY total_tickets DESC, final_channel;

COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 3：合作夥伴網域與台灣二級後綴解析
-- 涵蓋：mihou_domain_parse, mihou_domain_is_tw
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 3: PARTNER DOMAINS & TAIWAN PUBLIC SUFFIXES ===' AS section;

CREATE TEMP TABLE partner_sites (
    partner_id   int PRIMARY KEY,
    partner_name text NOT NULL,
    host         text NOT NULL
);

INSERT INTO partner_sites (partner_id, partner_name, host) VALUES
(1, '台大熱音社',         'rockclub.ntu.edu.tw'),
(2, '高雄市文化局',       'culture.kcg.gov.tw'),
(3, '海風選物與市集',     'market.haifeng.com.tw'),
(4, '南國獨立音樂廠牌',   'label.southsound.org.tw'),
(5, '東京獨立音樂票務網', 'tickets.indie-jp.co.jp'),
(6, '新加坡巡演協辦方',   'asia.stagepass.com');

SELECT
    partner_id,
    partner_name,
    host,
    mihou_domain_parse(host)->>'subdomain'          AS subdomain,
    mihou_domain_parse(host)->>'registrable_domain' AS registrable_domain,
    mihou_domain_parse(host)->>'public_suffix'      AS public_suffix,
    mihou_domain_is_tw(host)                        AS is_tw_domain,
    -- 對比舊寫法：只取最後兩段，會把台灣 .edu.tw / .gov.tw / .com.tw 全部切錯
    split_part(host, '.', array_length(string_to_array(host, '.'), 1) - 1)
        || '.' || split_part(host, '.', array_length(string_to_array(host, '.'), 1)) AS naive_last_two
FROM partner_sites
ORDER BY partner_id;

SELECT
    mihou_domain_is_tw(host)                   AS is_tw_domain,
    mihou_domain_parse(host)->>'public_suffix' AS public_suffix,
    count(*)                                   AS partner_count
FROM partner_sites
GROUP BY 1, 2
ORDER BY is_tw_domain DESC, public_suffix;

COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 4：搶票爬蟲、搜尋引擎與 App 內建瀏覽器流量健檢
-- 涵蓋：mihou_ua_parse, mihou_ua_is_bot, mihou_ua_device_type
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 4: USER-AGENT, BOT FILTERING & DEVICE BREAKDOWN ===' AS section;

CREATE TEMP TABLE page_visits (
    visit_id   int PRIMARY KEY,
    note       text NOT NULL,
    user_agent text NOT NULL,
    hit_count  int  NOT NULL,
    orders     int  NOT NULL
);

INSERT INTO page_visits (visit_id, note, user_agent, hit_count, orders) VALUES
(1, 'LINE iOS 內建瀏覽器',
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Safari Line/14.19.0',
    1820, 142),
(2, 'Android Chrome 手機樂迷',
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    1540, 118),
(3, 'macOS Chrome 桌機樂迷',
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    960, 89),
(4, 'iPad Safari 平板樂迷',
    'Mozilla/5.0 (iPad; CPU OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1',
    210, 19),
(5, '凌晨搶票 Python 腳本',
    'python-requests/2.32.3',
    4200, 0),
(6, '開賣前監控 curl 腳本',
    'curl/8.7.1',
    1350, 0),
(7, 'Googlebot 搜尋引擎索引',
    'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)',
    680, 0);

SELECT
    visit_id,
    note,
    mihou_ua_is_bot(user_agent)               AS is_bot,
    mihou_ua_device_type(user_agent)          AS device_type,
    mihou_ua_parse(user_agent)->>'browser'    AS browser,
    mihou_ua_parse(user_agent)->>'os'         AS os,
    hit_count,
    orders
FROM page_visits
ORDER BY visit_id;

SELECT
    mihou_ua_is_bot(user_agent)      AS is_bot,
    mihou_ua_device_type(user_agent) AS device_type,
    sum(hit_count)                   AS total_hits,
    sum(orders)                      AS total_orders,
    round(100.0 * sum(orders) / NULLIF(sum(hit_count), 0), 2) AS conversion_pct
FROM page_visits
GROUP BY 1, 2
ORDER BY is_bot, total_hits DESC;

SELECT
    sum(hit_count)                                                     AS raw_total_hits,
    sum(hit_count) FILTER (WHERE NOT mihou_ua_is_bot(user_agent))      AS human_hits,
    sum(orders)                                                        AS total_orders,
    round(100.0 * sum(orders) / sum(hit_count), 2)                     AS naive_conv_pct,
    round(100.0 * sum(orders) / sum(hit_count) FILTER (WHERE NOT mihou_ua_is_bot(user_agent)), 2) AS real_human_conv_pct
FROM page_visits;

COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 5：三代售票與事件編號同欄共存解碼
-- 涵蓋：mihou_id_type, mihou_snowflake_decode, mihou_ulid_decode,
--       mihou_uuid_version, mihou_uuidv7_decode
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 5: MIXED 3-GENERATION ID DECODING ===' AS section;

CREATE TEMP TABLE ticket_events (
    seq_no     int PRIMARY KEY,
    generation text NOT NULL,
    event_ref  text NOT NULL
);

INSERT INTO ticket_events (seq_no, generation, event_ref) VALUES
(1, '一代售票核心（Snowflake）',       '1998012345678901248'),
(2, '二代市集報到系統（ULID）',        '01JFV8M4K2ABCDEFGHJKMNPQRS'),
(3, '三代新版訂單核心（UUIDv7）',      '01941a2b-3c4d-7e5f-8a9b-0c1d2e3f4a5b'),
(4, '早期抽獎活動模組（UUIDv4）',      '550e8400-e29b-41d4-a716-446655440000'),
(5, '攤主手填備註（非標準編號）',      'HF-2026-MANUAL-09');

SELECT
    seq_no,
    generation,
    event_ref,
    mihou_id_type(event_ref) AS detected_type,
    CASE mihou_id_type(event_ref)
        WHEN 'snowflake' THEN mihou_snowflake_decode(event_ref::bigint)->>'timestamp'
        WHEN 'ulid'      THEN mihou_ulid_decode(event_ref)->>'timestamp'
        WHEN 'uuidv7'    THEN mihou_uuidv7_decode(event_ref::uuid)->>'timestamp'
        ELSE NULL
    END AS decoded_utc_timestamp,
    CASE
        WHEN mihou_id_type(event_ref) IN ('uuidv7', 'uuid')
            THEN mihou_uuid_version(event_ref::uuid)
        ELSE NULL
    END AS uuid_ver,
    CASE mihou_id_type(event_ref)
        WHEN 'snowflake' THEN
            'dc=' || (mihou_snowflake_decode(event_ref::bigint)->>'datacenter_id')
            || ',worker=' || (mihou_snowflake_decode(event_ref::bigint)->>'worker_id')
            || ',seq=' || (mihou_snowflake_decode(event_ref::bigint)->>'sequence')
        ELSE NULL
    END AS node_detail
FROM ticket_events
ORDER BY seq_no;

-- 示範 Snowflake 自訂 epoch（例如 2024-01-01T00:00:00Z = 1704067200000 ms）
SELECT
    'twitter_default_epoch' AS mode,
    mihou_snowflake_decode(1998012345678901248)->>'timestamp' AS decoded_ts,
    mihou_snowflake_decode(1998012345678901248)->>'machine_id' AS machine_id
UNION ALL
SELECT
    'custom_epoch_2024_01_01' AS mode,
    mihou_snowflake_decode(395000000000000000, 1704067200000)->>'timestamp' AS decoded_ts,
    mihou_snowflake_decode(395000000000000000, 1704067200000)->>'machine_id' AS machine_id;

COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 6：資料庫原生防線（GENERATED STORED + CHECK + 運算式索引）
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 6: GENERATED COLUMNS, CHECK CONSTRAINTS & EXPRESSION INDEX ===' AS section;

CREATE TEMP TABLE clean_ticket_clicks (
    click_id        serial PRIMARY KEY,
    event_ref       text NOT NULL,
    landing_url     text NOT NULL,
    partner_host    text NOT NULL,
    user_agent      text NOT NULL,
    canonical_url   text GENERATED ALWAYS AS (mihou_url_normalize(landing_url)) STORED,
    partner_domain  text GENERATED ALWAYS AS (mihou_domain_parse(partner_host)->>'registrable_domain') STORED,
    is_tw_partner   boolean GENERATED ALWAYS AS (mihou_domain_is_tw(partner_host)) STORED,
    is_bot          boolean GENERATED ALWAYS AS (mihou_ua_is_bot(user_agent)) STORED,
    device_type     text GENERATED ALWAYS AS (mihou_ua_device_type(user_agent)) STORED,
    id_format       text GENERATED ALWAYS AS (mihou_id_type(event_ref)) STORED,
    CONSTRAINT chk_valid_url CHECK ((mihou_url_parse(landing_url)->>'valid')::boolean),
    CONSTRAINT chk_known_id  CHECK (mihou_id_type(event_ref) IN ('snowflake', 'ulid', 'uuidv7', 'uuid'))
);

CREATE INDEX idx_clean_clicks_utm_group
    ON clean_ticket_clicks (
        mihou_utm_source_group(
            COALESCE(mihou_utm_parse(landing_url)->>'utm_source', ''),
            COALESCE(mihou_utm_parse(landing_url)->>'utm_medium', '')
        )
    )
    WHERE NOT is_bot;

INSERT INTO clean_ticket_clicks (event_ref, landing_url, partner_host, user_agent) VALUES
('01941a2b-3c4d-7e5f-8a9b-0c1d2e3f4a5b',
 'HTTPS://Tickets.Haifeng.COM.TW:443/events/harbor-rock?UTM_SOURCE=PTT&utm_medium=Social#buy',
 'rockclub.ntu.edu.tw',
 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Safari Line/14.19.0'),
('01JFV8M4K2ABCDEFGHJKMNPQRS',
 'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=dcard&utm_medium=referral',
 'culture.kcg.gov.tw',
 'python-requests/2.32.3');

-- 測試無效網址與非法編號在寫入瞬間被 CHECK 擋下
DO $$
DECLARE
    v_blocked_url boolean := false;
    v_blocked_id  boolean := false;
BEGIN
    BEGIN
        INSERT INTO clean_ticket_clicks (event_ref, landing_url, partner_host, user_agent)
        VALUES ('01JFV8M4K2ABCDEFGHJKMNPQRS', 'not-a-valid-url', 'culture.kcg.gov.tw', 'curl/8.7.1');
    EXCEPTION WHEN check_violation THEN
        v_blocked_url := true;
    END;

    BEGIN
        INSERT INTO clean_ticket_clicks (event_ref, landing_url, partner_host, user_agent)
        VALUES ('BAD-MANUAL-ID', 'https://tickets.haifeng.com.tw/events/harbor-rock', 'culture.kcg.gov.tw', 'curl/8.7.1');
    EXCEPTION WHEN check_violation THEN
        v_blocked_id := true;
    END;

    RAISE NOTICE 'CHECK constraint blocked invalid URL: %, blocked unknown ID: %', v_blocked_url, v_blocked_id;
END $$;

SELECT
    click_id,
    id_format,
    partner_domain,
    is_tw_partner,
    is_bot,
    device_type,
    canonical_url
FROM clean_ticket_clicks
ORDER BY click_id;

COMMIT;

-- ----------------------------------------------------------------------------
-- 場景 7：50,000 筆售票點擊紀錄平行查詢（Parallel Seq Scan + Parallel Aggregate）
-- ----------------------------------------------------------------------------
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 7: 50,000-ROW PARALLEL QUERY IN POSTGRESQL MEMORY ===' AS section;

CREATE TABLE bench_ticket_clicks (
    click_id    int PRIMARY KEY,
    landing_url text NOT NULL,
    user_agent  text NOT NULL
);

INSERT INTO bench_ticket_clicks (click_id, landing_url, user_agent)
SELECT
    g,
    CASE (g % 5)
        WHEN 0 THEN 'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=ptt&utm_medium=social&ref=' || (g % 100)
        WHEN 1 THEN 'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=dcard&utm_medium=referral&ref=' || (g % 100)
        WHEN 2 THEN 'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=line&utm_medium=chat&ref=' || (g % 100)
        WHEN 3 THEN 'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=instagram&utm_medium=paid_social&fbclid=IwAR' || (g % 1000)
        ELSE        'https://tickets.haifeng.com.tw/events/harbor-rock?utm_source=google&utm_medium=cpc&gclid=Cj0K' || (g % 1000)
    END,
    CASE (g % 6)
        WHEN 0 THEN 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Safari Line/14.19.0'
        WHEN 1 THEN 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36'
        WHEN 2 THEN 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
        WHEN 3 THEN 'python-requests/2.32.3'
        WHEN 4 THEN 'curl/8.7.1'
        ELSE        'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)'
    END
FROM generate_series(1, 50000) AS g;

ANALYZE bench_ticket_clicks;

-- 平行彙總結果（Rust 與 Portable 必須完全一致）
SELECT
    mihou_utm_source_group(
        mihou_utm_parse(landing_url)->>'utm_source',
        mihou_utm_parse(landing_url)->>'utm_medium'
    )                                AS channel_group,
    mihou_ua_device_type(user_agent) AS device_type,
    count(*)                         AS clicks
FROM bench_ticket_clicks
WHERE NOT mihou_ua_is_bot(user_agent)
GROUP BY 1, 2
ORDER BY channel_group, device_type;

-- 驗證 Parallel Seq Scan + Parallel Aggregate 執行計畫
SET LOCAL max_parallel_workers_per_gather = 4;
SET LOCAL min_parallel_table_scan_size = 0;
SET LOCAL parallel_setup_cost = 0;
SET LOCAL parallel_tuple_cost = 0;

EXPLAIN (ANALYZE, COSTS OFF)
SELECT
    mihou_utm_source_group(
        mihou_utm_parse(landing_url)->>'utm_source',
        mihou_utm_parse(landing_url)->>'utm_medium'
    )                                AS channel_group,
    mihou_ua_device_type(user_agent) AS device_type,
    count(*)                         AS clicks
FROM bench_ticket_clicks
WHERE NOT mihou_ua_is_bot(user_agent)
GROUP BY 1, 2
ORDER BY channel_group, device_type;

DROP TABLE bench_ticket_clicks;

COMMIT;
