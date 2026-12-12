---
title: "不養笨重 BI 伺服器：Quarto、R Shiny、Harlequin、VisiData 與 Textual TUI 輕量戰情室實戰"
date: 2026-12-12T14:40:00+08:00
draft: false
description: "同一份唯讀證據包、同一個 DuckDB 快照，四種輕量前端各吃各的場景：Quarto 單檔 1.2 MB 管理層簡報零伺服器、R Shiny 互動儀表板實啟 HTTP 200、Harlequin 與 VisiData 半夜 SSH 分診、Textual TUI 戰情室可用 run_test() 自動測。附 Evidence.dev 的真實驗證邊界與各工具的限制。虛構示範資料，單次實測。"
tags: ["Quarto", "R Shiny", "Harlequin", "VisiData", "Textual", "DuckDB", "Evidence.dev", "BI", "輕量戰情室", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：**不是每個報表需求都要養一台 BI 伺服器**。我們把同一次事故（北部冷鏈倉停擺加雙 11 爆單）做成四種前端，全部只讀同一批由唯讀工具匯出的證據包，資料層零修改：管理層要一頁看懂，用 Quarto 渲染成 **1.2 MB 的單檔 HTML** 直接 email；分析師要互動篩選，用 R Shiny；半夜只有一條 SSH，用 VisiData 看資料長相、Harlequin 下 SQL；調度員要戰情室，用 Python Textual 的終端機介面。

> 資料說明：`tw_supply_dw` 是**虛構的示範資料**，不是任何真實公司的資料。所有驗證都是 2026-12-12 在我們自己的測試 VM `rocky2` 與工作用 box 上的**單次實測**，不是正式 benchmark；「何時比 BI 伺服器好」是我們的實務判斷，不是效能比較結果。

## 共同底座：同一批資料，四種前端

證據包由唯讀 Agent 帳號（`dw_readonly_tools.py export`）從 PG 19 匯出成 CSV，再整進一個 DuckDB 檔 `tw_supply_capstone.duckdb`（3,420,160 bytes）。6 張表：日銷售 KPI 61 列、冷鏈警報 6 列、路線 OTIF 135 列、WH-N01 門市衝擊 100 列、事故文件 10 列、OTIF 連跌 7 列。四個前端的每個數字都對得上同一批結果：

- WH-N01 主配門市 100 家，**94 家斷鏈**、6 家經 WH-C01 繞道。
- 斷鏈門市日均營收 **229,694.61 元**，佔全公司 738,747.33 元的 **31.09%**。
- 路線 `N01-A1-CH` OTIF 由 2026-11-05 的 0.9500 連跌 6 天到 11-11 的 0.2000。
- 雙 11 當日 6,494 列、3,725,205 元，是 10 月日均的 **4.53 倍列數、5.61 倍金額**。

## 一、Quarto：管理層簡報，零伺服器

`.qmd` 把程式、文字、圖表寫在同一份檔案，每次 render 都重新讀證據包，**報告裡沒有任何手打數字**。我們實跑 Quarto **1.11.9**（`quarto render ... --to html`），`embed-resources: true` 產出單一 HTML：**1,214,583 bytes（約 1.2 MB）**，內含 3 張 inline SVG 圖與 4 張表，「結論先講」段把上面四個數字列在最前面，並標明 PG 19 與 Oracle 26ai 的四份工具輸出 canonical JSON 逐字相同。

好處很實際：這個檔案可以直接 email 給主管，不用帳號、不用 VPN、不用伺服器。限制也要講：它是**靜態快照**，資料更新要重新 render；渲染時 Quarto 對 `lang: zh-TW` 回了兩個 `[WARNING]`（沒有 zh-TW 介面翻譯檔），不影響內容，改 `lang: zh` 或自備語言檔可消掉。

## 二、R Shiny：分析師要自己切

`app.R` 做了 4 個篩選（路線、警報等級、日期區間、斷鏈或可繞道）與 4 個分頁，只用 shiny 加 base R。**這個前端一開始是失敗的**：rocky2 缺 `R-core-devel`（找不到 `R.h`），27 個套件編譯失敗。補裝後 `sudo dnf install -y R-core-devel` 一口氣帶進 **327 個 RPM**（安裝大小 678 M，其中 273 個是 texlive 弱相依），根磁碟可用從 4.2G 降到 3.4G，shiny 1.16.0 則裝在 `/lake`、不吃根磁碟。這就是「輕量」要付的環境成本，先講在前面。

實啟驗證（2026-12-12 14:04～14:10，臺北時間）：

| 檢查 | 結果 |
|---|---|
| `runApp(host='127.0.0.1', port=3838)` | 監聽成功，shiny 日誌 0 錯誤 |
| `curl -i http://127.0.0.1:3838/` | **HTTP/1.1 200 OK**，4 個分頁與 4 個篩選都在 |
| JS／CSS 資產逐一 curl | 全部 200 |
| `shiny::testServer()` | **0 errors**；篩選 `reroute=1` 得 94 家門市、日均營收合計 229,694.61，`reroute=0` 得 6 家、14,289.10；雙 11 倍數 4.53／5.61 |
| 收尾 | 行程已 `kill`，3838 不再監聽（curl 回 000） |

`testServer()` 驗的是反應式邏輯，**不是瀏覽器 UI 的實機點擊**，這個邊界要記得。

## 三、VisiData＋Harlequin：半夜只有一條 SSH

```bash
vd apps/data/whn01_store_impact.csv          # 先看長相：Shift+F 分佈、[ ] 排序、| 篩選
harlequin apps/data/tw_supply_capstone.duckdb # 再下 SQL：貼 triage.sql 逐段 Ctrl+Enter
```

實測版本：VisiData **3.5**、Harlequin **2.18.0**、DuckDB 2.0.1，裝在獨立 venv，不污染系統。VisiData 用 `-b` 批次模式轉出 TSV 101 列（含表頭），並能直接列出 DuckDB 檔的 6 張表目錄。Harlequin 本身是互動 TUI，我們**用同一份 `triage.sql`、同一個檔案以 DuckDB 非互動實跑驗證**，4 段分診 30 秒拿到全部重點：

```text
T1 冷鏈：WAREHOUSE 1 CHILL 2026-11-10 20:00 連續 36 筆，峰值 14.99
T2 OTIF ：N01-A1-CH 2026-11-05→11-11 連跌 6 天，0.95 → 0.2
T3 斷鏈 ：94 家 229694.61｜可繞道 6 家 14289.1（WH-C01）
T4 雙 11：4.53 / 5.61
```

Harlequin 另有 PostgreSQL adapter，可直連語意 View，但一定要用 `dw_agent_mcp` 這類唯讀帳號。

## 四、Evidence.dev 與 Textual TUI

**Evidence.dev**：報表等於 SQL 加 Markdown，放進 Git、建成靜態站，哲學和我們另一個 Astro 靜態站相同。**誠實邊界：我們沒有執行 `npm install` 與 `npm run build`**（避免下載數百 MB 的 `node_modules`），只把 4 個 source 與每個頁面的 SQL 區塊逐塊丟給 DuckDB 實跑，全部成功，例如總覽頁回 `(6494, 4.53, 5.61)`、衝擊頁回 `(94, 6, 229694.61)`。所以它的狀態是「SQL 與專案骨架已驗證」，不是「站已建好」。驗證時還踩到：source 檔名與底表同名會在建 view 時 `infinite recursion`，腳本改指向 `cap.main.x` 才過。

**Textual 8.2.8**：調度員的終端機戰情室，上方 KPI 列、下方 4 個分頁（銷售 30 列、冷鏈 6 列、GraphRAG 100 家門市、繞道 6 家附證據文件編號）。最大的好處是 `App.run_test()` 可以 headless 模擬按鍵、讀畫面、存截圖，**前端也能寫自動測試**：按 `1`～`4` 切分頁、`r` 重新載入，離開時 return code 為 0，並存下 4 張 SVG 截圖。踩坑：第一次測「方向鍵往下兩次」得到 `cursor_row = 0`，是因為焦點不在表格上，測試裡先 `focus()` 就變成 2。

## 怎麼依角色挑工具

我們的做法是先問「誰要看、在哪看、看完要做什麼」，再決定前端：

- **主管**要的是 30 秒讀完的結論，而且數字能回查，所以給 Quarto 單檔簡報；它不連資料庫，只讀證據包，每次 render 都重算，不會出現「簡報上的數字和系統對不起來」。
- **分析師**要切路線、切日期、看不同警報等級，給 Shiny；背後同一批 CSV，切到「斷鏈」或「可繞道」，數字與簡報一致。
- **值班工程師**半夜被叫起來，只有一條 SSH，先用 VisiData 看欄位與分布，再用 Harlequin 跑那四段分診 SQL，不必等任何人開瀏覽器或部署服務。
- **調度員**要隨時盯著，給 Textual 終端機戰情室，上方一列 KPI，下方 4 個分頁，按鍵就能切；而且因為可以 headless 測試，每次改版都能自動驗證「按 `3` 之後表格有 100 列」這種事。

四個前端引用同一批檔案，SHA-256 都記在驗證紀錄裡，所以換前端不必動任何 SQL。Textual 還有一個延伸方向（課綱稱 L5-3）：在右側加上「Agent 提案審核」面板，Agent 只能寫入唯一可寫的 `agent_proposal` 表，由調度員按鍵核可或退回，這部分**本模組尚未實作**，列為下一步。

## 什麼時候它們比 BI 伺服器好、什麼時候不行

| 工具 | 贏在哪 | 限制 |
|---|---|---|
| Quarto | 單檔寄出、零維運、數字可重算 | 靜態快照、沒有互動、更新要重 render |
| R Shiny | 互動篩選、程式碼即產品 | 需要 R 環境（本次補裝 327 個 RPM）、多人併發要另外規劃 |
| VisiData＋Harlequin | 半夜 SSH 就能分診，不開瀏覽器 | 給工程師用，不是給主管看的 |
| Evidence.dev | SQL 放 Git、靜態站零伺服器 | 本次只驗到 SQL 層，未建站 |
| Textual TUI | 可自動測試的戰情室 | 終端機介面，不適合不碰終端機的使用者 |

要取代的是「為了一張固定報表而養一台伺服器」，不是任何情境下的 BI 平台：需要大量使用者權限管理、拖拉式自助分析與排程寄送時，傳統 BI 仍有它的價值，這篇沒有拿它們做實測比較。

## 資料安全一句話

四個前端**都不連資料庫**，只讀唯讀工具匯出的檔案；匯出用的是 `dw_agent_mcp` 唯讀帳號，來源與 SHA-256 都在驗證紀錄裡。前端怎麼換都不必動 SQL，這就是[語意 View 與唯讀角色](/posts/dw-semantic-layer-ai-agent-guardrails/)那層護欄的意義。同一個證據包背後的圖查詢，可以參考[供應鏈 SQL/PGQ 與 GraphRAG 實戰](/posts/sql-pgq-vector-graphrag-supply-chain/)。

{{< cta href="/courses/" label="看一對一實戰課：旗艦系列二（Oracle 26ai × PostgreSQL 19 × R × DW × AI Agent）" note="5 模組 21 章、19 支終端機示範影片，全部實測、逐字留 log。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
