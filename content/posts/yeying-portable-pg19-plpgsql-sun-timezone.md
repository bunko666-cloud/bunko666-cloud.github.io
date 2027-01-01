---
title: "台灣夜鷹可攜版 yeying_portable 0.1.0：純 SQL 與 PL/pgSQL 算日出日沒與時區，代管 PostgreSQL 也能用"
date: 2027-01-01T17:48:00+08:00
draft: false
tags: ["PostgreSQL 19", "PL/pgSQL", "SQL", "日出日沒", "時區", "台灣夜鷹", "yeying", "yeying_portable", "可攜版", "台灣野生動物擴充系列"]
categories: ["台灣野生動物系列"]
cover:
  image: "/images/yeying/yeying-hero.jpg"
  alt: "台灣夜鷹可攜版 yeying_portable：純 SQL 與 PL/pgSQL 的日出日沒與時區判斷"
description: "台灣野生動物系列第 38 號台灣夜鷹的可攜版 yeying_portable 0.1.0，用純 SQL 與 PL/pgSQL 計算日出、日沒、日長、曙暮光，並由經緯度判斷時區。不用 C 擴充、不用 PostGIS，一般角色即可安裝。與 C 版比對，時區 0 不一致，日出日沒最大差約 1 微秒。"
---

台灣夜鷹可攜版（`yeying_portable`）0.1.0 發布了。它用純 SQL 與 PL/pgSQL 計算日出、日沒、太陽正午、日長與曙暮光，也能由經緯度判斷所在時區，並把日出日沒換算成當地時間。台灣夜鷹是台灣野生動物 PostgreSQL 擴充系列第 38 號。C 版台灣夜鷹 `yeying` 仍在開發中，這次先發布可攜版，C 版之後再發布。

![台灣夜鷹 yeying Logo](/images/yeying/yeying-logo.png)

![台灣夜鷹可攜版 yeying_portable Hero](/images/yeying/yeying-hero.jpg)

## 為什麼先做可攜版

代管 PostgreSQL 通常不允許安裝自己編譯的 C 擴充，也不一定提供 PostGIS。日出日沒的計算只是天文公式，時區判斷則是查邊界資料，兩者都可以用 SQL 與 PL/pgSQL 寫出來。可攜版把 C 版的算法搬過來，函式名稱、參數與回傳語意保持相同，物件放在 schema `yeying_p`。

安裝不需要超級使用者，只要一個能在資料庫裡建立 schema 的一般角色。

- 太陽計算：NOAA／Meeus 公式，迭代方式與 C 版相同。
- 時區判斷：由 C 版的 0.25 度網格索引匯出。整格同一時區的格子直接查表；格內有邊界的格子，保存該格內依時區分組、裁切到格子的邊，用與 C 版相同的規則判斷。

## 安裝

SQL 檔加資料檔：

```sh
tar xzf yeying-portable-0.1.0.tar.gz
cd yeying-portable-0.1.0
xz -dk data/yeying_p_edge.tsv.xz
psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying_portable--0.1.0.sql
```

或者使用資料已內嵌的單一 SQL 檔：

```sh
psql -d 資料庫 -v ON_ERROR_STOP=1 -f yeying-portable-0.1.0-standalone.sql
```

GitHub Actions 在 PostgreSQL 17、18、19 上，都以非超級使用者 `yeying_user` 安裝這兩種形式，並比對驗證測試的輸出。

## 臺北 2027-01-01

以下是在 PostgreSQL 19.0 以一般角色安裝後實際執行的結果：

```sql
SELECT (yeying_p.yeying_local_sun(25.0375, 121.5637, DATE '2027-01-01')).*;
```

```
-[ RECORD 1 ]----+-----------------------------------
tz               | Asia/Taipei
utc_offset       | +08
sunrise          | 2027-01-01 06:38:41.927969+08
solar_noon       | 2027-01-01 11:57:02.268923+08
sunset           | 2027-01-01 17:15:27.305654+08
day_length       | 10:36:45.377685
status           | normal
sunrise_local    | 2027-01-01 06:38:42+08 Asia/Taipei
solar_noon_local | 2027-01-01 11:57:02+08 Asia/Taipei
sunset_local     | 2027-01-01 17:15:27+08 Asia/Taipei
```

`yeying_local_sun` 先判斷座標所在時區，再輸出當地時間、UTC 時差與時區名稱。

## 主要函式

| 函式 | 說明 |
|---|---|
| `yeying_sun` | 日出、太陽正午、日沒、日長與狀態 |
| `yeying_sunrise`、`yeying_sunset` | 日出、日沒時刻 |
| `yeying_solar_noon`、`yeying_day_length` | 太陽正午、日長 |
| `yeying_sun_status` | `normal`、`polar_day`、`polar_night` 等狀態 |
| `yeying_sun_in_zone` | 以指定時區計算的日出日沒 |
| `yeying_timezone`、`yeying_timezones`、`yeying_timezone_detail` | 經緯度判斷時區、全部候選、判斷來源 |
| `yeying_local_sun` | 當地時間的日出日沒 |

`kind` 參數可選 `official`（預設）、`civil`、`nautical`、`astronomical`，用來計算不同的曙暮光。

## 與 C 版比對

在 Rocky2 的 PostgreSQL 19.0 上，可攜版與 C 版 `yeying` 0.1.0 使用同一份 timezone-boundary-builder 2026f 邊界資料與 0.25 度網格，逐筆比對：

| 比對 | 樣本 | 結果 |
|---|---|---|
| 時區 | 39 個時區案例 | 不一致 0 |
| 時區 | 100,000 筆臺灣門牌座標 | 不一致 0 |
| 時區 | 20,000 筆全球隨機點 | 不一致 0 |
| 時區 | 16 筆極區與邊界點 | 不一致 0 |
| 日出日沒 | 2,401,100 筆（120,055 點 × 5 個日期 × 4 種天頂角） | 狀態不一致 0，最大差 0.000001192 秒 |

39 個時區案例涵蓋臺灣、金門、馬祖、香港、澳門、加德滿都、查塔姆群島、美國不實施夏令時間的地區、換日線兩側、海上與爭議地區，對照預期名稱 39/39 符合。

## 速度

Rocky2、PostgreSQL 19.0、單一連線、10,000 筆：

| 項目 | C 版 | 可攜版 |
|---|---|---|
| `yeying_timezone` | 0.518 ms | 154.752 ms |
| `yeying_sun` | 20.936 ms | 509.166 ms |
| `yeying_local_sun` | 258.793 ms | 999.678 ms |

大量資料方面，Rocky2 以 4 個連線對 10,531,972 筆臺灣門牌座標計算 `yeying_local_sun`：只計算不寫入，17:10:03 到 17:14:41，共 278 秒，每秒約 37,885 筆；計算並寫入結果表，17:19:55 到 17:24:32，共 277 秒，每秒約 38,022 筆，產生約 2.5 GB WAL。結果表 10,531,972 筆，含索引 1,945 MB。讀取結果表彙總只需 3 秒。

所以用法是：

- 代管 PostgreSQL 不能安裝 C 擴充時，用可攜版。
- 一般查詢與數十萬筆以內的批次，可攜版足夠。
- 數千萬筆的大量批次，或高頻率的逐筆線上查詢，適合用 C 版。

## 臺北 2027 年全年日出日沒

下面兩張圖是 C 版台灣夜鷹算出的臺北 2027 年全年日出、日沒與日長，由八色鳥在 PostgreSQL 內繪製，字型為 Sarasa Mono TC。可攜版與 C 版的日出日沒最大差約 1 微秒，畫出來的曲線相同。

![臺北 2027 全年日出與日沒](/images/yeying/taipei-2027-sunrise-sunset.png)

![臺北 2027 全年日長](/images/yeying/taipei-2027-day-length.png)

從圖上可以看到，日出最早不在夏至，而是在 6 月上旬；日長則在夏至最長、冬至前後最短。

## 資料來源與授權

程式碼採 MIT License。

時區邊界資料來自 timezone-boundary-builder 2026f（https://github.com/evansiroky/timezone-boundary-builder ），授權為 ODbL 1.0；資料源自 OpenStreetMap，© OpenStreetMap contributors，ODbL。repo 的 `data/NOTICE` 有完整的歸屬聲明與修改說明，安裝後也可以查 `yeying_p.yeying_tz_meta`。

## 下載

- 原始碼：[github.com/bunko666-cloud/yeying_portable](https://github.com/bunko666-cloud/yeying_portable)
- 發行版：[yeying_portable v0.1.0](https://github.com/bunko666-cloud/yeying_portable/releases/tag/v0.1.0)
