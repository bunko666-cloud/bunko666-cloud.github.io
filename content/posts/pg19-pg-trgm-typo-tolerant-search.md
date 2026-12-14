---
title: "PG extension 專欄｜pg_trgm 與 pg_bigm：客人把店名打錯一個字，資料庫還找得到嗎？"
date: 2026-12-14T08:58:09+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "pg_trgm", "pg_bigm", "模糊搜尋", "中文搜尋", "LIKE 索引", "GIN", "GiST", "實機實測"]
categories: ["資料庫實戰"]
summary: "客人在搜尋框打「頂泰豐」、「Rocky Linx」，我們想讓他還是找得到「鼎泰豐」和「Rocky Linux」——用 = 或 LIKE 'abc%' 都做不到。前半篇用白話講清楚 trigram（3 個字一組）與 bigram（2 個字一組）怎麼把錯字也算進來，以及中文為什麼要特別小心；後半篇給工程師：PG 19.0 上 pg_trgm 1.6 與 pg_bigm 1.2 的實測——資料庫的 LC_CTYPE 如何讓 pg_trgm 看不見中文、兩者的切法與相似度公式、GIN／GiST 與 EXPLAIN 計畫、recheck 與 gin_key_limit，以及兩份可直接改用的搜尋配方。"
---

![客人把店名打錯一個字：用 = 和 LIKE 都找不到](/images/posts/pg19-pg-trgm-typo-tolerant-search/pgtrgm-story.png)

## 打錯一個字，就找不到了

先講一個假設的情境（店名與人物都是虛構的）。

小樂在做一個「台灣小吃地圖」的網站，資料庫裡有三萬家店。上線第一週，客服信箱收到這樣的訊息：

> 「我搜尋『頂泰豐』，網站說沒有這家店。可是我明明記得有……」

小樂去查了一下：客人要找的是「鼎泰豐」。客人少打（錯打）一個字，查詢條件 `WHERE name = '頂泰豐'` 當然找不到；改成 `LIKE '頂泰豐%'` 也一樣找不到，因為資料庫裡**沒有任何一家店是以「頂泰豐」開頭**。

換成英文也是一樣的問題。一位工程師在他們的「選書」功能裡搜尋 `Rocky Linx`（想找的是 Rocky Linux），或是只打了 `postgre` 想找「PostgreSQL 實戰指南」：

- `=`（完全相等）：0 筆。
- `LIKE 'Rocky Linx%'`（開頭相同）：0 筆。
- `LIKE '%Linx%'`（中間包含）：0 筆。

人眼一看就知道「差不多」，但資料庫需要一個**「差不多」的數學定義**。PostgreSQL 內建 contrib 裡的 pg_trgm，做的就是這件事。而我這次一併測了另一個專為中日文設計的外部模組 pg_bigm，因為**中文搜尋有一個英文世界不會遇到的陷阱**，後面會講。

這是「PG extension 專欄」的第四篇。前三篇是 [icu_ext：民國年、和暦、農曆、國字大寫金額與筆畫排序](/posts/pg19-icu-ext-roc-era-chinese-numerals/)、[permuteseq：流水號會洩漏你的訂單量](/posts/pg19-permuteseq-german-tank-problem/)、[pgcrypto：客戶表被整份帶走，身分證字號該怎麼鎖](/posts/pg19-pgcrypto-protect-national-id/)。前半段不寫程式也看得懂；後半段「給工程師的深入篇」才是硬派的實測。

## 白話：把字切成小片段，數有多少重疊

「差不多」怎麼算？做法很樸素：**把字串切成一小段一小段，看兩個字串共有多少片段。**

以英文 `cat` 為例，pg_trgm 會先在前面補兩個空白、後面補一個空白，再每 3 個字元切一片（trigram，三字一組）：

```text
cat  →  "  c"   " ca"   "at "   "cat"
```

`Rocky Linux` 和打錯的 `Rocky Linx` 切出來的片段，大部分是一樣的（`roc`、`ock`、`cky`、`lin`……），只有靠近 `x` 的幾片不同。**共有的片段越多，分數越高**，最高是 1（完全一樣）、最低是 0。預設分數超過 0.3 就算「像」。這就是模糊搜尋的全部原理。

pg_bigm 的想法完全一樣，只是**每 2 個字元切一片**（bigram）。「鼎泰豐」會被切成：

```text
鼎泰豐  →  "_鼎"   "鼎泰"   "泰豐"   "豐_"      （_ 代表補的空白）
```

客人打成「頂泰豐」，片段變成 `"_頂" "頂泰" "泰豐" "豐_"`，和原本的有 2 片相同。

![鼎泰豐與頂泰豐：三字一組與兩字一組算出的分數不同](/images/posts/pg19-pg-trgm-typo-tolerant-search/pgtrgm-split.png)

這張圖是這篇最重要的一個數字：**同樣是打錯一個字，三字一組算出 0.143，兩字一組算出 0.500**。預設門檻是 0.3，也就是說，pg_trgm 認為「頂泰豐」和「鼎泰豐」不像，pg_bigm 認為像。中文店名動不動只有 3 個字，錯一個字，三字一組的片段就幾乎全毀了。

## 兩個工具怎麼分工

![pg_trgm 與 pg_bigm：同一個點子，兩種切法](/images/posts/pg19-pg-trgm-typo-tolerant-search/pgtrgm-hero.png)

白話的選擇原則：

1. **英文、拉丁字母為主**，要容忍錯字、要「最像的前 5 筆」、要 `ILIKE` 不分大小寫：用 **pg_trgm**。它是 PostgreSQL 自己附的 contrib，多半隨 contrib 套件一起裝。
2. **中文（或日文）為主**，關鍵字常常只有 1～2 個字（「台積」、「積」）：用 **pg_bigm**。它是外部模組，需要自己編譯或另外安裝。
3. **兩種都有**：同一欄可以各建一個索引（本文有實測），讓規劃器選。

## 中文的陷阱：不是每個資料庫都「看得見」中文

這是我實測前沒料到的一件事，值得單獨一節。

pg_trgm 在切片之前，會先問資料庫：「這個字元算不算字母或數字？」如果不算，就當成分隔符號丟掉。這個判斷，依據的是**資料庫建立時設定的 LC_CTYPE**。

![同樣是 UTF-8 資料庫：LC_CTYPE 是 C，pg_trgm 就看不見中文](/images/posts/pg19-pg-trgm-typo-tolerant-search/pgtrgm-locale.png)

如果你的資料庫是用 `LC_CTYPE = C` 建立的（很多人為了排序速度、為了「單純」這樣建，也是不少雲端服務的預設選項），那麼：

- 中文字全部被當成「不是字母」，**一個片段都切不出來**；
- 連兩個完全相同的字串（「鼎泰豐」對「鼎泰豐」）相似度都是 0；
- `%` 運算子**永遠找不到任何中文**，而且**不會報錯**——只是安靜地回 0 筆。

這種問題最麻煩的地方就是「不報錯」：開發時用英文測一切正常，上線後客人搜中文才發現。pg_bigm 沒有這個問題，因為它不問資料庫「這是不是字母」，直接按字元切。

後半篇會用 8 種資料庫設定把這件事逐一驗證。

## 索引怎麼選（先看結論，細節在後半篇）

![依查詢型態選索引：英文／中文／KNN](/images/posts/pg19-pg-trgm-typo-tolerant-search/pgtrgm-index-choice.png)

幾個白話的重點：

- **LIKE '%關鍵字%'（中間包含）本來就很難加速**，一般的 B-tree 索引幫不上忙。trigram／bigram 的 GIN 索引正是為這種查詢存在的。
- **關鍵字太短，pg_trgm 就失去作用**：「台積」只有 2 個字，三字一組切不出片段，索引不知道要查什麼，規劃器通常乾脆整張表掃一遍；pg_bigm 兩字一組，2 個字剛好夠用，連 1 個字（「積」）都行。
- **要「最像的前 5 筆」**（KNN），只有 pg_trgm 的 GiST 索引做得到。pg_bigm 沒有。
- **兩者都是「先抓候選、再逐筆確認」**：索引可能多抓幾筆不符合的，資料庫會自己用「recheck」去掉。結果是正確的，代價是多讀一些資料。

## 它不是魔法：先知道這幾件事

1. 分數是**機率式的猜測**，不是正確答案：門檻設太高會漏掉，設太低會把不相干的店撈出來。
2. 兩個字的詞（「台北」對「臺北」）用 pg_trgm 算出來是 0；三字名稱打錯一字也很低。中文店名的門檻要另外調。
3. 大小寫：pg_trgm 不分，pg_bigm 分。搜尋英文時要自己處理。
4. 這篇是**功能與計畫的驗證**，沒有量速度。要不要用、用哪個，請在你自己的資料量與硬體上測。

## 給工程師的深入篇

> 環境：Rocky Linux 10.3、PostgreSQL 19.0（PGDG 套件，contrib 已安裝）、pg_trgm 1.6、unaccent 1.1、pg_bigm 1.2（GitHub 原始碼，commit `557cc34`，2026-11-18；本文成稿時是最新的 tag `v1.2-20261118`）。以下輸出都是 2026-12-14 實機執行的結果；示範時把 lc_messages 設成 C，讓訊息一致。店名資料全部是虛構的。

### 0. 版本、安裝與「要不要 preload」

pg_trgm 是 PostgreSQL 的 trusted contrib，有 CREATE 權限的一般使用者就能安裝：

```sql
CREATE EXTENSION pg_trgm;
SELECT extversion FROM pg_extension WHERE extname = 'pg_trgm';   -- 1.6
```

pg_bigm 不在 contrib 裡，我用 PGXS 從原始碼編譯：

```bash
git clone https://github.com/pgbigm/pg_bigm.git && cd pg_bigm
make USE_PGXS=1 PG_CONFIG=/usr/pgsql-19/bin/pg_config
sudo make USE_PGXS=1 PG_CONFIG=/usr/pgsql-19/bin/pg_config install
```

- GCC 14.4、PG 19.0 的 PGXS：**0 個編譯警告**，沒有遇到 PG 19 的相容性問題。注意 Makefile 預設假設自己在 PG 原始碼樹的 contrib 目錄，沒加 `USE_PGXS=1` 會找不到 `Makefile.global`。
- 安裝的檔案只有四類：`pg_bigm.so`、`pg_bigm.control`、三個版本腳本（`pg_bigm--1.2.sql` 與兩個升級腳本）、LLVM bitcode。
- **要不要 shared_preload_libraries？** 官方文件（`docs/pg_bigm_en.md`）寫「must be set」，但我實測：叢集的 `shared_preload_libraries` 與 `session_preload_libraries` 都是空的，`CREATE EXTENSION pg_bigm` 直接成功，索引、運算子、GUC 都能用。真正會碰到的只有一個行為：**全新連線在呼叫任何 pg_bigm 函式之前，`SHOW pg_bigm.last_update` 會報 `unrecognized configuration parameter`**（.so 還沒載入，GUC 還沒註冊）；但先 `SET pg_bigm.similarity_limit = 0.2` 再呼叫函式，值會被保留（實測 `SHOW` 回 0.2）。pg_trgm 的 GUC 行為相同。要在連線一開始就能 `SHOW`，才需要 preload。
- 這次沒有修改任何伺服器設定；門檻與開關都用 `SET LOCAL`。

```sql
CREATE EXTENSION pg_bigm;
\dx pg_bigm
```

```text
  Name   | Version | Default version | Schema |                           Description
 pg_bigm | 1.2     | 1.2             | public | text similarity measurement and index searching based on bigrams
```

### 1. pg_trgm 基本功：切片、相似度、運算子、門檻

```sql
SELECT show_trgm('cat');
SELECT show_trgm('postgre'), show_trgm('postgresql');
SELECT similarity('postgre','PostgreSQL') AS sim_postgre,
       similarity('Rocky Linx','Rocky Linux') AS sim_linx,
       similarity('word','words') AS sim_word_words,
       similarity('cat','CAT') AS case_insensitive;
```

```text
        show_trgm
-------------------------
 {"  c"," ca","at ",cat}

                postgre                 |                      postgresql
-----------------------------------------+-----------------------------------------------------
 {"  p"," po",gre,ost,pos,"re ",stg,tgr} | {"  p"," po",esq,gre,ost,pos,"ql ",res,sql,stg,tgr}

 sim_postgre |  sim_linx  | sim_word_words | case_insensitive
-------------+------------+----------------+------------------
   0.5833333 | 0.64285713 |      0.5714286 |                1
```

- 非字母數字的字元（空白、符號）是分隔符；每個「字」前補 2 個空白、後補 1 個空白。`'foo|bar'` 會被當成兩個字切開。
- 相似度 = 共有的 trigram 數 ÷ 兩邊 trigram 的**聯集**數。`postgre` 8 片、`postgresql` 11 片、共有 7 片：7 ÷ (8 + 11 − 7) = 0.583。
- 預設不分大小寫（`cat` 對 `CAT` = 1）。

三種相似度、三個門檻（手冊 F.37 的範例，我都重現了）：

```sql
SELECT word_similarity('word','two words')        AS word_similarity,          -- 0.8
       strict_word_similarity('word','two words') AS strict_word_similarity,   -- 0.5714286
       similarity('word','words')                 AS similarity;               -- 0.5714286
```

| 函式／運算子 | 意思 | 門檻 GUC（預設） |
|---|---|---|
| `similarity(a,b)` ／ `a % b` | 整串對整串 | `pg_trgm.similarity_threshold`（0.3） |
| `word_similarity(a,b)` ／ `a <% b`（`b %> a`） | a 與 b 中**最像的一段**比較 | `pg_trgm.word_similarity_threshold`（0.6） |
| `strict_word_similarity(a,b)` ／ `a <<% b`（`b %>> a`） | 同上，但那一段必須對齊單字邊界 | `pg_trgm.strict_word_similarity_threshold`（0.5） |
| `a <-> b`、`<<->`、`<->>` 等 | 距離 = 1 − 相似度，用在 ORDER BY | — |

三個 GUC 實測 `context = user`、範圍 0～1，一般使用者可以 `SET`。手冊提到的 `show_limit()／set_limit()` 已標為過時，請改用 GUC。

整串與單字比對的差別，用 `'word'` 對幾個字串最清楚：

```text
    target     |  sim  | word_sim | strict_sim
---------------+-------+----------+------------
 word          | 1.000 |    1.000 |      1.000
 words         | 0.571 |    0.800 |      0.571
 swordfish     | 0.154 |    0.400 |      0.154
 password      | 0.273 |    0.600 |      0.273
 wordpress     | 0.364 |    0.800 |      0.364
```

`word_similarity` 只要「裡面有一段很像」就給高分（`wordpress` 0.8）；`strict_word_similarity` 要求那一段剛好是完整的字，所以 `swordfish` 只有 0.154。要做「輸入前綴就找到」的體驗（搜尋 `postgre` 找到 `PostgreSQL 實戰指南`），用 `<%` 或 `<<%`：

```text
 name                        | word_sim   -- WHERE 'postgre' <% name
----------------------------+----------
 PostgreSQL 實戰指南        |    0.875
 Postgres 食堂              |    0.875
```

### 2. 中文：LC_CTYPE 決定 pg_trgm 看不看得見

我建了 8 個資料庫（編碼都是 UTF8），變化的只有 locale provider 與 ctype，各自跑同一組探測：

| 資料庫設定 | `show_trgm('鼎泰豐')` | `similarity('鼎泰豐','鼎泰豐')` |
|---|---|---|
| libc `C` | `{}`（0 個） | **0** |
| builtin provider `C` | `{}`（0 個） | **0** |
| libc `C.utf8` | 4 個 | 1 |
| libc `en_US.utf8` | 4 個 | 1 |
| libc `zh_TW.utf8` | 4 個 | 1 |
| builtin provider `C.UTF-8` | 4 個 | 1 |
| ICU `zh-TW`（ctype 為 zh_TW.utf8） | 4 個 | 1 |
| ICU `zh-TW`（ctype 為 `C`） | 4 個 | 1 |

（兩個 builtin 資料庫的 `datctype` 仍繼承自 template0，實際生效的是 `BUILTIN_LOCALE`。ICU provider 的資料庫連 `LC_CTYPE = C` 也正常；我沒有追到原因，只記錄實測結果。）

在 `libc C` 資料庫裡，探測結果是這樣：

```text
probe|鼎泰豐|{}|0
probe|頂泰豐|{}|0
probe|台北|{}|0
probe|ＡＢＣ|{}|0
probe|ひらがな|{}|0
probe|한글|{}|0
probe|Café|{"  c"," ca","af ",caf}|4      ← é 被當分隔符丟掉
probe|Rocky Linx|{"  l","  r"," li"," ro",cky,inx,"ky ",lin,"nx ",ock,roc}|11
sim|鼎泰豐 vs 鼎泰豐|0
```

在 `zh_TW.UTF-8` 資料庫裡，同樣的探測：

```text
 dtf                                   | dtf_typo
---------------------------------------+---------------------------------------
 {0x9c6cad,0xbe892a,0xdf02d5,0x1c3af0} | {0xcabb9d,0xcdaef5,0xf0ba6f,0x1c3af0}
```

幾個值得記住的細節：

- **漢字是以「字元」為單位切**，不是以位元組。但含多位元組字元的 trigram 會被壓成 3 個位元組的雜湊值（所以 `show_trgm` 顯示 `0x9c6cad` 這種數字，而不是可讀的字）。我查了原始碼：`compact_trigram()` 的註解寫明只取 CRC 的高 3 bytes，所以理論上有 24 位元的碰撞可能；碰撞只會讓候選多一點，recheck 會過濾，不會讓結果出錯。
- **中文沒有空白，一串漢字就是「一個單字」。** 所以 `word_similarity('鼎泰豐','鼎泰豐信義店')` 只有 0.75（嚴格版 0.375）；中間加個空白（`鼎泰豐 信義店`）就變成 1 和 1。店名裡有沒有空白，會直接影響單字相似度。
- 三個字的名稱打錯一個字：`鼎泰豐` 對 `頂泰豐` 只共有 1 片（`泰豐_`），相似度 1 ÷ 7 = **0.143**，低於預設 0.3，也低於 `<%` 的 0.6 與 `<<%` 的 0.5；打錯最後一個字（`鼎泰丰`）因為前兩個字的片段還在，是 0.333。
- 兩個字的詞：`台北` 對 `臺北` = **0**，`台北` 對 `北台` = 0；一個字 `台` 只有 2 片，`台北` 3 片。
- 簡繁體：`鼎泰丰` 對 `鼎泰豐` 0.333。**全形字母**：`ＰostgreSQL` 對 `PostgreSQL` 0.571；全形的 `ＰＯＳＴＧＲＥ` 對 `postgre` 是 0（不會自動折成半形），用 `normalize(x, NFKC)` 先正規化後就是 1。
- 在 `zh_TW` 資料庫、30,009 筆資料裡找 `頂泰豐`：門檻 0.3、0.2、0.15 都是 **0 筆**；降到 0.14 才冒出 `鼎泰豐`（1 筆）；降到 0.05 有 3 筆。這也是為什麼我不建議用 pg_trgm 去救三字中文名的錯字。

### 3. pg_bigm：兩字一組，與 LC_CTYPE 無關

```sql
SELECT s, show_trgm(s) AS trgm, show_bigm(s) AS bigm
FROM unnest(ARRAY['鼎泰豐','台積電','台積','積','postgre','Rocky Linx','ab','a']) AS s;
```

在 zh_TW 資料庫（節錄）：

```text
       s        | n_trgm |            trgm              | n_bigm |           bigm
----------------+--------+------------------------------+--------+----------------------------
 鼎泰豐         |      4 | {0x9c6cad,0xbe892a,...}      |      4 | {泰豐,"豐 ",鼎泰," 鼎"}
 台積電         |      4 | {0xe98124,0x0bb23b,...}      |      4 | {台積,積電,"電 "," 台"}
 台積           |      3 | {0x0bb23b,0x2d6ae9,...}      |      3 | {台積,"積 "," 台"}
 積             |      2 | {0xd636e8,0x2304ce}          |      2 | {"積 "," 積"}
 postgre        |      8 | {"  p"," po",gre,ost,...}    |      8 | {" p","e ",gr,os,po,re,st,tg}
 Rocky Linx     |     11 | {"  l","  r"," li",...}      |     11 | {" L"," R",Li,Ro,ck,in,ky,nx,oc,"x ","y "}
```

在 **`libc C` 資料庫**，同一組（pg_bigm 照常，pg_trgm 全空）：

```text
       s        | n_trgm | n_bigm
----------------+--------+--------
 鼎泰豐         |      0 |      4
 台積電         |      0 |      4
 台積           |      0 |      3
 積             |      0 |      2
 ＡＢＣ         |      0 |      4
 Rocky Linx     |     11 |     11
```

pg_bigm 的切法與 pg_trgm 有三個差別，都會影響結果：

1. **頭尾各補一個空白**（pg_trgm 是頭補兩個、尾補一個），所以單字 `積` 也有 `" 積"` 與 `"積 "` 兩片，可以拿去查索引。
2. **區分大小寫**：`show_bigm('Rocky Linx')` 裡是 `Ro、ck、Li`，大小寫原樣保留。
3. **相似度的分母不同**：pg_trgm 是「共有 ÷ 聯集」，pg_bigm 是「共有 ÷ 較大的那一邊」。我從數字反推，再用查詢驗證：官方文件範例 `bigm_similarity('full text search','text similarity search')` = 0.571429，兩邊分別有 17、21 個 bigram、共有 12 個，12 ÷ 21 = 0.5714；本文四組字串（鼎泰豐／頂泰豐、Rocky Linx／Rocky Linux、postgre／PostgreSQL、台積電／積電）用「共有 ÷ max」算出來與 `bigm_similarity()` 完全吻合。

同一組字串，兩個公式算出來的分數（zh_TW 資料庫）：

```text
     a      |       b       | sim_trgm | sim_bigm
------------+---------------+----------+----------
 鼎泰豐     | 頂泰豐        |    0.143 |    0.500
 鼎泰豐     | 鼎泰豊        |    0.333 |    0.500
 鼎泰豐     | 鼎泰豐 信義店 |    0.500 |    0.500
 台積電     | 台機電        |    0.143 |    0.500
 台積電     | 積電          |    0.167 |    0.500
 台積電     | 台積          |    0.400 |    0.500
 Rocky Linx | Rocky Linux   |    0.643 |    0.833
 postgre    | PostgreSQL    |    0.583 |    0.455
 ROCKY      | rocky         |    1.000 |    0.000
 abc        | abd           |    0.333 |    0.500
```

注意最後幾列：英文大小寫不同，pg_bigm 直接是 0；`postgre` 對 `PostgreSQL` 因為大小寫（`P` 對 `p`）錯開，反而比 pg_trgm 低。**英文搜尋用 pg_trgm，中文搜尋用 pg_bigm**，這個分工在數字上看得很清楚。

pg_bigm 的 GUC：`pg_bigm.similarity_limit`（預設 0.3）、`pg_bigm.enable_recheck`（預設 on）、`pg_bigm.gin_key_limit`（預設 0，不限）、唯讀的 `pg_bigm.last_update`（實測 `2026.11.18`）。

### 4. 資料集與索引大小

我用亂數（固定種子）產生 30,009 筆虛構店名：中文 19,482 筆、英文 10,527 筆，平均 9 個字元；再加上幾筆目標（`鼎泰豐`、`鼎泰豐 信義店`、`Rocky Linux Books`、`PostgreSQL 實戰指南` 等）。為了測 pg_bigm，另外複製兩份各 30,017 筆的表（多 8 筆：`台積電`、`台積電 竹科廠`、`積電科技`、`台灣積體電路`、`聯發科`、`積電台積` 和兩句英文），一份建 pg_trgm GIN，一份建 pg_bigm GIN：

```sql
CREATE INDEX shop_tg_trgm ON shop_tg USING gin (name gin_trgm_ops);
CREATE INDEX shop_bg_bigm ON shop_bg USING gin (name gin_bigm_ops);
```

```text
     index      |  size   |  bytes
----------------+---------+---------
 shop_bg_bigm   | 968 kB  |  991232      -- gin_bigm_ops
 shop_tg_trgm   | 2312 kB | 2367488      -- gin_trgm_ops
 shop_gin_trgm  | 2304 kB | 2359296      -- 另一份 30,009 筆的 gin_trgm_ops
 shop_gist_trgm | 2168 kB | 2220032      -- gist_trgm_ops（預設 siglen）
 heap（shop_tg）  2048 kB
```

這份資料裡，bigm 的 GIN 索引大小約是 trgm 的 42%。這只是**索引大小**，不代表速度；資料型態（中文佔比、重複程度）不同，比例也會不同。

pg_trgm 的 GiST 有 `siglen` 選項（簽章長度，單位 bytes，1～2024，預設 12）；我另建了一份 `gist_trgm_ops(siglen=32)`，大小是 1904 kB。簽章越長，索引越大、候選越準，取捨依資料而定，本文沒有量。

### 5. EXPLAIN：誰用得到索引

下面每一列都是這樣跑的（30,017 筆）：

```sql
EXPLAIN (ANALYZE, COSTS OFF, TIMING OFF, SUMMARY OFF)
SELECT id, name FROM shop_tg WHERE name LIKE '%台積%';
```

我只看**用了什麼索引、取回多少列**，不比較時間。每個條件跑兩次：規劃器預設選擇，以及 `SET LOCAL enable_seqscan = off`（看「索引派得上用場嗎」）。

| 條件 | pg_trgm GIN（預設） | pg_trgm GIN（關閉 seqscan） | pg_bigm GIN |
|---|---|---|---|
| `LIKE '%台積%'`（2 字） | Seq Scan | Bitmap Index Scan，**取回 30,017 筆**（整個索引），recheck 去掉 30,014 | Bitmap Index Scan，取回 3 筆 |
| `LIKE '%積%'`（1 字） | Seq Scan | 同上，取回 30,017 筆 | Bitmap Index Scan，取回 5 筆 |
| `LIKE '%台積電%'`（3 字） | Bitmap Index Scan，2 筆 | 同左 | Bitmap Index Scan，取回 3 筆，recheck 去掉 1 筆 |
| `LIKE '%牛肉麵%'`（3 字） | Bitmap Index Scan，1311 筆 | 同左 | Bitmap Index Scan，1311 筆 |
| `LIKE '%ocky%'`（4 字） | Bitmap Index Scan，845 筆 | 同左 | Bitmap Index Scan，845 筆 |
| `LIKE '%Ro%'`（2 字英文） | Seq Scan | Bitmap Index Scan，取回 30,017 筆 | Bitmap Index Scan，845 筆 |
| `ILIKE '%rocky%'` | Bitmap Index Scan，845 筆 | 同左 | **Seq Scan**（即使關閉 seqscan） |
| `~ '台積\|鼎泰'` | Seq Scan | Bitmap Index Scan，取回 30,017 筆 | **Seq Scan**（即使關閉 seqscan） |
| `LIKE likequery('台積')` | 同 `LIKE '%台積%'`（被折成 `'%台積%'`） | 同左 | 同 `LIKE '%台積%'` |

把表讀成幾句話：

- **三個字以上，兩者都能用索引**，pg_bigm 索引更小。
- **一個字、兩個字的關鍵字是分水嶺**：pg_trgm 沒有 trigram 可查，規劃器預設選 Seq Scan；硬要用索引，就是「把整個索引 30,017 筆都撈出來，再用 recheck 丟掉 30,014 筆」——手冊稱為 degenerate to a full-index scan。pg_bigm 在這兩個案例都直接用到索引。
- **ILIKE 與正規表示式（`~`、`~*`）只有 pg_trgm 能用索引**；pg_bigm 只支援 `LIKE`。
- `likequery()` 是 pg_bigm 提供的函式，把關鍵字中的 `%`、`_` 跳脫並加上前後 `%`，避免使用者輸入的 `%` 變成萬用字元；對 `'台積'` 它產生的條件就是 `name LIKE '%台積%'`。

#### GIN 與 GiST（pg_trgm 專屬）

在另外兩份 30,009 筆的表（一份 GIN、一份 GiST）上，我也測了相似度與 KNN 相關的運算子：

| 條件 | GIN | GiST |
|---|---|---|
| `LIKE '%信義店%'`（3 字，2,440 筆） | Bitmap Index Scan | Bitmap Index Scan |
| `LIKE '%信義%'`（2 字） | **Seq Scan** | Bitmap Index Scan，取回 30,009 筆 → recheck 去掉 27,569 筆 |
| `ILIKE '%rocky lin%'`、`~ '(Rocky\|Postgres)'` | Bitmap Index Scan | Bitmap Index Scan |
| `name % 'Rocky Linx'` | Bitmap Index Scan，取回 845 → recheck 去掉 165，680 筆 | Bitmap Index Scan，680 筆 |
| `'postgre' <% name`、`<<%` | 用索引（Index Cond 是 `name %> 'postgre'`） | 同左 |
| `name = '鼎泰豐'` | Bitmap Index Scan | **Index Scan**（GiST 支援 `=`） |
| `ORDER BY name <-> 'Rocky Linx' LIMIT 5` | Seq Scan ＋ Sort（top-N heapsort，掃 30,009 筆） | **Index Scan ＋ Order By** |
| `WHERE name % q ORDER BY name <-> q LIMIT 5` | Bitmap Index Scan ＋ Sort | **Index Scan（Index Cond ＋ Order By 同時用到）** |

KNN（最近鄰）只有 GiST 能用索引直接吐出「由近到遠」的結果：

```text
 Limit
   ->  Index Scan using shop_gist_trgm on shop_gist
         Order By: (name <-> 'Rocky Linx'::text)
```

另外，前綴 `LIKE '鼎泰%'`、`'Rocky%'` 在 GIN 上也走得了索引（trigram 會補前導空白）；`LIKE '%rocky%'`（小寫）對資料是 0 筆，`ILIKE` 是 845 筆；`lower(name) LIKE '%rocky%'` **用不到**索引（Seq Scan），除非你另外建 `lower(name)` 的表達式索引。

### 6. 錯字搜尋對決：頂泰豐與 Rocky Linx

先看中文（pg_trgm 的 `%` 對 pg_bigm 的 `=%`，門檻都是預設 0.3）：

```sql
SELECT name, round(similarity(name,'頂泰豐')::numeric,3) AS sim
FROM shop_tg WHERE name % '頂泰豐' ORDER BY sim DESC LIMIT 6;

SELECT name, round(bigm_similarity(name,'頂泰豐')::numeric,3) AS sim
FROM shop_bg WHERE name =% '頂泰豐' ORDER BY sim DESC LIMIT 6;
```

```text
 -- pg_trgm %
 (0 rows)

 -- pg_bigm =%
  name  |  sim
--------+-------
 鼎泰豐 | 0.500
```

兩邊的門檻都放寬到 0.15（`SET LOCAL pg_trgm.similarity_threshold = 0.15`、`SET LOCAL pg_bigm.similarity_limit = 0.15`）：

```text
 -- pg_trgm %：0 筆

 -- pg_bigm =%：4 筆
     name      |  sim
---------------+-------
 鼎泰豐        | 0.500
 鼎泰豐 信義店 |  0.25
 鼎泰豐 101店  | 0.222
 泰豐小館      |   0.2
```

英文 `Rocky Linx` 的結果（兩者都能找到，分數與次序略有不同；這份資料裡 `Rocky …` 店名很多，所以命中也多）：

```text
 -- pg_trgm %                          -- pg_bigm =%
 Rocky Linux 測試咖啡  0.474            Rocky Linux 測試咖啡  0.588
 Rocky Linux Books     0.450            Rocky Linux Books     0.556
 Rocky Tea             0.400            Rocky Cafe            0.545
```

兩者命中的筆數都很多（pg_trgm 680 筆、pg_bigm 1,413 筆），因為「Rocky」這個詞在資料裡太常見，而且 bigram 片段短、比較「寬鬆」。這也提醒我們：**相似度搜尋後面一定要接 ORDER BY 與 LIMIT**。

大小寫的差別在這裡再現一次：搜尋全小寫的 `rocky linx`，pg_trgm 還是 680 筆（不分大小寫）；pg_bigm 掉到 623 筆（大小寫不同的片段不算共有）。如果對 pg_bigm 寫成 `lower(name) =% 'rocky linx'`，結果是 1,433 筆，但這時**索引用不上**：實測計畫是 Seq Scan（`Filter: lower(name) =% 'rocky linx'`），因為索引建在 `name` 上；要這樣用，得另外建 `lower(name)` 的表達式 GIN 索引。

這兩種相似度搜尋，執行計畫都是 Bitmap Index Scan：

```text
 Bitmap Heap Scan on shop_tg                     Bitmap Heap Scan on shop_bg
   Recheck Cond: (name % '頂泰豐'::text)           Recheck Cond: (name =% '頂泰豐'::text)
   ->  Bitmap Index Scan on shop_tg_trgm           ->  Bitmap Index Scan on shop_bg_bigm
```

#### KNN：pg_bigm 沒有

```sql
CREATE INDEX shop_bg_gist_try ON shop_bg USING gist (name gist_bigm_ops);
```

```text
ERROR:  operator class "gist_bigm_ops" does not exist for access method "gist"
```

pg_bigm 只有 GIN，運算子只有 `=%`（沒有 `<->`）。想排序只能用 `ORDER BY bigm_similarity(...) DESC`，計畫是 `Sort` 加 `Bitmap Index Scan`（先用 `=%` 過濾）或 `Seq Scan`（沒過濾時）。

### 7. recheck 與 gin_key_limit

兩者都是「索引先抓候選，heap 再確認」。pg_bigm 的 `pg_bigm.enable_recheck`（預設 on）可以關掉 recheck，直接看索引候選——**僅供除錯**，關掉後結果可能是錯的。我故意放了 `積電台積`（含 `台積` 與 `積電` 兩個 bigram，但不含 `台積電`）和 `It was a trivial mistake`（含 `trial` 的所有 bigram：`tr、ri、ia、al`，但不含 `trial`）：

```sql
SET LOCAL enable_seqscan = off;
SELECT count(*) FROM shop_bg WHERE name LIKE '%台積電%';   -- recheck on
SET LOCAL pg_bigm.enable_recheck = off;
SELECT count(*) FROM shop_bg WHERE name LIKE '%台積電%';   -- recheck off
```

| 條件 | 全表掃描（基準） | pg_bigm 走索引（recheck on） | pg_trgm 走索引 | recheck off |
|---|---|---|---|---|
| `LIKE '%台積%'` | 3 | 3 | 3 | 3 |
| `LIKE '%積%'` | 5 | 5 | 5 | — |
| `LIKE '%台積電%'` | 2 | 2 | 2 | **3**（多了 `積電台積`） |
| `LIKE '%trial%'` | 1 | 1 | 1 | **2**（多了 `It was a trivial mistake`） |
| `LIKE '%牛肉麵%'` | 1311 | 1311 | 1311 | — |

recheck 開著時，計畫會寫出被去掉的列數：

```text
 Bitmap Heap Scan on shop_bg (actual rows=2.00 loops=1)
   Recheck Cond: (name ~~ '%台積電%'::text)
   Rows Removed by Index Recheck: 1
   ->  Bitmap Index Scan on shop_bg_bigm (actual rows=3.00 loops=1)
         Index Cond: (name ~~ '%台積電%'::text)
```

`pg_bigm.gin_key_limit` 限制 LIKE 使用的 bigram 個數：關鍵字很長時，GIN 要查的 key 太多，限制個數可以減少索引頁的讀取，代價是候選變多、recheck 負擔變重。我用 `'%鼎泰豐 信義店%'`（9 個 bigram）看：

```text
 -- 預設（0，不限）：索引 Buffers: shared hit=13，結果 1 筆
 -- SET LOCAL pg_bigm.gin_key_limit = 2：索引 Buffers: shared hit=5，結果仍是 1 筆
```

結果不變，索引讀的頁數由 13 降到 5（這是頁數，不是時間；是否真的划算，取決於你的資料與關鍵字長度，**本文沒有做速度測試**）。官方文件特別註明：這個參數只影響 LIKE；`=%` 永遠用全部 bigram，避免漏掉。

### 8. 陷阱清單

1. **LC_CTYPE 是 C 的資料庫，pg_trgm 對中文完全失效**（第 2 節）。先查：

```sql
SELECT datname, datlocprovider, datctype FROM pg_database WHERE datname = current_database();
```

   （PG 19 已經沒有 `current_setting('lc_ctype')`，我第一次就是被這個擋住；請查 `pg_database.datctype`。）
2. **1～2 個字的關鍵字**（pg_trgm）：沒有片段可查；索引退化為全索引掃描，或規劃器乾脆選 Seq Scan。要這種關鍵字，用 pg_bigm。
3. **LIKE 前面有 %**：一般 B-tree 沒用；trigram／bigram 的 GIN 才有用。前綴 `LIKE 'abc%'` 在 trigram 索引上也能用。
4. **大小寫**：pg_trgm 的 `%` 不分大小寫，但 `LIKE` 分（`LIKE '%rocky%'` 對資料 0 筆、`ILIKE` 845 筆）；pg_bigm 一律分，且不支援 ILIKE。
5. **重音符號**：`Café` 對 `Cafe` 的相似度是 0.43，用 `unaccent` 之後變 1。但 `unaccent()` 是 STABLE（`provolatile = s`），不能直接放進索引表達式，要包成 IMMUTABLE 函式（本文沒有測這個包裝）。
6. **全形字元**：在 `zh_TW` 庫，全形的 `ＰＯＳＴＧＲＥ` 對 `postgre` 是 0；先 `normalize(q, NFKC)` 轉半形就變 1。builtin `C.UTF-8` 資料庫裡，全形**數字**甚至不算字母數字（`show_trgm('１２３')` 是空陣列），其他非 C 的資料庫會切成 4 片。
7. **簡繁體**不會自動對映：`鼎泰丰` 對 `鼎泰豐` 只有 0.333；`台北` 對 `臺北` 是 0（pg_trgm）。要處理異體字，得在寫入或查詢時自己轉換。
8. **整串相似度與單字相似度的差別**：店名有沒有空白會改變 `word_similarity` 的結果（第 2 節）。
9. **pg_bigm 的 `likequery()`**：使用者輸入的關鍵字如果含有 `%` 或 `_`，不跳脫就會被當萬用字元。

### 9. 兩份搜尋配方

**(a) pg_trgm：英文／拉丁字為主，要「最像的前 N 筆」**——用 GiST，因為 KNN 只有 GiST：

```sql
CREATE INDEX shop_gist_trgm ON shop_gist USING gist (name gist_trgm_ops);

CREATE FUNCTION search_shop(q text, lim int DEFAULT 10)
RETURNS TABLE (id int, name text, city text, score real)
LANGUAGE plpgsql AS $f$
BEGIN
  q := normalize(trim(q), NFKC);                       -- 全形轉半形
  -- 短查詢（尤其中文）重疊片段少，門檻放寬；第三個參數 true = 只在本交易內有效
  PERFORM set_config('pg_trgm.similarity_threshold',
                     CASE WHEN length(q) <= 3 THEN '0.1' ELSE '0.3' END, true);
  RETURN QUERY
    SELECT s.id, s.name, s.city, similarity(s.name, q)
    FROM shop_gist s
    WHERE s.name % q                      -- 先用索引篩
    ORDER BY s.name <-> q, s.id           -- 再依距離排序
    LIMIT lim;
END $f$;
```

```text
SELECT * FROM search_shop('Rocky Linx', 5);
  id   |         name         | city |   score
-------+----------------------+------+------------
 30004 | Rocky Linux 測試咖啡 | 台北 | 0.47368422
 30005 | Rocky Linux Books    | 台中 |       0.45
    65 | Rocky Tea            | 桃園 |        0.4
   611 | Rocky Tea            | 花蓮 |        0.4
   646 | Rocky Tea            | 台中 |        0.4

SELECT * FROM search_shop('頂泰豐', 5);   -- 長度 ≤ 3，門檻 0.1
  id   |  name  | city |   score
-------+--------+------+------------
 30001 | 鼎泰豐 | 台北 | 0.14285715

SELECT * FROM search_shop('ＰＯＳＴＧＲＥ', 5);   -- 全形，先 NFKC
 30007 | Postgres 食堂       | 高雄 | 0.53846157
 30006 | PostgreSQL 實戰指南 | 台北 |  0.4117647
```

- 計畫：`Limit → Incremental Sort（Presorted Key 是距離）→ Index Scan using shop_gist_trgm（Index Cond 是 `%`，Order By 是 `<->`）`。
- 門檻在交易外仍是 0.3（實測 `SHOW pg_trgm.similarity_threshold`）。
- 前提：資料庫的 `LC_CTYPE` 不是 C，否則中文一律 0 筆（第 2 節）。

**(b) pg_bigm：中文為主，容忍錯字**——用 GIN；沒有 KNN，所以先用 `=%` 篩，再用 `bigm_similarity` 排序：

```sql
CREATE INDEX shop_bg_bigm ON shop_bg USING gin (name gin_bigm_ops);

CREATE FUNCTION search_shop_bigm(q text, lim int DEFAULT 10, min_sim real DEFAULT 0.3)
RETURNS TABLE (id int, name text, city text, score real)
LANGUAGE plpgsql AS $f$
BEGIN
  q := normalize(trim(q), NFKC);
  PERFORM set_config('pg_bigm.similarity_limit', min_sim::text, true);   -- 只在本交易內有效
  RETURN QUERY
    SELECT s.id, s.name, s.city, bigm_similarity(s.name, q)
    FROM shop_bg s
    WHERE s.name =% q                                  -- GIN 篩選
    ORDER BY bigm_similarity(s.name, q) DESC, s.id     -- 沒有 KNN：對候選排序
    LIMIT lim;
END $f$;
```

```text
SELECT * FROM search_shop_bigm('頂泰豐', 5);
  id   |  name  | city | score
-------+--------+------+-------
 30001 | 鼎泰豐 | 台北 |   0.5

SELECT * FROM search_shop_bigm('台機電', 5);      -- 台積電打成台機電
   id   |  name  | city | score
--------+--------+------+-------
 900001 | 台積電 | 新竹 |   0.5

SELECT * FROM search_shop_bigm('積電', 5);        -- 2 個字的關鍵字
   id   |   name   | city | score
--------+----------+------+-------
 900001 | 台積電   | 新竹 |   0.5
 900003 | 積電科技 | 新竹 |   0.4
 900006 | 積電台積 | 新竹 |   0.4

SELECT * FROM search_shop_bigm('頂泰豐', 5, 0.15);  -- 放寬門檻
 鼎泰豐 0.5 ／ 鼎泰豐 信義店 0.25 ／ 鼎泰豐 101店 0.222 ／ 泰豐小館 0.2

SELECT * FROM search_shop_bigm('Rocky Linx', 3);
 Rocky Linux 測試咖啡 0.588 ／ Rocky Linux Books 0.556 ／ Rocky Tea 0.545
SELECT * FROM search_shop_bigm('ＲＯＣＫＹ', 3);   -- NFKC 後是 ROCKY，區分大小寫 → 0 筆
SELECT * FROM search_shop_bigm('  ', 3);          -- 空白 → 0 筆
```

計畫是 `Limit → Sort（bigm_similarity DESC）→ Bitmap Heap Scan（Recheck Cond: name =% …）→ Bitmap Index Scan on shop_bg_bigm`。

兩份配方的共通做法：**門檻用 `set_config(..., true)` 或 `SET LOCAL` 限在交易內**，不要改叢集預設，也不要用已過時的 `set_limit()`。

### 10. 設定檢查清單與限制

- `SELECT datctype FROM pg_database WHERE datname = current_database();` → 不是 `C`，pg_trgm 才看得見中文（ICU provider 例外，見第 2 節表格）。
- `SHOW shared_preload_libraries;` → 本文的環境是空的，pg_bigm 照常運作。
- 門檻：`pg_trgm.similarity_threshold`（0.3）、`pg_trgm.word_similarity_threshold`（0.6）、`pg_trgm.strict_word_similarity_threshold`（0.5）；`pg_bigm.similarity_limit`（0.3）。
- 欄位大小上限（官方文件）：pg_trgm 約 228 MB（238,609,291 bytes），pg_bigm 約 102 MB（107,374,180 bytes）；超過會失敗。本文沒有測。
- pg_bigm 的另一個函式 `pg_gin_pending_stats(index)` 可看 GIN 待處理清單（pending list）的頁數與筆數；本文沒有測。
- pg_bigm 1.1 起可與 pg_trgm 共存於同一資料庫；我實測同欄各建一個 GIN 索引成功，規劃器對 `LIKE '%台積電%'` 選了 trigram 那個、對 `LIKE '%rocky%'` 也選 trigram——兩個索引都能用時由成本決定。

### 11. 手冊與實測的落差，以及必須記住的限制

1. **沒有發現 pg_trgm 或 pg_bigm 的 bug。**
2. pg_bigm 官方文件說 `shared_preload_libraries` 或 `session_preload_libraries` 必須設定；**在 PG 19.0 上實測，不設也能 `CREATE EXTENSION` 並正常使用**。只是 GUC 在 .so 載入前還看不到（第 0 節）。生產環境要不要設，請看你要不要在連線一開始就能 `SHOW` 那些 GUC。
3. 手冊說 LIKE／正規表示式取不出 trigram 時，退化為全索引掃描：實測確實如此（取回 30,017 筆、recheck 去掉 30,014 筆）。
4. 手冊只寫「忽略非字母數字字元」，沒有明講 C 語系對中文的後果；我是從 `show_trgm` 的實測結果與原始碼（以 `ISWORDCHR` 判斷字元類別）確認。
5. pg_trgm 的相似度只看「片段重疊」，不懂語意：`頂泰豐` 與 `鼎泰豐` 在它眼裡就是 0.143；要處理同音字、異體字，要在別處轉換。
6. 這篇是**功能與執行計畫驗證**：沒有量任何查詢時間、索引建立時間、吞吐量，也沒有拿 pg_bigm 與 pg_trgm 比「誰比較快」。索引大小比較只在這份 3 萬筆的虛構資料上成立。要選型，請用你自己的資料與硬體實測。

### 在你自己的 PG 上重現

```bash
# pg_trgm：PGDG 的 contrib（RHEL 系：postgresql19-contrib）
psql -d yourdb -c "CREATE EXTENSION pg_trgm"
psql -d yourdb -c "SELECT show_trgm('鼎泰豐'), similarity('Rocky Linx','Rocky Linux')"

# pg_bigm：從原始碼編譯（見第 0 節）後
psql -d yourdb -c "CREATE EXTENSION pg_bigm"
psql -d yourdb -c "SELECT show_bigm('鼎泰豐'), bigm_similarity('鼎泰豐','頂泰豐')"
```

第一行如果在 `LC_CTYPE = C` 的資料庫回傳 `{}`，就是第 2 節的問題。接著把第 4 節的資料表建起來，就能自己重做所有 EXPLAIN。

## 連結與資料來源

- PostgreSQL 手冊：[pg_trgm](https://www.postgresql.org/docs/current/pgtrgm.html)、[GIN 索引](https://www.postgresql.org/docs/current/gin.html)、[unaccent](https://www.postgresql.org/docs/current/unaccent.html)
- pg_bigm：[GitHub 專案](https://github.com/pgbigm/pg_bigm)、[英文文件](https://github.com/pgbigm/pg_bigm/blob/master/docs/pg_bigm_en.md)、[日文文件](https://github.com/pgbigm/pg_bigm/blob/master/docs/pg_bigm.md)（PostgreSQL License）
- 專欄前三篇：[icu_ext](/posts/pg19-icu-ext-roc-era-chinese-numerals/)、[permuteseq](/posts/pg19-permuteseq-german-tank-problem/)、[pgcrypto](/posts/pg19-pgcrypto-protect-national-id/)（icu_ext 的筆畫排序，和這篇一樣會受資料庫 locale 設定影響）
- 上面所有店名都是虛構；「鼎泰豐」、「台積電」等名稱僅作為中文搜尋的示範字串，與任何實際店家無關。

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · pg_trgm 1.6 · pg_bigm 1.2（557cc34）· unaccent 1.1 · 功能與計畫驗證，無效能測試。*
