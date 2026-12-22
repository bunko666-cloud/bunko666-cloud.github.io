---
title: "第三十一部：五色鳥的未實現收入"
description: "內湖窗邊一張跨年度企業訂閱合約、三本彼此對不攏的營收試算表、越補越亂的外部定價腳本，以及一場從會議室白板走進資料庫核心的定價與收入認列實戰。"
hideMeta: true
ShowToc: false
---

![五色鳥的未實現收入](/images/novel/wuseniao-cover.png)

海風戶外用品集團在台北內湖總部推展企業訂閱平台「山野雲」之後，財務後端早已在 PostgreSQL 19.0 裡穩穩運轉：黃喉貂拆解預算與實績差異，台灣藍腹鷴盯緊應收帳款帳齡與減損準備，水獺負責跨幣別集團合併換算。然而最貼近商業現場的階梯定價、促銷規則、IFRS 15 履約義務分攤與遞延收入，卻始終散落在業務報價表、財務試算表與幾支臨時拼湊的外部腳本之間。

同一張包含雲端席次、導入建置與專屬支援的年度合約，商業營運、客戶成功與營收會計各自算出一套彼此打架的數字。促銷碼疊加失控、浮點尾差讓分攤對不平、變動對價與合約負債的邊界模糊不清，連下游的預算差異、應收減損與外幣合併也跟著失準。

沒有人帶著做好的答案進場。從內湖會議室裡一次次真實的對帳拉鋸，到週末湖畔咖啡館裡對整數分、基點精度與純函式邊界的反覆推敲，海風團隊與謙哥、RustBoy、RustGirl 並肩走出這條路，讓第 31 隻台灣野生動物擴充 **五色鳥（`wuseniao`）** 在 PostgreSQL 19.0 裡落腳，與黃喉貂、台灣藍腹鷴、水獺在同一條查詢裡匯成一條安靜而清晰的長流。

### 延伸資源

- [五色鳥（wuseniao v0.1.0，台灣野生動物 #31）GitHub 開源專案](https://github.com/bunko666-cloud/wuseniao) ｜ [v0.1.0 Release 下載](https://github.com/bunko666-cloud/wuseniao/releases/tag/v0.1.0)
- [技術實戰專文：五色鳥 wuseniao × PostgreSQL 19 定價、IFRS 15 與 SaaS 營收實戰](/posts/wuseniao-pg19-pricing-ifrs15-revenue/)
- [開源與作品總覽（台灣野生動物 31 隻／701 支函式）](/projects/)

### 章節目錄

- [第一章：內湖窗邊的五份報價單](/novel/wuseniao-unearned-revenue/ch01/)
- [第二章：同一張合約，三本不同的帳](/novel/wuseniao-unearned-revenue/ch02/)
- [第三章：拼湊腳本裡的浮點裂縫](/novel/wuseniao-unearned-revenue/ch03/)
- [第四章：遞延負債與應收帳款的錯位](/novel/wuseniao-unearned-revenue/ch04/)
- [第五章：四張桌上的空白處](/novel/wuseniao-unearned-revenue/ch05/)
- [第六章：木魚聲裡的五色鳥](/novel/wuseniao-unearned-revenue/ch06/)
- [第七章：不疊加的促銷與整數分](/novel/wuseniao-unearned-revenue/ch07/)
- [第八章：三項履約義務的天平](/novel/wuseniao-unearned-revenue/ch08/)
- [第九章：瀑布流裡的擴張與流失](/novel/wuseniao-unearned-revenue/ch09/)
- [第十章：四隻動物的同一條長流](/novel/wuseniao-unearned-revenue/ch10/)
- [第十一章：四顆核心上的安靜奔跑](/novel/wuseniao-unearned-revenue/ch11/)
- [第十二章：收盤前的對帳燈](/novel/wuseniao-unearned-revenue/ch12/)

---

[返回技術小說總目錄](/novel/)
