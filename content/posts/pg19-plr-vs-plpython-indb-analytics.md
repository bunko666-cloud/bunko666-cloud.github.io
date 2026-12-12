---
title: "PostgreSQL 19 庫內分析選 R 還是 Python？PL/R vs PL/Python 同題實測與 untrusted 安全邊界"
date: 2026-12-12T14:36:00+08:00
draft: false
description: "同一個資料庫、同樣兩題：4 萬筆冷鏈 MAD 異常偵測逐列差 0，7 日銷售預測 MAPE 同為 2.56%。PL/R 約 3 行、7.7 ms，PL/Python 手寫 62 行、47.5 ms；但向量批次與 scikit-learn 是 Python 主場。另拆解 untrusted 語言的 42501 權限陷阱與 UnboundLocalError 踩坑。虛構示範資料，單次實測。"
tags: ["PostgreSQL 19", "PL/R", "PL/Python", "資料庫內分析", "pgvector", "scikit-learn", "安全", "一對一教學"]
ShowToc: true
TocOpen: false
---

先講結論：**題目決定語言，不是信仰決定語言**。同一個 PostgreSQL 19.0、同一份輸入，冷鏈 MAD 異常偵測兩種語言的 40,368 列 z 值**逐列差為 0**；7 日銷售預測兩邊 MAPE 都是 **2.56%**。但在預測題上，PL/R 只要呼叫 R 內建的 `HoltWinters`（課程章節計為 **3 行**）、**7.7 ms**，PL/Python 要手寫 **62 行（連註解）、47.5 ms** 才拿到相同答案。反過來，向量批次運算與 scikit-learn，就是 Python 的主場。

> 資料說明：`tw_supply_dw` 是**虛構的示範資料**（冷鏈感測器、銷售日報都是模擬產生），不是任何真實公司的資料。所有計時都是 2026-12-12 在我們自己的測試 VM `rocky2`（PG 19.0，plr 8.4.8.12、R 4.6.2、Python 3.12.16）上的**單次實測**，是相對比較，不是正式 benchmark。

## 題目一：40,368 個車輛小時的冷鏈 MAD 異常

先用 SQL 把 501,120 筆感測讀數縮成「車輛 × 溫層 × 小時」的最大偏差，共 40,368 列、29 台車，再每台車把陣列丟進函式，**陣列進、陣列出，一台車只呼叫一次**（共 29 次呼叫）。兩種寫法：

```sql
-- PL/R
CREATE FUNCTION mod3.plr_coldchain_mad_score(x float8[]) RETURNS float8[] LANGUAGE plr AS $$
  m <- median(x); d <- mad(x, constant = 1); if (d == 0) d <- 1e-9
  0.6745 * (x - m) / d
$$;

-- PL/Python（numpy）
CREATE FUNCTION mod3.plpy_coldchain_mad_score(x float8[]) RETURNS float8[] LANGUAGE plpython3u AS $$
import numpy as np
a = np.asarray(x, dtype='float64')
m = np.median(a); d = float(np.median(np.abs(a - m)))
if d == 0: d = 1e-9
return (0.6745 * (a - m) / d).tolist()
$$;
```

為了能逐位元比對，Python 版刻意沿用 R 版同一個常數 `0.6745`。結果：

| 比對 | 比對列數 | 單邊缺列 | 最大 z 差 | 旗標不一致 |
|---|---:|---:|---:|---:|
| numpy vs 第 1 章存檔的 PL/R 結果 | 40,368 | 0 | 0 | 0 |
| numpy vs 這次重跑的 PL/R | 40,368 | 0 | 0 | 0 |
| 純標準庫版 vs 重跑的 PL/R | 40,368 | 0 | 0 | 0 |

兩邊的結論一模一樣：**28 個超溫小時、分布在 17 台車**，最嚴重的是車輛 2（CHILL）在 2026-11-10 14:00，最大偏差 **+9.40°C**、`z = 23.69`。為什麼用 MAD 而不是平均加標準差？因為超溫本身會把標準差撐大，反而讓異常「躲起來」，中位數與 MAD 不受少數極端值影響。

單次計時（`CREATE TABLE ... AS` 整段）：PL/R 48.393 ms／46.770 ms、PL/Python numpy 64.941 ms／63.142 ms、純標準庫 69.193 ms／65.560 ms。這個小題目三條路都在 50～70 ms，**語言選擇對維護成本的影響，遠大於這 20 ms**。numpy 沒有比純標準庫快多少，因為每次陣列只有 1,392 個數字，向量化的好處要更大的矩陣才看得到。

## 題目二：7 日銷售預測（Holt-Winters），R 佔大便宜

資料是 710 天日營收（2025-01-01～2026-12-11），訓練到 2026-12-04，預測 12-05～12-11 對答案。R 一行 `HoltWinters(ts(y, frequency = 7), seasonal = "additive")`；Python 要拿到同一個答案，我們沒有換模型，而是用 numpy＋scipy 把 R 的做法重寫（起始值分解、L-BFGS-B 估 alpha／beta／gamma、數值梯度），連註解 **62 行**；PL/R 版本則是呼叫 `HoltWinters` 再 `predict`，章節計為 3 行。

| 項目 | PL/R | PL/Python |
|---|---:|---:|
| 函式本體行數 | 3 | 62 |
| 單次計時 | **7.711 ms** | 47.451 ms |
| 擬合 alpha | 0.6388374459821432 | 0.638838 |
| 7 日 MAPE | **2.56%** | **2.56%** |
| 七天最大差 | — | 2.06 元（相對 0.0003%） |

這題**不是逐位元相同**（兩個語言的優化器細節不同），但四捨五入到元之後，每一天的誤差百分比都一樣，例如 12-05 預測 842,004 對實際 893,507，誤差 5.76%。同一個 holdout，Oracle 26ai 的 OML4SQL 指數平滑 MAPE 是 3.5%。要提醒：這只有 7 天 holdout、單一時間點，**是一次實測，不是模型優劣的定論**。至於 Python 為什麼慢，我們推測是純 Python `for` 迴圈對上 R 把迴圈放在 C 裡，但沒有 profile 驗證，不下結論。

### 一個真實踩坑：UnboundLocalError

第一版我寫 `y = np.asarray(y, ...)`，直接炸：

```text
UnboundLocalError: cannot access local variable 'y'
```

PL/Python 的函式參數是函式內的區域名稱，重新指派同名變數，就變成「尚未賦值的區域變數」。改成新名字 `yv` 就好。

## Python 的主場：向量與機器學習

### 向量批次對照 pgvector

用 2,000 篇事故報告（128 維）與 4 個查詢，共 **8,000 組**，PL/Python 用 numpy 算餘弦相似度，對照 pgvector 的 `1 - (a <=> b)`：最大差 **1.7e-07**，差超過 1e-6 的組數 0；4 個查詢的 Top-5 文件編號三者（逐列、批次、pgvector）完全相同。計時：

| 路徑 | 時間（8,000 組，單次） |
|---|---:|
| pgvector 原生 `<=>` | 3.192 ms |
| PL/Python 逐列呼叫 8,000 次 | 113.424 ms |
| PL/Python 批次（每查詢 1 次，只回 Top-5） | 46.876 ms |

結論很街頭：**有原生運算子就用原生**，PL/Python 是補原生沒有的東西；真的要用，一次丟一整批，不要一列呼叫一次。（批次只回 Top-5、逐列回全部，兩者做的事不完全相同，這是粗略對照。）

### scikit-learn IsolationForest

MAD 只看一個變數，PL/Python 可以直接叫 scikit-learn，特徵用 `max_dev` 與 `avg_dev`，`IsolationForest(n_estimators=100, random_state=42)`，單次 2,171.583 ms。28 個 MAD 異常裡有 **27 個**落在 IsolationForest 全體前 1%（404 個）；另外 **377 個**小時只被它挑出來，因為它多看了一個維度。這 377 個要不要處理是業務問題，**不是誰對誰錯**。

## untrusted 安全邊界：兩個語言一視同仁

PL/R 與 PL/Python 的 `lanpltrusted` 都是 `f`（untrusted），只有 superuser 能建函式。拿唯讀角色 `dw_agent_ro` 實測（建在 `pg_temp`，排除 schema 權限干擾）：

| 嘗試 | 結果 |
|---|---|
| `CREATE FUNCTION ... LANGUAGE plpython3u` | 擋下，`42501 permission denied for language plpython3u` |
| `CREATE FUNCTION ... LANGUAGE plr` | 擋下，`42501` |
| `CREATE FUNCTION ... LANGUAGE plpgsql`（trusted 對照） | 允許 |
| 直接呼叫已 `REVOKE FROM PUBLIC` 的函式 | `42501 permission denied for function` |

**陷阱**：`has_language_privilege('dw_agent_ro', 'plpython3u', 'USAGE')` 回 `t`，但實際 `CREATE FUNCTION` 還是被擋。不要拿它當證據，要真的試一次。正確姿勢是管理員建好 `SECURITY DEFINER` 包裝並**釘死 `search_path`**（`SET search_path = mod3, pg_catalog`），再只 `GRANT EXECUTE` 給唯讀角色。實測 `dw_agent_ro` 呼叫 `plpy_vehicle_anomalies(2)` 成功，回出車輛 2 的 6 個異常小時，與 PL/R 的結果一致，而它自己既讀不到 `cc_hourly`，也建不了 untrusted 函式。

另一個環境陷阱：PL/Python 用的是系統 Python，套件放哪、誰看得到，取決於 PG 行程是誰。我們這個實例以 `bunko` 身分跑，`~/.local` 的 numpy 2.5.5、scipy 1.18.1、scikit-learn 1.9.1 才讀得到；同一條連線第一次 `import` 花了 634.891 ms，連線池要有概念。

## 環境成本也是選型的一部分

選語言不只比執行時間。PL/R 在 PG 19 有現成的 PGDG RPM（`plr_19` 8.4.8.12），不用自己編譯，`r_version()` 回報 R 4.6.2；PL/Python 在 rocky2 早就裝好 `plpython3`，這次沒有執行任何 `dnf` 安裝，根磁碟可用空間前後都是 3.4G。真正容易忽略的是「套件在哪、誰看得到」：PL/Python 用系統那份 Python，所以 `~/.local` 裡 pip 裝的 numpy、scipy、scikit-learn，只有 PG 行程的作業系統使用者看得到。團隊如果有多個 PG 實例、不同的行程使用者，上線前一定要在目標實例上真的 `import` 一次，而不是在自己的開發機上通過就算數。

另外一個實務習慣：函式一律「陣列進、陣列出」，每一組資料呼叫一次，不要每列呼叫一次。冷鏈那題 29 台車只呼叫 29 次，這比逐列呼叫 40,368 次省下的直譯器開銷，遠比兩個語言之間的差距更大。

## 決策矩陣

| 題目 | 選 | 依據 |
|---|---|---|
| 傳統時間序列、現成 R 套件 | **PL/R** | 3 行對 62 行，7.7 ms 對 47.5 ms |
| MAD、中位數等穩健統計 | 皆可 | 40,368 列逐列差 0 |
| 向量／矩陣運算 | **PL/Python（批次）** | 與 pgvector 最大差 1.7e-07 |
| scikit-learn 等 ML 套件 | **PL/Python** | 27／28 重疊，另抓 377 個多變量離群 |
| 外部 API、互動探索、大型模型訓練 | 放資料庫外 | untrusted 語言別為此放大權限 |

## 這篇沒測什麼

- 計時是單次、同連線有先後順序，不可外推到大資料量。
- PL/Python 的 Holt-Winters 是我們手寫的移植，不是套件內建。
- 沒有實測：以 `postgres` 使用者跑的實例上的套件可見性、statsmodels 版預測、Oracle 的 OML4Py（官方需求頁沒有 Edition 欄位，我們也沒在 Free 上測過）。

接下來可以看[分區剪枝與 Oracle QSM-01361 排障](/posts/dw-partition-pruning-oracle-qsm-01361/)，或回頭讀[語意層護欄](/posts/dw-semantic-layer-ai-agent-guardrails/)，了解為什麼這些 untrusted 函式只能用 `SECURITY DEFINER` 對外開接口。

{{< cta href="/courses/" label="看一對一實戰課：旗艦系列二（Oracle 26ai × PostgreSQL 19 × R × DW × AI Agent）" note="5 模組 21 章、19 支終端機示範影片，全部實測、逐字留 log。" >}}

## 預約 15 分鐘免費課前確認 {#apply}

{{< cta href="https://docs.google.com/forms/d/e/1FAIpQLSdGay6UW6-Xw1HPL-Al7JRINgw3BMBi_i1hDAhwkaWmwqPdbQ/viewform" label="預約 15 分鐘免費課前確認（Google 表單）" note="先確認你的現況與目標，不浪費彼此時間；約 2 分鐘即可填完。" >}}
