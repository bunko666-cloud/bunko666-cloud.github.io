---
title: "第三十部：山椒魚的決標路徑"
description: "大肚山腳下為新世代電池模組展開的供應商招標、三套彼此打架的評選與進度試算表、繞進死胡同的關鍵路徑腳本，以及一場從大雅會議室一路走到資料庫核心的採購與履約實戰。"
hideMeta: true
ShowToc: false
---

![山椒魚的決標路徑](/images/novel/shanjiaoyu-cover.png)

大肚山精密動能的製造後端早已在 PostgreSQL 19.0 裡跑得平穩流暢：寬尾鳳蝶掌管多階物料清單與成本展開，綠蠵龜盯著多倉儲安全庫存與派車水位，台灣藍腹鷴則守住信用風險與預期信用損失準備。然而當公司啟動下一代 EV-PACK-30 電動車電池模組的供應商招標與模具導入時，最前端的採購決標、專案排程與合約履約，卻依然散落在數十個彼此沉默的試算表、巨集與零碎腳本之中。

報價條件橫跨不同幣別與貿易條款，各部門填出來的評分權重彼此矛盾，論壇抄來的關鍵路徑腳本一遇到異常相依便靜默失準，而實獲值偏差與逾期違約金更是每月都要人工反覆核對。只要上游決標單價或模具交期變動一格，下游的成本、安全庫存與信用曝險便全部脫節。

沒有人帶著現成方案進場。從大雅廠區裡一場場真實的比價與排程拉鋸，到面對定點整數精度、零外部加密庫依賴與純函式貼近資料運算的設計取捨，大肚山團隊與謙哥、RustBoy、RustGirl 攜手走出一條清晰的決標路徑，讓第 30 隻台灣野生動物擴充 **台灣山椒魚（`shanjiaoyu`）** 在 PostgreSQL 19.0 穩穩落腳，與寬尾鳳蝶、綠蠵龜、台灣藍腹鷴在同一條查詢裡連成完整閉環。

### 延伸資源

- [台灣山椒魚（shanjiaoyu v0.1.0，台灣野生動物 #30）GitHub 開源專案](https://github.com/bunko666-cloud/shanjiaoyu) ｜ [v0.1.0 Release 下載](https://github.com/bunko666-cloud/shanjiaoyu/releases/tag/v0.1.0)
- [技術實戰專文：台灣山椒魚 shanjiaoyu × PostgreSQL 19 供應商評選、CPM／EVM 與合約 SLA 實戰](/posts/shanjiaoyu-pg19-procurement-cpm-evm-sla/)
- [開源與作品總覽（台灣野生動物 30 隻／686 支函式）](/projects/)

### 章節目錄

- [第一章：大雅會議室裡的三份標單](/novel/shanjiaoyu-award-path/ch01/)
- [第二章：權重表上的安靜矛盾](/novel/shanjiaoyu-award-path/ch02/)
- [第三章：論壇腳本與繞不出去的迴圈](/novel/shanjiaoyu-award-path/ch03/)
- [第四章：驗收單上的分厘之差](/novel/shanjiaoyu-award-path/ch04/)
- [第五章：四張白板之間的斷層](/novel/shanjiaoyu-award-path/ch05/)
- [第六章：溪石之間那尾安靜的山椒魚](/novel/shanjiaoyu-award-path/ch06/)
- [第七章：從權重矩陣到總擁有成本](/novel/shanjiaoyu-award-path/ch07/)
- [第八章：關鍵路徑與實獲值的刻度](/novel/shanjiaoyu-award-path/ch08/)
- [第九章：合約條文寫進純函式](/novel/shanjiaoyu-award-path/ch09/)
- [第十章：四隻野生動物的同一條查詢](/novel/shanjiaoyu-award-path/ch10/)
- [第十一章：四顆核心上的山椒魚實測](/novel/shanjiaoyu-award-path/ch11/)
- [第十二章：決標之後的清晰路徑](/novel/shanjiaoyu-award-path/ch12/)

---

[返回技術小說總目錄](/novel/)
