---
title: "百萬列資料倉儲雙庫實測：範圍分區剪枝與 Oracle QSM-01361 物化視圖改寫排障"
date: 2026-12-12T14:39:00+08:00
draft: false
description: "同一份 100 萬列銷售事實表載入 PostgreSQL 19 與 Oracle 26ai Free，總額都是 489,084,808。實測範圍分區剪枝：PG 8.154 ms 對 66.573 ms、Oracle 948 對 8,178 buffers；再還原 QSM-01361 讓物化視圖改寫失效的排障，8,214 降到 60 buffers，以及 Analytic View 的 3 個 DDL 錯誤。虛構示範資料，單次實測。"
tags: ["資料倉儲", "分區剪枝", "Oracle 26ai", "PostgreSQL 19", "物化視圖", "Query Rewrite", "QSM-01361", "Analytic View", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：**分區不是魔法加速器，條件只要把分區鍵拿去算，8 個分區就全掃**；而 Oracle 的物化視圖自動改寫「能不能發生」，可能卡在你想不到的地方，我們實測是卡在 MV 用了 ANSI `JOIN ... ON` 語法。兩件事在 100 萬列的規模下都量得出來：PG 的 `to_char()` 反例讀了 **11,648** 個 buffer 對正確寫法的 **1,348**，Oracle 的改寫失效是 **8,214** 對改寫成功後的 **60**。

> 資料說明：`tw_supply_dw` 是**虛構的示範資料**（智慧零售＋冷鏈物流），不是任何真實公司的資料，產生器固定 seed（`20261212`）。所有數字是 2026-12-12 在我們自己的測試 VM `rocky2`（PG 19.0、Oracle AI Database 26ai Free 23.26.4）上的**單次實測**，資料都在記憶體快取內，是相對比較，不是正式 benchmark。

## 起點：兩個資料庫載入同一份資料，先對帳

S 檔的 `fact_sales` 是確定性產生的 **1,000,000 列**，按日期、每季一個 RANGE 分區（2025Q1～2026Q4，共 8 個）。載入結果：

| 項目 | PostgreSQL 19.0 | Oracle 26ai Free |
|---|---|---|
| 建表＋載入＋刷新 Cube MV | 約 34 秒、0 錯誤 | `sqlldr` 載入 17 張表合計 32.56 秒，0 筆被拒 |
| 資料庫佔用 | 375 MB | `USER_SEGMENTS` 465.8 MB |
| `fact_sales` | 1,000,000 列 | 1,000,000 列（`sqlldr` 單表 17.73 秒） |
| 總銷售額 | 489,084,808 | 489,084,808 |

雙庫的 8 個分區筆數也完全相同（125,338、116,543、121,281、132,397、136,053、125,645、129,253、113,490）。這張對帳表是後面所有比較的前提：**資料不一致，效能比較就沒有意義**。

## 實測一：剪枝只在條件「素顏」時發生

同樣查 2026 年 11 月，兩種寫法：

```sql
-- 正確：DATE 半開區間
WHERE sale_date >= DATE '2026-11-01' AND sale_date < DATE '2026-12-01'
-- 反例：函數包住分區鍵
WHERE to_char(sale_date,'YYYY-MM') = '2026-11'
```

| 指標 | PG 正確寫法 | PG `to_char` 反例 | Oracle 正確寫法 | Oracle `TO_CHAR` 反例 |
|---|---:|---:|---:|---:|
| 掃描分區 | 1 個（`fact_sales_2026q4`） | 8 個 | `PARTITION RANGE SINGLE`（8/8） | `PARTITION RANGE ALL`（1/8） |
| 執行時間 | **8.154 ms** | **66.573 ms** | 0.01 s | 0.10 s |
| 讀取量 | shared hit 1,348 | shared hit 11,648 | **948** buffers | **8,178** buffers |
| 列數 | 53,352 | 53,352 | 53,352 | 53,352 |

兩種寫法答案都是 53,352 筆、金額 28,342,257，**答案對、成本錯**。PG 反例甚至動用了 2 個平行 worker 仍然慢，因為它得把 100 萬列的日期都轉成字串。倍數（約 8.2 倍時間、8.6 倍 buffers）是由實測值相除，不是另外量的。

幾個要老實講的地方：

- 剪枝省的是「別的分區」，不是分區內的工作。PG 這次是在 `fact_sales_2026q4` 內全掃（113,490 列，53,352 命中、60,138 被濾掉）。
- Oracle 的計時解析度只有 10 ms，且反例走 direct path read（有實體讀），PG 全在 shared buffers，所以**時間不做雙庫倍數比較**，只比分區數與讀取量級。
- Oracle 26ai 在反例計畫下面會主動印 SQL Analysis Report，直接點名 `SALE_DATE` 的謂詞讓索引範圍掃描失效，教學很好用。
- 物流事實表同樣的概念：查雙 11 前後 10 天，只碰 `fact_shipment_2026q4` 一個分區，3,107 趟車次，PG 0.577 ms、Oracle 97 buffers。**分區剪枝加分區內索引是兩層過濾**。

**街頭心法**：WHERE 裡分區鍵欄位要素顏；看計畫第一件事是**數分區**，不是看 cost。

## 實測二：Cube MV 的代價與好處

把「年×區域×大類」所有層級預先算進 `mv_sales_cube`（6,300 列）。PG 上基表即時 ROLLUP×CUBE 是 `Execution Time: 601.023 ms`（shared hit 11,668），直接讀 MV 取一個層級切片是 0.418 ms（shared hit 208）。**這個倍數不能亂吹**：兩題輸出不完全相同（120 列對 12 列 `LIMIT`），而且 PG 的 MV 不會自動更新，查詢要明確指名 `mv_sales_cube`。

Oracle 的賣點是**自動改寫**：同一句查事實表的 SQL，不改一字就能被導向 MV。理論上很美，我們實跑卻踩到坑。

## 排障：QSM-01361，改寫為什麼沒發生？

第一次建的 MV 用 ANSI 寫法（`FROM fact_sales f JOIN dim_date d ON ...`）。開了 `QUERY_REWRITE_ENABLED`，計畫完全沒走 MV。用 `DBMS_MVIEW.EXPLAIN_REWRITE` 診斷：

```text
QSM-01150: query did not rewrite
QSM-01361: query does not rewrite using ANSI join pass
QSM-01219: no suitable materialized view found to rewrite this query
QSM-01170: no matching objects found between query and materialized view MV_SALES_CUBE
```

關鍵是 `QSM-01361`。把 MV 改寫成傳統逗號 JOIN（`FROM a, b WHERE a.k = b.k`）重建後，**查詢端照樣用 ANSI JOIN 也能被改寫**。改寫後再看計畫：

| 狀態 | 計畫 | A-Time | Buffers |
|---|---|---:|---:|
| MV 用 ANSI JOIN（QSM-01361） | 4 表 `HASH JOIN`＋100 萬列全掃 | 0.09 s | **8,214** |
| MV 改傳統 JOIN 重建 | `MAT_VIEW REWRITE ACCESS FULL MV_SALES_CUBE` | 0.01 s | **60** |

`EXPLAIN_REWRITE` 回 `QSM-01151: query was rewritten`；優化器自己算出要的層級是 `GRP_MASK=25`，與我們手算的位元遮罩一致。這是 26ai Free 23.26.4 的實測行為，我們**不宣稱**其他版本一樣。教訓：**不要把「資料庫會自動改寫」當設計前提**。PG 沒有，Oracle 有，但很挑；課堂上我們仍用同一份指名查詢，確保雙庫能逐列比對，自動改寫當加分。

## Analytic View：宣告式語意層的 3 個 DDL 錯誤

Oracle 的 Analytic View 把維度、階層與度量宣告一次，查詢不寫 JOIN 與 `GROUP BY`。第一次建立時連續踩到 3 個錯誤，實跑修正後才成功：

| 錯誤 | 原因與修正 |
|---|---|
| `ORA-18368` | `ATTRIBUTES` 列了沒被任何 `LEVEL` 使用的欄位（`month_no`），刪掉 |
| `ORA-18298` | 葉層級 `DAY_LVL` 必須用 `DETERMINES` 宣告上層的 KEY |
| `ORA-00904` | `DIMENSION BY` 裡 `KEY` 是事實表欄位、`REFERENCES` 是維度屬性，`logistics_av` 寫反 |

修好後依年度查詢：2025 銷售額 242,133,245、2026 為 246,951,563，兩者相加正好是 489,084,808；依區域：北 257,312,748、南 114,295,412、中 88,610,493、東 28,866,155，加總同樣是 489,084,808。**對帳先於好看**。代價是：宣告式省 SQL，但綁死在 Oracle；PG 的手工 `grp_mask` 可移植，但要自己維護。

## 為什麼這些細節值得花時間

分區真正的價值有兩個：**剪枝**，讓條件對得上邊界時引擎不碰其他分區；**維護單位變小**，舊資料整季卸載（PG 用 `DETACH PARTITION`，Oracle 用 `DROP` 或 `EXCHANGE PARTITION`）、單季重建索引、單季收集統計。我們用「季」當分區粒度，因為 S 檔 100 萬列平均到 8 個分區，每區約 11 到 14 萬列、20 MB 上下，小到不難管理、大到剪枝有感。真實世界資料量大時請改月或日分區，但分區數不是越多越好，分區太多，規劃階段要檢查的邊界也變多；PG 反例的 Planning 階段 shared hit 就從 319 升到 825。

還有一個容易忽略的鐵則：PG 分區表的主鍵必須包含分區鍵，所以 `fact_sales` 的主鍵是 `(sale_id, sale_date)`；Oracle 這邊二級索引一律用 `LOCAL`，維持「分區可獨立維護」。這兩個選擇是設計階段決定的，上線後再補要付更大的代價。

雙庫對帳也是同一個思路：Oracle 的 8 個分區 `num_rows`（DBMS_STATS）與 PG 的 `n_live_tup` 完全相同，從 125,338 到 113,490 逐一吻合；Oracle 的分區段大小是 extent 配置的 8 或 16 MB 級距，不是精確資料量，所以我們比的是列數，不是佔用空間。載入之後先對筆數與總額，再談誰快誰慢，這個順序不能反過來。

最後，改寫之前先量一次、改完再量一次，兩次的計畫都存起來，那就是教材，也是向主管證明「不是感覺變快」的證據。

## 這篇的限制

100 萬列只是 S 檔，差距才 8 倍左右；更大檔（500 萬列）預期差距更大，但**我們沒有實測，不寫倍數**。所有計時單次、熱快取；冷快取或更大資料時型態不同。

相關文章：[語意 View 與 AI Agent 護欄](/posts/dw-semantic-layer-ai-agent-guardrails/)（同一個 `grp_mask` 的另一面）、[進階分析 SQL 與 DuckDB ASOF JOIN](/posts/oracle26ai-pg19-analytical-sql-duckdb-asof/)。

{{< cta href="/courses/" label="看一對一實戰課：旗艦系列二（Oracle 26ai × PostgreSQL 19 × R × DW × AI Agent）" note="5 模組 21 章、19 支終端機示範影片，全部實測、逐字留 log。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
