---
title: "《Babelfish × SQL Server 搬遷》系列導覽：不改程式，資料庫換得成嗎？"
slug: "babelfish-series"
date: 2026-12-16T10:59:00+08:00
draft: false
tags: ["Babelfish", "SQL Server 搬遷", "T-SQL", "SQL Server", "PostgreSQL", "PostgreSQL 18", "ARM64", "實機實測"]
categories: ["資料庫實戰"]
series: ["Babelfish × SQL Server 搬遷"]
summary: "手上有 SQL Server 應用，想換成 PostgreSQL？這個 6 篇系列在 Rocky Linux 10.3（aarch64／ARM64）上從原始碼裝起 Babelfish for PostgreSQL 6.1.0，逐項檢查 T-SQL 相容性、找出不會報錯的差異、處理台灣中文排序，最後整理成搬遷檢查表。只做功能驗證，沒有做效能或空間量測。"
---

## 測試環境正式規格

| 項目 | 規格 |
|---|---|
| 作業系統 | Rocky Linux release 10.3 (Red Quartz) |
| 架構 | **aarch64（ARM64）**，Apple Silicon 上的虛擬機 |
| 核心 | 建置當天 6.12.0-264.24.1.el10_3.aarch64（之後已更新為 6.12.0-264.25.1.el10_3.aarch64） |
| Babelfish | Babelfish for PostgreSQL **6.1.0**，從原始碼編譯，原始碼一行未改；引擎 tag `BABEL_6_1_0__PG_18_4`，擴充 tag `BABEL_6_1_0` |
| PostgreSQL | **18.4** |
| 編譯工具 | gcc 14.4.1；OpenSSL 3.5.10；ANTLR 4.13.2；OpenJDK 21.0.13.1；CMake 3.31.8 |
| 用戶端 | go-sqlcmd v1.11.0、usql 0.21.6，經 TDS 1433 連線 |
| 對照組 | Microsoft SQL Server 2025 (RTM-CU11-GDR) **17.0.5075.4**，Developer Edition，Linux 容器，Ubuntu 24.04.5 LTS，**x86_64**；相容性層級 170 |

- 本系列的 Babelfish 測試都在上面這台 **aarch64（ARM64）** 機器上進行；對照用的 SQL Server 2025 在 **x86_64** 容器上。兩邊架構不同，但本系列只比功能與結果。
- 本系列**只做功能驗證，沒有做任何效能或空間量測**。
- 本系列文章不使用機器代稱；若之後的文章用到代稱，會在這裡先說明代稱對應的正式規格。

## 這個系列要回答什麼

「我們那套系統是 SQL Server 的。程式不動，只把資料庫換成 PostgreSQL，行不行？」

Babelfish for PostgreSQL 讓應用程式用 SQL Server 的連線方式和 T-SQL 連進 PostgreSQL。它的目標是「少改程式」，但少改多少，要實際量過才知道。這個系列的答案是：**大部分做得到，但真正危險的是不會報錯的差異。**

已發布的 [《經典 SQL 一百題》第三版：T-SQL × Babelfish 實測](/courses/classic-sql-100/tsql-babelfish/) 已經有 100 題的結果和真 SQL Server 2025 的對照。這個系列補上課程頁沒有展開的部分。

## 系列文章

1. [第 1 篇：不改程式，資料庫換得成嗎？在 ARM64 上從原始碼裝起 Babelfish](/posts/babelfish-01-arm64-build-from-source/)
2. [第 2 篇：230 項 T-SQL 體檢：哪些能直接用，哪些要改](/posts/babelfish-02-tsql-230-checkup/)
3. [第 3 篇：不報錯才可怕：五個會悄悄不同的地方](/posts/babelfish-03-silent-differences/)
4. [第 4 篇：中文排序：Babelfish 沒有 Chinese_Taiwan](/posts/babelfish-04-chinese-taiwan-collation/)
5. [第 5 篇：一百題搬到 T-SQL：三方對照（PG、Babelfish、真 SQL Server 2025）](/posts/babelfish-05-classic-sql-100-three-way/)
6. [第 6 篇：搬完之後：從 PG 那一側看 Babelfish，加上搬遷檢查表](/posts/babelfish-06-pg-side-migration-checklist/)（系列完）
