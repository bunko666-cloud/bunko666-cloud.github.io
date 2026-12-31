---
title: "綠繡眼 lvxiuyan 0.1.0：純 plpgsql 的文字圖，讓代管 PostgreSQL 也能畫"
date: 2026-12-31T15:44:00+08:00
draft: false
tags: ["PostgreSQL 19", "plpgsql", "SQL", "文字圖", "綠繡眼", "lvxiuyan", "台灣欒樹", "textchart", "RDS", "Cloud SQL"]
categories: ["台灣野生動物系列"]
cover:
  image: "/images/lvxiuyan/lvxiuyan-hero.jpg"
  alt: "綠繡眼 lvxiuyan：純 plpgsql 文字圖"
description: "台灣野生動物系列第 36 號綠繡眼（lvxiuyan 0.1.0），用純 SQL/plpgsql 把數字陣列畫成文字圖，不用 C，RDS、Cloud SQL、Azure 等代管 PostgreSQL 也能使用。輸出和台灣欒樹使用的 textchart 逐字元一致。"
---

綠繡眼（`lvxiuyan`）是台灣野生動物 PostgreSQL 擴充系列的第 36 號，版本 0.1.0。它把數字陣列畫成文字圖，全部用 SQL 和 plpgsql 寫成，沒有 C 程式，也不需要編譯。

![綠繡眼 lvxiuyan Logo](/images/lvxiuyan/lvxiuyan-logo.jpg)

![綠繡眼 lvxiuyan Hero](/images/lvxiuyan/lvxiuyan-hero.jpg)

## 為什麼用純 plpgsql

台灣含笑和台灣欒樹把數字畫成文字圖，畫法集中在共用的 Rust 模組 textchart。這些畫法本身只是把數字換成字元，不需要 C 擴充的能力。

RDS、Google Cloud SQL、Azure Database for PostgreSQL 這類代管服務，通常不允許安裝自訂的 C 擴充，但允許建立 schema 和 plpgsql 函式。綠繡眼把 textchart 的規則用 plpgsql 重寫一次，所以在這些環境也能畫出同樣的圖。

## 兩種安裝方式

可以建立擴充的環境：

```sh
git clone https://github.com/bunko666-cloud/lvxiuyan.git
cd lvxiuyan/extension
make
sudo make install
```

```sql
CREATE EXTENSION lvxiuyan;
```

不能建立擴充的代管 PostgreSQL，直接執行單一腳本：

```sh
psql "host=... dbname=... user=..." -f lvxiuyan-standalone.sql
```

腳本會建立 schema `lvxiuyan`，函式用 CREATE OR REPLACE，可以重複執行。兩種形式由同一份來源產生，內容相同。

## 九種畫法

| 畫法 | 函式 |
|---|---|
| 比例走勢 | `lxy_trend` |
| 火花字元 | `lxy_sparkline` |
| 橫條 | `lxy_bar` |
| 加框橫條 | `lxy_bracket_bar` |
| 格子 | `lxy_diskcells` |
| 多行點陣，最新在右 | `lxy_dots` |
| 多行點陣，由左開始 | `lxy_history_dots` |
| 每個名稱一條橫條 | `lxy_bars` |
| 上下鏡像點陣 | `lxy_mirror_half`、`lxy_mirror` |

輸入可以是 numeric 陣列或 double precision 陣列，字元集可以選 unicode 或 ascii。

## 範例輸出

```sql
SELECT lvxiuyan.lxy_trend('{0,0.1,0.2,0.3,0.4,0.5,0.6,0.7,0.8,0.9,1}'::numeric[], 11);
SELECT lvxiuyan.lxy_sparkline('{120,135,90,150,150,60,-20,0,200}'::numeric[]);
SELECT lvxiuyan.lxy_bracket_bar(0.63, 20);
SELECT unnest(lvxiuyan.lxy_bars(ARRAY['台北','台中','高雄','Tokyo'], '{120,80,45,30}'::numeric[], 40));
SELECT unnest(lvxiuyan.lxy_mirror('{1,3,5,2,4,6,3,1}'::numeric[], 16, 8));
```

```
▁▂▂▃▄▅▅▆▇▇█
▅▆▅▆▆▄▁▂█
[█████████████░░░░░░░]
台北  █████████████████████████ 120
台中  █████████████████ 80
高雄  █████████ 45
Tokyo ██████ 30
             ·  
          · ··  
         ·· ··· 
        ········
        ········
         ·· ··· 
          · ··  
             ·  
```

`lxy_bars` 的名稱欄寬預設用顯示寬度，中文字算兩欄，所以中文和英文名稱混在一起時，橫條仍然對齊。

## 和 textchart 逐字元一致

用 textchart 對 13 組固定資料，搭配各種寬度、列數和字元集，產生 5668 個區塊的基準。綠繡眼在 PostgreSQL 19 上算出的結果，numeric 陣列和 double precision 陣列兩種輸入都和基準逐字元相同。

要做到一致，有幾個地方需要特別處理：

- PostgreSQL 把 double precision 轉成 numeric 時只保留 15 位有效數字，不是原本的二進位值。綠繡眼改從浮點數的位元拆出精確的十進位值。
- numeric 的乘法和除法會捨入，和浮點運算的結果可能差一點，剛好落在一半的邊界時就會差一格。綠繡眼的乘、除、減在 double precision 裡計算，再轉回精確的十進位。
- 捨入用 numeric 的 round，一半時遠離 0，和 Rust 的 round 相同。
- 橫條末端的數值照 Rust 的整數格式，一半時取偶數，負數捨入成 0 時顯示 -0。

## 下載

- 原始碼：[github.com/bunko666-cloud/lvxiuyan](https://github.com/bunko666-cloud/lvxiuyan)
- 發布：[v0.1.0 Release](https://github.com/bunko666-cloud/lvxiuyan/releases/tag/v0.1.0)
- 授權：MIT
