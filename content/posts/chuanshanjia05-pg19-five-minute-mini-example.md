---
title: "穿山甲（chuanshanjia）× PG 19（五）：五分鐘複製即跑的完整小範例"
date: 2026-12-18T07:10:00+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "JSONB", "Tutorial", "chuanshanjia", "穿山甲"]
categories: ["PostgreSQL 實戰"]
cover:
  image: "/images/chuanshanjia-hero.png"
  alt: "穿山甲五分鐘小範例"
  relative: false
---

想立刻在自己的 PostgreSQL 19 測試環境體驗 **穿山甲（[chuanshanjia](https://github.com/bunko666-cloud/chuanshanjia)）**？下面這段腳本從建置安裝到四大類函式實戰，五分鐘就能全部跑完。

## 1. 編譯與安裝

```bash
git clone https://github.com/bunko666-cloud/chuanshanjia.git
cd chuanshanjia
cargo pgrx package --pg-config /usr/pgsql-19/bin/pg_config
sudo cp target/release/chuanshanjia-pg19/usr/pgsql-19/lib/chuanshanjia.so /usr/pgsql-19/lib/
sudo cp target/release/chuanshanjia-pg19/usr/pgsql-19/share/extension/chuanshanjia* /usr/pgsql-19/share/extension/
```

## 2. 複製即跑的完整 SQL 範例

```sql
CREATE EXTENSION IF NOT EXISTS chuanshanjia;

-- (1) 訂單明細零展開統計 + 巢狀路徑 + 加權與分類加總
WITH sample_order(items) AS (
    VALUES ('[
      {"sku":"T01","cat":"茶飲","price":65,"qty":2,"meta":{"cost":22}},
      {"sku":"D02","cat":"點心","price":90,"qty":1,"meta":{"cost":38}},
      {"sku":"T03","cat":"茶飲","price":55,"qty":3,"meta":{"cost":18}}
    ]'::jsonb)
)
SELECT
    s.n, s.sum, s.mean, s.median,
    csj_array_sum(items, 'meta.cost')             AS total_unit_cost,
    csj_array_weighted_sum(items, 'price', 'qty') AS order_total,
    csj_array_group_sum(items, 'cat', 'price')    AS by_cat
FROM sample_order,
     LATERAL csj_array_stats(items, 'price') s;

-- (2) 設定檔版本遞迴比對與差異摘要
SELECT * FROM csj_diff(
    '{"timeout":30,"retry":3,"flags":{"beta":false}}'::jsonb,
    '{"timeout":60,"flags":{"beta":true,"canary":1}}'::jsonb
);

SELECT * FROM csj_diff_summary(
    '{"timeout":30,"retry":3}'::jsonb,
    '{"timeout":60,"canary":1}'::jsonb
);

-- (3) 深層合併、清理空值、白名單遮罩與攤平
SELECT csj_deep_merge(
    '{"db":{"host":"10.0.0.1","pool":{"min":2,"max":10}}}'::jsonb,
    '{"db":{"pool":{"max":32}}}'::jsonb
);

SELECT csj_strip_empty('{"a":"","b":[],"c":{"d":null},"keep":42}'::jsonb);
SELECT csj_omit('{"id":1,"name":"穿山甲","secret":"top-secret"}'::jsonb, ARRAY['secret']);
SELECT * FROM csj_flatten('{"order":{"id":101,"tags":["vip","fast"]}}'::jsonb);
SELECT csj_max_depth('{"a":{"b":[{"c":1}]}}'::jsonb);
```

專案完整原始碼與 `v0.1.0` Release 已公開在 [bunko666-cloud/chuanshanjia](https://github.com/bunko666-cloud/chuanshanjia)，歡迎直接試玩或回報你遇到的真實 JSONB 難題！
