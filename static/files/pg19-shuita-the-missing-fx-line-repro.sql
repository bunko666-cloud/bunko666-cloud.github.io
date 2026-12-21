-- ============================================================================
-- 第十九部：《合併工作底稿上少掉的那條匯差》可重現驗證套件
-- 環境：PostgreSQL 19.0 + shuita 0.1.0 + huanghoudiao 0.1.0
-- 場景：海風戶外用品集團（台北母公司 TWD、台中精密廠 TWD、東京販賣社 JPY、新加坡區域中心 USD）
-- ============================================================================

\pset pager off
\timing on

SELECT version();
SELECT extname, extversion
FROM pg_extension
WHERE extname IN ('shuita', 'huanghoudiao')
ORDER BY extname;

-- 1. 函式純度稽核：確認 12 支 sht_* 全數為 IMMUTABLE + PARALLEL SAFE
SELECT count(*) AS total_funcs,
       count(*) FILTER (WHERE provolatile = 'i' AND proparallel = 's') AS immutable_parallel_safe
FROM pg_proc
WHERE proname LIKE 'sht_%';

-- 2. Ch02：多層交叉持股有效權益求解
-- 台北母公司持台中 80%、東京 60%、新加坡 70%；台中持東京 15%、新加坡 10%；新加坡反持台中 5%
SELECT jsonb_pretty(
  sht_ownership_effective(
    '[
      {"investor": "TW_PARENT", "investee": "TW_MFG",   "pct": 0.80},
      {"investor": "TW_PARENT", "investee": "JP_SALES", "pct": 0.60},
      {"investor": "TW_PARENT", "investee": "SG_HUB",   "pct": 0.70},
      {"investor": "TW_MFG",    "investee": "JP_SALES", "pct": 0.15},
      {"investor": "TW_MFG",    "investee": "SG_HUB",   "pct": 0.10},
      {"investor": "SG_HUB",    "investee": "TW_MFG",   "pct": 0.05}
    ]'::jsonb,
    'TW_PARENT'
  )
) AS cross_holding_ownership;

-- 3. Ch03：東京販賣社（JPY → TWD）IAS 21 三軌外幣換算與 CTA 三段拆解
-- 期初匯率 0.2320、平均匯率 0.2230、期末匯率 0.2140、歷史股本匯率 0.2350、股利日匯率 0.2200
SELECT jsonb_pretty(
  sht_translate_ias21(
    '[
      {"code": "1100", "name": "現金與應收",   "category": "asset",     "local_amount": 180000000},
      {"code": "1300", "name": "存貨",         "category": "asset",     "local_amount":  95000000},
      {"code": "1600", "name": "不動產廠房",   "category": "asset",     "local_amount": 125000000},
      {"code": "2100", "name": "應付與借款",   "category": "liability", "local_amount": 140000000},
      {"code": "3100", "name": "股本",         "category": "equity",    "local_amount": 150000000, "hist_rate": 0.2350},
      {"code": "3300", "name": "期初保留盈餘", "category": "equity",    "local_amount":  70000000, "hist_rate": 0.2320},
      {"code": "4100", "name": "銷貨收入",     "category": "revenue",   "local_amount": 210000000},
      {"code": "5100", "name": "成本與費用",   "category": "expense",   "local_amount": 170000000}
    ]'::jsonb,
    '{"closing": 0.2140, "average": 0.2230, "historical": 0.2350}'::jsonb
  )
) AS jp_ias21_translation;

SELECT jsonb_pretty(
  sht_fx_cta_explain(
    220000000.0,  -- opening_net_assets (JPY)
    0.2320,       -- opening_rate
    40000000.0,   -- net_income (JPY)
    0.2230,       -- avg_rate
    0.2140,       -- closing_rate
    10000000.0,   -- dividends (JPY)
    0.2200        -- div_rate
  )
) AS jp_cta_explain;

-- 4. Ch04：台中精密廠逆流銷貨予東京販賣社之存貨未實現內部損益（UPII）與 DTA 20%
-- 內部銷貨 12,000,000、內部成本 8,400,000、季底未售比率 40%、所得稅率 20%、台中有效持股 83.9196%
SELECT jsonb_pretty(
  sht_unrealized_profit(
    12000000.0,
    8400000.0,
    0.40,
    0.20,
    'upstream',
    0.8391959798994975
  )
) AS upii_upstream_dta;

-- 5. Ch10：IFRS 3 併購商譽與 NCI 兩種衡量方法對照（比例份額法 vs 公允價值法）
SELECT 'proportionate' AS method,
       jsonb_pretty(sht_goodwill_calc(52000000.0, 60000000.0, 0.80, 'proportionate', 0.0)) AS result
UNION ALL
SELECT 'fair_value' AS method,
       jsonb_pretty(sht_goodwill_calc(52000000.0, 60000000.0, 0.80, 'fair_value', 13500000.0)) AS result;

-- 6. Ch10：少數股權（NCI）損益與權益拆分
SELECT jsonb_pretty(
  sht_nci_split(18000000.0, 95000000.0, 0.8391959798994975, 1152000.0)
) AS tw_mfg_nci_split;

-- 7. Ch11：單條 SQL 串接 黃喉貂 huanghoudiao（互惠分攤）× 水獺 shuita（公司間對帳與沖銷）
WITH reciprocal_alloc AS (
  SELECT hhd_allocate_reciprocal(
    '{"TW_IT": 6000000, "SG_LOG": 4000000}'::jsonb,
    '{
      "TW_IT":  {"SG_LOG": 0.20, "TW_PARENT": 0.30, "TW_MFG": 0.25, "JP_SALES": 0.25},
      "SG_LOG": {"TW_IT":  0.10, "TW_PARENT": 0.20, "TW_MFG": 0.30, "JP_SALES": 0.40}
    }'::jsonb
  ) AS alloc
),
ic_entries AS (
  SELECT jsonb_build_array(
    jsonb_build_object('entity', 'TW_PARENT', 'counterparty', 'TW_MFG',    'pair_type', 'AR_AP', 'side', 'seller', 'amount', ROUND(((alloc->'final_operating_costs'->>'TW_MFG')::numeric), 2)),
    jsonb_build_object('entity', 'TW_MFG',    'counterparty', 'TW_PARENT', 'pair_type', 'AR_AP', 'side', 'buyer',  'amount', ROUND(((alloc->'final_operating_costs'->>'TW_MFG')::numeric), 2)),
    jsonb_build_object('entity', 'TW_PARENT', 'counterparty', 'JP_SALES',  'pair_type', 'AR_AP', 'side', 'seller', 'amount', ROUND(((alloc->'final_operating_costs'->>'JP_SALES')::numeric), 2)),
    jsonb_build_object('entity', 'JP_SALES',  'counterparty', 'TW_PARENT', 'pair_type', 'AR_AP', 'side', 'buyer',  'amount', ROUND(((alloc->'final_operating_costs'->>'JP_SALES')::numeric), 2))
  ) AS entries,
  (alloc->>'conservation_diff')::numeric AS hhd_conservation_diff,
  alloc->'final_operating_costs' AS hhd_allocations
  FROM reciprocal_alloc
)
SELECT hhd_conservation_diff,
       jsonb_pretty(hhd_allocations) AS hhd_allocations,
       jsonb_pretty(sht_ic_match(entries, 1.0)) AS ic_match,
       jsonb_pretty(sht_ic_eliminate(entries, 'seller_wins')) AS ic_eliminate
FROM ic_entries;

-- 8. Ch11-12：海風控股 Q1 集團四柱合併試算表與借貸平衡檢核
WITH consolidated AS (
  SELECT sht_consolidate_tb(
    '[
      {"entity": "TW_PARENT", "method": "parent", "effective_pct": 1.0000,
       "assets": 287000000, "liabilities": 92000000, "equity": 165000000, "revenue": 98000000, "expenses": 68000000},
      {"entity": "TW_MFG",    "method": "full",   "effective_pct": 0.8392,
       "assets": 193000000, "liabilities": 80000000, "equity":  95000000, "revenue": 82000000, "expenses": 64000000},
      {"entity": "JP_SALES",  "method": "full",   "effective_pct": 0.7259,
       "assets":  85600000, "liabilities": 29960000, "equity":  51490000, "revenue": 46830000, "expenses": 37910000, "cta": -4770000},
      {"entity": "SG_HUB",    "method": "full",   "effective_pct": 0.7839,
       "assets":  72000000, "liabilities": 24000000, "equity":  40000000, "revenue": 36000000, "expenses": 28000000}
    ]'::jsonb,
    '[
      {"assets": -12000000, "liabilities": -12000000, "equity": 0,         "revenue": 0,         "expenses": 0},
      {"assets":  -1440000, "liabilities": 0,         "equity": 0,         "revenue": -12000000, "expenses": -10560000},
      {"assets": -88000000, "liabilities": 0,         "equity": -88000000, "revenue": 0,         "expenses": 0}
    ]'::jsonb
  ) AS res
)
SELECT jsonb_pretty(res) AS consolidated_tb,
       jsonb_pretty(sht_balance_check(res || '{"entity":"SEABREEZE_GROUP"}'::jsonb, 0.01)) AS balance_check
FROM consolidated;
