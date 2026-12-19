-- 《不能離開機房的樣本》可重現 SQL 測試套件
-- PostgreSQL 19.0 + Rust 白鼻心 baibixin 0.1.0（public）× 純 SQL 可攜版 baibixin_portable 0.1.0（bp_plain）
-- 全部範例資料皆為合成測試資料（synthetic placeholders），不含任何真實個人資料

\pset pager off
\set ON_ERROR_STOP on

BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '64MB';

-- =====================================================================
-- 場景 1（第三章）：台灣在地姓名（複姓／英文）、身分證／居留證、全形電話與分機
-- =====================================================================
SELECT 'S1_MASK_CORE' AS scene;

CREATE TEMP TABLE synth_patients (
  case_code text PRIMARY KEY,
  tw_id text,
  full_name text,
  phone text,
  address text,
  email text,
  birth_date date,
  annual_cost double precision
);

INSERT INTO synth_patients VALUES
  ('SYNTH-P001', 'A100000001', '歐陽修', '0900-123-456', '高雄市苓雅區四維三路12號8樓', 'ouyang@example.org', DATE '1968-04-19', 65432.0),
  ('SYNTH-P002', 'A200000002', '范姜志明', '０９１２３４５６７８', '彰化縣員林市中山路一段88號', 'fj.ming@example.org', DATE '1974-11-03', 72000.0),
  ('SYNTH-P003', 'A800000003', 'Mary-Jane Watson', '02-2345-6789#123', '106台北市大安區忠孝東路四段100號5樓', 'mj.watson@example.org', DATE '1989-07-22', 48500.0),
  ('SYNTH-P004', 'AB00000004', '張簡美惠', '+886-912-345-678', '花蓮縣吉安鄉中山路三段1號', 'cj.mh@example.org', DATE '1956-02-14', 118900.0);

SELECT
  case_code,
  public.baibixin_mask_tw_id(tw_id) AS masked_id,
  public.baibixin_mask_tw_name(full_name) AS masked_name,
  public.baibixin_mask_tw_phone(phone) AS masked_phone
FROM synth_patients
ORDER BY case_code;

-- =====================================================================
-- 場景 2（第四章）：地址三層粒度（city / district / road）與周邊識別碼
-- =====================================================================
SELECT 'S2_ADDRESS_AND_PERIPHERAL' AS scene;

SELECT
  case_code,
  public.baibixin_mask_tw_address(address, 'city') AS addr_city,
  public.baibixin_mask_tw_address(address, 'district') AS addr_district,
  public.baibixin_mask_tw_address(address, 'road') AS addr_road
FROM synth_patients
ORDER BY case_code;

CREATE TEMP TABLE synth_subsidies (
  rec_id text PRIMARY KEY,
  email text,
  card_no text,
  bank_acct text,
  plate_no text,
  carrier_no text,
  tax_id text
);

INSERT INTO synth_subsidies VALUES
  ('SUB-01', 'ouyang@example.org', '4000-0000-0000-0001', '004-1234-5678-9012', 'ABC-1234', '/AB12+CD', '12345678'),
  ('SUB-02', 'ab@example.org', '4000 0000 0000 0002', '12345678901234', '1234-AB', '/xy98-zz', '87654321');

SELECT
  rec_id,
  public.baibixin_mask_email(email) AS masked_email,
  public.baibixin_mask_card(card_no) AS masked_card,
  public.baibixin_mask_bank_account(bank_acct) AS masked_bank,
  public.baibixin_mask_tw_plate(plate_no) AS masked_plate,
  public.baibixin_mask_tw_carrier(carrier_no) AS masked_carrier,
  public.baibixin_mask_tw_tax_id(tax_id) AS masked_tax_id
FROM synth_subsidies
ORDER BY rec_id;

-- =====================================================================
-- 場景 3（第五章）：確定性假名（HMAC-SHA256）跨表 JOIN 與金鑰隔離
-- =====================================================================
SELECT 'S3_PSEUDONYM_JOIN' AS scene;

CREATE TEMP TABLE synth_lab_results (
  lab_id text PRIMARY KEY,
  tw_id text,
  egfr double precision,
  lab_date date
);

INSERT INTO synth_lab_results VALUES
  ('LAB-101', 'A100000001', 42.5, DATE '2026-10-12'),
  ('LAB-102', 'A100000001', 44.0, DATE '2026-11-18'),
  ('LAB-103', 'A200000002', 58.2, DATE '2026-11-05'),
  ('LAB-104', 'A800000003', 71.4, DATE '2026-12-01');

WITH p_out AS (
  SELECT
    public.baibixin_pseudonym(tw_id, 'irb-2026-ckd-key', 'CKD_') AS patient_token,
    public.baibixin_mask_tw_address(address, 'city') AS city
  FROM synth_patients
),
l_out AS (
  SELECT
    public.baibixin_pseudonym(tw_id, 'irb-2026-ckd-key', 'CKD_') AS patient_token,
    egfr
  FROM synth_lab_results
)
SELECT
  p.patient_token,
  p.city,
  count(l.egfr) AS lab_count,
  round(avg(l.egfr)::numeric, 2) AS avg_egfr
FROM p_out p
LEFT JOIN l_out l USING (patient_token)
GROUP BY p.patient_token, p.city
ORDER BY p.patient_token;

SELECT
  public.baibixin_pseudonym('A100000001', 'irb-2026-ckd-key', 'CKD_') AS project_ckd_token,
  public.baibixin_pseudonym('A100000001', 'irb-2026-cardio-key', 'CRD_') AS project_cardio_token,
  (public.baibixin_pseudonym('A100000001', 'irb-2026-ckd-key', 'CKD_')
   <> public.baibixin_pseudonym('A100000001', 'irb-2026-cardio-key', 'CRD_')) AS isolated_across_projects;

-- =====================================================================
-- 場景 4（第六章）：準識別碼防禦（日期泛化、數值分桶、確定性三角分布加噪）
-- =====================================================================
SELECT 'S4_QUASI_ID_DEFENSE' AS scene;

SELECT
  case_code,
  public.baibixin_generalize_date(birth_date, 'year') AS birth_year,
  public.baibixin_generalize_date(birth_date, 'decade') AS birth_decade,
  public.baibixin_generalize_num(annual_cost, 10000) AS cost_bucket,
  round(public.baibixin_noise_num(annual_cost, 1000, 'irb-2026-ckd-key', case_code)::numeric, 4) AS noised_cost,
  round((public.baibixin_noise_num(annual_cost, 1000, 'irb-2026-ckd-key', case_code) - annual_cost)::numeric, 4) AS noise_delta
FROM synth_patients
ORDER BY case_code;

SELECT
  (public.baibixin_noise_num(65432.0, 1000, 'irb-2026-ckd-key', 'SYNTH-P001')
   = public.baibixin_noise_num(65432.0, 1000, 'irb-2026-ckd-key', 'SYNTH-P001')) AS noise_reproducible,
  bool_and(abs(public.baibixin_noise_num(65432.0, 1000, 'irb-2026-ckd-key', 'R' || g) - 65432.0) <= 1000) AS all_within_scale
FROM generate_series(1, 200) g;

-- =====================================================================
-- 場景 5（第七章）：JSONB 規則即資料遞迴脫敏
-- =====================================================================
SELECT 'S5_JSONB_RECURSIVE' AS scene;

CREATE TEMP TABLE synth_referrals (
  ref_id text PRIMARY KEY,
  payload jsonb
);

INSERT INTO synth_referrals VALUES (
  'REF-9001',
  '{
    "patient_id": "A100000001",
    "name": "歐陽修",
    "phone": "０９１２３４５６７８",
    "address": "高雄市苓雅區四維三路12號8樓",
    "internal_note": "家屬曾致電詢問病床安排",
    "annual_cost": 65432,
    "contacts": [
      {
        "name": "張簡美惠",
        "email": "cj.mh@example.org",
        "note": {"phone": "02-2345-6789#123"}
      },
      {
        "name": "范姜志明",
        "phone": "0900-123-456"
      }
    ],
    "triage_level": 2
  }'::jsonb
);

CREATE TEMP TABLE mask_policy_rules (
  policy_id text PRIMARY KEY,
  rules jsonb
);

INSERT INTO mask_policy_rules VALUES (
  'IRB-CKD-V1',
  '{
    "patient_id": "pseudonym",
    "name": "tw_name",
    "phone": "tw_phone",
    "address": "tw_address:road",
    "email": "email",
    "internal_note": "redact",
    "annual_cost": "generalize_num:10000"
  }'::jsonb
);

SELECT
  r.ref_id,
  jsonb_pretty(public.baibixin_mask_jsonb(r.payload, p.rules, 'irb-2026-ckd-key')) AS masked_payload
FROM synth_referrals r
JOIN mask_policy_rules p ON p.policy_id = 'IRB-CKD-V1';

-- =====================================================================
-- 場景 6（第九～十章）：Rust 原生（public）vs 純 SQL 可攜版（bp_plain）逐欄 0 差異比對
-- =====================================================================
SELECT 'S6_PARITY_CHECK' AS scene;

SELECT
  count(*) AS total_patients,
  count(*) FILTER (WHERE
    public.baibixin_mask_tw_id(tw_id) = bp_plain.baibixin_mask_tw_id(tw_id)
    AND public.baibixin_mask_tw_name(full_name) = bp_plain.baibixin_mask_tw_name(full_name)
    AND public.baibixin_mask_tw_phone(phone) = bp_plain.baibixin_mask_tw_phone(phone)
    AND public.baibixin_mask_tw_address(address, 'road') = bp_plain.baibixin_mask_tw_address(address, 'road')
    AND public.baibixin_pseudonym(tw_id, 'irb-2026-ckd-key', 'CKD_') = bp_plain.baibixin_pseudonym(tw_id, 'irb-2026-ckd-key', 'CKD_')
    AND public.baibixin_generalize_date(birth_date, 'decade') = bp_plain.baibixin_generalize_date(birth_date, 'decade')
    AND public.baibixin_generalize_num(annual_cost, 10000) = bp_plain.baibixin_generalize_num(annual_cost, 10000)
    AND float8send(public.baibixin_noise_num(annual_cost, 1000, 'irb-2026-ckd-key', case_code))
        = float8send(bp_plain.baibixin_noise_num(annual_cost, 1000, 'irb-2026-ckd-key', case_code))
  ) AS exact_parity_patients
FROM synth_patients;

SELECT
  (public.baibixin_mask_jsonb(r.payload, p.rules, 'irb-2026-ckd-key')
   = bp_plain.baibixin_mask_jsonb(r.payload, p.rules, 'irb-2026-ckd-key')) AS jsonb_exact_parity
FROM synth_referrals r
JOIN mask_policy_rules p ON p.policy_id = 'IRB-CKD-V1';

-- =====================================================================
-- 場景 7（第十章）：Catalog 屬性驗證（IMMUTABLE + PARALLEL SAFE + 零 pgcrypto）
-- =====================================================================
SELECT 'S7_CATALOG_AND_NO_PGCRYPTO' AS scene;

SELECT
  n.nspname AS schema_name,
  count(*) AS func_count,
  count(*) FILTER (WHERE p.provolatile = 'i') AS immutable_count,
  count(*) FILTER (WHERE p.proparallel = 's') AS parallel_safe_count
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE p.proname LIKE 'baibixin\_%'
  AND n.nspname IN ('public', 'bp_plain')
GROUP BY n.nspname
ORDER BY n.nspname;

SELECT count(*) AS pgcrypto_installed
FROM pg_extension
WHERE extname = 'pgcrypto';

-- =====================================================================
-- 場景 8（第十一章）：即時脫敏 VIEW + 非法參數 SQLSTATE 22023 防呆
-- =====================================================================
SELECT 'S8_VIEW_AND_GUARDRAIL' AS scene;

CREATE TEMP VIEW v_ckd_research_sandbox AS
SELECT
  public.baibixin_pseudonym(tw_id, 'irb-2026-ckd-key', 'CKD_') AS patient_token,
  public.baibixin_mask_tw_name(full_name) AS masked_name,
  public.baibixin_mask_tw_id(tw_id) AS masked_id,
  public.baibixin_mask_tw_phone(phone) AS masked_phone,
  public.baibixin_mask_tw_address(address, 'district') AS masked_district,
  public.baibixin_generalize_date(birth_date, 'decade') AS birth_decade,
  public.baibixin_generalize_num(annual_cost, 10000) AS cost_bucket
FROM synth_patients;

SELECT * FROM v_ckd_research_sandbox ORDER BY patient_token;

SELECT
  count(*) AS view_rows,
  count(*) FILTER (WHERE masked_phone NOT LIKE '%*%') AS raw_phone_leaks
FROM v_ckd_research_sandbox;

-- 防呆測試：未提供金鑰卻要求 pseudonym，必須回傳 SQLSTATE 22023
CREATE TEMP TABLE err_check(test_name text, got_sqlstate text);
CREATE FUNCTION pg_temp.check_22023(tname text, stmt text) RETURNS void LANGUAGE plpgsql AS '
DECLARE st text;
BEGIN
  BEGIN
    EXECUTE stmt;
    st := ''NO_ERROR'';
  EXCEPTION WHEN OTHERS THEN
    st := SQLSTATE;
  END;
  INSERT INTO err_check VALUES (tname, st);
END;
';

SELECT pg_temp.check_22023('jsonb_pseudonym_missing_key', 'SELECT public.baibixin_mask_jsonb(''{"id":"A100000001"}'', ''{"id":"pseudonym"}'')');
SELECT pg_temp.check_22023('portable_pseudonym_empty_key', 'SELECT bp_plain.baibixin_pseudonym(''A100000001'', '''')');
SELECT pg_temp.check_22023('invalid_address_level', 'SELECT public.baibixin_mask_tw_address(''高雄市苓雅區'', ''street'')');

SELECT * FROM err_check ORDER BY test_name;

ROLLBACK;
