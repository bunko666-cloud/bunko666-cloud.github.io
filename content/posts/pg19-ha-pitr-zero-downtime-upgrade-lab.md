---
title: "主機掛了、表刪了、版本要升：PostgreSQL 19 高可用、秒級 PITR 與 0.334 秒零停機升級實機演練"
date: 2026-12-13T07:10:00+08:00
draft: false
description: "不靠感覺講 HA：在 Rocky Linux 10.3 上實機跑完 PG 19.0 原生增量備份（18.7%）、pgBackRest 2.60.1 秒級 PITR 誤刪救回、3 節點 Patroni Switchover 2.417 s vs kill -9 RTO 17.350 s（RPO = 0），以及 PG 18.7 → 19.0 凍結僅 0.334 s 的零停機升級。"
tags: ["PostgreSQL 19", "高可用", "PITR", "pgBackRest", "Patroni", "etcd", "HAProxy", "PgBouncer", "pg_rewind", "邏輯複製", "零停機升級", "一對一教學"]
ShowToc: true
TocOpen: false
---

把 PostgreSQL 推上核心業務之後，真正讓人睡不著的不是查詢慢，而是這四個問題：

1. 備份每天都在跑，但**全量備份越來越肥**，而且**從來沒有真的還原過**。
2. 有人手滑 `DROP TABLE`，**能不能救回到誤刪前那一秒？**
3. 主機半夜掛掉，**多久能接手？會不會丟資料？**
4. 大版本升級要停機，**業務停得起嗎？**

在最新的[系列五｜PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰](/courses/pg19-ha-pitr-zero-downtime/)裡，我們先從「業務能丟多少資料（RPO）、能停多久（RTO）」分級，再挑工具，然後在同一台 Rocky Linux 10.3 測試機（6 vCPU / 7.5 GiB RAM）上把四個問題各跑一次實機演練。版本全部是 2026 年底現役：**PostgreSQL 19.0**、PostgreSQL 18.7（升級來源）、**`pgBackRest 2.60.1`**、**`Patroni 4.1.5`**、**`etcd 3.7.4`**、**`HAProxy 3.0.5`**、**`PgBouncer 1.26.1`**。

> 先講清楚邊界：這是單機多實例實驗，所有實例共用一顆虛擬磁碟與 6 vCPU，數字是**相對的**，用來看行為與量級；本課只做功能與切換時間驗證（writer 每 0.2 秒 1 筆等級的輕量寫入），不是壓力測試。

{{< youtube id="_fvOPpwnE2k" title="系列五｜PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰（60 秒實機數據精華）" >}}

![PostgreSQL 19 高可用、秒級 PITR 與零停機升級實測總覽](/images/posts/pg19-ha-pitr/series5-overview-cards.png)

## 一、PG 19.0 原生增量備份：不含 WAL 只占 18.7%

測試資料庫先載入 100,000 筆訂單做完整備份，再新增 10,000 筆並 UPDATE 5,000 筆，接著用 `pg_basebackup --incremental` 只備份變動部分，最後用 `pg_combinebackup` 合成可啟動的資料目錄。

| 項目 | 完整備份 `base_full` | 增量備份 `base_incr1` | 比例 |
|---|---:|---:|---:|
| **不含 `pg_wal`** | `49.75 MB`（49,752,712 B） | **`9.32 MB`**（9,319,546 B） | **`18.7%`** |
| 整個備份目錄（含 `pg_wal`） | `66.5 MB`（66,529,928 B） | `26.1 MB`（26,096,762 B） | `39.2%` |

| 步驟 | 實測結果 |
|---|---|
| `pg_combinebackup base_full base_incr1 -o combined_restore` | **`0.111 s`**，`pg_verifybackup` 驗證成功 |
| 合成庫啟動後對帳 | `110,000` 筆／`55,113,450.00`，與來源庫完全相同（**`0.00` 誤差**） |

要注意的是：增量比例不是「變動量 ÷ 總量」。每個被動到的關係檔、catalog 小檔仍會以檔案／區塊進入備份，所以資料集越小、比例看起來越高。

## 二、`DROP TABLE orders` 災難演練：pgBackRest 0.91 秒秒級 PITR

先確認 **`pgBackRest 2.60.1` 在 PG 19.0 上 stanza-create／check／full backup／restore 全部成功**，接著刻意製造事故：

1. 完整備份後的基準：`110,000` 筆、`55,113,450.00`。
2. 再寫入 500 筆 VIP 訂單 → **`110,500` 筆、`SUM(amount) = 55,735,950.00`**。
3. 建立還原點 `before_accidental_drop`。
4. **`DROP TABLE orders;`**

然後用三種方式各還原一次：

| 還原方式 | 關鍵參數 | 還原耗時 | 救回結果 |
|---|---|---:|---|
| **A. pgBackRest（還原點名稱）** | `--type=name --target=before_accidental_drop` | **`0.909 s`** | `110,500` 筆｜`55,735,950.00`｜**`0.00` 誤差** |
| **B. pgBackRest（時間戳記）** | `--type=time` | **`0.914 s`** | 同上，**`0.00` 誤差**（停在 DROP 交易提交之前） |
| **C. 原生 WAL 歸檔 + `recovery.signal`** | `restore_command` + `recovery_target_name` | 啟動至可用約 `2 s` | 同上，**`0.00` 誤差** |

結論：**備份要「還原過」才算數**。PITR 的精準度取決於你有沒有連續的 WAL 歸檔，以及事故發生時能不能快速定位還原點或時間。

## 三、3 節點 Patroni：計畫性 Switchover vs 無預警 `kill -9` 當機

架構是 3 節點 `Patroni 4.1.5` + `etcd 3.7.4`（`ttl: 20, loop_wait: 5, retry_timeout: 5`、`synchronous_mode: true`、`use_pg_rewind: true`），前面掛 `HAProxy 3.0.5` 導流與 `PgBouncer 1.26.1`。writer 每 0.2 秒經 HAProxy 寫一筆，**只有 COMMIT 成功回應才算 acked**，事後逐筆核對新主庫上是否存在。

| 指標 | 計畫性 Switchover（node1 → node2） | 無預警 `kill -9`（同時殺 Patroni 與 postmaster） |
|---|---:|---:|
| **寫入中斷／RTO** | **`2.417 s`** | **RTO `17.350 s`**（`ttl = 20`） |
| **acked / 新主上存在** | `103 / 103` | `86 / 86` |
| **RPO** | **`0`** | **`0`** |
| **Timeline** | TL 1 → 2 | TL 2 → 3 |

接著重啟當機的舊主：Patroni 偵測到時間線分歧，**自動執行 `pg_rewind`（exit code `0`）**後以備庫身分歸隊，三台節點的探針表一致為 **`190 / 190`** 筆。

| PG 19 Failover Slot 驗證 | 結果 |
|---|---|
| 主庫建立 `app_cdc_slot`（`failover = true`） | 備庫同步後 `synced = t` |
| Switchover 後新主 node2 | slot 存活，`confirmed_flush_lsn` 不變 |
| `kill -9` Failover 後新主 node3 | slot 存活，`confirmed_flush_lsn` 不變 |

RTO 主要由 `ttl` 決定；要不要調小 `ttl` 換更快切換、會不會增加誤判，屬於效能取捨，課程中會帶你依業務分級討論，而不是一律調到最小。

## 四、PG 18.7 → PG 19.0 零停機升級：凍結窗口 0.334 秒

![PG 18.7 → PG 19.0 零停機升級：0.334 秒凍結窗口時間軸](/images/posts/pg19-ha-pitr/series5-cutover-timeline.png)

升級策略是邏輯複製：PG 18.7（publisher）`FOR ALL TABLES` → PG 19.0（subscriber），應用端持續經 HAProxy 寫入 INSERT/UPDATE，切換時由腳本一次編排完成：

| 步驟（自凍結起算） | +ms |
|---|---:|
| `ALTER DATABASE ... SET default_transaction_read_only = on`（凍結） | `0.8` |
| `pg_terminate_backend` 中斷應用連線 | `12.3` |
| 訂閱端追上 target LSN | `204.7` |
| 讀取 PG 18 序列值 | `204.9` |
| 在 PG 19 `setval` 序列 | `215.2` |
| 18 vs 19 對帳（count、SUM、MD5） | `306.5` |
| `DROP SUBSCRIPTION` | `319.1` |
| HAProxy 切到 PG 19 | `326.5` |
| **PG 19 第一筆寫入成功** | **`334.1`** |

| 驗證項目 | 實測結果 |
|---|---|
| **總凍結窗口** | **`0.334 s`**（應用端視角空窗 `0.366 s`） |
| 凍結後資料一致性 | `100,504` 筆／`50,314,369.90`，PG 18 與 PG 19 **MD5 完全一致** |
| 即時寫入 | **`624 / 624`** 筆 acked INSERT 全在 PG 19、**`208 / 208`** 筆 UPDATE 全數生效（**`0.00` 誤差**） |
| 序列 | PG 18 不支援 `FOR ALL SEQUENCES`、跨版本 `REFRESH SEQUENCES` 報 `ERROR 55000`，因此 18→19 必須在凍結時手動 `setval` |
| PG 19→19 原生序列複寫 | `FOR ALL SEQUENCES` + `ALTER SUBSCRIPTION ... REFRESH SEQUENCES`，**`0.073 s`** 內按需同步 |

兩個最常被忽略的坑：**角色與 GRANT 不在 schema-only 傾印、也不會被複寫**；以及**序列不會自動跟隨**（PG 19→19 也要 `REFRESH SEQUENCES`）。漏了任何一個，切換後第一筆寫入就可能是權限錯誤或主鍵衝突。

## 結語：先定 RPO / RTO，再挑工具

| 業務場景 | 可以這樣規劃 |
|---|---|
| 輔助系統（論壇、內部工具） | 定期備份 + 增量備份即可，接受少量資料遺失 |
| 核心交易（金流、訂單） | WAL 歸檔 + pgBackRest PITR + Patroni 同步複製（RPO = 0）+ 定期還原演練 |
| 大版本升級 | 邏輯複製 + 序列同步 + HAProxy 切流，凍結窗口壓到秒級以下 |

如果你想把這套高可用與備份架構搬回自家團隊落地，歡迎看看[系列五完整 15 章課綱](/courses/pg19-ha-pitr-zero-downtime/)，或直接預約 15 分鐘免費課前確認，帶上你目前的 RPO / RTO 需求來聊聊。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
