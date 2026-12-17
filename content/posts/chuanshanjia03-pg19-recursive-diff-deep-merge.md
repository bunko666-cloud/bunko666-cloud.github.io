---
title: "穿山甲（chuanshanjia）× PG 19（三）：稽核追蹤必備——遞迴 Diff、Deep Merge 與資料淨化"
date: 2026-12-18T07:00:00+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "JSONB", "Audit", "chuanshanjia", "穿山甲"]
categories: ["PostgreSQL 實戰"]
cover:
  image: "/images/chuanshanjia-hero.png"
  alt: "穿山甲遞迴 Diff 與 Deep Merge"
  relative: false
---

PostgreSQL 內建的 `||` 運算子對 `jsonb` 做的是**淺層覆寫（shallow merge）**：只要外層 key 相同，裡頭整包巢狀物件會被直接蓋掉，沒改到的子欄位全部消失；而內建的 `jsonb_strip_nulls` 也只清物件裡的 `null`，遇到空字串 `""`、空陣列 `[]`、空物件 `{}` 或是陣列裡的 `null` 就束手無策。

更頭痛的是稽核（Audit Log）：當後台人員修改了一份 80 行深的設定檔，我們需要精準記錄「到底是哪條路徑被 `added`、`removed` 或 `changed`，舊值跟新值各是什麼」。

## 1. 遞迴差異比對：`csj_diff`、`csj_diff_summary`、`csj_changed_keys`

```sql
SELECT *
FROM csj_diff(
    '{"name":"門市A","config":{"timeout":30,"retry":3},"tags":["tea","hot"]}'::jsonb,
    '{"name":"門市A","config":{"timeout":60,"cache":true},"tags":["tea","cold"]}'::jsonb
);
```

結果直接以標準表列回傳，完全適合寫進 `audit_log`：

| `path` | `op` | `old_val` | `new_val` |
|---|---|---|---|
| `$.config.cache` | `added` | `NULL` | `true` |
| `$.config.retry` | `removed` | `3` | `NULL` |
| `$.config.timeout` | `changed` | `30` | `60` |
| `$.tags[1]` | `changed` | `"hot"` | `"cold"` |

如果只需要先判斷「這兩份設定有沒有動過、各動了幾項」，呼叫 `csj_diff_summary(old, new)` 會直接回傳 `(added, removed, changed, total, is_equal)`；想快速抓頂層變動欄位則用 `csj_changed_keys(old, new)`。

## 2. 真正的深層合併：`csj_deep_merge`

`csj_deep_merge(base, patch)` 會遞迴合併兩邊都是物件的分支，保留 `base` 裡沒被動到的子欄位，只在葉節點或陣列處由 `patch` 覆寫：

```sql
SELECT csj_deep_merge(
    '{"db":{"host":"10.0.0.1","port":5432,"pool":{"min":2,"max":10}}}'::jsonb,
    '{"db":{"pool":{"max":32}}}'::jsonb
);
-- {"db": {"host": "10.0.0.1", "port": 5432, "pool": {"min": 2, "max": 32}}}
```

## 3. 資料淨化、白名單遮罩與扁平化

- **`csj_strip_nulls_deep(doc)`**：連同陣列內的 `null` 一起遞迴清除。
- **`csj_strip_empty(doc)`**：遞迴移除 `null`、`""`、`[]`、`{}`，如果某個父物件被清空後變成 `{}`，也會連鎖往上收掉。
- **`csj_pick(doc, keys)` / `csj_omit(doc, keys)`**：回傳 API 前一秒剔除 `password_hash`、`api_secret`，或只保留白名單欄位。
- **`csj_flatten(doc)` 與 `csj_max_depth(doc)`**：把任意深度的 JSONB 攤平成 `(path, value)` 鍵值列，並先檢查最大巢狀深度以防惡意深層 payload。
