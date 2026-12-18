---
title: "櫻花鉤吻鮭（guimeiyu）× PG 19 實戰（2）：Unicode／CJK 編輯距離、Jaro-Winkler 與 N-gram 相似度"
date: 2026-12-18T08:11:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "guimeiyu", "Levenshtein", "Jaro-Winkler", "N-gram"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/guimeiyu-hero.png"
  alt: "櫻花鉤吻鮭 guimeiyu — Unicode/CJK 編輯距離與相似度"
---

中文與英文的模糊比對有一個根本差異：英文字串很長、單字靠空白切分；中文字串通常只有 2～12 個字元，換掉 1 個字（例如「台灣」vs「臺灣」、「松仁路」vs「松智路」）或手誤顛倒相鄰兩字（「櫻花鉤吻鮭」vs「櫻花吻鉤鮭」），不同演算法給出的直覺差距非常大。

## 7 個 Unicode-native 距離與相似度函式

`guimeiyu` 全程以 Unicode scalar value（Rust `char`）運算，絕不會把 UTF-8 多位元組漢字切斷：

```sql
-- 1. 編輯距離（支援 max_dist 剪枝，超過上限早停回傳 -1）
SELECT guimeiyu_levenshtein('台灣積體電路', '臺灣積體電路');          -- 1
SELECT guimeiyu_levenshtein('dixon', 'dicksonx', 2);               -- -1 (早停)

-- 2. Damerau-Levenshtein（相鄰字元換位只算 1 次）
SELECT guimeiyu_damerau_levenshtein('martha', 'marhta');           -- 1
SELECT guimeiyu_levenshtein('martha', 'marhta');                   -- 2

-- 3. Jaro-Winkler（前綴相符給予加權，特別適合公司名／人名）
SELECT round(guimeiyu_jaro_winkler('台灣積體電路', '台灣積體電廠')::numeric, 4);

-- 4. CJK Bigram Dice 與 Jaccard（適合地址與長字串局部重疊）
SELECT round(guimeiyu_ngram_dice('台北市信義區松仁路', '台北市信義區松智路', 2)::numeric, 4);
SELECT round(guimeiyu_ngram_jaccard('台北市信義區松仁路', '台北市信義區松智路', 2)::numeric, 4);
```

## 為什麼 Bigram Dice 在 PostgreSQL 單核快 6.57×？

如果用 Pure SQL 算 Bigram Dice，每一筆配對都必須 `generate_series` 拆字、做兩次 `DISTINCT`、再跑 `INTERSECT` 與三次子查詢 `count(*)`；在 20,000 組中文地址配對下（Rocky Linux 10.3 `x86_64` + PG 19.0，強制單核 `max_parallel_workers_per_gather = 0`）：

- **Pure SQL**：`233.54 ms`
- **`guimeiyu_ngram_dice(a, b, 2)`**：**`35.53 ms`**（**6.57×**，總和精確一致 `14066.3238`）

Rust 端將兩個字串的 Bigram 集合直接做排序去重與雙指標交集，零 SQL 執行器開銷、零臨時表分配，且在 400 筆 Python Oracle 檢核中達成 **`max_abs_err = 0.000e+00`**。
