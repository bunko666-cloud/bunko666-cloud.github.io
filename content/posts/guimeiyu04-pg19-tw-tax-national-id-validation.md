---
title: "櫻花鉤吻鮭（guimeiyu）× PG 19 實戰（4）：2023 台灣統一編號新規與新式統一證號原生檢核"
date: 2026-12-18T08:13:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "guimeiyu", "統一編號", "身分證字號"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/guimeiyu-hero.png"
  alt: "櫻花鉤吻鮭 guimeiyu — 台灣統一編號與身分證檢核"
---

許多老系統至今還在用「總和除以 10 餘 0」檢核台灣 8 碼統一編號——但**財政部早在 2023 年 4 月起已正式將統一編號邏輯檢核規則改為除以 5 餘 0**（含第 7 碼為 `7` 時 `(sum + 1) % 5 = 0` 的特例）。同樣地，外來人口統一證號也已全面改為「1 碼縣市字母 + `8`/`9` 性別碼 + 8 碼數字」的新制。

## 直接把法規檢核放進 PostgreSQL `CHECK` 約束

```sql
-- 台灣 8 碼統一編號（支援 2023 財政部除以 5 新規）
SELECT guimeiyu_tw_tax_id_valid('22099131');   -- true (台積電)
SELECT guimeiyu_tw_tax_id_valid('04595257');   -- true (第 7 碼為 7 特例)
SELECT guimeiyu_tw_tax_id_valid('12345678');   -- false

-- 台灣國民身分證（第 2 碼 1/2）與新式外來人口統一證號（第 2 碼 8/9）
SELECT guimeiyu_tw_national_id_valid('A123456789');  -- true
SELECT guimeiyu_tw_national_id_valid('A800000014');  -- true (新式統一證號)

-- 直接作為資料表 CHECK 約束
CREATE TABLE tw_vendors (
    vendor_id bigserial PRIMARY KEY,
    tax_id    text NOT NULL CHECK (guimeiyu_tw_tax_id_valid(tax_id)),
    name      text NOT NULL
);
```

## 單核 10 萬筆實測：11.06× 加速

在 Rocky Linux 10.3（`x86_64`）+ PG 19.0 單核環境下，對 100,000 筆互質生成的 8 碼統編（無 `Memoize` 快取偏差）執行批次檢核：

- **Pure SQL**（正規式 + 8 次 `substr(...)::int` 加權分解）：**`110.97 ms`**
- **`guimeiyu_tw_tax_id_valid(tax_id)`**：**`10.03 ms`**（**11.06×**，檢出 22,131 筆完全一致）

Rust 端直接掃描 8 個 ASCII byte、零配置、零型別轉型，10 萬筆只要 10 毫秒，放進批次匯入或 `CHECK` 約束幾乎感覺不到存在。
