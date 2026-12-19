-- ============================================================================
-- 《三套帳本與十天補件》（PostgreSQL 19 台灣企業實戰：主檔篇）
-- 可重現測試資料與 SQL 實測套件
-- 環境需求：PostgreSQL 19.0 + Rust 原生擴充 guimeiyu 0.1.0 + chuanshanjia 0.1.0
-- ============================================================================

SET statement_timeout = '30s';
SET temp_file_limit = '256MB';

CREATE EXTENSION IF NOT EXISTS guimeiyu;
CREATE EXTENSION IF NOT EXISTS chuanshanjia;

DROP SCHEMA IF EXISTS ma_audit CASCADE;
CREATE SCHEMA ma_audit;
SET search_path = ma_audit, public;

-- 1. 三家公司合併前的原始供應商帳本（康盛 HQ / 永安 YA / 宏達 HD）
CREATE TABLE raw_vendors (
    id           serial PRIMARY KEY,
    entity       text NOT NULL,
    vendor_name  text NOT NULL,
    tax_id       text NOT NULL,
    contact_nid  text NOT NULL,
    address      text NOT NULL,
    annual_spend numeric(14,2) NOT NULL
);

INSERT INTO raw_vendors (entity, vendor_name, tax_id, contact_nid, address, annual_spend) VALUES
('HQ', '台灣精微醫療器材股份有限公司',   '24536806', 'A123456789', '臺北市信義區松仁路100號5樓',       16800000),
('YA', '臺灣精微醫療器材(股)公司',       '24536806', 'A123456789', '台北市信義區松仁路１００號５樓',   11200000),
('HD', '台灣精微醫療器材（股）',         '24536807', 'A123456788', '台北市信義區松仁路100號5F',         9400000),
('HQ', '永豐高分子生醫股份有限公司',     '04541302', 'B120456788', '桃園市龜山區文化一路88號',         14500000),
('YA', '永豐高分子生醫（股）公司',       '04541302', 'B120456788', '桃園市龜山區文化一路８８號',        8300000),
('HD', '南科潔淨包材有限公司',           '53118823', 'E121234565', '臺南市新市區南科三路18號',         15200000),
('HQ', '南科潔淨包材(股)公司',           '53118823', 'E121234565', '台南市新市區南科三路１８號',        7600000),
('YA', '中科精密滅菌有限公司',           '22099131', 'L122345679', '臺中市大雅區科雅路22號',           17000000);

-- 2. 三家公司各自匯入的醫材產品規格 JSONB（含髒 null、空字串、合併前後版本）
CREATE TABLE device_specs (
    sku         text PRIMARY KEY,
    base_spec   jsonb NOT NULL,
    patch_spec  jsonb NOT NULL,
    audit_prev  jsonb NOT NULL,
    audit_curr  jsonb NOT NULL
);

INSERT INTO device_specs VALUES (
    'MED-CATH-01',
    '{"sku":"MED-CATH-01","material":{"polymer":"TPU","grade":"USP-VI","legacy_code":null},"sterilization":{"method":"EO","cycle_min":180,"note":""},"certs":["ISO-13485",null,"TFDA-Class-II"],"packaging":{"box_qty":50,"empty_meta":{}}}',
    '{"material":{"grade":"USP-VI-Bio","supplier_lot":"TW-2026-04"},"sterilization":{"cycle_min":210,"validated":true},"tfda_license":"衛部醫器製字第008812號"}',
    '{"sku":"MED-CATH-01","material":{"polymer":"TPU","grade":"USP-VI"},"sterilization":{"method":"EO","cycle_min":180},"packaging":{"box_qty":50},"unit_cost":142.5}',
    '{"sku":"MED-CATH-01","material":{"polymer":"TPU","grade":"USP-VI-Bio"},"sterilization":{"method":"EO","cycle_min":210,"validated":true},"packaging":{"box_qty":50},"unit_cost":138.0,"tfda_license":"衛部醫器製字第008812號"}'
);

-- 3. 合併採購明細 JSONB 陣列（用於記憶體內即時聚合與加權成本計算）
CREATE TABLE consolidated_po_docs (
    batch_id text PRIMARY KEY,
    line_items jsonb NOT NULL
);

INSERT INTO consolidated_po_docs VALUES (
    'Q1-AUDIT-2026',
    '[
      {"vendor_group":"台灣精微醫療器材","qty":40000,"unit_cost":420.0,"amount":16800000},
      {"vendor_group":"台灣精微醫療器材","qty":28000,"unit_cost":400.0,"amount":11200000},
      {"vendor_group":"台灣精微醫療器材","qty":23500,"unit_cost":400.0,"amount":9400000},
      {"vendor_group":"永豐高分子生醫",  "qty":50000,"unit_cost":290.0,"amount":14500000},
      {"vendor_group":"永豐高分子生醫",  "qty":33200,"unit_cost":250.0,"amount":8300000},
      {"vendor_group":"南科潔淨包材",    "qty":80000,"unit_cost":190.0,"amount":15200000},
      {"vendor_group":"南科潔淨包材",    "qty":40000,"unit_cost":190.0,"amount":7600000},
      {"vendor_group":"中科精密滅菌",    "qty":100000,"unit_cost":170.0,"amount":17000000}
    ]'::jsonb
);

\echo '=== Q1: 合併前表面供應商佔比（看似最高只有 17.0%，安全在 30% 以下） ==='
SELECT
    vendor_name,
    entity,
    annual_spend,
    round(100.0 * annual_spend / sum(annual_spend) OVER (), 2) AS naive_share_pct
FROM raw_vendors
ORDER BY annual_spend DESC;

\echo '=== Q2: guimeiyu_tw_tax_id_valid & guimeiyu_tw_national_id_valid — 抓出宏達手打錯位統編與身分證 ==='
SELECT
    id, entity, vendor_name, tax_id,
    guimeiyu_tw_tax_id_valid(tax_id) AS tax_ok,
    contact_nid,
    guimeiyu_tw_national_id_valid(contact_nid) AS nid_ok
FROM raw_vendors
ORDER BY id;

\echo '=== Q3: guimeiyu_normalize_tw_company & guimeiyu_normalize_tw_address — 繁簡全半形與地址正規化 ==='
SELECT
    id, entity,
    vendor_name,
    guimeiyu_normalize_tw_company(vendor_name) AS norm_company,
    guimeiyu_normalize_tw_address(address) AS norm_addr
FROM raw_vendors
ORDER BY id;

\echo '=== Q4: guimeiyu_dedup_clusters — 單一 SQL 歸戶三家公司分身，揭露 37.4% 集中度紅線 ==='
WITH clustered AS (
    SELECT
        v.id, v.entity, v.vendor_name, v.annual_spend,
        guimeiyu_normalize_tw_company(v.vendor_name) AS norm_name,
        c.cluster_id
    FROM (
        SELECT array_agg(id ORDER BY id) AS ids,
               guimeiyu_dedup_clusters(array_agg(guimeiyu_normalize_tw_company(vendor_name) ORDER BY id), 0.85) AS clusters
        FROM raw_vendors
    ) g
    CROSS JOIN LATERAL unnest(g.ids, g.clusters) AS c(id, cluster_id)
    JOIN raw_vendors v ON v.id = c.id
)
SELECT
    cluster_id,
    min(norm_name) AS canonical_vendor,
    count(*) AS alias_count,
    sum(annual_spend) AS total_spend,
    round(100.0 * sum(annual_spend) / sum(sum(annual_spend)) OVER (), 2) AS true_share_pct
FROM clustered
GROUP BY cluster_id
ORDER BY total_spend DESC;

\echo '=== Q5: guimeiyu_fuzzy_match_company / jaro_winkler / damerau_levenshtein / best_match — 人工錯字補對 ==='
WITH master_list AS (
    SELECT ARRAY['台灣精微醫療器材','永豐高分子生醫','南科潔淨包材','中科精密滅菌'] AS norm_masters
)
SELECT
    q.typo_input,
    guimeiyu_best_match(guimeiyu_normalize_tw_company(q.typo_input), m.norm_masters, 0.70) AS best_master,
    round(guimeiyu_best_match_score(guimeiyu_normalize_tw_company(q.typo_input), m.norm_masters)::numeric, 4) AS best_score,
    round(guimeiyu_fuzzy_match_company(q.typo_input, guimeiyu_best_match(guimeiyu_normalize_tw_company(q.typo_input), m.norm_masters, 0.70))::numeric, 4) AS company_sim,
    guimeiyu_damerau_levenshtein(guimeiyu_normalize_tw_company(q.typo_input), guimeiyu_normalize_tw_company(guimeiyu_best_match(guimeiyu_normalize_tw_company(q.typo_input), m.norm_masters, 0.70))) AS dl_dist
FROM (VALUES ('臺灣精微醫材醫療(股)'), ('永豐高分籽生醫公司'), ('南科潔淨包裝材料有限')) AS q(typo_input)
CROSS JOIN master_list m;

\echo '=== Q6: csj_strip_nulls_deep / csj_strip_empty / csj_deep_merge / csj_flatten — 醫材 JSONB 清洗與深度合併 ==='
SELECT
    sku,
    csj_max_depth(base_spec) AS raw_depth,
    csj_strip_empty(csj_strip_nulls_deep(base_spec, true)) AS cleaned_base,
    csj_deep_merge(csj_strip_empty(csj_strip_nulls_deep(base_spec, true)), patch_spec) AS merged_spec,
    csj_flatten(csj_deep_merge(csj_strip_empty(csj_strip_nulls_deep(base_spec, true)), patch_spec), '.') AS flattened_spec
FROM device_specs;

\echo '=== Q7: csj_diff / csj_diff_summary / csj_changed_keys — 會計師規格變更稽核軌跡 ==='
SELECT * FROM device_specs, LATERAL csj_diff_summary(audit_prev, audit_curr);
SELECT csj_changed_keys(audit_prev, audit_curr) AS changed_top_keys FROM device_specs;
SELECT path, op, old_val, new_val
FROM device_specs, LATERAL csj_diff(audit_prev, audit_curr)
ORDER BY path;

\echo '=== Q8: csj_array_group_sum / csj_array_stats / csj_array_weighted_sum — 記憶體內即時覆核合併進貨 ==='
SELECT
    csj_array_group_sum(line_items, 'vendor_group', 'amount') AS spend_by_group,
    round(csj_array_weighted_sum(line_items, 'unit_cost', 'qty')::numeric, 2) AS total_cost_check
FROM consolidated_po_docs;

SELECT n, sum, round(mean::numeric, 2) AS mean_amt, round(median::numeric, 2) AS median_amt, min, max
FROM consolidated_po_docs, LATERAL csj_array_stats(line_items, 'amount');
