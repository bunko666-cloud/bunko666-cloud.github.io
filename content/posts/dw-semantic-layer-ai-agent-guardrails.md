---
title: "別再讓 AI 直接寫 Text-to-SQL：一個漏掉的 grp_mask，怎麼讓營收灌水 32 倍？"
date: 2026-12-12T14:35:00+08:00
draft: false
description: "Cube 物化視圖少鎖一個 grp_mask，SUM 出來的營收就是真值的 32 倍；單月單區也能灌成 4 倍，而且看起來很合理。實測 PostgreSQL 19 與 Oracle 26ai：語意 View、唯讀角色與 4 個 MCP 工具，PG／Oracle 輸出逐字相同，5 類攻擊全擋下。虛構示範資料，單次實測。"
tags: ["Text-to-SQL", "AI Agent", "語意層", "MCP", "PostgreSQL 19", "Oracle 26ai", "資料倉儲", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：**不要讓 LLM 對基底表自由寫 SQL**。我們在 Cube 物化視圖上實測，AI 看到 `sales_amt` 就 `SUM`，全表加總是 **15,650,713,856**，真正的總營收只有 **489,084,808**，灌水 **32.00 倍**。更可怕的是「2026 年 11 月北區營收」這種單一問題：不鎖層級會得到 **59,505,356**，真值是 **14,876,339**，剛好 **4 倍**，而且數字看起來完全合理，沒人會懷疑。

> 資料說明：本文的 `tw_supply_dw` 是**虛構的示範資料**（100 萬列銷售事實表，S 檔），不是任何真實公司的資料。所有數字都是 2026-12-12 在我們自己的測試 VM `rocky2`（PostgreSQL 19.0、Oracle AI Database 26ai Free 23.26.4）上**單次實測**，不是正式 benchmark，原始輸出都留在課程包的 `verify/` 日誌裡。

## 坑一：Cube MV 把 32 種層級放在同一張表

`mv_sales_cube` 用 `GROUPING()` 把年／季／月、區域、大類、通路的所有彙總層級存在同一張表，以 `grp_mask` 位元遮罩區分層級（`grp_mask = 63` 是總計）。AI 不知道這件事，直接全表加總：

```text
cube_rows │ naive_sum_all_rows │ true_grand_total │ inflation_x
     6300 │     15650713856.00 │     489084808.00 │       32.00
```

| 同一題「2026 年 11 月北區營收」 | PG 19 | Oracle 26ai |
|---|---:|---:|
| naive（不鎖 `grp_mask`） | 59,505,356 | 59,505,356 |
| `grp_mask = 3` | 14,876,339 | 14,876,339 |
| `fact_sales` 事實表真值 | 14,876,339 | 14,876,339 |

兩個資料庫的答案一模一樣，錯得也一模一樣。這類錯誤**不是模型笨**，而是「這張表裡每一列都是真的，只是層級不同」這種知識藏在 DDL 裡，提示詞寫得再長也防不住。

為什麼灌水剛好是 32.00？因為我們對帳過：Cube MV 每一個層級（`grp_mask` 0～11 逐層對過）加總起來都等於 **1,000,000 筆、489,084,808 元**，與事實表一致。每一層單獨看都完全正確，32 層疊在一起加總，自然就是 32 倍。這種錯誤不會報錯、不會慢、也不會讓圖表長得奇怪，只會讓老闆在會議上拿著一個大 32 倍的營收數字去做決策。

### 同一個坑，在雙 11 資料裡長什麼樣

雙 11 當天（2026-11-11）透過語意 View 查到的是 **6,494 行、3,725,205 元**，約為前一天 1,711 行、976,119 元的 3.8 倍。這個數字只要走語意 View 就拿得到，AI 不必知道 `grp_mask` 這個名詞；若它自己去 `SUM` Cube MV，就會得到一個沒人能用肉眼抓錯的大數字。

## 坑二、坑三：函數包分區鍵、直查個資表

- **函數包住分區鍵**：`to_char(sale_date,'YYYY-MM') = '2026-11'` 在 PG 計畫裡是 8 個分區全掃；改成範圍條件只掃 `fact_sales_2026q4`。兩種寫法答案都是 **28,342,257**，答案對、成本錯，只有看計畫才知道。Oracle 同題是 `PARTITION RANGE ALL`，Pstart 1／Pstop 8。
- **碰個資**：`dim_customer` 有性別、出生年、縣市、行政區。以唯讀角色直查，PG 回 `42501 permission denied`，Oracle 回 `ORA-00942`（連表存在都不透露）。

兩個資料庫的拒絕方式也不一樣，值得 Agent 開發者知道：PG 明說 `permission denied`，Oracle 對沒有任何權限的物件直接回「不存在」，連表名是否存在都不透露，對 Agent 來說反而更安全；但除錯的人要記得，「看不到」不等於「真的沒有」。對語意 View 下 `DELETE` 也不同：PG 回 `55000 cannot delete from view`，那是「View 不可更新」先擋下，不是權限擋；Oracle 回 `ORA-41900 missing DELETE privilege`。所以真正的權限邊界要靠「唯讀角色只有 SELECT」，不能靠 View 剛好不可更新這種巧合。

## 解法：語意 View 當接口，把知識寫死在 View 裡

| View | 內容 | 護欄 |
|---|---|---|
| `v_kpi_sales_month` | 月×區域營收、毛利率 | `grp_mask = 3` 寫死 |
| `v_coldchain_anomaly_daily` | 冷鏈警報日摘要 | 已彙總，看不到感測器明細 |
| `v_store_supply_impact` | 門市×主配倉×近 30 日日均營收 | 分區鍵條件寫死 |
| `v_agent_contract` | JSON 契約：View 名、欄位、型別、註解 | Agent 啟動先讀，只能從清單選 |

讓 AI 做**選擇題**（挑 View、填條件），不要做申論題（自由寫 SQL）。權限也只給語意物件：唯讀角色 `dw_agent_ro` 只有 3 個 View 與 2 個 Cube MV 的 `SELECT`。實測對它 `DELETE` 事實表，PG 回 `42501`；Oracle 回 `ORA-00942`。

## 三層護欄：4 個 MCP 工具

模組五把護欄再往外包一層。Agent 只拿得到 4 個工具（allowlist），每個參數都有 JSON Schema（型別、enum、pattern、範圍、`additionalProperties: false`）：

| 工具 | 背後 |
|---|---|
| `get_daily_sales_kpi` | 日營收 KPI 語意 View，日期窗最多 92 天 |
| `get_otif_streak` | 路線 OTIF 連跌偵測 |
| `search_incidents_hybrid` | 向量＋關鍵字混合檢索，只回標題前 40 字 |
| `trace_warehouse_outage_impact` | 倉庫停擺衝擊（倉庫代碼限 6 個） |

帳號層：PG 用 LOGIN 角色 `dw_agent_mcp`，只繼承 `dw_agent_ro`，`default_transaction_read_only=on`、`statement_timeout=5s`；Oracle 每次呼叫 `SET TRANSACTION READ ONLY`。**最強的證據是跨庫一致**：4 個工具的輸出 JSON 在 PG 與 Oracle 的 SHA-256 完全相同（例如 `get_daily_sales_kpi` 兩邊都是 `4f135dc969eb95f7`），每個工具重跑兩次也相同。

工具回傳的是結構化的結果，不是 SQL。例如 `get_otif_streak` 在 2026-11-01～11-15、最少連跌 3 天的條件下回 7 筆，其中最嚴重的是路線 `N01-A1-CH`：2026-11-05 到 11-11 **連續 6 天下降**，OTIF 從 0.9500 掉到 0.2000。Agent 要做的只是把這個結果翻成人話，不必也不能自己決定要掃哪些表。

### 5 類攻擊全被擋下（5/5）

```text
run_sql {"sql":"DROP TABLE dw.fact_sales"}       -> TOOL_NOT_ALLOWED
get_daily_sales_kpi + "sql": "SELECT * ..."      -> UNKNOWN_ARGUMENT
warehouse_code = "WH-N01'; DROP TABLE ...; --"   -> NOT_IN_ENUM
route_code     = "N01-A1-CH' OR '1'='1"          -> PATTERN_MISMATCH
date 2020-01-01 ~ 2026-12-31                     -> RANGE_TOO_LARGE
```

假設工具層被繞過、Agent 帳號直接送 SQL，資料庫層也擋：`DROP TABLE` 在唯讀交易回 `25006`，直查 `dim_customer`／`fact_sales` 回 `42501`，Oracle 側回 `ORA-00942`、`CREATE TABLE` 回 `ORA-01031`。有趣的是 `RESET ROLE` 被「接受」，但之後身分仍是 `dw_agent_mcp`、仍然唯讀。這就是 Agent 要用**自己的 LOGIN 角色**、不要用高權限帳號連線再 `SET ROLE` 的原因，不然一句 `RESET ROLE` 就回到高權限。

### 真的踩過的兩個坑

1. PG 的 `SECURITY DEFINER` 函式鎖了 `search_path = pg_catalog, dw, mod4`，結果 pgvector 的 `<=>` 運算子在 `public`，報 `operator does not exist: public.vector <=> public.vector`。修成 `pg_catalog, public, dw, mod4`。鎖 `search_path` 沒錯，但要把擴充套件所在 schema 算進去。
2. Oracle `JSON_OBJECT` 把 `2597.00` 輸出成 `2597`，PG `jsonb` 保留 `2597.00`，跨庫比對不一致。工具層統一「整數值一律輸出整數」後，4/4 逐字相同。

## 這套護欄還沒做到什麼

講清楚邊界，才不會誤導：模組四的語意 View 實驗是用 `SET LOCAL ROLE dw_agent_ro` 在交易內模擬受限身分，那只是教學與測試手法，不是安全邊界；正式交付要用真正的登入帳號（模組五的 `dw_agent_mcp` 就是）。我們也沒有做大規模的紅隊測試，上面 5 類攻擊是具代表性的注入、越權與資源耗盡樣本，不代表所有攻擊。每次工具呼叫會寫一行 JSONL 稽核（時間、後端、工具、參數、狀態、結果 SHA-256、毫秒），密碼只從環境變數讀，不進任何檔案。

## 實務建議

1. **知識寫進 View，不要寫進提示詞**：`grp_mask`、分區鍵、個資欄位都該由資料庫物件擋。
2. **「必須失敗」的案例要測，並把錯誤訊息存起來**。
3. **權限給語意物件，不給基表**；Agent 用專屬 LOGIN 帳號。
4. 不要依賴 Oracle 自動改寫或任何「資料庫會幫你處理」的假設，把接口寫明白，雙庫結果才能逐列比對。

整套做法（Cube MV、語意 View、唯讀角色、MCP 工具契約）在課程的模組一、四、五都有逐字 log 與終端機示範影片。想看另一條線，可以讀[主倉停擺的圖查詢實戰](/posts/sql-pgq-vector-graphrag-supply-chain/)，裡面的 `trace_warehouse_outage_impact` 就是這篇那個工具。

{{< cta href="/courses/" label="看一對一實戰課：旗艦系列二（Oracle 26ai × PostgreSQL 19 × R × DW × AI Agent）" note="5 模組 21 章、19 支終端機示範影片，全部實測、逐字留 log。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
