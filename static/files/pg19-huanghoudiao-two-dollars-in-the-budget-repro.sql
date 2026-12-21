-- =============================================================================
-- 《第十八部：預算表裡多出來的那兩塊錢》
-- PostgreSQL 19.0 + 黃喉貂 huanghoudiao 0.1.0 × 八色鳥 baseniao 0.2.1
-- 島嶼百貨（Island Mall）全書可重現 SQL 實測套件
-- =============================================================================

\timing on

SELECT version();
SELECT extname, extversion FROM pg_extension WHERE extname IN ('huanghoudiao', 'baseniao') ORDER BY extname;

-- 1. 驗證 14 個黃喉貂函式皆為 IMMUTABLE + PARALLEL SAFE
SELECT proname, provolatile, proparallel
FROM pg_proc p
JOIN pg_depend d ON d.objid = p.oid
JOIN pg_extension e ON e.oid = d.refobjid
WHERE e.extname = 'huanghoudiao' AND d.deptype = 'e'
ORDER BY proname;

-- 2. 場景一：預算表裡多出來的那兩塊錢（6 檔期共用 1,000,000 元等權重分攤）
--    對照：傳統 ROUND 四捨五入總和為 1,000,002（平白多出 2 元）
SELECT
    6 * ROUND(1000000.0 / 6.0, 0) AS naive_round_sum,
    6 * ROUND(1000000.0 / 6.0, 0) - 1000000 AS naive_drift_dollars,
    hhd_allocate(1000000, ARRAY[1,1,1,1,1,1], 0) AS hhd_hamilton_alloc,
    (SELECT SUM(v) FROM unnest(hhd_allocate(1000000, ARRAY[1,1,1,1,1,1], 0)) AS v) AS hhd_sum;

-- 3. 場景二：島嶼百貨月度損益階層滾算（含 Memo 專職人力與毛利率 / 營益率）
WITH model AS (
  SELECT
    '[
      {"id":"EBIT","parent":null,"op":"+","label":"營業利益"},
      {"id":"GROSS_PROFIT","parent":"EBIT","op":"+","label":"營業毛利"},
      {"id":"NET_REV","parent":"GROSS_PROFIT","op":"+","label":"淨營收"},
      {"id":"REV_GIFT","parent":"NET_REV","op":"+","label":"企業禮盒館"},
      {"id":"REV_SELECT","parent":"NET_REV","op":"+","label":"在地選物館"},
      {"id":"REV_COLD","parent":"NET_REV","op":"+","label":"冷鏈農產館"},
      {"id":"REV_TEA","parent":"NET_REV","op":"+","label":"茶酒器物館"},
      {"id":"COGS_GOODS","parent":"GROSS_PROFIT","op":"-","label":"商品進貨成本"},
      {"id":"COGS_LOGISTICS","parent":"GROSS_PROFIT","op":"-","label":"冷鏈與包材成本"},
      {"id":"OPEX_MKT","parent":"EBIT","op":"-","label":"行銷推廣費"},
      {"id":"OPEX_CS","parent":"EBIT","op":"-","label":"客服與營運費"},
      {"id":"OPEX_IT","parent":"EBIT","op":"-","label":"資訊維運費"},
      {"id":"MEMO_HC","parent":"EBIT","op":"~","label":"備忘專職人數"},
      {"id":"GM_PCT","parent":"GROSS_PROFIT","op":"ratio","label":"毛利率","numerator":"GROSS_PROFIT","denominator":"NET_REV"},
      {"id":"OM_PCT","parent":"EBIT","op":"ratio","label":"營益率","numerator":"EBIT","denominator":"NET_REV"}
    ]'::jsonb AS nodes,
    '{
      "REV_GIFT": 8400000,
      "REV_SELECT": 5200000,
      "REV_COLD": 3600000,
      "REV_TEA": 2800000,
      "COGS_GOODS": 11200000,
      "COGS_LOGISTICS": 1600000,
      "OPEX_MKT": 2100000,
      "OPEX_CS": 1500000,
      "OPEX_IT": 600000,
      "MEMO_HC": 42
    }'::jsonb AS leaves
)
SELECT
    hhd_hierarchy_validate(nodes) ->> 'valid' AS hierarchy_valid,
    (SELECT elem ->> 'value' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'NET_REV') AS net_rev,
    (SELECT elem ->> 'value' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'GROSS_PROFIT') AS gross_profit,
    (SELECT elem ->> 'value' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'EBIT') AS ebit,
    (SELECT elem ->> 'ratio_pct' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'GM_PCT') AS gm_pct,
    (SELECT elem ->> 'ratio_pct' FROM jsonb_array_elements(hhd_hierarchy_rollup(nodes, leaves)) elem WHERE elem ->> 'id' = 'OM_PCT') AS om_pct,
    hhd_hierarchy_explain(nodes, leaves, 'EBIT') ->> 'formula' AS ebit_formula
FROM model;

-- 4. 場景三：淑芬的 2027 滾動年度預算重編（鎖定已實現 Q1 = 38,500,000，全年目標調升至 190,000,000）
SELECT
    hhd_spread_topdown(
        190000000,
        ARRAY[20, 22, 24, 34],
        ARRAY[true, false, false, false],
        ARRAY[38500000, 0, 0, 0],
        0
    ) AS q1_to_q4_revised_budget,
    (SELECT SUM(v) FROM unnest(hhd_spread_topdown(
        190000000,
        ARRAY[20, 22, 24, 34],
        ARRAY[true, false, false, false],
        ARRAY[38500000, 0, 0, 0],
        0
    )) AS v) AS total_check;

-- 5. 場景四：後勤三池二階段瀑布分攤（IT → 冷鏈倉儲 / 客服 → 四品牌館）
SELECT jsonb_pretty(
    hhd_allocate_waterfall(
        '[
          {"from":"IT","targets":[
            {"to":"WAREHOUSE","weight":30},
            {"to":"CS","weight":20},
            {"to":"GIFT","weight":25},
            {"to":"SELECT","weight":25}
          ]},
          {"from":"WAREHOUSE","targets":[
            {"to":"GIFT","weight":35},
            {"to":"SELECT","weight":25},
            {"to":"COLD","weight":40}
          ]},
          {"from":"CS","targets":[
            {"to":"GIFT","weight":30},
            {"to":"SELECT","weight":30},
            {"to":"COLD","weight":20},
            {"to":"TEA","weight":20}
          ]}
        ]'::jsonb,
        '{"IT": 600000, "WAREHOUSE": 1600000, "CS": 1500000}'::jsonb,
        0
    )
) AS waterfall_result;

-- 6. 場景五：Q4 大檔檢討會 — 四品牌館（含海外選物館日圓匯率）四因子差異橋接
WITH items AS (
  SELECT '[
    {"item":"企業禮盒館","base_qty":4200,"base_price":1800,"base_rate":1.0,"actual_qty":4800,"actual_price":1850,"actual_rate":1.0},
    {"item":"在地選物館","base_qty":6500,"base_price":820,"base_rate":1.0,"actual_qty":6100,"actual_price":850,"actual_rate":1.0},
    {"item":"冷鏈農產館","base_qty":3000,"base_price":1150,"base_rate":1.0,"actual_qty":3300,"actual_price":1120,"actual_rate":1.0},
    {"item":"海外代購館","base_qty":1200,"base_price":4800,"base_rate":0.210,"actual_qty":1400,"actual_price":4800,"actual_rate":0.222}
  ]'::jsonb AS j
)
SELECT
    (b ->> 'base_total')::numeric AS base_total,
    (b ->> 'volume_variance')::numeric AS volume_variance,
    (b ->> 'mix_variance')::numeric AS mix_variance,
    (b ->> 'price_variance')::numeric AS price_variance,
    (b ->> 'fx_variance')::numeric AS fx_variance,
    (b ->> 'actual_total')::numeric AS actual_total,
    (b ->> 'residual')::numeric AS residual
FROM (SELECT hhd_variance_bridge(j) AS b FROM items) t;

-- 7. 場景六：2027 營業利益敏感度試算矩陣（銷量變動 × 單價變動，固定成本 42,000,000，變動成本率 64%）
SELECT
    elem ->> 'volume_pct' AS vol_pct,
    elem ->> 'price_pct' AS price_pct,
    round((elem ->> 'operating_income')::numeric, 0) AS operating_income,
    round((elem ->> 'operating_margin_pct')::numeric, 2) AS op_margin_pct
FROM jsonb_array_elements(
    hhd_whatif_sensitivity(
        '{"revenue": 190000000, "variable_cost_ratio": 0.64, "fixed_cost": 42000000, "fx_rate": 1.0}'::jsonb,
        '{"volume_pct": [-0.10, -0.05, 0.0, 0.05, 0.10], "price_pct": [-0.04, -0.02, 0.0, 0.02, 0.04], "fx_pct": [0.0]}'::jsonb
    )
) elem
ORDER BY (elem ->> 'volume_pct')::float8, (elem ->> 'price_pct')::float8;

-- 8. 場景七：50,000 筆模擬品項預算 PG 19 Parallel Query 實測（Serial vs 4 Parallel Workers）
DROP TABLE IF EXISTS island_sku_budgets;
CREATE TABLE island_sku_budgets AS
SELECT
    g AS sku_id,
    100000.0 + (g % 50) * 2500.0 AS target_total,
    ARRAY[20.0 + (g % 5), 22.0, 24.0, 34.0 - (g % 5)]::double precision[] AS weights,
    ARRAY[true, false, false, false]::boolean[] AS locked_mask,
    ARRAY[25000.0 + (g % 20) * 500.0, 0.0, 0.0, 0.0]::double precision[] AS locked_vals
FROM generate_series(1, 50000) AS g;
ANALYZE island_sku_budgets;

SET max_parallel_workers_per_gather = 0;
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*), SUM((hhd_spread_topdown(target_total, weights, locked_mask, locked_vals, 0))[4])
FROM island_sku_budgets;

SET max_parallel_workers_per_gather = 4;
SET parallel_setup_cost = 0;
SET parallel_tuple_cost = 0;
EXPLAIN (ANALYZE, BUFFERS)
SELECT COUNT(*), SUM((hhd_spread_topdown(target_total, weights, locked_mask, locked_vals, 0))[4])
FROM island_sku_budgets;

DROP TABLE island_sku_budgets;
