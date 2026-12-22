---
title: "帝雉 dizhi 0.2.0 與台灣藍鵲 lanque 0.2.0：補上 IRR、XIRR、MIRR 與 RFC 5545 RRULE 週期展開"
date: 2026-12-22T15:55:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "帝雉", "dizhi", "台灣藍鵲", "lanque", "IRR", "XIRR", "MIRR", "RRULE"]
categories: ["台灣野生動物系列"]
description: "深化既有成員：帝雉 dizhi 0.2.0 新增 dizhi_irr、dizhi_xirr、dizhi_mirr；台灣藍鵲 lanque 0.2.0 新增 lanque_rrule_expand。兩者都在 PostgreSQL 19 實測，並保留原本函式。"
---

這次不是新增第 33 隻動物，而是深化兩個既有成員。早上盤點留下的兩項缺口，先前檢查過確實還沒做：帝雉 `dizhi` 停在 0.1.0，只有 NPV 與 CAGR；台灣藍鵲 `lanque` 最新是 0.1.2，後來兩次升級只修正 NULL 與無限日期。

台灣野生動物系列的核心仍是函數式純函式：讓運算直接在 PostgreSQL 記憶體裡貼近資料執行，而不是把資料序列化搬出去算完再搬回來。

## 帝雉 dizhi 0.2.0

新增 3 支 `IMMUTABLE STRICT PARALLEL SAFE` 函式，公開函式由 16 支變成 19 支。

| 函式 | 用途 |
| :--- | :--- |
| `dizhi_irr(cashflows numeric[], guess numeric DEFAULT 0.1)` | 等距期數內部報酬率 |
| `dizhi_xirr(cashflows numeric[], dates date[], guess numeric DEFAULT 0.1)` | 不規則日期內部報酬率，實際天數 / 365 |
| `dizhi_mirr(cashflows numeric[], finance_rate numeric, reinvest_rate numeric)` | 修正內部報酬率 |

PG 19.0 實測：

```sql
SELECT dizhi_irr(ARRAY[-100, 39, 59, 55, 20]::numeric[]);
-- 0.28094842

SELECT dizhi_xirr(
  ARRAY[-10000, 2750, 4250, 3250, 2750]::numeric[],
  ARRAY['2008-01-01','2008-03-01','2008-10-30','2009-02-15','2009-04-01']::date[]
);
-- 0.37336253

SELECT dizhi_mirr(
  ARRAY[-120000, 39000, 30000, 21000, 37000, 46000]::numeric[],
  0.10, 0.12
);
-- 0.12609413
```

這三個結果與同一組現金流的獨立牛頓法計算一致。現金流若沒有同時包含正值與負值，或 XIRR 的日期個數對不上，會回傳 SQLSTATE `22023`。結果保留小數 8 位。

從 0.1.0 升級已在 PG 19 實測：先安裝 0.2.0 函式庫，再執行 `ALTER EXTENSION dizhi UPDATE TO '0.2.0';`。升級後原本的 `dizhi_npv` 仍回傳 `39.197459`。

- [bunko666-cloud/dizhi v0.2.0](https://github.com/bunko666-cloud/dizhi/releases/tag/v0.2.0)

## 台灣藍鵲 lanque 0.2.0

新增 `lanque_rrule_expand(dtstart date, rrule text, window_end date DEFAULT NULL, max_results integer DEFAULT 1000)`，公開函式由 17 支變成 18 支。

支援 `FREQ` 為 `DAILY`、`WEEKLY`、`MONTHLY`、`YEARLY`，以及 `INTERVAL`、`COUNT`、`UNTIL`、`BYDAY`、`BYMONTHDAY`、`BYMONTH`、`WKST`。規則若沒有 `COUNT` 也沒有 `UNTIL`，必須傳入 `window_end`，避免無限展開。

```sql
SELECT lanque_rrule_expand(DATE '2026-01-05', 'FREQ=WEEKLY;BYDAY=MO,WE;COUNT=4');
-- {2026-01-05,2026-01-07,2026-01-12,2026-01-14}

SELECT lanque_rrule_expand(DATE '2026-01-31', 'FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3');
-- {2026-01-31,2026-02-28,2026-03-31}

SELECT lanque_rrule_expand(DATE '2026-01-01', 'FREQ=MONTHLY;BYDAY=-1FR;COUNT=3');
-- {2026-01-30,2026-02-27,2026-03-27}
```

不合法規則回傳 SQLSTATE `22023`。`dtstart` 為 NULL 時回傳 SQLSTATE `22004`，與 0.1.2 的 NULL 規則一致。這支函式是 `IMMUTABLE PARALLEL SAFE`，不是 `STRICT`，因為 `window_end` 允許 NULL，表示沒有額外視窗。

- [bunko666-cloud/lanque v0.2.0](https://github.com/bunko666-cloud/lanque/releases/tag/v0.2.0)

## 可攜版

可攜版已同步到 0.2.0。`dizhi_portable` 0.2.0 加上 `dizhi_irr`、`dizhi_xirr`、`dizhi_mirr`，公開函式 19 支。`lanque_portable` 0.2.0 加上 `lanque_rrule_expand`，公開函式 18 支。PG 19 上與 Rust 版對過：IRR 為 `0.28094842`，XIRR 為 `0.37336253`，MIRR 為 `0.12609413`，RRULE 的日期展開案例一致。兩邊的 PostgreSQL 14–19 CI 都已通過。Rust 版的 `ldd` 檢查沒有 OpenSSL。

- [bunko666-cloud/dizhi_portable v0.2.0](https://github.com/bunko666-cloud/dizhi_portable/releases/tag/v0.2.0)
- [bunko666-cloud/lanque_portable v0.2.0](https://github.com/bunko666-cloud/lanque_portable/releases/tag/v0.2.0)

系列仍是 32 隻擴充。函式數由 716 支增加 4 支，成為 720 支。
