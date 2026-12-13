---
title: "資料庫迷思破解 05｜把 shared_buffers 調大，資料庫就會飛起來？調校要從資料遺失容忍度開始"
date: 2026-12-13T17:25:00+08:00
draft: false
tags: ["資料庫迷思破解", "公益系列", "PostgreSQL 19", "shared_buffers", "效能調校", "WAL", "synchronous_commit", "I/O", "實機實測"]
categories: ["資料庫實戰"]
series: ["資料庫迷思破解"]
summary: "在我們的 VM 實測裡，從完整 OLTP 調法拿掉 shared_buffers 1GB，c16 中位數 6,742 → 6,802 tps 沒有下降；記憶體上限 2G 時把 256MB 調到 1GB，select-only 反而 −13%。真正改變量級的是 I/O 與耐久性：synchronous_commit=off 604.3 → 8,770.2 tps、磁碟限速 3000 IOPS 讓吞吐 −98%。"
---

> **《資料庫迷思破解》公益系列｜10 篇導覽**
>
> - [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
> - [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
> - [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
> - [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
> - **迷思五：把 shared_buffers 調大，資料庫就會飛起來？**（本篇）
> - [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
> - [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
> - [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
> - [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
> - [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)
>
> 剛入門 SQL？先看免費公益課程：[《一個月午餐時間學好 SQL》](/courses/sql-in-a-month-of-lunches/)（PostgreSQL 19 × Oracle 26ai Free，30 節＋60 支操作影片）

網路上的「PostgreSQL 神參數」通常第一行就是：`shared_buffers` 設成記憶體的 25%。照著改沒有錯，但如果你期待它讓系統「飛起來」，多半會失望。這篇整理我們在 Rocky VM 上做過的三組實驗，並回到一個更根本的問題：**這套系統，能容忍掉多少資料？**

## 1. 迷思說法：為什麼大家相信調大就變快

- 「記憶體比磁碟快」這句話本身沒錯，於是直覺是給資料庫越多快取越好。
- `shared_buffers` 是最有名的參數，改一行就有「做了調校」的成就感。
- 很多基準測試沒交代環境與雜訊，「快了 30%」很容易其實是兩次執行間的波動。

## 2. 實機實測：數字與執行計畫說話

> **環境說明**：Rocky Linux 10.3 VM（KVM、單一 virtio 虛擬磁碟），PostgreSQL 19.0。21 號實驗：pgbench scale 50、`-M prepared -T 30`，暖快取；30 號實驗：cgroup v2 `MemoryMax` 限制記憶體；31 號實驗：tpcb 8 連線 180 秒。**全部是同機相對量測**，而且這台 VM 雜訊很大：預設設定前後兩次 c16 就差 59%（5,725 對 3,597 tps）。

### shared_buffers：在這些測試裡幾乎不是槓桿

| 實驗 | 比較 | 結果 |
|---|---|---|
| 21 號消融（c16） | 完整 OLTP 調法 vs **拿掉 shared_buffers 1GB** | 6,742 vs **6,802 tps**（中位數沒有下降） |
| 21 號（c16） | 預設（128MB）vs olap 設定（含 shared_buffers 1GB、WAL 維持預設） | 4,300.0 vs 4,443.4 tps（範圍 2,115～6,408 與 2,077～6,429 重疊） |
| 30 號（記憶體上限 2G，select-only） | shared_buffers 256MB → **1GB** | 113,331 → **98,078 tps（−13%）**；命中率 64.6% → 76.5%，但每次讀取 0.021 → 0.039 ms |

30 號的現象我們只跑了一次，推論是 1GB 共享記憶體吃掉了 cgroup 內的空間，讓作業系統快取變小、形成雙重快取（**未另驗證**）。重點不是「調大一定變慢」，而是**它不是萬靈丹**。

### 真正改變量級的：I/O 與耐久性

| 實驗 | 改了什麼 | 結果 | 資料遺失風險 |
|---|---|---|---|
| 21 號（c1） | OLTP 調法 + `synchronous_commit=off` | **604.3 → 8,770.2 tps**；c16 6,718.8 → 31,586.0 | **有**：當機可能遺失最後約 0.6 秒（3 × `wal_writer_delay` 200 ms）已回報提交的交易 |
| 31 號（tpcb） | `wal_compression=lz4` | 2,089 → **2,962 tps**；WAL 2,971 → 744 MB（−75%）；p95 6.2 → 3.7 ms | 無（以 CPU 換 WAL 量） |
| 31 號（tpcb） | `max_wal_size` 16GB + `checkpoint_timeout` 300s | 整段 **0 次 checkpoint**，停頓格仍有 15/36（對照 16/36） | 無，但當機後要重放更多 WAL |
| 30 號（select-only，上限 1G） | 資料碟限速 3000 IOPS | 87,798 → **1,697 tps（−98%）** | — |

31 號最有教育意義：週期性的寫入停頓，在**完全不開 PostgreSQL、只用 fio 做 8 工作 fdatasync 寫入**時也能重現。也就是說，瓶頸在單一虛擬磁碟的 flush 路徑，不在 PG 參數；這也正是正式環境用**實體磁碟陣列分散 I/O**的價值。

## 3. 視覺化對照圖

![迷思五：shared_buffers 與 I/O、耐久性的實測對照](/images/posts/db-myths/myth-05-shared-buffers-io.png)

## 4. 實務決策清單：什麼時候該怎麼選？

謙哥常說：**調校的起點不是參數表，而是業務能容忍多少資料遺失、以及工作負載的 I/O 型態。**

1. **先依「能掉多少資料」切系統，而不是依功能切微服務。** 金融核心：同步提交 + 複寫 + WAL 歸檔 PITR；論壇、日誌、可重算的中間表：可考慮 `synchronous_commit=off`（可以只對特定交易 `SET LOCAL`），靠備份兜底。
2. **先找瓶頸再動參數**：看 `pg_stat_io`、wait event（我們的 tpcb 實驗裡，前景等待主要是 `LWLock:WALWrite` 約 80% 加 `IO:WalSync` 約 13%）、PSI 與 iostat 的 `f_await`。
3. **shared_buffers 設在合理範圍就好**（常見起點約記憶體的 25%），別期待它解決 I/O 或 fsync 瓶頸；在記憶體吃緊的容器裡，太大反而可能擠壓 OS 快取。
4. **WAL 量大時先試 `wal_compression`**：零遺失風險，本次 WAL 少 75%。
5. **硬體才是 I/O 的答案**：WAL 與資料放在**實體分開**的裝置、磁碟陣列分散佇列；同一顆虛擬碟上切 LV 沒有用（本次 WAL 搬到另一個 loop 裝置未改善）。
6. **每次只改一組、交錯重複量測**，差異小於約 30% 且範圍重疊時，不下結論。

## 5. 系列導覽與延伸閱讀

- [迷思一：索引加越多，查詢就越快？](/posts/db-myth-01-more-indexes-faster/)
- [迷思二：NOT IN 和 NOT EXISTS 結果都一樣？](/posts/db-myth-02-not-in-vs-not-exists/)
- [迷思三：分頁用 OFFSET 最簡單？](/posts/db-myth-03-offset-pagination-cliff/)
- [迷思四：一定要另外架圖庫與向量庫？](/posts/db-myth-04-need-separate-graph-vector-db/)
- [迷思六：不要用 VIEW？](/posts/db-myth-06-dont-use-views/)
- [迷思七：不要建外鍵？](/posts/db-myth-07-dont-use-foreign-keys/)
- [迷思八：COUNT(1) 比 COUNT(*) 快？](/posts/db-myth-08-count-star-vs-count-1/)
- [迷思九：JOIN 要拆到程式裡跑迴圈？](/posts/db-myth-09-join-vs-app-loop-n-plus-1/)
- [迷思十：SELECT * 只是多打幾個字？](/posts/db-myth-10-select-star-harmless/)

延伸深度文：[PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點](/posts/pg19-perf-tuning-lock-sql-lab/)、[PostgreSQL 19 高可用、PITR 與零停機升級實驗](/posts/pg19-ha-pitr-zero-downtime-upgrade-lab/)。

*資料來源：`查證資料/21-pg-perf-prep/實驗報告.md`、`消融實驗報告.md`；`查證資料/30-io-bigger-than-memory/驗證紀錄.md`；`查證資料/31-wal-stall/驗證紀錄.md`。Verified 2026-12-13。*
