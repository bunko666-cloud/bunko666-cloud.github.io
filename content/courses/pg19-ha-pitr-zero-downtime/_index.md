---
title: "系列五｜PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰"
description: "半夜主機掛掉、誤刪核心表、大版本不敢升？用 PostgreSQL 19.0 + pgBackRest 2.60.1 + Patroni 4.1.5 + etcd 3.7.4 + HAProxy 3.0.5 + PgBouncer 1.26.1 全實機演練增量備份、秒級 PITR、拔電 Failover 與 PG 18.7 → 19.0 零停機升級，RPO = 0。"
hideMeta: true
---

前四個系列教的是「怎麼建、怎麼算」；但團隊真正把 PostgreSQL 推上核心業務前，最怕的是另外四件事：**主機半夜掛掉、有人手滑 `DROP TABLE`、大版本升級要停機、備份平常有做但從沒真的還原過。**

本系列不照抄官方手冊，而是從**業務能丟多少資料（RPO）、能停多久（RTO）**出發分級規劃，再挑工具。全課 5 大模組、15 章節，所有數字都在同一台 Rocky Linux 10.3 測試機（6 vCPU / 7.5 GiB RAM）上實機真跑、逐筆對帳；沒實測過的東西，章節裡會直接寫「本課未實測」。

> 單機多實例的數字是**相對的**：所有實例共用一顆虛擬磁碟與 6 vCPU，用來看行為與量級，不直接外推到正式機。

{{< youtube id="_fvOPpwnE2k" title="系列五｜PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰（60 秒實機數據精華）" >}}

![PostgreSQL 19 高可用、秒級 PITR 與零停機升級實測總覽](/images/posts/pg19-ha-pitr/series5-overview-cards.png)

## 實機驗證亮點（4 組實機演練）

- **PG 19.0 原生增量備份**：增量備份不含 `pg_wal` 僅 **`9.32 MB`**，完整備份 `49.75 MB`（**`18.7%`**；含 WAL 為 `26.1 MB` vs `66.5 MB` = `39.2%`）；`pg_combinebackup` 合併 **`0.111 s`**，合成庫 `110,000` 筆／`55,113,450.00`，**`0.00` 誤差**。
- **`pgBackRest 2.60.1` 秒級 PITR 誤刪救回**：實測相容 PG 19.0；刻意 `DROP TABLE orders` 後以三種方式還原，全數救回 **`110,500` 筆／`55,735,950.00`**（`0.00` 誤差）；pgBackRest restore **`0.909 s`**（還原點名稱）／**`0.914 s`**（時間戳記），原生 WAL 歸檔啟動至可用約 `2 s`。
- **3 節點 `Patroni 4.1.5 + etcd 3.7.4 + HAProxy 3.0.5 + PgBouncer 1.26.1`**：計畫性 Switchover 寫入中斷 **`2.417 s`**（`103/103`，**RPO = 0**）；無預警 `kill -9` 當機 Failover **RTO `17.350 s`**（`ttl = 20`，`86/86`，**RPO = 0**）；舊主自動 `pg_rewind`（exit `0`）歸隊，3 節點一致 `190/190` 筆；PG 19 Failover Slot `app_cdc_slot` 兩次切換後皆存活。
- **PG 18.7 → PG 19.0 零停機邏輯複製升級**：線上持續寫入下，總凍結窗口 **`0.334 s`**（應用端空窗 `0.366 s`）；`624/624` 筆即時 INSERT ＋ `208/208` 筆 UPDATE 零遺失，凍結後 `100,504` 筆／`50,314,369.90` 兩邊 MD5 完全一致；另實測 PG 19→19 `FOR ALL SEQUENCES` ＋ `REFRESH SEQUENCES`（`0.073 s` 按需同步）。

## 適合誰

- 準備把 PostgreSQL 推上核心業務、要對主管交代「掛了怎麼辦」的**後端工程師與 DBA**。
- 要替團隊訂 **RPO / RTO、備份與演練 SOP** 的技術主管與資料架構師。
- 手上還有 PG 舊版本、想**不停機升到 PG 19** 的維運團隊。
- 先備條件：熟悉 SQL 與基本 Linux 操作（`systemctl`、`ssh`、看 log）。

## 完整課綱（5 模組 15 章）

### 模組一｜架構分級與隔離拓樸（Ch01–Ch03）
- **Ch01**：從業務資料遺失容忍度（RPO／RTO）分級規劃系統：核心金流 vs 輔助系統
- **Ch02**：Rocky Linux 10.3 + PG 19.0 全隔離實戰環境（單機多實例、隔離埠號與目錄）
- **Ch03**：資料校驗、WAL 歸檔與 `summarize_wal`：不掉資料的底層防線

### 模組二｜增量備份、pgBackRest 與秒級 PITR（Ch04–Ch06）
- **Ch04**：PG 19.0 原生增量備份全流程（`pg_basebackup --incremental` → `pg_combinebackup` → `pg_verifybackup`）
- **Ch05**：`pgBackRest 2.60.1` on PG 19.0 實戰部署（stanza、check、full backup 與 restore）
- **Ch06**：秒級 PITR：`DROP TABLE orders` 誤刪表救回實機演練（還原點名稱／時間戳記／原生 WAL 三方對照）

### 模組三｜串流複製、Failover Slots 與腦裂修復（Ch07–Ch09）
- **Ch07**：物理串流複製與 `synchronous_commit` 分級取捨
- **Ch08**：PG 19 Failover Slots 深度實戰（`app_cdc_slot` 同步條件與切換後存活驗證）
- **Ch09**：時間線分歧與 `pg_rewind` 腦裂修復實戰

### 模組四｜Patroni + etcd + HAProxy 三節點高可用（Ch10–Ch12）
- **Ch10**：3 節點 `Patroni 4.1.5` + `etcd 3.7.4` on PG 19.0
- **Ch11**：`HAProxy 3.0.5` 讀寫分離 + `PgBouncer 1.26.1` Transaction Pooling
- **Ch12**：計畫性 Switchover（`2.417 s`）vs 無預警 `kill -9` Failover（RTO `17.350 s`）實機對決

### 模組五｜PG 18 → 19 零停機升級與營運 SOP（Ch13–Ch15）
- **Ch13**：PG 18.7 → PG 19.0 零停機邏輯複寫升級全實戰（凍結窗口 `0.334 s`）
- **Ch14**：Sequence 同步生死線與 PG 19 序列複寫實測（18→19 `ERROR 55000` 與手動 `setval`、19→19 `REFRESH SEQUENCES`）
- **Ch15**：中小團隊高可用與災難復原營運 SOP

## 延伸閱讀
- [主機掛了、表刪了、版本要升：PostgreSQL 19 高可用、秒級 PITR 與 0.334 秒零停機升級實機演練](/posts/pg19-ha-pitr-zero-downtime-upgrade-lab/)

## 預約 15 分鐘免費課前確認
{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="立即填寫預約表單（15 分鐘免費課前確認）" note="無須登入 Google 帳號，約 2 分鐘填寫，填完後 1–2 個工作天內以 Email 聯繫。" >}}
