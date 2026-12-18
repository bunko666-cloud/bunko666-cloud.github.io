---
title: "台灣野生動物 × PG 19 跨擴充實戰（四）：使用者到底改了哪些設定？JSONB 變更鍵、Session 切分與行為路徑"
date: 2026-12-18T11:11:00+08:00
draft: false
tags: ["PostgreSQL", "PG19", "Rust", "pgrx", "chuanshanjia", "meihualu", "shihu", "JSONB", "Session", "產品分析", "台灣野生動物擴充系列", "跨擴充實戰"]
categories: ["PostgreSQL 19 實戰"]
cover:
  image: "/images/wildlife-hero.png"
  alt: "台灣野生動物 × PG 19 跨擴充實戰系列：7 隻 Rust（pgrx）擴充套件與 4 套真實業務情境"
---

產品經理看著後台的設定變更紀錄，每一列都是兩包 JSON：改之前、改之後。她想知道的其實很簡單：「這個使用者改了哪些設定？改完之後，他在產品裡做了什麼？」

人眼比對兩包 JSON 還可以，幾百個使用者就不可能了。另一邊，使用者的操作事件是一長串時間點，要先切成一次次的「造訪」（Session），才看得出他停留多久、走了哪些頁面。

這是「台灣野生動物 × PG 19 跨擴充實戰」系列的第四篇，也是最後一篇：用 JSONB 差異找出變更的設定鍵，再接上 Session 切分、行為路徑與 Session 時長統計。前三篇：[CRM 歸戶與漏斗](/posts/wildlife01-pg19-crm-dedup-funnel/)、[B2B SLA 稽核](/posts/wildlife02-pg19-b2b-sla-audit/)、[智慧工廠異常與排程](/posts/wildlife03-pg19-smart-factory-maintenance/)。

## 白話版：三隻動物，回答兩個問題

1. **改了什麼？（穿山甲 `chuanshanjia`）** `csj_changed_keys(before, after)` 直接回傳兩份 JSON 之間有變動的鍵名陣列，不必自己逐鍵比對。
2. **怎麼用產品？（台灣梅花鹿 `meihualu`）** 以 30 分鐘（1,800 秒）沒有操作作為切分點，`meihualu_session_count` 算 Session 數，`meihualu_session_durations` 列出每個 Session 的長度（秒），`meihualu_path_compact` 把事件依時間排成一條路徑字串。
3. **平均停留多久？（石虎 `shihu`）** `shihu_mean` 直接對 Session 時長陣列取平均。

### 實測看到什麼

兩位使用者的小資料集：

- 使用者 101 的變更鍵是 **`{alerts, plan}`**：從免費方案升級到專業方案，並打開了通知。他有 **2** 個 Session，長度 **`{720, 1500}`** 秒，平均 **1,110.0** 秒；路徑是 `login -> settings -> upgrade -> login -> export`。
- 使用者 102 的變更鍵是 **`{theme}`**：只換了佈景主題。他有 **1** 個 Session，長度 **`{120}`** 秒；路徑是 `login -> settings`。

把「改了什麼」和「之後做了什麼」放在同一列，產品經理就能直接比較：升級方案的使用者，下午又回來匯出資料；只換主題的使用者，停留兩分鐘就離開了。當然，兩位使用者只能示範做法，不能推論行為模式。

## 硬核驗證：SQL 與完整輸出

驗證環境與系列其他篇相同：**Rocky Linux release 10.3 (Red Quartz)，aarch64（ARM64）** 測試 VM、PostgreSQL 19.0、rustc／cargo 1.100.1、cargo-pgrx 0.19.5、pgrx 0.19.5。只做功能驗證，沒有效能測試。

```sql
SET statement_timeout = '30s';
SET temp_file_limit = '512MB';

DROP SCHEMA IF EXISTS sc04_saas CASCADE;
CREATE SCHEMA sc04_saas;
SET search_path = sc04_saas, public;

CREATE TABLE user_config_audit (
    user_id int PRIMARY KEY,
    before_cfg jsonb NOT NULL,
    after_cfg  jsonb NOT NULL
);

INSERT INTO user_config_audit VALUES
(101, '{"plan":"free","alerts":false,"theme":"light"}', '{"plan":"pro","alerts":true,"theme":"light"}'),
(102, '{"plan":"free","alerts":false,"theme":"light"}', '{"plan":"free","alerts":false,"theme":"dark"}');

CREATE TABLE app_events (
    user_id int NOT NULL,
    ts      timestamptz NOT NULL,
    ev      text NOT NULL
);

INSERT INTO app_events VALUES
(101, '2026-12-15 10:00:00+08', 'login'),
(101, '2026-12-15 10:05:00+08', 'settings'),
(101, '2026-12-15 10:12:00+08', 'upgrade'),
(101, '2026-12-15 14:00:00+08', 'login'),
(101, '2026-12-15 14:25:00+08', 'export'),
(102, '2026-12-15 11:00:00+08', 'login'),
(102, '2026-12-15 11:02:00+08', 'settings');
```

```sql
WITH cfg AS (
    SELECT
        user_id,
        csj_changed_keys(before_cfg, after_cfg) AS changed_keys
    FROM user_config_audit
),
ev AS (
    SELECT
        user_id,
        array_agg(ts ORDER BY ts) AS ts_arr,
        array_agg(ev ORDER BY ts) AS ev_arr
    FROM app_events
    GROUP BY user_id
)
SELECT
    c.user_id,
    c.changed_keys,
    meihualu_session_count(e.ts_arr, 1800)                      AS session_cnt,
    meihualu_session_durations(e.ts_arr, 1800)                  AS session_durations_sec,
    meihualu_path_compact(e.ts_arr, e.ev_arr)                   AS compact_path,
    round(shihu_mean(meihualu_session_durations(e.ts_arr, 1800))::numeric, 1) AS avg_session_sec
FROM cfg c
JOIN ev e USING (user_id)
ORDER BY c.user_id;
```

```text
 user_id | changed_keys  | session_cnt | session_durations_sec |                  compact_path                   | avg_session_sec
---------+---------------+-------------+-----------------------+-------------------------------------------------+-----------------
     101 | {alerts,plan} |           2 | {720,1500}            | login -> settings -> upgrade -> login -> export |          1110.0
     102 | {theme}       |           1 | {120}                 | login -> settings                               |           120.0
(2 rows)
```

使用者 101 上午 10:00 登入、10:12 升級，第一個 Session 長 720 秒；下午 14:00 再登入、14:25 匯出，第二個 Session 長 1,500 秒。中間隔了將近四小時，超過 1,800 秒的逾時，所以切成兩個 Session。平均 (720 + 1,500) / 2 = 1,110.0 秒，與輸出一致。

## 踩坑紀錄

**`meihualu_path_compact` 需要時間陣列。** 最初的草稿只傳了事件陣列：

```sql
meihualu_path_compact(e.ev_arr)
```

結果是：

```text
ERROR:  function meihualu_path_compact(text[]) does not exist
DETAIL:  No function of that name accepts the given number of arguments.
```

實測簽章：

```text
meihualu_path_compact(ts timestamp with time zone[], events text[],
                      max_len integer DEFAULT 10, dedup_consecutive boolean DEFAULT true) -> text
```

它需要時間陣列來決定事件順序，所以正確寫法是 `meihualu_path_compact(e.ts_arr, e.ev_arr)`。

## 系列回顧：四套情境的共同教訓

| 篇 | 情境 | 串接的擴充 | 最值得記住的一點 |
|---|---|---|---|
| [一](/posts/wildlife01-pg19-crm-dedup-funnel/) | 電商 CRM 歸戶 × 漏斗 | chuanshanjia × guimeiyu × meihualu | 重複建檔讓成交客戶看起來沒成交；歸戶後走到第 3 步 |
| [二](/posts/wildlife02-pg19-b2b-sla-audit/) | B2B 廠商 SLA 稽核 | guimeiyu × lanque × heixiong | 跨春節工單：只扣週末 2,700 分鐘，台灣行事曆 300 分鐘 |
| [三](/posts/wildlife03-pg19-smart-factory-maintenance/) | 智慧工廠異常 × 保養排程 | yunbao × shihu × heixiong × lanque | 保養日從假期中的 2/16 改排到 2/23 |
| [四](/posts/wildlife04-pg19-saas-config-session/) | SaaS 設定變更 × Session | chuanshanjia × meihualu × shihu | 變更鍵與 Session、路徑放在同一列比較 |

四套情境在 **Rocky Linux 10.3 aarch64（ARM64）** 上全部 0 errors 跑完。過程中最常見的問題不是資料，而是**函式簽章**：參數順序、預設值、回傳型別。其中最危險的是不報錯、只給出錯誤數字的情況，例如第二篇 OLS 的 `(y, x)` 寫反。建議的習慣是：

1. 串接之前先用 `\df` 查簽章。
2. 每個 SQL 腳本開頭設定 `statement_timeout` 與 `temp_file_limit`。
3. 用 `psql -X` 排除 `~/.psqlrc` 的干擾。

本系列只做功能驗證。7 隻擴充都是 Rust（`pgrx`）原生擴充，需要能編譯或安裝原生擴充的環境；至於在託管資料庫上的替代方案，之後有機會再另外討論。

延伸閱讀：[穿山甲（三）遞迴 Diff 與 Deep Merge](/posts/chuanshanjia03-pg19-recursive-diff-deep-merge/)、[梅花鹿（三）Session 切分](/posts/meihualu03-pg19-sessionization-and-lanque-bridge/)、[梅花鹿（四）路徑轉換](/posts/meihualu04-pg19-path-transitions-and-sequence-match/)、[石虎（二）摘要統計與離散度](/posts/shihu02-pg19-summary-dispersion-nan-guard/)。
