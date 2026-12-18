---
title: "櫻花鉤吻鮭（guimeiyu）× PG 19 實戰（5）：批次模糊最佳配對、Union-Find 主檔去重分群與全系列基準總結"
date: 2026-12-18T08:14:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "guimeiyu", "去重分群", "Union-Find", "台灣野生動物擴充系列"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/guimeiyu-hero.png"
  alt: "櫻花鉤吻鮭 guimeiyu — 批次模糊配對與 Union-Find 主檔去重"
---

有了距離演算法與台灣主檔正規化，最後一哩路就是**批次比對**與**自動去重分群**。`guimeiyu` 把 Jaro-Winkler 與 Bigram Dice 結合成複合分數，並內建 Union-Find（Disjoint Set Union）連通元件演算法，讓一條 SQL 就能把同義客戶／廠商收斂成群組編號。

## 批次最佳配對與 Union-Find 分群實戰

```sql
-- 1. 單筆查詢對候選陣列找最佳匹配（內建 CJK 正規化 + 複合相似度）
SELECT guimeiyu_best_match(
    '台積電製造',
    ARRAY['鴻海精密', '台灣積體電路製造', '聯發科技'],
    0.30
);
-- => 台灣積體電路製造

-- 2. 公司名稱專屬模糊配對（先剝除法定後綴再比對）
SELECT round(guimeiyu_fuzzy_match_company(
    '台灣積體電路股份有限公司',
    '臺灣積體電路(股)公司'
)::numeric, 4);
-- => 1.0000

-- 3. Union-Find 連通元件分群（回傳 1-based 群組編號陣列）
SELECT guimeiyu_dedup_clusters(
    ARRAY['台積電', '台灣積體電路', '台積電股'],
    0.65
);
-- => {1,2,1}
```

## PG 19 單核基準總結（5 項實測全記錄）

測試環境：**Rocky Linux 10.3（`x86_64`）+ PostgreSQL 19.0 + `pgrx 0.19.5`**，`SET max_parallel_workers_per_gather = 0`，5 次熱身後取中位數：

| 基準查詢 | 資料規模 | `guimeiyu` (ms) | Pure SQL (ms) | 單核加速比 |
|---|---:|---:|---:|---:|
| Q1 台灣統一編號檢核（2023 除以 5 新規） | 100,000 筆 | **10.03** | 110.97 | **11.06×** |
| Q2 台灣公司名稱正規化 | 50,000 筆 | **30.01** | 112.76 | **3.76×** |
| Q3 CJK Bigram Dice 相似度 | 20,000 組 | **35.53** | 233.54 | **6.57×** |
| Q4 台灣地址正規化（通用中文數字 vs 寫死 `replace`） | 10,000 筆 | 13.38 | 11.59 | 0.87× |
| Q5 批次模糊最佳配對（2,000 × 10 候選） | 20,000 次比對 | **18.80** | 70.86 | **3.77×** |

## 台灣野生動物 × PostgreSQL 19 五連發收官

隨著最後一隻 **櫻花鉤吻鮭（`guimeiyu`）** 發布 `v0.1.0`，這一輪五隻台灣原生動物 PostgreSQL 19 Rust（`pgrx`）擴充家族全部就位：

1. **台灣黑熊（`heixiong`）** — 雙變數統計、相關係數與線性回歸
2. **穿山甲（`chuanshanjia`）** — 原生二進位 JSONB 路徑、Diff 與結構清洗
3. **台灣藍鵲（`lanque`）** — 台灣行事曆、SLA 工作時間與區間掃描線代數
4. **台灣梅花鹿（`meihualu`）** — 漏斗分析、留存矩陣、Session 切分與路徑轉移
5. **櫻花鉤吻鮭（`guimeiyu`）** — Unicode／CJK 模糊比對、台灣主檔正規化與去重分群

原始碼與完整實測腳本皆公開於 [bunko666-cloud/guimeiyu](https://github.com/bunko666-cloud/guimeiyu)。
