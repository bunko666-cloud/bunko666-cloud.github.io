---
title: "PG extension 專欄｜permuteseq：流水號會洩漏你的訂單量——用「排列」讓德國坦克估計法失效"
date: 2026-12-14T07:39:00+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "permuteseq", "德國坦克問題", "序列", "ID 設計", "Feistel", "資訊洩漏", "實機實測"]
categories: ["資料庫實戰"]
summary: "訂單編號、會員編號只要是連號，對手抽幾個樣本就能估出你的總量，這就是二戰的「德國坦克問題」。Daniel Vérité 的 permuteseq 用 Feistel 網路加 cycle-walking，把序列值在原範圍內做成一對一的排列。我們在 rocky2（PG 19.0、permuteseq 1.2）實跑：連號 5 萬筆、抽 20 個編號平均誤差 3.7%；改成排列後同樣的估計式只剩範圍上限 100 萬。文中也列出 10,000 值雙射驗證、金鑰管理做法、與 UUID 的取捨，以及我們踩到的邊界。"
---

![PG extension 專欄：permuteseq 讓德國坦克估計法失效](/images/posts/pg19-permuteseq-german-tank-problem/permuteseq-hero.png)

我以前常在課堂上介紹各種 PostgreSQL extension，這是「PG extension 專欄」的第二篇：**permuteseq**。上一篇是同一位作者 Daniel Vérité 的 [icu_ext：民國年、和暦、農曆、國字大寫金額與筆畫排序](/posts/pg19-icu-ext-roc-era-chinese-numerals/)，沒看過的人可以先翻。先講結論：

- **連號的 ID 不只是「不好看」，它會告訴外人你的總量。** 只要對方能看到 k 個編號，就能用 N̂ = m + m/k − 1 估出總數。我們用 5 萬筆連號訂單實測，隨機看到 20 個編號，300 次平均誤差只有 **3.7%**。
- **permuteseq 把編號在「固定範圍內」一對一洗牌**，不需要查表、不需要事先產生整排資料。同樣的估計式套在排列後的編號上，估出來的是**範圍上限（約 100 萬）**，不是真實的 5 萬。
- **它不是密碼學工具，也不是萬靈丹。** 作者在 README 就寫明了；我們另外實測出幾個邊界（最小範圍、整個 64 位元範圍、金鑰怎麼放）。範圍設太貼近實際數量，洩漏依然存在。

> **資料說明**：本文所有 SQL 輸出，都是 **2026-12-14 07:35～07:37（臺北時間）在 rocky2 測試機重新實跑**的結果：PostgreSQL 19.0（x86_64，Rocky Linux）、permuteseq 1.2（原始碼 commit `117ebe5`，2026-12-04；Makefile 與 META.json 標示 1.2.2，`pg_extension` 顯示 1.2）。資料庫 `permuteseq_blog`。**只做功能驗證，沒有做任何效能測試**；文中提到的「抽樣 300 次」是統計重複，不是效能量測。

## 1. 德國坦克問題：兩分鐘版本

二戰時盟軍想知道德國每月生產多少坦克。他們發現坦克的序號是從 1 開始連續編的，於是把擊毀或俘獲的坦克序號拿來估總數。設總數是 N，抽到 k 個序號，其中最大的是 m，最常用的不偏估計式是：

```text
N̂ = m + m/k − 1
```

直覺是：最大值 m 通常比真正的 N 小一點，「小多少」可以用樣本的平均間隔 m/k 補回來。維基百科的例子是抽到 19、40、42、60 四個序號：60 + 60/4 − 1 = 74。據維基百科整理，同盟國傳統情報估計德國每月產 1,400 輛，用序號估出來是 246 輛，戰後取得德方生產紀錄是 245 輛。

換成我們的世界：**訂單編號、會員編號、發票序號、工單號、客服案件號，只要是從 1 連續長上去**，對手下十張單、收十張回條，就等於抽到十個樣本。月成長多少、你的訂單量是競爭對手的幾倍，都算得出來。這跟「ID 能不能被猜到」是兩回事——連 ID 都不用猜，只要看樣本。

## 2. 實測 A：連號訂單，被估得多準？

我們在 rocky2 建一張 `orders_plain`，5 萬筆連號（1～50,000）。「洩漏」的方式是從表裡隨機抽 k 筆編號，並用 `setseed(0.20261214)` 固定亂數，結果可重現：

```text
  src  |                       leaked_ids                        |   m   | k  | estimate | true_n
-------+---------------------------------------------------------+-------+----+----------+--------
 plain | {119,639,3564,7598,15559,28997,29768,30515,39818,44766} | 44766 | 10 |    49242 |  50000
```

抽 10 個編號，估出 49,242，真實是 50,000，誤差 1.5%。只看一次可能運氣好，所以我們把「抽 k 個 → 估計」各重複 300 次（同一個 seed）：

```text
  src  |  k  | trials | avg_max_seen | avg_estimate |  p10  |  p50  |  p90  | mean_abs_err_pct
-------+-----+--------+--------------+--------------+-------+-------+-------+------------------
 plain |   5 |    300 |        41693 |        50031 | 36395 | 52812 | 58818 |             13.8
 plain |  10 |    300 |        45762 |        50337 | 44783 | 51308 | 54439 |              6.6
 plain |  20 |    300 |        47602 |        49981 | 46136 | 50708 | 52192 |              3.7
 plain |  50 |    300 |        49022 |        50002 | 48618 | 50297 | 50901 |              1.5
 plain | 100 |    300 |        49516 |        50010 | 49359 | 50173 | 50443 |              0.7
```

兩個觀察：**直接看「最大值」會偏小**（k=20 平均只看到 47,602），但套上公式後，300 次的平均落在 49,981，幾乎等於真值——這就是「不偏」的意思。**樣本越多越準**：抽 100 個，平均誤差不到 1%。

抽樣用的是下面這個小函式（交易、參數都照 rocky2 的習慣寫成 `BEGIN; … COMMIT;` 的腳本，完整腳本見文末）：

```sql
CREATE FUNCTION tank_trials(tbl regclass, k int, trials int)
RETURNS TABLE(trial int, m bigint, est numeric) LANGUAGE plpgsql AS $$
DECLARE g int;
BEGIN
  FOR g IN 1..trials LOOP
    trial := g;
    EXECUTE format('select max(id) from (select id from %s order by random() limit %s) s', tbl, k) INTO m;
    est := m + m::numeric/k - 1;
    RETURN NEXT;
  END LOOP;
END $$;
```

## 3. permuteseq 是什麼？安裝與四個函式

permuteseq 是一個很小的 C 擴充（原始碼只有 334 行），作者 Daniel Vérité，授權是 PostgreSQL 風格的寬鬆授權。README 的定位是：「產生唯一、非連續、看起來隨機的數列，而且不必查詢先前的值」。典型用途是**混淆代理鍵**、產生**不易被猜到或列舉的短碼**：優惠券號、序號、短網址。

安裝就是標準 PGXS。我們直接在 rocky2 編譯，沒有任何編譯警告：

```bash
git clone https://github.com/dverite/permuteseq && cd permuteseq
make PG_CONFIG=/usr/pgsql-19/bin/pg_config
sudo make install PG_CONFIG=/usr/pgsql-19/bin/pg_config
psql -d permuteseq_blog -c "CREATE EXTENSION permuteseq"
```

安裝到 `/usr/pgsql-19/` 的檔案有：`lib/permuteseq.so`、`share/extension/permuteseq.control`、`share/extension/permuteseq--1.2.sql` 與 `permuteseq--1.1.0--1.2.0.sql`，另外因為這台 PG 有 LLVM JIT，還多裝了 `lib/bitcode/permuteseq/permuteseq.bc` 與 `lib/bitcode/permuteseq.index.bc`。要移除，先 `DROP EXTENSION`，再刪掉上述檔案（PGXS 也有 `make uninstall`，我們這次沒有執行）。

它只有四個函式。volatility 是從 `pg_proc` 查出來的，不是猜的：

```text
                      function                      | volatility | strict
----------------------------------------------------+------------+--------
 permute_nextval(oid,bigint)                        | volatile   | t
 reverse_permute(oid,bigint,bigint)                 | volatile   | t
 range_encrypt_element(bigint,bigint,bigint,bigint) | immutable  | t
 range_decrypt_element(bigint,bigint,bigint,bigint) | immutable  | t
```

| 函式 | 做什麼 |
|---|---|
| `permute_nextval(seq regclass, key bigint)` | 取序列的下一個值，並把它在序列的 MINVALUE～MAXVALUE 範圍內排列後回傳 |
| `reverse_permute(seq regclass, value bigint, key bigint)` | 把排列後的值還原成序列原值 |
| `range_encrypt_element(x, min, max, key)` | 不需要序列，直接把 [min,max] 內的 x 排列 |
| `range_decrypt_element(y, min, max, key)` | 上一個的反運算 |

README 的四個範例，我們逐一重跑，**輸出跟 README 一字不差**：

```text
-- CREATE SEQUENCE s MINVALUE -10000 MAXVALUE 15000;  金鑰 123456789012345
permute_nextval:  -545, -8279, 4160, 10528, 581          （前 5 次呼叫）
reverse_permute('s', -545, key)                    = -10000
range_encrypt_element(91919191919, 1e10, 1e11, key) = 83028080992
range_decrypt_element(83028080992, 1e10, 1e11, key) = 91919191919
```

README 是 2016 年寫的，現在在 PG 19.0 上算出完全相同的值，代表至少到目前為止，這個排列在 PG 版本之間沒有變過（但原始碼用的是 PG 內部的 `hash_uint32`，這不是官方保證，後面「注意事項」會再提）。

README 那個 3,001 次呼叫的例子，我們也實際跑了：3,001 個輸出、**3,001 個不重複**，全部落在 [−10000, 15000] 內（最小 −9998，最大 14993）。

## 4. 機制：Feistel 網路加 cycle-walking（照原始碼講）

README 說它是「保留格式的加密」（format-preserving encryption）。讀原始碼 `permuteseq.c` 的 `cycle_walking_cipher()`，流程是：

1. **算區塊大小**：範圍內的元素個數 `interval = max − min + 1`。找最小的 `hsz`，使得 2^(2·hsz) ≥ interval，左右兩半各 hsz 位元。（README 說法是「能容納範圍的最小偶數位元」，同一件事。）
2. **打散金鑰**：把 64 位元金鑰拆成上下各 32 位元，各過一次 PG 內部的 `hash_uint32`，再合回去。這是為了避免有人用只有幾個位元非零的弱金鑰。
3. **Feistel 九輪**：每輪 `R' = L XOR hash(R) XOR hash(子金鑰)`，子金鑰是金鑰上滑動的 hsz 位元視窗。Feistel 的數學性質保證整個變換是**一對一**（排列），解密只要把輪順序反過來。
4. **cycle-walking**：算出來的值如果超過範圍（因為區塊空間比範圍大），就把結果再丟進同一個加密，一直走到落進 [0, interval−1] 為止，最後加回 min。因為每一步都是排列，這樣「只取落在範圍內的點」仍然是排列。原始碼設了 100 萬步的上限，超過會報 `infinite cycle walking prevented`。

計算時用的是「偏移量」（value − min），所以範圍可以是負數，也可以用到完整的 32 位元半區塊。區塊空間最多是範圍的不到 4 倍，所以平均走的步數是個小常數；這是由公式推出來的，我們**沒有量測**。

README 還有一句容易被忽略的話：**同一個輸入、同一把金鑰，換不同範圍，結果可能完全不同**，因為區塊大小跟範圍有關。我們量到的是：

```text
 range_1_to | enc_of_5
------------+----------
      10000 |     7298
      10001 |     7298      -- 同樣 14 位元區塊，結果相同
      16384 |    12058
      16385 |    10582      -- 多了 1，要 16 位元區塊，結果完全不同
      20000 |    10582
    1000000 |    64925
```

10000 與 10001 的區塊一樣大，所以 5 都變成 7298；16384 是剛好 2^14，再多 1 就需要更大的區塊。這個行為在實務上很重要：**範圍一旦上線就不要改**，改了，已經發出去的編號就對不起來。

## 5. 實測 B：排列之後，坦克估計去哪了？

同樣 5 萬筆訂單，我們改用 `permute_nextval` 發編號。序列範圍設 1～1,000,000（預留 20 倍容量），金鑰同樣是 123456789012345：

```sql
CREATE SEQUENCE ord_b_seq MINVALUE 1 MAXVALUE 1000000;
CREATE TABLE orders_perm_b(id bigint PRIMARY KEY);
INSERT INTO orders_perm_b
SELECT permute_nextval('ord_b_seq'::regclass, 123456789012345) FROM generate_series(1,50000);
```

5 萬個編號散在 16～999,996 之間。用同一個 seed 抽 10 個、套同一個公式：

```text
       src       |                               leaked_ids                               |   m    | k  | estimate | true_n
-----------------+------------------------------------------------------------------------+--------+----+----------+--------
 permuted 1..1e6 | {85024,126847,343753,352297,401165,437089,456909,574263,577983,954136} | 954136 | 10 |  1049549 |  50000
```

估出 1,049,549，真實是 50,000。300 次重複的結果如下，再加上兩種對照（範圍剛好是 1～50,000，以及範圍 1～10¹²，後者用 `range_encrypt_element` 直接算）：

```text
  src   |  k  | trials | avg_max_seen | avg_estimate  |      p10      |      p50      |      p90
--------+-----+--------+--------------+---------------+---------------+---------------+---------------
 perm_a |  20 |    300 |        47840 |         50231 |         47820 |         50683 |         52309
 perm_b |   5 |    300 |       817962 |        981553 |        744864 |       1026817 |       1167865
 perm_b |  20 |    300 |       953393 |       1001062 |        941571 |       1014457 |       1045129
 perm_b | 100 |    300 |       990491 |       1000394 |        988120 |       1002863 |       1009091
 perm_c |  20 |    300 | 947893273888 | 995287937581 | 940780893309 | 1004509100030 | 1041505910682
```

![同樣抽 20 個編號：循序 ID 的估計貼著真值，排列後的估計貼著範圍上限](/images/posts/pg19-permuteseq-german-tank-problem/permuteseq-tank-estimates.png)

怎麼讀這張表，才不會誤會：

- **範圍 1～100 萬（perm_b）**：不管抽 5、20 還是 100 個，估計都收斂到約 100 萬，也就是**範圍上限**，跟真實的 5 萬無關。抽越多越「準」，只是越準地指向你當初設的容量。
- **範圍 1～10¹²（perm_c）**：估出約 10¹²，更是無關。
- **範圍剛好 1～50,000（perm_a）**：估計又回到約 5 萬。這不是方法失效，而是**範圍本身等於總量**，攻擊者「估到範圍上限」就等於估到你的總量。這是最容易踩的設計錯誤：**預留的容量要遠大於你實際會用到的量**，而且你得接受「容量」本身是會被推算出來的資訊。

所以更精確的說法是：permuteseq 讓外人**分不出**「發了 5 萬、容量 100 萬」和「發了 90 萬、容量 100 萬」。它藏的是**已使用量**，不是容量。

## 6. 驗證：雙射、範圍、可逆、金鑰

排列最核心的承諾是「一對一」。我們把範圍內**每一個值**都拿去加密再解密（`check_range()` 是腳本裡的小函式）：

```text
  lo_   |  hi_   |    n    | distinct_out | min_out | max_out | roundtrip_bad | fixed_points
--------+--------+---------+--------------+---------+---------+---------------+--------------
      1 |  10000 |   10000 |        10000 |       1 |   10000 |             0 |            0
  -5000 |   4999 |   10000 |        10000 |   -5000 |    4999 |             0 |            0
      0 |  65535 |   65536 |        65536 |       0 |   65535 |             0 |            1
      0 |  65536 |   65537 |        65537 |       0 |   65536 |             0 |            1
 100000 | 100999 |    1000 |         1000 |  100000 |  100999 |             0 |            0
      1 | 1000000 | 1000000 |      1000000 |       1 | 1000000 |             0 |            0
```

六個範圍（含負數範圍、剛好 2^16 與多 1 個、一百萬個值），**輸出個數＝輸入個數＝不重複個數**，最小最大值沒有跑出範圍，解回原值的錯誤是 0。`fixed_points` 是「加密後等於原值」的個數：隨機排列平均預期約 1 個，這裡是 0 或 1，符合預期。

「洗得夠不夠亂」，我們只做了幾項簡單檢查，**不是統計檢定**。1～10,000 的範圍裡，相鄰兩個輸入的輸出剛好差 1 的只有 3 組，上升與下降的步數是 4,932 比 5,067。前 10 個輸出是：

```text
 i  | enc          i  | enc
----+------      ----+------
  1 | 4191         6 | 7188
  2 | 1429         7 | 7051
  3 | 5236         8 |  747
  4 | 2236         9 | 4043
  5 | 7298        10 | 6656
```

**換金鑰**：同一個範圍 1～10,000，金鑰 K1 對 K2，10,000 個位置裡只有 2 個位置碰巧相同（隨機排列的預期約 1 個）；K3 只比 K1 大 1，結果完全不同（0 個位置相同），而且每個金鑰輸出都是 10,000 個不重複的值。

![範圍 1～10,000 的一對一換位與驗證結果](/images/posts/pg19-permuteseq-german-tank-problem/permuteseq-range-mapping.png)

**非常大的範圍**：每個範圍取 200 個均勻分布的點檢查（範圍內、不重複、可還原）：

```text
        lo_         |         hi_          | sample | out_of_range | distinct_out | roundtrip_bad
--------------------+----------------------+--------+--------------+--------------+---------------
                  1 |           4294967296 |    200 |            0 |          200 |             0
                  1 |        1099511627776 |    200 |            0 |          200 |             0
                  1 |  4611686018427387904 |    200 |            0 |          200 |             0
                  0 |  9223372036854775807 |    200 |            0 |          200 |             0
 -9223372036854775808 | 9223372036854775806 |    200 |            0 |          200 |             0
 -9223372036854775808 | 9223372036854775807 |    200 |            0 |            4 |           199
```

最後一列就是我們踩到的邊界：**整個 bigint 範圍（2^64 個值）無法使用**，200 個點只得到 4 個不同輸出，199 個還原不回來。差一個元素的 [−2^63, 2^63−2]（2^64−1 個值）就是正常的。原始碼裡是 `interval = maxval − minval + 1` 這行，整個 64 位元範圍剛好溢位成 0；我們只做到「現象加原始碼對照」的推測，沒有改程式驗證。README 說它「用 2^64 個元素跟用一千個一樣有效率」，實務上沒有人會用整個 bigint 範圍當序號，所以這是個**文件與邊界**的小提醒，不是會咬到一般用法的問題。我們**還沒有回報**給作者。

## 7. 搭配序列使用：行為與坑

實務上最常用的是 `permute_nextval`。以下是我們用 3、4、5 個值的小序列測出來的行為：

| 情境 | 實測結果 |
|---|---|
| 序列只有 3 個值（MIN 1、MAX 3） | `permute_nextval` 直接報 `sequence too short to encrypt.` |
| 序列有 4 個值 | `permute_nextval` 可以用，連呼叫 4 次得到 {1,2,3,4}（排列後恰好等於原順序） |
| 同一個 4 值序列，呼叫 `reverse_permute` | 報 `sequence too short to decrypt.` |
| 序列有 5 個值 | 排列後輸出 1,5,3,4,2；`reverse_permute(…, 1, key)` 回 1 |
| 超過範圍的值 | 報 `value out of sequence bounds.` |
| 序列加 CYCLE，呼叫 10 次（5 個值） | 輸出 1,5,3,4,2,1,5,3,4,2，**第二輪原樣重複** |
| 序列用完 | 報的是 PG 本身的 `nextval: 已達到序列 … 的最大值`，不是 permuteseq 的訊息 |

三件事值得講：

1. **`permute_nextval` 與 `reverse_permute` 的最小範圍檢查不同。**原始碼裡前者要求「max − min ≥ 3」（4 個值），後者要求「max − min ≥ 4」（5 個值）。所以 4 個值的序列可以發號卻不能還原。README 沒寫這點；實務上沒人會用這麼小的序列，但知道有這個落差就不怕。
2. **不要對 CYCLE 序列用它。**排列是固定的，循環後編號會整批重複，唯一性就沒了。
3. **回滾的呼叫不會把編號還給你。**這是序列本身的性質，permuteseq 不改變它。我們實測：在被回滾的交易裡呼叫一次得到 39；下一個交易的呼叫得到 32，`reverse_permute` 還原出來是 2——原值 1 已經被吃掉了。所以排列後的編號一樣會有「洞」，不要拿它當「連續無縫」的單據號。

另外 README 沒提到、但原始碼在 PG 16 以後多了權限檢查：我們用一個只有序列 `USAGE` 權限的角色呼叫 `permute_nextval`，成功；完全沒有任何權限的角色，permute_nextval 與一般的 `nextval` 一樣報「權限不足」。也就是說，不需要另外給 SELECT／UPDATE。

## 8. 金鑰怎麼管：把它放在應用程式碰不到的地方

排列的安全性完全繫於金鑰（README：「同一把金鑰＝可重現的同一個排列」）。如果每次呼叫都把金鑰當字面值寫進 SQL，它就會出現在應用程式的程式碼、連線池的日誌，以及 `pg_stat_statements` 之類記錄語句的地方（這一點我們沒有實測，是對照 PG 一般行為的提醒）。

比較穩的做法之一，是把金鑰放進只有擁有者讀得到的表，用 `SECURITY DEFINER` 函式包起來，應用程式的角色只能呼叫函式。我們實測了這個做法：

```sql
CREATE TABLE app_secret(name text PRIMARY KEY, k bigint NOT NULL);
REVOKE ALL ON app_secret FROM PUBLIC;
INSERT INTO app_secret VALUES ('order_id', 123456789012345);

CREATE FUNCTION public_id(i bigint) RETURNS bigint LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$ SELECT range_encrypt_element(i, 1, 999999999, k) FROM app_secret WHERE name = 'order_id' $$;
CREATE FUNCTION internal_id(p bigint) RETURNS bigint LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$ SELECT range_decrypt_element(p, 1, 999999999, k) FROM app_secret WHERE name = 'order_id' $$;
REVOKE EXECUTE ON FUNCTION public_id(bigint), internal_id(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public_id(bigint), internal_id(bigint) TO permu_app;
```

用沒有金鑰權限的角色 `permu_app` 跑：

```text
 id | public_id |  item
----+-----------+--------
  1 | 329561877 | item-1
  2 | 741997745 | item-2
  3 |  79439064 | item-3

app_role_reads_key:  ERROR: 對資料表 app_secret 的權限不足
round_trip_of_12345: OK: 12345
```

這個做法讓「內部」用連續的 `bigserial` 主鍵（索引友善、關聯簡單），對外才露出排列後的編號，用 `internal_id()` 還原後仍然可以走主鍵索引：

```text
 Index Scan using orders_pkey on orders
   Index Cond: (id = internal_id('639268717'::bigint))
```

這裡的取捨：函式是 STABLE（要查金鑰表），不是 IMMUTABLE，所以**不能**直接拿來建「運算式索引」；上面這種「內部主鍵＋對外轉換」比較自然。另外 `pg_proc` 裡看得到函式本文，但金鑰不在函式本文裡，在受保護的表裡。

**金鑰輪替**要想清楚：排列是確定性的，換金鑰＝整個對應全部改變，已經發給客戶的編號會全部對不上。如果有輪替需求，要把「對外編號」也存起來，或接受兩把金鑰並存的過渡期；不要天真地以為可以像換密碼一樣換掉。

## 9. 跟其他做法比一比

| 做法 | 長度 | 洩漏什麼 | 唯一性 | 備註 |
|---|---|---|---|---|
| 連號 `bigserial` | 短 | 總量、成長速度（本文實測 3.7% 誤差） | 保證 | 最簡單 |
| `permute_nextval` | 跟範圍一樣短（範圍 1～999,999,999 最多 9 位數） | 容量（範圍上限），不洩漏已用量 | **保證**（數學上的排列） | 要管金鑰；範圍固定；不是密碼學強度 |
| UUIDv4 | 36 字元 | 無 | 機率上唯一 | 太長，沒辦法口頭報 |
| UUIDv7 | 36 字元 | **建立時間**；時間序 | 機率上唯一 | 索引友善 |
| 隨機數加重試 | 自選 | 無 | 靠唯一索引重試 | 範圍用得越滿越慢 |
| Hashids 類的編碼 | 短 | 依函式庫而定（本文沒測） | 保證 | 多半是可逆的編碼，保證各有不同 |

我們在 rocky2 實測了幾項（不是效能，是行為與數量）：

- **PG 19.0 有內建的 `uuidv4()` 與 `uuidv7()`**，不用擴充。UUIDv7 把時間戳放在前面，`uuid_extract_timestamp(uuidv7())` 回 `2026-12-14 07:36:06.056+08`，剛好是這個查詢跑的時間；UUIDv4 回 NULL。**UUIDv7 不是「完全不洩漏」，它洩漏的是時間，不是總量。**
- **隨機加重試的碰撞**：從 100 萬裡隨機抽 5 萬個，重複了 1,213 次；生日問題的期望值 5 萬×49,999÷2÷100 萬 ≈ 1,250。如果範圍要用滿（5 萬格填 5 萬個），期望要抽約 **569,850 次**（優惠券機制那種「剩下沒幾個」的情況就是這樣變慢的）。README 的說法也是一樣：只有在實際抽出的數量遠小於範圍時，這個做法才行得通。
- 排列後的編號可以用十六進位字串縮短：範圍 1～999,999,999 內的值轉 `to_hex()` 最多 8 個字元（本次例子是 8 個），UUID 則是 36 個字元。

README 也提到，如果你要的是「強的 64 位元 Feistel 加密」，可以改用基於 XTEA 的 cryptint 擴充；我們這次**沒有測 cryptint**。

## 10. 注意事項與坦白（含 README 對照）

作者 README 自己就寫得很誠實：「**這個洗牌效果比不上密碼學強度的隨機**」，原因是 64 位元金鑰與縮小的輸出空間太小，而且「沒有經過專業密碼學家審查的程式，一般應當假設它不夠強」。我們的實測也只能證明它是正確的排列，**不能證明它抗攻擊**。

我們把「手冊與實測的落差」整理成一張表：

| # | README／原始碼的說法 | 實測 |
|---|---|---|
| D1 | 排列後保證落在原範圍、唯一 | 對 6 個範圍全驗證：成立。整個 bigint 範圍（2^64 值）例外：只得到 4 種輸出，還原失敗 |
| D2 | README 沒寫最小範圍 | `permute_nextval` 要 ≥ 4 個值，`reverse_permute` 要 ≥ 5 個值；`range_encrypt_element` 完全沒檢查，1 個值也能跑（範圍 1～2 時兩個值都原樣不變，是恆等排列） |
| D3 | 「同一範圍、同一金鑰，輸出序列固定」 | 成立；README 範例在 PG 19.0 逐字重現 |
| D4 | 「不同範圍可能有完全不同的結果」 | 成立：10000 與 10001 相同、16384 與 16385 不同 |
| D5 | 版本：Makefile／META.json 寫 1.2.2 | `.control` 的 default_version 是 1.2，資料庫裡看到的是 1.2。不是 bug，只是別拿 1.2.2 去對 `pg_extension` |
| D6 | 「小範圍、少量元素」 | 範圍 1～5 裡有 3 個固定點，排列幾乎沒有打亂效果。**小範圍不要期待有保密效果** |

幾個必須記住的限制：

1. **不是加密工具。**要保護的是「分不出總量」這種輕度的資訊洩漏，不是機密資料。金鑰洩漏，所有編號可以全部還原；而且若攻擊者能同時拿到很多「原值與排列後值」的配對，這種未經審查的設計能撐多久，沒有人保證。
2. **範圍要一次想好**，容量要遠大於實際用量，上線後不改。
3. **每個序列、每張表用不同的金鑰**。相同範圍加相同金鑰會得到相同的排列，兩張表就會互相對得起來。
4. **其他管道一樣會洩漏。**分頁筆數、「共 N 筆」、未消號的間隙、統計報表、客服電話裡說的「今天第幾單」，都不會因為編號排列而消失。本文只處理「從編號本身估總量」這一個管道。
5. 依賴 PG 內部的 `hash_uint32`：README 在 2016 年的範例輸出在 PG 19.0 還原得出來，是好現象，但這是實測結果，不是承諾；PG 大版本升級（尤其是邏輯複製到新版、或 `pg_upgrade` 之後）後，建議拿一組已知值驗一次。
6. 這篇是**功能驗證**，沒有做任何效能測試。README 說的「近乎常數時間」我們沒有量。

## 11. 什麼時候該用、什麼時候不該用

**適合：**

- 對外露出的編號不想洩漏量（訂單號、會員號、案件號），內部仍然想用連號主鍵。
- 優惠券、序號、短碼要「短、唯一、不易列舉」，並且不想維護一張「已用過」的表。
- 需要可還原（知道金鑰就能從外部編號回到內部連號）的混淆。

**不適合：**

- 需要真正的保密或防偽（用 HMAC、簽章或 UUID＋隨機數）。
- 需要連續無縫的單據號（法規要求的發票字軌、傳票號）：排列後的編號有洞，而且連續性本來就是這類編號的目的。
- 範圍會長大或不確定：範圍一改，所有舊編號全部對不上。
- 範圍很小（只有幾十、幾百個值）：打亂效果很弱。

## 重現方式：在你自己的 PG 19 上跑一遍

整套驗證是一個 SQL 檔，一次跑完，腳本內每一段都包 `BEGIN; … COMMIT;`——rocky2 的 `~/.psqlrc` 刻意把 AUTOCOMMIT 關掉，我們不用 `psql -X` 去繞過它，而是養成明確寫交易的習慣：

```bash
createdb permuteseq_blog
psql -d permuteseq_blog -c "CREATE EXTENSION permuteseq"
psql -d permuteseq_blog -f permuteseq_demo.sql 2>&1 | tee permuteseq-demo-$(date +%Y%m%d-%H%M%S).log
```

抽樣用 `setseed(0.20261214)` 固定亂數，同版本的 PG 上抽樣結果應該一致；不同版本的亂數實作若有不同，個別估計值可能不同，但平均誤差的趨勢會一樣（抽越多越準；循序 ID 準、排列後 ID 指向範圍上限）。

## 12. 連結與資料來源

- permuteseq 原始碼與 README：[github.com/dverite/permuteseq](https://github.com/dverite/permuteseq)（作者 Daniel Vérité，PostgreSQL 授權）
- 德國坦克問題：[維基百科 German tank problem](https://en.wikipedia.org/wiki/German_tank_problem)
- 專欄上一篇：[PG extension 專欄｜icu_ext](/posts/pg19-icu-ext-roc-era-chinese-numerals/)（同一位作者的另一個擴充；該文第 13 節有我們追到的 `icu_transforms_list()` 名稱殘缺原因與回報連結）
- 本文驗證腳本與紀錄：rocky2 的 `/rustboy/permuteseq-blog/`，2026-12-14 07:35:56 起一次跑完，輸出全部取自該次紀錄；邊界補測在 07:36:39 的第二支腳本。

*Verified 2026-12-14 · rocky2 · PostgreSQL 19.0 · permuteseq 1.2（commit 117ebe5）· 功能驗證，無效能測試。*
