---
title: "台灣狐蝠 hufu 0.1.0：在 PostgreSQL 19 記憶體內完成抗誤用 AEAD、BLAKE3 盲索引與後量子混合信封簽章"
date: 2026-12-21T14:00:00+08:00
draft: false
tags: ["PostgreSQL 19", "Rust", "pgrx", "後量子密碼", "PQC", "ML-KEM", "ML-DSA", "AEAD", "盲索引", "金鑰輪替", "台灣狐蝠", "hufu", "水獺", "shuita"]
categories: ["台灣野生動物系列"]
description: "台灣野生動物系列第 20 號純 Rust 零 OpenSSL 擴充套件台灣狐蝠（hufu 0.1.0），以 18 支 PARALLEL SAFE 的 hfu_* 函式在 PostgreSQL 19 記憶體內完成 XChaCha20-Poly1305 與 AES-256-GCM-SIV 欄位級加密、BLAKE3 盲索引、Argon2id、X25519 + ML-KEM-768 後量子混合信封、Ed25519 + ML-DSA-65 後量子混合簽章與 BLAKE3 稽核雜湊鏈，並以一條 SQL 串接水獺（shuita）的 IFRS 10 集團合併底稿。"
cover:
  image: "/images/hufu-hero.jpg"
  alt: "台灣狐蝠 hufu：PostgreSQL 19 原生抗誤用 AEAD 與後量子混合密碼引擎"
---

![台灣狐蝠 hufu：月夜下掠過台灣東岸的狐蝠](/images/hufu-hero.jpg)

當集團從單一公司走向跨國控股，資料庫裡流動的東西也跟著變了。第十九隻水獺（`shuita`）把台北母公司、日本子公司與馬來西亞關聯企業的試算表，在 PostgreSQL 19 記憶體內合併成一張 IFRS 10 集團工作底稿；接下來這張底稿、薪資明細、稅籍識別碼與董事會簽核，就要在台北、東京與新加坡之間來回傳遞，而且往往要保存 7 到 15 年。

既有的白鼻心（`baibixin`）處理的是去識別化與遮罩，並不負責真正的加解密；PostgreSQL 內建的 `pgcrypto` 雖然能做對稱加密與雜湊，卻缺少現代 AEAD 的附加驗證資料（AAD）綁定慣例、密文版本與金鑰 ID 標頭、抗 nonce 誤用的演算法，以及非對稱信封與簽章，更沒有任何後量子演算法。

**台灣狐蝠（`hufu`）0.1.0** 是台灣野生動物系列的第 20 號 PostgreSQL 19 純 Rust 擴充套件（台灣狐蝠 / Formosan Flying Fox，*Pteropus dasymallus formosus*）。狐蝠在夜裡展開寬闊的翼膜跨海飛行，把種子與花粉帶到遠方島嶼；這正是跨國資料安全傳遞的意象。我們延續整個系列「**純函式觀念、讓運算直接貼近 PostgreSQL 記憶體裡的資料執行，而不把大量資料序列化搬出去給應用層算完再搬回來**」的核心精神，把欄位級加密、盲索引、後量子混合信封、混合簽章與稽核鏈全部做成 SQL 函式，封裝成 `hufu.so`（5.2 MiB）與獨立 CLI `hufu`（1.9 MiB）。

## 為什麼現代跨國企業需要比 `pgcrypto` 更多的東西

### 威脅一：先收集、後解密（Harvest Now, Decrypt Later）

攻擊者不需要今天就破解加密。只要先把跨國傳輸的密文側錄下來存好，等未來大型量子電腦成熟，再用 Shor 演算法破解 RSA、ECDH 與 X25519 這類傳統公鑰演算法。對保存期長達 7 到 15 年的財報底稿與合約來說，今天送出的密文就是未來的明文。

NIST 已在 2024 年正式發布後量子標準 FIPS 203（ML-KEM，金鑰封裝）與 FIPS 204（ML-DSA，數位簽章）。`hufu` 採用業界穩健的**混合模式（Hybrid PQC）**：

- **混合信封**：`X25519 + ML-KEM-768`，以 HKDF-SHA256 組合器（X-Wing 思路）把兩邊的共享秘密合成一把金鑰，再用 `XChaCha20-Poly1305` 加密內容。只要古典或後量子其中一邊沒被破解，信封就仍然安全。
- **混合簽章**：`Ed25519 + ML-DSA-65` 雙簽章，`hfu_verify` 只有在兩邊都驗證通過時才回傳 `true`。
- **對稱層一律 256-bit**：對抗 Grover 演算法對對稱金鑰的平方根加速。

### 威脅二：比量子更早發生的古典實作失誤

資料庫加密出事，多數不是演算法本身被破解，而是實作細節出錯：GCM 的 nonce 一旦重複就可能洩露驗證金鑰、沒有綁定 AAD 讓攻擊者可以把甲列的密文搬到乙列、弱 KDF 讓低熵密碼被 GPU 叢集快速猜出。`hufu` 的對策：

- **抗誤用 AEAD**：預設 `XChaCha20-Poly1305`（192-bit 隨機 nonce，碰撞機率可忽略），或 nonce 誤用仍能保住機密性的 `AES-256-GCM-SIV`。
- **強制 AAD 與標頭驗證**：每個密文帶 `HFU1` 版本化標頭（`format`、`version`、`kind`、`alg`、`kid`），標頭本身納入驗證，呼叫端再把 `company_id|table|row_id` 這類脈絡當 AAD 綁進去。
- **BLAKE3 帶金鑰盲索引**：加密欄位仍可用 B-tree 做精確比對查詢，不必解密整張表。
- **Argon2id + HKDF-SHA256**：密碼儲存走記憶體硬化的 Argon2id，金鑰衍生走 RFC 5869 HKDF-SHA256，可為每家子公司或每個欄位衍生獨立 DEK。
- **密碼敏捷（Crypto Agility）**：`hfu_inspect` 不用任何金鑰就能讀出密文的演算法與 `kid`，`hfu_aead_rewrap` 用一條 `UPDATE` 完成換金鑰與換演算法。
- **BLAKE3 防竄改稽核鏈**：每一筆稽核紀錄把前一筆雜湊、脈絡與內容串起來雜湊，任何一筆被改動都會在驗證時指出第一個斷點。

整個核心以純 Rust 實作（`chacha20poly1305`、`aes-gcm-siv`、`blake3`、`argon2`、`hkdf`、`x25519-dalek`、`ed25519-dalek`、`fips203`、`fips204`、`subtle`、`zeroize`），零 OpenSSL 依賴，秘密緩衝區用後即清。

## 18 支函式一覽（11 `IMMUTABLE` + 7 `VOLATILE`，18 / 18 `PARALLEL SAFE`）

在本機 PostgreSQL 19.0 實測 `pg_proc` 稽核結果：

```text
 total_funcs | immutable_count | volatile_count | parallel_safe_count 
-------------+-----------------+----------------+---------------------
          18 |              11 |              7 |                  18
```

| 函式 | 波動性 | 平行 | 模組 | 用途 |
|---|---|---|---|---|
| `hfu_version()` | `IMMUTABLE` | `PARALLEL SAFE` | Meta | 擴充版本字串 |
| `hfu_info()` | `IMMUTABLE` | `PARALLEL SAFE` | Meta | JSONB 模組摘要 |
| `hfu_aead_encrypt(pt, key, aad, kid, alg)` | `VOLATILE` | `PARALLEL SAFE` | AEAD | 256-bit `xchacha20poly1305`（預設）或 `aes256gcmsiv`，帶驗證過的 `HFU1` 標頭與 AAD |
| `hfu_aead_decrypt(ct, key, aad)` | `IMMUTABLE` | `PARALLEL SAFE` | AEAD | 驗證標頭與 AAD 後解密 `HFU1` 密文 |
| `hfu_aead_rewrap(ct, old_key, new_key, new_kid, aad, new_alg)` | `VOLATILE` | `PARALLEL SAFE` | AEAD | 一條 SQL `UPDATE` 完成金鑰輪替與演算法升級 |
| `hfu_inspect(blob)` | `IMMUTABLE` | `PARALLEL SAFE` | Wire | 不需金鑰即可讀出 `HFU1` 標頭（`format`、`version`、`kind`、`alg`、`kid`、`payload_bytes`） |
| `hfu_hkdf_sha256(ikm, salt, info, out_len)` | `IMMUTABLE` | `PARALLEL SAFE` | KDF | RFC 5869 HKDF-SHA256 金鑰衍生 |
| `hfu_blind_index(pt, key, context, out_bytes)` | `IMMUTABLE` | `PARALLEL SAFE` | Index | 領域分離的 BLAKE3 帶金鑰 MAC（hex），供加密欄位精確比對 B-tree 索引 |
| `hfu_argon2id_hash(password)` | `VOLATILE` | `PARALLEL SAFE` | Password | OWASP 基準參數的 Argon2id PHC 雜湊，使用作業系統 CSPRNG 鹽 |
| `hfu_argon2id_verify(password, phc_hash)` | `IMMUTABLE` | `PARALLEL SAFE` | Password | 常數時間 Argon2id PHC 驗證 |
| `hfu_kem_keygen(kid)` | `VOLATILE` | `PARALLEL SAFE` | Hybrid PQC KEM | 產生 `X25519 + ML-KEM-768`（FIPS 203）金鑰對 JSONB |
| `hfu_seal(pt, recipient_pk, aad, kid)` | `VOLATILE` | `PARALLEL SAFE` | Hybrid PQC KEM | 封裝成 `X25519 + ML-KEM-768 + XChaCha20-Poly1305` 信封 |
| `hfu_open(envelope, recipient_sk, aad)` | `IMMUTABLE` | `PARALLEL SAFE` | Hybrid PQC KEM | 解封 X25519 與 ML-KEM-768 兩份共享秘密，驗證並解密 |
| `hfu_sign_keygen(kid)` | `VOLATILE` | `PARALLEL SAFE` | Hybrid PQC Sig | 產生 `Ed25519 + ML-DSA-65`（FIPS 204）簽章金鑰對 JSONB |
| `hfu_sign(msg, sk, context, kid)` | `VOLATILE` | `PARALLEL SAFE` | Hybrid PQC Sig | 產生領域分離的 `Ed25519 + ML-DSA-65` 混合簽章 |
| `hfu_verify(msg, sig, pk, context)` | `IMMUTABLE` | `PARALLEL SAFE` | Hybrid PQC Sig | 只有 Ed25519 與 ML-DSA-65 都驗證通過才回傳 `true` |
| `hfu_chain_link(prev_hash, payload, context)` | `IMMUTABLE` | `PARALLEL SAFE` | Audit Chain | 64 字元 hex BLAKE3 雜湊，串接 `prev_hash`、`context` 與 `payload` |
| `hfu_chain_verify(entries, context)` | `IMMUTABLE` | `PARALLEL SAFE` | Audit Chain | 驗證 JSONB 稽核鏈，回報 `valid`、`count`、`first_broken_index`、`head_hash` |

### 為什麼使用 CSPRNG 的函式必須宣告為 `VOLATILE`

PostgreSQL 的 `IMMUTABLE` 承諾「相同輸入永遠得到相同輸出」，規劃器因此可以把它的結果拿來建索引、做常數摺疊，甚至在準備好的計畫中重複使用。但加密、封裝、簽章與金鑰產生每一次都會向作業系統 CSPRNG 取得新的隨機 nonce、鹽或金鑰：同一筆明文用同一把金鑰加密兩次，本來就應該得到兩個不同的密文，這正是語意安全的要求。若把這類函式誤標成 `IMMUTABLE`，資料庫可能快取或重複使用某一次的結果，導致 nonce 重複或每次都產生同一把「隨機」金鑰，直接破壞安全性。

因此 `hufu` 把 7 支會消耗隨機熵的函式（`hfu_aead_encrypt`、`hfu_aead_rewrap`、`hfu_argon2id_hash`、`hfu_kem_keygen`、`hfu_seal`、`hfu_sign_keygen`、`hfu_sign`）誠實標為 `VOLATILE`，而解密、驗證、盲索引、金鑰衍生與稽核鏈這些確定性運算則標為 `IMMUTABLE`。兩者全部是 `PARALLEL SAFE`，平行 Worker 可以放心執行。

## 欄位級 AEAD、AAD 防搬移與不停機金鑰輪替

以下取自 `tests/pg19_verify.sql` 第 3 段，在本機 PostgreSQL 19.0 重新執行的結果。先用 `hfu_hkdf_sha256` 從同一份主金鑰衍生出 `v1` 與 `v2` 兩把 DEK，以 `AES-256-GCM-SIV` 和 `kid = v1` 加密一筆薪資資料，再用 `hfu_aead_rewrap` 在同一次輪替中換成 `v2` 金鑰並升級為 `XChaCha20-Poly1305`：

```text
  before_alg  | before_kid |     after_alg     | after_kid |          decrypted          
--------------+------------+-------------------+-----------+-----------------------------
 aes256gcmsiv | v1         | xchacha20poly1305 | v2        | TWD 185,000 / Lin, Mei-Ling
```

`hfu_inspect` 不需要金鑰就能看出輪替前後的 `alg` 與 `kid`，維運人員可以直接用 `WHERE hfu_inspect(ct)->>'kid' = 'v1'` 找出尚未輪替的資料列，分批 `UPDATE`，不必停機。

把綁定 `co=HoldCo_TW|row=1` 的密文搬到 `co=Sub_JP|row=1` 的脈絡下解密，驗證直接失敗：

```text
NOTICE:  AAD cross-row transplant blocked: hfu_aead_decrypt: authentication failed (ciphertext, header, AAD, or key mismatch)
```

盲索引與 Argon2id 的驗證結果：相同輸入得到相同盲索引、不同 `context` 得到不同盲索引（領域分離），Argon2id 正確密碼通過、錯誤密碼被拒：

```text
 bi_deterministic | bi_domain_separated | bi_hex_len | argon2_ok | argon2_reject_wrong 
------------------+---------------------+------------+-----------+---------------------
 t                | t                   |         32 | t         | f
```

## 水獺 × 台灣狐蝠：跨國合併底稿的後量子混合信封、簽章與稽核鏈

`tests/pg19_verify.sql` 第 5 段把第十九隻水獺與第二十隻台灣狐蝠串在同一個 `WITH` CTE 裡，全程只在 PostgreSQL 19 記憶體內流動 `jsonb` 與 `text`：

1. `sht_consolidate_tb` 計算台灣母公司 `HoldCo_TW`、日本子公司 `Sub_JP`（持股 80%，CTA `2200000`）與馬來西亞關聯企業 `Assoc_MY` 的 IFRS 10 集團合併 JSONB。
2. 台北總部以 `hfu_kem_keygen('hq-taipei-2026')` 產生混合 KEM 金鑰對，日本財務長以 `hfu_sign_keygen('jp-cfo-2026')` 產生混合簽章金鑰對。
3. 日本子公司只用總部公鑰，把合併底稿以 `hfu_seal` 封成 `x25519-mlkem768-xchacha20poly1305` 信封，AAD 綁定 `from=Sub_JP|to=HoldCo_TW|period=2026Q4`。
4. 日本財務長以 `hfu_sign` 對信封簽下 `ed25519-mldsa65` 混合簽章。
5. 台北總部以 `hfu_verify` 驗章、以 `hfu_open` 開封，並把信封與簽章依序寫入 BLAKE3 稽核鏈。

```sql
WITH consol AS (
    SELECT sht_consolidate_tb(
        '[
          {"entity":"HoldCo_TW","method":"parent","effective_pct":1.0,"assets":500000000,"liabilities":180000000,"equity":280000000,"revenue":300000000,"expenses":260000000,"cta":0},
          {"entity":"Sub_JP","method":"full","effective_pct":0.80,"assets":51600000,"liabilities":17200000,"equity":28000000,"revenue":46200000,"expenses":42000000,"cta":2200000},
          {"entity":"Assoc_MY","method":"equity","effective_pct":0.30,"assets":60000000,"liabilities":20000000,"equity":35000000,"revenue":50000000,"expenses":45000000,"cta":0}
        ]'::jsonb,
        '[
          {"assets":0,"liabilities":0,"equity":0,"revenue":-12000000,"expenses":-12000000},
          {"assets":-4500000,"liabilities":-4500000,"equity":0,"revenue":0,"expenses":0},
          {"assets":-720000,"liabilities":0,"equity":0,"revenue":0,"expenses":720000}
        ]'::jsonb
    )::text AS packet_json
),
hq_kem AS (SELECT hfu_kem_keygen('hq-taipei-2026') AS kp),
jp_sig AS (SELECT hfu_sign_keygen('jp-cfo-2026') AS kp),
sealed AS (
    SELECT c.packet_json, hq.kp AS hq_kp, jp.kp AS jp_kp,
        hfu_seal(c.packet_json, hq.kp->>'pk', 'from=Sub_JP|to=HoldCo_TW|period=2026Q4', 'hq-taipei-2026') AS envelope
    FROM consol c, hq_kem hq, jp_sig jp
),
signed AS (
    SELECT s.*,
        hfu_sign(s.envelope, s.jp_kp->>'sk', 'cross-border-consol-2026Q4', 'jp-cfo-2026') AS signature
    FROM sealed s
),
verified AS (
    SELECT s.packet_json, s.envelope, s.signature,
        hfu_inspect(s.envelope)->>'alg' AS env_alg,
        hfu_inspect(s.signature)->>'alg' AS sig_alg,
        hfu_verify(s.envelope, s.signature, s.jp_kp->>'pk', 'cross-border-consol-2026Q4') AS sig_valid,
        hfu_verify(s.envelope || 'X', s.signature, s.jp_kp->>'pk', 'cross-border-consol-2026Q4') AS sig_tamper_rejected,
        hfu_open(s.envelope, s.hq_kp->>'sk', 'from=Sub_JP|to=HoldCo_TW|period=2026Q4') AS opened_json
    FROM signed s
),
audit AS (
    SELECT v.*, hfu_chain_link('GENESIS', v.envelope, 'consol-audit-2026') AS h0 FROM verified v
),
audit2 AS (
    SELECT a.*, hfu_chain_link(a.h0, a.signature, 'consol-audit-2026') AS h1 FROM audit a
)
SELECT
    env_alg, sig_alg, sig_valid,
    (NOT sig_tamper_rejected) AS tamper_detected,
    (opened_json = packet_json) AS roundtrip_exact_match,
    (opened_json::jsonb->>'balanced')::boolean AS consol_balanced,
    (hfu_chain_verify(jsonb_build_array(
        jsonb_build_object('prev_hash', 'GENESIS', 'payload', envelope, 'hash', h0),
        jsonb_build_object('prev_hash', h0, 'payload', signature, 'hash', h1)
    ), 'consol-audit-2026')->>'valid')::boolean AS audit_chain_valid,
    (hfu_chain_verify(jsonb_build_array(
        jsonb_build_object('prev_hash', 'GENESIS', 'payload', envelope, 'hash', h0),
        jsonb_build_object('prev_hash', h0, 'payload', signature || 'TAMPER', 'hash', h1)
    ), 'consol-audit-2026')->>'first_broken_index')::int AS broken_chain_index
FROM audit2;
```

本機 PostgreSQL 19.0 實測輸出：

```text
              env_alg              |     sig_alg     | sig_valid | tamper_detected | roundtrip_exact_match | consol_balanced | audit_chain_valid | broken_chain_index 
-----------------------------------+-----------------+-----------+-----------------+-----------------------+-----------------+-------------------+--------------------
 x25519-mlkem768-xchacha20poly1305 | ed25519-mldsa65 | t         | t               | t                     | t               | t                 |                  1
```

信封演算法是 `x25519-mlkem768-xchacha20poly1305`、簽章演算法是 `ed25519-mldsa65`；混合簽章驗證通過，信封尾端多一個 `X` 就被判定竄改；開封後的 JSON 與原始合併底稿逐字相同，且 `balanced = true`；稽核鏈完整時 `valid = true`，第 2 筆簽章被改動時 `first_broken_index = 1` 直接指出斷點。

## PostgreSQL 19.0 平行查詢實測（10,000 列）

`v0.1.0` 發布時在本機 PostgreSQL 19.0 對 10,000 列 `XChaCha20-Poly1305` 密文（每列各自綁定 AAD）執行 `EXPLAIN (ANALYZE)` 的結果：

| 函式 | 執行模式 | Workers Launched | Execution Time | 加速比 |
|---|---|---:|---:|---:|
| `hfu_aead_decrypt` | Serial（`max_parallel_workers_per_gather = 0`） | 0 | `22.840 ms` | 1.00× |
| `hfu_aead_decrypt` | Parallel（`max_parallel_workers_per_gather = 4`） | 4 | **`12.030 ms`** | **1.90×** |
| `hfu_blind_index` | Serial（`max_parallel_workers_per_gather = 0`） | 0 | `6.088 ms` | 1.00× |
| `hfu_blind_index` | Parallel（`max_parallel_workers_per_gather = 4`） | 4 | `10.988 ms` | 0.55× |

`hfu_aead_decrypt` 在 4 個 Worker 下從 `22.840 ms` 降到 `12.030 ms`，加速 1.90 倍。`hfu_blind_index` 本身極快，單工 10,000 列只要 `6.088 ms`（每列約 0.6 微秒），此時啟動 4 個 Worker 的固定成本反而超過 BLAKE3 本身的運算時間，所以 10,000 列規模下平行版本是 `10.988 ms`；平行化的效益要在資料量更大時才會顯現。

### CLI 微型基準

獨立 CLI `hufu bench --iterations 500` 在同一台主機上的一次量測（AEAD 與盲索引各跑 500 次，後量子項目各跑 25 次，數字為該批次的總耗時）：

```json
{
  "aead_xchacha_decrypt_ms": 1.01,
  "aead_xchacha_encrypt_ms": 1.2,
  "blind_index_ms": 0.16,
  "hybrid_kem_seal_open_ms": 6.78,
  "hybrid_sig_sign_verify_ms": 20.41,
  "iterations": 500,
  "pqc_iterations": 25
}
```

換算下來，XChaCha20-Poly1305 加密與解密 500 次各約 1 ms，BLAKE3 盲索引 500 次約 0.16 ms；後量子混合信封封裝加開封 25 次約 6.78 ms，混合簽章加驗章 25 次約 20.41 ms，成本主要落在 ML-DSA-65 簽章上。

## 開源專案與三平台 CLI 下載

- **原始碼與完整 PG 19.0 驗證腳本**：[bunko666-cloud/hufu](https://github.com/bunko666-cloud/hufu)（Apache-2.0，附 `tests/pg19_verify.sql`）
- **預編譯三平台 CLI（v0.1.0）**：[Release v0.1.0](https://github.com/bunko666-cloud/hufu/releases/tag/v0.1.0)（`linux-x86_64`、`macos-arm64`、`macos-x86_64` 與 `SHA256SUMS.txt`）
- **搭配使用**：[水獺 shuita 0.1.0 技術介紹](/posts/shuita-pg19-group-consolidation-ias21-huanghoudiao-reciprocal/)

```bash
hufu info
hufu keygen --kind sym --kid v1
hufu keygen --kind kem --kid hq-taipei-2026
hufu keygen --kind sign --kid jp-cfo-2026
hufu bench --iterations 500
```

從第十九隻水獺的跨國集團合併報表，到第二十隻台灣狐蝠的欄位級抗誤用加密與後量子混合通訊，集團資料從「算得對」走向「傳得安全、存得長久」，而這些運算依然留在 PostgreSQL 19 記憶體裡，貼著資料本身完成。
