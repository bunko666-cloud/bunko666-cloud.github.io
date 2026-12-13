---
title: "不背參數口訣：用 200 萬筆資料與 16 份實機 Log 拆穿 PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點"
date: 2026-12-13T08:45:00+08:00
draft: false
tags: ["PostgreSQL 19", "效能調校", "SQL 最佳化", "Skip Scan", "HOT Update", "lock_timeout", "PgBouncer", "實機實測"]
categories: ["資料庫實戰"]
summary: "把常見的 PostgreSQL 效能迷思全部搬上 Rocky Linux 10.3 + PG 19.0 + PgBouncer 1.26.1 隔離實測：Keyset 深分頁快 1,270×、部分覆蓋索引快 1,299× 且小 44×、PG 19 Skip Scan 快 50×、lock_timeout 救回 5,257× 延遲，並現場揭開 OS Page Cache 與 PgBouncer 單執行緒上限的真相。"
---

資料庫效能調校最容易走偏的方向，就是把別人的「神參數範本」直接貼進 `postgresql.conf`。實務上，決定一條查詢要跑 `63 ms` 還是 `0.03 ms`、決定一次上版是無感完成還是把全站打掛，幾乎都是**統計資訊、SQL 寫法、索引設計、HOT Update、鎖佇列與連線管理**這幾件具體的事。

為了讓 [系列六｜PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰](/courses/pg19-perf-tuning-lock-sql/) 的每一個結論都有憑有據，我們在隔離的 Rocky Linux 10.3（6 vCPU / 7.5 GiB RAM）上獨立架設 **PostgreSQL 19.0（Port `5460`）** 與 **PgBouncer 1.26.1（Port `6460`）**，跑完 4 大組實驗、留存 16 份完整原始 Log，整理出最值得記在手邊的 8 個實機發現。

{{< youtube id="MsJA-vOLkq0" title="系列六｜PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰（60 秒實機數據精華）" >}}

![PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校總覽](/images/posts/pg19-perf-tuning/series6-overview-cards.png)

## 1. 關聯欄位沒有延伸統計，規劃器直接低估 4.22 倍

在 200 萬筆 `orders` 資料表中，`region='north'` 與 `city='Taipei'` 高度相關。PostgreSQL 預設只維護單欄統計，相乘後把實際 **`166,666` 筆**低估成 **`39,497` 筆**（誤差 `4.22×`）。補上 `CREATE STATISTICS (dependencies, ndistinct, mcv)` 並於 `AUTOCOMMIT off` 環境明確執行 `BEGIN; ANALYZE orders; COMMIT;` 後，規劃器估算直接收斂到 **`168,534` 筆**（僅 `1.1%` 誤差，dependency degree `1.000000`）。

## 2. 深分頁與索引設計：1,270× 與 1,299× 的量級差

| 測試項目（200 萬筆 `orders`） | 常見寫法／基準 | 改寫／索引後 | 實機倍數與空間 |
|---|---|---|---|
| 深分頁第 25,001 頁 | `OFFSET 500000 LIMIT 20`：`63.475 ms`（`9,534` buffers） | Keyset 游標：**`0.050 ms`**（`4` buffers） | **快 1,270×**、少讀 2,383× 頁 |
| 排除查詢（含 1 筆 `NULL`） | `NOT IN`：`12.167 ms`、**靜默回傳 0 筆** | `NOT EXISTS`：`19.741 ms`、**`180,001` 筆** | 避免靜默邏輯錯誤 |
| 近期取消訂單明細 | Parallel Seq Scan：`38.968 ms`（`30,536` buffers） | 部分覆蓋索引：**`0.030 ms`**（`4` buffers、`Heap Fetches: 0`） | **快 1,299×**、索引僅 **`2.4 MB`**（比全覆蓋小 **44×**） |
| 跳過複合索引前導欄 | Parallel Seq Scan：`26.381 ms`（`30,460` buffers） | **PG 19 B-Tree Skip Scan**：**`0.527 ms`**（`131` buffers） | **快 50×**、少讀 233× 頁 |

## 3. HOT Update：多建一條索引，25 萬次更新後總體積幾乎翻倍

對 5 萬列庫存表各執行 5 輪全表 `UPDATE`（各 25 萬次異動）：
- **`inv_hot`**（`fillfactor = 70`，異動欄 `stock_qty` 不建索引）：**`73.57%` HOT**（`183,917/250,000`），Heap `20 MB`、Index `2,200 kB`，總體積 **`22 MB`**。
- **`inv_nonhot`**（`fillfactor = 100`，`stock_qty` 建索引）：**`0.00%` HOT**，Heap `36 MB`、Index `5,672 kB`，總體積 **`42 MB`**（**1.91× 總膨脹、2.58× 索引膨脹**）。
- 隨後執行 `VACUUM` 並用 `pgstattuple` 驗屍：內部 `free_percent` 確實升到 `66.79%`／`83.26%`，但 **OS 實體檔案大小一 byte 都沒變小**——線上縮表仍需仰賴 `REPACK (CONCURRENTLY)` / `pg_repack`。

## 4. `ACCESS EXCLUSIVE` 排隊雪崩：`lock_timeout` 救回 5,257 倍延遲

三條連線同時進場：Session 1 跑 3 秒報表（持 `ACCESS SHARE`），Session 2 執行輕量 `ALTER TABLE ADD COLUMN`（申請 `ACCESS EXCLUSIVE`），Session 3 做正常主鍵點查。
- **無 `lock_timeout`**：Session 2 卡在佇列裡，連帶把後面完全無辜的 Session 3 點查硬生生拖到 **`3,017.739 ms`**。
- **加上 `SET LOCAL lock_timeout = '300ms'`**：DDL 在 **`300.774 ms`** 觸發 `ERROR 55P03` 退場改期重試，Session 3 點查 **`0.574 ms`** 完成（**快 5,257×**，全站零卡頓）。

## 5. `work_mem` 與 PgBouncer 1.26.1 的兩個反直覺真相

![系列六 rocky2 PG 19.0 + PgBouncer 1.26.1 實機基準對照矩陣](/images/posts/pg19-perf-tuning/series6-benchmark-matrix.png)

- **`work_mem = 4MB` vs `64MB`（50 萬列排序）**：`4MB` 確實發生 `external merge Disk: 19,032 kB`（`temp read=2379 written=2387`），但在單人測試環境下，牆鐘時間反而因為 OS Page Cache 緩衝呈現 `243.451 ms` vs `293.107 ms`。**只看牆鐘時間會被騙，調 `work_mem` 必看 `Buffers: temp` 與 `log_temp_files`**，且應全域保守、報表用 `SET LOCAL` 局部放寬。
- **PgBouncer 1.26.1（`pool_mode = transaction`, `pool_size = 20`）**：
  - 短連線風暴（`pgbench -c 60 -j 6 -T 10 -S -C`）：直連 PG `1,721.28 TPS`（`34.858 ms`）→ 走 PgBouncer **`10,512.53 TPS`**（`5.707 ms`，**快 6.11×**）。
  - 已池化持久微查詢（`pgbench -c 120 -j 6 -T 15 -S`）：直連 PG **`138,535.39 TPS`**（`0.866 ms`）反勝 PgBouncer `90,558.14 TPS`（`1.325 ms`）。連線池是治理短連線與高連線記憶體的利器，不是無條件加速代理；超過 8–10 萬 TPS 需搭配 `so_reuseport` 多實例。

---

想完整帶走這套 5 大模組、15 章節的實證派效能診斷工具箱與 16 份原始實測腳本？歡迎檢視 [系列六完整課綱](/courses/pg19-perf-tuning-lock-sql/)，或預約 15 分鐘免費課前確認，直接拿您公司手上的慢查詢來診斷。
