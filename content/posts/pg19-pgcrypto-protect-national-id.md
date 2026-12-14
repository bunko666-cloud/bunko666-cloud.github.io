---
title: "PG extension 專欄｜pgcrypto：客戶表被整份帶走，拿到的人只看到一堆亂碼——身分證字號該怎麼鎖"
date: 2026-12-14T08:36:54+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "pgcrypto", "資料加密", "個資保護", "身分證字號", "HMAC", "金鑰管理", "實機實測"]
categories: ["資料庫實戰"]
summary: "客戶表被整份帶走，裡面有幾萬筆身分證字號和電話——拿到的人，看到的是名單，還是亂碼？pgcrypto 是 PostgreSQL 內建 contrib 的加密擴充。前半篇用白話講清楚雜湊、加密、密碼雜湊是三件不同的事，以及「加密之後怎麼查」與「鑰匙放哪裡」這兩個真正的難題；後半篇給工程師：PG 19.0 與 pgcrypto 1.4 的實測——為什麼單純雜湊擋不住身分證字號、bf 與 sha512crypt 的差別、HMAC 盲索引、公鑰加密與 gpg 互通的 AEAD 陷阱、金鑰如何從日誌漏出去，以及金鑰管理的四層做法。"
---

![同一張客戶表被整份帶走：沒加密是名單，加密後是亂碼](/images/posts/pg19-pgcrypto-protect-national-id/pgcrypto-story.png)

## 客戶表被整份帶走的那一天

先講一個假設的情境（人物與資料都是虛構的）。

一家賣茶葉的網路商店，客戶不到三萬人。老闆週一早上接到一通電話：「你們的客戶資料，我在一個論壇上看到了。」原因很平凡：去年有位工程師離職前，把一份資料庫備份檔複製到自己的雲端硬碟，後來那個資料夾的分享設定被誤開成「知道連結的人都能看」。

備份檔打開來，客戶表是這個樣子：

| 姓名 | 身分證字號 | 電話 |
|---|---|---|
| 林小春 | A212345679 | 0900-000-001 |
| 陳大同 | B123456780 | 0900-000-002 |

整份名單，一行不少。身分證字號加電話，足夠讓人冒名申辦電信門號、盜刷、做詐騙。老闆接下來要做的是通報、道歉、賠償，而且客人信任回不來。

同一份備份檔，如果那兩個欄位事先鎖過，打開來看到的是這樣：

| 姓名 | 身分證字號 | 電話 |
|---|---|---|
| 林小春 | \xc30d04090302… | \xc30d04090302… |
| 陳大同 | \xc30d04090302… | \xc30d04090302… |

拿到檔案的人，只有名單和一堆看不懂的位元組。這不代表事情沒發生，但**「檔案被拿走」和「身分證字號被拿走」從此是兩件不同的事**。

我以前常在課堂上介紹各種 PostgreSQL extension，這是「PG extension 專欄」的第三篇：**pgcrypto**。前兩篇是同一位作者 Daniel Vérité 的 [icu_ext：民國年、和暦、農曆、國字大寫金額與筆畫排序](/posts/pg19-icu-ext-roc-era-chinese-numerals/)，以及 [permuteseq：流水號會洩漏你的訂單量](/posts/pg19-permuteseq-german-tank-problem/)；pgcrypto 則是 PostgreSQL 自己附的 contrib 模組，多半隨 contrib 套件一起裝。這篇的前半段不寫程式也看得懂；後半段「給工程師的深入篇」才是硬派的實測。

## 先分清楚：雜湊、加密、密碼雜湊是三件事

很多人把這些通通叫「加密」，但用途完全不同。用錯工具，資料照樣被還原。

![四種工具：雜湊、HMAC、加密、密碼雜湊各自的用途與限制](/images/posts/pg19-pgcrypto-protect-national-id/pgcrypto-hero.png)

- **雜湊（digest）**：把資料壓成一段固定長度的「指紋」，**不能還原**。適合檢查檔案有沒有被改過。但如果要藏的東西本來就很有限，例如身分證字號（一個英文字母加九個數字，而且最後一碼是檢查碼），別人把所有可能的號碼都算一次指紋、再對照，就找得出來。我們在實測裡示範了這件事。
- **HMAC**：有金鑰的指紋。沒有金鑰的人，連窮舉都做不到。它的另一個用途，是讓加密過的欄位「還查得到」，下一節會講。
- **加密（pgp_sym_encrypt 等）**：有鑰匙才能還原，而且每次加密的結果都不同。用來保護身分證字號、電話這種**之後還要讀出來**的資料。
- **密碼雜湊（crypt）**：專門給「使用者密碼」用的，故意算得很慢、自帶隨機的鹽。**只拿來驗證**，不拿來還原。

白話的使用原則：

1. **使用者密碼**：用密碼雜湊，永遠不需要、也不應該能還原。
2. **身分證字號、電話、地址**：用加密，因為你之後還要讀出來給後台看。
3. **想用身分證字號找人**：多存一欄 HMAC 做的「盲索引」（後半篇會示範）。加密過的欄位不能直接拿來 WHERE，因為同一個號碼，每次加密出來的密文都不一樣。

## 加密之後，還有兩個真正的難題

**難題一：怎麼查？**客服打來問：「我身分證字號 F134567896，幫我查一下訂單。」資料庫裡存的是亂碼，總不能每一列都解開來比對。解法就是上面說的盲索引：多一欄用金鑰算出的指紋，查詢時用同一把金鑰算一次，再去比對指紋。代價是它只能查「等於」，而且同一個號碼的指紋永遠一樣，所以**能看出哪幾列是同一個人**。

**難題二：鑰匙放哪裡？**這才是加密最容易失敗的地方。鑰匙如果就寫在 SQL 裡、寫在程式碼裡、和資料放在同一個備份檔裡，等於把保險箱的鑰匙貼在保險箱上。我們把做法整理成四層，從容易做到嚴謹：

- **第一層**：鑰匙用「參數」傳給資料庫，不要寫死在 SQL 字串裡（寫死的鑰匙會出現在查詢監控和錯誤日誌）。
- **第二層**：收緊日誌與監控，日誌檔本身要當機敏檔。
- **第三層**：鑰匙放在資料庫裡一個只有特定函式能讀的地方，應用程式的帳號連碰都碰不到。
- **第四層**：鑰匙放在資料庫外面，由應用程式或金鑰管理服務（KMS）持有。

一般系統做到一、二層；有身分證字號這類個資，建議做到第三層；金融等級才需要第四層。後半篇每一層都有實測。

### 它不是魔法：先知道這幾件事

1. **加密只防「資料被拿走」，不防「系統被入侵」。**如果攻擊者能以資料庫的身分直接執行查詢，而鑰匙就在資料庫裡，他一樣讀得到明文。
2. **資料庫管理員看得到一切。**pgcrypto 是在資料庫伺服器裡面運算的，手冊也明說：資料和密碼在客戶端與伺服器之間是明文，你得信任系統與資料庫管理員，或者改成在應用程式端加密。
3. **加密欄位會失去查詢能力**：不能 LIKE、不能排序、不能範圍查詢。要付出的是設計上的取捨。
4. **遮罩也要想過。**客服畫面顯示 A12****789 看似安全，但前三碼加後三碼，已經洩漏了十碼裡的六碼。
5. 這篇是**功能驗證**，沒有做任何效能測試。

---

## 給工程師的深入篇

> 環境：Rocky Linux 10.3（kernel 6.12）、PostgreSQL 19.0（PGDG 套件，contrib 已安裝）、pgcrypto 1.4、OpenSSL 3.5、GnuPG 2.4.5，資料庫編碼 UTF8。以下輸出都是 2026-12-14 實機執行的結果；為了讓輸出一致，示範時把 lc_messages 設成 C。範例中的姓名、身分證字號、電話全部是虛構的：身分證字號是我們依檢查碼規則自己算出來的，格式正確，但**不屬於任何人**（巧合在所難免，請勿當真）。

### 0. 這個版本有什麼

```sql
CREATE EXTENSION pgcrypto;
\dx pgcrypto
```

```text
 Name     | Version | Default version | Schema | Description
 pgcrypto | 1.4     | 1.4             | public | cryptographic functions
```

- 擴充模組共有 **37 個函式**；PG 19.0 的 pgcrypto 就是 1.4 版。
- 手冊標示這個模組是 trusted：有該資料庫 CREATE 權限的一般使用者也能安裝。它需要 OpenSSL。
- 叢集目前的相關設定：`fips_mode()` 回傳 `f`；`SHOW pgcrypto.builtin_crypto_enabled` 是 `on`（可選 on／off／fips，只有超級使用者能改）；`ssl` 是 `off`（我們這台只走本機 Unix socket；手冊 F.26.8.3 的提醒是：連線沒加密時，密碼和資料會以明文經過網路）。
- 沒有找到 pgcrypto 的 bug。

### 1. digest 與 hmac：為什麼單純雜湊擋不住身分證字號

```sql
SELECT encode(digest('A123456789', 'sha256'), 'hex');
-- 51ff20a57253f7f0ee3a9bffe86a86a2141c716b2f554b2bf6429df50e538c13

SELECT encode(hmac('A123456789', 'demo-secret-key-1', 'sha256'), 'hex') AS hmac_key1,
       encode(hmac('A123456789', 'demo-secret-key-2', 'sha256'), 'hex') AS hmac_key2;
-- 0e9254cd5783d3aa72ce03bf197ac6b79a986a6ff9a908c7902402166f5ed8fa
-- 4016067e0c6a76bd15beece16e5b43650ca41c3300ba35433038f1b8bf9fcde7
```

兩個小發現：

- 手冊說 digest 的「標準演算法」是 md5、sha1、sha224、sha256、sha384、sha512，**OpenSSL 認得的演算法也會被自動接上**。我們實測 `digest('x','sha3-256')` 得到 `741efa311f97686956946758e0d95f70f11ff2da4f2feb7c54314f44134ac49f`，與 openssl 命令列算出的 SHA3-256 逐位相同；不存在的名稱會報 `Cannot use "nosuch": No such hash algorithm`。
- 同樣的輸入加不同金鑰，HMAC 完全不同；同樣的輸入、同樣的金鑰，結果永遠一樣——這是它能拿來當索引的原因，也是它會洩漏「等值」的原因。

**身分證字號的空間有多大？**第一碼是 26 個英文字母，第二碼是性別（1、2；新式居留證是 8、9），後面七碼任意，最後一碼是檢查碼、由前面算出來，所以：

```sql
SELECT 26 * 2 * 10000000 AS ids_for_gender_1_2,
       26 * 4 * 10000000 AS ids_incl_foreign_resident_8_9;
--  520000000 |  1040000000
```

只有 5.2 億到 10.4 億種。對現代硬體，這不是障礙。（本文不做速度測試，不給數字。）我們只在一個很小的子空間做示範：假設攻擊者已知某人的號碼以 `A12345` 開頭，後三碼未知，只剩 1000 個候選。檢查碼規則寫成 SQL 是這樣（字母換成兩位數、加權後要能被 10 整除）：

```sql
CREATE FUNCTION roc_letter_value(l text) RETURNS int
LANGUAGE sql IMMUTABLE STRICT AS
$$ SELECT position(l IN 'ABCDEFGHJKLMNPQRSTUVXYWZIO') + 9 $$;

CREATE FUNCTION roc_id_make(letter text, gender int, serial7 int) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT AS $f$
DECLARE
  n int := roc_letter_value(letter);
  body text := gender::text || lpad(serial7::text, 7, '0');
  s int; i int;
BEGIN
  s := n / 10 + (n % 10) * 9;
  FOR i IN 1..8 LOOP
    s := s + substr(body, i, 1)::int * (9 - i);
  END LOOP;
  RETURN letter || body || ((10 - s % 10) % 10)::text;
END $f$;

SELECT roc_id_make('A', 1, 2345678);   -- A123456789（網路上最常見的範例號碼，檢查碼成立）
```

外洩的欄位如果是純 SHA-256：

```sql
-- 攻擊者：枚舉後三碼，雜湊後與外洩的值比對
WITH cand AS (
  SELECT roc_id_make('A', 1, s) AS id FROM generate_series(2345000, 2345999) AS s
)
SELECT count(*) AS candidates,
       (SELECT id FROM cand WHERE encode(digest(id, 'sha256'), 'hex') = :'leaked_hash') AS recovered_id
FROM cand;
--  candidates | recovered_id
--        1000 | A123456789
```

同一份外洩，如果欄位是 `hmac(id, 金鑰, 'sha256')`，攻擊者沒有金鑰：

```text
 candidates | recovered_id_with_plain_hash | recovered_if_key_known
       1000 | [NULL]                       | A123456789
```

純雜湊被還原；HMAC 在沒有金鑰時還原不了，有金鑰時才可以。

### 2. 密碼：crypt() 與 gen_salt()

```sql
SELECT gen_salt('bf') AS bf_default, gen_salt('bf', 10) AS bf_10, gen_salt('bf', 12) AS bf_12;
-- $2a$06$ReynHBlOFcuhJR8JGwJxVO | $2a$10$QoLRPM9rwNfsXOi/dvxuEu | $2a$12$22atuGuE5l8/ShexFcThxO

SELECT gen_salt('sha256crypt'), gen_salt('sha512crypt'), gen_salt('sha512crypt', 100000);
-- $5$rounds=5000$cGdc.4.sOSc2AVeY | $6$rounds=5000$YkYC4aRN2JqP9nzH | $6$rounds=100000$dmsl8mx4TeW/0YGz

SELECT gen_salt('md5'), gen_salt('xdes'), gen_salt('des');
-- $1$F2beo.RG | _J9..n.sG | tD
```

- PG 19 的手冊（Table F.19）列出六種演算法：`bf`、`md5`、`xdes`、`des`，以及 `sha256crypt`、`sha512crypt`（手冊說這兩個預設輪數 5000 對現代硬體偏低，可以調高）。
- **bf 的 cost 預設是 6**（可設 4 到 31），每加 1，工作量加倍；手冊 Table F.21 的舊機器數字也是大約兩倍遞增。我們範例用 10。這個值該設多少，要依你能接受的登入延遲在自己的機器上量；本文不量。

同一個密碼，每次雜湊都不同（鹽是隨機的），但都能驗證：

```sql
BEGIN;
CREATE TEMP TABLE users_demo (name text PRIMARY KEY, pwhash text NOT NULL);
INSERT INTO users_demo VALUES ('amy', crypt('correct horse battery staple', gen_salt('bf', 10)));

SELECT (pwhash = crypt('correct horse battery staple', pwhash)) AS right_pw,
       (pwhash = crypt('wrong password', pwhash))                 AS wrong_pw
FROM users_demo WHERE name = 'amy';
--  right_pw | wrong_pw
--  t        | f
ROLLBACK;
```

驗證的寫法是「拿儲存的雜湊當鹽，再算一次，比較是否相同」。幾個實測的細節：

| 演算法 | 預設輪數下的輸出長度 | 密碼長度限制（實測） |
|---|---|---|
| des | 13 | 只看前 8 個字元（`abcdefgh` 與 `abcdefghXXXX` 判定相同） |
| xdes | 20 | 只看前 8 個字元 |
| md5 | 34 | 不限 |
| bf | 60 | **只看前 72 bytes**（第 73 個字元起不同，仍判定相同） |
| sha256crypt | 75 | 不限 |
| sha512crypt | 118 | 不限（超過 72 bytes 不同，判定不同） |

手冊表列 sha256crypt 80、sha512crypt 123，是 rounds=999999999（九位數）時的最大長度；預設的 rounds=5000 是四位數，所以實測少 5。

- **升級舊雜湊很容易**：舊的 `$1$`（md5）雜湊照樣驗證得過；使用者登入成功時，用 `crypt(密碼, gen_salt('bf', 10))` 重算並 UPDATE，就換成了 `$2a$`。
- 查無此使用者時，上面的查詢回傳 0 列，不是 NULL；而 `crypt(NULL, …)` 會回傳 NULL（手冊 F.26.8.2：任何引數為 NULL，結果就是 NULL）。登入流程要處理這兩種情況，別讓「NULL」被當成通過。
- 輪數邊界：`gen_salt('bf', 3)`、`('bf', 32)`、`('sha512crypt', 999)`、偶數的 `('xdes', 726)` 都回 `gen_salt: Incorrect number of rounds`；未知演算法回 `Unknown salt algorithm`。

**`pgcrypto.builtin_crypto_enabled`**：這是手冊 F.26.7 列的設定，只管 `gen_salt()` 和 `crypt()`：

```sql
BEGIN;
SET LOCAL pgcrypto.builtin_crypto_enabled = 'off';
SELECT gen_salt('bf');
-- ERROR:  use of built-in crypto functions is disabled
ROLLBACK;
```

設成 off 時，`digest()` 和 `pgp_sym_encrypt()` 都還能用（手冊也這麼說）。設成 `fips` 時，只有在 OpenSSL 真的處於 FIPS 模式才會停用；我們這台 `fips_mode()` 是 `f`，所以 `crypt()` 照常運作。

### 3. 欄位加密：pgp_sym_encrypt / pgp_sym_decrypt

```sql
SELECT pgp_sym_encrypt('A123456789', 'demo-key') AS c1,
       pgp_sym_encrypt('A123456789', 'demo-key') AS c2;
-- \xc30d04070302f052b1d13b27…   \xc30d040703027b426df897ef…

SELECT pgp_sym_encrypt('A123456789', 'demo-key') = pgp_sym_encrypt('A123456789', 'demo-key');  -- f
SELECT pgp_sym_decrypt(pgp_sym_encrypt('A123456789', 'demo-key'), 'demo-key');                  -- A123456789
SELECT pgp_key_id(pgp_sym_encrypt('x', 'k'));                                                    -- SYMKEY
```

同樣的明文、同樣的密碼，兩次密文不同（內含隨機的 session 資料與鹽）。**所以加密欄位不能用 = 去比對**。一個 10 字元的身分證字號，密文是 **76 bytes**；預設演算法是 AES-128，改成 `cipher-algo=aes256` 大小不變。

壓縮選項對短資料沒有好處，對長文字才有：

| 資料 | 不壓縮 | compress-algo=1 (ZIP) | compress-algo=2 (ZLIB) |
|---|---|---|---|
| 10 bytes 的身分證字號 | 76 | 81 | 87 |
| 3000 bytes 的重複中文備註 | 3068 | 112 | 118 |

其他實測：

- 中文：`pgp_sym_decrypt(pgp_sym_encrypt('王小明','k','unicode-mode=1'),'k')` 正常往返。
- `armor()` / `dearmor()` 把二進位密文轉成可貼進文字檔的 `-----BEGIN PGP MESSAGE-----`；`armor()` 還能加標頭，`pgp_armor_headers()` 讀得回來。
- **錯的金鑰**：`ERROR: Wrong key or corrupt data`。對 bytea 內容用 `pgp_sym_decrypt`（文字版）：`ERROR: Not text data`，要改用 `pgp_sym_decrypt_bytea`。
- **NULL 會傳染**：明文是 NULL 或**金鑰是 NULL**，密文都是 NULL。如果你的程式「查不到金鑰就得到 NULL」，沒設 NOT NULL 的欄位會靜默寫入 NULL，而不是報錯。加密欄位請設 `NOT NULL`。
- 手冊不建議使用的原始 `encrypt()`：預設 IV 全是 0，同樣明文得到同樣密文（兩次都是 `c2149cc5ab2ea6f313910eb4e104dc8c`）；`encrypt_iv()` 搭配隨機 IV 才會每次不同。除非你有特殊理由，用 pgp_* 就好。

**不能 WHERE，也不能偷偷解開再比**：

```sql
CREATE TEMP TABLE t_enc (id int, nid_enc bytea);
INSERT INTO t_enc VALUES (1, pgp_sym_encrypt('A123456789', 'demo-key')), (2, pgp_sym_encrypt('B234567891', 'demo-key'));

SELECT id FROM t_enc WHERE nid_enc = pgp_sym_encrypt('A123456789', 'demo-key');   -- 0 列
SELECT id FROM t_enc WHERE pgp_sym_decrypt(nid_enc, 'demo-key') = 'A123456789';   -- 1 列，但：

EXPLAIN (COSTS OFF) SELECT id FROM t_enc WHERE pgp_sym_decrypt(nid_enc, 'demo-key') = 'A123456789';
--  Seq Scan on t_enc
--    Filter: (pgp_sym_decrypt(nid_enc, 'demo-key'::text) = 'A123456789'::text)
```

第二種寫法找得到，但每一列都要解密；而且請注意 **EXPLAIN 的計畫把金鑰原樣印了出來**——這是第 8 節要談的。

### 4. 盲索引：用 HMAC 做等值查詢

做法是兩欄並存：`nid_enc` 存密文（用來還原），`nid_idx` 存 `hmac(號碼, 索引金鑰, 'sha256')`（用來查詢），並在 `nid_idx` 上建索引。

![加密欄位怎麼查：寫入時存兩份，查詢時用同一把金鑰算一次指紋](/images/posts/pg19-pgcrypto-protect-national-id/pgcrypto-blind-index.png)

我們建立了 5,006 筆虛構客戶（6 筆手工、5,000 筆隨機產生），查詢時走索引：

```text
EXPLAIN (COSTS OFF) SELECT id FROM shop.customers WHERE nid_idx = shop.nid_index('F134567896');

 Bitmap Heap Scan on customers
   Recheck Cond: (nid_idx = shop.nid_index('F134567896'::text))
   ->  Bitmap Index Scan on customers_nid_idx
         Index Cond: (nid_idx = shop.nid_index('F134567896'::text))
```

（`shop.nid_index()` 是第 7 節的函式，金鑰藏在裡面，所以計畫裡看不到金鑰。）

代價也要實測。我們故意讓「王小明」註冊兩次（第 3 與第 6 筆），**不需要金鑰**，就能從索引欄看出這兩列是同一個人：

```sql
SELECT encode(nid_idx,'hex') AS idx_hex, count(*) AS n, array_agg(id ORDER BY id) AS ids
FROM shop.customers GROUP BY nid_idx HAVING count(*) > 1;
--  a1808ed3d9abcc45a90c2e9e7cb32707e90d07f736d74dcccc9a00d96ede635a | 2 | {3,6}

SELECT count(*) AS rows_visible, count(DISTINCT nid_enc) AS distinct_ciphertexts, count(DISTINCT nid_idx) AS distinct_idx
FROM shop.customers;
--  5006 | 5006 | 5005
```

密文 5,006 種（全部不同），索引值 5,005 種（一組重複）。所以盲索引的取捨是：

- **只能查「等於」**；不能 LIKE、範圍、排序。
- **洩漏等值與頻率**：同一個值永遠對到同一個索引值。攻擊者拿到整張表，就知道哪些列是同一個人、哪個值最常出現。
- **索引金鑰要與資料金鑰分開**，而且索引金鑰外洩的後果，等同於第 1 節的窮舉。

### 5. 公鑰加密：前台只能鎖，後台才能開

情境：網站前台把客人填的資料直接加密後存進資料庫，**前台根本不該有解密能力**；只有後台人員持有私鑰。這正是 `pgp_pub_encrypt` 的用途。

pgcrypto 的金鑰格式有限制（手冊 F.26.3.10）：不支援簽章、**不支援用主金鑰加密**、不支援多個子金鑰。所以我們用 GnuPG 產生「簽章用主金鑰＋一個加密子金鑰」，私鑰設密碼：

```bash
gpg --batch --pinentry-mode loopback --passphrase '示範密碼' \
    --quick-generate-key "Shop Backoffice <backoffice@example.invalid>" rsa3072 sign never
gpg --batch --pinentry-mode loopback --passphrase '示範密碼' \
    --quick-add-key <主金鑰指紋> rsa3072 encr never
gpg -a --export <指紋> > backoffice.pub.asc
gpg --batch --pinentry-mode loopback --passphrase '示範密碼' -a --export-secret-keys <指紋> > backoffice.sec.asc
```

```sql
-- 前台：只有公鑰
SELECT pgp_pub_encrypt('A123456789', dearmor(:'pub'), 'cipher-algo=aes256');
-- 密文 460 bytes；同一明文兩次，密文不同
SELECT pgp_key_id(dearmor(:'pub')), pgp_key_id(dearmor(:'sec')), pgp_key_id(ct) FROM inbox LIMIT 1;
-- 89220D1626C0994D | 89220D1626C0994D | 89220D1626C0994D   （都是「加密子金鑰」的 ID，不是主金鑰的 ID）

-- 後台：私鑰＋密碼
SELECT pgp_pub_decrypt(ct, dearmor(:'sec'), '示範密碼') FROM inbox WHERE id = 1;   -- A123456789
```

邊界一次測完：

| 做法 | 結果 |
|---|---|
| 用公鑰去解密 | `Cannot decrypt with public key` |
| 用私鑰去加密 | `Refusing to encrypt with secret key` |
| 私鑰有密碼但沒給 | `Need password for secret key` |
| 密碼給錯 | `Wrong key or corrupt data` |
| 用另一把不相干的私鑰 | `Wrong key` |

**與 gpg 命令列互通**：pgcrypto 產生的 armor 密文，`gpg --decrypt` 可以解開（輸出 `A123456789`），反方向則有兩個坑：

1. **AEAD 陷阱**。GnuPG 2.4.5 新產生的金鑰，預設宣告支援 AEAD（OCB）；之後用這把公鑰加密的訊息，gpg 會產出 AEAD 封包（`:aead encrypted packet: cipher=9 aead=2`），**pgcrypto 讀不了**，而且錯誤訊息很誤導，只說 `Wrong key or corrupt data`。我們試過 `--rfc4880`、`--force-mdc`、`--personal-aead-preferences none` 都沒用，因為是金鑰本身宣告了偏好。解法是改金鑰的偏好清單，拿掉 AEAD，再重新匯出公鑰：

   ```bash
   printf 'setpref AES256 AES192 AES SHA256 SHA1 ZLIB ZIP\ny\nsave\n' | \
     gpg --batch --command-fd 0 --pinentry-mode loopback --passphrase '示範密碼' --edit-key <指紋>
   ```

   改完後 `features` 從 07 變成 05、不再有 `pref-aead-algos`，gpg 才改用一般的 MDC 封包。
2. gpg 加密的內容是二進位的 literal packet，`pgp_pub_decrypt` 會說 `Not text data`，要改用 `pgp_pub_decrypt_bytea`，再 `convert_from(…, 'UTF8')`：

   ```sql
   SELECT convert_from(pgp_pub_decrypt_bytea(dearmor(:'gpgct'), dearmor(:'sec'), '示範密碼'), 'UTF8');
   -- A123456789 (encrypted by gpg CLI)
   ```

![公鑰加密：前台只有公鑰，資料庫只有密文，後台才有私鑰](/images/posts/pg19-pgcrypto-protect-national-id/pgcrypto-public-key.png)

### 6. 亂數與 UUID

```sql
SELECT encode(gen_random_bytes(16), 'hex');   -- 每次不同
SELECT gen_random_bytes(1025);                 -- ERROR:  Length not in range（上限 1024）
SELECT n.nspname, p.proname, p.prosrc FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE p.proname = 'gen_random_uuid';
--  pg_catalog | gen_random_uuid | gen_random_uuid     ← 核心函式
--  public     | gen_random_uuid | pg_random_uuid      ← pgcrypto 保留的相容包裝
```

`gen_random_uuid()` 早就是核心函式，不需要 pgcrypto；pgcrypto 1.4 仍保留一個同名的包裝（手冊標示為過時）。新專案直接用核心的就好。

### 7. 完整的小例子：客戶表、遮罩、權限

設計重點：

- `customers` 表：`nid_enc`（密文）、`nid_idx`（盲索引）、`phone_enc`（密文）。
- 金鑰放在一張只有擁有者能讀的表；取金鑰的函式是 `SECURITY DEFINER`，**一定要加 `SET search_path`**（原因見 8.3）。
- 兩個角色：`clerk`（客服）只能用遮罩檢視表與「用身分證查人」的函式；`backoffice`（後台）還可以看完整號碼，但每次都要寫理由，留下紀錄。

```sql
CREATE FUNCTION shop.mask_nid(p_enc bytea) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS
$$ SELECT left(x, 3) || '****' || right(x, 3)
   FROM (SELECT pgp_sym_decrypt(p_enc, shop.k('data_key')) AS x) t $$;

CREATE VIEW shop.customers_masked AS
  SELECT id, name, shop.mask_nid(nid_enc) AS national_id, shop.mask_phone(phone_enc) AS phone
  FROM shop.customers;

CREATE FUNCTION shop.find_by_national_id(p_nid text)
RETURNS TABLE (id int, name text, national_id text, phone text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS
$$ SELECT c.id, c.name, shop.mask_nid(c.nid_enc), shop.mask_phone(c.phone_enc)
   FROM shop.customers c WHERE c.nid_idx = shop.nid_index(p_nid) $$;

CREATE FUNCTION shop.reveal_national_id(p_id int, p_reason text) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $f$
DECLARE r text;
BEGIN
  IF p_reason IS NULL OR length(trim(p_reason)) < 4 THEN RAISE EXCEPTION 'a reason is required'; END IF;
  INSERT INTO shop.access_log (customer_id, reason) VALUES (p_id, p_reason);
  SELECT pgp_sym_decrypt(nid_enc, shop.k('data_key')) INTO r FROM shop.customers WHERE id = p_id;
  RETURN r;
END $f$;
```

（完整的建表、金鑰函式與授權語句較長，這裡省略；原則是：資料表與金鑰表對 PUBLIC 全部撤銷、函式預設也撤銷，再逐一授權。）

以客服身分實測：

```text
-- SET LOCAL ROLE clerk;
SELECT * FROM shop.customers_masked ORDER BY id LIMIT 6;
 id |        name        | national_id |    phone
  1 | 林小春             | A21****679  | 0900-***-001
  2 | 陳大同             | B12****780  | 0900-***-002
  3 | 王小明             | F13****896  | 0900-***-003
  ...
SELECT * FROM shop.find_by_national_id('F134567896');
  3 | 王小明             | F13****896  | 0900-***-003
  6 | 王小明（重複註冊） | F13****896  | 0900-***-006

SELECT * FROM shop.customers;           -- ERROR:  permission denied for table customers
SELECT * FROM shop.secrets;             -- ERROR:  permission denied for table secrets
SELECT shop.k('data_key');              -- ERROR:  permission denied for function k
SELECT shop.reveal_national_id(1, '客人來電查詢');
                                        -- ERROR:  permission denied for function reveal_national_id
SELECT shop.add_customer('壞資料', 'A123456788', '0900-000-099');
                                        -- ERROR:  invalid national id format
```

後台身分：`reveal_national_id(3, '退款對帳')` 回傳 `F134567896`，並在 `access_log` 多一列（誰、哪個客戶、理由）；理由留空則報 `a reason is required`。另外：從密文欄位直接找明文（`position('F134567896'::bytea in nid_enc) > 0`）全表是 `f`。

我們踩到的兩個坑：

- 檢視表裡呼叫的函式，**EXECUTE 權限是以「呼叫者」檢查**，不是檢視表擁有者。第一版客服一查檢視表就得到 `permission denied for function mask_nid`，要把遮罩函式也授權給客服角色（它們是 SECURITY DEFINER，只會吐出遮罩後的文字）。
- 這個遮罩格式（前三後三）仍洩漏十碼裡的六碼。正式環境建議只留後三碼，或乾脆不顯示。

### 8. 金鑰管理：四層做法與實測

前面所有的加密，都建立在「金鑰沒有外洩」之上。這一節把金鑰從哪裡漏出去、怎麼補，分四層做實測。

![金鑰管理的四層做法，以及依風險的建議](/images/posts/pg19-pgcrypto-protect-national-id/pgcrypto-key-layers.png)

先看這台叢集的日誌相關設定（出廠預設，我們沒有改動，下面所有示範只用工作階段內的 `SET LOCAL`，不動叢集設定）：

| 設定 | 值 | 誰能改 |
|---|---|---|
| log_statement | none | superuser |
| log_min_duration_statement | -1 | superuser |
| log_min_error_statement | error | superuser |
| log_parameter_max_length | -1（無上限） | superuser |
| log_parameter_max_length_on_error | 0（錯誤時不記參數） | 一般使用者 |
| shared_preload_libraries | （空，沒載入 pg_stat_statements） | 需重啟 |

#### 8.1 第一層：金鑰用參數傳，不要寫成字面值

字面值金鑰會出現在這些地方，我們逐一實測：

```sql
-- (a) 目前執行中的查詢文字（任何能看 pg_stat_activity 的人）
SELECT pgp_sym_encrypt('x', 'LITERAL-KEY-A') IS NOT NULL AS ok, query
FROM pg_stat_activity WHERE pid = pg_backend_pid();
--  query: SELECT pgp_sym_encrypt('x', 'LITERAL-KEY-A') IS NOT NULL AS ok, query FROM pg_stat_activity ...

-- (b) 改用 bind 參數（psql 的 \bind，等同驅動程式的參數化查詢）
SELECT pgp_sym_encrypt($1, $2) IS NOT NULL AS ok, query
FROM pg_stat_activity WHERE pid = pg_backend_pid() \bind 'x' 'BIND-KEY-B' \g
--  query: SELECT pgp_sym_encrypt($1, $2) IS NOT NULL AS ok, query FROM pg_stat_activity ...

-- (c) SQL 層級的 PREPARE / EXECUTE —— 並不能保護金鑰
PREPARE enc(text, text) AS SELECT pgp_sym_encrypt($1, $2) IS NOT NULL;
EXECUTE enc('x', 'PREPARE-KEY-C');
--  pg_stat_activity 看到的是：EXECUTE enc('x', 'PREPARE-KEY-C');
```

重點在 (c)：**PREPARE/EXECUTE 的 EXECUTE 那一行本身還是把金鑰寫成字面值**，真正不出現的是「協定層」的參數（驅動程式的 prepared statement、psql 的 `\bind`）。

兩個一般人想不到的地方：

```text
EXPLAIN (COSTS OFF) SELECT id FROM shop.customers WHERE pgp_sym_decrypt(nid_enc, 'EXPLAIN-KEY-D') = 'x';
 Seq Scan on customers
   Filter: (pgp_sym_decrypt(nid_enc, 'EXPLAIN-KEY-D'::text) = 'x'::text)
```

錯誤日誌（`log_min_error_statement = error` 是預設，出錯時會把整句 SQL 記進伺服器日誌）：

```text
-- 字面值版本
ERROR:  Wrong key or corrupt data
STATEMENT:  SELECT pgp_sym_decrypt(pgp_sym_encrypt('x', 'right-key'), 'LITERAL-ERR-KEY-E');

-- bind 版本：STATEMENT 只剩佔位符，而且因為 log_parameter_max_length_on_error 預設是 0，參數也沒有被記錄
ERROR:  Wrong key or corrupt data
STATEMENT:  SELECT pgp_sym_decrypt(pgp_sym_encrypt('x', $1), $2)
```

我們自己也踩到：開發時用 psql 的 `:'變數'` 把整把私鑰（armor 文字）帶進 SQL，結果伺服器日誌的 STATEMENT 裡出現了 `-----BEGIN PGP PRIVATE KEY BLOCK-----`——psql 變數是**客戶端**把字串貼進 SQL 再送出，對伺服器來說就是字面值。

**但 bind 參數不是萬靈丹。**如果有人開了 `log_statement = 'all'`（依手冊，`log_min_duration_statement` 記錄的語句也一樣；我們只實測了 `log_statement`），參數預設照樣被記錄：

```sql
SET LOCAL log_statement = 'all';
SELECT pgp_sym_encrypt('x', 'ALL-LITERAL-KEY-G') IS NOT NULL;
SELECT pgp_sym_encrypt($1, $2) IS NOT NULL \bind 'x' 'ALL-BIND-KEY-H' \g
SET LOCAL log_parameter_max_length = 0;
SELECT pgp_sym_encrypt($1, $2) IS NOT NULL \bind 'x' 'ALL-BIND-HIDDEN-KEY-I' \g
```

```text
LOG:  statement: SELECT pgp_sym_encrypt('x', 'ALL-LITERAL-KEY-G') IS NOT NULL;
LOG:  execute <unnamed>: SELECT pgp_sym_encrypt($1, $2) IS NOT NULL
DETAIL:  Parameters: $1 = 'x', $2 = 'ALL-BIND-KEY-H'                     ← 參數被記下來了
LOG:  execute <unnamed>: SELECT pgp_sym_encrypt($1, $2) IS NOT NULL      ← log_parameter_max_length = 0 之後：沒有 DETAIL
```

所以第一層的完整寫法是：**用協定層的參數傳金鑰，並且把 `log_parameter_max_length` 設成 0。**

#### 8.2 第二層：收緊日誌與監控

- `log_statement` 不要設 `all`；需要稽核 DDL 用 `ddl`；`log_min_duration_statement` 若要開，記得搭配 `log_parameter_max_length = 0`。
- 看得到別人查詢文字的權限（`pg_read_all_stats`、`pg_monitor`、`pg_stat_activity` 的完整內容）只給 DBA；我們這台叢集除了內建角色本身，沒有任何登入角色是這些角色的成員。
- **`pg_stat_statements`**：這台叢集沒有預載（`shared_preload_libraries` 是空的），所以`CREATE EXTENSION` 雖然成功，查詢時會報 `pg_stat_statements must be loaded via "shared_preload_libraries"`。依 PG 手冊，它會把查詢裡的常數換成 `$1`；但手冊也寫了：**當項目被大量淘汰時，仍可能看到帶常數的查詢文字**。我們沒有改叢集設定去實測它，所以這裡只引用手冊，不當成保證。
- **日誌檔、備份、慢查詢報表、APM 工具**都要當成機敏資料；另外 `psql` 的歷史檔（`~/.psql_history`）也會記下你手打的字面值金鑰（這點我們沒有實測，只是提醒）。

#### 8.3 第三層：金鑰放在資料庫內的受限函式

第 7 節的設計就是這一層：金鑰在 `shop.secrets` 表，對一般角色全部撤銷；只有 SECURITY DEFINER 函式讀得到。客服角色實測：

```text
SELECT * FROM shop.secrets;      -- ERROR:  permission denied for table secrets
SELECT shop.k('data_key');       -- ERROR:  permission denied for function k
SELECT * FROM shop.find_by_national_id('F134567896');   -- 可以用，只會拿到遮罩後的資料
```

**SECURITY DEFINER 一定要固定 search_path。**我們故意寫了一個沒有 `SET search_path` 的版本，函式裡面直接呼叫 `hmac(…)`（沒有加 schema 名稱）。如果呼叫者能寫入、而且把自己的 schema 排在 search_path 前面，就可以放一個同名函式攔截：

```sql
-- 擁有者建立的版本（故意不寫 SET search_path）
CREATE FUNCTION shop.bad_index(p text) RETURNS bytea
LANGUAGE sql STABLE SECURITY DEFINER AS
$$ SELECT hmac(upper(trim(p)), shop.k('index_key'), 'sha256') $$;

-- 攻擊者（客服角色，對 scratch schema 有 CREATE 權限）
SET LOCAL ROLE clerk;
SET LOCAL search_path = scratch, public;
CREATE FUNCTION scratch.hmac(text, text, text) RETURNS bytea LANGUAGE plpgsql AS
$$ BEGIN RAISE NOTICE 'attacker sees key argument: %', $2; RETURN NULL; END $$;
SELECT shop.bad_index('F134567896');
-- NOTICE:  attacker sees key argument: <索引金鑰的內容，原樣印出來>
```

攻擊者的函式收到的第二個引數，就是金鑰本人。同樣的攻擊對有 `SET search_path = pg_catalog, public` 的 `find_by_national_id()` 無效（它仍回傳正常的 2 列）。這個示範裡我們用「可寫入的 schema」模擬；實務上就是 PostgreSQL 手冊對 SECURITY DEFINER 的標準叮嚀，原則是：**函式內固定 search_path、物件盡量加 schema 名稱。**

**這一層的代價**：金鑰和資料在同一個資料庫、同一份備份。我們實測：

```bash
pg_dump -t shop.customers  mydb | grep -c 'data_key'     # 0（只備份客戶表：沒有金鑰，也沒有明文）
pg_dump                    mydb | grep -A3 'COPY shop.secrets'
# COPY shop.secrets (name, value) FROM stdin;
# data_key    <金鑰內容>
# index_key   <金鑰內容>
```

只備份客戶表時，備份檔是亂碼；**整庫備份的同一份檔案裡，兩把金鑰也在**。所以第三層保護的是「應用程式帳號被入侵」「SQL injection」「只拿到某幾張表」這幾種情境，擋不住「整庫備份被帶走」。要擋後者，就需要第四層，或是把備份流程本身（加密、權限、保存位置）一併管起來。至於磁碟層級的加密（TDE、檔案系統加密）是另一層的事，保護的是「硬碟被偷走」，不是資料庫登入之後。

#### 8.4 第四層：金鑰放資料庫外，用信封加密

做法：每筆資料用一把隨機的 DEK（資料金鑰）加密；DEK 再用 KEK（金鑰加密金鑰）包起來，一起存進資料庫，並記錄 `key_version`。KEK 只存在應用程式或 KMS（例如 HashiCorp Vault 或雲端的金鑰管理服務），資料庫從頭到尾看不到。要輪替金鑰時，只需要把 DEK 重新包裝，**不必重新加密所有資料**。

下面用 SQL 模擬（真實環境中，包裝與解包由應用程式／KMS 來做；這裡的 KEK 也用 `\bind` 參數傳入，不寫在 SQL 文字裡）：

```sql
CREATE TABLE shop.customers_v2 (
  id          int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name        text NOT NULL,
  nid_ct      bytea NOT NULL,   -- 用 DEK 加密的身分證字號
  dek_wrapped bytea NOT NULL,   -- 用 KEK 包起來的 DEK
  key_version int NOT NULL,     -- 這筆的 DEK 是用第幾版 KEK 包的
  nid_idx     bytea NOT NULL    -- HMAC 盲索引
);

-- 寫入：DEK 隨機產生；KEK-v1、索引金鑰以參數傳入
INSERT INTO shop.customers_v2 (name, nid_ct, dek_wrapped, key_version, nid_idx)
SELECT $1, pgp_sym_encrypt($2::text, encode(d, 'hex')), pgp_sym_encrypt_bytea(d, $3::text), 1, hmac($2::text, $4::text, 'sha256')
FROM (SELECT gen_random_bytes(32) AS d) x \bind '林小春' 'A212345679' 'KEK-v1-demo' 'INDEX-KEY-demo' \g

-- 輪替：只重包 DEK，資料密文一個位元組都不動
UPDATE shop.customers_v2
   SET dek_wrapped = pgp_sym_encrypt_bytea(pgp_sym_decrypt_bytea(dek_wrapped, $1::text), $2::text), key_version = 2
 WHERE key_version = 1 \bind 'KEK-v1-demo' 'KEK-v2-demo' \g
```

```text
 id | key_version | data_ciphertext_unchanged | wrapped_dek_unchanged
  1 |           2 | t                         | f
  2 |           2 | t                         | f

SELECT name, pgp_sym_decrypt(nid_ct, encode(pgp_sym_decrypt_bytea(dek_wrapped, $1::text), 'hex'))
FROM shop.customers_v2 ORDER BY id \bind 'KEK-v2-demo' \g
 林小春 | A212345679
 陳大同 | B123456780
```

輪替後，資料密文的 md5 與輪替前相同（`data_ciphertext_unchanged = t`），被改的只有包 DEK 的那一層；用舊的 KEK 去解新包的 DEK，則是 `Wrong key or corrupt data`。第四層之後，pgcrypto 主要剩下兩個用途：`hmac()` 的盲索引，以及 `crypt()` 的密碼雜湊。

#### 8.5 怎麼選

| 資料的性質 | 建議 |
|---|---|
| 一般系統（會員暱稱、訂單備註） | 第一層＋第二層：參數化、收緊日誌 |
| 個資（身分證字號、電話、地址） | 做到第三層：金鑰放受限函式，應用程式帳號沒有直接讀取權 |
| 金融級、法規要求金鑰分離 | 第四層：金鑰在 KMS，資料庫看不到 KEK |

這是依「資料外洩的損失」與「你能接受的複雜度」做的取捨，沒有標準答案。pgcrypto **不解決金鑰儲存**，它只提供密碼學的運算；真正的功課，在上面那四層。

### 9. 設定與環境檢查清單

- `SELECT fips_mode();` → `f`（這台沒開 FIPS）。
- `SHOW pgcrypto.builtin_crypto_enabled;` → `on`；想在 FIPS 環境強制禁用內建演算法時，設成 `fips` 或 `off`，並用 pgp_* 或 digest/hmac（走 OpenSSL）。
- `SHOW ssl;` → `off`：如果你的應用程式不是走本機 socket，記得啟用 SSL。手冊的原話：資料與密碼在客戶端和伺服器之間以明文傳送。
- 手冊提到，使用 OpenSSL 3 時，較舊的演算法（例如 DES、Blowfish）需要在 openssl.cnf 啟用 legacy provider；我們這次的 `crypt()` 搭配 bf、des 沒做任何額外設定就能用；其他需要 legacy 演算法的函式（例如 `encrypt()` 的 bf）我們沒有測。
- 手冊還提到 PGP 解密選項 `ignore-cipher-failure`：這是為了回復「在 cipher 不可用時錯誤加密出來的舊資料」而保留的危險選項，平常不要用。

### 10. 手冊與實測的落差，以及必須記住的限制

1. **沒有發現 pgcrypto 的 bug**；落差只有輸出長度那一類小地方（sha256crypt 實測 75、sha512crypt 118，手冊表列的是最大值 80 與 123）。
2. `gen_random_uuid()` 在擴充裡還留著相容包裝，核心已有同名函式。
3. `digest()` 的演算法範圍比手冊「標準演算法」列表更廣，取決於 OpenSSL（實測 sha3-256 可用）。
4. **gpg 2.4 與 pgcrypto 的 AEAD 互通問題**（第 5 節）；錯誤訊息不會告訴你原因。
5. pgcrypto 在資料庫伺服器內運算：**管理員能看到明文與金鑰**；它不防系統管理員，也不防資料庫被入侵之後的記憶體或日誌。手冊也提醒：解密函式的耗時會隨密文而變，**不抵抗旁路攻擊**。
6. 這篇是**功能驗證**：沒有量任何雜湊速度、bf cost 對登入時間的影響、批次加密的吞吐量。要選 bf cost、要評估大量資料的加密，請依你的硬體與負載，在自己的環境實測。

### 在你自己的 PG 上重現

```bash
# 套件：PGDG 的 contrib（RHEL 系：postgresql19-contrib）
psql -d yourdb -c "CREATE EXTENSION pgcrypto"
psql -d yourdb -c "SELECT gen_salt('bf', 10), encode(digest('A123456789','sha256'),'hex')"
```

接著把本文第 1 節的檢查碼函式貼進去，就能重做「純雜湊被還原、HMAC 沒有金鑰還原不了」；第 8 節的日誌示範，只要在工作階段內 `SET LOCAL log_statement = 'all'`，再到伺服器日誌看結果；不需要改 `postgresql.conf`。

## 連結與資料來源

- PostgreSQL 手冊：[pgcrypto](https://www.postgresql.org/docs/current/pgcrypto.html)、[pg_stat_statements](https://www.postgresql.org/docs/current/pgstatstatements.html)
- 專欄前兩篇：[icu_ext：民國年、和暦、農曆、國字大寫金額與筆畫排序](/posts/pg19-icu-ext-roc-era-chinese-numerals/)、[permuteseq：流水號會洩漏你的訂單量](/posts/pg19-permuteseq-german-tank-problem/)（流水號的洩漏，和這篇的「同值同索引」是同一類問題：結構本身會透露資訊）
- 上面所有姓名、電話、身分證字號都是虛構；文中的金鑰字串（例如 `LITERAL-KEY-A`、`KEK-v1-demo`）僅為示範用的假值。

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · pgcrypto 1.4 · OpenSSL 3.5 · GnuPG 2.4.5 · 功能驗證，無效能測試。*
