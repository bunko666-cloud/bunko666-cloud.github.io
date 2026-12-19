---
title: "第十三部：欄位裡的兩張臉"
description: "PostgreSQL 19 台灣實戰技術小說第十三部：一間台中小商行的日常會員表與供應商對帳單裡，同一支電話出現兩種寫法，一張合法統編被退回，沒有倒數與催促，只有一層層拆不完的欄位雜訊。"
weight: 13
hideMeta: true
ShowToc: false
---

一張每週照常整理的會員名單、一疊月結時對不起來的供應商請款單，和幾支越寫越多的外部檢查小程式。沒有人催促，也沒有截止日，只是同一個號碼在不同表格裡，始終長著兩張不同的臉。

### 可重現測試套件與實測紀錄

- [下載可重現 SQL 測試套件（PostgreSQL 19.0 + 台灣水鹿 `shuilu 0.1.0` × `shuilu_portable 0.1.0` 六大場景）](/files/pg19-shuilu-two-faces-in-the-column-repro.sql)
- [檢視 PostgreSQL 19.0 實測驗證輸出紀錄](/files/pg19-shuilu-two-faces-in-the-column-results.txt)

### 章節目錄

- [第一章：同一支手機的兩筆會員](/novel/shuilu-two-faces-in-the-column/ch01/)
- [第二章：退回來的那張請款單](/novel/shuilu-two-faces-in-the-column/ch02/)
- [第三章：論壇裡的七種寫法](/novel/shuilu-two-faces-in-the-column/ch03/)
- [第四章：長度對了，還是錯](/novel/shuilu-two-faces-in-the-column/ch04/)
- [第五章：匯出成 CSV 的那個下午](/novel/shuilu-two-faces-in-the-column/ch05/)
- [第六章：第一個能跑的檢查腳本](/novel/shuilu-two-faces-in-the-column/ch06/)
- [第七章：不在範例裡的兩組號碼](/novel/shuilu-two-faces-in-the-column/ch07/)
- [第八章：第二支與第三支小程式](/novel/shuilu-two-faces-in-the-column/ch08/)
- [第九章：欄位裡看不見的字元](/novel/shuilu-two-faces-in-the-column/ch09/)
- [第十章：來回搬運的第五週](/novel/shuilu-two-faces-in-the-column/ch10/)
- [第十一章：留在資料旁邊的規則](/novel/shuilu-two-faces-in-the-column/ch11/)
- [第十二章：寫入之前就先安靜](/novel/shuilu-two-faces-in-the-column/ch12/)

---

[← 回到技術小說總覽](/novel/) ｜ [← 第十二部：十一小時的換班線](/novel/pilu-eleven-hour-handover/)
