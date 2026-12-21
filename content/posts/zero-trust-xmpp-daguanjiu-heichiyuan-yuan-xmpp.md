---
aliases:
  - "/posts/zero-trust-xmpp-daguanjiu-heimianpilu-pilu-xmpp/"
title: "零信任企業防詐通訊三部曲：大冠鷲 daguanjiu、黑翅鳶 heichiyuan 與鳶 XMPP yuan-xmpp 整合實戰"
date: 2026-12-21T15:57:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "零信任", "XMPP", "後量子密碼", "Double Ratchet", "多簽", "防詐", "大冠鷲", "daguanjiu", "黑翅鳶", "heichiyuan", "yuan-xmpp", "台灣狐蝠", "hufu"]
categories: ["台灣野生動物系列"]
description: "從假董事長改匯款帳號的企業詐騙切入，整合台灣狐蝠（hufu #20）、大冠鷲（daguanjiu #21）、黑翅鳶（heichiyuan #22）與純 Rust 零信任 XMPP 伺服器／用戶端 yuan-xmpp，以四張原理圖說明三層零信任架構、防冒名與 2-of-2 多簽、後量子混合雙棘輪、群組 Sender Keys 離職輪替與 128-bit 防重放，並附 PostgreSQL 19.0 實測數據。"
cover:
  image: "/images/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/01-zero-trust-three-layer-architecture.png"
  alt: "三層零信任防詐總覽圖：yuan-xmpp-client、yuan-xmpp-server 與 PostgreSQL 19.0 三擴充"
---

![大冠鷲 daguanjiu、黑翅鳶 heichiyuan 與鳶 XMPP yuan-xmpp 三枚圓形 Logo](/images/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/logos-trio.png)

財務部的手機跳出一則訊息：「我在開會，不方便講電話，請先把 新台幣 12,800,000 匯到這個新帳戶，下午再補簽呈。」頭像是董事長，名字是董事長，語氣也像董事長。一般即時通訊軟體能告訴財務部的，只有「這則訊息來自一個登入了這個帳號的裝置」。至於這個帳號是不是真的由董事長本人持有、這道指令有沒有經過公司授權、同一道指令是不是已經被別人重送過一次，通訊軟體本身並不回答。

企業面對的假冒詐騙，問題不在「訊息有沒有加密」，而在「這個人是誰、這道指令誰核准、這筆紀錄事後能不能證明」。第二十隻台灣狐蝠（`hufu`）先把跨國資料的欄位級加密與後量子混合信封做進 PostgreSQL 19；接著第二十一隻大冠鷲（`daguanjiu`）補上企業身分信任鏈與多人簽核，第二十二隻黑翅鳶（`heichiyuan`）補上端到端前向保密的對話與群組金鑰。最後，純 Rust 的 `yuan-xmpp` 把三者接成一套真正能收發訊息的零信任 XMPP 伺服器與用戶端。

這篇把四個元件放在一起介紹，並用四張原理圖說明它們如何分工。

> 名稱說明：第 22 號黑翅鳶的套件名稱是 `heichiyuan`，與第 11 號負責時間區間與勞基法加班計算的黑翅鳶 `pilu` 是兩個不同的擴充套件。

## 為什麼一般即時通訊擋不住假董事長匯款

消費型即時通訊的設計目標是「讓兩個人方便、私密地聊天」。它的帳號通常綁定手機號碼，信任的根是電信門號與平台本身；企業內部的角色、授權額度、離職狀態與多人簽核規則，都不在它的資料模型裡。因此幾個常見的攻擊都能輕易繞過去：

- **帳號被盜或被仿冒**：攻擊者拿到董事長的帳號，或註冊一個頭像與名稱都相同的帳號，財務部很難從聊天畫面分辨。
- **離職人員仍在群組裡**：員工離職後，若沒有人記得把他移出群組或撤銷裝置，他仍能讀到後續訊息。
- **訊息被重送或竄改順序**：同一道付款指令被重放，或中間人調換訊息順序，聊天紀錄本身看不出來。
- **事後無從舉證**：聊天紀錄存在平台或個人裝置上，缺乏可以獨立驗證的完整性證明，也無法回答「當時是誰核准的」。

要補上這些缺口，關鍵是把「身分、授權、重放、完整性」這些判斷做成可以在資料旁邊直接執行的規則，而不是把大量憑證、簽核與訊息紀錄序列化搬到應用層，算完再搬回資料庫。這正是台灣野生動物系列一貫的核心精神：**以純函式觀念，讓運算直接在 PostgreSQL 記憶體裡貼近資料執行**。三個擴充套件的把關函式全部是 `PARALLEL SAFE`，可以直接對整張憑證表、簽核表或訊息表做平行掃描驗證。

## 四個元件與三層架構

| 元件 | 角色 | 主要能力 |
|---|---|---|
| #20 台灣狐蝠 `hufu` | 落盤加密 | `hfu_seal` / `hfu_open` 後量子混合信封封存、BLAKE3 盲索引 |
| #21 大冠鷲 `daguanjiu` | 身分與授權 | `Ed25519 + ML-DSA-65` 企業 CA、CRL 撤銷、防冒名指令、M-of-N 多簽、BLAKE3 稽核鏈 |
| #22 黑翅鳶 `heichiyuan` | 對話保密 | `X25519 + ML-KEM-768` 雙棘輪、群組 Sender Keys 世代輪替、128-bit 防重放、分片重組、BLAKE3 對話鏈 |
| 整合系統 `yuan-xmpp` | 傳輸與介面 | RFC 6120 TCP 與 RFC 7395 WebSocket XMPP 伺服器，TUI / CLI / 本機 Web GUI 用戶端 |

![三層零信任防詐總覽圖](/images/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/01-zero-trust-three-layer-architecture.png)

三層的分工很清楚：

1. **用戶端 `yuan-xmpp-client`（2.3 MiB）**：提供三窗格 `ratatui` TUI、腳本化 CLI 與本機零 CDN 桌面 Web GUI。成員私鑰、雙棘輪狀態與群組 Sender Keys 全部留在本機，直接沿用 `daguanjiu-core` 與 `heichiyuan-core`。
2. **伺服器 `yuan-xmpp-server`（5.3 MiB）**：同時提供 RFC 6120 TCP C2S（`:5222`）與 RFC 7395 WebSocket（`:5280`），以 SASL `DGJ-CERT` 做憑證登入閘門，並負責防冒名指令、多簽、MUC 群組路由與 XEP-0313 MAM 封存。伺服器只轉送 `hcy-v1` 密文，看不到明文。
3. **PostgreSQL 19.0**：`daguanjiu` 負責憑證、CRL 與多簽把關，`heichiyuan` 負責防重放與 BLAKE3 對話鏈，`hufu` 以 `hfu_seal` 把密文再封存落盤。

零信任擴充以兩個自訂命名空間掛在標準 XMPP stanza 裡，一般 XMPP 用戶端看不懂時仍能顯示 `<body>` 的提示文字：

```xml
<message type="chat" id="r-msg-2" from="cfo@island.tw" to="finance@island.tw">
  <body>[E2E:hcy-v1]</body>
  <hcy-ratchet xmlns="urn:tw-wildlife:heichiyuan:1" seq="2">{"format":"hcy-v1","kind":"ratchet_frame",...}</hcy-ratchet>
</message>

<message type="chat" id="dir-01" from="ceo@island.tw" to="finance@island.tw">
  <dgj-directive xmlns="urn:tw-wildlife:daguanjiu:1" required-role="CEO">{"format":"dgj-v1","kind":"directive",...}</dgj-directive>
</message>
```

登入則使用憑證式 SASL 機制 `DGJ-CERT`，用戶端對伺服器發出的挑戰值簽章，證明自己持有憑證對應的私鑰：

```xml
<auth xmlns="urn:ietf:params:xml:ns:xmpp-sasl" mechanism="DGJ-CERT">
  base64({"jid":"cfo@island.tw","cert":{...},"challenge":"...","challenge_sig":"..."})
</auth>
```

## 原理一：假董事長匯款攔截與 2-of-2 多簽放行

![假董事長匯款攔截 vs 2-of-2 多簽放行對照圖](/images/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/02-anti-impersonation-and-multisig.png)

大冠鷲的核心想法是：企業內部每一個成員都持有一張由企業 Root CA 簽發的憑證，憑證上寫明角色（例如 CEO、CFO）、部門與授權金額上限，簽章同時使用古典 `Ed25519` 與 NIST FIPS 204 `ML-DSA-65`，兩邊都通過才算有效。

**攔截路徑。** 假董事長送出的 新台幣 12,800,000 匯款指令，即使外觀完全模仿真指令，也沒有真正 CEO 私鑰簽出的 `Ed25519 + ML-DSA-65` 混合簽章。伺服器把指令交給 `dgj_verify_directive`，在 PostgreSQL 19.0 內檢查簽章、憑證鏈、有效期間、CRL 與要求角色，結果以 `invalid_ca_signature` 拒絕，並寫入 `zt_audit_log` 稽核鏈。另一種情況是已離職的 `ex_staff@island.tw`：他的憑證序號已被寫入 CA 簽章的 CRL v2，重新連線時 `dgj_verify_cert` 直接回絕，伺服器回覆 `not-authorized`（`cert_revoked`）。

**放行路徑。** 合法的 新台幣 3,500,000 供應商匯款走另一條路：先建立一張 M-of-N 提案，CEO 與 CFO 各自用自己的私鑰對提案雜湊 `proposal_hash` 簽出 `APPROVE`。`dgj_proposal_verify` 檢查門檻是否達成、簽核者角色是否相異且在允許清單內、金額是否超過各自憑證的上限、憑證是否被撤銷，以及同一人是否重複簽核。2-of-2 通過後，核准結果才送達 `finance@island.tw`。

```xml
<message type="chat" id="ms-sign-cfo" from="cfo@island.tw" to="finance@island.tw">
  <dgj-multisig xmlns="urn:tw-wildlife:daguanjiu:1" action="sign" proposal-id="prop-wire-3500k">{"format":"dgj-v1","kind":"approval",...}</dgj-multisig>
</message>
```

如此一來，就算攻擊者能冒用某個聊天帳號，也無法憑空生出 CEO 的混合簽章；就算偷到一位主管的金鑰，也還缺另一位不同角色主管的簽核。

## 原理二：後量子混合握手與雙棘輪

![後量子混合握手與雙棘輪（含亂序清零）圖解](/images/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/03-pq-hybrid-double-ratchet.png)

身分確認之後，對話內容本身也要保密，而且要能抵抗「先收集、後解密」：今天側錄的密文，不能在未來量子電腦成熟後被解開。黑翅鳶的做法分三步：

1. **後量子混合握手**：雙方以 `X25519` 與 NIST FIPS 203 `ML-KEM-768` 各自產生共享秘密，再經 HKDF-SHA256 組合成 256-bit 根金鑰（Root Key）。只要古典或後量子其中一邊沒被破解，根金鑰就仍然安全。
2. **雙棘輪**：根金鑰分出傳送鏈與接收鏈，對稱鏈金鑰每送一則訊息就前進一步，衍生出一把只用於該則訊息的一次性金鑰；對話換手時再做一次 X25519 DH 棘輪步進（DH#1 → DH#2 → DH#3），注入新的熵。
3. **亂序與清零**：網路不保證訊息依序抵達。實測中訊息以 `seq 2, 0, 1` 的順序到達，收到 `seq 2` 時先推導並暫存 `seq 0`、`seq 1` 的跳過金鑰；之後 `seq 0` 與 `seq 1` 抵達，各自用對應的跳過金鑰解密，用完立即刪除並清零。當 `seq 1` 被重送時，跳過金鑰已不存在，解密失敗並由伺服器端的 `hcy_replay_check` 以 `replay_duplicate` 擋下。

這帶來兩個性質：**前向保密**讓舊訊息金鑰用後即清，日後長期金鑰外洩也無法回溯解密舊訊息；**入侵後自癒**則讓下一次 DH 棘輪步進重新取得安全，攻擊者即使短暫掌握狀態，也無法一直讀下去。

## 原理三：群組 Sender Keys 離職輪替與 128-bit 防重放

![群組 Sender Keys 離職世代輪替與 128-bit 防重放視窗圖解](/images/posts/zero-trust-xmpp-daguanjiu-heichiyuan-yuan-xmpp/04-group-sender-keys-and-replay-window.png)

群組對話如果對每位成員各加密一份，成本會隨人數線性增加。Sender Keys 的做法是每位發送者維護一條自己的對稱鏈，群組訊息只加密一次。黑翅鳶再加上「世代」（epoch）：

- **Epoch 1**：MUC 會議室 `treasury@conference.island.tw` 內有 CEO、CFO、Finance 與 `ex_staff`，四人持有同一世代的 Sender Key。
- **輪替**：`ex_staff` 離職後，`hcy_group_rotate` 產生新的世代金鑰，並以 `X25519 + ML-KEM-768` 後量子混合信封只分送給仍在職的三位成員。
- **Epoch 2**：在職成員以新金鑰解密群組訊息；`ex_staff` 只持有 Epoch 1 的舊金鑰，`hcy_group_decrypt` 強制比對世代，世代不符即拒絕。

圖的右半邊是 128-bit 滑動視窗。`hcy_replay_check` 記錄目前收到的最高序號，以及它前面 128 個序號是否已經收過。範例中最高序號為 8，`seq 3` 與 `seq 7` 尚未收到，函式回報 `missing_seqs = [3, 7]`，上層可以只補送缺少的部分；`seq 1` 再次送達時，視窗位元已標記為已收到，直接以 `replay_duplicate` 拒絕；落在視窗左界之外的過舊序號也一律拒絕。視窗狀態大小固定，不會隨對話長度增長。

## PostgreSQL 19.0 實測數據

### 大冠鷲 daguanjiu v0.1.0

- 14 支 `dgj_*` 函式全數 `PARALLEL SAFE`（8 支 `IMMUTABLE` + 6 支 `VOLATILE`）。
- `daguanjiu.so` 5.0 MiB，CLI（含三窗格 TUI）2.3 MiB。
- 1,000 列 `dgj_verify_cert` 完整混合簽章驗證：4 worker 平行 80.263 ms，單工 246.845 ms，加速 3.08 倍。

### 黑翅鳶 heichiyuan v0.1.0

- 16 支 `hcy_*` 函式全數 `PARALLEL SAFE`（10 支 `IMMUTABLE` + 6 支 `VOLATILE`）。
- `heichiyuan.so` 4.6 MiB，CLI（含三窗格 TUI）2.0 MiB。
- 10,000 列 `hcy_chunk_reassemble`：4 worker 平行 59.899 ms，單工 167.368 ms，加速 2.79 倍。
- CLI 微基準：後量子混合握手 361 µs，雙棘輪來回 28.6 µs／則。
- `daguanjiu` × `heichiyuan` × `hufu` 三擴充 SQL 管線 25.037 ms 完成。

### 鳶 XMPP yuan-xmpp v0.1.0

`yuan-xmpp-server` 5.3 MiB、`yuan-xmpp-client` 2.3 MiB，皆為純 Rust、零 OpenSSL；9/9 單元測試通過，本機 Web GUI 零外部 CDN。真實 TCP XMPP 連線搭配 PostgreSQL 19.0，七大場景端到端實測耗時 160.52 ms，全數通過：

| 場景 | 把關函式 | 結果 |
|---|---|---|
| 1. 企業 CA 憑證登入 | `dgj_verify_cert` + 挑戰值混合簽章 | 4/4 張有效憑證登入成功 |
| 2. 已撤銷憑證登入 | `dgj_verify_cert` + CRL v2 | 拒絕，`not-authorized` / `cert_revoked` |
| 3. 後量子握手、亂序雙棘輪與重放 | `X25519 + ML-KEM-768`、`hcy_replay_check` | `seq 2, 0, 1` 全數解密，重送 `seq 1` 以 `replay_duplicate` 擋下 |
| 4. 假董事長 新台幣 12,800,000 指令 | `dgj_verify_directive` | 以 `invalid_ca_signature` 拒絕並寫入稽核鏈 |
| 5. CEO + CFO 2-of-2 核准 新台幣 3,500,000 | `dgj_proposal_verify` | `2/2 APPROVED`，送達 `finance@island.tw` |
| 6. 群組 Sender Keys 離職輪替 | `hcy_group_rotate` | 在職成員可解密 Epoch 2，`ex_staff` 被排除 |
| 7. 資料庫零明文與雜湊鏈 | `hfu_seal`、`hcy_transcript_verify`、`dgj_audit_verify` | 6 筆封存訊息明文命中 0 筆；對話鏈 4 筆、稽核鏈 10 筆皆 `valid = true` |

第 7 個場景特別值得一提：伺服器把訊息以 `hfu_seal` 封存後寫入資料庫，稽核時直接在資料庫內掃描是否殘留明文，結果是 0 筆。對話紀錄的 BLAKE3 雜湊鏈與簽核稽核的 BLAKE3 雜湊鏈也都能獨立驗證，任何一筆被改動都會被指出。

## 開源專案與下載

- **#21 大冠鷲 `daguanjiu`**：[bunko666-cloud/daguanjiu](https://github.com/bunko666-cloud/daguanjiu)（[v0.1.0 Release](https://github.com/bunko666-cloud/daguanjiu/releases/tag/v0.1.0)）
- **#22 黑翅鳶 `heichiyuan`**：[bunko666-cloud/heichiyuan](https://github.com/bunko666-cloud/heichiyuan)（[v0.1.0 Release](https://github.com/bunko666-cloud/heichiyuan/releases/tag/v0.1.0)）
- **整合系統 鳶 XMPP `yuan-xmpp`**：[bunko666-cloud/yuan-xmpp](https://github.com/bunko666-cloud/yuan-xmpp)（[v0.1.0 Release](https://github.com/bunko666-cloud/yuan-xmpp/releases/tag/v0.1.0)）
- **#20 台灣狐蝠 `hufu`**：[bunko666-cloud/hufu](https://github.com/bunko666-cloud/hufu)（[技術介紹](/posts/hufu-pg19-pqc-hybrid-crypto-aead-blind-index/)）

```bash
yuan-xmpp-server \
  --pg-url "postgres://pilu:pilu_local_dev@127.0.0.1:5432/yuan_xmpp" \
  --c2s-bind 127.0.0.1:5222 \
  --ws-bind 127.0.0.1:5280 \
  --domain island.tw \
  --init-db

yuan-xmpp-client tui
yuan-xmpp-client gui --bind 127.0.0.1:8088
```

從台灣狐蝠的落盤加密，到大冠鷲的身分與多簽、黑翅鳶的前向保密對話，再到 `yuan-xmpp` 把三者串成一套可以實際收發訊息的系統，企業防詐不再只靠「看起來像本人」，而是每一道指令都要在 PostgreSQL 19 記憶體裡，貼著資料本身通過身分、授權、重放與完整性的檢查。
