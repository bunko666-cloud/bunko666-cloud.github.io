---
title: "公益免費｜經典 SQL 一百題（不受限 ANSI 版｜PostgreSQL 19 × Oracle 26ai × T-SQL／Babelfish 實戰對照）"
description: "完全免費公益開源！100 題業務實戰，每題同時給出 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 的原生最佳解：Rocky Linux 10.3（x86_64）實機驗證、131/131 比對區塊逐列一致，新增第三版本 T-SQL × Babelfish（Rocky Linux 10.3 aarch64／ARM64 實測，100 題逐題驗證），4 套共用 Schema（25 表 371 列），附 10 支分章實戰影片與 60 秒宣傳片，不收費、無付費牆。"
date: 2026-12-13T19:30:00+08:00
hideMeta: true
---

> **🆓 完全免費公益開源・不收費、無付費牆**：全部 100 題題解、雙引擎腳本、實機輸出與比對紀錄，全數公開在 GitHub，歡迎自由學習、轉載與改作（請註明出處）。

多數 SQL 題庫只用 ANSI 的最小公約數，好讓答案「哪裡都能跑」。但真實的開發與 DBA 現場，寫得更短、跑得更快、併發下也安全的解法，往往來自各引擎的**原生語法**。《經典 SQL 一百題》刻意打破這個限制：100 題業務實戰，每題同時給出 **PostgreSQL 19.0** 與 **Oracle AI Database 26ai Free** 的原生最佳解。

> **兩種學習方式任選**：你可以直接在本站線上逐章翻閱完整 100 題與影片，或直接 [一鍵打包下載全套 ZIP（含 10 章題解＋雙引擎 SQL 腳本＋實機輸出）](https://github.com/bunko666-cloud/classic-sql-100/archive/refs/heads/main.zip) ／前往 [GitHub 公益開源倉庫](https://github.com/bunko666-cloud/classic-sql-100) `git clone` 實機重現。

> **🆕 第三個版本上線：T-SQL × Babelfish for PostgreSQL**。同樣 100 題改寫成 T-SQL，在 **Rocky Linux 10.3（aarch64／ARM64）** 上從原始碼編譯 Babelfish 6.1.0（PostgreSQL 18.4）實機逐題驗證：**3 題原樣相同、94 題改寫後逐列相同、3 題行為有差異、0 題無法移植**，並整理 11 個新發現的相容缺口與繞法；另補上與真 SQL Server 2025（17.0.5075.4）的逐題對照（69 相同／28 差異／3 錯誤）。→ [閱讀《第三版：T-SQL × Babelfish 實測》](/courses/classic-sql-100/tsql-babelfish/)｜[GitHub：TSQL_BABELFISH.md](https://github.com/bunko666-cloud/classic-sql-100/blob/main/TSQL_BABELFISH.md)

{{< youtube id="QMUhEdYn2TU" title="經典 SQL 一百題（不受限 ANSI 版）｜PostgreSQL 19 × Oracle 26ai 實戰對照｜公益開源 60 秒預告" >}}

![《經典 SQL 一百題》不受限 ANSI 版：公益免費開源、100 題實機驗證、131/131 逐列一致、10 支分章實戰影片](/images/courses/classic-sql-100/hero.png)

{{< cta href="https://github.com/bunko666-cloud/classic-sql-100" label="前往 GitHub 免費取得全部 100 題" note="完全免費公益開源：10 章題解、4 套 Schema 建表腳本、雙引擎章節腳本與實機輸出，全部公開。" >}}

## 測試環境正式規格

| 代稱 | 正式規格 | 用於 |
|---|---|---|
| rocky2 | Rocky Linux 10.3（x86_64）測試虛擬機 | PostgreSQL 19.0 與 Oracle AI Database 26ai Free 兩版（第 1～10 章） |
| — | Rocky Linux 10.3（Red Quartz，aarch64／ARM64，Apple Silicon 上的虛擬機） | T-SQL 第三版（Babelfish for PostgreSQL 6.1.0，PostgreSQL 18.4） |

> 以下各章與實機輸出中提到的 **rocky2**，都是指上表這台 Rocky Linux 10.3（x86_64）測試機的代稱。

## 這套題庫有什麼

- **100 / 100 題在實機上跑過**：Rocky Linux 10.3（x86_64）測試機（PG 19.0 + Oracle 26ai Free），輸出逐字收錄，沒有任何手寫或捏造的結果。
- **🆕 T-SQL 第三版本**：Rocky Linux 10.3（**aarch64／ARM64**）上的 Babelfish for PostgreSQL 6.1.0，100 題逐題與 PG 逐列比對（3 相同＋94 改寫後相同＋3 有差異＋0 無法移植），見 [第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/)。
- **雙引擎逐列比對**：每章的共同結果用 CSV 依 `### 標籤` 逐列比對，共 **131 個比對區塊全部 MATCH**、0 錯誤。
- **每題四段式**：① 業務情境與目標 → ② ANSI／直覺寫法的痛點 → ③ 雙引擎原生最佳解 → ④ 原理解析（附實機輸出與執行計畫）。
- **4 套共用 Schema**：電商交易（shop）、排程訂房（booking）、組織／BOM／轉帳圖（hierarchy）、半結構化事件（events），共 25 張表、371 列確定性 Seed。
- **10 支分章實戰影片＋60 秒宣傳片**：每章 1 支約 2 分鐘的 1080p 無配音影片，3 道旗艦題的雙引擎原生解並排＋實機輸出。

![PostgreSQL 19 × Oracle 26ai 各自的原生必殺技：DISTINCT ON、range_agg、EXCLUDE USING gist、MERGE NOT MATCHED BY SOURCE vs KEEP、MATCH_RECOGNIZE、GRAPH_TABLE、LNNVL](/images/courses/classic-sql-100/dual-engine-showdown.png)

## 第三版本：T-SQL × Babelfish

> **📘 [第三版：T-SQL × Babelfish for PostgreSQL 實測（ARM64、100 題逐題驗證）](/courses/classic-sql-100/tsql-babelfish/)**：為什麼 SQL Server 老系統的團隊會關心 Babelfish、100 題改寫成 T-SQL 的實測結果、3 題行為差異、Babelfish 缺口與繞法。T-SQL 腳本與實機輸出在 GitHub 的 [schema/tsql-babelfish/](https://github.com/bunko666-cloud/classic-sql-100/tree/main/schema/tsql-babelfish)、[chapters/chNN_tsql.sql](https://github.com/bunko666-cloud/classic-sql-100/tree/main/chapters)、[outputs/tsql/](https://github.com/bunko666-cloud/classic-sql-100/tree/main/outputs/tsql)。

## 10 章目錄

每一章都可以直接在本站閱讀全文（含雙引擎 SQL、實機輸出與原理解析）。開始前建議先看 [環境與共用 Schema 快速上手](/courses/classic-sql-100/schema-setup/)（4 套 Schema、25 表、371 列）。想下載腳本實跑，請到 [GitHub 儲存庫](https://github.com/bunko666-cloud/classic-sql-100)。

> **🛠 環境準備**：[環境與共用 Schema 快速上手](/courses/classic-sql-100/schema-setup/)｜**📦 下載全部腳本**：[GitHub：bunko666-cloud/classic-sql-100](https://github.com/bunko666-cloud/classic-sql-100)

| 章（部落格全文） | 主題 | 題號 | 影片精選旗艦題 | GitHub 原稿 |
|---|---|---|---|---|
| [第 1 章](/courses/classic-sql-100/ch01/) | 去重、最新一筆與 Top-N | Q01–Q10 | Q01 DISTINCT ON vs KEEP、Q03 LATERAL + WITH TIES、Q07 NOT EXISTS 避開 NOT IN 的 NULL 陷阱 | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch01-dedup-latest-topn.md) |
| [第 2 章](/courses/classic-sql-100/ch02/) | 條件聚合、樞紐與多維報表 | Q11–Q20 | Q11 FILTER vs CASE、Q12 PIVOT 與 Oracle UTC 月份陷阱、Q19 generate_series 補零日 | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch02-conditional-agg-pivot-rollup.md) |
| [第 3 章](/courses/classic-sql-100/ch03/) | 進階視窗函式與時間序列 | Q21–Q30 | Q21 ROWS vs RANGE、Q23 PG 19 新支援 IGNORE NULLS、Q30 MATCH_RECOGNIZE 切 Session | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch03-window-timeseries.md) |
| [第 4 章](/courses/classic-sql-100/ch04/) | 連續區間、斷點與模式比對 | Q31–Q40 | Q31 Gaps & Islands、Q34 range_agg vs MATCH_RECOGNIZE、Q35 連續上漲波段 | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch04-gaps-islands-pattern-matching.md) |
| [第 5 章](/courses/classic-sql-100/ch05/) | 時間區間重疊、排程與歷史快照 | Q41–Q50 | Q42 EXCLUDE USING gist（23P01）、Q44 跨季計價、Q45 SCD Type 2 As-Of | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch05-ranges-scheduling-temporal.md) |
| [第 6 章](/courses/classic-sql-100/ch06/) | 樹狀階層、BOM 與圖查詢 | Q51–Q60 | Q51 SEARCH DEPTH FIRST vs CONNECT BY、Q54 BOM 連乘、Q57 GRAPH_TABLE 三角循環 | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch06-hierarchy-bom-graph.md) |
| [第 7 章](/courses/classic-sql-100/ch07/) | JSON、陣列與半結構化資料 | Q61–Q70 | Q61 @> 與 JSON_EXISTS、Q65 jsonb_set vs JSON_TRANSFORM、Q67 標籤陣列 | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch07-json-arrays-semistructured.md) |
| [第 8 章](/courses/classic-sql-100/ch08/) | 資料異動、UPSERT 與原子操作 | Q71–Q80 | Q71 冪等 Upsert、Q72 RETURNING OLD/NEW、Q77 MERGE NOT MATCHED BY SOURCE | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch08-dml-upsert-atomic.md) |
| [第 9 章](/courses/classic-sql-100/ch09/) | 高併發、鎖定與效能防坑 | Q81–Q90 | Q81 SKIP LOCKED 雙連線實測、Q83 Keyset 分頁、Q88 OR 展開與 LNNVL | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch09-concurrency-locking-antipatterns.md) |
| [第 10 章](/courses/classic-sql-100/ch10/) | 綜合實戰魔王題 | Q91–Q100 | Q93 FIFO 核銷、Q99 Buffers 225 → 1、Q100 單句 JSON 儀表板 | [GitHub](https://github.com/bunko666-cloud/classic-sql-100/blob/main/chapters/ch10-capstone-boss-battles.md) |

## 10 支分章實戰精華影片

- **完整播放清單**：[經典 SQL 一百題｜PostgreSQL 19 × Oracle 26ai 實戰對照（YouTube）](https://www.youtube.com/playlist?list=PLTPeoWjOiv-M)
- [第 1 章：去重、最新一筆與 Top-N（Q01–Q10）](https://youtu.be/AU90IqlKkW0)（已公開，亦內嵌於 [第 1 章全文](/courses/classic-sql-100/ch01/)）
- [第 2 章：條件聚合、樞紐與多維報表（Q11–Q20）](https://youtu.be/QGJMnKJA2eA)（已公開，亦內嵌於 [第 2 章全文](/courses/classic-sql-100/ch02/)）
- [第 3 章：進階視窗函式與時間序列（Q21–Q30）](https://youtu.be/AiZM3rmOAJQ)（已公開，亦內嵌於 [第 3 章全文](/courses/classic-sql-100/ch03/)）
- [第 4 章：連續區間、斷點與模式比對（Q31–Q40）](https://youtu.be/-vC2mT3A43k)（已公開，亦內嵌於 [第 4 章全文](/courses/classic-sql-100/ch04/)）
- [第 5 章：時間區間重疊、排程與歷史快照（Q41–Q50）](https://youtu.be/cT04q77xTDk)（已公開，亦內嵌於 [第 5 章全文](/courses/classic-sql-100/ch05/)）
- [第 6 章：樹狀階層、BOM 與圖查詢（Q51–Q60）](https://youtu.be/LR9Bi05ya0s)（已公開，亦內嵌於 [第 6 章全文](/courses/classic-sql-100/ch06/)）
- [第 7 章：JSON、陣列與半結構化資料（Q61–Q70）](https://youtu.be/-Q8INa48UFo)（已公開，亦內嵌於 [第 7 章全文](/courses/classic-sql-100/ch07/)）
- [第 8 章：資料異動、UPSERT 與原子操作（Q71–Q80）](https://youtu.be/K30Sfbx9iBw)（已公開，亦內嵌於 [第 8 章全文](/courses/classic-sql-100/ch08/)）
- [第 9 章：高併發、鎖定與效能防坑（Q81–Q90）](https://youtu.be/3Zmr8Iog1To)（已公開，亦內嵌於 [第 9 章全文](/courses/classic-sql-100/ch09/)）
- [第 10 章：綜合實戰魔王題（Q91–Q100）](https://youtu.be/w7kZ723WDjk)（已公開，亦內嵌於 [第 10 章全文](/courses/classic-sql-100/ch10/)）

![10 章學習路線圖與 4 套共用 Schema](/images/courses/classic-sql-100/10-chapters-roadmap.png)

## 原生語法對決精選

| 題目 | PostgreSQL 19 | Oracle 26ai | 實機看到的重點 |
|---|---|---|---|
| Q01 每組最新一筆 | `DISTINCT ON (...)` | `KEEP (DENSE_RANK LAST ...)`、`QUALIFY` | Oracle 26ai 支援 `QUALIFY`，PG 19 仍沒有 |
| Q11 條件聚合 | 聚合 `FILTER (WHERE ...)` | `CASE WHEN` ／ `PIVOT` | Oracle 不支援聚合 `FILTER` |
| Q23 向前填補 | `LAST_VALUE(x) IGNORE NULLS OVER w` | `LAST_VALUE(x IGNORE NULLS) OVER w` | PG 19 新支援 `IGNORE NULLS`，寫在括號外 |
| Q34 合併區間 | `range_agg(daterange)` | `MATCH_RECOGNIZE` | PG 19 仍無 `MATCH_RECOGNIZE` |
| Q42 防止重複訂房 | `EXCLUDE USING gist (... WITH &&)` | 父列 `FOR UPDATE` 序列化 | PG 實機拒絕重疊（23P01） |
| Q57 循環轉帳 | 遞迴 CTE | `CREATE PROPERTY GRAPH` + `GRAPH_TABLE` | 兩個三角循環雙引擎一致 |
| Q72 異動前後值 | `RETURNING old.*, new.*` | `RETURNING OLD ... NEW ... INTO` | 80 → 77，delta −3 |
| Q77 批次同步 | `MERGE ... WHEN NOT MATCHED BY SOURCE` | `MERGE` + USING 端 FULL OUTER JOIN | Oracle 也能一句完成 |
| Q88 OR 條件 | BitmapOr ／ `IS DISTINCT FROM` | `USE_CONCAT` → `LNNVL` | NULL 安全的排重條件 |
| Q99 慢查詢重寫 | CTE + `RANK() OVER` | 同左 | 排名部分 Buffers 從 225 降到 1 |

## 適合誰

- 已會基本 SQL，想學「真實專案裡更短、更快、更安全」原生寫法的開發者與 DBA。
- 工作上同時面對 PostgreSQL 與 Oracle，想一次看懂兩邊原生武器與移植陷阱的工程師。
- 剛讀完《[一個月午餐時間學好 SQL](/courses/sql-in-a-month-of-lunches/)》、想往進階題型邁進的自學者。

## 免費取得

{{< cta href="https://github.com/bunko666-cloud/classic-sql-100" label="GitHub：bunko666-cloud/classic-sql-100" note="完全免費公益開源，不收費、無付費牆。快速開始請見 README.md。" >}}
