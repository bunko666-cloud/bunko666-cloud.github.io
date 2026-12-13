---
title: "公益免費｜一個月午餐時間學好 SQL（30 節零基礎雙庫實戰：PostgreSQL 19 × Oracle 26ai Free）"
description: "完全免費公益開源！每天 15 分鐘午餐時間，用「巷口手搖飲店」4 張表從零學會 SQL：Day 00 環境建置＋Day 01–30 共 31 節講義，PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙庫實機驗證（30 節輸出 0-diff），附 60 支獨立 1080p 操作影片、雙庫建表腳本與一鍵複製練習檔，不收費、無付費牆。"
date: 2026-12-13T17:12:37+08:00
hideMeta: true
---

> **🆓 完全免費公益開源・不收費、無付費牆**：這是謙哥送給所有「想學 SQL 卻不知從何開始」的朋友的零基礎入門課。全套講義、建表腳本與雙庫練習檔，全數公開在 GitHub。

很多人學 SQL 卡在兩件事：教材一開頭就是一大堆語法表，讀完還是不知道能解決什麼工作問題；或是範例只跑在其中一個資料庫，換到公司用的另一套就報錯。

《一個月午餐時間學好 SQL》反過來設計：**每天只花 15 分鐘（一頓午餐的時間）**，全課用同一家「**巷口手搖飲店**」的 4 張小表（`drinks` 10 列、`members` 8 列、`orders` 12 列、`order_items` 18 列），一節只解決一個工作問題。每一節的 SQL 都在 **PostgreSQL 19.0** 與 **Oracle AI Database 26ai Free** 兩個資料庫實機跑過，30 節的輸出逐節比對 **0-diff**，並把兩庫真正會踩到的差異（例如 `LIMIT` 與 `FETCH FIRST`）寫成「差異小筆記」。

{{< youtube id="AzfgSASGY6A" title="一個月午餐時間學好 SQL｜30 節公益免費零基礎雙庫實戰（PostgreSQL 19 × Oracle 26ai Free）60 秒總覽" >}}

![《一個月午餐時間學好 SQL》30 天學習地圖：5 週 30 節，PostgreSQL 19 × Oracle 26ai Free](/images/courses/sql-in-a-month-of-lunches/overview-30days.png)

{{< cta href="https://github.com/bunko666-cloud/sql-in-a-month-of-lunches" label="前往 GitHub 免費取得全套講義與練習檔" note="完全免費公益開源：Day 00–30 Markdown 講義、雙庫建表腳本、一鍵複製 .txt 練習檔，全部公開。" >}}

## 這門課有什麼

- **31 節完整講義**：`Day 00` 環境準備與下載指南，加上 `Day 01`–`Day 30` 每日 15 分鐘午餐實戰，每節固定版型：今天解決什麼工作問題 → 步驟 → PG 19 × Oracle 26ai 差異小筆記 → 3 分鐘午餐小練習 → 明日預告。
- **一份資料貫穿 30 節**：同一家手搖飲店的 4 張表，從第一條 `SELECT` 一路做到 Day 30 的「5 月營收占比總報表」。
- **雙庫實機驗證**：全部 SQL 在 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 實機執行，30 節輸出 0-diff。
- **60 支獨立 1080p 操作影片**：每一節都有 PostgreSQL 19 與 Oracle 26ai Free 各一支獨立操作示範（PG 19 × 30 ＋ Oracle 26ai Free × 30），零基礎跟著敲就能跑通。
- **一鍵複製練習檔**：每節同步提供 `practice_pg19.txt` 與 `practice_oracle26ai.txt`，另有兩庫各一份建表腳本 `setup/init_pg19.sql`、`setup/init_oracle26ai.sql`。

![巷口手搖飲店 4 張表與 PostgreSQL 19 × Oracle 26ai Free 語法重點對照](/images/courses/sql-in-a-month-of-lunches/teashop-schema-dual-engine.png)

## 雙庫語法差異，一次講白

| 情境 | PostgreSQL 19 | Oracle 26ai Free | 兩庫通吃 |
|---|---|---|---|
| 取前 N 筆 | `LIMIT 5` | `LIMIT` 會報錯 | `FETCH FIRST 5 ROWS ONLY` |
| `'台北' \|\| NULL` | 結果為 `NULL` | 結果為 `'台北'` | `COALESCE(city, '未填寫')` |
| 看執行計畫 | `EXPLAIN SELECT ...` | `EXPLAIN PLAN FOR ...` ＋ `DBMS_XPLAN.DISPLAY` | `CREATE INDEX` 語法完全相同 |
| DDL 交易性 | 建表可 `ROLLBACK` | DDL 隱含 `COMMIT` | 練習完用 `DROP TABLE` 清理 |

## 完整課綱（5 週 30 天）

| 週次 | 主題 | 每日內容 |
|---|---|---|
| **Week 1**｜Day 01–06 | 查詢入門 | 第一條 `SELECT`・`WHERE` 條件篩選・`AND`/`OR`/`NOT` 與括號優先順序・`BETWEEN` 與 `IN`・`LIKE` 模糊搜尋・`ORDER BY` 與 Top N |
| **Week 2**｜Day 07–12 | 統計分組 | `AS` 別名與運算・認識 `NULL`（`IS NULL`／`COALESCE`）・`DISTINCT` 去重・五大聚合函式 `COUNT`/`SUM`/`AVG`/`MIN`/`MAX`・`GROUP BY` 分組・`HAVING` vs `WHERE` |
| **Week 3**｜Day 13–18 | 多表 JOIN | 為什麼拆 4 張表（主鍵 PK／外鍵 FK）・`INNER JOIN`・`LEFT JOIN` 揪出 0 消費會員・多表串接算訂單金額 Top 5 與熱銷榜・`UNION` vs `UNION ALL`・文字與日期常用整理 |
| **Week 4**｜Day 19–24 | 異動與 CTE | `CASE WHEN` 條件分級・`INSERT` 新增・`UPDATE` 修改防呆・`DELETE` 與外鍵保護・基礎子查詢・`WITH`（CTE）拆解複雜查詢 |
| **Week 5**｜Day 25–30 | 建表到結業 | `CREATE TABLE` 與資料型別・資料約束（`PK`/`NOT NULL`/`UNIQUE`/`CHECK`）・`VIEW` 檢視表・交易（`BEGIN`/`COMMIT`/`ROLLBACK`）・索引與 `EXPLAIN`・**Day 30 結業總練習：手搖飲店 5 月營收占比總報表** |

![30 節 × 2 個資料庫 = 60 支獨立操作影片，以及講義、練習檔、影片、比對的開源學習流程](/images/courses/sql-in-a-month-of-lunches/video-60-matrix.png)

## 建議學習方式

1. **讀講義**：在 GitHub 打開當天的 `lessons/dayXX/README.md`，先看「今天解決什麼工作問題」。
2. **複製練習檔**：複製 `practice_pg19.txt` 或 `practice_oracle26ai.txt`，貼進你手上的資料庫執行。
3. **看影片跟著敲**：PostgreSQL 19 與 Oracle 26ai Free 各有一支獨立操作示範，挑你用的那一套看。
4. **自己比對**：想學兩套的人，把兩庫輸出逐行核對，並讀「差異小筆記」。

## 適合誰

- 完全沒寫過 SQL，想用最少時間學到「真的能在工作上用」的程度的行政、行銷、業務與數據新手。
- 工作環境同時有 PostgreSQL 與 Oracle，想一次搞懂兩邊共通寫法與差異的新手工程師。
- 想把 SQL 基礎打穩，再往 JOIN、CTE、交易、索引與執行計畫進階的自學者。

## 免費取得

{{< cta href="https://github.com/bunko666-cloud/sql-in-a-month-of-lunches" label="GitHub：bunko666-cloud/sql-in-a-month-of-lunches" note="完全免費公益開源，不收費、無付費牆。Day 00 使用指南在 lessons/day00/README.md。" >}}
