-- ============================================================================
-- PostgreSQL 19.0 + pggql 1.0.0 Live Verification Kit
-- Book 10: ISO GQL x pggql AML Financial Transfer Graph Scenarios
-- ============================================================================
\pset pager off
\timing on

SET statement_timeout = '30s';
SET temp_file_limit = '256MB';

SELECT version();
SHOW debug_assertions;
SELECT gql.version() AS pggql_version;
SELECT amname, amtype FROM pg_am WHERE amname LIKE 'graph_%' ORDER BY 1;

-- Clean slate for idempotent runs
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'aml_branch_role') THEN
    EXECUTE 'REASSIGN OWNED BY aml_branch_role TO postgres';
    EXECUTE 'DROP OWNED BY aml_branch_role';
    EXECUTE 'DROP ROLE aml_branch_role';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'aml_senior_role') THEN
    EXECUTE 'REASSIGN OWNED BY aml_senior_role TO postgres';
    EXECUTE 'DROP OWNED BY aml_senior_role';
    EXECUTE 'DROP ROLE aml_senior_role';
  END IF;
END $$;

SELECT gql.execute_ddl('DROP PROPERTY GRAPH IF EXISTS aml_typed');
SELECT gql.execute_ddl('DROP PROPERTY GRAPH IF EXISTS aml_ring');
SELECT gql.execute_ddl('DROP GRAPH TYPE IF EXISTS aml_type');

DROP TABLE IF EXISTS core_alert_queue CASCADE;
DROP TABLE IF EXISTS core_transfers CASCADE;
DROP TABLE IF EXISTS core_accounts CASCADE;

-- ============================================================================
-- SCENARIO 1: Closed Graph Type (CREATE GRAPH TYPE) & Write-Time Enforcement
-- ============================================================================
\echo '=== SCENARIO 1: Closed Graph Type & CHECK Constraint Enforcement ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

SELECT gql.execute_ddl($$
    CREATE GRAPH TYPE aml_type AS {
        NODE TYPE Account LABEL Account {
            acct_code   STRING NOT NULL,
            branch_code STRING NOT NULL,
            risk_tier   STRING NOT NULL,
            sealed      STRING NOT NULL
        },
        NODE TYPE Device LABEL Device {
            device_id   STRING NOT NULL,
            device_type STRING NOT NULL
        },
        DIRECTED EDGE TYPE XFER LABEL XFER {
            tx_id  STRING NOT NULL,
            amount INT64  NOT NULL,
            tx_ts  STRING NOT NULL
        } CONNECTING (Account TO Account),
        DIRECTED EDGE TYPE USED_DEV LABEL USED_DEV {
            seen_ts STRING NOT NULL
        } CONNECTING (Account TO Device)
    }
$$);

SELECT gql.execute_ddl('CREATE PROPERTY GRAPH aml_typed TYPED aml_type');

-- 1a. Valid insert passes cleanly
SELECT * FROM gql.execute('aml_typed', $$
    INSERT (a:Account {acct_code: 'ACC-TEST-01', branch_code: 'BR-01', risk_tier: 'HIGH', sealed: 'NO'})
          -[:XFER {tx_id: 'TX-T01', amount: 480000, tx_ts: '2026-12-19T09:15:00+08:00'}]->
          (b:Account {acct_code: 'ACC-TEST-02', branch_code: 'BR-02', risk_tier: 'MED', sealed: 'NO'})
    RETURN a.acct_code AS src, b.acct_code AS dst
$$) AS t(src jsonb, dst jsonb);

-- 1b. Negative test A: missing NOT NULL property acct_code -> SQLSTATE 23514
DO $$
BEGIN
    PERFORM * FROM gql.execute('aml_typed', $gql$
        INSERT (x:Account {branch_code: 'BR-99', risk_tier: 'HIGH', sealed: 'NO'})
        RETURN x.branch_code AS bc
    $gql$) AS t(bc jsonb);
    RAISE EXCEPTION 'Expected check_violation for missing acct_code';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'BLOCKED_MISSING_COL | SQLSTATE=% | MSG=%', SQLSTATE, SQLERRM;
END $$;

-- 1c. Negative test B: wrong scalar type for amount (STRING instead of INT64) -> SQLSTATE 23514
DO $$
BEGIN
    PERFORM * FROM gql.execute('aml_typed', $gql$
        INSERT (x:Account {acct_code: 'ACC-BAD-1', branch_code: 'BR-01', risk_tier: 'LOW', sealed: 'NO'})
              -[:XFER {tx_id: 'TX-BAD', amount: 'NOT_A_NUMBER', tx_ts: '2026-12-19T09:20:00+08:00'}]->
              (y:Account {acct_code: 'ACC-BAD-2', branch_code: 'BR-02', risk_tier: 'LOW', sealed: 'NO'})
        RETURN x.acct_code AS c
    $gql$) AS t(c jsonb);
    RAISE EXCEPTION 'Expected check_violation for wrong amount type';
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'BLOCKED_WRONG_TYPE | SQLSTATE=% | MSG=%', SQLSTATE, SQLERRM;
END $$;

COMMIT;

-- ============================================================================
-- SCENARIO 2: Build AML Network (Core Ledger + Graph) & gql.compact() Anatomy
-- ============================================================================
\echo '=== SCENARIO 2: Build AML Network & gql.compact(65536) Storage Anatomy ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

CREATE TABLE core_accounts (
    acct_code     text PRIMARY KEY,
    branch_code   text NOT NULL,
    branch_name   text NOT NULL,
    kyc_tier      text NOT NULL,
    risk_tier     text NOT NULL,
    sealed        text NOT NULL DEFAULT 'NO',
    freeze_flag   boolean NOT NULL DEFAULT false,
    balance_ntd   bigint NOT NULL
);

CREATE TABLE core_transfers (
    tx_id       text PRIMARY KEY,
    src_acct    text NOT NULL REFERENCES core_accounts(acct_code),
    dst_acct    text NOT NULL REFERENCES core_accounts(acct_code),
    amount_ntd  bigint NOT NULL,
    tx_ts       timestamptz NOT NULL
);
CREATE INDEX idx_core_transfers_src ON core_transfers (src_acct, dst_acct);
CREATE INDEX idx_core_transfers_dst ON core_transfers (dst_acct, src_acct);

CREATE TABLE core_alert_queue (
    alert_id    text PRIMARY KEY,
    acct_code   text NOT NULL REFERENCES core_accounts(acct_code),
    target_acct text NOT NULL REFERENCES core_accounts(acct_code),
    alert_rule  text NOT NULL,
    opened_at   timestamptz NOT NULL
);

-- Insert 1,000 background accounts + 9 Case Ring accounts
INSERT INTO core_accounts (acct_code, branch_code, branch_name, kyc_tier, risk_tier, sealed, freeze_flag, balance_ntd)
SELECT
    format('ACC-BG-%04s', g),
    format('BR-%02s', (g % 42) + 1),
    format('Branch-%02s', (g % 42) + 1),
    CASE WHEN g % 10 = 0 THEN 'CORP-L2' ELSE 'RETAIL-L1' END,
    CASE WHEN g % 25 = 0 THEN 'MED' ELSE 'LOW' END,
    'NO',
    false,
    50000 + ((g * 7919) % 950000)
FROM generate_series(1, 1000) AS g;

INSERT INTO core_accounts (acct_code, branch_code, branch_name, kyc_tier, risk_tier, sealed, freeze_flag, balance_ntd) VALUES
    ('ACC-SRC-01',  'BR-01', '迪化分行', 'CORP-L3',   'HIGH', 'NO',         false, 1250000),
    ('ACC-M1',      'BR-04', '大同分行', 'RETAIL-L1', 'HIGH', 'NO',         false,  320000),
    ('ACC-M2',      'BR-07', '中山分行', 'RETAIL-L1', 'HIGH', 'NO',         false,  185000),
    ('ACC-M3',      'BR-11', '萬華分行', 'RETAIL-L1', 'HIGH', 'NO',         false,  210000),
    ('ACC-M4',      'BR-15', '三重分行', 'RETAIL-L1', 'HIGH', 'NO',         false,  140000),
    ('ACC-M5',      'BR-18', '板橋分行', 'RETAIL-L1', 'HIGH', 'NO',         false,  165000),
    ('ACC-M6',      'BR-22', '新莊分行', 'RETAIL-L1', 'HIGH', 'NO',         false,  195000),
    ('ACC-SEAL-99', 'BR-00', '總行專案室', 'SPECIAL',  'SEALED', 'PROSECUTOR', false, 990000),
    ('ACC-DST-99',  'BR-09', '信義分行', 'CORP-L2',   'HIGH', 'NO',         false, 4860000),
    ('ACC-EXIT-NEW','BR-31', '內湖分行', 'RETAIL-L1', 'MED',  'NO',         false,   88000);

-- Insert 3,000 deterministic background transfers (avoiding Case Ring accounts)
INSERT INTO core_transfers (tx_id, src_acct, dst_acct, amount_ntd, tx_ts)
SELECT
    format('TX-BG-%05s', g),
    format('ACC-BG-%04s', ((g - 1) % 1000) + 1),
    format('ACC-BG-%04s', (((g * 37) + (g / 1000) * 13) % 1000) + 1),
    10000 + ((g * 3571) % 450000),
    TIMESTAMPTZ '2026-12-18 09:00:00+08' + (g || ' seconds')::interval
FROM generate_series(1, 3000) AS g
WHERE ((g - 1) % 1000) + 1 <> (((g * 37) + (g / 1000) * 13) % 1000) + 1;

-- Insert the Case Ring transfers (split-and-reconverge + cyclic mule loop + prosecutor-sealed 2-hop bridge)
INSERT INTO core_transfers (tx_id, src_acct, dst_acct, amount_ntd, tx_ts) VALUES
    ('TX-R01', 'ACC-SRC-01',  'ACC-M1',      480000, '2026-12-19 09:05:10+08'),
    ('TX-R02', 'ACC-M1',      'ACC-M2',      475000, '2026-12-19 09:12:40+08'),
    ('TX-R03', 'ACC-M2',      'ACC-M3',      470000, '2026-12-19 09:19:05+08'),
    ('TX-R04', 'ACC-M3',      'ACC-M1',      465000, '2026-12-19 09:24:30+08'), -- cycle back-edge M3 -> M1
    ('TX-R05', 'ACC-M2',      'ACC-M4',      460000, '2026-12-19 09:28:15+08'),
    ('TX-R06', 'ACC-M4',      'ACC-DST-99',  455000, '2026-12-19 09:34:50+08'), -- 4-hop public path #1
    ('TX-R07', 'ACC-M3',      'ACC-M5',      450000, '2026-12-19 09:39:20+08'),
    ('TX-R08', 'ACC-M5',      'ACC-DST-99',  445000, '2026-12-19 09:44:10+08'), -- 5-hop public path
    ('TX-R09', 'ACC-SRC-01',  'ACC-M6',      490000, '2026-12-19 09:06:00+08'),
    ('TX-R10', 'ACC-M6',      'ACC-M2',      485000, '2026-12-19 09:14:22+08'), -- 4-hop public path #2 (split-and-reconverge)
    ('TX-R11', 'ACC-SRC-01',  'ACC-SEAL-99', 495000, '2026-12-19 09:07:30+08'),
    ('TX-R12', 'ACC-SEAL-99', 'ACC-DST-99',  492000, '2026-12-19 09:11:00+08'); -- 2-hop prosecutor-sealed shortcut

INSERT INTO core_alert_queue (alert_id, acct_code, target_acct, alert_rule, opened_at) VALUES
    ('ALT-2026-8801', 'ACC-SRC-01', 'ACC-DST-99', 'SMURFING_SPLIT_RECONVERGE_5HOP', '2026-12-19 10:02:00+08');

-- Create property graph aml_ring using open graph for fast SQL bulk-load via gql.create_node/edge
-- (Note: we already proved Closed Graph Type on aml_typed in Scenario 1; let's check if aml_ring can be TYPED or ANY)
SELECT gql.execute_ddl('CREATE PROPERTY GRAPH aml_ring ANY');

-- Bulk load all accounts into aml_ring via SQL
CREATE TEMP TABLE _acct_gid (
    acct_code text PRIMARY KEY,
    gid       gql.graphid NOT NULL
);

INSERT INTO _acct_gid (acct_code, gid)
SELECT
    acct_code,
    gql.create_node(
        'aml_ring',
        jsonb_build_object(
            'acct_code', acct_code,
            'branch_code', branch_code,
            'risk_tier', risk_tier,
            'sealed', sealed
        )
    )
FROM core_accounts;

-- Tag all account nodes with label Account
UPDATE aml_ring.nodes SET labels = ARRAY['Account']::text[];

-- Bulk load all transfers into aml_ring
SELECT count(*) AS edges_loaded
FROM (
    SELECT gql.create_edge(
        'aml_ring',
        s.gid,
        d.gid,
        'XFER',
        jsonb_build_object(
            'tx_id', t.tx_id,
            'amount', t.amount_ntd,
            'tx_ts', to_char(t.tx_ts AT TIME ZONE 'Asia/Taipei', 'YYYY-MM-DD"T"HH24:MI:SS+08:00')
        )
    )
    FROM core_transfers t
    JOIN _acct_gid s ON s.acct_code = t.src_acct
    JOIN _acct_gid d ON d.acct_code = t.dst_acct
) q;

-- Inspect internal 6 tables & delta/base BEFORE compaction
SELECT tablename FROM pg_tables WHERE schemaname = 'aml_ring' ORDER BY 1;
SELECT
    (SELECT count(*) FROM aml_ring.nodes)      AS nodes_cnt,
    (SELECT count(*) FROM aml_ring.edges)      AS edges_cnt,
    (SELECT count(*) FROM aml_ring._adj_delta) AS adj_delta_before,
    (SELECT count(*) FROM aml_ring._adj_base)  AS adj_base_before;

-- Run gql.compact('aml_ring', 65536)
SELECT gql.compact('aml_ring', 65536) AS compacted_chunks;

-- Inspect delta/base AFTER compaction
SELECT
    (SELECT count(*) FROM aml_ring._adj_delta) AS adj_delta_after,
    (SELECT count(*) FROM aml_ring._adj_base)  AS adj_base_after;

COMMIT;

ANALYZE core_accounts;
ANALYZE core_transfers;
ANALYZE aml_ring.nodes;
ANALYZE aml_ring.edges;
ANALYZE aml_ring._adj_base;

-- ============================================================================
-- SCENARIO 3: Path Mode Semantics (WALK vs TRAIL vs ACYCLIC vs SIMPLE)
-- ============================================================================
\echo '=== SCENARIO 3: Path Modes (ACYCLIC vs TRAIL vs SIMPLE vs WALK) on Cyclic Mule Ring ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

-- 3a. ACYCLIC (no repeated nodes) from ACC-SRC-01 to ACC-DST-99
SELECT 'ACYCLIC' AS path_mode, count(*) AS path_cnt, min(hops) AS min_hops, max(hops) AS max_hops
FROM gql.query('aml_ring', $$
    MATCH p = ACYCLIC (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

-- 3b. TRAIL (no repeated edges, nodes MAY repeat via M1->M2->M3->M1 loop!)
SELECT 'TRAIL' AS path_mode, count(*) AS path_cnt, min(hops) AS min_hops, max(hops) AS max_hops
FROM gql.query('aml_ring', $$
    MATCH p = TRAIL (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

-- 3c. Bounded WALK {1,5} (allows repeated nodes & edges up to 5 hops)
SELECT 'WALK_1_5' AS path_mode, count(*) AS path_cnt, min(hops) AS min_hops, max(hops) AS max_hops
FROM gql.query('aml_ring', $$
    MATCH p = WALK (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->{1,5}(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

-- 3d. SIMPLE closed-loop ring detection starting & ending at ACC-M1 (M1 -> M2 -> M3 -> M1)
SELECT 'SIMPLE_LOOP_M1' AS path_mode, count(*) AS loop_cnt, min(hops) AS min_hops, max(hops) AS max_hops
FROM gql.query('aml_ring', $$
    MATCH p = SIMPLE (a:Account WHERE a.acct_code = 'ACC-M1')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-M1')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

COMMIT;

-- ============================================================================
-- SCENARIO 4: SHORTEST Selectors vs Native PG 19 WITH RECURSIVE ... CYCLE
-- ============================================================================
\echo '=== SCENARIO 4: SHORTEST Selectors (pggql) vs Native WITH RECURSIVE ... CYCLE ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

-- 4a. ANY SHORTEST (all nodes visible -> 2-hop via ACC-SEAL-99)
SELECT 'ANY_SHORTEST' AS selector, hops
FROM gql.query('aml_ring', $$
    MATCH p = ANY SHORTEST (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

-- 4b. SHORTEST 2 GROUPS (Group 1 = 2 hops [1 path], Group 2 = 4 hops [2 parallel paths] -> total 3 paths!)
SELECT 'SHORTEST_2_GROUPS' AS selector, hops, count(*) AS paths_at_hop
FROM gql.query('aml_ring', $$
    MATCH p = SHORTEST 2 GROUPS (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer)
GROUP BY hops
ORDER BY hops;

-- 4c. SHORTEST 3 GROUPS (Group 1 = 2 hops [1], Group 2 = 4 hops [2], Group 3 = 5 hops [2] -> all 5 acyclic paths!)
SELECT 'SHORTEST_3_GROUPS' AS selector, hops, count(*) AS paths_at_hop
FROM gql.query('aml_ring', $$
    MATCH p = SHORTEST 3 GROUPS (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer)
GROUP BY hops
ORDER BY hops;

-- 4d. Head-to-head: Native PG 19 WITH RECURSIVE ... SEARCH DEPTH FIRST ... CYCLE (0-diff check!)
WITH RECURSIVE walk_cte(curr_acct, hops) AS (
    SELECT 'ACC-SRC-01'::text, 0
    UNION ALL
    SELECT t.dst_acct, w.hops + 1
    FROM walk_cte w
    JOIN core_transfers t ON t.src_acct = w.curr_acct
    WHERE w.hops < 6
)
SEARCH DEPTH FIRST BY curr_acct SET ordercol
CYCLE curr_acct SET is_cycle USING path_arr
SELECT 'NATIVE_RECURSIVE_CTE' AS engine, hops, count(*) AS paths_at_hop
FROM walk_cte
WHERE curr_acct = 'ACC-DST-99' AND NOT is_cycle
GROUP BY hops
ORDER BY hops;

COMMIT;

-- ============================================================================
-- SCENARIO 5: CROSS JOIN LATERAL gql.query(...) + Core Ledger in ONE ACID Snapshot
-- ============================================================================
\echo '=== SCENARIO 5: CROSS JOIN LATERAL gql.query(...) + Core Relational Ledger ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

SELECT
    q.alert_id,
    q.alert_rule,
    src.acct_code   AS src_acct,
    src.branch_name AS src_branch,
    dst.acct_code   AS dst_acct,
    dst.branch_name AS dst_branch,
    dst.kyc_tier,
    dst.freeze_flag,
    dst.balance_ntd,
    g.min_hops,
    g.acyclic_paths
FROM core_alert_queue q
JOIN core_accounts src ON src.acct_code = q.acct_code
JOIN core_accounts dst ON dst.acct_code = q.target_acct
CROSS JOIN LATERAL (
    SELECT min(hops) AS min_hops, count(*) AS acyclic_paths
    FROM gql.query(
        'aml_ring',
        $$
        MATCH p = ACYCLIC (a:Account WHERE a.acct_code = $src)-[:XFER]->+(b:Account WHERE b.acct_code = $dst)
        RETURN PATH_LENGTH(p) AS hops
        $$,
        jsonb_build_object('src', q.acct_code, 'dst', q.target_acct)
    ) AS t(hops integer)
) g;

COMMIT;

-- ============================================================================
-- SCENARIO 6: Per-Hop RLS (Senior AML Investigator vs Restricted Branch Role)
-- ============================================================================
\echo '=== SCENARIO 6: Per-Hop RLS (aml_senior_role vs aml_branch_role) ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

CREATE ROLE aml_senior_role LOGIN;
CREATE ROLE aml_branch_role LOGIN;

GRANT USAGE ON SCHEMA gql, aml_ring TO aml_senior_role, aml_branch_role;
GRANT SELECT ON ALL TABLES IN SCHEMA aml_ring TO aml_senior_role, aml_branch_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA gql TO aml_senior_role, aml_branch_role;

ALTER TABLE aml_ring.nodes ENABLE ROW LEVEL SECURITY;

CREATE POLICY senior_see_all ON aml_ring.nodes
    FOR SELECT TO aml_senior_role
    USING (true);

CREATE POLICY branch_hide_prosecutor_sealed ON aml_ring.nodes
    FOR SELECT TO aml_branch_role
    USING (COALESCE(properties->>'sealed', 'NO') <> 'PROSECUTOR');

COMMIT;

-- 6a. Senior AML Investigator runs ANY SHORTEST -> sees 2-hop prosecutor-sealed bridge
SET ROLE aml_senior_role;
SELECT current_user AS active_role, hops AS shortest_hops
FROM gql.query('aml_ring', $$
    MATCH p = ANY SHORTEST (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

SELECT current_user AS active_role, count(*) AS sealed_node_visible
FROM gql.query('aml_ring', $$
    MATCH (s:Account WHERE s.acct_code = 'ACC-SEAL-99')
    RETURN s.acct_code AS code
$$) AS t(code jsonb);
RESET ROLE;

-- 6b. Restricted Branch Role runs the EXACT SAME query -> transparently bypasses sealed node, gets 4-hop public path!
SET ROLE aml_branch_role;
SELECT current_user AS active_role, hops AS shortest_hops
FROM gql.query('aml_ring', $$
    MATCH p = ANY SHORTEST (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

SELECT current_user AS active_role, count(*) AS sealed_node_visible
FROM gql.query('aml_ring', $$
    MATCH (s:Account WHERE s.acct_code = 'ACC-SEAL-99')
    RETURN s.acct_code AS code
$$) AS t(code jsonb);

SELECT current_user AS active_role, hops, count(*) AS public_acyclic_paths
FROM gql.query('aml_ring', $$
    MATCH p = ACYCLIC (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer)
GROUP BY hops
ORDER BY hops;
RESET ROLE;

-- ============================================================================
-- SCENARIO 7: Transactional Consistency (Zero T+1 Sync Gap & Atomic Rollback)
-- ============================================================================
\echo '=== SCENARIO 7: Zero T+1 Sync Gap & Atomic MVCC Rollback ==='

-- 7a. Same-transaction INSERT + gql.query visibility (0 ms sync gap)
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

INSERT INTO core_transfers (tx_id, src_acct, dst_acct, amount_ntd, tx_ts)
VALUES ('TX-LIVE-901', 'ACC-DST-99', 'ACC-EXIT-NEW', 440000, '2026-12-19 10:15:00+08');

SELECT * FROM gql.execute('aml_ring', $$
    MATCH (a:Account WHERE a.acct_code = 'ACC-DST-99'),
          (b:Account WHERE b.acct_code = 'ACC-EXIT-NEW')
    INSERT (a)-[:XFER {tx_id: 'TX-LIVE-901', amount: 440000, tx_ts: '2026-12-19T10:15:00+08:00'}]->(b)
    RETURN a.acct_code AS src, b.acct_code AS dst
$$) AS t(src jsonb, dst jsonb);

-- Immediately query inside the SAME uncommitted transaction!
SELECT 'IN_TX_VISIBLE' AS stage, hops AS hops_to_exit
FROM gql.query('aml_ring', $$
    MATCH p = ANY SHORTEST (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-EXIT-NEW')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);
COMMIT;

-- 7b. Atomic ROLLBACK test: declined transfer rolls back BOTH ledger and graph
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

INSERT INTO core_transfers (tx_id, src_acct, dst_acct, amount_ntd, tx_ts)
VALUES ('TX-ABORT-902', 'ACC-M5', 'ACC-EXIT-NEW', 300000, '2026-12-19 10:16:00+08');

SELECT * FROM gql.execute('aml_ring', $$
    MATCH (a:Account WHERE a.acct_code = 'ACC-M5'),
          (b:Account WHERE b.acct_code = 'ACC-EXIT-NEW')
    INSERT (a)-[:XFER {tx_id: 'TX-ABORT-902', amount: 300000, tx_ts: '2026-12-19T10:16:00+08:00'}]->(b)
    RETURN a.acct_code AS src, b.acct_code AS dst
$$) AS t(src jsonb, dst jsonb);

SELECT 'BEFORE_ROLLBACK' AS stage, count(*) AS aborted_edge_cnt
FROM gql.query('aml_ring', $$
    MATCH (a:Account)-[e:XFER WHERE e.tx_id = 'TX-ABORT-902']->(b:Account)
    RETURN e.tx_id AS tx_id
$$) AS t(tx_id jsonb);
ROLLBACK;

SELECT 'AFTER_ROLLBACK' AS stage,
    (SELECT count(*) FROM core_transfers WHERE tx_id = 'TX-ABORT-902') AS ledger_cnt,
    (SELECT count(*) FROM gql.query('aml_ring', $$
        MATCH (a:Account)-[e:XFER WHERE e.tx_id = 'TX-ABORT-902']->(b:Account)
        RETURN e.tx_id AS tx_id
    $$) AS t(tx_id jsonb)) AS graph_cnt;

-- ============================================================================
-- SCENARIO 8: Operational Boundary (1-2 Hop Native SQL vs 4-5 Hop pggql)
-- ============================================================================
\echo '=== SCENARIO 8: Operational Boundary (1-2 Hop Native SQL vs Multi-Hop pggql) ==='
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '256MB';

-- 8a. 1-hop direct counterparties: indexed native SQL is sub-millisecond & trivial
EXPLAIN (ANALYZE, BUFFERS)
SELECT t.tx_id, t.dst_acct, t.amount_ntd, a.branch_name
FROM core_transfers t
JOIN core_accounts a ON a.acct_code = t.dst_acct
WHERE t.src_acct = 'ACC-SRC-01'
ORDER BY t.tx_ts;

-- 8b. 4-5 hop multi-hop shortest path with cycle protection in pggql
EXPLAIN (ANALYZE, BUFFERS)
SELECT hops
FROM gql.query('aml_ring', $$
    MATCH p = SHORTEST 3 GROUPS (a:Account WHERE a.acct_code = 'ACC-SRC-01')-[:XFER]->+(b:Account WHERE b.acct_code = 'ACC-DST-99')
    RETURN PATH_LENGTH(p) AS hops
$$) AS t(hops integer);

COMMIT;

\echo '=== ALL 8 SCENARIOS COMPLETED ==='
