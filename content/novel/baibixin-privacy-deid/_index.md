---
title: "第八部：不能離開機房的樣本"
description: "PostgreSQL 19 台灣企業實戰（去識別化篇）：跨院醫學研究聯盟在資安稽核與雲端沙盒交付前的 12 章現場協作，全程由 Rust 原生版白鼻心 baibixin 0.1.0 與純 SQL 可攜版 baibixin_portable 0.1.0 實測驗證。"
weight: 8
hideMeta: true
ShowToc: false
---

一紙距離覆核只剩 48 小時的資安預檢報告、一份不能外洩個資卻必須跨表追蹤的 500 萬筆研究樣本，以及兩座規則截然不同的機房。

### 可重現測試套件與實測紀錄

- [下載可重現 SQL 測試套件（PostgreSQL 19 + Rust 白鼻心 `baibixin 0.1.0` × 可攜版 `baibixin_portable 0.1.0`）](/files/pg19-baibixin-privacy-deid-repro.sql)
- [檢視 PostgreSQL 19.0 實測驗證輸出紀錄](/files/pg19-baibixin-privacy-deid-results.txt)

### 章節目錄

- [第一章：週三下午三點的紅字](/novel/baibixin-privacy-deid/ch01/)
- [第二章：搬出去又搬回來的六小時](/novel/baibixin-privacy-deid/ch02/)
- [第三章：複姓、全形與分機號](/novel/baibixin-privacy-deid/ch03/)
- [第四章：留在路段為止的地址](/novel/baibixin-privacy-deid/ch04/)
- [第五章：不能還原，卻必須相連](/novel/baibixin-privacy-deid/ch05/)
- [第六章：三個欄位拼出一個人](/novel/baibixin-privacy-deid/ch06/)
- [第七章：藏在轉診備註裡的巢狀清單](/novel/baibixin-privacy-deid/ch07/)
- [第八章：週四晚上八點的雲端來信](/novel/baibixin-privacy-deid/ch08/)
- [第九章：沒有外掛的機房](/novel/baibixin-privacy-deid/ch09/)
- [第十章：兩邊一字不差的比對](/novel/baibixin-privacy-deid/ch10/)
- [第十一章：週五下午四點的抽查題](/novel/baibixin-privacy-deid/ch11/)
- [第十二章：留在記憶體裡的那道門](/novel/baibixin-privacy-deid/ch12/)

---

[← 回到技術小說總覽](/novel/) ｜ [← 第七部：董事會前的七十二小時](/novel/meihualu-lanque-sla/)
