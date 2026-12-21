-- ============================================================================
-- PostgreSQL 19.0 Reproducible Verification Suite
-- Book 20: 《第二十部：跨海夜航的密文》
-- Extensions: hufu 0.1.0 (台灣狐蝠) x shuita 0.1.0 (水獺)
-- Case: SeaBreeze Outdoor Group (海風戶外用品集團)
-- ============================================================================
\set ON_ERROR_STOP on
\pset pager off
\timing off

CREATE EXTENSION IF NOT EXISTS hufu;
CREATE EXTENSION IF NOT EXISTS shuita;

\echo '=== 1. Extension Version & pg_proc Volatility / Parallel Safety Audit ==='
SELECT
    hfu_version() AS hufu_version,
    sht_version() AS shuita_version,
    hfu_info()->>'animal' AS animal,
    jsonb_array_length(hfu_info()->'modules') AS module_count;

SELECT
    count(*) AS total_funcs,
    count(*) FILTER (WHERE provolatile = 'i') AS immutable_count,
    count(*) FILTER (WHERE provolatile = 'v') AS volatile_count,
    count(*) FILTER (WHERE proparallel = 's') AS parallel_safe_count
FROM pg_proc p
JOIN pg_depend d ON d.objid = p.oid
JOIN pg_extension e ON e.oid = d.refobjid
WHERE e.extname = 'hufu' AND d.deptype = 'e';

SELECT p.proname, p.provolatile, p.proparallel
FROM pg_proc p
JOIN pg_depend d ON d.objid = p.oid
JOIN pg_extension e ON e.oid = d.refobjid
WHERE e.extname = 'hufu' AND d.deptype = 'e'
ORDER BY p.proname;

\echo '=== 2. Field-Level AEAD (XChaCha20-Poly1305 & AES-256-GCM-SIV) + AAD Transplant Defense ==='
DROP TABLE IF EXISTS sb_vendor_terms CASCADE;
CREATE TABLE sb_vendor_terms (
    row_id          integer PRIMARY KEY,
    entity_code     text NOT NULL,
    vendor_code     text NOT NULL,
    tax_id_bi       text NOT NULL,
    bank_acct_bi    text NOT NULL,
    terms_ct        text NOT NULL,
    bank_acct_ct    text NOT NULL
);

CREATE INDEX idx_sb_vendor_tax_bi ON sb_vendor_terms (tax_id_bi);
CREATE INDEX idx_sb_vendor_bank_bi ON sb_vendor_terms (bank_acct_bi);

WITH keys AS (
    SELECT
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v1', 32) AS dek_v1,
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'blind:v1', 32) AS bi_key
),
raw_rows(row_id, entity_code, vendor_code, tax_id, bank_acct, terms_plain, alg) AS (
    VALUES
        (101, 'TW_PARENT', 'V-ALU-TW01', '24589103', '004-019-882410', 'NET45|REBATE=4.5%|FLOOR=1850TWD', 'aes256gcmsiv'),
        (102, 'TW_MFG',    'V-FAB-TW09', '53104827', '822-304-119205', 'NET60|REBATE=6.0%|FLOOR=420TWD',  'aes256gcmsiv'),
        (103, 'JP_SALES',  'V-YOK-JP04', 'T4011001092831', 'MUFG-014-7731902', 'NET30|REBATE=3.2%|FLOOR=9800JPY', 'xchacha20poly1305'),
        (104, 'SG_HUB',    'V-LOG-SG02', '201829410K', 'DBS-072-559102', 'NET45|REBATE=5.0%|FLOOR=145USD',  'xchacha20poly1305'),
        (105, 'EU_PARTNER','V-MUN-DE07', 'DE298441023', 'DE89370400440532013000', 'NET60|REBATE=7.2%|FLOOR=132EUR', 'aes256gcmsiv')
)
INSERT INTO sb_vendor_terms
SELECT
    r.row_id,
    r.entity_code,
    r.vendor_code,
    hfu_blind_index(r.tax_id, k.bi_key, 'vendor_tax_id', 16),
    hfu_blind_index(r.bank_acct, k.bi_key, 'vendor_bank_acct', 16),
    hfu_aead_encrypt(
        r.terms_plain,
        k.dek_v1,
        r.entity_code || '|sb_vendor_terms|' || r.row_id || '|terms_ct',
        'v1',
        r.alg
    ),
    hfu_aead_encrypt(
        r.bank_acct,
        k.dek_v1,
        r.entity_code || '|sb_vendor_terms|' || r.row_id || '|bank_acct_ct',
        'v1',
        r.alg
    )
FROM raw_rows r, keys k;

SELECT
    row_id,
    entity_code,
    vendor_code,
    hfu_inspect(terms_ct)->>'alg' AS alg,
    hfu_inspect(terms_ct)->>'kid' AS kid,
    hfu_aead_decrypt(
        terms_ct,
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v1', 32),
        entity_code || '|sb_vendor_terms|' || row_id || '|terms_ct'
    ) AS decrypted_terms
FROM sb_vendor_terms
ORDER BY row_id;

\echo '--- 2b. Cross-Row Ciphertext Transplant Attack Test ---'
DO $$
DECLARE
    dek_v1 text := hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v1', 32);
    jp_ct  text;
BEGIN
    SELECT terms_ct INTO jp_ct FROM sb_vendor_terms WHERE row_id = 103;
    -- Attacker copies JP_SALES (row 103) ciphertext into TW_PARENT (row 101)
    BEGIN
        PERFORM hfu_aead_decrypt(jp_ct, dek_v1, 'TW_PARENT|sb_vendor_terms|101|terms_ct');
        RAISE EXCEPTION 'ERROR: Transplant attack should have been rejected';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'TRANSPLANT_BLOCKED: %', SQLERRM;
    END;
END $$;

\echo '=== 3. BLAKE3 Blind Index Exact Lookup & Domain Separation ==='
WITH k AS (
    SELECT
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v1', 32) AS dek_v1,
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'blind:v1', 32) AS bi_key
)
SELECT
    v.row_id,
    v.entity_code,
    v.vendor_code,
    length(v.tax_id_bi) AS blind_hex_len,
    (hfu_blind_index('DE298441023', k.bi_key, 'vendor_tax_id', 16)
     <> hfu_blind_index('DE298441023', k.bi_key, 'vendor_bank_acct', 16)) AS domain_separated,
    hfu_aead_decrypt(
        v.bank_acct_ct,
        k.dek_v1,
        v.entity_code || '|sb_vendor_terms|' || v.row_id || '|bank_acct_ct'
    ) AS decrypted_bank_acct
FROM sb_vendor_terms v, k
WHERE v.tax_id_bi = hfu_blind_index('DE298441023', k.bi_key, 'vendor_tax_id', 16);

\echo '=== 4. Zero-Downtime Key Rotation (v1 -> v2, unified to xchacha20poly1305) ==='
WITH keys AS (
    SELECT
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v1', 32) AS dek_v1,
        hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v2', 32) AS dek_v2
)
UPDATE sb_vendor_terms v
SET
    terms_ct = hfu_aead_rewrap(
        v.terms_ct, k.dek_v1, k.dek_v2, 'v2',
        v.entity_code || '|sb_vendor_terms|' || v.row_id || '|terms_ct',
        'xchacha20poly1305'
    ),
    bank_acct_ct = hfu_aead_rewrap(
        v.bank_acct_ct, k.dek_v1, k.dek_v2, 'v2',
        v.entity_code || '|sb_vendor_terms|' || v.row_id || '|bank_acct_ct',
        'xchacha20poly1305'
    )
FROM keys k
WHERE hfu_inspect(v.terms_ct)->>'kid' = 'v1';

SELECT
    hfu_inspect(terms_ct)->>'kid' AS current_kid,
    hfu_inspect(terms_ct)->>'alg' AS current_alg,
    count(*) AS row_count,
    bool_and(
        hfu_aead_decrypt(
            terms_ct,
            hfu_hkdf_sha256('U2VhQnJlZXplMjAyNlRhaXBlaUhTTVJvb3RLZXkwMDA', 'seabreeze-2026', 'dek:v2', 32),
            entity_code || '|sb_vendor_terms|' || row_id || '|terms_ct'
        ) LIKE 'NET%'
    ) AS all_decrypt_ok_with_v2
FROM sb_vendor_terms
GROUP BY 1, 2;

\echo '=== 5. Cross-Border shuita x hufu Hybrid PQC Pipeline + Dual-Half Tamper Tests ==='
DROP TABLE IF EXISTS sb_pqc_dispatch CASCADE;
CREATE TABLE sb_pqc_dispatch (
    dispatch_id   serial PRIMARY KEY,
    packet_json   text NOT NULL,
    hq_pk         text NOT NULL,
    hq_sk         text NOT NULL,
    jp_pk         text NOT NULL,
    jp_sk         text NOT NULL,
    envelope      text NOT NULL,
    signature     text NOT NULL
);

WITH consol AS (
    SELECT sht_consolidate_tb(
        '[
          {"entity":"TW_PARENT","method":"parent","effective_pct":1.00,"assets":287000000,"liabilities":92000000,"equity":165000000,"revenue":98000000,"expenses":68000000,"cta":0},
          {"entity":"TW_MFG","method":"full","effective_pct":0.90,"assets":193000000,"liabilities":80000000,"equity":95000000,"revenue":82000000,"expenses":64000000,"cta":0},
          {"entity":"JP_SALES","method":"full","effective_pct":0.80,"assets":86000000,"liabilities":30100000,"equity":48000000,"revenue":51600000,"expenses":43000000,"cta":-700000},
          {"entity":"SG_HUB","method":"full","effective_pct":0.85,"assets":72000000,"liabilities":24000000,"equity":40000000,"revenue":36000000,"expenses":28000000,"cta":0}
        ]'::jsonb,
        '[
          {"assets":0,"liabilities":0,"equity":0,"revenue":-36000000,"expenses":-36000000},
          {"assets":-8400000,"liabilities":-8400000,"equity":0,"revenue":0,"expenses":0},
          {"assets":-1200000,"liabilities":0,"equity":0,"revenue":0,"expenses":1200000}
        ]'::jsonb
    )::text AS packet_json
),
hq_kem AS (SELECT hfu_kem_keygen('hq-taipei-2026Q2') AS kp),
jp_sig AS (SELECT hfu_sign_keygen('jp-shibuya-2026Q2') AS kp),
sealed AS (
    SELECT
        c.packet_json,
        hq.kp->>'pk' AS hq_pk,
        hq.kp->>'sk' AS hq_sk,
        jp.kp->>'pk' AS jp_pk,
        jp.kp->>'sk' AS jp_sk,
        hfu_seal(c.packet_json, hq.kp->>'pk', 'from=JP_SALES|to=TW_PARENT|period=2026Q2', 'hq-taipei-2026Q2') AS envelope
    FROM consol c, hq_kem hq, jp_sig jp
)
INSERT INTO sb_pqc_dispatch (packet_json, hq_pk, hq_sk, jp_pk, jp_sk, envelope, signature)
SELECT
    packet_json, hq_pk, hq_sk, jp_pk, jp_sk, envelope,
    hfu_sign(envelope, jp_sk, 'seabreeze-consol-2026Q2', 'jp-shibuya-2026Q2')
FROM sealed;

SELECT
    hfu_inspect(envelope)->>'alg' AS envelope_alg,
    (hfu_inspect(envelope)->>'total_bytes')::int AS envelope_bytes,
    hfu_inspect(signature)->>'alg' AS signature_alg,
    (hfu_inspect(signature)->>'total_bytes')::int AS signature_bytes,
    hfu_verify(envelope, signature, jp_pk, 'seabreeze-consol-2026Q2') AS sig_valid,
    (hfu_open(envelope, hq_sk, 'from=JP_SALES|to=TW_PARENT|period=2026Q2') = packet_json) AS open_exact_match,
    (hfu_open(envelope, hq_sk, 'from=JP_SALES|to=TW_PARENT|period=2026Q2')::jsonb->>'balanced')::boolean AS consol_balanced,
    (hfu_open(envelope, hq_sk, 'from=JP_SALES|to=TW_PARENT|period=2026Q2')::jsonb->>'assets')::numeric AS consol_assets
FROM sb_pqc_dispatch;

\echo '--- 5b. Hybrid PQC Dual-Half Tamper Defense (Classical Half vs PQC Half) ---'
DO $$
DECLARE
    rec sb_pqc_dispatch%ROWTYPE;
    sig_flip_ed   text;
    sig_flip_mldsa text;
    env_flip_x255 text;
    env_flip_mlkem text;
    v_ed_ok       boolean;
    v_mldsa_ok    boolean;
BEGIN
    SELECT * INTO rec FROM sb_pqc_dispatch LIMIT 1;

    -- Flip 1 char inside Ed25519 classical signature half (char 45)
    sig_flip_ed := overlay(rec.signature placing (CASE WHEN substr(rec.signature, 45, 1) = 'A' THEN 'B' ELSE 'A' END) from 45 for 1);
    -- Flip 1 char inside ML-DSA-65 PQC signature half (char 1500)
    sig_flip_mldsa := overlay(rec.signature placing (CASE WHEN substr(rec.signature, 1500, 1) = 'A' THEN 'B' ELSE 'A' END) from 1500 for 1);

    v_ed_ok    := hfu_verify(rec.envelope, sig_flip_ed,    rec.jp_pk, 'seabreeze-consol-2026Q2');
    v_mldsa_ok := hfu_verify(rec.envelope, sig_flip_mldsa, rec.jp_pk, 'seabreeze-consol-2026Q2');
    RAISE NOTICE 'SIG_TAMPER_CLASSICAL_ED25519_VALID=% | SIG_TAMPER_PQC_MLDSA65_VALID=%', v_ed_ok, v_mldsa_ok;

    -- Flip 1 char inside X25519 ephemeral key half (char 40)
    env_flip_x255 := overlay(rec.envelope placing (CASE WHEN substr(rec.envelope, 40, 1) = 'A' THEN 'B' ELSE 'A' END) from 40 for 1);
    BEGIN
        PERFORM hfu_open(env_flip_x255, rec.hq_sk, 'from=JP_SALES|to=TW_PARENT|period=2026Q2');
        RAISE EXCEPTION 'ERROR: X25519 tamper should have failed';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'ENV_TAMPER_CLASSICAL_X25519_BLOCKED: %', SQLERRM;
    END;

    -- Flip 1 char inside ML-KEM-768 ciphertext half (char 600)
    env_flip_mlkem := overlay(rec.envelope placing (CASE WHEN substr(rec.envelope, 600, 1) = 'A' THEN 'B' ELSE 'A' END) from 600 for 1);
    BEGIN
        PERFORM hfu_open(env_flip_mlkem, rec.hq_sk, 'from=JP_SALES|to=TW_PARENT|period=2026Q2');
        RAISE EXCEPTION 'ERROR: ML-KEM-768 tamper should have failed';
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'ENV_TAMPER_PQC_MLKEM768_BLOCKED: %', SQLERRM;
    END;
END $$;

\echo '=== 6. BLAKE3 Tamper-Evident Audit Hash Chain (5-Step Closing Trail) ==='
WITH RECURSIVE steps(seq, payload) AS (
    VALUES
        (0, 'STEP0|TW_PARENT|TRIAL_BALANCE_LOCK|ASSETS=287000000'),
        (1, 'STEP1|JP_SALES|FX_TRANSLATE|JPY_TO_TWD_CTA=-700000'),
        (2, 'STEP2|SG_HUB|IC_ELIMINATION|REV_ELIM=-36000000|AR_AP=-8400000'),
        (3, 'STEP3|TW_PARENT|PQC_ENVELOPE_SEALED|KID=hq-taipei-2026Q2'),
        (4, 'STEP4|EU_PARTNER|AUDIT_SIGN_OFF|STATUS=VERIFIED')
),
chain(seq, prev_hash, payload, hash) AS (
    SELECT 0, 'GENESIS', s.payload, hfu_chain_link('GENESIS', s.payload, 'seabreeze-audit-2026Q2')
    FROM steps s WHERE s.seq = 0
    UNION ALL
    SELECT s.seq, c.hash, s.payload, hfu_chain_link(c.hash, s.payload, 'seabreeze-audit-2026Q2')
    FROM chain c JOIN steps s ON s.seq = c.seq + 1
),
entries_clean AS (
    SELECT jsonb_agg(
        jsonb_build_object('prev_hash', prev_hash, 'payload', payload, 'hash', hash)
        ORDER BY seq
    ) AS arr
    FROM chain
),
entries_tampered AS (
    SELECT jsonb_agg(
        jsonb_build_object(
            'prev_hash', prev_hash,
            'payload', CASE WHEN seq = 2 THEN 'STEP2|SG_HUB|IC_ELIMINATION|REV_ELIM=-35000000|AR_AP=-8400000' ELSE payload END,
            'hash', hash
        )
        ORDER BY seq
    ) AS arr
    FROM chain
)
SELECT
    (hfu_chain_verify(c.arr, 'seabreeze-audit-2026Q2')->>'valid')::boolean AS clean_chain_valid,
    (hfu_chain_verify(c.arr, 'seabreeze-audit-2026Q2')->>'count')::int AS clean_checked_count,
    (hfu_chain_verify(t.arr, 'seabreeze-audit-2026Q2')->>'valid')::boolean AS tampered_chain_valid,
    (hfu_chain_verify(t.arr, 'seabreeze-audit-2026Q2')->>'first_broken_index')::int AS first_broken_index
FROM entries_clean c, entries_tampered t;

\echo '=== 7. Live PG 19.0 Benchmarks (10,000-Row AEAD/Blind-Index + 100-Packet Hybrid PQC) ==='
DROP TABLE IF EXISTS sb_bench_10k CASCADE;
CREATE UNLOGGED TABLE sb_bench_10k AS
WITH k AS (
    SELECT
        hfu_hkdf_sha256('U2VhQnJlZXplQmVuY2hNYXN0ZXJLZXkyMDI2MDAwMDA', 'bench-salt', 'dek:v2', 32) AS dek,
        hfu_hkdf_sha256('U2VhQnJlZXplQmVuY2hNYXN0ZXJLZXkyMDI2MDAwMDA', 'bench-salt', 'bi:v2', 32) AS bik
)
SELECT
    g AS id,
    k.dek,
    k.bik,
    'TW_PARENT|sb_bench_10k|' || g AS aad,
    'VND-' || lpad(g::text, 6, '0') AS tax_id,
    hfu_aead_encrypt('NET45|VENDOR=' || g || '|LIMIT=' || (100000 + g * 10), k.dek, 'TW_PARENT|sb_bench_10k|' || g, 'v2', 'xchacha20poly1305') AS ct
FROM generate_series(1, 10000) AS g, k;

ANALYZE sb_bench_10k;

\echo '--- 7a. 10,000-row hfu_aead_decrypt (Serial: max_parallel_workers_per_gather = 0) ---'
SET max_parallel_workers_per_gather = 0;
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_10k WHERE length(hfu_aead_decrypt(ct, dek, aad)) > 0;

\echo '--- 7b. 10,000-row hfu_aead_decrypt (Parallel 4 Workers) ---'
SET max_parallel_workers_per_gather = 4;
SET parallel_tuple_cost = 0;
SET parallel_setup_cost = 0;
SET min_parallel_table_scan_size = 0;
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_10k WHERE length(hfu_aead_decrypt(ct, dek, aad)) > 0;

\echo '--- 7c. 10,000-row hfu_blind_index (Serial vs Parallel 4 Workers) ---'
SET max_parallel_workers_per_gather = 0;
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_10k WHERE length(hfu_blind_index(tax_id, bik, 'vendor_tax_id', 16)) = 32;

SET max_parallel_workers_per_gather = 4;
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_10k WHERE length(hfu_blind_index(tax_id, bik, 'vendor_tax_id', 16)) = 32;

\echo '--- 7d. 100-Packet Hybrid PQC Latency (hfu_seal / hfu_open / hfu_sign / hfu_verify) ---'
SET max_parallel_workers_per_gather = 0;
DROP TABLE IF EXISTS sb_bench_pqc100 CASCADE;
CREATE UNLOGGED TABLE sb_bench_pqc100 AS
WITH d AS (SELECT packet_json, hq_pk, hq_sk, jp_pk, jp_sk, envelope, signature FROM sb_pqc_dispatch LIMIT 1)
SELECT g AS id, d.packet_json, d.hq_pk, d.hq_sk, d.jp_pk, d.jp_sk, d.envelope, d.signature
FROM generate_series(1, 100) AS g, d;

ANALYZE sb_bench_pqc100;

\echo '--- 7d-1. 100x hfu_seal (X25519 + ML-KEM-768) ---'
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_pqc100 WHERE length(hfu_seal(packet_json, hq_pk, 'from=JP|to=TW', 'hq-taipei-2026Q2')) > 0;

\echo '--- 7d-2. 100x hfu_open (X25519 + ML-KEM-768) ---'
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_pqc100 WHERE length(hfu_open(envelope, hq_sk, 'from=JP_SALES|to=TW_PARENT|period=2026Q2')) > 0;

\echo '--- 7d-3. 100x hfu_sign (Ed25519 + ML-DSA-65) ---'
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_pqc100 WHERE length(hfu_sign(envelope, jp_sk, 'seabreeze-consol-2026Q2', 'jp-shibuya-2026Q2')) > 0;

\echo '--- 7d-4. 100x hfu_verify (Ed25519 + ML-DSA-65) ---'
EXPLAIN (ANALYZE, COSTS OFF, BUFFERS OFF)
SELECT count(*) FROM sb_bench_pqc100 WHERE hfu_verify(envelope, signature, jp_pk, 'seabreeze-consol-2026Q2');

-- Cleanup temporary tables
DROP TABLE IF EXISTS sb_vendor_terms, sb_pqc_dispatch, sb_bench_10k, sb_bench_pqc100 CASCADE;
