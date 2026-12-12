---
title: "零主機費做台灣 3D 互動地圖：靜態 GeoJSON＋Astro vs PostGIS＋Martin 動態圖磚實戰取捨"
date: 2026-12-12T10:30:00+08:00
draft: false
description: "整站 11 個檔、5,257,535 bytes（約 5.0 MiB），沒有伺服器、沒有資料庫，也能在 GitHub Pages 上跑 3D 互動地圖。拆解靜態 GeoJSON＋Astro 的三段架構、實際檔案大小，以及它和 PostGIS＋Martin 動態向量圖磚各自適合的場景。"
tags: ["Astro", "MapLibre", "GeoJSON", "PostGIS", "Martin", "向量圖磚", "GitHub Pages", "3D地圖", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：做出下面這種 3D 互動地圖，**不需要租主機，也不需要讓資料庫對外開放**。整站只有 11 個檔案、合計 **5,257,535 bytes（約 5.0 MiB）**，直接放在 GitHub Pages 上就能跑。

{{< cta href="https://bunko666-cloud.github.io/twgeo-demo/" label="打開 3D 互動展示站（GitHub Pages）" note="雙北 1,512 村里 3D 柱狀、pgRouting 步行等時圈、信義區 7,173 棟 OSM 3D 建物，三個場景都能直接操作。" >}}

這個站是[延伸實戰 04](https://github.com/bunko666-cloud/twgeo-demo)的成果：Astro 5.18.2＋MapLibre GL JS 5.24.1，MapLibre 直接打包進本站的 JS，不從 CDN 載入、不用商業地圖 API；底圖用免費的內政部國土測繪中心 NLSC WMTS，底圖抓不到時改顯示底色，資料圖層照常運作。

[第一篇](/posts/twgeo-3d-self-hosted-gis/)講的是自架的 PostGIS＋Martin 服務，[第二篇](/posts/qgis-postgis-martin-workflow/)講的是 QGIS 桌面端。這篇回答一個很實際的問題：**同樣的資料，什麼時候做成靜態檔就夠，什麼時候一定要動態圖磚？** 以下數字都是 2026-12-12 實際建置、實際量出來的。

## 架構：三段分工

```text
PostGIS / pgRouting 離線預計算（門牌・設施・路網・OSM 建物）
        │ 匯出靜態 GeoJSON / JSON
        ▼
GitHub Pages CDN（HTML + 打包後的 MapLibre JS + 資料檔）
        │ 開頁時一次載入
        ▼
使用者瀏覽器：MapLibre GL JS（WebGL / GPU）
        ▲
        ┊ 免費底圖圖磚
NLSC WMTS
```

1. **重的運算在離線階段做完。** 門牌落在哪個村里、村里代表點到最近診所／醫院的 KNN 距離、pgRouting 的步行等時圈與最短路徑、OSM 建物高度推算，全部在 PostgreSQL 17＋PostGIS 3.5.2＋pgRouting 3.7.3 裡算好。線上只送「算完的結果」。
2. **GitHub Pages 只送靜態檔。** Astro 建置出純 HTML＋CSS＋JS，連同資料檔一起放上 GitHub Pages。沒有後端、沒有資料庫連線，所以也不存在 SQL Injection 的入口。
3. **互動在使用者的瀏覽器裡跑。** 資料載進瀏覽器後，切換 2D／3D、換指標、選行政區、點村里或建物看彈窗，都是 MapLibre 在本地用 WebGL 重畫，不必再回伺服器查詢。除了 NLSC 底圖圖磚，互動本身不需要額外的網路往返。

另外一個小細節：地圖上的文字標籤（地標、TSP 站序）用 HTML Marker，不用 symbol 圖層，所以**不需要外部字型（glyphs）伺服器**。

## 實際檔案大小

| 項目 | 大小（bytes） | 內容 |
|---|---:|---|
| `dist/` 合計（11 個檔） | **5,257,535**（約 5.0 MiB） | 整站 |
| JS bundle（含 maplibre-gl） | 1,071,706 | Vite 回報 gzip 後 291.63 kB |
| CSS（2 檔） | 69,918＋4,207 | — |
| `index.html`／`favicon.svg` | 4,704／183 | — |
| 資料（3 GeoJSON＋3 JSON） | 4,106,817（約 3.92 MiB） | 見下表 |

| 資料檔 | 大小（bytes） | 內容 |
|---|---:|---|
| `villages_service_gap.geojson` | 1,636,822 | 雙北 1,512 村里：門牌數、設施數、最近超商／診所／醫院距離、服務缺口分數。來自延伸實戰 03 的預聚合結果；雙北 733,848 筆門牌中，落在村里內的 733,718 筆與 26,352 筆有座標設施都已彙總到村里層級 |
| `xinyi_buildings_3d.geojson` | 2,374,648 | 信義區 7,173 棟 OSM 建物，含高度、樓層、高度來源；最高為臺北 101（508 m） |
| `pgrouting_layers.geojson` | 66,700 | 25 個圖徵：臺北 101／頂溪站的步行 5／10 分鐘等時圈與 500 m 直線圓、5 條最短路徑、10 家 7-ELEVEN 派工 TSP 路線與 10 站、3 個地標 |
| `districts.json` | 19,960 | 41 個行政區摘要 |
| `top20_underserved.json` | 8,122 | 服務缺口前 20 名村里（目前網站未使用，保留給下一版） |
| `pgrouting_stats.json` | 565 | 各範圍的門牌數與面積、TSP 數字 |

![場景 1：雙北 1,512 村里「服務缺口分數」3D 柱狀，柱高與顏色都依指標分級](/images/posts/static-3d-map-vs-postgis-martin/scene1-3d-service-gap.webp "場景 1：雙北 1,512 村里服務缺口分數 3D 柱狀")

場景 1 可以在 4 個指標之間切換（缺口分數、門牌數、最近醫院、最近診所），也可以跳到 41 個行政區的任一個；左下的 KPI 卡會跟著目前的行政區即時重算。

![場景 3：信義區 7,173 棟 OSM 3D 建物，點臺北 101 顯示高度 508.0 m、101 層、高度來源](/images/posts/static-3d-map-vs-postgis-martin/scene3-xinyi-3d-buildings.webp "場景 3：信義區 OSM 3D 建物與臺北 101 彈窗")

場景 3 依建物高度上色，點任一棟建物會顯示高度、樓層、高度來源與 OSM way 編號。已知限制：只含 OSM 封閉 way（multipolygon relation 未納入），4,874 棟沒有高度或樓層標籤，以預設 3.5 m 顯示。

## 為什麼能縮到 2 MB 以內：先聚合，再瘦身

`villages_service_gap.geojson` 只有 1,636,822 bytes，背後是 73 萬筆門牌與 2 萬多筆設施。做法是延伸實戰 03 的三個步驟：

1. **先聚合到村里層級。** 門牌與設施逐筆畫出來，瀏覽器吃不消，讀的人也看不出重點。先在 PostGIS 算成「每村里一列」，1,512 列就夠畫出雙北的分布。
2. **重運算只做一次，存成實體化視圖。** `bi.mv_village_service_gap` 把空間 JOIN 與 KNN 的結果先存起來。實測伺服器端牆鐘時間：即時空間 JOIN＋KNN 3 次的中位數 **1,042.6 ms**，查 MV 20 次的中位數 **0.0595 ms**。誠實補一句：這是伺服器內的量測，不含傳輸；從 Python 客戶端把整張 MV（1,512 列，含 GeoJSON 字串）抓下來約 **7.5 ms**。體感上是毫秒級對秒級，差距仍然很大。
3. **簡化幾何、限制座標精度。** 匯出時用 `ST_SimplifyPreserveTopology(v.geom, 15)` 以 15 公尺容差簡化村里邊界，再以 `ST_AsGeoJSON(..., 6)` 保留 6 位小數，同時只保留網站要用的欄位。簡化後的幾何只適合視覺化，不要拿來算面積或做精確的空間判斷。

## 取捨：靜態預計算 vs 動態向量圖磚

| 面向 | 靜態預計算（Astro＋GeoJSON） | 動態向量圖磚（PostGIS＋Martin） |
|---|---|---|
| 資料量 | 資料要能整批載進瀏覽器；本站資料合計約 3.92 MiB | 依畫面範圍只送需要的圖磚；可承載全臺 568 萬筆門牌這類規模 |
| 更新頻率 | 資料更新後要重新匯出、建置、部署 | 資料庫更新後，圖磚依設定即時產生或走快取 |
| 互動方式 | 預先算好的場景：切換指標、選區、彈窗，都在瀏覽器本地完成 | 可依縮放層級與範圍動態取資料；可搭配只讀 API 做即時查詢 |
| 託管成本 | GitHub Pages 靜態託管，不需要主機與資料庫 | 需要持續運行的資料庫與圖磚伺服器 |
| 資安暴露面 | 沒有後端與資料庫連線，沒有 SQL Injection 入口 | 有服務在線上，需要只讀角色、權限設計與防注入（階段四、六的內容） |
| 適合場景 | 公開展示、招生與作品 Demo、定期更新的報告、教學範例 | 百萬級以上資料、需要即時或任意條件查詢、內部或企業系統 |

兩邊的實測數字可以對照著看：

- **Martin 2.1.0**：預設 256 MB 圖磚快取（設定檔裡的 `cache_size_mb: 64` 在 2.1.0 被忽略，以啟動日誌為準），50 次壓測平均 **0.20 ms**（**4,901 req/s**），比無快取的 Python 快 **78.7 倍**。
- **階段七 3D 建物圖磚 `bldg3d`**：信義區 z15 單張 **47,802 B／16.49 ms**；z12 若照樣畫建物，單張 **1.75 MB／357 ms**，所以建物圖層設 **minzoom 14**。這就是動態圖磚的思路：低縮放不送細節，高縮放才送。

一句話：**資料能壓進幾 MB、更新不頻繁、只給人看預先設計好的場景，就用靜態；資料大到塞不進瀏覽器、要即時查詢或要權限控管，就用 PostGIS＋Martin。** 兩條路不是二選一，同一份 PostGIS 資料可以同時匯出靜態檔做公開展示，再用 Martin 服務內部系統。

## 資料與授權

- 村里界、門牌、官方設施（含衍生的服務缺口分數）：政府資料開放授權條款第 1 版（OGDL-TW-1.0）。
- 道路網、等時圈與路徑（衍生）、建物輪廓與高度：© OpenStreetMap contributors，ODbL 1.0。
- 底圖：內政部國土測繪中心 NLSC 通用版電子地圖 WMTS（線上顯示）。

這套流程——從 PostGIS 清理、聚合、匯出，到 MapLibre 2D／3D 前端與 Martin 部署——就是[一對一實戰課](/courses/)七階段的主線。自建服務的全貌見[第一篇](/posts/twgeo-3d-self-hosted-gis/)，桌面端出圖見[第二篇](/posts/qgis-postgis-martin-workflow/)。

{{< cta href="/courses/" label="看一對一實戰課：七階段 42 單元" note="從資料匯入清理、PostGIS 空間查詢、效能調校，到 MapLibre 3D 與 Martin 上線部署。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

想判斷你的資料適合做成靜態展示站，還是需要 PostGIS＋Martin 動態服務，可以先約 15 分鐘免費課前確認。

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
