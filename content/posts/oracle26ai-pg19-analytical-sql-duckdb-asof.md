---
title: "Oracle 26ai vs PostgreSQL 19 進階分析 SQL 實戰：MATCH_RECOGNIZE、MODEL 與 DuckDB ASOF JOIN"
date: 2026-12-12T14:37:00+08:00
draft: true
description: "雙 11 爆單 4.53 倍、冷鏈連續超溫 6 個 critical 排除 5 個誘餌、8,400 列補貨試算雙庫 SHA-256 相同、14,060 站時序對齊 DuckDB 26 ms 對 Oracle 超過 2 分鐘。實測 MATCH_RECOGNIZE、MODEL 與 ASOF JOIN 何時好用、何時該把資料交給 DuckDB。虛構示範資料，單次實測。"
tags: ["Oracle 26ai", "PostgreSQL 19", "MATCH_RECOGNIZE", "MODEL", "DuckDB", "ASOF JOIN", "時間序列", "窗口函數", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：**進階分析 SQL 沒有「哪個資料庫贏」，只有「這題該交給誰」**。同一份資料、四個題目，Oracle 26ai Free 與 PostgreSQL 19.0 的答案全部逐列相同，差別在寫法有多貼近題目，以及執行計畫會不會突然失控：14,060 個停靠站的「最近一筆讀數」對齊，DuckDB 的 `ASOF JOIN` 只要 **26.0 ms**，PG 的 `LATERAL` 是 **193.402 ms**，沒調校的 Oracle `OUTER APPLY` 則要 **2 分 17 秒到 2 分 28 秒**。

> 資料說明：`tw_supply_dw` 是**虛構的示範資料**（模擬連鎖零售＋冷鏈物流，雙 11 與颱風情境都是刻意埋入的劇本），不是任何真實公司的資料。數字來自 2026-12-12 在我們自己的測試 VM `rocky2` 上的**單次實測**（PG 19.0、Oracle AI Database 26ai Free 23.26.4、DuckDB 2.0.1），是相對比較，不是正式 benchmark；Oracle 那條沒有調校，後面會講。

## 一、日曆與補洞：沒補洞的移動平均會騙人

雙 11（2026-11-11）當天 **6,494 筆**，對照 10 月日均 1,433.3 筆，**筆數 4.53 倍、金額 5.61 倍**，客單只多 1.24 倍。意思是雙 11 主要是「單量」爆，不是客單暴增。

補洞的坑更實際。挑 2026-11 銷售天數最少的門市（store 156），30 天裡有 5 天完全沒有銷售。`ROWS 6 PRECEDING` 是「往前 6 列」不是「往前 6 天」，沒補洞時 11/21 的窗口其實一路抓回 11/13：

| 日期 | 當天筆數 | 補洞後 7 日平均 | 沒補洞 7 日平均 |
|---|---:|---:|---:|
| 2026-11-19 | 0 | 1726 | NULL |
| 2026-11-21 | 3 | **753** | **2051** |
| 2026-11-22 | 3 | 512 | 1973 |

同一天，補洞與否差了約 2.7 倍。**先補洞、再開窗**：PG 用 `generate_series` LEFT JOIN，Oracle 用 `CONNECT BY LEVEL` 或遞迴 WITH。

另一個小差異：Top-N 想取每組前 3 名，Oracle 26ai 有原生 `QUALIFY RANK() OVER (...) <= 3`；PG 19.0 沒有，章節的探查紀錄是回 `42601 syntax error at or near "QUALIFY"`，得改用子查詢包 `rank()`，結果相同。

## 二、MATCH_RECOGNIZE vs Window：把規則寫成 PATTERN

題目：冷鏈 CHILL 讀數 > 8.0°C 算超溫，但**同一感測器連續 ≥ 4 筆（20 分鐘）**才是 critical。資料裡刻意放了誘餌：連續 3 筆、被 7.90°C 切斷的 3+3、單筆尖峰。

```sql
-- Oracle 26ai：規則幾乎一字一字對應
MATCH_RECOGNIZE (PARTITION BY source_class, sensor_ref_id, temp_zone ORDER BY reading_ts
  MEASURES FIRST(reading_ts) AS start_ts, COUNT(*) AS n, MAX(temp_c) AS peak_c
  ONE ROW PER MATCH AFTER MATCH SKIP PAST LAST ROW
  PATTERN (hot{4,})
  DEFINE hot AS (temp_zone='CHILL' AND temp_c > 8.0) OR (temp_zone='FROZEN' AND temp_c > -15.0))

-- PG 19：gaps-and-islands，兩個 row_number() 相減切出「連續島」
row_number() OVER (PARTITION BY ... ORDER BY reading_ts)
- row_number() OVER (PARTITION BY ..., hot ORDER BY reading_ts) AS grp
```

全部 11 個超溫島，兩邊逐事件相同：**6 個 critical（長度 5、4、9、36、14、6）、5 個誘餌全部排除**。其中最嚴重的是倉庫 WH-N01 在 2026-11-10 20:00 到 22:55 連續 36 筆、峰值 14.99°C。最典型的誘餌是 2025-07-18 的車輛 35：09:00 8.50、09:05 8.70、09:10 8.20、**09:15 7.90**、09:20 8.30、09:25 8.60、09:30 8.40，如果只算「一小時內超溫筆數 ≥ 4」會誤判成 6 筆，真正的「連續」被 7.90 切斷了。

單次時間：PG `Execution Time: 962.744 ms`，Oracle A-Time 0.21 s（兩邊量測方式不同，只看量級）。誠實講可讀性：`MATCH_RECOGNIZE` 改規則只動 `PATTERN`／`DEFINE`，缺點是語法量大、只有 Oracle 有；PG 的差法一行就能切島，但規則一複雜（A 之後接 B）就會長成多層 CTE。兩者共同的坑是只看「列的順序」，感測器若斷線 1 小時，前後兩段會被當成連續，加強版我們**沒有實跑**。

同一招用在 OTIF（準時足量）連跌：路線 `N01-A1-CH` 從 2026-11-05 起**連續 6 天下降**，OTIF 由 **0.9500 掉到 0.2000**（11-11 谷底，颱風撞雙 11），11-12 才回到 0.3250。

### 重採樣與門檻：兩個不要被平均騙的地方

把 WH-N01 冷藏感測器的 5 分鐘讀數重採樣成小時，2026-11-10 的 20:00、21:00、22:00 三個小時每小時 12 筆讀數全部超過 8°C（平均 11.66、14.71、11.66，最高 14.99），一眼就看出「三小時全超溫」這個 36 筆的 critical 事件。但要提醒：小時平均會把短暫尖峰抹平，**告警要用原始粒度判斷**，重採樣只拿來看趨勢。

OTIF 連跌的門檻也一樣。同樣的 `PATTERN (strt down{5,})` 在 S 檔抓到 4 段：除了 N01-A1-CH 在 2026-11 的 6 天惡化，還有 2025 年 3 段只下降 5 次的自然波動。「連跌幾天才算異常」不是 SQL 決定的，要和業務一起定；課程裡原本寫的 1.0000 到 0.1667 是 xs 小檔的數字，S 檔每天 40 趟，數值不同但「連 6 天下降、11-11 谷底」的形狀相同，我們一律以 S 檔實測為準。

## 三、MODEL vs 遞迴 CTE：像試算表的補貨試算

600 組「倉×品」、14 天滾動補貨，規則寫在腳本開頭（前置期 2 天、跌破再訂購點補到「再訂購點加 7 天需求」）。PG 用 `WITH RECURSIVE`，Oracle 用 `MODEL ... RULES SEQUENTIAL ORDER ITERATE (14)`。

| 指標 | PG 19.0 | Oracle 26ai |
|---|---:|---:|
| 試算列數 | 8,400 | 8,400 |
| 下單總量／次數 | 25,428／782 | 25,428／782 |
| 跌破安全庫存列數 | 106 | 106 |
| 缺貨列數／缺貨量 | 18／44 | 18／44 |
| 逐列 CSV 的 SHA-256 | `2acc37cd…24079` | **相同** |
| 單次時間 | 6.698 ms | 0.68 s（Buffers 536） |

MODEL 的好處是規則像試算表，一格一條規則；遞迴 CTE 每多一個狀態就要多帶一欄。但 MODEL 只有 Oracle 有，遞迴 CTE 是標準 SQL。

**實跑踩坑**：總表用 `COUNT(DISTINCT warehouse_id || '-' || product_id)` 去查 MODEL View，26ai 回 `ORA-00979: "I"."REORDER_POINT": must appear in the GROUP BY clause`，加 `NO_MERGE` 提示也一樣。改成 `COUNT(CASE WHEN t = 1 THEN 1 END)` 就正常，同一個 View 的 `COUNT(*)` 與明細都沒問題。原因我們沒有再深挖，所以只記錄現象。

### 同一張 BOM 衝擊表：遞迴 WITH 比 CONNECT BY 好寫的地方

第 3 題還有另一半：BOM 斷鏈衝擊。單一 SKU `P0035` 的供應商停供，向上展開會牽連 2 個 PACK、5 個 GIFT，加上自己旗下 12 個 SKU 共 **19 個品項**（兩庫相同）；PG 算出 2026 年受影響的銷售是 15,473 筆、**9,464,326 元**，衝擊最大的是北倉 WH-N01（5,106 筆、3,111,970 元）。寫法上，Oracle 的 `CONNECT BY NOCYCLE` 要算乘積數量只能拿路徑字串，遞迴 WITH 直接 `u.ext_qty * b.quantity` 就好，這是遞迴 WITH 勝出的地方。本資料沒有循環，但正式 BOM 一定要留循環防護（PG 14 之後的 `CYCLE` 子句），資料錯一筆就會無限遞迴。

## 四、ASOF JOIN：什麼時候該把資料交給 DuckDB

題目：每個停靠站「實際到達」當下，該車**最近一筆（時間 ≤ 到達時間）**的冷鏈讀數。範圍 **14,060 站、29 台車**，讀數 484,416 筆。三種寫法：

```sql
-- PG 19.0：LEFT JOIN LATERAL (... ORDER BY reading_ts DESC LIMIT 1)
-- Oracle 26ai：OUTER APPLY (... ORDER BY reading_ts DESC FETCH FIRST 1 ROW ONLY)
-- DuckDB 2.0.1：
FROM stops s ASOF LEFT JOIN rd r ON s.vehicle_id = r.vehicle_id AND s.arr_ts >= r.reading_ts
```

| | PG LATERAL | Oracle OUTER APPLY | DuckDB ASOF |
|---|---:|---:|---:|
| 停靠站／對到 | 14,060／14,060 | 14,060／14,060 | 14,060／14,060 |
| 平均落後 | 2.5 分 | 2.5 分 | 2.5 分 |
| 到達時車廂 > 8°C | 7 | 7 | 7 |
| 逐列 SHA-256 | `eebf16b0…a5d7c` | **相同** | **相同** |
| 單次時間 | 193.402 ms | 約 2 分 17 秒～2 分 28 秒 | **26.0 ms**（另載入 CSV 83.5 ms） |

三個引擎 14,060 列**逐列 SHA-256 完全相同**，答案沒有爭議，只有時間有差。這 7 個「到達時車廂超溫」的站裡，車輛 2 在 2026-11-11 09:39～10:31 的 5 站落在 critical 事件中，這才是真正要通知門市的貨。

**要公平地說：Oracle 這條我們沒有調校。** 計畫顯示索引範圍掃描 A-Rows 約 **129M**：每一站把該車「到達前的所有讀數」都撈出來再排序取第一筆，沒有走倒序索引提早停止。結果正確但慢；加時間下界或改用 `KEEP (DENSE_RANK LAST ...)` 可能改善，但我們**沒有實測**，不能宣稱調校後多快。

### 實務判斷

1. 一次性的時序對齊、分析型 ad-hoc 查詢，把資料匯出給 DuckDB 做最划算，DuckDB 有專用 `Asof Join` 運算子，本來就是為這題設計。
2. 生產環境在 PG 內做，`LATERAL` 配上 `(vehicle_id, reading_ts)` 索引已經夠用；在 Oracle 內做，要盯計畫，別讓 `FETCH FIRST` 變成大排序。
3. DuckDB 不是交易資料庫，資料要先匯出；`pg_duckdb` 之類直讀路線我們這次沒有實測。
4. 三引擎語意一致的前提：同車、`<=` 含等於、同時間沒有重複讀數；有重複就要加決勝欄位。

## 一張表收尾

| 題目 | Oracle 26ai | PostgreSQL 19 | 勝負 |
|---|---|---|---|
| 連續超溫規則 | `MATCH_RECOGNIZE` 最貼近題目 | 差法一行但要懂技巧 | 結果相同，看維護成本 |
| 試算表式補貨 | `MODEL` 好寫 | `WITH RECURSIVE` 標準 | 8,400 列 SHA-256 相同 |
| 時序對齊 | 沒調校會爆 | `LATERAL` 夠快 | DuckDB 最快 |

延伸閱讀：[資料倉儲分區剪枝與 QSM-01361 排障](/posts/dw-partition-pruning-oracle-qsm-01361/)、[PL/R 與 PL/Python 庫內分析對照](/posts/pg19-plr-vs-plpython-indb-analytics/)、[用雲豹（yunbao）改寫 PostgreSQL ASOF JOIN：冷鏈車隊停靠站時序對齊的新選擇](/posts/yunbao-pg19-asof-join-cold-chain-rewrite/)。

{{< cta href="/courses/" label="看一對一實戰課：旗艦系列二（Oracle 26ai × PostgreSQL 19 × R × DW × AI Agent）" note="5 模組 21 章、19 支終端機示範影片，全部實測、逐字留 log。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
