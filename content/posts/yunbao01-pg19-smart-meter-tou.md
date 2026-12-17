---
title: "雲豹 × PG 19（一）：智慧電表的四個真實陷阱——抄表抖動、尖峰膨脹 4.6 倍、換錶空窗與斷線需量"
date: 2026-12-17T10:10:00+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "雲豹", "時序資料", "智慧電表", "TOU", "Rust", "pgrx"]
description: "累積型電表讀數看似只要「後減前」，一上線卻處處是坑：抄表晚了 8 秒、把兩天尖峰時段合併竟把離峰電費灌進來暴漲 4.6 倍、師傅換新錶留下的 15 分鐘空窗、斷線 45 分鐘該內插還是留空？用開源 PostgreSQL 19 擴充「雲豹（yunbao v0.4.0）」一次實測解開。"
cover:
  image: "/images/posts/yunbao01-pg19-smart-meter-tou/yunbao-hero.png"
  alt: "雲豹（yunbao）PostgreSQL 19 時序擴充：智慧電表與時間電價實戰"
---

> **雲豹（yunbao）× PG 19 時序實戰** 系列第 1 篇。
> [雲豹（yunbao v0.4.0）](https://github.com/bunko666-cloud/yunbao) 是一套用 Rust（pgrx）撰寫、專為 PostgreSQL 19 打造的開源時序與狀態分析擴充，涵蓋計數器、連續感測器、離散狀態持續時間、ASOF 取值、趨勢預測與視覺降採樣。本系列每一篇都從真實現場的坑出發，在 **Rocky Linux 10.3（x86_64）+ PostgreSQL 19.0 + yunbao 0.4.0** 上實跑驗證。

## 為什麼一張「後減前」的電費報表，會讓廠務和會計吵起來？

工廠廠務阿明最近換了智慧電表，每 15 分鐘自動回傳一次累積度數（kWh）進 PostgreSQL。原本以為報表很簡單：「每個時段拿最後一筆減第一筆不就好了？」

結果月底一對帳，四個怪現象接連冒出來：

1. **度數多出零點幾度**：電表回報時間總是慢幾秒或早幾秒（`08:00:08`、`08:14:52`），硬切 `08:00–08:15` 桶子時，讀數掉到隔壁桶去。
2. **尖峰電費暴漲 4.6 倍**：會計想算「這兩天 09:00–12:00 尖峰時段一共用了幾度」，把兩天的尖峰資料篩出來做「末值減初值」，結果把中間整整 21 小時的離峰用電通通算成尖峰價。
3. **換錶那天出現負數或假零度**：師傅早上 10:15 拆舊錶（讀數 5004）、10:30 裝新錶（讀數 0），系統不是算出 `-5004`，就是把拆錶這 15 分鐘當成「沒用電」。
4. **斷線 45 分鐘後的需量爭議**：網路斷了 45 分鐘，恢復後度數多了 6 度。帳務組希望把這 6 度平均攤回三個 15 分鐘（這樣月總度數才對得起來），但能源管理組反對：「萬一那 6 度全集中在最後 15 分鐘，你幫我平均掉，契約容量超約罰款誰負責？」

這些都不是 SQL 語法寫錯，而是**「累積型計數器（counter）」本身有物理語意**：時間格點、非相鄰區段、設備世代（epoch）、與缺資料時的誠實標記。

## 先看結論（白話版）

1. **抄表抖動要「對齊格點（snap）」**：在容許誤差內（例如 ±1 分鐘）把 `08:14:52` 吸回 `08:15:00`，切桶才不會歪。
2. **非相鄰時段絕對不能直接 `max - min`**：合併多個不連續的尖峰時段時，必須認得每個時段的 `bucket_range`，跳過中間沒被選到的離峰空隙（`rollup(..., 'skip')`），否則離峰度數會直接灌進尖峰。
3. **換錶要帶「世代號（epoch）」並誠實標記未知時間**：換錶前讀數 `5004`、換錶後 `0`，中間那 15 分鐘真實用電「不知道就是不知道」，系統要吐出 `unknown_seconds = 900` 與 `status = 'epoch_change'`，而不是猜一個數字。
4. **斷線要依用途選策略**：算月結總帳用 `on_gap => 'interpolate'`（總度數守恆）；算契約需量審查用 `on_gap => 'null'`（缺資料就留空並標 `gap`，絕不拿平均線當真相）。

---

## 硬核實測：在 PostgreSQL 19.0 + yunbao 0.4.0 上重現四個現場

以下所有 SQL 皆在 **Rocky Linux 10.3（x86_64）**、**PostgreSQL 19.0**、**yunbao 0.4.0** 上直接執行驗證（時區 `Asia/Taipei`）。

### 陷阱一：抄表時間抖動 ±10 秒，如何乾淨對齊 15 分鐘格點？

把 `snap => '15 minutes'` 與 `snap_tolerance => '1 minute'` 交給 `yunbao.counter_series_agg`，讀數在整點前後 1 分鐘內會自動貼齊，超過容許值的異常點則會被 `snap_outliers()` 單獨記帳，不會偷偷被吞掉。

```sql
WITH raw_meter(ts, kwh) AS (
  VALUES
    ('2026-12-17 08:00:08+08'::timestamptz, 100.0::float8),
    ('2026-12-17 08:14:52+08',              102.0),
    ('2026-12-17 08:30:11+08',              105.0),
    ('2026-12-17 08:45:03+08',              109.0),
    ('2026-12-17 08:59:55+08',              110.0)
),
cs AS (
  SELECT yunbao.counter_series_agg(ts, kwh, 'reset', 0, '15 minutes', '1 minute') AS st
  FROM raw_meter
)
SELECT to_char(b.bucket_start, 'HH24:MI') || '-' || to_char(b.bucket_end, 'HH24:MI') AS slot,
       b.usage AS kwh, b.readings, b.status
FROM cs,
LATERAL yunbao.bucket_usage(cs.st, '2026-12-17 08:00+08', '2026-12-17 09:00+08', '15 minutes') b;
```

實測輸出：

| slot | kwh | readings | status |
| --- | ---: | ---: | --- |
| 08:00-08:15 | 2 | 1 | ok |
| 08:15-08:30 | 3 | 1 | ok |
| 08:30-08:45 | 4 | 1 | ok |
| 08:45-09:00 | 1 | 1 | ok |

四個區間精準切出 `2, 3, 4, 1` 度，加總正好等於 `110 - 100 = 10` 度，沒有任何邊界漂移。

---

### 陷阱二：把兩天尖峰時段 Rollup 在一起，為什麼會暴漲 4.6 倍？

假設這兩天每天的尖峰時段是 `09:00–12:00`：
- 12/16 尖峰：讀數 `100 → 115`（用了 **15 度**）
- 12/16 12:00 到 12/17 09:00 離峰：讀數 `115 → 205`（離峰用了 **90 度**）
- 12/17 尖峰：讀數 `205 → 215`（用了 **10 度**）

兩天尖峰真實合計應該是 **25 度**。實務上為了加速月報，大家常會先把每小時或每個時段預聚合成 `counter_state` 存在彙總表裡，月底再 `WHERE 時段 = '尖峰'` 做 `rollup`。

如果 `rollup` 不看時間桶是否相鄰，直接把兩天的 state 頭尾相連（`bridge` 模式），就會把中間沒被選到的 90 度離峰用電當成尖峰一起算進來！看看雲豹的 `skip`（預設保護）與 `bridge` 對照：

```sql
WITH daily_slots AS (
  SELECT 'day1_peak' AS slot,
         yunbao.counter_agg(ts, kwh, 'reset', 0,
           tstzrange('2026-12-16 09:00+08', '2026-12-16 12:00+08', '[)')) AS st
  FROM (VALUES
    ('2026-12-16 09:00+08'::timestamptz, 100.0::float8),
    ('2026-12-16 12:00+08',              115.0)
  ) t(ts, kwh)
  UNION ALL
  SELECT 'day2_peak',
         yunbao.counter_agg(ts, kwh, 'reset', 0,
           tstzrange('2026-12-17 09:00+08', '2026-12-17 12:00+08', '[)'))
  FROM (VALUES
    ('2026-12-17 09:00+08'::timestamptz, 205.0::float8),
    ('2026-12-17 12:00+08',              215.0)
  ) t(ts, kwh)
)
SELECT
  yunbao.delta(yunbao.rollup(st, 'error', 'skip'))        AS peak_skip_kwh,
  yunbao.skipped_gaps(yunbao.rollup(st, 'error', 'skip')) AS skipped_gaps,
  yunbao.delta(yunbao.rollup(st, 'error', 'bridge'))      AS wrong_bridge_kwh,
  round((yunbao.delta(yunbao.rollup(st, 'error', 'bridge'))
       / yunbao.delta(yunbao.rollup(st, 'error', 'skip')))::numeric, 2) AS inflation_ratio
FROM daily_slots;
```

實測輸出：

| peak_skip_kwh | skipped_gaps | wrong_bridge_kwh | inflation_ratio |
| ---: | ---: | ---: | ---: |
| 25 | 1 | 115 | 4.60 |

`skip` 模式精準保留 **25 度** 並回報 `skipped_gaps = 1`；而無腦跨接的 `bridge` 竟然算出 **115 度（暴膨 4.60 倍）**——這在真實的時間電價系統裡是會直接出帳單事故的經典地雷。

---

### 陷阱三：師傅現場換新錶，空窗 15 分鐘不能硬猜

早上 10:15 舊錶讀數 `5004`，10:30 換上新錶從 `0` 起算。只要在資料裡帶上設備世代號 `meter_epoch`（舊錶 `1`、新錶 `2`），雲豹就能明確區分「電表歸零重啟」與「換了一顆新電表」：

```sql
WITH meter_swap(ts, kwh, meter_epoch) AS (
  VALUES
    ('2026-12-17 10:00+08'::timestamptz, 5000.0::float8, 1::bigint),
    ('2026-12-17 10:15+08',              5004.0,         1),
    ('2026-12-17 10:30+08',                 0.0,         2),
    ('2026-12-17 10:45+08',                 5.0,         2),
    ('2026-12-17 11:00+08',                11.0,         2)
),
cs AS (
  SELECT yunbao.counter_series_agg(ts, kwh, 'reset', meter_epoch) AS st
  FROM meter_swap
)
SELECT to_char(b.bucket_start, 'HH24:MI') || '-' || to_char(b.bucket_end, 'HH24:MI') AS slot,
       b.usage AS kwh, b.unknown_seconds, b.status
FROM cs,
LATERAL yunbao.bucket_usage(cs.st, '2026-12-17 10:00+08', '2026-12-17 11:00+08', '30 minutes') b;
```

實測輸出：

| slot | kwh | unknown_seconds | status |
| --- | ---: | ---: | --- |
| 10:00-10:30 | 4 | 900 | epoch_change |
| 10:30-11:00 | 11 | 0 | ok |

`10:00–10:30` 這一桶只計入確定發生的 `5004 - 5000 = 4` 度，並把 `10:15–10:30` 換錶空窗誠實記成 `unknown_seconds = 900`、`status = 'epoch_change'`，讓帳務人員一眼知道哪半小時需要人工核對舊錶拆錶抄表單。

---

### 陷阱四：斷線 45 分鐘，月結總帳 vs 需量審查的不同答案

`13:15` 讀數 `302`，接著斷線 45 分鐘，`14:00` 恢復回報 `308`（這 45 分鐘合計用了 6 度）。同一份資料，用 `on_gap => 'interpolate'` 與 `on_gap => 'null'` 一次並排比對：

```sql
WITH gap_data(ts, kwh) AS (
  VALUES
    ('2026-12-17 13:00+08'::timestamptz, 300.0::float8),
    ('2026-12-17 13:15+08',              302.0),
    ('2026-12-17 14:00+08',              308.0)
),
cs AS (
  SELECT yunbao.counter_series_agg(ts, kwh, 'reset') AS st FROM gap_data
)
SELECT to_char(i.bucket_start, 'HH24:MI') || '-' || to_char(i.bucket_end, 'HH24:MI') AS slot,
       i.usage AS interp_kwh, i.status AS interp_status,
       n.usage AS null_kwh,   n.status AS null_status
FROM cs,
     LATERAL yunbao.bucket_usage(cs.st, '2026-12-17 13:00+08', '2026-12-17 14:00+08', '15 minutes', '20 minutes', 'interpolate') i
JOIN LATERAL yunbao.bucket_usage(cs.st, '2026-12-17 13:00+08', '2026-12-17 14:00+08', '15 minutes', '20 minutes', 'null') n
  ON i.bucket_start = n.bucket_start
ORDER BY i.bucket_start;
```

實測輸出：

| slot | interp_kwh | interp_status | null_kwh | null_status |
| --- | ---: | --- | ---: | --- |
| 13:00-13:15 | 2 | ok | 2 | ok |
| 13:15-13:30 | 2 | gap | *(NULL)* | gap |
| 13:30-13:45 | 2 | gap | *(NULL)* | gap |
| 13:45-14:00 | 2 | gap | *(NULL)* | gap |

兩種需求不再互相打架：
- **月結總度數報表**用 `interpolate`：四桶合計 `2+2+2+2 = 8` 度，與電表總增量完全守恆，同時仍保留 `status = 'gap'` 提醒曾斷線。
- **15 分鐘最高需量審查**用 `null`（或直接查 `yunbao.bucket_demand(..., on_gap => 'null')`）：斷線三桶誠實留空，不會把未知的瞬間尖峰平攤稀釋掉。

## 小結與下一篇預告

「累積度數後減前」看起來只需要一行減法，但在真實電表與感測器資料裡，**時間抖動、非相鄰彙總、設備世代、缺資料語意**才是決定報表能不能上線的關鍵。雲豹把這四個物理規則直接做進 PostgreSQL 19 聚合狀態裡，SQL 反而變得更短、更誠實。

下一篇我們來看 PostgreSQL 社群最常被問到的痛點之一：**PostgreSQL 沒有原生 `ASOF JOIN`，不規則取樣要怎麼對齊時間點、做線性插值，還兼顧斷訊保護？**

---

*驗證環境：Rocky Linux 10.3（x86_64）、PostgreSQL 19.0、yunbao v0.4.0（[GitHub Repository](https://github.com/bunko666-cloud/yunbao)）。*
