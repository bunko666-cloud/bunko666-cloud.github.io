---
title: "台灣麝香貓 shexiangmao 0.1.0：在 PostgreSQL 19 裡做多維度階層計算"
date: 2026-12-27T21:45:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "多維度", "階層", "台灣麝香貓", "shexiangmao", "含笑"]
categories: ["台灣野生動物系列"]
cover:
  image: "/images/shexiangmao/shexiangmao-hero.jpg"
  alt: "台灣麝香貓 shexiangmao：PostgreSQL 19 多維度階層計算"
description: "台灣野生動物系列第 34 號台灣麝香貓（shexiangmao 0.1.0），把維度、成員、父子階層、量值和事實放在 PostgreSQL 19 的表裡，用 view 和 SQL 函式做子成員、階層彙總和切片，並搭配含笑的直立柱狀圖。"
---

台灣麝香貓（`shexiangmao`）0.1.0 是台灣野生動物 PostgreSQL 19 擴充系列的第 34 號。它在資料庫裡做多維度計算：維度、成員、父子階層、量值和事實放在表裡，對外用 view 和 SQL 函式讀取。

這不是 Microsoft MDX，也不另做立方體伺服器。

![台灣麝香貓 shexiangmao Logo](/images/shexiangmao/shexiangmao-logo.png)

![台灣麝香貓 shexiangmao Hero](/images/shexiangmao/shexiangmao-hero.jpg)

## 和 SQL CUBE 的差別

`GROUP BY CUBE` 會把分組欄位的組合都算出來，包括交叉、各欄小計和總計。麝香貓的 `shex_rollup` 沿著一個維度裡成員的父子關係往上加總。麝香貓沒有 CUBE 語法，也不會一次呼叫就列出所有跨維度的小計組合。

## 物件

- 表：`shex_dimension`、`shex_member`、`shex_measure`、`shex_fact`、`shex_fact_member`
- view：`shex_children`、`shex_descendant`、`shex_fact_coordinate`、`shex_rollup`、`shex_slice`
- 函式：`shex_children`、`shex_rollup`、`shex_slice`、`shex_version`

`shex_slice` 目前只對到寫在該成員本身的事實，不包含子孫。深入範例裡，切「北部」是 0 筆，切「台北」有資料。

## 深入範例

資料庫 `shexiangmao_example` 有四個維度：時間、地區、商品、通路。量值是銷售額和數量。14 筆銷售額合計 785，14 筆數量合計 104。

- 地區銷售額：台灣 785，北部 520，中部 95，南部 170
- 時間銷售額：2026 為 785，第一季 640，第二季 145
- 商品數量：全部商品 104，飲品 71，食品 33
- 通路銷售額：全部通路 785，門市 495，線上 290

函式庫 416 KB。`ldd` 只看到 `libgcc_s.so.1`、`libc.so.6` 和動態載入器，沒有 OpenSSL。

## 搭配含笑的柱狀圖

含笑新增樣式 `column`，畫直立的類別柱。原本的 `bar` 仍是橫向比例條。下面兩張圖讀的是麝香貓的彙總。

![麝香貓深入範例的地區與時間柱狀圖](/images/shexiangmao/shexiangmao-region-time.png)

![麝香貓深入範例的商品與通路柱狀圖](/images/shexiangmao/shexiangmao-product-channel.png)

- GitHub：[bunko666-cloud/shexiangmao](https://github.com/bunko666-cloud/shexiangmao)
- Release：[v0.1.0](https://github.com/bunko666-cloud/shexiangmao/releases/tag/v0.1.0)
- 小說：[第三十六部：麝香貓的階層柱狀圖](/novel/shexiangmao-hierarchy-columns/)
