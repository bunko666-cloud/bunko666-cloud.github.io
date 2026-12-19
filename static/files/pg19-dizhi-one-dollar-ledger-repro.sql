-- ============================================================================
-- Book 11: 第十一部：一塊錢的對帳單 — PostgreSQL 19.0 + dizhi 0.1.0 八大實戰場景
-- Prerequisite: CREATE EXTENSION dizhi; (Scenario 08 另需 portable / pgtle_ext schema)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- File: 01_coupon_allocation.sql
-- ----------------------------------------------------------------------------
-- Scenario 01: 跨品牌滿減折價券精確分攤（最大餘數法 vs 簡單四捨五入）
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 雙 11 跨品牌滿 3,000 折 500：山嵐 1,480 / 田埂 1,120 / 海灣茶器 850（合計 3,450）
WITH order_items AS (
  SELECT
    ARRAY['山嵐焙豆所', '田埂小農舖', '海灣自營茶器'] AS brands,
    ARRAY[1480::numeric, 1120::numeric, 850::numeric] AS weights,
    500::numeric AS coupon_total
),
alloc AS (
  SELECT
    brands,
    weights,
    coupon_total,
    dizhi_allocate_exact(coupon_total, weights, 0) AS exact_alloc,
    ARRAY(
      SELECT round(coupon_total * w / 3450.0, 0)
      FROM unnest(weights) AS w
    ) AS naive_round_alloc
  FROM order_items
)
SELECT
  b AS brand,
  w AS item_amount,
  e AS dizhi_exact_discount,
  n AS naive_round_discount,
  (w - e) AS net_after_exact
FROM alloc,
     LATERAL unnest(brands, weights, exact_alloc, naive_round_alloc) AS t(b, w, e, n);

-- 驗證多組情境加總零尾差（含等權重、小數 2 位、退貨負數折讓）
WITH cases(case_name, total, weights, scale) AS (
  VALUES
    ('跨品牌滿3000折500 (TWD)', 500::numeric, ARRAY[1480, 1120, 850]::numeric[], 0),
    ('三家同價禮盒分攤100元', 100::numeric, ARRAY[1, 1, 1]::numeric[], 0),
    ('跨境美元運費分攤 (scale=2)', 100.00::numeric, ARRAY[333, 333, 334]::numeric[], 2),
    ('退貨折讓負數分攤 (-500)', -500::numeric, ARRAY[1480, 1120, 850]::numeric[], 0)
)
SELECT
  case_name,
  total,
  dizhi_allocate_exact(total, weights, scale) AS allocated,
  (SELECT sum(x) FROM unnest(dizhi_allocate_exact(total, weights, scale)) AS x) AS alloc_sum,
  (SELECT sum(x) FROM unnest(dizhi_allocate_exact(total, weights, scale)) AS x) - total AS diff
FROM cases;
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 02_equal_and_rounding.sql
-- ----------------------------------------------------------------------------
-- Scenario 02: 均分與進位規則對決（銀行家進位 vs 台灣稅務四捨五入）
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 1. 等額均分：餘數自動依序吸收，總和零誤差
SELECT
  label,
  total,
  parts,
  scale,
  dizhi_allocate_equal(total, parts, scale) AS shares,
  (SELECT sum(x) FROM unnest(dizhi_allocate_equal(total, parts, scale)) AS x) AS share_sum
FROM (VALUES
  ('活動贊助金 1,000 元 3 家均分', 1000::numeric, 3, 0),
  ('共同包材費 10,000 元 7 家均分', 10000::numeric, 7, 0),
  ('外幣手續費 100.00 USD 3 筆均分', 100.00::numeric, 3, 2)
) AS t(label, total, parts, scale);

-- 2. 銀行家進位 (Half-to-Even) vs 台灣稅務四捨五入 (Half-Away-From-Zero)
SELECT
  v AS input_val,
  dizhi_round_half_even(v, 0) AS banker_round_0,
  dizhi_round_tw_tax(v) AS tw_tax_round,
  (dizhi_round_tw_tax(v) - dizhi_round_half_even(v, 0)) AS rule_diff
FROM unnest(ARRAY[
  0.5, 1.5, 2.5, 3.5, 4.5, 5.5,
  -0.5, -1.5, -2.5, -3.5,
  124.5, 125.5
]::numeric[]) AS v;

-- 3. 小數 2 位銀行家進位驗證
SELECT
  v AS input_val,
  dizhi_round_half_even(v, 2) AS half_even_scale2
FROM unnest(ARRAY[1.005, 1.015, 1.025, 1.035, -1.005, -1.015]::numeric[]) AS v;
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 03_tw_vat_roundtrip.sql
-- ----------------------------------------------------------------------------
-- Scenario 03: 台灣 5% 營業稅含稅反推與未稅加稅往復驗證
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 含稅價反推未稅價與 5% 稅額，驗證 net + tax = gross
WITH invoices(item, gross_amount) AS (
  VALUES
    ('山嵐阿里山濾掛禮盒 (單盒)', 480::numeric),
    ('田埂苗栗有機蜜柑禮盒', 1120::numeric),
    ('跨品牌雙 11 聯名組', 3150::numeric),
    ('企業採購 1,200 萬總標案', 12000000::numeric),
    ('客訴折讓單紅字 (-1,050)', -1050::numeric)
)
SELECT
  item,
  gross_amount,
  (dizhi_tw_vat_split(gross_amount, 0.05)->>'net')::numeric AS net_amount,
  (dizhi_tw_vat_split(gross_amount, 0.05)->>'tax')::numeric AS tax_amount,
  (dizhi_tw_vat_split(gross_amount, 0.05)->>'gross')::numeric AS gross_out,
  ((dizhi_tw_vat_split(gross_amount, 0.05)->>'net')::numeric
   + (dizhi_tw_vat_split(gross_amount, 0.05)->>'tax')::numeric
   - gross_amount) AS identity_diff
FROM invoices;

-- 未稅報價加計 5% 營業稅（B2B 企業報價單）
WITH quotes(quote_name, net_amount) AS (
  VALUES
    ('山嵐企業試飲箱未稅價', 952::numeric),
    ('田埂小農禮盒批發未稅價', 1410::numeric),
    ('1,200 萬標案反推未稅基數', 11428571::numeric)
)
SELECT
  quote_name,
  net_amount,
  dizhi_tw_vat_add(net_amount, 0.05) AS vat_added
FROM quotes;
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 04_tiered_commission.sql
-- ----------------------------------------------------------------------------
-- Scenario 04: 商戶平台超額累進抽成與實質費率
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 海灣選物階梯抽成：0~50萬 8%、50~200萬 6%、200~500萬 4.5%、500萬以上 3%
WITH merchants(merchant_name, monthly_gmv) AS (
  VALUES
    ('田埂小農舖（平日月結）', 420000::numeric),
    ('門檻邊界測試 A（500,000）', 500000::numeric),
    ('門檻邊界測試 B（500,001）', 500001::numeric),
    ('山嵐焙豆所（雙 11 月結）', 1680000::numeric),
    ('跨品牌旗艦聯名館', 3500000::numeric),
    ('企業年節聯名大標案', 12000000::numeric)
)
SELECT
  merchant_name,
  monthly_gmv,
  dizhi_tiered_fee(
    monthly_gmv,
    ARRAY[500000, 2000000, 5000000]::numeric[],
    ARRAY[0.08, 0.06, 0.045, 0.03]::numeric[]
  ) AS platform_fee,
  round(
    dizhi_effective_rate(
      monthly_gmv,
      ARRAY[500000, 2000000, 5000000]::numeric[],
      ARRAY[0.08, 0.06, 0.045, 0.03]::numeric[]
    ) * 100,
    4
  ) AS effective_rate_pct,
  monthly_gmv - dizhi_tiered_fee(
    monthly_gmv,
    ARRAY[500000, 2000000, 5000000]::numeric[],
    ARRAY[0.08, 0.06, 0.045, 0.03]::numeric[]
  ) AS merchant_net_payout
FROM merchants;
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 05_enterprise_amortize.sql
-- ----------------------------------------------------------------------------
-- Scenario 05: 1,200 萬企業聯名禮盒 12 期等額本息分期試算表
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 1. 每期月付金與總表摘要（本金 12,000,000，年利率 3.6%，12 期，台幣整數 scale=0）
SELECT
  dizhi_pmt(12000000, 0.036, 12, 0) AS monthly_pmt,
  dizhi_amortize_summary(12000000, 0.036, 12, 0) AS summary_json;

-- 2. LATERAL 展開 12 期完整攤還明細表
WITH schedule AS (
  SELECT
    p AS period,
    dizhi_amortize_period(12000000, 0.036, 12, p, 0) AS row_json
  FROM generate_series(1, 12) AS p
)
SELECT
  period,
  (row_json->>'begin_balance')::numeric AS begin_balance,
  (row_json->>'payment')::numeric AS payment,
  (row_json->>'principal')::numeric AS principal,
  (row_json->>'interest')::numeric AS interest,
  (row_json->>'end_balance')::numeric AS end_balance
FROM schedule
ORDER BY period;

-- 3. 驗證 12 期加總與總表 0 差異，且期末餘額 = 0
WITH schedule AS (
  SELECT dizhi_amortize_period(12000000, 0.036, 12, p, 0) AS r
  FROM generate_series(1, 12) AS p
),
summary AS (
  SELECT dizhi_amortize_summary(12000000, 0.036, 12, 0) AS s
)
SELECT
  sum((r->>'payment')::numeric) AS sum_payment,
  (SELECT (s->>'total_payment')::numeric FROM summary) AS summary_total_payment,
  sum((r->>'principal')::numeric) AS sum_principal,
  sum((r->>'interest')::numeric) AS sum_interest,
  (SELECT (s->>'total_interest')::numeric FROM summary) AS summary_total_interest,
  min((r->>'end_balance')::numeric) AS final_balance,
  sum((r->>'principal')::numeric) - 12000000 AS principal_diff
FROM schedule;
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 06_npv_cagr.sql
-- ----------------------------------------------------------------------------
-- Scenario 06: 專案投資評估 (NPV) 與品牌營收年複合成長率 (CAGR)
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 1. 山嵐 + 田埂共同投資 250 萬自動化充氮包裝與冷鏈設備之 4 年 NPV 評估
SELECT
  discount_rate,
  round(dizhi_npv(discount_rate, ARRAY[-2500000, 850000, 980000, 1120000, 1250000]::numeric[]), 2) AS npv_twd
FROM unnest(ARRAY[0.04, 0.06, 0.08, 0.10, 0.15]::numeric[]) AS discount_rate;

-- 2. 兩位闆娘品牌近三年／四年營收年複合成長率 (CAGR)
SELECT
  brand,
  begin_val,
  end_val,
  years,
  round(dizhi_cagr(begin_val, end_val, years) * 100, 2) AS cagr_pct
FROM (VALUES
  ('山嵐焙豆所（3 年營收）', 4800000::numeric, 12960000::numeric, 3::numeric),
  ('田埂小農舖（4 年營收）', 2200000::numeric, 7400000::numeric, 4::numeric),
  ('海灣選物平台（2 年 GMV）', 68000000::numeric, 122400000::numeric, 2::numeric)
) AS t(brand, begin_val, end_val, years);
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 07_tw_upper_reconcile.sql
-- ----------------------------------------------------------------------------
-- Scenario 07: 台灣正式國字大寫金額收據與跨帳對帳
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 1. 台灣正式國字大寫金額（零位、萬億斷位、負數折讓）
SELECT
  amt,
  dizhi_tw_amount_upper(amt) AS tw_upper
FROM unnest(ARRAY[
  0, 10, 1005, 100050, 1234500, 12000000, 100000001, -500
]::bigint[]) AS amt;

-- 2. 跨帳自動對帳（平台主帳 vs 商戶帳 vs 發票彙總）
SELECT
  check_item,
  expected_amt,
  actual_amt,
  tol,
  dizhi_reconcile_diff(expected_amt, actual_amt, tol) AS reconcile_result
FROM (VALUES
  ('1,200 萬標案 12 期本金加總', 12000000::numeric, 12000000::numeric, 0::numeric),
  ('舊系統 12 期分期試算表（退件）', 12000000::numeric, 11999994::numeric, 0::numeric),
  ('40 家商戶雙 11 月結總撥款', 28450600::numeric, 28450600::numeric, 0::numeric),
  ('外幣手續費匯差容許檢核', 1000.00::numeric, 1000.01::numeric, 0.05::numeric)
) AS t(check_item, expected_amt, actual_amt, tol);
COMMIT;

-- ----------------------------------------------------------------------------
-- File: 08_prorate_generated_3way.sql
-- ----------------------------------------------------------------------------
-- Scenario 08: 閏年訂閱按日分攤 + GENERATED STORED + Expression Index + 三路位元一致驗證
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

-- 1. 閏年 vs 平年 2 月企業咖啡訂閱按日比例結算（月費 18,000 元）
SELECT
  plan_note,
  dizhi_prorate_days(18000, used_days, total_days, 0) AS used_share,
  dizhi_prorate_days(18000, total_days - used_days, total_days, 0) AS remain_share,
  dizhi_prorate_days(18000, used_days, total_days, 0)
    + dizhi_prorate_days(18000, total_days - used_days, total_days, 0) AS sum_check
FROM (VALUES
  ('2027 平年 2 月（28 天：11 天 + 17 天）', 11, 28),
  ('2028 閏年 2 月（29 天：11 天 + 18 天）', 11, 29),
  ('31 天大月（31 天：15 天 + 16 天）', 15, 31)
) AS t(plan_note, used_days, total_days);

-- 2. GENERATED ALWAYS AS (...) STORED + Expression Index 實測
CREATE TEMP TABLE enterprise_invoices (
  invoice_no TEXT PRIMARY KEY,
  merchant_name TEXT NOT NULL,
  gross_amount NUMERIC NOT NULL,
  net_amount NUMERIC GENERATED ALWAYS AS ((dizhi_tw_vat_split(gross_amount, 0.05)->>'net')::numeric) STORED,
  tax_amount NUMERIC GENERATED ALWAYS AS ((dizhi_tw_vat_split(gross_amount, 0.05)->>'tax')::numeric) STORED,
  amount_upper TEXT GENERATED ALWAYS AS (dizhi_tw_amount_upper(gross_amount::bigint)) STORED
);

CREATE INDEX idx_enterprise_invoices_tier_fee
  ON enterprise_invoices (
    dizhi_tiered_fee(
      gross_amount,
      ARRAY[500000, 2000000, 5000000]::numeric[],
      ARRAY[0.08, 0.06, 0.045, 0.03]::numeric[]
    )
  );

INSERT INTO enterprise_invoices (invoice_no, merchant_name, gross_amount) VALUES
  ('INV-2026-1101', '山嵐焙豆所', 1234500),
  ('INV-2026-1102', '田埂小農舖', 420000),
  ('INV-2026-1103', '海灣聯名大標案', 12000000);

SELECT invoice_no, merchant_name, gross_amount, net_amount, tax_amount, amount_upper
FROM enterprise_invoices
ORDER BY invoice_no;

-- 3. pg_proc 目錄契約稽核：16 支函式全部 IMMUTABLE + STRICT + PARALLEL SAFE
SELECT
  count(*) AS total_functions,
  count(*) FILTER (WHERE provolatile = 'i' AND proisstrict AND proparallel = 's') AS pure_contract_ok
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname LIKE 'dizhi_%';

-- 4. 三路 Test Oracle 位元一致驗證：Way 1 (Rust public) vs Way 2 (standalone portable) vs Way 3 (pg_tle pgtle_ext)
WITH checks(fn_name, w1, w2, w3) AS (
  VALUES
    ('dizhi_allocate_exact',
      public.dizhi_allocate_exact(500, ARRAY[1480,1120,850]::numeric[], 0)::text,
      portable.dizhi_allocate_exact(500, ARRAY[1480,1120,850]::numeric[], 0)::text,
      pgtle_ext.dizhi_allocate_exact(500, ARRAY[1480,1120,850]::numeric[], 0)::text),
    ('dizhi_allocate_equal',
      public.dizhi_allocate_equal(1000, 3, 0)::text,
      portable.dizhi_allocate_equal(1000, 3, 0)::text,
      pgtle_ext.dizhi_allocate_equal(1000, 3, 0)::text),
    ('dizhi_round_half_even',
      public.dizhi_round_half_even(2.5, 0)::text,
      portable.dizhi_round_half_even(2.5, 0)::text,
      pgtle_ext.dizhi_round_half_even(2.5, 0)::text),
    ('dizhi_round_tw_tax',
      public.dizhi_round_tw_tax(2.5)::text,
      portable.dizhi_round_tw_tax(2.5)::text,
      pgtle_ext.dizhi_round_tw_tax(2.5)::text),
    ('dizhi_tw_vat_split',
      public.dizhi_tw_vat_split(12000000, 0.05)::text,
      portable.dizhi_tw_vat_split(12000000, 0.05)::text,
      pgtle_ext.dizhi_tw_vat_split(12000000, 0.05)::text),
    ('dizhi_tw_vat_add',
      public.dizhi_tw_vat_add(11428571, 0.05)::text,
      portable.dizhi_tw_vat_add(11428571, 0.05)::text,
      pgtle_ext.dizhi_tw_vat_add(11428571, 0.05)::text),
    ('dizhi_tiered_fee',
      public.dizhi_tiered_fee(12000000, ARRAY[500000,2000000,5000000]::numeric[], ARRAY[0.08,0.06,0.045,0.03]::numeric[])::text,
      portable.dizhi_tiered_fee(12000000, ARRAY[500000,2000000,5000000]::numeric[], ARRAY[0.08,0.06,0.045,0.03]::numeric[])::text,
      pgtle_ext.dizhi_tiered_fee(12000000, ARRAY[500000,2000000,5000000]::numeric[], ARRAY[0.08,0.06,0.045,0.03]::numeric[])::text),
    ('dizhi_effective_rate',
      public.dizhi_effective_rate(12000000, ARRAY[500000,2000000,5000000]::numeric[], ARRAY[0.08,0.06,0.045,0.03]::numeric[])::text,
      portable.dizhi_effective_rate(12000000, ARRAY[500000,2000000,5000000]::numeric[], ARRAY[0.08,0.06,0.045,0.03]::numeric[])::text,
      pgtle_ext.dizhi_effective_rate(12000000, ARRAY[500000,2000000,5000000]::numeric[], ARRAY[0.08,0.06,0.045,0.03]::numeric[])::text),
    ('dizhi_pmt',
      public.dizhi_pmt(12000000, 0.036, 12, 0)::text,
      portable.dizhi_pmt(12000000, 0.036, 12, 0)::text,
      pgtle_ext.dizhi_pmt(12000000, 0.036, 12, 0)::text),
    ('dizhi_amortize_summary',
      public.dizhi_amortize_summary(12000000, 0.036, 12, 0)::text,
      portable.dizhi_amortize_summary(12000000, 0.036, 12, 0)::text,
      pgtle_ext.dizhi_amortize_summary(12000000, 0.036, 12, 0)::text),
    ('dizhi_amortize_period(12)',
      public.dizhi_amortize_period(12000000, 0.036, 12, 12, 0)::text,
      portable.dizhi_amortize_period(12000000, 0.036, 12, 12, 0)::text,
      pgtle_ext.dizhi_amortize_period(12000000, 0.036, 12, 12, 0)::text),
    ('dizhi_npv',
      public.dizhi_npv(0.06, ARRAY[-2500000,850000,980000,1120000,1250000]::numeric[])::text,
      portable.dizhi_npv(0.06, ARRAY[-2500000,850000,980000,1120000,1250000]::numeric[])::text,
      pgtle_ext.dizhi_npv(0.06, ARRAY[-2500000,850000,980000,1120000,1250000]::numeric[])::text),
    ('dizhi_cagr',
      public.dizhi_cagr(4800000, 12960000, 3)::text,
      portable.dizhi_cagr(4800000, 12960000, 3)::text,
      pgtle_ext.dizhi_cagr(4800000, 12960000, 3)::text),
    ('dizhi_tw_amount_upper',
      public.dizhi_tw_amount_upper(1234500)::text,
      portable.dizhi_tw_amount_upper(1234500)::text,
      pgtle_ext.dizhi_tw_amount_upper(1234500)::text),
    ('dizhi_reconcile_diff',
      public.dizhi_reconcile_diff(12000000, 12000000, 0)::text,
      portable.dizhi_reconcile_diff(12000000, 12000000, 0)::text,
      pgtle_ext.dizhi_reconcile_diff(12000000, 12000000, 0)::text),
    ('dizhi_prorate_days',
      public.dizhi_prorate_days(18000, 11, 29, 0)::text,
      portable.dizhi_prorate_days(18000, 11, 29, 0)::text,
      pgtle_ext.dizhi_prorate_days(18000, 11, 29, 0)::text)
)
SELECT
  count(*) AS functions_compared,
  count(*) FILTER (WHERE w1 = w2 AND w2 = w3) AS exact_3way_matches,
  count(*) FILTER (WHERE w1 <> w2 OR w2 <> w3) AS mismatch_count
FROM checks;
COMMIT;

