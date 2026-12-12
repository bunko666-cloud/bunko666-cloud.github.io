---
title: "不寫前端也能看懂百萬級空間資料：QGIS 3.40 直連 PostGIS＋Martin 向量圖磚實戰"
date: 2026-12-12T09:14:00+08:00
draft: false
description: "QGIS 3.40.6 實測：用只讀帳號直連 PostGIS、直掛 Martin 向量圖磚與 NLSC 底圖，輸出 300 dpi A4 報告圖。開 3 個圖層 0.113 s，只讀角色兩道牆擋住寫入。"
tags: ["QGIS", "PostGIS", "Martin", "向量圖磚", "空間資料", "一對一教學"]
ShowToc: true
TocOpen: false
---

網頁地圖（MapLibre）適合給外部與一般同仁看；但分析師、顧問、講師常常需要另一種工具：**不寫一行前端程式**，就把資料庫裡的空間資料拉到桌面上疊圖、分色、除錯，最後輸出印刷級的報告圖。QGIS 就是補上這塊拼圖的桌面 GIS，而且原生把 PostGIS 當一等公民。

這篇記錄 2026-12-12 在雙北 twgeo 資料上的實測：**QGIS 3.40.6 直連 PostGIS（只讀帳號）＋直掛 Martin 向量圖磚＋NLSC WMTS 底圖**，最後用 Print Layout 輸出 300 dpi A4 報告圖。所有數字都是實際跑出來的。

實測環境：QGIS 3.40.6（headless 用 `xvfb-run`）、PostgreSQL 17.12＋PostGIS 3.5.2、Martin 2.1.0。資料為雙北 1,512 個村里、733,848 筆門牌統計與 26,352 筆有座標設施，授權為 OGDL-TW-1.0。

## 三種角色，共用同一套資料庫

| 角色 | 給誰 | 做什麼 |
|---|---|---|
| PostGIS | 後端「唯一真相」 | 存資料、算統計（村里設施數、密度） |
| Martin（MVT） | 網頁 MapLibre、QGIS 都能吃 | 不開資料庫埠給一般人，也能看幾十萬筆資料 |
| QGIS | 分析師／顧問／講師 | 疊圖、分色、空間除錯、印刷級出圖（PNG／PDF）、存 `.qgz` 交付 |

## 實測一：只讀直連 PostGIS

用[階段四](/courses/)建好的只讀帳號 `twgeo_s4_api` 連進資料庫，不必匯出 Shapefile／GeoJSON。為了讓 QGIS 不必掃表猜型別，另外建一個村里統計 view，把幾何欄位轉成**有型別的** `geometry(MultiPolygon, 3826)`（本單元唯一新增的物件，不動原表）。

| 圖層 | 筆數 | 實際迭代耗時 | CRS |
|---|---|---|---|
| `public.lab_village_stats`（村里設施密度） | 1,512 | 0.045 s | EPSG:3826 |
| `public.lab_facility`（設施點位，URI 指定 srid=4326） | 26,352 | 0.035 s | EPSG:4326 |
| `public.lab_facility`（讓 QGIS 自行偵測） | 26,352 | 0.033 s | EPSG:4326 |

**開 3 個圖層共 0.113 s。**

### 只讀防呆：兩道牆都實測擋住寫入

1. **QGIS 端**：provider 偵測到沒有 UPDATE 權限，`startEditing() = False`，`commitChanges()` 回 `ERROR: layer not editable`。
2. **PostgreSQL 端**：繞過 QGIS 直接送 SQL，`UPDATE` 回 `cannot execute UPDATE in a read-only transaction`，`CREATE TABLE` 也一樣被擋。角色層級設了 `default_transaction_read_only = on`，就算哪天誤給了 UPDATE 權限，桌面使用者也改不到資料。

測完 `lab_facility` 仍是 26,352 筆。

## 實測二：直掛 Martin 向量圖磚＋NLSC WMTS 底圖

QGIS 3.14 以上原生吃向量圖磚。直接指向 Martin 的 URL：

```python
d = QgsDataSourceUri(); d.setParam("type", "xyz")
d.setParam("url", "http://127.0.0.1:3067/tile_villages/{z}/{x}/{y}")
d.setParam("zmin", "9"); d.setParam("zmax", "18")
lyr = QgsVectorTileLayer(bytes(d.encodedUri()).decode(), "Martin tile_villages")
```

- 村里、設施兩個 MVT 圖層 `isValid() = True`；畫信義區 1200×840 **0.057 s**、無錯誤。
- Martin `/_/metrics` 的圖磚請求計數 **增加 12 次**，確認 QGIS 實際向 Martin 抓了 12 張 MVT。
- NLSC 通用版電子地圖用 WMTS（`https://wmts.nlsc.gov.tw/wmts`，圖層 `EMAP`）直接成功，開圖層 0.07 s；出圖時不透明度設 0.55，讓分色主題更突出。

小坑：QGIS 連線的 Min／Max zoom 要和 SQL 圖磚函式的 `WHERE z BETWEEN` 一致（村里 9–18、設施 10–18），否則某些縮放級會空白。

## 實測三：分色與 300 dpi 報告出圖

![雙北 1,512 村里設施密度熱區總覽（QGIS 3.40 直連 PostGIS，NLSC 底圖）](/images/qgis_twgeo_overview.png "雙北 1,512 村里設施密度熱區總覽")

村里依「每平方公里設施數」以 Quantile 分 7 級（0–6.5 到 173.6–500 處/km²）；設施點位以 7 組分類上色，顏色與階段五的圖例視圖相同。

![臺北 101／信義區：PostGIS 村里密度＋設施分類細節](/images/qgis_twgeo_xinyi_detail.png "臺北 101／信義區細節")

QGIS 實際計數：公車站 11,046、醫療院所 6,668、超商／超市 4,414、各級學校 2,361、政府機關 787、充電站 642、警消單位 434（合計 26,352）。

Print Layout 為 A4 橫式 300 dpi，含標題、圖例、比例尺、指北針，以及 OGDL-TW-1.0 與 NLSC 出處。

| 動作 | 冷（第一次，NLSC 圖磚未快取） | 熱（第二次） |
|---|---|---|
| 地圖渲染總覽 2400 px（村里＋WMTS） | 7.10 s | **0.34 s** |
| 地圖渲染信義區 2400 px（101＋設施＋村里＋WMTS） | 4.12 s | **0.36 s** |
| Layout → PNG 300 dpi（總覽／信義區） | 1.41 s／1.41 s | 1.42 s／1.40 s |
| Layout → PDF 兩頁 | 0.95 s | 0.90 s |

冷熱差距幾乎都在 NLSC 網路抓圖；PostGIS 讀取本身是毫秒級。

`.qgz` 專案檔內含 2 個 PostGIS 圖層、2 個 Martin MVT 圖層（預設關閉，可切換對照）、NLSC WMTS、臺北 101，以及 3 個版面（總覽、信義區、兩頁報告）。重新開啟實測 6 個圖層全部有效，可以直接當交付範本。

## 授權：商用也乾淨

- **QGIS** 是 GPLv2+ 自由軟體。拿它連自家 PostGIS 做分析、教學、出圖給客戶都免費；GPL 義務只在「修改 QGIS 程式並散布」時才觸發，用 QGIS 產出的地圖與 `.qgz` 不受 GPL 傳染。
- **資料**：村里界、門牌、設施來源為 OGDL-TW-1.0，出圖須標示出處；NLSC 通用版電子地圖只做線上即時顯示並標註「© 內政部國土測繪中心」，不批次下載、不在伺服器快取。

## 選修單元：QGIS 直連 PostGIS＋Martin 桌面視覺化與報告出圖

這個流程已整理成 twgeo 一對一實戰課的**選修單元**，附可重跑的 PyQGIS 腳本、view SQL、Martin 設定、實測 log、`.qgz` 專案與 300 dpi PNG／PDF 報告。七階段主線見 [一對一實戰課](/courses/)，自建 3D 地理服務的全貌見 [第一篇實戰文章](/posts/twgeo-3d-self-hosted-gis/)。

## 預約 15 分鐘免費課前確認 {#apply}

想知道 QGIS＋PostGIS 這條路線適不適合你的資料與工作，可以先約 15 分鐘免費課前確認。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
