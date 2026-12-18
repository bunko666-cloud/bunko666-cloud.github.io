---
title: "櫻花鉤吻鮭（guimeiyu）× PG 19 實戰（3）：台灣公司名稱與中文門牌地址正規化"
date: 2026-12-18T08:12:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "guimeiyu", "地址正規化", "公司名稱清洗"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/guimeiyu-hero.png"
  alt: "櫻花鉤吻鮭 guimeiyu — 台灣公司名稱與地址正規化"
---

模糊比對真正決定準確率的，往往不是最後那一步距離公式，而是**比對前的正規化（Normalization）**。如果沒有先剝掉「股份有限公司」、「（股）公司」、全形英數與中文門牌數字，「台灣積體電路製造股份有限公司」和「臺灣積體電路製造(股)公司」的字面相似度會被後綴拖垮。

## 三段式台灣主檔正規化

```sql
-- 1. 通用 CJK 清洗（全形轉半形、ASCII 小寫、去標點、壓空白、臺→台）
SELECT guimeiyu_normalize_cjk('　台灣　ＴＳＭＣ（新竹）');
-- => 台灣 tsmc新竹

-- 2. 台灣公司名稱正規化（剝除法定後綴並收斂內部空白）
SELECT guimeiyu_normalize_tw_company('台灣積體電路製造股份有限公司');
-- => 台灣積體電路製造
SELECT guimeiyu_normalize_tw_company('臺灣　鴻海精密工業有限公司');
-- => 台灣鴻海精密工業

-- 3. 台灣中文門牌地址正規化（支援中文數字 1..9999 + 段/巷/弄/號/樓/室/之）
SELECT guimeiyu_normalize_tw_address('臺北市信義區松仁路三段十二號五樓之三');
-- => 台北市信義區松仁路3段12號5樓-3
SELECT guimeiyu_normalize_tw_address('臺中市西屯區台灣大道二段一百零五號');
-- => 台中市西屯區台灣大道2段105號
```

## 誠實的單核基準對比：什麼時候快、什麼時候打平？

在 PG 19.0 單核實測中，我們刻意同時放了兩個對照組：

1. **Q2 台灣公司名稱正規化（50,000 筆）**：
   - `guimeiyu_normalize_tw_company`：**`30.01 ms`** vs Pure SQL 三層 `regexp_replace` **`112.76 ms`** → **3.76×**。
2. **Q4 台灣地址正規化（10,000 筆）**：
   - `guimeiyu_normalize_tw_address`（通用中文數字解析器，支援 1～9999 任意門牌）：**`13.38 ms`**
   - Pure SQL 寫死 10 個固定字串的 `replace()` 鏈：**`11.59 ms`**（`0.87×`）

這個 `0.87×` 是非常值得寫下來的工程真相：當資料集裡剛好只有 3 種已知門牌時，寫死 10 層 `replace()` 在純 C 的 PG 內建函式裡確實略快 `1.79 ms`；但在真實世界裡，你不可能把 `一號` 到 `九千九百九十九號` 全寫成 `replace()` 鏈。`guimeiyu_normalize_tw_address` 用幾乎同樣的毫秒級代價，換來完整的中文門牌語法解析，而且可以直接建表達式索引！
