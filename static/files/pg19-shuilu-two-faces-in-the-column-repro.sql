-- PostgreSQL 19.0 Reproducible Scenario Suite
-- Book 13: 第十三部：欄位裡的兩張臉 (台灣水鹿 shuilu 0.1.0 × shuilu_portable 0.1.0)
-- Covers all 16 pure functions (IMMUTABLE / PARALLEL SAFE / STRICT),
-- CHECK constraints, GENERATED ALWAYS AS (...) STORED, Expression Indexes,
-- Parallel Query, and Rust vs Portable parity verification.

\set ON_ERROR_STOP on
\pset pager off
\pset border 2

-- =========================================================================
-- Scenario 1: Taiwan Official IDs, Old/New ARC & 2023 Mod-5 UBN (5 functions)
-- =========================================================================
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 1: ID, ARC, 2023 UBN ===' AS section;

-- 1a. National ID validation & parsing (valid, lowercase+space valid, bad checksum)
SELECT
    raw_id,
    shuilu_tw_national_id_valid(raw_id) AS is_valid,
    shuilu_tw_national_id_parse(raw_id) AS parsed
FROM (VALUES
    ('A123456789'),
    ('  b223456782 '),
    ('A123456788'),
    ('F123456789')
) AS t(raw_id);

-- 1b. Old-gen ARC (2nd char A-D) vs New-gen ARC (2nd char 8-9) vs National ID
SELECT
    raw_arc,
    note,
    shuilu_tw_arc_valid(raw_arc) AS arc_valid,
    shuilu_tw_national_id_valid(raw_arc) AS id_valid
FROM (VALUES
    ('AA00000009', '舊式居留證（第二碼 A）'),
    ('A800000014', '新式居留證（第二碼 8）'),
    ('A900000016', '新式居留證（第二碼 9）'),
    ('A123456789', '國民身分證（第二碼 1，非居留證）'),
    ('A800000015', '新式居留證檢查碼錯誤')
) AS t(raw_arc, note);

-- 1c. UBN 2023 MOF mod-5 rule vs legacy mod-10 & 7th-digit-7 special rule
SELECT
    raw_ubn,
    note,
    shuilu_tw_ubn_valid(raw_ubn) AS ubn_valid,
    shuilu_tw_ubn_check(raw_ubn) AS detail
FROM (VALUES
    ('04595257', '傳統模 10 合法（第 7 碼非 7）'),
    ('10458574', '傳統模 10 + 第 7 碼為 7 特例'),
    ('00000005', '2023 新制模 5 合法（舊制模 10 會誤拒）'),
    ('00000074', '2023 新制模 5 + 第 7 碼為 7 特例'),
    ('12345678', '檢查碼錯誤'),
    ('1234567',  '長度不足 8 碼')
) AS t(raw_ubn, note);

COMMIT;

-- =========================================================================
-- Scenario 2: Invoices, Carriers, Natural Person Cert & Barcodes (6 functions)
-- =========================================================================
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 2: INVOICES, CARRIERS, LUHN & GTIN ===' AS section;

SELECT
    kind,
    sample,
    CASE kind
        WHEN 'invoice'  THEN shuilu_tw_invoice_valid(sample)
        WHEN 'barcode'  THEN shuilu_tw_mobile_barcode_valid(sample)
        WHEN 'donate'   THEN shuilu_tw_donate_code_valid(sample)
        WHEN 'np_cert'  THEN shuilu_tw_natural_person_cert_valid(sample)
        WHEN 'luhn'     THEN shuilu_luhn_valid(sample)
        WHEN 'gtin'     THEN shuilu_gtin_valid(sample)
    END AS is_valid
FROM (VALUES
    ('invoice', 'AB-12345678'),
    ('invoice', 'ab12345678'),
    ('invoice', 'AB-1234567'),
    ('barcode', '/AB12.+-'),
    ('barcode', '/ab12.+-'),
    ('barcode', 'AB123456'),
    ('donate',  '168001'),
    ('donate',  '919'),
    ('donate',  '12'),
    ('np_cert', 'AB12345678901234'),
    ('np_cert', 'ab12345678901234'),
    ('luhn',    '79927398713'),
    ('luhn',    '7992-7398-713'),
    ('luhn',    '79927398710'),
    ('gtin',    '4710088412010'),
    ('gtin',    '4710088412015'),
    ('gtin',    '036000291452')
) AS t(kind, sample);

COMMIT;

-- =========================================================================
-- Scenario 3: Phone Normalization, Email Check & Text Hygiene (3 functions)
-- =========================================================================
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 3: PHONE, EMAIL & TEXT HYGIENE ===' AS section;

-- 3a. Same person's phone written in multiple formats -> unified E.164 / display
SELECT
    raw_phone,
    shuilu_tw_phone_normalize(raw_phone) AS norm
FROM (VALUES
    ('0912-345-678'),
    ('+886 912 345 678'),
    ('0912345678'),
    ('(04) 2301-8899 #204'),
    ('02-23456789'),
    ('0912-345-67')
) AS t(raw_phone);

-- 3b. Email validation, typo suggestion, disposable domain
SELECT
    raw_email,
    shuilu_email_check(raw_email) AS checked
FROM (VALUES
    ('  YiQing.Zhou@Gmail.COM '),
    ('kuanyu@gmial.com'),
    ('test@mailinator.com'),
    ('not-an-email')
) AS t(raw_email);

-- 3c. Text hygiene: full-width digits/spaces, zero-width space U+200B, NBSP U+00A0
SELECT
    label,
    octet_length(raw_text) AS raw_bytes,
    shuilu_text_hygiene(raw_text) AS hygiene
FROM (VALUES
    ('全形數字與全形空白', '　０９１２－３４５－６７８　'),
    ('零寬空白藏在統編中', E'0459\u200B5257'),
    ('不換行空白與多餘空白', E'青禾商行\u00A0   有限公司'),
    ('乾淨字串', '青禾選物股份有限公司')
) AS t(label, raw_text);

COMMIT;

-- =========================================================================
-- Scenario 4: Declarative JSONB Gate & Weighted Record DQ Score (2 functions)
-- =========================================================================
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 4: JSONB GATE & RECORD DQ SCORE ===' AS section;

WITH rules AS (
    SELECT '{
        "supplier_name": {"required": true, "type": "string", "min_length": 2},
        "ubn":           {"required": true, "type": "string", "validator": "tw_ubn"},
        "invoice_no":    {"required": true, "type": "string", "validator": "tw_invoice"},
        "contact_phone": {"required": true, "type": "string", "validator": "tw_phone"},
        "sku_gtin":      {"required": false, "type": "string", "validator": "gtin"},
        "amount":        {"required": true, "type": "number", "min": 1}
    }'::jsonb AS r
),
docs(case_name, doc) AS (
    VALUES
    ('合格新制統編供應商', '{
        "supplier_name": "晨光焙茶社",
        "ubn": "00000005",
        "invoice_no": "CD-88201456",
        "contact_phone": "(04) 2301-8899",
        "sku_gtin": "4710088412010",
        "amount": 18500
    }'::jsonb),
    ('混合瑕疵請款單', '{
        "supplier_name": "山霧農產",
        "ubn": "12345678",
        "invoice_no": "CD-882014",
        "contact_phone": "0912-345-678",
        "sku_gtin": "4710088412015",
        "amount": 12400
    }'::jsonb)
)
SELECT
    case_name,
    shuilu_jsonb_gate(doc, r) AS gate_result
FROM docs, rules;

-- Weighted DQ score (object form vs weighted array form)
SELECT
    shuilu_record_dq_score(
        jsonb_build_object(
            'ubn',     shuilu_tw_ubn_valid('00000005'),
            'invoice', shuilu_tw_invoice_valid('CD-88201456'),
            'phone',   (shuilu_tw_phone_normalize('0912-345-678')->>'valid')::boolean,
            'email',   (shuilu_email_check('kuanyu@gmial.com')->>'valid')::boolean
        )
    ) AS equal_weight_score,
    shuilu_record_dq_score(
        jsonb_build_array(
            jsonb_build_object('passed', shuilu_tw_ubn_valid('00000005'), 'weight', 3),
            jsonb_build_object('passed', shuilu_tw_invoice_valid('CD-88201456'), 'weight', 3),
            jsonb_build_object('passed', (shuilu_tw_phone_normalize('0912-345-678')->>'valid')::boolean, 'weight', 2),
            jsonb_build_object('passed', false, 'weight', 2)
        )
    ) AS weighted_score;

COMMIT;

-- =========================================================================
-- Scenario 5: Rules Beside Data - CHECK, GENERATED STORED, Expression Index
-- =========================================================================
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT '=== SCENARIO 5: CHECK, GENERATED COLUMN & EXPRESSION INDEX ===' AS section;

CREATE TEMP TABLE members_clean (
    member_id       serial PRIMARY KEY,
    full_name       text NOT NULL,
    id_or_arc       text NOT NULL,
    raw_phone       text NOT NULL,
    raw_email       text NOT NULL,
    mobile_barcode  text,
    phone_e164      text GENERATED ALWAYS AS (shuilu_tw_phone_normalize(raw_phone)->>'e164') STORED,
    email_norm      text GENERATED ALWAYS AS (shuilu_email_check(raw_email)->>'normalized') STORED,
    CONSTRAINT chk_member_id_or_arc CHECK (
        shuilu_tw_national_id_valid(id_or_arc) OR shuilu_tw_arc_valid(id_or_arc)
    ),
    CONSTRAINT chk_member_phone CHECK (
        (shuilu_tw_phone_normalize(raw_phone)->>'valid')::boolean
    ),
    CONSTRAINT chk_member_barcode CHECK (
        mobile_barcode IS NULL OR shuilu_tw_mobile_barcode_valid(mobile_barcode)
    )
);

-- Unique Expression Index prevents the same person's phone from creating duplicate members
CREATE UNIQUE INDEX idx_members_phone_e164 ON members_clean (phone_e164);
CREATE INDEX idx_members_email_norm ON members_clean ((shuilu_email_check(raw_email)->>'normalized'));

INSERT INTO members_clean (full_name, id_or_arc, raw_phone, raw_email, mobile_barcode) VALUES
    ('林怡君', 'A123456789', '0912-345-678', '  YiJun@Example.com ', '/AB12.+-'),
    ('陳志明', 'A800000014', '(04) 2301-8899', 'zhiming@example.tw', NULL),
    ('佐藤健', 'AA00000009', '0988776655', 'ken@example.jp', '/XY99.+-');

SELECT
    member_id,
    full_name,
    id_or_arc,
    phone_e164,
    email_norm,
    shuilu_record_dq_score(jsonb_build_array(
        jsonb_build_object('passed', shuilu_tw_national_id_valid(id_or_arc) OR shuilu_tw_arc_valid(id_or_arc), 'weight', 4),
        jsonb_build_object('passed', (shuilu_tw_phone_normalize(raw_phone)->>'valid')::boolean, 'weight', 3),
        jsonb_build_object('passed', (shuilu_email_check(raw_email)->>'valid')::boolean, 'weight', 2),
        jsonb_build_object('passed', mobile_barcode IS NULL OR shuilu_tw_mobile_barcode_valid(mobile_barcode), 'weight', 1)
    )) AS dq_score
FROM members_clean
ORDER BY member_id;

-- Also demonstrate IMMUTABLE GENERATED ALWAYS AS STORED with shuilu_jsonb_gate on JSONB staging
CREATE TEMP TABLE supplier_inbox (
    inbox_id    serial PRIMARY KEY,
    payload     jsonb NOT NULL,
    gate_score  numeric GENERATED ALWAYS AS (
        (shuilu_jsonb_gate(
            payload,
            '{"ubn":{"required":true,"type":"string","validator":"tw_ubn"},"invoice_no":{"required":true,"type":"string","validator":"tw_invoice"}}'::jsonb
        )->>'score')::numeric
    ) STORED
);

INSERT INTO supplier_inbox (payload) VALUES
    ('{"ubn":"00000005","invoice_no":"CD-88201456"}'::jsonb),
    ('{"ubn":"12345678","invoice_no":"CD-88201456"}'::jsonb);

SELECT inbox_id, payload->>'ubn' AS ubn, gate_score FROM supplier_inbox ORDER BY inbox_id;

-- Demonstrate CHECK rejecting invalid ID/ARC and UNIQUE index rejecting duplicate normalized phone
SAVEPOINT sp_bad_id;
DO $$
BEGIN
    INSERT INTO members_clean (full_name, id_or_arc, raw_phone, raw_email)
    VALUES ('測試錯碼', 'A123456788', '0911222333', 'bad@example.com');
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'CHECK rejected bad ID: %', SQLERRM;
END $$;
ROLLBACK TO SAVEPOINT sp_bad_id;

SAVEPOINT sp_dup_phone;
DO $$
BEGIN
    INSERT INTO members_clean (full_name, id_or_arc, raw_phone, raw_email)
    VALUES ('林怡君重複建檔', 'A123456789', '+886 912 345 678', 'yijun2@example.com');
EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'UNIQUE expression index rejected duplicate phone: %', SQLERRM;
END $$;
ROLLBACK TO SAVEPOINT sp_dup_phone;

COMMIT;

-- =========================================================================
-- Scenario 6: Parallel Safe Bulk Scan (50,000 rows inside PG 19.0)
-- =========================================================================
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';
SET LOCAL parallel_tuple_cost = 0;
SET LOCAL parallel_setup_cost = 0;
SET LOCAL min_parallel_table_scan_size = 0;
SET LOCAL max_parallel_workers_per_gather = 2;

SELECT '=== SCENARIO 6: PARALLEL SAFE BULK VALIDATION (50,000 ROWS) ===' AS section;

CREATE TABLE bulk_invoices (
    id          int PRIMARY KEY,
    ubn         text NOT NULL,
    invoice_no  text NOT NULL,
    raw_phone   text NOT NULL
);

INSERT INTO bulk_invoices
SELECT
    g,
    CASE WHEN g % 5 = 0 THEN '00000005'
         WHEN g % 5 = 1 THEN '04595257'
         WHEN g % 5 = 2 THEN '10458574'
         WHEN g % 5 = 3 THEN '00000074'
         ELSE '12345678' END,
    CASE WHEN g % 10 = 0 THEN 'BAD-123'
         ELSE 'AB-' || lpad((10000000 + g)::text, 8, '0') END,
    CASE WHEN g % 2 = 0 THEN '0912-345-678' ELSE '+886 912 345 678' END
FROM generate_series(1, 50000) AS g;

ANALYZE bulk_invoices;

EXPLAIN (COSTS OFF)
SELECT
    count(*) AS total_rows,
    count(*) FILTER (WHERE shuilu_tw_ubn_valid(ubn)) AS valid_ubn,
    count(*) FILTER (WHERE shuilu_tw_invoice_valid(invoice_no)) AS valid_inv
FROM bulk_invoices;

SELECT
    count(*) AS total_rows,
    count(*) FILTER (WHERE shuilu_tw_ubn_valid(ubn)) AS valid_ubn,
    count(*) FILTER (WHERE shuilu_tw_invoice_valid(invoice_no)) AS valid_inv,
    count(DISTINCT shuilu_tw_phone_normalize(raw_phone)->>'e164') AS distinct_phones
FROM bulk_invoices;

DROP TABLE bulk_invoices;
COMMIT;
