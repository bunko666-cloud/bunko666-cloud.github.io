---
title: "開源與作品"
description: "謙哥的開源專案與實戰作品。"
layout: "single"
hideMeta: true
ShowToc: false
---

## 台灣花卉系列・獨立純 Rust 跨平台實用軟體

與台灣野生動物系列（PostgreSQL 擴充套件家族）清楚區隔，台灣花卉系列專注於**獨立運作、零中心伺服器、純 Rust 跨平台實用軟體**。

### #2 台灣山櫻花（`shanying` v0.1.0）— 零伺服器、零 OpenSSL 的後量子大檔與資料夾點對點直傳與斷點續傳工具

![台灣山櫻花 shanying Logo](/images/shanying-logo.png)

![台灣山櫻花 shanying Hero](/images/shanying-hero.jpg)

- **GitHub**：[bunko666-cloud/shanying](https://github.com/bunko666-cloud/shanying)（[v0.1.0 Release — Linux x86_64 + Android arm64-v8a APK](https://github.com/bunko666-cloud/shanying/releases/tag/v0.1.0)）
- **定位**：台灣花卉系列第二彈，專為跨網直傳數 GB 資料庫備份、客戶交付包與整個資料夾打造，無須第三方雲端中轉，單一 Linux 執行檔同時整合 CLI（`send` / `recv` / `drop` / `push`）與內建零 CDN Web UI，並提供同核心 JNI 的 Android arm64-v8a APK（`tw.rustboy.shanying`）。傳輸層沿用 `iroh 0.35` 純 Rust QUIC 穿透與 `heichiyuan-core` 混合後量子握手（`X25519 + ML-KEM-768 / XChaCha20-Poly1305`），握手後衍生雙方一致的 8 碼人類可核對 SAS 指紋，Linux 執行檔（14 MiB）與 Android `.so`（12 MiB）皆經 `ldd` / `readelf -d` 驗證 **0 OpenSSL**。
- **五大核心強化與實機五關 E2E 驗收**：1 MiB 獨立 AEAD 切片＋位元圖真斷點續傳（20 MiB 實測於 5/20 切片強殺重連，`resume_count=1`、跳過 5 切片、SHA-256 100% 一致，整檔 BLAKE3 通過才原子 `rename` 落地）；整個資料夾串流＋嚴格 Zip-Slip／Symlink 逃逸沙盒防護＋智慧即時 zstd 壓縮（已壓縮副檔名自動略過，4 檔 10.26 MB 實傳 2.59 MB、省 74.77%、212.66 MB/s）；雙向收檔口 Drop Mode（`drop` / `push` 6.44 MiB SQL 壓縮至 87.96 KB、339.20 MB/s）；TTL 30m 單次即焚鎖定（`max_downloads=1` 第二次下載明確拒絕）；`--rate-limit` 權杖桶平順限速（8 MiB 設 4 MB/s 實測 2,007 ms、3.99 MB/s）與自動交付簽收單 JSON。
- **零 CDN Web UI 實機截圖**：[檢視台灣山櫻花即時網頁控制台實拍](/images/shanying-webui-live.png)

### #1 台灣百合（`baihe` v0.1.0）— 零中心伺服器、零 Firebase、零 OpenSSL 的後量子雙向訊息與監控告警總線

![台灣百合 baihe Logo](/images/baihe-logo.png)

![台灣百合 baihe Hero](/images/baihe-lily-cliff.jpg)

- **GitHub**：[bunko666-cloud/baihe](https://github.com/bunko666-cloud/baihe)（[v0.1.0 Release — Linux x86_64 + Android arm64-v8a APK](https://github.com/bunko666-cloud/baihe/releases/tag/v0.1.0)）
- **定位**：台灣花卉系列第一彈，專為 **1 台地端伺服器對多支 Android 裝置** 的系統監控告警、PostgreSQL 19 `LISTEN/NOTIFY` 事件推播、一鍵簽核回覆與雙向端對端安全通訊打造。傳輸層採 iroh 0.35 純 Rust QUIC 穿透家用 NAT、企業 NAT 與 5G 電信 CGNAT（支援同區網 mDNS 直連與自建 `--relay-url`），應用層整合黑翅鳶 `heichiyuan-core` 混合後量子雙棘輪（`X25519 + ML-KEM-768 / XChaCha20-Poly1305`），編譯產物經 `ldd` 驗證 **0 OpenSSL / 0 libcrypto**。
- **實機五階段驗收（PostgreSQL 19.0 × 雙節點 `baihe-server`）**：裝置配對註冊 `direct` 4.50 ms；PG 19 `INSERT INTO baihe_outbox` + `NOTIFY` 觸發 50.86 ms；在線後量子直推（`critical`，`dh_step=1`）4.74 ms；手機一鍵按鈕回覆「確認收到」（`dh_step=2`）2.98 ms；目標離線自動寫入 `outbox.json`（`queued_offline`）並於重連註冊後 112.40 ms 自動補發送達（`delivered`）。
- **網頁控制台實機截圖**：[檢視台灣百合即時網頁控制台實拍](/images/baihe-console-live.png)

---

## 台灣野生動物系列・PostgreSQL 19 擴充與零信任整合系統

共用範例資料庫：[青嵐照明 qinglan-demo-company](https://github.com/bunko666-cloud/qinglan-demo-company)，虛構的 LED 燈具公司，讓寬尾鳳蝶、綠蠵龜、飛鼠、食蟹獴共用同一套資料。

姊妹範例資料庫：[澄泉居家服務 chengquan-demo-company](https://github.com/bunko666-cloud/chengquan-demo-company)，虛構的到府服務公司，讓台灣藍鵲、赤腹松鼠、石虎、台灣黑熊共用同一套資料。

### #38 台灣夜鷹（`yeying`）— PostgreSQL 日出日沒、曙暮光與經緯度時區判斷

![台灣夜鷹 yeying Logo](/images/yeying/yeying-logo.png)

![台灣夜鷹可攜版 yeying_portable Hero](/images/yeying/yeying-hero.jpg)

- **可攜版 GitHub**：[bunko666-cloud/yeying_portable](https://github.com/bunko666-cloud/yeying_portable)（[v0.1.0 Release](https://github.com/bunko666-cloud/yeying_portable/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 38 號。計算日出、日沒、太陽正午、日長與曙暮光，並由經緯度判斷時區，輸出當地時間的日出日沒。可攜版 `yeying_portable` 0.1.0 用純 SQL 與 PL/pgSQL 寫成，不用 C 擴充，也不用 PostGIS，一般角色即可安裝，代管 PostgreSQL 也能使用。先發布可攜版，C 版 `yeying` 仍在開發中，之後再發布。
- **PostgreSQL 19.0 實測**：與 C 版比對，時區在 39 個案例、100,000 筆臺灣門牌座標、20,000 筆全球點與 16 筆極區邊界點都不一致 0；日出日沒 2,401,100 筆狀態相同，最大差 0.000001192 秒。Rocky2 以 4 個連線計算 10,531,972 筆臺灣門牌座標的當地日出日沒，約 278 秒。
- **技術文章**：[台灣夜鷹可攜版 yeying_portable 0.1.0](/posts/yeying-portable-pg19-plpgsql-sun-timezone/)

### #37 灰面鵟鷹（`huimian`）— PostgreSQL 19 在每位顧客一列的陣列上計算回購、RFM 與流失

![灰面鵟鷹 huimian Logo](/images/huimian/huimian-logo.png)

![灰面鵟鷹 huimian Hero](/images/huimian/huimian-hero.jpg)

- **GitHub**：[bunko666-cloud/huimian](https://github.com/bunko666-cloud/huimian)（[v0.1.0 Release](https://github.com/bunko666-cloud/huimian/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 37 號。只吃每位顧客一列的陣列（已排序的 `timestamptz[]` 與 `numeric[]`），觀察時點 `as_of` 必填，不使用 `now()`。提供 9 個函式：距上次購買天數、期間內次數與金額、購買間隔與統計、是否回購、流失風險、RFM 打分，以及回購率聚合。期間為 `[since, as_of)`。
- **PostgreSQL 19.0 實測**：與純 SQL 參考解全量比對，1 萬位顧客 300,511 筆與長歷史 5,993,230 筆都是 0 差異；`pg_test` 6 項通過。長歷史資料上，全期陣列搭配 huimian 的近 90 天點查為 96,753 tps，SQL unnest 為 32,786 tps；分層陣列搭配石虎為 230,570 tps，因此 huimian 應搭配分層陣列使用。
- **技術文章**：[灰面鵟鷹 huimian 0.1.0](/posts/huimian-pg19-customer-repurchase-rfm/)
- **小說**：[第三十九部：結帳頁的那三秒](/novel/shanlan-checkout-three-seconds/)

### #36 綠繡眼（`lvxiuyan`）— PostgreSQL 純 SQL/plpgsql 文字圖，代管 PostgreSQL 也能用

![綠繡眼 lvxiuyan Logo](/images/lvxiuyan/lvxiuyan-logo.jpg)

![綠繡眼 lvxiuyan Hero](/images/lvxiuyan/lvxiuyan-hero.jpg)

- **GitHub**：[bunko666-cloud/lvxiuyan](https://github.com/bunko666-cloud/lvxiuyan)（[v0.1.0 Release](https://github.com/bunko666-cloud/lvxiuyan/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 36 號。全部用 SQL 和 plpgsql 寫成，不用 C，RDS、Google Cloud SQL、Azure Database for PostgreSQL 等代管 PostgreSQL 也能使用。把數字陣列畫成 9 種文字圖：走勢、火花字元、橫條、加框橫條、格子、兩種多行點陣、名稱橫條、上下鏡像點陣。可以用 CREATE EXTENSION 安裝，也可以直接執行單一腳本 lvxiuyan-standalone.sql。
- **PostgreSQL 19.0 實測**：和台灣欒樹、含笑共用的 textchart 基準比對，13 組固定資料共 5668 個區塊，numeric 陣列與 double precision 陣列都逐字元相同。回歸測試 2 個檔案全部通過。
- **技術文章**：[綠繡眼 lvxiuyan 0.1.0](/posts/lvxiuyan-pg19-plpgsql-text-chart/)

### #35 赤腹松鼠（`chifusongshu`）— PostgreSQL 19 每日對齊陣列、日期切片與 JSONB 直轉橫

![赤腹松鼠 chifusongshu Logo](/images/chifusongshu/chifusongshu-logo.png)

![赤腹松鼠 chifusongshu Hero](/images/chifusongshu/chifusongshu-hero.jpg)

![赤腹松鼠對齊後的每日陣列與石虎平均](/images/chifusongshu/chifusongshu-daily-arrays.png)

- **GitHub**：[bunko666-cloud/chifusongshu](https://github.com/bunko666-cloud/chifusongshu)（[v0.2.0 Release](https://github.com/bunko666-cloud/chifusongshu/releases/tag/v0.2.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 35 號。一個聚合 `cfs_align_agg` 把每日明細依日期對齊成陣列（同日加總，缺日補 NULL 或指定值），再依日期切片、和以日期標籤為鍵的 JSONB 互轉，並產生直轉橫模板，交給內建的 `jsonb_populate_record`、`jsonb_populate_recordset` 展開。不需要其他擴充。統計交給石虎和台灣黑熊。
- **PostgreSQL 19.0 實測（0.2.0）**：綜合演練二十七的三家門市 20 筆明細，結果和原本的日期表加 CROSS JOIN 寫法 3/3 相同；兩種 JSON 展開結果相同；40 家門市一年 20 萬筆的平行聚合啟動 4 個 worker，40/40 和不平行相同。回歸測試 11 個檔案全部通過，CI 另測從 0.1.0 升級。6 個名稱、15 個簽章。函式庫 783,080 位元組（Release 附件），`ldd` 確認 0 OpenSSL。
- **技術文章**：[赤腹松鼠 chifusongshu 0.2.0](/posts/chifusongshu-pg19-daily-aligned-arrays/)
- **小說**：[第三十七部：週報上的兩個 0](/novel/chifusongshu-weekly-zeros/)

### #34 台灣麝香貓（`shexiangmao`）— PostgreSQL 19 多維度階層計算

![台灣麝香貓 shexiangmao Logo](/images/shexiangmao/shexiangmao-logo.png)

![台灣麝香貓 shexiangmao Hero](/images/shexiangmao/shexiangmao-hero.jpg)

![麝香貓深入範例的地區與時間柱狀圖](/images/shexiangmao/shexiangmao-region-time.png)

- **GitHub**：[bunko666-cloud/shexiangmao](https://github.com/bunko666-cloud/shexiangmao)（[v0.1.0 Release](https://github.com/bunko666-cloud/shexiangmao/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 34 號。維度、成員、父子階層、量值和事實放在表裡，用 view 和 SQL 函式做子成員、階層彙總和切片。不是 MDX，也不另做立方體伺服器。
- **PostgreSQL 19.0 實測**：深入範例銷售額合計 785，數量合計 104。地區銷售額是台灣 785、北部 520、中部 95、南部 170。`shex_slice` 目前只對到成員本身，切北部是 0 筆。函式庫 416 KB，`ldd` 確認 0 OpenSSL。
- **技術文章**：[台灣麝香貓 shexiangmao 0.1.0](/posts/shexiangmao-pg19-multidimensional/)
- **小說**：[第三十六部：麝香貓的階層柱狀圖](/novel/shexiangmao-hierarchy-columns/)

### #33 台灣山羌（`shanqiang`）— PostgreSQL 19 純 Rust 已存模型評分擴充（模型入表 × 獨立 CLI）

![台灣山羌成長後的 Logo](/images/shanqiang/shanqiang-logo-growth.png)

![台灣山羌第一版 Logo](/images/shanqiang/shanqiang-logo-v1.png)

![台灣山羌 shanqiang Hero](/images/shanqiang/shanqiang-hero.jpg)

- **GitHub**：[bunko666-cloud/shanqiang](https://github.com/bunko666-cloud/shanqiang)（[v0.3.0 Release](https://github.com/bunko666-cloud/shanqiang/releases/tag/v0.3.0)，[v0.2.0](https://github.com/bunko666-cloud/shanqiang/releases/tag/v0.2.0)，第一版 [v0.1.0](https://github.com/bunko666-cloud/shanqiang/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 33 號成員。第一版只把一棵已經定好的決策樹套到一列特徵上。v0.2.0 保留決策樹，並加入邏輯迴歸、隨機森林、高斯單純貝氏、k 近鄰、k-means 指派與評估。模型是 JSON，訓練留在資料庫外面。v0.3.0 增加表 `sq_model` 和 `sq_model_predict`，查詢可以用模型名稱評分。
- **PostgreSQL 19.0 實測**：12 支 `sq_*` 全數 `IMMUTABLE + PARALLEL SAFE + STRICT`。示範樹結果仍是 `mid`。邏輯迴歸示範機率是 0.3329217229043748。從發布的 0.1.0 升級到 0.2.0 後是 12 支函式。擴充庫 3.54 MiB，CLI 1.03 MiB，`ldd` 確認 0 OpenSSL。
- **技術文章**：[台灣山羌 shanqiang 0.3.0：把模型放進表裡，查詢只叫名字](/posts/shanqiang-pg19-model-table/)，[shanqiang 0.2.0](/posts/shanqiang-pg19-stored-model-scoring/)，第一版見 [shanqiang 0.1.0](/posts/shanqiang-pg19-decision-tree/)

### #32 台灣食蟹獴（`shixiemeng`）— PostgreSQL 19 純 Rust 內部稽核、反洗錢（AML）與企業舞弊偵測引擎（15 支純函式 × 獨立 CLI）

![台灣食蟹獴 shixiemeng Logo](/images/shixiemeng/shixiemeng-logo.png)

![台灣食蟹獴 shixiemeng Hero](/images/shixiemeng/shixiemeng-hero.jpg)

- **GitHub**：[bunko666-cloud/shixiemeng](https://github.com/bunko666-cloud/shixiemeng)（[v0.2.0 Release](https://github.com/bunko666-cloud/shixiemeng/releases/tag/v0.2.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 32 號成員（系列累計 **32 隻台灣野生動物擴充、716 支函式**，補齊企業內部稽核、反洗錢決定性規則閘門與舞弊鑑識最後一道防線）。採三層純 Rust 工作區（`shixiemeng-core` + `shixiemeng-pg` 3.79 MiB + 獨立 CLI 1.42 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），金額一律採整數分（cents）守恆運算，非上班過帳採用外顯行事曆旗標且零環境時區依賴。提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `sxm_*` 純函式（非法參數統一拋出 SQLSTATE `22023`），涵蓋班佛定律第一位／第二位／前兩位數卡方與 Nigrini MAD 檢定、重複付款與拆單規避簽核（Structuring）偵測、發票連號斷層掃描、整數與貼近門檻異常、週末／假日／非上班手動過帳、關係人與二三跳循環交易、供應商與員工帳戶地址電話撞庫、異常會計分錄與逾期迴轉、交易對手付款暴衝流速、決定性 AML 規則閘門（非監理法規認證）、可解釋綜合舞弊風險評分，以及決定性貨幣單位（MUS）與風險加權稽核抽樣。
- **PostgreSQL 19.0 實測**：15 / 15 函式與獨立 CLI 位元一致（`ALL_PARITY_OK: 15/15`），8 / 8 非法輸入回傳 SQLSTATE `22023`；4-Worker 並行實測 50,000 筆班佛檢定 256.606 ms（**4.75×**）、50,000 筆拆單偵測 75.689 ms（**4.16×**）、20,000 筆綜合風險評分 90.833 ms（**3.90×**）；並於單一 SQL CTE 實測串聯 **`feishu` × `shixiemeng` × `lanfuxian` × `hufu`** 四擴充，貫通財資淨額壓縮（98.352941%、零殘差）、拆單 14,500,000 cents 與三方循環偵測、AML STR 觸發（CRITICAL、6 條規則）、綜合風險 67.7489、IFRS 9 Stage 2 ECL（TWD 451,782.4766）與後量子 ML-DSA 驗簽通過。
- **技術文章**：[台灣食蟹獴 shixiemeng 0.2.0：第 32 號台灣野生動物擴充，在 PostgreSQL 19 記憶體內完成內部稽核、反洗錢規則閘門與企業舞弊偵測引擎](/posts/shixiemeng-pg19-audit-aml-fraud/)

### #31 五色鳥（`wuseniao`）— PostgreSQL 19 純 Rust 商業定價、IFRS 15 / ASC 606 收益認列與訂閱制 SaaS 單位經濟引擎（15 支純函式 × 獨立 CLI）

![五色鳥 wuseniao Logo](/images/wuseniao/wuseniao-logo.png)

![五色鳥 wuseniao Hero](/images/wuseniao/wuseniao-hero.jpg)

- **GitHub**：[bunko666-cloud/wuseniao](https://github.com/bunko666-cloud/wuseniao)（[v0.1.0 Release](https://github.com/bunko666-cloud/wuseniao/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 31 號成員（系列累計 **31 隻台灣野生動物擴充、701 支函式**，補齊企業營收側商業定價、IFRS 15 收益認列與 SaaS 單位經濟核心）。採三層純 Rust 工作區（`wuseniao-core` + `wuseniao-pg` 3.73 MiB + 獨立 CLI 1.39 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `wsn_*` 純函式（非法參數統一拋出 SQLSTATE `22023`），涵蓋多階梯／用量定價、組合套裝零尾差分攤、促銷衝突決定性仲裁、IFRS 15 五步驟合約評估、SSP 單獨售價分攤、隨時間與時點遞延收入排程、合約資產／合約負債滾動、變動對價約束估計、追溯性銷量返利追補、跨月精確日數營收切帳，以及 MRR／ARR 變動瀑布、NRR／GRR、LTV、CAC 回收期與同期群留存曲線。
- **PostgreSQL 19.0 實測**：15 / 15 函式與獨立 CLI 位元一致（`PARITY_OK: 15/15`）；4-Worker 並行實測 50,000 筆階梯定價 87.66 ms（**4.49×**）、50,000 筆 IFRS 15 SSP 分攤 120.59 ms（**4.20×**）、20,000 筆訂閱制 MRR 瀑布 42.63 ms（**4.07×**）；並於單一 SQL CTE 實測串聯 **`wuseniao` × `huanghoudiao` × `lanfuxian` × `shuita`** 四擴充，貫通 250 席階梯報價與促銷仲裁、年度交易價格（9,075,000 分）、Q1 認列收入（USD 32,896.89）、合約負債（USD 57,853.11）、PVM 總差異（-5,603.11 USD）、IFRS 9 應收備抵（496.86 USD）與 IAS 21 新台幣合併換算（TWD 1,055,990.17）。
- **技術文章**：[五色鳥 wuseniao 0.1.0：第 31 號台灣野生動物擴充，在 PostgreSQL 19 記憶體內完成商業定價、IFRS 15 收益認列與訂閱制 SaaS 單位經濟引擎](/posts/wuseniao-pg19-pricing-ifrs15-revenue/)

### #30 台灣山椒魚（`shanjiaoyu`）— PostgreSQL 19 純 Rust 供應商評選（AHP／TOPSIS／TCO）、專案管理（CPM／PERT／EVM）與合約 SLA 引擎（15 支純函式 × 獨立 CLI）

![台灣山椒魚 shanjiaoyu Logo](/images/shanjiaoyu/shanjiaoyu-logo.png)

![台灣山椒魚 shanjiaoyu Hero](/images/shanjiaoyu/shanjiaoyu-hero.jpg)

- **GitHub**：[bunko666-cloud/shanjiaoyu](https://github.com/bunko666-cloud/shanjiaoyu)（[v0.1.0 Release](https://github.com/bunko666-cloud/shanjiaoyu/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 30 號里程碑成員（系列累計 **30 隻台灣野生動物擴充、686 支函式**，補齊企業採購招標評選、大型專案排程控制與合約 SLA 履約結算核心）。採三層純 Rust 工作區（`shanjiaoyu-core` + `shanjiaoyu-pg` 3.7 MiB + 獨立 CLI 1.3 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `sjy_*` 純函式（非法參數統一拋出 SQLSTATE `22023`），涵蓋 AHP 權重與一致性檢定、TOPSIS 供應商排序、`i128` 定點總擁有成本 TCO、供應商計分卡、多幣別／國貿條規招標正規化、關鍵路徑法 CPM（含環路偵測）、PERT 三點工期估算、實獲值管理 EVM、資源平整化尖峰分析、合約里程碑計價與保留款、分級 SLA 違約金、逾期違約金 LD、變更單衝擊、物價調整公式與供應商集中度 HHI 風險。
- **PostgreSQL 19.0 實測**：15 / 15 函式與獨立 CLI 位元一致（`PARITY_OK: 15/15`）；4-Worker 並行實測 50,000 筆供應商 TCO 37.71 ms（**4.19×**）、50,000 筆專案 EVM 60.42 ms（**4.49×**）、20,000 座 CPM 網圖 111.12 ms（**4.20×**）；並於單一 SQL CTE 實測串聯 **`shanjiaoyu` × `kuanwei` × `luxigui` × `lanfuxian`** 四擴充，貫通 AHP／TOPSIS 決標（`SUP-TW-ALPHA`）、單位 TCO（129.73 TWD）、CPM 54 天關鍵路徑、LD 扣款（2,400,000 分）、BOM 單位成本（8,729.60 TWD）、20 天前置期安全庫存（237.68 件）與 IFRS 9 ECL 準備金（14,470.56 TWD）。
- **專文介紹**：[台灣山椒魚 shanjiaoyu 0.1.0 技術介紹](/posts/shanjiaoyu-pg19-procurement-cpm-evm-sla/)

### 台灣白海豚（`baihaitun`）— PostgreSQL 19 純 Rust 跨境關稅、移轉訂價（IQR）、Pillar Two 與薪酬／稅務計算引擎（15 支純函式 × 獨立 CLI）

![台灣白海豚 baihaitun Logo](/images/baihaitun/baihaitun-logo.png)

![台灣白海豚 baihaitun Hero](/images/baihaitun/baihaitun-hero.jpg)

- **GitHub**：[bunko666-cloud/baihaitun](https://github.com/bunko666-cloud/baihaitun)（[v0.1.0 Release](https://github.com/bunko666-cloud/baihaitun/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 29 號成員（系列累計 **29 隻台灣野生動物擴充、671 支函式**，承接第 23 號寬尾鳳蝶 `kuanwei` BOM 成本、第 24 號台灣紫斑蝶 `zibandie` 碳足跡與 CBAM 及第 26 號台灣飛鼠 `feishu` 跨境資金池，補齊跨境關稅、移轉訂價與國際稅務計算層）。採三層純 Rust 工作區（`baihaitun-core` + `baihaitun-pg` 3.6 MiB + 獨立 CLI 1.3 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），以 `i128` 定點運算提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `bht_*` 純函式（非法參數統一拋出 SQLSTATE `22023`），涵蓋累進稅率、台灣勞健退法定薪酬、關稅完稅瀑布、FTA 原產地規則 RVC、OECD 移轉訂價 IQR 與 TNMM 調整、跨境扣繳稅與租稅協定、境外稅額扣抵、IAS 12 遞延所得稅、Pillar Two GloBE 15% 補充稅、營業稅留抵退稅、稅務折舊表、資本弱化 30% EBITDA 利息上限與關稅加 EU CBAM 整合試算。
- **PostgreSQL 19.0 實測**：15 / 15 函式與獨立 CLI 位元一致（`PARITY_OK: 15/15`）；4-Worker 並行實測 50,000 名員工台灣法定薪酬 93.72 ms（**4.36×**）、50,000 筆關稅完稅瀑布 66.98 ms（**4.11×**）、20,000 筆移轉訂價 IQR 26.93 ms（**3.93×**）；並於單一 SQL CTE 實測串聯 **`kuanwei` × `zibandie` × `baihaitun` × `feishu`** 四擴充，貫通 BOM 成本、CBAM 憑證、FTA ROO（63.788%）、TNMM 調整（+748,000 TWD）、Pillar Two 補充稅（2,160,000 TWD）與集團淨額結算（28.92% 效率、ZBA 現金守恆殘差 0）。
- **專文介紹**：[台灣白海豚 baihaitun 0.1.0 技術介紹](/posts/baihaitun-pg19-customs-transfer-pricing-tax/)

### 台灣藍腹鷴（`lanfuxian`）— PostgreSQL 19 純 Rust 信用風險、精算與 IFRS 9 預期信用損失（ECL）引擎（15 支純函式 × 獨立 CLI）

![台灣藍腹鷴 lanfuxian Logo](/images/lanfuxian/lanfuxian-logo.png)

![台灣藍腹鷴 lanfuxian Hero](/images/lanfuxian/lanfuxian-hero.jpg)

- **GitHub**：[bunko666-cloud/lanfuxian](https://github.com/bunko666-cloud/lanfuxian)（[v0.1.0 Release](https://github.com/bunko666-cloud/lanfuxian/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 28 號成員（系列累計 **28 隻台灣野生動物擴充、656 支函式**，承接第 19 號水獺 `shuita` 集團合併報表、第 20 號台灣狐蝠 `hufu` 後量子簽章與第 26 號台灣飛鼠 `feishu` 跨國資金池與外匯避險，補齊金融與大企業信用風險與精算風控層）。採三層純 Rust 工作區（`lanfuxian-core` + `lanfuxian-pg` 3.7 MiB + 獨立 CLI 1.5 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `lfx_*` 純函式（非法參數統一拋出 SQLSTATE `22023`），涵蓋 IFRS 9 Stage 1/2/3 分級、12 個月與全期折現 ECL、多情境機率加權 ECL、多期 Markov 遷移矩陣 `P^k`、Vasicek PiT/TTC PD 轉換、Basel III IRB 風險加權資產 RWA 與 8% 最低資本、投資組合 Credit VaR 與 64 點數值積分 Expected Shortfall、Vintage 世代違約曲線、逾期滾動率矩陣、IFRS 9 簡化法應收帳款帳齡備抵、經濟 Workout LGD、生命表 `q_x` 年金與壽險精算現值 APV、WOE × β 信用評分卡與 HHI／Gini 集中度稽核。PG 19.0 實測 4-Worker 平行加速 `lfx_ecl_loan` 50,000 筆 86.92 ms（3.07×）、`lfx_basel_rwa` 50,000 筆 94.47 ms（3.41×）、`lfx_markov_transition` 10,000 組 5 期遷移 67.40 ms（2.79×），15/15 函式 PG 與 CLI 100% 位元一致，並以單一 SQL CTE 實測串通 `feishu` × `shuita` × `lanfuxian` × `hufu` 四擴充跨國風控閉環。
- **專文介紹**：[台灣藍腹鷴 lanfuxian 0.1.0：在 PostgreSQL 19 記憶體內完成 IFRS 9 預期信用損失、Basel III IRB 風險加權資產與 Vasicek Credit VaR，四擴充單一 SQL CTE 貫通跨國信用風控閉環](/posts/lanfuxian-pg19-credit-risk-ifrs9-ecl/)

### 台灣熊鷹（`xiongying`）— PostgreSQL 19 純 Rust 製造 SPC 良率、Weibull 可靠度與產線排程引擎（15 支純函式 × 獨立 CLI）

![台灣熊鷹 xiongying Logo](/images/xiongying/xiongying-logo.png)

![台灣熊鷹 xiongying Hero](/images/xiongying/xiongying-hero.jpg)

- **GitHub**：[bunko666-cloud/xiongying](https://github.com/bunko666-cloud/xiongying)（[v0.1.0 Release](https://github.com/bunko666-cloud/xiongying/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 27 號成員（系列累計 **27 隻台灣野生動物擴充、641 支函式**，承接第 23 號寬尾鳳蝶 `kuanwei` BOM 成本、第 24 號台灣紫斑蝶 `zibandie` 碳足跡／CBAM 與第 25 號綠蠵龜 `luxigui` 庫存派車，補齊台灣製造與半導體業最硬核的工廠現場層）。採三層純 Rust 工作區（`xiongying-core` + `xiongying-pg` 3.7 MiB + 獨立 CLI 1.3 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `xy_*` 純函式（非法輸入統一拋出 SQLSTATE `22023`），涵蓋製程能力 Cp／Cpk／Pp／Ppk／Cpm 與預期不良率 PPM、Xbar-R（n=2 至 10）、時變界線 EWMA、雙側 CUSUM、Western Electric Rules 1 至 4、設備綜合效率 OEE、右設限兩參數 Weibull 擬合與條件剩餘壽命 RUL、MTBF／MTTR 卡方 95% 信賴區間、Johnson 雙機最佳排程、SPT／EDD／WSPT／CR 單機派工、RPW 產線平衡（含 DAG 環路偵測）、六標準差 DPMO／RTY 與報廢碳排財務衝擊。PG 19.0 實測 4-Worker 平行加速 `xy_capability` 50,000 批 114.62 ms（4.70×）、`xy_weibull_fit` + `xy_weibull_rul` 10,000 台 39.92 ms（4.09×）、`xy_flowshop_johnson` 10,000 組 46.43 ms（3.90×），15/15 函式 PG 與 CLI 100% 位元一致，並以單一 SQL CTE 實測串通 `kuanwei` × `xiongying` × `luxigui` × `zibandie` 四擴充工廠閉環。
- **專文介紹**：[台灣熊鷹 xiongying 0.1.0：在 PostgreSQL 19 記憶體內完成 SPC 良率管制、右設限 Weibull 剩餘壽命與產線最佳排程，四擴充單一 SQL CTE 貫通智慧工廠閉環](/posts/xiongying-pg19-spc-weibull-scheduling/)

### 台灣飛鼠（`feishu`）— PostgreSQL 19 純 Rust 企業資金管理與財資引擎擴充套件（15 支純函式 × 獨立 CLI）

![台灣飛鼠 feishu Logo](/images/feishu/feishu-logo.png)

![台灣飛鼠 feishu Hero](/images/feishu/feishu-hero.jpg)

- **GitHub**：[bunko666-cloud/feishu](https://github.com/bunko666-cloud/feishu)（[v0.2.0 Release](https://github.com/bunko666-cloud/feishu/releases/tag/v0.2.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 26 號成員（系列累計 **26 隻、626 支函式**，承接第 18 號黃喉貂 `huanghoudiao` EPM 預算、第 19 號水獺 `shuita` 集團合併 IAS 21 與第 20 號台灣狐蝠 `hufu` 後量子簽章，補齊 CFO 視角財資管理最後一塊拼圖）。採三層純 Rust 工作區（`feishu-core` + `feishu-pg` 3.8 MiB + 獨立 CLI 1.7 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 **0 OpenSSL**），內建 `i128` 六位小數定點守恆算術（`SCALE = 1,000,000`）。提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `fs_*` 純函式（非法輸入一律回傳 SQLSTATE `22023`），涵蓋 13 週滾動現金流與短融缺口、營運資金 CCC 與流動性覆蓋天數、零餘額歸集（ZBA）跨子公司掃帳守恆、多幣別多邊淨額結算、名義資金池最大餘數法零尾差利息分攤、多幣別匯率曝險矩陣與遠期外匯 MTM、IFRS 9 避險有效性（80%–125% 門檻／OCI 與 P&L 拆解）、匯率情境壓力 VaR、債券定價／久期／凸性／DV01 與 Newton-Raphson YTM、循環信用額度承諾費成本，以及 IFRS 16 租賃負債與 ROU 零尾差歸零攤銷。PG 19.0 實測 4-Worker 平行加速 `fs_cash_pool_zba` 10,000 組 43.04 ms（3.86×）、`fs_bond_pricing` 50,000 檔 131.69 ms（3.49×）、`fs_ifrs16_schedule` 10,000 份 369.54 ms（4.31×），15/15 函式 PG 與 CLI 100% 位元一致，並以單一 SQL CTE 實測串通 `huanghoudiao` × `shuita` × `feishu` × `hufu` 四套擴充零殘差閉環（多邊淨額壓縮 83.89%、名義資金池 90 天淨省息 +463,931.51 TWD、IFRS 9 抵銷率 98.04%、後量子 ML-DSA 驗簽通過）。
- **專文介紹**：[台灣飛鼠 feishu 0.2.0：在 PostgreSQL 19 記憶體內完成 13 週現金流、ZBA 資金池、多邊淨額結算、IFRS 9 避險與 IFRS 16 租賃攤銷，四擴充單一 SQL CTE 補齊 CFO 財資閉環](/posts/feishu-pg19-corporate-treasury/)

### 綠蠵龜（`luxigui`）— PostgreSQL 19 純 Rust 庫存優化、ABC/XYZ、多倉調撥與台灣多站 CVRP 配送路徑擴充套件（15 支純函式 × 獨立 CLI）

![綠蠵龜 luxigui Logo](/images/luxigui/luxigui-logo.png)

![綠蠵龜 luxigui Hero](/images/luxigui/luxigui-hero.jpg)

- **GitHub**：[bunko666-cloud/luxigui](https://github.com/bunko666-cloud/luxigui)（[v0.2.0 Release](https://github.com/bunko666-cloud/luxigui/releases/tag/v0.2.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 25 號成員（系列累計 25 款、611 支函式，銜接第 23 號寬尾鳳蝶 `kuanwei` MRP、第 24 號台灣紫斑蝶 `zibandie` Scope 3 貨運碳排與第 18 號黃喉貂 `huanghoudiao` 財務差異瀑布）。採三層純 Rust 工作區（`luxigui-core` + `luxigui-pg` 4.0 MiB + 獨立 CLI 1.6 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 0 OpenSSL），內建 `i128` 定點守恆算術（`SCALE = 1,000,000`）。提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `lxg_*` 純函式（非法輸入一律回傳 SQLSTATE `22023`），涵蓋 Acklam 精確逆常態安全庫存與 ROP、Wilson EOQ、`(s, Q)` 與 `(R, S)` 補貨政策、ABC/XYZ 九格矩陣、FIFO/FEFO 批次庫齡與效期風險、存貨週轉與 DIO、最低成本多倉調撥（嚴格庫存守恆）、缺貨優先／交期／最大餘數比例分攤、WGS-84 Haversine、Clarke-Wright Savings + 2-opt CVRP（直出 ISO 14083 載重延噸公里 `total_tonne_km`）、路徑 ETA、重量容積 FFD 裝載、長鞭效應與供應商 HHI 風險分數。PG 19.0 實測 4-Worker 並行加速 `lxg_safety_stock` 50,000 SKUs 81.053 ms（4.12×）、`lxg_rebalance_warehouses` 10,000 網路 59.610 ms（4.36×）、`lxg_vrp_clarke_wright` 2,000 批次台灣 15 站 27.877 ms（3.82×），15/15 函式 PG 與 CLI 100% 位元一致，並以單一 SQL CTE 實測串通 `kuanwei` × `luxigui` × `zibandie` × `huanghoudiao` 四套擴充零殘差閉環（VRP 省里程 50.41%、總成本降 43.71%）。
- **專文介紹**：[綠蠵龜 luxigui 0.2.0：在 PostgreSQL 19 記憶體內完成安全庫存、多倉調撥與台灣多站 CVRP 路徑規劃，四擴充單一 SQL CTE 打通供應鏈成本與碳排閉環](/posts/luxigui-pg19-inventory-rebalance-vrp/)

### 台灣紫斑蝶（`zibandie`）— PostgreSQL 19 純 Rust 組織碳盤查（ISO 14064-1）、多階 BOM 產品碳足跡（ISO 14067）、EU CBAM 與台灣碳費聯算擴充套件（15 支純函式 × 獨立 CLI）

![台灣紫斑蝶 zibandie Logo](/images/zibandie-logo.png)

![台灣紫斑蝶 zibandie Hero](/images/zibandie-hero.jpg)

- **GitHub**：[bunko666-cloud/zibandie](https://github.com/bunko666-cloud/zibandie)（[v0.1.0 Release](https://github.com/bunko666-cloud/zibandie/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 24 號成員（系列累計 24 款，與第 23 號寬尾鳳蝶 `kuanwei` 共用多階 BOM DAG 組成「成本 × 碳足跡 / CBAM」雙蝶連線）。採三層純 Rust 工作區（`zibandie-core` + `zibandie-pg` 4.0 MB + 獨立 CLI 1.5 MB，`pgrx 0.19.5`，經 `ldd` 驗證 0 OpenSSL），內建 100% `i128` 定點毫克級運算引擎（`SCALE = 1,000,000`，零浮點漂移）。提供 15 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `zbd_*` 純函式（非法輸入一律回傳 SQLSTATE `22023`），涵蓋 IPCC AR6 GWP100、Scope 1/2 雙重報告（T-REC / PPA 自動封頂）與 Scope 3 彙總、多階 BOM 碳足跡與熱點 Pareto、聯產品零殘差最大餘數分攤、2026 EU CBAM 與台灣碳費折抵聯算、集團碳邊界與 LMDI 三因子零殘差歸因、PCAF DQR 與 IPCC 95% 誤差傳播。PG 19.0 實測 50,000 SKUs 4-Worker 並行查詢 `zbd_bom_pcf` 477.195 ms（加速 4.64×）、50,000 筆 `zbd_cbam_calc` 99.914 ms（加速 4.62×）、10,000 組 `zbd_lmdi_bridge` 48.726 ms（加速 4.73×），PG 與 CLI 100% 位元一致，並以單一 SQL CTE 實測串通 `kuanwei` × `zibandie` × `huanghoudiao` × `shuita` 四套擴充零尾差對齊。
- **專文介紹**：[台灣紫斑蝶 zibandie 0.1.0：在 PostgreSQL 19 記憶體內完成 ISO 14064-1 碳盤查、多階 BOM 碳足跡、EU CBAM 與台灣碳費聯算，雙蝶直連四擴充財會核心](/posts/zibandie-pg19-esg-carbon-cbam/)

### 寬尾鳳蝶（`kuanwei`）— PostgreSQL 19 純 Rust 多階 BOM 展算、四桶標準成本滾算、分期 MRP 淨需求與製造差異拆解擴充套件（14 支純函式 × 獨立 CLI）

![寬尾鳳蝶 kuanwei Logo](/images/kuanwei-logo.png)

![寬尾鳳蝶 kuanwei Hero](/images/kuanwei-hero.jpg)

- **GitHub**：[bunko666-cloud/kuanwei](https://github.com/bunko666-cloud/kuanwei)（[v0.2.0 Release](https://github.com/bunko666-cloud/kuanwei/releases/tag/v0.2.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 23 號成員（銜接第 18 號黃喉貂 `huanghoudiao` 與第 19 號水獺 `shuita`，補齊企業製造核心拼圖）。採三層純 Rust 工作區（`kuanwei-core` + `kuanwei-pg` 4.1 MiB + 獨立 CLI 1.8 MiB，`pgrx 0.19.5`，經 `ldd` 驗證 0 OpenSSL），內建 100% `i128` 定點精確運算引擎（`SCALE = 1_000_000`，零 IEEE-754 浮點漂移）。提供 14 支全數 `IMMUTABLE + PARALLEL SAFE + STRICT` 的 `kw_*` 純函式（非法輸入一律回傳 SQLSTATE `22023`），涵蓋 DFS 循環環路偵測、Kahn 低階碼、多階 BOM 展算與彙總（生效／失效日、`additive`／`yield` 損耗、虛擬件穿透）、反向母件追蹤、ECN 版本比對、自底向上四桶（材料／人工／製費／委外）雙層（本階／下階）標準成本滾算、漲價／匯率 What-If 敏感度與毛利侵蝕試算、依低階碼分期 MRP 淨需求（L4L／FOQ／MOQ+倍數、前置時間倒推）、RCCP 產能瓶頸檢核、PPV／量差／良率／途程差異精確恆等拆解、替代料分配與稽核級成本拆解樹。PG 19.0 實測 50,000 筆多階 SKU 4-Worker 平行查詢 `kw_cost_rollup` 431.025 ms（對比單核 2,034.760 ms，加速 4.72×）、`kw_explode` 230.219 ms（加速 4.58×），PG 與 CLI 輸出 100% 位元一致，並以單一 SQL CTE 實測串通 `kuanwei` × `huanghoudiao` × `shuita` 三套擴充零尾差對齊。
- **專文介紹**：[寬尾鳳蝶 kuanwei 0.2.0：在 PostgreSQL 19 記憶體內完成多階 BOM 展算、四桶標準成本滾算、分期 MRP 淨需求與三擴充財會直連](/posts/kuanwei-pg19-bom-cost-rollup-mrp/)

---

### 鳶 XMPP（`yuan-xmpp`）— 整合台灣狐蝠、大冠鷲與黑翅鳶的純 Rust 零信任企業防詐 XMPP 伺服器與用戶端

![鳶 XMPP yuan-xmpp Logo](/images/yuan-xmpp-logo.png)

- **GitHub**：[bunko666-cloud/yuan-xmpp](https://github.com/bunko666-cloud/yuan-xmpp)（[v0.1.0 Release](https://github.com/bunko666-cloud/yuan-xmpp/releases/tag/v0.1.0)）
- **定位**：整合系統（非 PostgreSQL 擴充套件，台灣野生動物擴充家族維持 22 隻），把第 20 號台灣狐蝠 `hufu`、第 21 號大冠鷲 `daguanjiu` 與第 22 號黑翅鳶 `heichiyuan` 串成一套可實際收發訊息的零信任企業防詐通訊系統。純 Rust 零 OpenSSL 三 crate：`yuan-xmpp-proto`（RFC 6120 stanza 與 `urn:tw-wildlife:daguanjiu:1`、`urn:tw-wildlife:heichiyuan:1` 擴充命名空間）、`yuan-xmpp-server`（5.3 MiB，RFC 6120 TCP 5222 與 RFC 7395 WebSocket 5280，SASL `DGJ-CERT` 憑證登入，零明文路由，後端直連 PostgreSQL 19.0 三擴充）、`yuan-xmpp-client`（2.3 MiB，三窗格 `ratatui` TUI、腳本化 CLI 與本機零 CDN 桌面 Web GUI，私鑰與雙棘輪狀態留在本機）。真實 TCP XMPP × PostgreSQL 19.0 七大防詐場景端到端實測 160.52 ms 全數通過，資料庫 6 筆封存訊息明文命中 0 筆。
- **專文介紹**：[零信任企業防詐通訊三部曲：大冠鷲 daguanjiu、黑翅鳶 heichiyuan 與鳶 XMPP yuan-xmpp 整合實戰](/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/)

---

### 黑翅鳶（`heichiyuan`）— PostgreSQL 19 純 Rust 後量子混合雙棘輪、群組 Sender Keys、防重放與對話雜湊鏈擴充套件（16 支函式 × 獨立 CLI／TUI）

![黑翅鳶 heichiyuan Logo](/images/heichiyuan-logo.png)

- **GitHub**：[bunko666-cloud/heichiyuan](https://github.com/bunko666-cloud/heichiyuan)（[v0.1.0 Release](https://github.com/bunko666-cloud/heichiyuan/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 22 號成員（與第 21 號大冠鷲組成雙猛禽零信任防線），與第 20 號台灣狐蝠 `hufu`、第 21 號大冠鷲 `daguanjiu` 組成企業零信任三部曲。純 Rust 零 OpenSSL 三 crate（`heichiyuan.so` 4.6 MiB + CLI 含三窗格 TUI 2.0 MiB），提供 16 支全數 `PARALLEL SAFE` 的 `hcy_*` 函式（10 支 `IMMUTABLE` + 6 支 `VOLATILE`），涵蓋 `X25519 + ML-KEM-768` 後量子混合握手、前向保密與入侵後自癒的雙棘輪（亂序跳過金鑰用後即清）、群組 Sender Keys 與離職世代輪替、128-bit 滑動視窗防重放與 `missing_seqs` 缺口偵測、大檔分片與倒序重組，以及 BLAKE3 對話雜湊鏈；載荷採標準化 `hcy-v1` JSON／base64url 格式，可直接放入 XMPP stanza。PG 19.0 實測 10,000 列 `hcy_chunk_reassemble` 4-Worker 平行查詢 59.899 ms（對比單工 167.368 ms，加速 2.79 倍）。
- **專文介紹**：[零信任企業防詐通訊三部曲：大冠鷲 daguanjiu、黑翅鳶 heichiyuan 與鳶 XMPP yuan-xmpp 整合實戰](/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/)

---

### 大冠鷲（`daguanjiu`）— PostgreSQL 19 純 Rust 後量子混合企業 CA、CRL 撤銷、防冒名指令與 M-of-N 多簽擴充套件（14 支函式 × 獨立 CLI／TUI）

![大冠鷲 daguanjiu Logo](/images/daguanjiu-logo.png)

- **GitHub**：[bunko666-cloud/daguanjiu](https://github.com/bunko666-cloud/daguanjiu)（[v0.1.0 Release](https://github.com/bunko666-cloud/daguanjiu/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 21 號成員（承接第 20 號台灣狐蝠 `hufu` 的後量子混合簽章，建立企業身分信任鏈）。純 Rust 零 OpenSSL 三 crate（`daguanjiu.so` 5.0 MiB + CLI 含三窗格 TUI 2.3 MiB），提供 14 支全數 `PARALLEL SAFE` 的 `dgj_*` 函式（8 支 `IMMUTABLE` + 6 支 `VOLATILE`），涵蓋 `Ed25519 + ML-DSA-65` 企業 Root CA、成員憑證簽發與驗證、版本化簽章 CRL 撤銷名單、防冒名指令簽章與驗證（`dgj_verify_directive`）、M-of-N 多簽提案與驗證（`dgj_proposal_verify`，檢查門檻、角色、金額上限與重複簽核），以及 BLAKE3 防竄改稽核雜湊鏈。PG 19.0 實測 1,000 列 `dgj_verify_cert` 4-Worker 平行查詢 80.263 ms（對比單工 246.845 ms，加速 3.08 倍）。
- **專文介紹**：[零信任企業防詐通訊三部曲：大冠鷲 daguanjiu、黑翅鳶 heichiyuan 與鳶 XMPP yuan-xmpp 整合實戰](/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/)

---

### 台灣狐蝠（`hufu`）— PostgreSQL 19 純 Rust 抗誤用 AEAD、BLAKE3 盲索引、後量子混合信封與混合簽章引擎（18 支函式 × 獨立 CLI）

![台灣狐蝠 hufu Logo](/images/hufu-logo.jpg)

![台灣狐蝠 hufu 主圖](/images/hufu-hero.jpg)

- **GitHub**：[bunko666-cloud/hufu](https://github.com/bunko666-cloud/hufu)（[v0.1.0 Release](https://github.com/bunko666-cloud/hufu/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 20 號成員（承接第 19 號水獺 `shuita` 的跨國集團合併底稿，補上跨國資料加密與安全通訊）。採三層純 Rust 工作區（`hufu-core` + `hufu-pg` 5.3 MiB + 獨立 CLI 1.9 MiB，`pgrx 0.19.5`，零 OpenSSL 依賴），提供 18 支全數 `PARALLEL SAFE` 的 `hfu_*` 函式（11 支 `IMMUTABLE` + 7 支使用 CSPRNG 的 `VOLATILE`），涵蓋 `XChaCha20-Poly1305` 與 `AES-256-GCM-SIV` 欄位級 AEAD（強制綁定 AAD 防止跨列搬移、`HFU1` 版本化標頭與 `kid` 金鑰輪替 `hfu_aead_rewrap`）、BLAKE3 帶金鑰盲索引、HKDF-SHA256、Argon2id、`X25519 + ML-KEM-768`（NIST FIPS 203）後量子混合信封、`Ed25519 + ML-DSA-65`（NIST FIPS 204）後量子混合簽章，以及 BLAKE3 防竄改稽核雜湊鏈。PG 19.0 實測 10,000 列 `hfu_aead_decrypt` 4-Worker 平行查詢 12.030 ms（對比單工 22.840 ms，加速 1.90 倍），並以一條 SQL 完成 `shuita` × `hufu` 合併底稿封裝、簽章、驗章、開封與稽核鏈驗證。
- **專文介紹**：[台灣狐蝠 hufu 0.1.0：在 PostgreSQL 19 記憶體內完成抗誤用 AEAD、BLAKE3 盲索引與後量子混合信封簽章](/posts/hufu-pg19-pqc-hybrid-crypto-aead-blind-index/) · [技術小說《第二十部：跨海夜航的密文》](/novel/hufu-night-flight-across-borders/)

---

### 水獺（`shuita`）— PostgreSQL 19 純 Rust 集團合併報表、IAS 21 外幣換算、股權權益與公司間內部交易沖銷引擎（12 支純函式 × 獨立 CLI）

![水獺 shuita Logo](/images/shuita-logo.jpg)

![水獺（shuita）PostgreSQL 19 集團合併報表與 IAS 21 外幣換算擴充](/images/shuita-hero.jpg)

- **GitHub**：[bunko666-cloud/shuita](https://github.com/bunko666-cloud/shuita)（[v0.1.0 Release](https://github.com/bunko666-cloud/shuita/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 19 號成員（與第 18 號黃喉貂 `huanghoudiao` 形成「單體規劃與互惠分攤 → 集團法定合併與外幣換算」黃金雙打）。採三層純 Rust 工作區（`shuita-core` + `shuita-pg` 3.7 MiB + 獨立 CLI 1.5 MiB，`pgrx 0.19.5`，零外部依賴），提供 12 支全數 `IMMUTABLE` + `PARALLEL SAFE` + `STRICT` 純函式（`sht_*`），涵蓋多層交叉持股有效權益求解（直接＋間接持股與少數股權 NCI）、IAS 21 歷史／平均／期末三軌外幣換算與累積換算調整數（CTA）、公司間內部往來對帳與沖銷（`sht_ic_eliminate`，可於單條 SQL 直接承接 `huanghoudiao` 的 `hhd_allocate_reciprocal` 結果並確保借貸差額與守恆誤差皆為 `0.0`）、存貨未實現內部損益（UPII）沖銷、母公司投資成本與子公司權益沖銷（含商譽與 NCI 拆解）、以及試算表四柱合併工作底稿。PG 19.0 實測 50,000 筆 IAS 21 外幣換算 4-Worker 平行查詢 59.131 ms（對比單工 267.445 ms，加速 4.52 倍）。
- **專文介紹**：[水獺 shuita 0.1.0 × 黃喉貂 huanghoudiao：純 Rust PostgreSQL 19 集團合併報表、IAS 21 外幣換算、公司間沖銷與互惠分攤單條 SQL 實戰](/posts/shuita-pg19-group-consolidation-ias21-huanghoudiao-reciprocal/) · [技術小說《第十九部：合併工作底稿上少掉的那條匯差》](/novel/shuita-the-missing-fx-line/)

---

### 黃喉貂（`huanghoudiao`）— PostgreSQL 19 純 Rust 企業預算規劃、互惠分攤聯立方程、PVM／FX 差異橋接與鎖定回推引擎（14 支純函式 × 獨立 CLI）

![黃喉貂 huanghoudiao Logo](/images/huanghoudiao-logo.jpg)

![黃喉貂（huanghoudiao）PostgreSQL 19 企業預算規劃、互惠分攤與差異橋接擴充](/images/huanghoudiao-hero.jpg)

- **GitHub**：[bunko666-cloud/huanghoudiao](https://github.com/bunko666-cloud/huanghoudiao)（[v0.1.0 Release](https://github.com/bunko666-cloud/huanghoudiao/releases/tag/v0.1.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 18 號成員（EPM／FP&A 單體規劃與管理會計引擎）。採三層純 Rust 工作區（`huanghoudiao-core` + `huanghoudiao-pg` 3.9 MiB + 獨立 CLI 1.4 MiB，`pgrx 0.19.5`，零外部依賴），提供 14 支全數 `IMMUTABLE` + `PARALLEL SAFE` + `STRICT` 純函式（`hhd_*`），涵蓋有號財務科目階層捲上與比率重算、最大餘額法（Hamilton）零元差精準尾差分配、多層瀑布式分攤、雙向互惠服務部門聯立方程組求解（`hhd_allocate_reciprocal`）、價量組合（PVM）與匯率（FX）四因子差異橋接、自上而下鎖定儲存格比例回推（Top-down Lock Spread）、多版本 What-If 情境試算與會計年度滾動彙總。PG 19.0 實測 50,000 筆 4-Worker 平行查詢 15.702 ms（對比單工 27.770 ms）。
- **專文介紹**：[黃喉貂 huanghoudiao 0.1.0：純 Rust PostgreSQL 19 企業預算規劃、互惠分攤與差異橋接引擎](/posts/huanghoudiao-pg19-epm-planning-allocation-variance/) · [技術小說《第十八部：預算表裡多出來的那兩塊錢》](/novel/huanghoudiao-two-dollars-in-the-budget/)

---

![台灣畫眉 huamei 與朱䴉 zhuhuan 同枝合唱](/images/huamei-zhuhuan-duet-hero.jpg)

### 朱䴉（`zhuhuan`）— PostgreSQL 19 純 Rust 簡體中文斷詞、清華 THUOCL 11 領域詞庫、原生 GIN 與 Okapi BM25F（22 支純函式 × 獨立多核 CLI）

![朱䴉 zhuhuan Logo](/images/zhuhuan-logo.jpg)

![朱䴉（zhuhuan）PostgreSQL 19 簡體中文斷詞與 BM25F 擴充](/images/zhuhuan-hero.jpg)

- **GitHub**：[bunko666-cloud/zhuhuan](https://github.com/bunko666-cloud/zhuhuan)（[v0.2.1 Release](https://github.com/bunko666-cloud/zhuhuan/releases/tag/v0.2.1)）
- **定位**：與台灣畫眉（`huamei`）一繁一簡互為鏡像的純簡體中文 PostgreSQL 19 擴充（三層純 Rust 工作區：`zhuhuan-core` + `zhuhuan-pg` 6.6 MiB + 獨立 CLI 4.2 MiB，`pgrx 0.19.5`，零外部搜尋叢集與系統依賴）。100% 寬鬆開源語料（MIT／Apache-2.0），內嵌 `fxsjy/jieba` 與清華大學 `THUOCL` 11 大領域詞庫合併後的 475,840 筆簡體中文詞頻詞典（2.61 MiB gzip），並自 `v0.2.0` 起全面去 OpenCC（100% 零 OpenCC），改採 Unicode 18.0.0 Unihan 基礎字表、語料驅動一對多消歧（2,815 組 TS）與 591 組經稽核之 13 領域兩岸純詞彙對齊（575 組 TW2S，通過 PG 19.0 32/32 往返精準驗證）。提供 22 支全數 `IMMUTABLE` + `PARALLEL SAFE` + `STRICT` 純函式，涵蓋繁轉簡（`zhuhuan_t2s`）、台灣→大陸慣用語對齊（`zhuhuan_tw2s`）、DAG 三模式分詞、短語／鄰近度／前綴／同義詞 `tsquery`、多欄位加權 BM25F、逐詞得分解釋與原文位移無損 `<mark>` 摘要。PG 19.0 實測 5,000 筆 GIN + BM25 Top-10 精排 0.869 ms（`Bitmap Index Scan` 0.031 ms）、30,000 筆 4-Worker 平行查詢 328.801 ms（對比單核 394.041 ms），獨立 CLI 以簡體查詢跨語系檢索本部落格 117 篇繁體文章 383.91 ms。
- **專文介紹**：[朱䴉 zhuhuan 0.1.0：純 Rust PostgreSQL 19 簡體中文斷詞、清華 THUOCL 11 領域詞庫、原生 GIN 與 Okapi BM25F](/posts/zhuhuan-pg19-sc-chinese-tokenizer-bm25/)

---

### 台灣畫眉（`huamei`）— PostgreSQL 19 純 Rust 繁體中文斷詞、原生 GIN 全文檢索、Okapi BM25 精排與獨立 CLI（22 支純函式 × 獨立多核 CLI）

![台灣畫眉 huamei Logo](/images/huamei-logo.jpg)

![台灣畫眉（huamei）PostgreSQL 19 台灣繁體中文斷詞與 BM25F 擴充](/images/huamei-hero.jpg)

- **GitHub**：[bunko666-cloud/huamei](https://github.com/bunko666-cloud/huamei)（[v0.2.1 Release](https://github.com/bunko666-cloud/huamei/releases/tag/v0.2.1)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 16 號成員。採三層純 Rust 原生架構（`huamei-core` + `huamei-pg` 4.8 MiB + 獨立 CLI 2.3 MiB，`pgrx 0.19.5`，零外部搜尋叢集與系統依賴），內嵌 162,325 筆台灣繁體正規化詞典（849.1 KiB gzip），並自 `v0.2.0` 起全面去 OpenCC（100% 零 OpenCC），改採 Unicode 18.0.0 Unihan 基礎字表、語料驅動一對多消歧（3,143 組 ST）與 591 組經稽核之 13 領域兩岸純詞彙對齊（581 組 S2TW，含 77 組歷史音譯修正，通過 PG 19.0 32/32 往返精準驗證）。提供 22 支全數 `IMMUTABLE` + `PARALLEL SAFE` + `STRICT` 純函式，涵蓋繁簡與台灣異體字正規化（`臺→台`、`裏→裡`、`爲→為`）、DAG 三模式斷詞（`accurate` / `search` / `full`）與單次查詢 `custom_dict`、`GENERATED ALWAYS AS (...) STORED` 原生 `GIN` 索引橋接、Okapi BM25 精排、原文位移無損 `<mark>` 摘要高亮、關鍵字萃取、餘弦相似度與嚴格 `opts` 防呆（SQLSTATE `22023`）。PG 19.0 實測 5,000 篇 GIN + BM25 + 摘要 0.585 ms（`Bitmap Index Scan` 0.019 ms）、30,000 篇 4-Worker 平行查詢 264.457 ms（對比單核 447.729 ms）、PG 與 CLI 100% 位元一致，獨立 CLI 掃描本部落格 117 篇長文 BM25 全文檢索 300.2 ms。
- **專文介紹**：[台灣畫眉 huamei 0.1.0：純 Rust PostgreSQL 19 繁體中文斷詞、原生 GIN 全文檢索、Okapi BM25 精排與獨立 CLI](/posts/huamei-pg19-tw-chinese-tokenizer-bm25/)

---

### 領角鴞（`lingjiaoxiao`）— PostgreSQL 19 純 Rust 記憶體內 PDF 與 Excel／CSV 解析、清洗、去浮水印與報表直出擴充套件（24 支純函式 × 獨立多核 CLI）

![領角鴞 lingjiaoxiao Logo](/images/lingjiaoxiao-logo.jpg)

- **GitHub**：[bunko666-cloud/lingjiaoxiao](https://github.com/bunko666-cloud/lingjiaoxiao)（[v0.2.0 Release](https://github.com/bunko666-cloud/lingjiaoxiao/releases/tag/v0.2.0)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 15 號成員（系列累計 15 款）。比照第 14 號成員八色鳥 `baseniao`，刻意採純 Rust 原生架構（`pgrx 0.19.5` + `lopdf` + `png` + `flate2` + `sha2`，零外部 C 函式庫依賴），無 PL/pgSQL 可攜版。提供 16 支 `IMMUTABLE STRICT PARALLEL SAFE` 純函式，涵蓋 PDF 體檢與純掃描頁偵測、文字清洗與鍵值擷取、浮水印偵測與物件樹移除、Metadata 淨化、切頁合併，以及原生文字／表格／多節報表成頁與 SHA-256 戳記；可直接與八色鳥 `baseniao` 串接，單條 SQL 將 `okabe_ito`／`viridis` PNG 圖表嵌入 PDF 輸出。`v0.1.1` 進一步將純 Rust 核心拆為 `lingjiaoxiao-core`，補齊空密碼加密 PDF 自動解密、`/ToUnicode` CMap 解碼與多串流安全序列化，並提供與 PG 19.0 100% 位元一致的獨立單檔 `lingjiaoxiao` CLI（全 16 支子命令、stdin/stdout 管線與多核遞迴 `batch` 批次目錄處理）。通過 `cargo test --workspace` 15/15、PG 19.0 8/8 核心驗證組、`GENERATED ALWAYS AS (...) STORED` 與 1,000 份 PDF 4 Workers 平行查詢 33.183 ms（對比單工 114.994 ms）實測。`v0.2.0` 進一步擴展辦公室文件處理能力，新增 Group E 8 支純 Rust Excel（`.xlsx`）與 CSV 函式（`calamine` + `rust_xlsxwriter` + `encoding_rs`，累計 24 支 `IMMUTABLE / PARALLEL SAFE` 純函式）：支援 Big5／UTF-8 BOM／UTF-16 自動偵測修復、CJK 自動欄寬與凍結窗格 `.xlsx` 生成、多表合併、A1 座標儲存格比對，並可於單條 SQL 內嵌 `baseniao v0.2.0` PNG 圖表與 TWQR 碼；PDF 同步升級 90°／270° 橫向圖表頁保護、Form XObject 內層字樣掃描、嚴格 `--opts` 鍵名防呆（SQLSTATE `22023`）與 CLI `-p`／`--pattern` 參數，PG 19.0 1,000 筆 `.xlsx` 4 Workers 平行查詢 117.820 ms（對比單工 451.595 ms，加速 3.83×），獨立 CLI 200 檔批次實測 `xlsx-to-csv` 6 ms、`csv-clean` 5 ms、`strip-watermarks -p` 13 ms，與 PG 19.0 100% SHA-256 一致。
- **專文介紹**：[領角鴞 lingjiaoxiao 0.1.0：純 Rust PostgreSQL 19 記憶體內 PDF 解析、去浮水印、淨化與原生成頁擴充](/posts/lingjiaoxiao-pg19-pure-rust-pdf-pipeline/)

---

### 八色鳥（`baseniao`）— PostgreSQL 19 純 Rust 記憶體內 SVG／PNG 繪圖、影像 EXIF 隱私清理／pHash 與 QR／條碼／TWQR 擴充套件（29 支純函式 × 獨立多核 CLI）

- **GitHub**：[bunko666-cloud/baseniao](https://github.com/bunko666-cloud/baseniao)（[v0.2.1 Release](https://github.com/bunko666-cloud/baseniao/releases/tag/v0.2.1) · [CLI 操作手冊](https://github.com/bunko666-cloud/baseniao/blob/main/docs/CLI_GUIDE.md)）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 14 號成員（專責圖表、影像與圖碼）。`v0.2.1` 改採內嵌子集化壓縮的更紗黑體 Mono（Sarasa Mono TC Regular + Bold，完整收錄 20,992 個漢字），正體中文與簡體中文圖表及浮水印皆可零系統字型相依直接出圖。採純 Rust 3-crate 架構（`baseniao-core` + `baseniao-pg` + `baseniao-cli`，`pgrx 0.19.5`、零外部 C 與系統字型依賴），無 PL/pgSQL 可攜版。提供 **29 支 `IMMUTABLE PARALLEL SAFE` 純函式**：完整保留 12 類 SVG 圖表、2x PNG 光柵化與 16 套主題（含色盲友善 `okabe_ito`／`viridis`），`v0.2.0` 再新增影像 EXIF／GPS 檢視與清除（PNG／JPEG／WebP）、等比縮圖、內嵌字型浮水印、64 位元 DCT 感知雜湊（pHash），以及 QR SVG／PNG／解碼、Code 128／EAN-13 條碼、財政部統一發票左 QR 與台灣 TWQR 收款碼；同時提供與 PG 19.0 100% SHA-256 位元一致的獨立 `baseniao` CLI 與多核遞迴 `batch` 批次處理。通過 PG 19.0 29/29 函式稽核、1,000 筆 QR 平行查詢 170.754 ms（對比單工 565.858 ms，3.31 倍加速）與 200 張含 GPS 照片 4 核批次清除 102.93 ms 實測。
- **專文介紹**：[八色鳥 baseniao 0.2.0：純 Rust PostgreSQL 19 記憶體內繪圖、影像 EXIF 隱私清理、pHash 與 QR／條碼／台灣電子發票／TWQR 雙棲引擎](/posts/baseniao-pg19-pure-rust-svg-png-charting/)

---
### 台灣獼猴（`mihou`）— PostgreSQL 19 URL／UTM 行銷歸因、台灣與國際網域及 User-Agent 解析、Snowflake／ULID／UUIDv7 識別碼解碼擴充套件

- **GitHub**：[bunko666-cloud/mihou](https://github.com/bunko666-cloud/mihou)（`v0.1.0`）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 13 號成員（系列累計 13 款）。用 Rust / `pgrx 0.19.5` 打造 16 支 `IMMUTABLE STRICT PARALLEL SAFE` 純函式，可直接進入 `CHECK` 約束、`GENERATED ALWAYS AS (...) STORED` 與 Expression Index，涵蓋 URL 拆解與正規化、UTF-8 查詢參數與 UTM／點擊識別碼解析、10 類行銷管道與站內／站外 Referrer 歸因、台灣（`.com.tw`／`.gov.tw`／`.edu.tw`／`.org.tw`／`.net.tw`／`.idv.tw`）與國際多層 Public Suffix 網域解析、User-Agent 裝置與爬蟲（含 LINE 內建瀏覽器與 AI 爬蟲）偵測，以及 Snowflake／ULID／RFC 9562 UUIDv7 時間戳解碼與自動型別辨識；PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 1,616 × 3 = 4,848 次 100% `::text` 位元一致、0 失敗。
- **專文介紹**：[台灣獼猴 mihou 與可攜版 mihou_portable 0.1.0：URL／UTM 行銷歸因、台灣與國際網域及 User-Agent 解析、Snowflake／ULID／UUIDv7 識別碼解碼](/posts/mihou-pg19-url-utm-domain-ua-id-decoding-portable/)
- **可攜版**（純 SQL / PL/pgSQL，0 個非 `pg_catalog` 依賴，供 RDS、Aurora、Supabase、AlloyDB 等託管服務使用）：[github.com/bunko666-cloud/mihou_portable](https://github.com/bunko666-cloud/mihou_portable)（`v0.1.0`）· [PG 14–19 CI 18 種組合全數通過](https://github.com/bunko666-cloud/mihou_portable/actions/workflows/ci.yml)

---

### 台灣水鹿（`shuilu`）— PostgreSQL 19 台灣官方證號、2023 新制統編、發票載具、條碼、NCC 電話正規化與宣告式資料品質閘門擴充套件

- **GitHub**：[bunko666-cloud/shuilu](https://github.com/bunko666-cloud/shuilu)（`v0.1.0`）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 12 號成員（系列累計 12 款）。用 Rust / `pgrx 0.19.5` 打造 16 支 `IMMUTABLE STRICT PARALLEL SAFE` 純函式，可直接進入 `CHECK` 約束、`GENERATED ALWAYS AS (...) STORED` 與 Expression Index，涵蓋台灣身分證（26 個現行與歷史縣市碼）、新舊居留證、財政部 2023 新制模 5 與第 7 碼為 7 統編對照、統一發票字軌與雲端載具（手機條碼／愛心碼／自然人憑證）、Luhn／GTIN 國際條碼、12 個 NCC 區碼市話與手機 E.164 正規化、Email 語法與拼字建議、文字潔淨度以及宣告式 JSONB 資料品質閘門與加權計分；PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 1,536 × 3 = 4,608 次 100% `::text` 位元一致、0 失敗。
- **專文介紹**：[台灣水鹿 shuilu 與可攜版 shuilu_portable 0.1.0：台灣官方證號、2023 新制統編、發票載具、條碼、NCC 電話正規化與宣告式資料品質閘門](/posts/shuilu-pg19-tw-data-quality-id-validation-portable/)
- **可攜版**（純 SQL / PL/pgSQL，0 個非 `pg_catalog` 依賴，供 RDS、Aurora、Supabase、AlloyDB 等託管服務使用）：[github.com/bunko666-cloud/shuilu_portable](https://github.com/bunko666-cloud/shuilu_portable)（`v0.1.0`）· [PG 14–19 CI 18 種組合全數通過](https://github.com/bunko666-cloud/shuilu_portable/actions/workflows/ci.yml)

---

### 黑面琵鷺（`pilu`）— PostgreSQL 19 時間區間集合代數、掃描線併發峰值、跨日切分與台灣勞基法加班／輪班合規擴充套件

- **GitHub**：[bunko666-cloud/pilu](https://github.com/bunko666-cloud/pilu)（`v0.1.0`）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 11 號成員。用 Rust / `pgrx 0.19.5` 打造 16 支不依賴 session `TimeZone` 的 `IMMUTABLE STRICT PARALLEL SAFE` 純函式，涵蓋 `tstzrange` 集合代數（合併、空檔、差集、交集、總秒數）、掃描線同時段併發峰值與階梯時間軸、視窗覆蓋率、固定時區偏移跨日切分、夜間時段秒數、淨工時，以及台灣《勞動基準法》加班分段、法定分數（`4/3`、`5/3`、`8/3`）與業界小數（`1.34`、`1.67`、`2.67`）加班費試算與第 34 條 11 小時輪班間隔合規檢查；PG 19.0 + `pg_tle 1.5.3` 真三路 Test Oracle 1,505 × 3 = 4,515 次 100% `::text` 位元一致、0 失敗。
- **專文介紹**：[黑面琵鷺 pilu 與可攜版 pilu_portable 0.1.0：時間區間集合代數、掃描線併發峰值、跨日切分與台灣勞基法加班／輪班合規](/posts/pilu-pg19-interval-concurrency-tw-overtime-portable/)
- **可攜版**（純 SQL / PL/pgSQL，零外部擴充依賴，供 RDS、Aurora、Supabase、AlloyDB 等託管服務使用）：[github.com/bunko666-cloud/pilu_portable](https://github.com/bunko666-cloud/pilu_portable)（`v0.1.0`）· [PG 14–19 CI 18 種組合全數通過](https://github.com/bunko666-cloud/pilu_portable/actions/workflows/ci.yml)

---

### 帝雉（`dizhi`）— PostgreSQL 19 精確商業分攤、台灣營業稅、累進階梯費率、等額本息攤還與中文大寫金額擴充套件

- **GitHub**：[bunko666-cloud/dizhi](https://github.com/bunko666-cloud/dizhi)（[`v0.2.0`](https://github.com/bunko666-cloud/dizhi/releases/tag/v0.2.0)，新增 IRR、XIRR、MIRR）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 10 號成員。用 Rust / `pgrx 0.19.5` 與零浮點誤差 `BigUint` + `BigDec` 任意精度十進位核心打造 16 支 `IMMUTABLE STRICT PARALLEL SAFE` 純函式，涵蓋最大餘數法精確分攤、均分、銀行家捨入、台灣稅法四捨五入、台灣 5% 營業稅含稅拆算與未稅外加、累進階梯費率與實質有效費率、等額本息攤還（末期自動尾差調平）、NPV／CAGR、台灣法定中文大寫金額、對帳差異分析與按日比例計費；PG 19.0 三路對照 1,894 × 3 = 5,682 次 100% 位元一致、0 失敗。
- **專文介紹**：[帝雉 dizhi 與可攜版 dizhi_portable 0.1.0：精確商業分攤、台灣營業稅、累進階梯費率、等額本息攤還與中文大寫金額](/posts/dizhi-pg19-tw-commercial-math-allocation-portable/)
- **可攜版**（純 SQL / PL/pgSQL，零外部擴充依賴，供 RDS、Aurora、Supabase、AlloyDB 等託管服務使用）：[github.com/bunko666-cloud/dizhi_portable](https://github.com/bunko666-cloud/dizhi_portable)（[`v0.2.0`](https://github.com/bunko666-cloud/dizhi_portable/releases/tag/v0.2.0)，新增 IRR、XIRR、MIRR）· [PG 14–19 CI 18 種組合全數通過](https://github.com/bunko666-cloud/dizhi_portable/actions/workflows/ci.yml)

---

### 台灣長鬃山羊（`shanyang`）— PostgreSQL 19 台灣門牌正規化、TWD97 座標轉換與免 PostGIS 輕量空間運算擴充套件

- **GitHub**：[bunko666-cloud/shanyang](https://github.com/bunko666-cloud/shanyang)（`v0.1.0`）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 9 號成員。用 Rust / `pgrx 0.19.5` 打造 16 支 `IMMUTABLE STRICT PARALLEL SAFE` 純函式，免 PostGIS 涵蓋台灣門牌拆解與正規化（內政部正式寫法、舊制縣市改名、中文數字、16 鍵 JSONB、跨表門牌鍵）、TWD97 TM2（121°／119°）↔ WGS84 高精度雙向轉換（11×11 網格來回誤差 `< 1e-6` m，與 PostGIS 3.7 一致）、度分秒解析、Haversine 球面距離、初始方位角、外接矩形、點在多邊形內與 Geohash 編解碼。
- **專文介紹**：[台灣長鬃山羊 shanyang 與可攜版 shanyang_portable 0.1.0：台灣門牌正規化、TWD97 座標轉換與免 PostGIS 輕量空間運算](/posts/shanyang-pg19-tw-address-twd97-spatial-portable/)
- **可攜版**（純 SQL / PL/pgSQL，免 PostGIS 與 `pgcrypto`，供 RDS、Cloud SQL 等託管服務使用）：[github.com/bunko666-cloud/shanyang_portable](https://github.com/bunko666-cloud/shanyang_portable)（`v0.1.0`）· [PG 14–19 CI 18 種組合全數通過](https://github.com/bunko666-cloud/shanyang_portable/actions/workflows/ci.yml)
- **Python 版**（同一組 16 支函式的 Python 語言版本，不依賴 PostgreSQL，不取代上面兩個版本）：[github.com/bunko666-cloud/shanyang_python](https://github.com/bunko666-cloud/shanyang_python)（[`v0.1.0`](https://github.com/bunko666-cloud/shanyang_python/releases/tag/v0.1.0)）· [專文介紹](/posts/shanyang-python-tw-address-twd97-spatial/)

---

### 白鼻心（`baibixin`）— PostgreSQL 19 台灣個資原位脫敏、確定性假名與 JSONB 批次遮罩擴充套件

- **GitHub**：[bunko666-cloud/baibixin](https://github.com/bunko666-cloud/baibixin)（`v0.1.0`）
- **定位**：台灣野生動物 PostgreSQL 擴充家族第 8 號成員。用 Rust / `pgrx 0.19.5` 打造 15 支 `IMMUTABLE PARALLEL SAFE` 純函式，涵蓋台灣在地 10 類個資格式遮罩（身分證／居留證格式、42 個台灣複姓中文名、手機／市話、三層地址、Email、卡號、銀行帳號、車牌、發票條碼、統編）、純 Rust RFC 2104 HMAC-SHA256 確定性假名（支援跨表 `JOIN`、不產生有效身分證號）、日期與數值泛化、確定性加噪，以及 `baibixin_mask_jsonb` 規則驅動遞迴脫敏。
- **專文介紹**：[白鼻心 baibixin 與可攜版 baibixin_portable 0.1.0：台灣個資原位脫敏、確定性假名與 JSONB 批次遮罩](/posts/baibixin-pg19-tw-masking-pseudonym-portable/)
- **可攜版**（純 SQL / PL/pgSQL，零 `pgcrypto` 依賴，供 RDS、Cloud SQL 等託管服務使用）：[github.com/bunko666-cloud/baibixin_portable](https://github.com/bunko666-cloud/baibixin_portable)（`v0.1.0`）· [PG 14–19 CI 18 種組合全數通過](https://github.com/bunko666-cloud/baibixin_portable/actions/workflows/ci.yml)

---

### 穿山甲（`chuanshanjia`）— PostgreSQL 19 零展開 JSONB 深度處理擴充套件

- **GitHub**：[bunko666-cloud/chuanshanjia](https://github.com/bunko666-cloud/chuanshanjia)（`v0.1.0`）
- **定位**：用 Rust / `pgrx 0.19.5` 打造 19 個 `IMMUTABLE PARALLEL SAFE` SQL 函式，涵蓋零展開 JSONB 陣列統計（含巢狀點路徑、中位數、加權與分類加總）、遞迴 Diff 稽核、Deep Merge、空值淨化、白名單遮罩與扁平化。
- **核心亮點**：手寫 PostgreSQL 內部二進位 `JsonbContainer` 直讀與 `NumericShort`/`NumericLong` 萬進位快路徑，30,000 筆 × 15 筆明細單核實測較純 SQL `LATERAL` 快 **2.14× ~ 4.91×**；403 / 403 Python Oracle 驗證全過（`max_rel_err = 2.631e-15`）。
- **系列文章**：
  - [（一）告別 LATERAL 展開，用 Rust/pgrx 深入 JSONB 巢穴](/posts/chuanshanjia01-pg19-jsonb-deep-processing/)
  - [（二）零展開陣列統計、巢狀點路徑與加權分組加總](/posts/chuanshanjia02-pg19-zero-unnest-array-stats/)
  - [（三）稽核追蹤必備——遞迴 Diff、Deep Merge 與資料淨化](/posts/chuanshanjia03-pg19-recursive-diff-deep-merge/)
  - [（四）從 744 ms 反輸到 79.51 ms 完勝 4.91×——手寫 PG 二進位 JsonbContainer 快路徑](/posts/chuanshanjia04-pg19-binary-jsonb-container-benchmark/)
  - [（五）五分鐘複製即跑的完整小範例](/posts/chuanshanjia05-pg19-five-minute-mini-example/)
- **可攜版**（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[穿山甲可攜版 chuanshanjia_portable](/posts/chuanshanjia-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/chuanshanjia_portable](https://github.com/bunko666-cloud/chuanshanjia_portable) · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/chuanshanjia_portable/actions/workflows/test.yml)

---

## 雲豹（yunbao）— PostgreSQL 19 時序與狀態分析擴充

以 Rust（`pgrx`）撰寫的 PostgreSQL 19 時間序列、狀態持續時間與 64-bit 計數器分析擴充（PostgreSQL License，最新 `v0.4.0`），原生支援時間加權平均、LOCF／線性內插重採樣、時間區間 `ASOF` 對齊、冷鏈與主機 SLO 狀態分析、64-bit 單調計數器溢位處理、LTTB 降採樣、OHLC 與 DST 時區去重。

![雲豹（yunbao）PostgreSQL 19 時間序列擴充](/images/posts/yunbao01-pg19-smart-meter-tou/yunbao-hero.png)

- 原始碼與發行版：[github.com/bunko666-cloud/yunbao](https://github.com/bunko666-cloud/yunbao)
- 實戰系列（全 6 篇）首篇：[雲豹 × PG 19（一）：智慧電錶時間電價與時間加權平均實戰](/posts/yunbao01-pg19-smart-meter-tou/)
- 完結篇與總覽：[雲豹 × PG 19（六）：DST 時區切換、去重與陣列打包實戰](/posts/yunbao06-pg19-dst-dedup-array-packed/)
- 可攜版（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[雲豹可攜版 yunbao_portable](/posts/yunbao-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/yunbao_portable](https://github.com/bunko666-cloud/yunbao_portable) · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/yunbao_portable/actions/workflows/test.yml)

## 石虎（shihu）— PostgreSQL 19 零展開精確陣列統計擴充

以 Rust（`pgrx`）撰寫的 PostgreSQL 19 零展開（Zero-Unnest）陣列統計擴充（PostgreSQL License，最新 `v0.1.0`），直接對 `int4[]` / `int8[]` / `float8[]` / `numeric[]` 計算基礎統計、10 項摘要 `shihu_summary`、中位數／多分位數／IQR／MAD／切尾平均、直方圖、加權平均、眾數與跨列彙總 `shihu_concat_agg`。透過直讀 PG `NumericShort`/`NumericLong` 萬進位內部格式，在 18 項單核基準實測全面領先 `LATERAL unnest()` **1.84x–8.86x**，並通過 Python（NumPy）與 Base R 雙引擎 **1,116 項差分驗證（0 失敗）**。

![石虎（shihu）PostgreSQL 19 零展開陣列統計擴充](/images/posts/shihu01-pg19-zero-unnest-array-stats/shihu-hero.png)

- 原始碼與發行版：[github.com/bunko666-cloud/shihu](https://github.com/bunko666-cloud/shihu)
- 5 分鐘入門迷你案例：[石虎 × PG 19（番外）：3 列資料、5 分鐘看懂石虎——用小茶飲店迷你案例一次上手](/posts/shihu07-pg19-five-minute-mini-example/)
- 實戰系列（全 6 篇）首篇：[石虎 × PG 19（一）：告別 `LATERAL unnest()` 爆炸——為什麼我們為 PostgreSQL 19 寫了石虎（`shihu`）？](/posts/shihu01-pg19-zero-unnest-array-stats/)
- 雙引擎驗證與完整基準：[石虎 × PG 19（六）：雙引擎差分驗證與完整基準報告](/posts/shihu06-pg19-dual-oracle-benchmark-guide/)
- 可攜版（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[石虎可攜版 shihu_portable](/posts/shihu-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/shihu_portable](https://github.com/bunko666-cloud/shihu_portable) · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/shihu_portable/actions/workflows/test.yml)

## 台灣黑熊（heixiong）— PostgreSQL 19 零展開雙變量陣列統計與假設檢定擴充

以 Rust（`pgrx`）撰寫的 PostgreSQL 19 零展開（Zero-Unnest）雙變量陣列統計擴充（PostgreSQL License，最新 `v0.1.0`），提供 **19 個函式家族、38 個 `IMMUTABLE PARALLEL SAFE` SQL 函式**（同時支援 `float8[]` 與直讀 `NumericShort`/`NumericLong` 萬進位快路徑的 `numeric[]`），涵蓋 Pearson／Spearman／`O(n log n)` Kendall τb 相關、OLS 線性回歸與預測、Dot／L2／L1／Cosine 向量相似度、含精確雙尾 p 值的 Welch's t 與 Mann-Whitney U 雙樣本檢定，以及 Z-score／IQR／MAD 離群值偵測。在 50,000 列 × 20 元素單核基準全面領先 `LATERAL unnest()` **2.00×–12.37×**，並通過 Python（NumPy/SciPy）與 Base R 雙引擎 **751 項差分驗證（0 失敗）**。

![台灣黑熊（heixiong）PostgreSQL 19 雙變量陣列統計擴充](/images/posts/heixiong01-pg19-bivariate-array-stats/heixiong-hero.png)

- 原始碼與發行版：[github.com/bunko666-cloud/heixiong](https://github.com/bunko666-cloud/heixiong)
- 5 分鐘入門迷你案例：[台灣黑熊 × PG 19（番外）：3 列資料、5 分鐘看懂台灣黑熊——用讀書時間與考分迷你案例一次上手](/posts/heixiong07-pg19-five-minute-mini-example/)
- 實戰系列（全 6 篇）首篇：[台灣黑熊 × PG 19（一）：從單變量石虎走到雙變量——為什麼我們為 PostgreSQL 19 寫了台灣黑熊（`heixiong`）？](/posts/heixiong01-pg19-bivariate-array-stats/)
- 離群值偵測、雙引擎驗證與完整基準：[台灣黑熊 × PG 19（六）：Z-score 遮蔽效應與抗干擾 IQR／MAD 離群值偵測 + 雙引擎 751 項驗證與完整基準](/posts/heixiong06-pg19-outliers-zscore-iqr-mad-benchmark/)
- 可攜版（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[台灣黑熊可攜版 heixiong_portable](/posts/heixiong-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/heixiong_portable](https://github.com/bunko666-cloud/heixiong_portable) · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/heixiong_portable/actions/workflows/test.yml)
- 0.1.1 邊界案例修正（Kendall τb 的 -0 同分；與 lanque 的無限日期一起說明）：[負零與無限日期：可攜版的對照測試，抓到了 Rust 版的邊界錯誤](/posts/heixiong-lanque-011-edge-case-fixes/)

## pg_nanotime

PostgreSQL 擴充。原始碼：

- [github.com/bunko666-cloud/pg_nanotime](https://github.com/bunko666-cloud/pg_nanotime)

## 雙北 3D 地理資訊服務

用 100% 台灣政府開放資料（OGDL-TW-1.0）與開源堆疊（PostgreSQL 19、PostGIS、Rust Martin、MapLibre GL JS）從零架起的雙北地理資訊服務：733,848 筆門牌、27,187 筆官方設施、1,512 個村里多邊形，含 3D 地形與村里立體柱塊。

- 60 秒精華預告：[https://youtu.be/eLrwNDHpR5E](https://youtu.be/eLrwNDHpR5E)
- 5 分鐘完整展示：[https://youtu.be/ZANwdHd9fxw](https://youtu.be/ZANwdHd9fxw)
- 介紹文章：[不用被商業地圖 API 綁住：從零自建台灣 3D 地理資訊服務](/posts/twgeo-3d-self-hosted-gis/)
- 完整課程大綱：[系列一｜台灣 3D 地理資訊服務（L1→L2・7 階段 42 單元）](/courses/twgeo-3d-gis/)

{{< youtube id="ZANwdHd9fxw" title="雙北 3D 地理資訊服務 5 分鐘完整展示" >}}

第二站「台灣空間資料 3D 互動展示站」（Astro＋MapLibre 3D）已上線，可直接在網頁上操作地圖：

- [https://bunko666-cloud.github.io/twgeo-demo/](https://bunko666-cloud.github.io/twgeo-demo/)

## 企業資料倉儲 × AI Agent 雙庫實戰系列（Oracle 26ai Free × PostgreSQL 19）

以統一的「台灣智慧零售 × 冷鏈物流」虛構示範資料模型（`tw_supply_dw`，百萬列 `fact_sales`）貫穿 **5 大模組、21 章、19 支終端機實測影片**，在 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙資料庫上同題實跑，涵蓋分區剪枝、物化視圖改寫、`MATCH_RECOGNIZE`／`MODEL`／DuckDB `ASOF JOIN`、`PL/R` vs `PL/Python`、`SQL/PGQ`＋Vector GraphRAG、唯讀 MCP Agent 契約與輕量戰情室。

- 完整課程大綱：[系列二｜Oracle 26ai × PG19 × R × 資料倉儲 × AI Agent（L2→L3・5 模組 21 章）](/courses/dw-oracle-pg-ai/)

## 銷售分析雙庫實戰系列（Oracle 26ai × PostgreSQL 19 × RoaringBitmap × Hybrid RAG）

以虛構品牌「台味選物 OmniSales TW」（`tw_sales_dw`，`1,200,756` 列訂單明細）貫穿 **5 大模組、20 章**，在 PostgreSQL 19.0 與 Oracle AI Database 26ai Free 雙庫全量實跑、逐分對帳 `0.00` 誤差；涵蓋雙 11 跨月退貨與 SSSG 口徑對帳、`pg_roaringbitmap` 實機基準（最高 `58.3×`）、`MATCH_RECOGNIZE`／`OML4SQL`／`PL/R`／DuckDB 2.0、Quarto／Evidence／R Shiny 戰情室與唯讀護欄 Hybrid RAG 歸因顧問。

- 60 秒精華預告：[https://youtu.be/1uejf_PETnk](https://youtu.be/1uejf_PETnk)
- 導讀文章：[不只是報表：用 Oracle 26ai × PostgreSQL 19 拆解銷售口徑陷阱、RoaringBitmap 58 倍加速與可稽核 AI 歸因](/posts/oracle26ai-pg19-sales-analytics-roaringbitmap-rag/)
- 完整課程大綱：[系列三｜Oracle 26ai × PG19 銷售分析實戰（L2→L3・5 模組 20 章）](/courses/sales-analytics-oracle-pg/)

{{< youtube id="1uejf_PETnk" title="系列三｜Oracle 26ai × PostgreSQL 19 銷售分析實戰 60 秒預告" >}}

## 中小團隊零授權冷熱分層 Lakehouse 實戰系列（PostgreSQL 19 × DuckDB 2.0 × Iceberg × DuckLake 1.1）

不養 Hadoop/Spark、不花雲端天價帳單：以 100% 零授權開源堆疊（PostgreSQL 19.0、SeaweedFS 4.57、`pg_lake 3.8`、`pg_duckdb 1.2.2`、DuckDB 2.0.1 / `DuckLake 1.1`）貫穿 **5 大模組、15 章**，在單台 Linux 主機上以 200 萬筆 5 年期訂單全量實跑、0.00 誤差對帳；涵蓋磁碟壓縮 10.79×（省 90.7%）、四引擎延遲實測（`pg_duckdb` 11.8× 加速 vs PG 19 點查 0.04 ms）、50 次小寫入 Data Inlining 3.87× 對決與 AI 唯讀護欄 `v_sales_unified`。

- 60 秒精華預告：[https://youtu.be/heMaJQQZRmw](https://youtu.be/heMaJQQZRmw)
- 導讀文章：[中小團隊需要 Hadoop/Spark 嗎？PostgreSQL 19 + DuckDB 2.0 + Iceberg / DuckLake 1.1 兩百萬筆冷熱分層實機對決](/posts/pg19-duckdb-iceberg-lakehouse-2m-benchmark/)
- 完整課程大綱：[系列四｜PostgreSQL 19 + DuckDB 2.0 + Iceberg 冷熱分層 Lakehouse 實戰（5 模組 15 章）](/courses/pg19-duckdb-iceberg-lakehouse/)

{{< youtube id="heMaJQQZRmw" title="系列四｜PG 19 + DuckDB 2.0 + Iceberg 冷熱分層 Lakehouse 實戰 60 秒預告" >}}

## PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰系列（pgBackRest × Patroni × etcd × HAProxy × PgBouncer）

半夜主機掛掉、誤刪核心表、大版本不敢升？從業務的 RPO／RTO 分級出發，以 PostgreSQL 19.0、`pgBackRest 2.60.1`、`Patroni 4.1.5`、`etcd 3.7.4`、`HAProxy 3.0.5`、`PgBouncer 1.26.1` 貫穿 **5 大模組、15 章**，在 Rocky Linux 10.3 上全實機演練：PG 19 原生增量備份不含 WAL 僅占 18.7%（`9.32 MB` vs `49.75 MB`）、`DROP TABLE orders` 後 pgBackRest `0.909 s` 還原救回 `110,500` 筆（0.00 誤差）、3 節點 Switchover 中斷 `2.417 s` 與 `kill -9` RTO `17.350 s`（雙雙 RPO = 0）、PG 18.7 → 19.0 零停機升級凍結僅 `0.334 s`。

- 導讀文章：[主機掛了、表刪了、版本要升：PostgreSQL 19 高可用、秒級 PITR 與 0.334 秒零停機升級實機演練](/posts/pg19-ha-pitr-zero-downtime-upgrade-lab/)
- 完整課程大綱：[系列五｜PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰（5 模組 15 章）](/courses/pg19-ha-pitr-zero-downtime/)

{{< youtube id="_fvOPpwnE2k" title="系列五｜PostgreSQL 19 生產級高可用、備份還原與零停機升級實戰（60 秒實機數據精華）" >}}


## PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰系列（EXPLAIN × HOT × lock_timeout × PgBouncer）

不背參數口訣：以 PostgreSQL 19.0 與 PgBouncer 1.26.1 在 Rocky Linux 10.3 上貫穿 **5 大模組、15 章、16 份原始實測 Log**，實機驗證延伸統計修正 4.22×→1.1% 誤差、Keyset 深分頁快 1,270×、部分覆蓋索引快 1,299× 且體積小 44×、PG 19 B-Tree Skip Scan 快 50×、HOT 73.57% vs 0% 膨脹對決、`lock_timeout` 解除排隊雪崩快 5,257×，以及 PgBouncer 短連線 6.11× 加速與持久微查詢代理上限。

- 導讀文章：[不背參數口訣：用 200 萬筆資料與 16 份實機 Log 拆穿 PostgreSQL 19 效能、鎖競爭與 PgBouncer 的 8 個盲點](/posts/pg19-perf-tuning-lock-sql-lab/)
- 完整課程大綱：[系列六｜PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰（5 模組 15 章）](/courses/pg19-perf-tuning-lock-sql/)
- 60 秒精華預告：[https://youtu.be/MsJA-vOLkq0](https://youtu.be/MsJA-vOLkq0)

{{< youtube id="MsJA-vOLkq0" title="系列六｜PostgreSQL 19 實證派效能診斷、鎖競爭與 SQL 調校實戰（60 秒實機數據精華）" >}}

## Oracle 26ai → PostgreSQL 19 實證派遷移實戰系列（oracle_fdw × oracledb COPY × orafce × 對帳閘門 × Cutover）

搬得過去 ≠ 搬得正確：以 Oracle AI Database 26ai Free 23.26.4 為來源、PostgreSQL 19.0 為目標，在 Rocky Linux 10.3 上貫穿 **5 大模組、15 章、4 組實機 Lab**，實測 `double` 金額 SUM 差 `2.79`、`DATE`→`date` 遺失 21/40 列時分秒、交易中一句失敗 `25P02` 整筆中止、`dblink` 自治交易替代，以及 1,200,756 列全量搬遷（`oracle_fdw` `3.913 s` vs `oracledb`+`COPY` `13.057 s`）四層 `0.00` 誤差對帳、12/12 查詢結果一致與 `0.807 s` 凍結窗 Cutover＋刻意失敗零損回退。

- 導讀文章：[搬得過去 ≠ 搬得正確：用 1,200,756 列實機對帳拆解 Oracle 26ai → PostgreSQL 19 遷移的 8 個地雷](/posts/pg19-oracle-migration-lab/)
- 完整課程大綱：[系列七｜Oracle 26ai → PostgreSQL 19 實證派遷移實戰（5 模組 15 章）](/courses/pg19-oracle-migration/)
- 60 秒精華預告：[https://youtu.be/z2PjLeKZJbc](https://youtu.be/z2PjLeKZJbc)

{{< youtube id="z2PjLeKZJbc" title="系列七｜Oracle 26ai → PostgreSQL 19 實證派遷移實戰（60 秒實機數據精華）" >}}

---

## 台灣藍鵲（`lanque`）— PostgreSQL 營業日曆、SLA 工時與 `tstzrange[]` 集合代數擴充

- **GitHub**：[bunko666-cloud/lanque](https://github.com/bunko666-cloud/lanque)（[`v0.2.0`](https://github.com/bunko666-cloud/lanque/releases/tag/v0.2.0)，新增 RFC 5545 RRULE 週期展開）
- **定位**：零 SPI、`IMMUTABLE PARALLEL SAFE` 的 PostgreSQL 19 Rust（`pgrx 0.19.5`）擴充，提供 **17 個函式** 涵蓋台灣 2024–2027 國定假日與週六補班日營業日曆、含午休與多時區（固定偏移 `O(1)` 快路徑）的 SLA 工時引擎，以及 `tstzrange[]` 掃描線合併／差集／空窗／重疊秒數。
- **驗證與單核實測**（Rocky Linux 10.3 `x86_64` + PostgreSQL 19.0）：Python Oracle **356 / 356 全數通過**（`max_abs_err = 0.000e+00`）；單核 5 次中位數實測，5 萬組營業日數 **46.22×**（18.90 vs 873.32 ms）、5 萬筆含午休 SLA 工時 **9.79×**（21.58 vs 211.24 ms）、雙區間重疊秒數 **1.47×**（39.45 vs 57.89 ms）。
- **實戰系列文章**：
  1. [台灣藍鵲（lanque）× PG 19 實戰（一）：總覽與五分鐘上手](/posts/lanque01-pg19-business-calendar-sla-overview/)
  2. [台灣藍鵲（lanque）× PG 19 實戰（二）：台灣連假、週六補班日與 O(1) 營業日曆設計](/posts/lanque02-pg19-tw-business-calendar/)
  3. [台灣藍鵲（lanque）× PG 19 實戰（三）：SLA 工作分鐘數、午休扣除與跨時區到期時間](/posts/lanque03-pg19-sla-working-minutes/)
  4. [台灣藍鵲（lanque）× PG 19 實戰（四）：tstzrange[] 掃描線集合代數](/posts/lanque04-pg19-tstzrange-set-algebra/)
  5. [台灣藍鵲（lanque）× PG 19 實戰（五）：一行 i64::from(t) 快 10 倍與 Memoize 基準測試陷阱](/posts/lanque05-pg19-perf-memoize-and-pgrx-time/)
- 可攜版（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[台灣藍鵲可攜版 lanque_portable](/posts/lanque-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/lanque_portable](https://github.com/bunko666-cloud/lanque_portable)（[`v0.2.0`](https://github.com/bunko666-cloud/lanque_portable/releases/tag/v0.2.0)，新增 RFC 5545 RRULE 週期展開） · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/lanque_portable/actions/workflows/test.yml)
- 0.1.1 邊界案例修正（±infinity 日期／時間戳一律回報錯誤 22008；與 heixiong 的負零一起說明）：[負零與無限日期：可攜版的對照測試，抓到了 Rust 版的邊界錯誤](/posts/heixiong-lanque-011-edge-case-fixes/)

---

## 台灣梅花鹿（`meihualu`）— PostgreSQL 事件漏斗（`windowFunnel`）、Session 切分與路徑轉換擴充

- **GitHub**：[bunko666-cloud/meihualu](https://github.com/bunko666-cloud/meihualu)（`v0.1.1`，Apache-2.0）
- **定位**：零 SPI、`IMMUTABLE PARALLEL SAFE` 的 PostgreSQL 19 Rust（`pgrx 0.19.5`）擴充，提供 **14 個函式** 涵蓋 ClickHouse 風格 `windowFunnel`（文字／整數、4 種模式）、多期留存分析、逾時 Session 切分與 `tstzrange[]` 區間輸出、有向路徑轉換與序列比對。
- **驗證與單核實測**（Rocky Linux 10.3 `x86_64` + PostgreSQL 19.0）：Python Oracle **526 / 526 全數通過**（`max_abs_err = 0.000e+00`）；2 萬使用者 × 25 事件（50 萬筆）單核 5 次中位數實測，`windowFunnel` 整數版 **21.76×**（28.09 vs 611.09 ms）、文字版 **21.53×**（32.41 vs 697.79 ms）、Session 數 **15.09×**（11.32 vs 170.92 ms）、路徑轉換 **5.25×**（47.38 vs 248.82 ms）。
- **實戰系列文章**：
  1. [台灣梅花鹿（meihualu）× PG 19 實戰（一）：總覽與單核效能實測](/posts/meihualu01-pg19-windowfunnel-session-path-overview/)
  2. [台灣梅花鹿（meihualu）× PG 19 實戰（二）：windowFunnel 四種模式與多期留存分析](/posts/meihualu02-pg19-windowfunnel-and-retention/)
  3. [台灣梅花鹿（meihualu）× PG 19 實戰（三）：Session 切分、跳出率與跨擴充聯動](/posts/meihualu03-pg19-sessionization-and-lanque-bridge/)
  4. [台灣梅花鹿（meihualu）× PG 19 實戰（四）：路徑轉換矩陣與 sequence_match 序列比對](/posts/meihualu04-pg19-path-transitions-and-sequence-match/)
  5. [台灣梅花鹿（meihualu）× PG 19 實戰（五）：一分鐘之內複製即跑的完整範例](/posts/meihualu05-pg19-five-minute-mini-example/)
- 可攜版（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[台灣梅花鹿可攜版 meihualu_portable](/posts/meihualu-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/meihualu_portable](https://github.com/bunko666-cloud/meihualu_portable) · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/meihualu_portable/actions/workflows/test.yml)
- 0.1.1 邊界案例修正（無限時間戳回報 22008、結果大小上限 54000、NULL 參數錯誤統一為 22004）：[無限時間戳、超大參數與 NULL 錯誤碼：meihualu 與 meihualu_portable 0.1.1 的三項修正](/posts/meihualu-011-edge-case-fixes/)

### 櫻花鉤吻鮭（`guimeiyu`）`v0.1.0` — Unicode／CJK 模糊比對與台灣主檔引擎

- **GitHub**：[bunko666-cloud/guimeiyu](https://github.com/bunko666-cloud/guimeiyu)（[v0.1.0 Release](https://github.com/bunko666-cloud/guimeiyu/releases/tag/v0.1.0)）
- **定位**：16 個 `IMMUTABLE PARALLEL SAFE` 函式，涵蓋 Unicode／CJK 編輯距離（Levenshtein / Damerau / Jaro-Winkler / Bigram Dice & Jaccard）、台灣公司與中文門牌正規化、2023 統一編號與新式統一證號檢核、批次模糊配對與 Union-Find 去重分群。
- **PG 19 驗證**：Rocky Linux 10.3 `x86_64` + PG 19.0，0 warnings，Python Oracle 400 / 400（`max_abs_err = 0.000e+00`），單核最高 **11.06×**（統編檢核 10 萬筆 `10.03 ms` vs `110.97 ms`）。
- **實戰系列**：[第 1 篇](/posts/guimeiyu01-pg19-cjk-fuzzy-architecture/) · [第 2 篇](/posts/guimeiyu02-pg19-unicode-cjk-distances/) · [第 3 篇](/posts/guimeiyu03-pg19-tw-company-address-normalization/) · [第 4 篇](/posts/guimeiyu04-pg19-tw-tax-national-id-validation/) · [第 5 篇](/posts/guimeiyu05-pg19-batch-matching-dedup-clusters/)
- **可攜版**（純 SQL / PL/pgSQL，供 RDS、Cloud SQL 等託管服務使用）：[櫻花鉤吻鮭可攜版 guimeiyu_portable](/posts/guimeiyu-portable-pg19-plpgsql-pg-tle/) · [github.com/bunko666-cloud/guimeiyu_portable](https://github.com/bunko666-cloud/guimeiyu_portable) · [PG 14–19 CI 測試通過](https://github.com/bunko666-cloud/guimeiyu_portable/actions/workflows/test.yml)

---

## 台灣野生動物 × PG 19 跨擴充實戰系列

7 隻台灣原生動物 PostgreSQL 19 Rust（`pgrx`）擴充套件（雲豹 `yunbao`、石虎 `shihu`、台灣黑熊 `heixiong`、穿山甲 `chuanshanjia`、台灣藍鵲 `lanque`、台灣梅花鹿 `meihualu`、櫻花鉤吻鮭 `guimeiyu`）串成 4 套真實業務情境。於 Rocky Linux 10.3 aarch64（ARM64）+ PostgreSQL 19.0 完成功能驗證：7 隻擴充編譯 0 warnings、4 套情境 0 errors（未做效能測試）。

- **實戰系列文章**：
  1. [（一）電商 CRM 主檔歸戶 × windowFunnel 轉換漏斗](/posts/wildlife01-pg19-crm-dedup-funnel/)
  2. [（二）B2B 廠商 SLA 履約稽核與工時回歸](/posts/wildlife02-pg19-b2b-sla-audit/)
  3. [（三）智慧工廠感測時序異常與台灣工作日保養排程](/posts/wildlife03-pg19-smart-factory-maintenance/)
  4. [（四）SaaS JSONB 設定變更追蹤與 Session 分析](/posts/wildlife04-pg19-saas-config-session/)
