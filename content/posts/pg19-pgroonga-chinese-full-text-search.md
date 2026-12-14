---
title: "PG extension 專欄｜PGroonga：在 PostgreSQL 裡放一個真正的中文搜尋引擎——排序、標示、同義詞，還有 WAL 的代價"
date: 2026-12-14T09:17:13+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "PGroonga", "Groonga", "全文檢索", "中文搜尋", "同義詞", "WAL", "串流複寫", "實機實測"]
categories: ["資料庫實戰"]
summary: "上一篇的 pg_trgm／pg_bigm 能找到「含有這幾個字」的資料，但真正的搜尋還要：最相關的先出來、關鍵字標出來、全形半形大小寫一視同仁、台積電和 TSMC 當成同一件事。PGroonga 把全文搜尋引擎 Groonga 放進 PostgreSQL。前半篇用白話講搜尋引擎多做了哪四件事；後半篇是 PG 19.0 ＋ PGroonga 4.1.1 的實測：安裝、斷詞與正規化、各種運算子的 EXPLAIN、相關度與標示、同義詞、臺／台的處理、與 pg_bigm 的比較，以及最重要的——它的索引不在 PostgreSQL 的頁面裡，串流複寫與當機時會發生什麼事。"
---

![「找得到」還不夠：最相關的先出來，關鍵字標出來](/images/posts/pg19-pgroonga-chinese-full-text-search/pgroonga-story.png)

## 找得到，但不知道哪一筆最重要

[上一篇](/posts/pg19-pg-trgm-typo-tolerant-search/)的小樂，用 pg_bigm 解決了「打錯字、短關鍵字也找得到」的問題。網站越做越大，他開始放新聞與文章。新的抱怨來了（情境與新聞都是虛構的）：

> 「我搜『台積電』，第一頁全是不相干的新聞，真正在講台積電的那篇排在第十幾筆。」
> 「我搜『TSMC』，中文報導都沒出來。」
> 「搜尋結果能不能把我打的字標黃？一篇一篇點進去看太累了。」

這些都不是「找不找得到」的問題。`LIKE '%台積電%'` 很誠實：有這三個字就列出來，沒有就不列，**順序沒有意義**；寫成「臺積電」的那篇、用英文寫的那篇，它都不認得。

搜尋引擎多做的，是下面四件事。

## 白話：搜尋引擎比子字串比對多做的四件事

![PGroonga：把一個真正的搜尋引擎放進 PostgreSQL](/images/posts/pg19-pgroonga-chinese-full-text-search/pgroonga-hero.png)

1. **斷詞**：先把文章切成一個個「詞」（token），建成一本索引目錄。中文沒有空白，PGroonga 預設把中文兩字一組切（和 pg_bigm 的想法很像），英文則以單字為單位。
2. **正規化**：在切之前，把寫法不同但意思一樣的字統一：全形 `ＡＩ` 變成 `ai`、大寫變小寫、半形片假名變全形。客人打哪一種都找得到。
3. **查詢語法**：搜尋框裡可以寫 `台積電 OR 聯發科`、`半導體 -台積電`（排除）、`"先進封裝"`（整個片語）；還能把「台積電、臺積電、TSMC」登記成同義詞，搜一個等於搜全部。
4. **排序與標示**：每一筆給一個相關度分數（關鍵字出現越多、越多個關鍵字命中，分數越高），最相關的排前面；再把命中的字用 HTML 標起來，或只擷取關鍵字前後的一小段當摘要。

**PGroonga** 就是把日本開發的全文搜尋引擎 **Groonga** 包成 PostgreSQL 的索引類型：`CREATE INDEX ... USING pgroonga`，查詢還是寫 SQL，和其他資料表照樣可以 JOIN、照樣在交易裡。這是「PG extension 專欄」第五篇，前幾篇是 [icu_ext](/posts/pg19-icu-ext-roc-era-chinese-numerals/)、[permuteseq](/posts/pg19-permuteseq-german-tank-problem/)、[pgcrypto](/posts/pg19-pgcrypto-protect-national-id/)，以及上一篇 [pg_trgm × pg_bigm：打錯字也找得到](/posts/pg19-pg-trgm-typo-tolerant-search/)。

## 什麼時候用誰

![pg_trgm、pg_bigm、PGroonga：該用哪一個？](/images/posts/pg19-pgroonga-chinese-full-text-search/pgroonga-compare.png)

- **店名、商品名，要容忍打錯字**：pg_trgm（英文）、pg_bigm（中文）。
- **文章、新聞、商品描述，要排序、標示、同義詞**：PGroonga。
- 三者在「找出含有這幾個字的資料」這件事上，結果可以完全一樣（本文實測）；差別在**搜尋體驗**，以及下一節要講的**資料安全代價**。

## 一定要先知道的代價：它的索引不在 PostgreSQL 的頁面裡

這一節是我這篇最想強調的。

一般的 PostgreSQL 索引（B-tree、GIN、GiST），每一次修改都會寫進 PostgreSQL 的 WAL（交易日誌）。所以當機重啟可以補回來、串流複寫的備援機會自動同步、PITR 可以還原到任何時間點。

**PGroonga 的索引資料，存在 Groonga 自己的檔案裡**，PostgreSQL 的索引本體大小是 0 bytes。預設設定下，它的修改**不會寫進 PostgreSQL 的 WAL**。我實測的結果是：

- 主機上建好的 PGroonga 索引，備援機（standby）一查就報錯（「object isn't found」）——表的資料有同步過去，索引沒有。
- 兩台都打開 PGroonga 的 **WAL resource manager**（需要改 `shared_preload_libraries` 並重啟）之後，主機的新增，在備援機上立刻查得到；主機重建一次索引（`REINDEX`），備援機那個壞掉的索引也恢復了。
- 但官方文件寫得很清楚：**寫 WAL 只是為了複寫，不等於當機安全**。當機時索引仍可能損壞、需要 `REINDEX`；真正的「當機自動修復」是另一個模組 `pgroonga_crash_safer`，目前文件仍標為實驗性功能。

白話的建議：PGroonga 的索引應該被當成**「可以從資料重建的衍生物」**。資料本身仍在 PostgreSQL 的表裡、受 WAL 保護；索引壞了就重建。上線前要先決定：備援機要不要能搜尋、重建索引要多久、能不能接受那段時間搜尋不能用。這是「依資料能承受多少損失來規劃系統」的同一種思考。

![PGroonga 的索引不在 PG 的頁面裡：備援之前先搞懂 WAL](/images/posts/pg19-pgroonga-chinese-full-text-search/pgroonga-wal.png)

## 它不是魔法：先知道這幾件事

1. **臺／台、簡繁體不會自動對應**。正規化處理的是全形半形、大小寫這類「寫法」，不是「異體字」。要自己用對照表或同義詞處理（後半篇有做法）。
2. 預設的斷詞是「中文兩字一組」，不是真正懂中文詞彙的分詞器；「積電」也會命中「台積電」。對大多數搜尋這樣反而好（不會漏），但分數不是語意上的相關度。
3. 相關度分數是**命中的關鍵字次數**，不是網路搜尋引擎那種複雜排序；要更好的排序，得自己加權（例如標題命中加分）。
4. 這篇是**功能與執行計畫的驗證**，沒有量速度。

## 給工程師的深入篇

> 環境：Rocky Linux 10.3、PostgreSQL 19.0（PGDG 套件）、PGroonga 4.1.1、Groonga 16.1.8、pg_bigm 1.2（比較用）。以下輸出都是 2026-12-14 實機執行的結果；為了讓輸出一致，示範時把 lc_messages 設成 C。新聞與文章資料全部是虛構的，公司名稱只作為中文搜尋的示範字串。

### 0. 安裝：為什麼用 PG 19

我原本準備了兩條退路：PGroonga 若還不支援 PG 19，就改用 PG 18（另開一個叢集），或從原始碼編譯。結果不需要——**PGroonga 4.1.1（2026-12-10 發布）正式支援 PostgreSQL 19**，並提供 AlmaLinux 9／10 的 PGDG 套件 `postgresql19-pgdg-pgroonga`。Rocky Linux 10 照 AlmaLinux 10 的步驟就能裝：

```bash
# 這台已經啟用 EPEL、CRB 與 PGDG；另外加兩個 release 套件（Apache Arrow、Groonga 的 dnf repo）
sudo dnf install -y https://packages.apache.org/artifactory/arrow/almalinux/10/apache-arrow-release-latest.rpm
sudo dnf install -y https://packages.groonga.org/almalinux/10/groonga-release-latest.noarch.rpm
sudo dnf install -y postgresql19-pgdg-pgroonga
```

- 主套件 253 kB，相依套件共 16 MB：`groonga-libs 16.1.8`、Apache Arrow 26 的函式庫、`msgpack`、`re2`、`xxhash-libs` 等。
- 放進 PG 19 函式庫目錄的共用函式庫有 7 個：`pgroonga.so` 本體，以及 `pgroonga_wal_resource_manager`、`pgroonga_crash_safer`、`pgroonga_wal_applier`、`pgroonga_standby_maintainer`、`pgroonga_check`、`pgroonga_database` 這些和 WAL／維運有關的模組。
- MeCab 分詞器（`groonga-tokenizer-mecab`）在 repo 裡有，但它是日文形態素分析，對中文沒有幫助，我沒有裝；實測呼叫 `TokenMecab` 會得到 `unknown tokenizer: <TokenMecab>`。
- **不需要 `shared_preload_libraries`** 就能 `CREATE EXTENSION pgroonga`；只有 WAL resource manager 與 crash safer 要 preload（第 7 節）。
- 回復方式：`dnf history undo` 安裝那兩筆交易即可（兩個 release 套件會一併移除 repo 設定）。

```sql
CREATE EXTENSION pgroonga;
\dx pgroonga
SELECT pgroonga_command('status')::jsonb -> 1 ->> 'version' AS groonga_version;
```

```text
   Name   | Version | Default version | Schema |                                  Description
----------+---------+-----------------+--------+--------------------------------------------------------------------------------
 pgroonga | 4.1.1   | 4.1.1           | public | Super fast and all languages supported full text search index based on Groonga

 groonga_version
-----------------
 16.1.8
```

擴充有 147 個函式、31 個運算子類別（text、varchar、陣列、jsonb，以及全文、正規表示式、詞彙三類 ops）；運算子包括 `&@ &@~ &^ &~ &= &@* @@` 等。可用的分詞器與正規化器（`pgroonga_command('tokenizer_list')`、`normalizer_list`）：

```text
tokenizers : TokenBigram, TokenBigramIgnoreBlank, TokenBigramSplitSymbol..., TokenDelimit, TokenNgram,
             TokenPattern, TokenRegexp, TokenTable, TokenTrigram, TokenUnigram, ...
normalizers: NormalizerAuto, NormalizerHTML, NormalizerNFKC, NormalizerNFKC51, NormalizerNFKC100,
             NormalizerNFKC121, NormalizerNFKC130, NormalizerNFKC150, NormalizerTable
```

### 1. 斷詞：TokenBigram 與 TokenNgram

`pgroonga_tokenize()` 可以直接看切出來的 token：

```sql
SELECT (SELECT string_agg(t->>'value', ' | ')
        FROM unnest(pgroonga_tokenize('臺積電發表 2 奈米製程', 'tokenizer', 'TokenBigram')) t);
```

```text
 tokenizer           | 臺積電發表 2 奈米製程
---------------------+---------------------------------------------------
 TokenBigram（預設）  | 臺積 | 積電 | 電發 | 發表 | 表 | 2 | 奈米 | 米製 | 製程 | 程
 TokenNgram("n", 3)  | 臺積電 | 積電發 | 電發表 | 發表 | 表 | 2 | 奈米製 | 米製程 | 製程 | 程
 TokenUnigram        | 臺 | 積 | 電 | 發 | 表 | 2 | 奈 | 米 | 製 | 程

 tokenizer                                                 | PostgreSQL 19 full-text Search
-----------------------------------------------------------+-------------------------------------
 TokenBigram（預設）                                         | postgresql | 19 | full | - | text | search
 TokenNgram("unify_alphabet", false, "unify_digit", false) | po | os | st | tg | gr | re | es | sq | ql | l | 19 | 9 | ...
```

重點：預設 `TokenBigram` 對**中文**兩字一組，對**英文**以整個單字當一個 token（並經過正規化變小寫）。所以英文要做「單字中間的部分比對」時，文件建議改用 `TokenNgram` 加上 `unify_*` 選項；但文件也提醒這會帶來很多雜訊，非必要不要用。

### 2. 正規化：全形、大小寫可以，臺／台不行

```sql
SELECT s, pgroonga_normalize(s) AS auto, pgroonga_normalize(s, 'NormalizerNFKC150') AS nfkc150
FROM (VALUES ('ＡＩ伺服器'),('１２３'),('PostgreSQL'),('臺積電'),('台积电'),('ｶﾀｶﾅ'),('㈱台灣'),('①②')) v(s);
```

```text
     s      |    auto    |  nfkc150
------------+------------+------------
 ＡＩ伺服器 | ai伺服器   | ai伺服器
 １２３     | 123        | 123
 PostgreSQL | postgresql | postgresql
 臺積電     | 臺積電     | 臺積電        ← 不會變成「台」
 台积电     | 台积电     | 台积电        ← 簡體不會轉繁體
 ｶﾀｶﾅ       | カタカナ   | カタカナ
 ㈱台灣     | (株)台灣   | (株)台灣
 ①②         | 12         | 12
```

`NormalizerNFKC150` 的選項大多是為日文設計的（實測：`unify_kana` 把 `ｶﾞｷﾞ` 變 `がぎ`、`unify_kana_voiced_sound_mark` 把 `ガギ` 變 `カキ`）；對中文有用的是 `unify_hyphen`（`a-b－c` → `a-b-c`）、`unify_middle_dot`（`台灣・高雄` → `台灣·高雄`）、`remove_symbol`（`Ｈｅｌｌｏ，世界！` → `hello世界`）。

#### 臺 → 台：NormalizerTable

要讓「臺」與「台」視為同一個字，用 `NormalizerTable` 搭配一張對照表（寫入與查詢都會套用）：

```sql
CREATE TABLE normalizations (target text, normalized text);
CREATE INDEX pgrn_normalizations_index ON normalizations
  USING pgroonga (target pgroonga_text_term_search_ops_v2, normalized);
INSERT INTO normalizations VALUES ('臺', '台');

CREATE INDEX articles_nt2_pgrn ON articles_nt2 USING pgroonga (body)
  WITH (tokenizer='TokenNgram("report_source_location", true)',
        normalizers='NormalizerNFKC150("report_source_offset", true),
                     NormalizerTable("normalized", "${table:public.pgrn_normalizations_index}.normalized",
                                     "target", "target", "report_source_offset", true)');
```

```text
SELECT id, pgroonga_highlight_html(body, pgroonga_query_extract_keywords('台積電'), 'articles_nt2_pgrn')
FROM articles_nt2 WHERE body &@ '台積電';
  id   | hl
-------+------------------------------------------------------------------------
 20001 | <span class="keyword">台積電</span>宣布在新竹與台中擴大先進封裝產能，…
 20002 | <span class="keyword">臺積電</span>表示 2 奈米製程試產良率優於預期，…   ← 搜「台」也命中「臺」
 20007 | 先進封裝是半導體後段製程的重要環節，<span class="keyword">台積電</span>、…
```

我第一次只設了 `NormalizerNFKC150, NormalizerTable(...)`：搜尋正確（`&@ '台積電'` 與 `&@ '臺積電'` 都回 3 筆），但 highlight 變成開頭一個空的 `<span class="keyword"></span>`。文件有寫：NormalizerTable 要搭配 highlight，得用 `TokenNgram("report_source_location", true)`，並在**每一個** normalizer 加 `"report_source_offset", true`。補上後就正確了。另外，對照表改了之後要 `REINDEX`。

### 3. 資料集與索引

虛構新聞 20,008 筆（20,000 筆由模板亂數組合、固定種子，加 8 筆目標文章，如「台積電擴大先進封裝產能」、「臺積電 2 奈米試產順利」、「TSMC expands advanced packaging」、「ＡＩ伺服器需求強勁」、「積電台積不是公司名」）。三種索引：

```sql
CREATE INDEX articles_body_pgrn   ON articles USING pgroonga (body);                                   -- 全文（預設 ops_v2）
CREATE INDEX articles_title_term  ON articles USING pgroonga (title pgroonga_text_term_search_ops_v2);  -- 前綴 &^
CREATE INDEX articles_body_regexp ON articles USING pgroonga (body pgroonga_text_regexp_ops_v2);        -- LIKE / ILIKE / &~
```

#### 索引大小：pg_relation_size 是 0

```text
        index         | pg_relation_size
----------------------+------------------
 articles_pkey        | 456 kB
 articles_body_pgrn   | 0 bytes
 articles_title_term  | 0 bytes
 articles_body_regexp | 0 bytes
 heap（articles）       4328 kB

 pgrn_files | pgrn_files_size        -- base/<資料庫 OID>/pgrn* 的檔案（pg_ls_dir + pg_stat_file）
------------+-----------------
         25 | 198 MB
```

PGroonga 索引在 PostgreSQL 這邊只是一個空殼，資料在資料庫目錄裡的 `pgrn*` 檔（Groonga 的資料庫）。198 MB 這個數字**含 Groonga 預先配置的空間**，我在另一個只有兩張 1,000 筆小表的測試資料庫也看到 141 MB，所以**不能拿來推估「每筆資料要多少空間」**；但它提醒兩件事：監控磁碟要看這些檔案，`pg_relation_size()`／`pg_indexes_size()` 會告訴你 0；磁碟偏緊的機器，第一個 PGroonga 索引就會吃掉一兩百 MB。同一份資料的 pg_bigm GIN 索引是 1872 kB。

### 4. 運算子與 EXPLAIN

每一個都是 `SET LOCAL enable_seqscan = off` 下的 `EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY OFF)`，只看計畫與筆數：

| 條件 | 意思 | 計畫 | 筆數 |
|---|---|---|---|
| `body &@ '台積電'` | 關鍵字比對 | Index Scan using articles_body_pgrn | 2 |
| `body &@~ '台積電 OR 臺積電'` | 查詢語法：OR | Index Scan using articles_body_pgrn | 3 |
| `body &@~ '半導體 -台積電'` | 查詢語法：排除 | Index Scan using articles_body_pgrn | 4,721 |
| `body &@~ '"先進封裝"'` | 查詢語法：片語 | Index Scan using articles_body_pgrn | 2 |
| `body LIKE '%積電%'` | LIKE | Bitmap Index Scan on articles_body_regexp | 4 |
| `body ILIKE '%tsmc%'` | ILIKE | Index Scan using articles_body_regexp | 1 |
| `title &^ '新竹'` | 前綴 | Index Scan using articles_title_term | 2,511 |
| `body &~ '台.電'` | 正規表示式 | Bitmap Index Scan on articles_body_regexp | 2 |
| `body &@ 'ai'` | 比對全形資料 `ＡＩ` | Index Scan using articles_body_pgrn | 1 |

結果筆數的幾個觀察：

```text
              q               | count
------------------------------+-------
 body &@ 台積電               |     2
 body &@ 臺積電               |     1     ← 沒有 NormalizerTable 時，臺 ≠ 台
 body &@ 積電                 |     4     ← 也命中「台積電」與「積電台積」
 body &@ 台積                 |     3
 body &@ ai（資料是全形ＡＩ） |     1     ← 正規化；沒有誤中 "TSMC said" 裡的 ai
 body &@ tsmc                 |     1     ← 大小寫不分
 body &@ postgre              |     1     ← 命中 "PostgreSQL"
 body &@~ 先進 封裝 (AND)     |     2     ← 空白分隔 = AND
```

`body &@ 'ai'` 只命中 `ＡＩ伺服器…` 那一篇，沒有命中英文句子 `TSMC said…` 裡的 `ai`：因為英文以單字為 token，`said` 是一個 token，不是 `s`、`ai`、`d`。這就是「搜尋引擎」和「子字串比對」的差別——`LIKE '%ai%'` 會命中 `said`。

### 5. 相關度排序、標示、摘要

```sql
SELECT id, pgroonga_score(tableoid, ctid) AS score, left(body, 40)
FROM articles
WHERE body &@~ '台積電 OR 半導體 OR 封裝'
ORDER BY score DESC, id LIMIT 6;
```

```text
  id   | score | body
-------+-------+-----------------------------------------------------
 20001 |     3 | 台積電宣布在新竹與台中擴大先進封裝產能，CoWoS 供不應求，…半導體…
 20007 |     3 | 先進封裝是半導體後段製程的重要環節，台積電、日月光都在投資。
    45 |     2 | 市場預期，國泰在新竹啟動物流據點，將影響半導體相關產業。…後續半導體發展…
    92 |     2 | …
```

分數是命中的次數：20001 三個關鍵字各中一次 = 3；45 號「半導體」出現兩次 = 2。計畫是 `Limit → Sort (pgroonga_score DESC) → Index Scan using articles_body_pgrn`。

一個坑：**`pgroonga_score()` 只有在 PGroonga 索引被用到時才有值**。我關掉 index scan 與 bitmap scan、讓它變成 Seq Scan，同樣的查詢分數全部是 0：

```text
  id   | score_seqscan
-------+---------------
 20001 |             0
 20007 |             0
```

標示與摘要：

```sql
SELECT pgroonga_highlight_html(body, pgroonga_query_extract_keywords('台積電 OR 先進封裝')) FROM ...;
SELECT pgroonga_snippet_html(body, pgroonga_query_extract_keywords('先進封裝 半導體'), 40) FROM ...;
SELECT pgroonga_query_extract_keywords('台積電 OR "先進 封裝" -海外');
```

```text
 <span class="keyword">台積電</span>宣布在新竹與台中擴大<span class="keyword">先進封裝</span>產能，CoWoS 供不應求，…

 {"台中擴大<span class=\"keyword\">先進封裝</span>產能，CoWoS ","分析師認為<span class=\"keyword\">半導體</span>景氣持續。"}

 {"先進 封裝",台積電}        ← 排除的「海外」不會被當成要標示的關鍵字
```

`pgroonga_snippet_html` 回傳陣列，每個元素是一段以關鍵字為中心、約指定寬度的摘要。

### 6. 同義詞：台積電＝臺積電＝TSMC

用「同義詞群組」表，搭配 `pgroonga_query_expand()`：

```sql
CREATE TABLE synonym_groups (synonyms text[]);
CREATE INDEX synonym_groups_synonyms ON synonym_groups
  USING pgroonga (synonyms pgroonga_text_array_term_search_ops_v2);
INSERT INTO synonym_groups VALUES (ARRAY['台積電','臺積電','TSMC','台灣積體電路']), (ARRAY['ai','人工智慧']);

SELECT pgroonga_query_expand('synonym_groups', 'synonyms', 'synonyms', 'tsmc');
```

```text
 台積電      | ((台積電) OR (臺積電) OR (TSMC) OR (台灣積體電路))
 tsmc        | ((台積電) OR (臺積電) OR (TSMC) OR (台灣積體電路))    ← 小寫也展開
 臺積電 封裝 | ((台積電) OR (臺積電) OR (TSMC) OR (台灣積體電路)) 封裝
 AI 伺服器   | ((ai) OR (人工智慧)) 伺服器

     q     | plain | expanded
-----------+-------+----------
 tsmc      |     1 |        4
 台積電    |     2 |        4
```

`WHERE body &@~ pgroonga_query_expand(..., 'tsmc')` 會找到中英文共 4 篇，計畫仍是 Index Scan using articles_body_pgrn。同義詞是查詢時展開，改同義詞表**不需要 REINDEX**；NormalizerTable 是寫入時就正規化，改了要 REINDEX。兩者可以並用。

### 7. WAL、串流複寫與當機：實測

為了不碰正式叢集，我另外 `initdb` 一個小主機（port 5419）並用 `pg_basebackup -R` 建一台 standby（port 5420）。實驗只在這兩個測試叢集上改設定。

先確認目前的參數（在正式叢集上 `SHOW`）：

```text
 pgroonga.enable_wal                  | off
 pgroonga.enable_wal_resource_manager | off
 pgroonga.enable_crash_safe           | off
```

`pgroonga.enable_wal` 是舊做法；文件建議 PGroonga 3.2.1 以上、PG 15 以上改用 **WAL resource manager**（PG 的自訂 WAL 資源管理器）。兩台的 postgresql.conf：

```text
shared_preload_libraries = 'pgroonga_wal_resource_manager'
pgroonga.enable_wal_resource_manager = on
```

啟動時的伺服器日誌會出現：

```text
LOG:  registered custom resource manager "PGroonga" with ID 138
```

實測結果：

| 情境 | 主機 | standby |
|---|---|---|
| (A) 索引在 `enable_wal_resource_manager = off` 下建立（我在交易內 `SET LOCAL` 關掉），之後主機寫入 | `&@ '台積電'` → 1001, 1003 | **`ERROR: pgroonga: PGrnLookupWithSize: object isn't found: <Sources25134>`**（連 `LIKE` 查詢都報錯） |
| (A') 主機對同一個索引 `REINDEX`（此時 RM 為 on） | — | 恢復：1001, 1003 |
| (B) RM on：新建表與索引、寫入 | 1001, 1003 | 1001, 1003（即時） |
| (B') 在 RM 開啟前就建好、且已隨 basebackup 帶到 standby 的索引，RM 開啟後主機新增 | 1001, 1003 | 1001, 1003 |
| (C) 主機 `pg_ctl -m immediate stop`（模擬當機）後重啟 | 索引正確（含當機前最後一筆 1004），之後寫入也正常 | 1001, 1003, 1004 |
| standby 上寫入 | — | `cannot execute INSERT in a read-only transaction`（正常） |

怎麼解讀：

1. **預設設定下，PGroonga 索引不會跟著串流複寫走**。表的資料到了 standby，索引沒有，查詢直接報錯。要讓 standby 可以搜尋，就得兩邊都 preload WAL resource manager（**需要重啟**），而且索引要在開啟之後建立或重建。
2. **(C) 只是一次測試**，不能證明當機安全。官方文件明講：「WAL 支援不代表 crash safe；PostgreSQL 在 PGroonga 索引更新中當機，索引可能損壞，要用 REINDEX 重建」。要自動修復，要另外 preload `pgroonga_crash_safer` 並設 `pgroonga.enable_crash_safe = on`；它用的是 **Groonga 自己的 WAL**，不是 PostgreSQL 的，代價是寫入效能，而且文件仍標為 experimental。我這次沒有測它。PGroonga 4.1.1 的更新說明提到，crash safer 現在可以和 WAL resource manager 在主機、standby 用同一份設定，也支援了 `pg_rewind`。
3. **PITR／備份**：Groonga 檔就放在資料庫目錄裡，所以檔案層級的 basebackup 會帶到它們；但還原到某個時間點後，索引是否和資料一致，取決於索引的修改有沒有進 WAL。最穩的做法，是**把 PGroonga 索引當成可重建的東西**：還原或切換後，確認一下，必要時 `REINDEX`，並把重建時間列入 RTO。（本文沒有實測 PITR。）
4. 寫入很多的系統，WAL resource manager 會讓 WAL 量增加（文件有 `pgroonga.max_wal_size` 等參數）；本文沒有量。

### 8. 與 pg_bigm 的比較（同一份資料）

在同一張 `articles` 上再建一個 `gin_bigm_ops` 索引（1872 kB），比較結果筆數：

```text
    q     | pgroonga &@ | bigm LIKE likequery() | LIKE '%q%'（基準）
----------+-------------+-----------------------+--------------------
 台積電   |           2 |                     2 |                  2
 臺積電   |           1 |                     1 |                  1
 積電     |           4 |                     4 |                  4
 台積     |           3 |                     3 |                  3
 先進封裝 |           2 |                     2 |                  2
 半導體   |        4723 |                  4723 |               4723
 ＡＩ     |           1 |                     1 |                  1
 TSMC     |           1 |                     1 |                  1
 tsmc     |           1 |                     0 |                  0
 postgre  |           1 |                     0 |                  0
```

- **中文子字串，三者完全一致**；兩字、一字的關鍵字 PGroonga 也走索引。
- 差別在正規化：小寫 `tsmc`、`postgre` 只有 PGroonga 找得到。反過來，`LIKE '%ai%'` 會命中 `said`，`&@ 'ai'` 不會——要哪一種，看你要的是「子字串」還是「詞」。
- 兩個索引並存時，`LIKE likequery('台積電')` 被規劃器派給了 PGroonga 的 regexp 索引（兩者都支援 LIKE，由成本決定）。
- pg_bigm 沒有查詢語法、相關度分數（只有相似度）、標示、摘要、同義詞；PGroonga 都有。
- pg_bigm 的 GIN 索引在 PostgreSQL 的頁面裡、走 PostgreSQL 的 WAL，複寫、PITR 都不用另外想；PGroonga 要照第 7 節規劃。

### 9. C 語系資料庫

上一篇發現 pg_trgm 在 `LC_CTYPE = C` 的資料庫看不見中文。PGroonga 呢？在 `LC_CTYPE = C` 的資料庫：

```text
 tokens（鼎泰豐的小籠包）
----------------------------------------------
 鼎泰 | 泰豐 | 豐的 | 的小 | 小籠 | 籠包 | 包

 body &@ '小籠包' OR body &@ 'ai' → 1 鼎泰豐的小籠包、3 ＡＩ伺服器
 Index Scan using t_pgrn on t
```

斷詞、正規化、索引都正常——Groonga 自己處理 Unicode，不依賴資料庫的 ctype。

### 10. 設定與檢查清單

- `SHOW pgroonga.libgroonga_version;` → 16.1.8；PGroonga 共有 20 個 `pgroonga.*` 參數，除了 `enable_plugins`（superuser）與唯讀的版本參數外，其餘一般使用者都能 `SET`。
- 4.1.1 新增 `pgroonga.enable_plugins`（預設 on）：Groonga plugin 可以執行任意程式碼，多租戶環境可以設 off 禁止 `CREATE INDEX ... WITH (plugins=...)`。
- 監控磁碟：看 `base/<資料庫 OID>/pgrn*`，不要看 `pg_relation_size()`。
- 要 standby 能搜尋：兩邊 preload `pgroonga_wal_resource_manager`，並在開啟後建立或 `REINDEX` 索引。
- `pgroonga_score()` 只在走 PGroonga 索引時有值；排序前用 `EXPLAIN` 確認計畫。
- NormalizerTable 改了要 `REINDEX`；同義詞表改了不用。
- 一般使用者使用 PGroonga 需要 `pgroonga` schema 的 USAGE 權限（文件 `GRANT USAGE ON SCHEMA pgroonga`）。

### 11. 手冊與實測的落差，以及必須記住的限制

1. **沒有發現 PGroonga 的 bug**；NormalizerTable 搭配 highlight 的空標籤，是我沒照文件設定 `report_source_*` 選項造成的。
2. PGroonga 對 PG 19 的支援才剛推出（4.1.1，2026-12-10）。本文只驗證功能，生產環境請追蹤後續版本。
3. 預設不寫 WAL，standby 上的查詢會直接報錯（不是回傳舊資料）——至少不會安靜地給錯結果，但要事先規劃。
4. 當機測試只做了一次 immediate stop，不代表 crash safe；crash safer 與 PITR 本文沒測。
5. 相關度分數只是命中次數；中文斷詞是兩字一組，不是語意分詞。
6. **沒有任何效能、計時、吞吐量測試**；PGroonga 號稱的速度、WAL resource manager 的寫入成本，請在自己的環境實測。

### 在你自己的 PG 上重現

```sql
BEGIN;
CREATE EXTENSION pgroonga;
CREATE TABLE articles (id int GENERATED ALWAYS AS IDENTITY PRIMARY KEY, title text, body text);
INSERT INTO articles (title, body) VALUES
  ('台積電擴大先進封裝產能', '台積電宣布擴大先進封裝產能，分析師認為半導體景氣持續。'),
  ('ＡＩ伺服器需求強勁',     'ＡＩ伺服器訂單暢旺，人工智慧帶動資料中心投資。');
CREATE INDEX articles_body_pgrn ON articles USING pgroonga (body);
COMMIT;
BEGIN;
SET LOCAL enable_seqscan = off;
SELECT id, pgroonga_score(tableoid, ctid) AS score,
       pgroonga_highlight_html(body, pgroonga_query_extract_keywords('台積電 OR ai')) AS hl
FROM articles WHERE body &@~ '台積電 OR ai' ORDER BY score DESC;
COMMIT;
```

## 連結與資料來源

- PGroonga：[GitHub](https://github.com/pgroonga/pgroonga)、[文件](https://pgroonga.github.io/)、[AlmaLinux 安裝](https://pgroonga.github.io/install/almalinux.html)、[CREATE INDEX USING pgroonga](https://pgroonga.github.io/reference/create-index-using-pgroonga.html)、[pgroonga_query_expand](https://pgroonga.github.io/reference/functions/pgroonga-query-expand.html)、[串流複寫](https://pgroonga.github.io/reference/streaming-replication.html)、[Crash safe](https://pgroonga.github.io/reference/crash-safe.html)、[News（4.1.1）](https://pgroonga.github.io/news/)
- 上一篇：[pg_trgm × pg_bigm：打錯字也找得到](/posts/pg19-pg-trgm-typo-tolerant-search/)；專欄其他篇：[icu_ext](/posts/pg19-icu-ext-roc-era-chinese-numerals/)、[permuteseq](/posts/pg19-permuteseq-german-tank-problem/)、[pgcrypto](/posts/pg19-pgcrypto-protect-national-id/)
- 文中新聞與文章都是虛構；公司名稱僅作為中文搜尋的示範字串。

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · PGroonga 4.1.1 · Groonga 16.1.8 · pg_bigm 1.2 · 功能與計畫驗證，無效能測試。*
