---
title: "台灣長鬃山羊 Python 版 shanyang-python 0.1.0：不依賴 PostgreSQL 的門牌正規化、TWD97 座標轉換與輕量空間運算"
date: 2026-12-25T16:00:00+08:00
draft: false
categories: ["PostgreSQL 19 實戰"]
tags: ["shanyang", "台灣長鬃山羊", "shanyang-python", "Python", "台灣門牌", "TWD97", "WGS84", "Geohash", "空間運算", "台灣原生動物擴充系列"]
description: "台灣長鬃山羊同一組 16 支函式的 Python 語言版本 shanyang-python 0.1.0。給沒有 PostgreSQL 的程式直接 import，不連資料庫，也不呼叫擴充。不取代 Rust 擴充 shanyang，也不取代純 SQL 可攜版 shanyang_portable。360 組案例與 shanyang_portable 的回傳值一致。"
cover:
  image: "/images/shanyang-hero.png"
  alt: "台灣長鬃山羊 Python 版 shanyang-python：門牌正規化、TWD97 座標轉換與輕量空間運算"
---

![台灣長鬃山羊 shanyang Logo](/images/shanyang-logo.png)

台灣長鬃山羊原本有兩個 PostgreSQL 版本：Rust 擴充 [shanyang](https://github.com/bunko666-cloud/shanyang)，以及純 SQL / PL/pgSQL 可攜版 [shanyang_portable](https://github.com/bunko666-cloud/shanyang_portable)。這次另外做出同一組 16 支函式的 Python 語言版本 **[shanyang-python](https://github.com/bunko666-cloud/shanyang_python) 0.1.0**。

它不取代前面兩個版本。Rust 擴充和可攜版仍然負責在資料庫裡運算。Python 版是給沒有 PostgreSQL 的程式使用：直接 `import`，不連資料庫，也不呼叫擴充。只用 Python 標準庫，不需要 PostGIS、PROJ 或 GDAL。

## 安裝與使用

套件名稱是 `shanyang-python`，匯入名稱是 `shanyang`。

```bash
python3 -m pip install .
```

```python
import shanyang

print(shanyang.shanyang_normalize_tw_address("台北市忠孝東路4段216巷27弄1號3樓之2"))
# 臺北市忠孝東路四段216巷27弄1號3樓之2

print(shanyang.shanyang_tw_address_key("106台北市大安區復興南路一段390號2樓之1"))
# 臺北市|大安區|復興南路|1||||390||2|1|

print(shanyang.shanyang_wgs84_to_twd97(25.033964, 121.564468))
# {'x': 306962.3199, 'y': 2769658.2227}

print(shanyang.shanyang_geohash_encode(25.033964, 121.564468, 7))
# wsqqqm2
```

## 16 支函式

函式名稱與 PostgreSQL 版相同。任一必要參數是 `None` 時回傳 `None`，對應 SQL 函式的 `STRICT`。參數不合法時丟出 `shanyang.ParamError`。

### 門牌

| 函式 | 說明 |
|---|---|
| `shanyang_tw_cn_to_int(val)` | 中文數字、全形數字、地下樓層轉整數。`三百零五` 得到 `305`，`廿一` 得到 `21`，`B1` 得到 `-1` |
| `shanyang_tw_int_to_cn(val)` | 整數轉中文數字，範圍 `-99` 到 `99999`。`21` 得到 `二十一`，`-1` 得到 `地下一` |
| `shanyang_tw_city_normalize(val)` | 縣市正規化。`台北市` 得到 `臺北市`，`台北縣板橋市` 得到 `新北市板橋區` |
| `shanyang_parse_tw_address(addr)` | 拆成字典，鍵為 `zip`、`city`、`district`、`village`、`neighborhood`、`road`、`section`、`lane`、`alley`、`sub_alley`、`number`、`sub_number`、`floor`、`sub_floor`、`room`、`rest` |
| `shanyang_normalize_tw_address(addr)` | 門牌標準化字串 |
| `shanyang_tw_address_key(addr)` | 跨表比對用的門牌鍵 |

### 座標

| 函式 | 說明 |
|---|---|
| `shanyang_twd97_to_wgs84(x, y, zone=121)` | TWD97 轉 WGS84，回傳 `lat`、`lon`。`zone` 只能是 `121` 或 `119` |
| `shanyang_wgs84_to_twd97(lat, lon, zone=121)` | WGS84 轉 TWD97。台北 101 為 `x=306962.3199`、`y=2769658.2227` |
| `shanyang_tw_in_bounds(lat, lon)` | 經緯度是否在台灣本島與澎金馬、蘭嶼、綠島的合理範圍 |
| `shanyang_dms_to_dd(dms)` | 度分秒轉十進位度 |

### 輕量空間

| 函式 | 說明 |
|---|---|
| `shanyang_haversine_m(lat1, lon1, lat2, lon2)` | 球面距離，單位公尺 |
| `shanyang_bearing_deg(lat1, lon1, lat2, lon2)` | 初始方位角，正北為 0 度 |
| `shanyang_bbox_deg(lat, lon, radius_m)` | 指定半徑的經緯度外接矩形 |
| `shanyang_point_in_polygon(lat, lon, polygon)` | 點是否在多邊形內。`polygon` 是 `[lat, lon]` 組成的陣列 |
| `shanyang_geohash_encode(lat, lon, precision=7)` | Geohash 編碼，精度 1 到 12 |
| `shanyang_geohash_decode(hash)` | Geohash 解碼，回傳中心點與邊界 |

四捨五入沿用 Rust 的遠離零，不使用 Python 內建的 `round`，因為後者在剛好一半時取偶數。

## 與可攜版的比對

在 Rocky Linux 上，把 `shanyang_portable` 載入暫時資料庫，用 360 組案例比對 Python 版。回傳值全部一致，該報錯的案例也都一樣報錯。有 10 處錯誤訊息的引號或數字寫法不同，不影響結果。比對用的暫時資料庫已經刪除。

套件內的單元測試 4 項通過。安裝後從套件目錄以外匯入，版本為 `0.1.0`。

## 相關連結

- Python 版：[github.com/bunko666-cloud/shanyang_python](https://github.com/bunko666-cloud/shanyang_python)（Release [v0.1.0](https://github.com/bunko666-cloud/shanyang_python/releases/tag/v0.1.0)）
- Rust 原生版：[github.com/bunko666-cloud/shanyang](https://github.com/bunko666-cloud/shanyang)（Release [v0.1.0](https://github.com/bunko666-cloud/shanyang/releases/tag/v0.1.0)）
- 純 SQL / PL/pgSQL 可攜版：[github.com/bunko666-cloud/shanyang_portable](https://github.com/bunko666-cloud/shanyang_portable)（Release [v0.1.0](https://github.com/bunko666-cloud/shanyang_portable/releases/tag/v0.1.0)）
- 原本的專文：[台灣長鬃山羊 shanyang 與可攜版 shanyang_portable 0.1.0](/posts/shanyang-pg19-tw-address-twd97-spatial-portable/)
- 配套小說：[第九部：合歡線上的兩張地圖](/novel/shanyang-mountain-dispatch/)
- 作品總覽：[開源與作品](/projects/)
