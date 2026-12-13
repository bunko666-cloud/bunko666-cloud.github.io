---
title: "系列六｜PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰"
description: "不背參數口訣！在 Rocky Linux 10.3 + PostgreSQL 19.0 + PgBouncer 1.26.1 上用 200 萬筆資料與 16 份原始 Log 實測延伸統計、Keyset 深分頁（1,270×）、部分覆蓋索引（1,299× / 體積小 44×）、PG 19 Skip Scan（50×）、HOT 膨脹、lock_timeout（5,257×）與 PgBouncer 雙面刃（6.11× vs 反向上限）。"
hideMeta: true
---

資料庫變慢時，多數團隊第一反應是「去改 `postgresql.conf`」或「加一台 PgBouncer」。但真正造成線上事故與十倍百倍落差的，往往不是少調了哪個參數，而是**統計資訊失真、深分頁與索引盲點、破壞 HOT Update 造成表膨脹、無 `lock_timeout` 的 DDL 排隊雪崩，以及誤用連線池。**

本系列延續「先做、實測、對帳、不猜」的實證派風格：全課 **5 大模組、15 章節**，4 組關鍵實驗全數在隔離的 Rocky Linux 10.3 + PostgreSQL 19.0（Port `5460`）＋ PgBouncer 1.26.1（Port `6460`）實機真跑，保留 16 份完整原始 Log，連 OS Page Cache 盲點與 PgBouncer 代理上限都攤開給你看。

{{< youtube id="MsJA-vOLkq0" title="系列六｜PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰（60 秒實機數據精華）" >}}

![PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校總覽](/images/posts/pg19-perf-tuning/series6-overview-cards.png)

## 實機驗證亮點（4 組實機實驗）

- **延伸統計修正估算失真**：200 萬筆 `orders` 查 `region='north' AND city='Taipei'`，預設估計 `39,497` vs 實際 `166,666`（**4.22× 低估**）；建立 `CREATE STATISTICS (dependencies, ndistinct, mcv)` 並明確 `COMMIT` `ANALYZE` 後，估算精準校正至 **`168,534`**（**1.1% 誤差**）。
- **SQL 改寫與索引實測**：
  - 深分頁 `OFFSET 500000 LIMIT 20`（`63.475 ms`／`9,534` buffers）→ Keyset 游標 **`0.050 ms`**（`4` buffers，**快 1,270×、少讀 2,383× 頁**）。
  - `NOT IN` 遇子查詢 1 筆 `NULL` 靜默回傳 **0 筆** → 改寫 `NOT EXISTS` 正確回傳 **`180,001` 筆**。
  - 部分覆蓋索引 `WHERE status='cancelled' INCLUDE (order_id, amount_twd)` **`0.030 ms`**（`Heap Fetches: 0`，**快 1,299×**），索引僅 **`2,400 kB`**（比全覆蓋 `105 MB` **小 44×**）。
  - **PG 19 原生 B-Tree Skip Scan**：跳過複合索引前導欄仍走索引（`Index Searches: 9`），**`0.527 ms`** vs Parallel Seq Scan `26.381 ms`（**快 50×**）。
- **MVCC、HOT Update 與表膨脹**：5 萬列各更新 5 輪（25 萬次），`inv_hot`（`fillfactor=70`、異動欄不建索引）達成 **`73.57%` HOT**、總體積 `22 MB`；`inv_nonhot`（`0.00%` HOT）總體積 `42 MB`（**1.91× 總膨脹、2.58× 索引膨脹**）；並以 `pgstattuple` 驗證 `VACUUM` 只釋放內部可重用空間（`free_percent` 升至 `66.79%`/`83.26%`）不縮 OS 檔。
- **鎖競爭排隊雪崩與 `lock_timeout`**：3 連線實測無保護 `ALTER TABLE` 讓無辜點查卡死 **`3,017.739 ms`**；加上 `SET LOCAL lock_timeout = '300ms'` 後 DDL 速敗退場（`300.774 ms`），點查 **`0.574 ms`** 完成（**快 5,257×**）。
- **`work_mem`、PG 19 AIO 與 PgBouncer 1.26.1**：實測 4MB 排序溢寫 `19,032 kB` 暫存檔卻被 OS Page Cache 掩蓋牆鐘時間；確認 Rocky 10 `io_uring_disabled = 2` 下 PG 19 預設 `io_method = worker`；PgBouncer 短連線模式從 `1,721` 衝上 **`10,512.53 TPS`（6.11×）**，但已池化持久微查詢直連 **`138,535 TPS`** 反勝 PgBouncer `90,558 TPS`。

![系列六 rocky2 PG 19.0 + PgBouncer 1.26.1 實機基準對照矩陣](/images/posts/pg19-perf-tuning/series6-benchmark-matrix.png)

## 適合誰

- 常常面對「SQL 突然變慢、CPU 飆高、表越長越大、上版 DDL 卡死全站」的**後端工程師與 DBA**。
- 想學會系統化閱讀 `EXPLAIN (ANALYZE, BUFFERS)`、`pg_stat_statements`、`pg_stat_io` 與 `pg_blocking_pids()` 的工程團隊。
- 正在評估要不要導入 **PgBouncer** 或升級 **PostgreSQL 19** 的技術主管與架構師。

## 完整課綱（5 模組 15 章）

### 模組一｜診斷方法論、可觀測性與統計資訊（Ch01–Ch03）
- **Ch01**：實證派診斷心法：先量瓶頸、先看 I/O 與 Buffers，不背參數口訣
- **Ch02**：`pg_stat_statements` 與 PG 19 `pg_stat_io`：快速抓出最吃時間與 I/O 的查詢
- **Ch03**：估算失真與 `CREATE STATISTICS`：修正 4.22× 關聯欄位低估（`AUTOCOMMIT off` 實戰陷阱）

### 模組二｜200 萬筆 SQL 改寫與索引實戰（Ch04–Ch06）
- **Ch04**：深分頁革命：`OFFSET 500000` 到 Keyset 游標（快 1,270×）與 `NOT IN` NULL 地雷
- **Ch05**：複合、覆蓋與部分覆蓋索引實戰（`Heap Fetches: 0`、快 1,299×、體積省 44×）
- **Ch06**：PostgreSQL 19 B-Tree Skip Scan 原理、適用邊界與 50× 實測

### 模組三｜MVCC、HOT Update、表膨脹與 Autovacuum（Ch07–Ch09）
- **Ch07**：HOT Update 成立條件與 `fillfactor` 設計（73.57% HOT vs 0% HOT 膨脹對決）
- **Ch08**：`pgstattuple` 拆穿表膨脹與 `VACUUM` 不縮檔真相，以及線上縮表策略
- **Ch09**：Autovacuum 調校與長交易（`idle in transaction`）防禦

### 模組四｜鎖競爭、排隊雪崩與安全線上 DDL（Ch10–Ch12）
- **Ch10**：鎖階級與 `pg_blocking_pids()` 現場抓兇手
- **Ch11**：`ACCESS EXCLUSIVE` 排隊雪崩重現與 `lock_timeout` + 重試迴圈（快 5,257×）
- **Ch12**：線上零事故 DDL 清單（`CONCURRENTLY`、兩階段約束與安全上版 SOP）

### 模組五｜記憶體、PG 19 AIO、PgBouncer 與調校總結（Ch13–Ch15）
- **Ch13**：`work_mem` 4MB vs 64MB 實測：為什麼單人壓測會被 OS Page Cache 騙
- **Ch14**：PG 19 `io_method`（`worker` / `sync` / `io_uring`）與 Linux 儲存 I/O 真相
- **Ch15**：PgBouncer 1.26.1 實測雙面刃（短連線 6.11× 救星 vs 持久微查詢代理上限）與全課檢查表

## 延伸閱讀
- [不背參數口訣：用 200 萬筆資料與 16 份實機 Log 拆穿 PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點](/posts/pg19-perf-tuning-lock-sql-lab/)

## 預約 15 分鐘免費課前確認
{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
