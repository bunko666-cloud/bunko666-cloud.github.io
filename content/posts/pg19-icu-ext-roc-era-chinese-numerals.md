---
title: "PG extension 專欄｜icu_ext：把民國年、和暦、農曆、國字大寫金額與筆畫排序，直接搬進 PostgreSQL 19 的 SQL"
date: 2026-12-14T06:50:00+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "icu_ext", "ICU", "民國曆", "日本年號", "國字大寫", "排序規則", "Oracle 26ai", "實機實測"]
categories: ["資料庫實戰"]
summary: "會計要開支票，資料庫存的是 101000，支票上卻要寫「新臺幣壹拾萬零壹仟圓整」；政府表單要民國年、日本客戶的請款單要令和、姓名清冊要照筆畫排。icu_ext 把 ICU 的日期格式、數字拼讀與字元轉換做成 PostgreSQL 的 SQL 函式。前半篇用白話講這些需求與做法；後半篇給工程師：同一天五種曆法、民國 10～35 年被推後 100 年的解析陷阱、國字大寫的臺灣寫法與交叉檢查、icu_transforms_list() 名稱殘缺的原因與 upstream 回報，以及 Oracle 26ai 對照（取自先前驗證）。"
---

![資料庫存的是 101000，支票上卻要寫「新臺幣壹拾萬零壹仟圓整」](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-story.png)

## 支票上的「壹拾萬零壹仟圓整」

會計月底要開一張支票，金額是 101,000 元。資料庫裡存的就是 `101000` 這個數字，但支票上不能只寫「101000」：為了防止有人塗改，要寫成「**新臺幣壹拾萬零壹仟圓整**」。日期也一樣，支票與合約上常寫成「民國壹佰壹拾伍年拾貳月拾肆日」。

類似的需求到處都是。政府機關和銀行的表單要寫「民國115年12月14日」，不是「2026-12-14」。做日本客戶的系統，請款單要寫「令和8年12月14日」，而且要知道 2019 年 4 月 30 日還是平成、5 月 1 日就換成令和。一份姓名清冊，大家習慣照**筆畫**排，不是照電腦內部的編碼排。

這些「換一種寫法」的事，過去常常交給程式去一個一個拼字串：自己算民國年、自己寫大寫轉換、自己處理年號。每套系統各寫一份，結果常常不一致。

我以前常在課堂上介紹各種 PostgreSQL extension，這篇是這個「PG extension 專欄」的一篇：**icu_ext**。同系列的下一篇是同一位作者 Daniel Vérité 的 [permuteseq：流水號會洩漏你的訂單量](/posts/pg19-permuteseq-german-tank-problem/)。這篇的前半段，不寫程式的人也看得懂；後半段「給工程師的深入篇」，才是硬派的實測。

## icu_ext 是什麼

**ICU**（International Components for Unicode）是一套國際通用的函式庫，專門處理各國語言的文字：怎麼寫日期、怎麼讀數字、怎麼排序。資料來自 Unicode 的語系資料庫 CLDR。PostgreSQL 本體只用 ICU 來做排序與比較；日期格式、數字拼讀這些，要靠 **icu_ext** 把它們包成 SQL 函式。

好處是：**同一份 SQL、同一個 ICU 版本，報表、匯出、BI 工具看到的結果一致**，不必每套程式各寫一份。

最短的用法長這樣：只要在語言後面加上「用哪一種曆法」，同一個日期就換了寫法。

```sql
SELECT icu_format_date(date '2026-12-14', '{full}', 'zh_TW@calendar=roc');
```

```text
民國115年12月14日 星期一
```

![同一天五種曆法：公曆、民國、日本年號、農曆、佛曆](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-five-calendars.png)

同一天 `2026-12-14`，只換曆法設定，就得到五種寫法：公曆「2026年12月14日 星期一」、民國「民國115年12月14日 星期一」、日本年號「令和8年12月14日月曜日」、農曆「2026丙午年冬月初六 星期一」、佛曆「佛曆2569年12月14日星期一」。

### 大寫金額：還差「兩刀」

支票上的大寫金額稍微麻煩一點。ICU 本身會把數字讀成財務用的大寫，但跟臺灣票據習慣差兩處：

- 10 會寫成「拾」，臺灣的金額要寫「**壹**拾」，防止被改成別的數字。
- 跨「萬」「億」時，中間的「零」常常漏掉：101,000 會寫成「拾萬壹仟」，而不是「壹拾萬零壹仟」。

所以我們補了一個很小的輔助擴充 **icu_rbnf0**（約 70 行），讓 SQL 能指定 ICU 的「財務大寫」規則，再補上這兩處臺灣規則。結果就是開頭那張支票上的「新臺幣壹拾萬零壹仟圓整」。

### 三個要先知道的事

- **日期轉成文字很安全，文字轉回日期才是坑。**把「民國10年1月1日」這種字串轉回日期時，會被悄悄推後 100 年，變成 2021 年。匯入外部資料時要特別小心，後半篇有解法。
- **民國年不會自動寫「元年」。**ICU 寫的是「民國1年」，要「民國元年」得自己補一個小規則。
- **ICU 版本會影響結果。**作業系統更新可能換掉 ICU，農曆、年號、排序的細節都可能跟著變。

### 什麼時候該用

**適合：**民國年、和暦、農曆的報表與單據；大寫日期與金額；外部匯入的民國年、年號字串清洗（搭配防呆）；需要依曆法做月、年加減的場合。

**注意：**資料表欄位仍用 PostgreSQL 原生的日期型別，icu_ext 只放在輸出入那一層；古代日期（1582 年以前）不要用 ICU 來顯示。

讀到這裡，一般讀者已經可以收工了。想看實測細節的，往下讀。

---

## 給工程師的深入篇

> **驗證環境**：Rocky Linux 10.3、PostgreSQL 19.0、ICU 74.2（Unicode 15.1）、icu_ext 1.11、icu_rbnf0 0.1。2026-12-14 實機驗證。這次**只做功能驗證，沒有做效能測試**。Oracle 26ai 的對照取自 2026-12-06 的第一次完整驗證，這次沒有重跑，文中會標示。

![本篇重點一覽：民國曆報表、日本年號、國字大寫金額、筆畫／注音排序](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-hero.png)

### 1. 三個觀念：locale、calendar、numbers

icu_ext 用 PGXS 編譯（需要 PostgreSQL 的開發套件與 libicu 開發套件），每個資料庫各自 `CREATE EXTENSION icu_ext;`。

locale 字串由三塊組成：

| 觀念 | 管什麼 | 寫在 locale 字串的哪裡 |
|---|---|---|
| **locale** | 語言與地區：月份、星期、紀元名稱怎麼寫 | `zh_TW`、`ja_JP`、`zh_CN` |
| **calendar** | 曆法：公曆、民國、日本年號、農曆、佛曆 | `@calendar=roc`、`japanese`、`chinese`、`buddhist` |
| **numbers** | 數字系統：阿拉伯數字、漢字、國字大寫 | `numbers=hantfin`（繁體財務＝國字大寫） |

ICU 接受傳統的 `zh_TW@calendar=roc;numbers=hantfin`，以及 BCP 47 的 `zh-TW-u-ca-roc-nu-hantfin`，實測兩者輸出完全相同（比較結果 `true`）。本文一律用 `@` 寫法，跟 icu_ext 手冊一致。

> **別依賴預設 locale。** `icu_default_locale()` 由伺服器啟動時的環境決定：這次是 `zh_TW`（zh_TW.UTF-8 環境啟動），12 月 6 日在另一台以 C.UTF-8 啟動的 Rocky Linux 上是 `en_US_POSIX`。所以每次呼叫都明確傳 locale。

### 2. 民國曆與日本年號的邊界

同一天五種曆法如上圖。民國曆的邊界與「元年」：

```text
日期        | ICU 原樣            | 補「元年」後
1911-12-31  | 民國前1年12月31日   | 民國前1年12月31日
1912-01-01  | 民國1年1月1日       | 民國元年1月1日
2011-01-01  | 民國100年1月1日     | 民國100年1月1日
2026-12-14  | 民國115年12月14日   | 民國115年12月14日
```

**ICU 的民國曆永遠寫「民國1年」**（CLDR 只為日本年號定義了元年的寫法）。要「民國元年」，用規則式 `^民國1年` 只改開頭：

```sql
CREATE FUNCTION roc_format(d date) RETURNS text LANGUAGE sql STABLE AS $$
  SELECT regexp_replace(icu_format_date(d, 'Gy年M月d日', 'zh_TW@calendar=roc'),
                        '^民國1年', '民國元年')
$$;
```

日本年號（pattern `Gy年M月d日`，locale `ja_JP@calendar=japanese`）：

```text
1912-07-30 | 大正元年7月30日
1926-12-25 | 昭和元年12月25日
1989-01-08 | 平成元年1月8日
2019-04-30 | 平成31年4月30日
2019-05-01 | 令和元年5月1日
```

日本年號的「元年」由 pattern 決定：紀元字母 `G` **緊接** `y` 時，第 1 年寫「元」。2019-05-01 實測：`Gy年` 得到「令和元年」，`GGGGy` 得到「令和1」，`y` 得到「1」。三個坑：

1. **Java 舊寫法 `ja_JP_TRADITIONAL` ICU 不認得**，輸出只是西曆 `2019年5月1日`。一律用 `@calendar=japanese`。
2. **`numbers=jpan` 不轉年號年**：`令和8年十二月十四日`，月日變漢數字，年號年還是阿拉伯數字。
3. **時區**：`icu_format_datetime` 用 session 的時區。令和元年的第一秒（東京 2019-05-01 00:00），台北時區看到的是「平成31年4月30日 23:00」，東京時區是「令和元年5月1日 0:00」。處理日本資料，先 `SET TIME ZONE 'Asia/Tokyo'`，或用 `date` 型別。

### 3. 農曆、閏月與春節

農曆用 `calendar=chinese`。用 `U年MMMd` 看閏月（2025 年有閏六月）：2025-06-24 是「乙巳年五月29」，2025-07-25 是「乙巳年閏六月1」，2026-02-17 是「丙午年正月1」。反過來，把「正月 1 日」的西元日期找出來，就是**春節**：

```sql
SELECT d::date FROM generate_series(date '2026-01-01', date '2028-12-31', interval '1 day') g(d)
WHERE icu_format_date(d::date, 'MMMd', 'zh_TW@calendar=chinese') = '正月1';
-- 2026-02-17 / 2027-02-07 / 2028-01-26
```

### 4. 解析：這才是真正的坑

**陷阱一：民國 10～35 年被推後 100 年。**ICU 對「兩位數的年」套用**世紀視窗**（以今天為準，約前 80 年～後 20 年），民國年也不例外。2026 年執行：

```text
民國9年1月1日   Gy年M月d日    | 1920-01-01   ✓（一位數不套視窗）
民國10年1月1日  Gy年M月d日    | 2021-01-01   ✗ 應為 1921
民國35年1月1日  Gy年M月d日    | 2046-01-01   ✗ 應為 1946
民國99年1月1日  Gy年M月d日    | 2010-01-01   ✓
民國10年1月1日  Gyyy年M月d日  | 1921-01-01   ✓ 解法
民國35年1月1日  Gyyy年M月d日  | 1946-01-01   ✓ 解法
```

**結果會隨「今年」改變**，明年同一個查詢可能得到不同的答案。**解法：pattern 寫 `Gyyy`**（三個 y＝年至少三位、不套視窗）。

**陷阱二：預設寬鬆（lenient）。**

```text
平成31年5月1日         | 2019-05-01   （平成只到 4 月 30 日，照收）
平成32年1月1日         | 2020-01-01   （平成沒有 32 年，照收）
2026/12/14 多餘的字    | 2026-12-14   （尾巴雜訊被忽略）
民國115年2月30日       | ERROR: udat_parse failed: U_PARSE_ERROR
民國元年1月1日         | ERROR: udat_parse failed: U_PARSE_ERROR
```

icu_ext 的手冊說 `icu_parse_date` 要「strictly match」，實測尾端多餘字被忽略、年號超過期間會自動滾動，而且沒有提供關掉寬鬆解析的參數。

**陷阱三（也是解法）：解析 → 反格式化 → 比對。**解析出日期後，用標準 pattern 格式化回去，跟（正規化過的）原字串一字不差才接受。包成函式 `parse_roc_date`（全形轉半形、去空白、補元年、用 `Gyyy`）：

```text
民國115年12月14日          | 2026-12-14
民國元年1月1日             | 1912-01-01
民國10年1月1日             | 1921-01-01
民國１１５年１２月１４日    | 2026-12-14   （全形數字）
民國115年12月14日 多餘     | ERROR: 不是合法的民國日期：…（解析成 2026-12-14，反格式化為 民國115年12月14日）
民国115年12月14日          | ERROR（簡體「民国」拒收，是業務決定）
```

核心就是：`d := icu_parse_date(t, 'Gyyy年M月d日', 'zh_TW@calendar=roc'); back := icu_format_date(d, 'Gy年M月d日', 'zh_TW@calendar=roc'); IF back <> t THEN RAISE EXCEPTION ...`。實務上的清洗流程：正規化（`icu_transform(s, 'Fullwidth-Halfwidth')` 實測把「２０２６年１２月１４日」轉成「2026年12月14日」）→ 用 `Gyyy` 解析 → 反格式化比對 → 失敗的列用例外處理轉成 NULL 或寫進隔離表，不要中斷整批 → 進資料表的欄位用原生 `date`。**匯入外部資料請用這種防呆，不要直接 cast。**

### 5. icu_date 型別與設定參數

icu_ext 提供 `icu_date`、`icu_timestamptz`、`icu_interval` 三個型別，輸入輸出格式由 `icu_ext.locale`、`icu_ext.date_format`、`icu_ext.timestamptz_format` 決定：

```sql
BEGIN;
SET LOCAL icu_ext.locale = 'zh_TW@calendar=roc';
SET LOCAL icu_ext.date_format = 'Gy年M月d日';
SELECT '2026-12-14'::date::icu_date::text;        -- 民國115年12月14日
SELECT '民國115年12月14日'::icu_date::date;        -- 2026-12-14
COMMIT;
```

- **手冊寫的 `icu_ext.timestamp_format` 不存在**，設定它會得到 `ERROR: invalid configuration parameter name`；實際叫 `icu_ext.timestamptz_format`。
- `icu_date = date` 會報 `operator is not unique`，要寫 `d::date = date '…'`。
- `'25 months'::icu_interval` 是 `25 mons`，不會像內建 interval 換成 `2 years 1 mon`，因為「一年幾個月」依曆法而定。
- **月份加減依曆法算**：locale 設成農曆，2026-12-14（冬月初六）加 1 個月得到 `丙午年臘月6`（西元 2027-01-13）；PostgreSQL 內建 `date + interval '1 month'` 永遠是公曆，得到 2027-01-14，**差一天**。
- 建議：資料表欄位仍用原生 `date`／`timestamptz`，icu 型別只放在輸出入層，並用 `SET LOCAL` 包在交易裡。

### 6. numbers=：國字大寫日期

`numbers=` 改變日期裡的數字。同一個民國日期、pattern `GGGGy年M月d日`：`hantfin` 得到「民國壹佰壹拾伍年拾貳月拾肆日」，`hanidec` 得到「民國一一五年一二月一四日」，`fullwide` 得到「民國１１５年１２月１４日」。支票、合約上的**大寫日期**直接用 `zh_TW@calendar=roc;numbers=hantfin`。注意 ICU 在日期大寫裡把 14 寫成「**拾**肆」，不寫「壹拾肆」；日期可以，金額就不行。

### 7. 數字拼讀（RBNF）與 icu_rbnf0

icu_ext 的 `icu_number_spellout` 背後是 ICU 的 RBNF（Rule-Based Number Format）：`1234` 在 zh_TW 是「一千二百三十四」。問題是：每個語系有好幾組**規則集**（一般讀法、年份、序數、財務大寫），而 `icu_number_spellout` **只會用預設規則集**，`numbers=hantfin` 也沒用，所以 icu_ext 本身寫不出「壹仟貳佰參拾肆」。

我們補的小輔助擴充 **icu_rbnf0** 只提供兩個函式：`icu_rbnf_rulesets(locale)` 列出公開規則集，`icu_rbnf_format(n numeric, locale, ruleset)` 依指定規則集拼讀。核心三步：開 RBNF 格式器 → 換規則集 → 用 `formatDecimal` 拼讀（傳 numeric 的十進位字串，大數與小數才不受浮點誤差影響）。

```text
zh_TW 2026 / numbering-year       | 二〇二六
zh_TW 2026 / numbering            | 二千零二十六
zh_TW 2026 / cardinal-financial   | 貳仟零貳拾陸
zh_TW 2026 / ordinal              | 第二千零二十六
```

同一個數字 1234567890123 的財務規則集，**臺灣用「參」，香港與中國用「叁」，日本用「参」**：zh_TW 是「壹兆貳仟參佰肆拾伍億陸仟柒佰捌拾玖萬零壹佰貳拾參」。小提醒：**不要用繁簡轉換去「修」大寫字**，`icu_transform('叁', 'Hans-Hant')` 得到的是「叄」（U+53C4），不是臺灣用的「參」。

### 8. 國字大寫金額：ICU 先寫，臺灣規則補兩刀

![國字大寫金額流程：切四組、ICU 財務規則集、補臺灣規則、加單位](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-twd-upper-flow.png)

```text
數字       | ICU 直接輸出         | 補規則後
10         | 拾                   | 壹拾
101000     | 拾萬壹仟             | 壹拾萬零壹仟
100010000  | 壹億壹萬             | 壹億零壹萬
1001000000 | 拾億壹佰萬           | 壹拾億零壹佰萬
```

做法是**以「萬」為一組**，把 0～9999 的每一組交給 ICU（組內的零 ICU 是對的），組與組之間自己處理：

```text
for i in 1..4 loop                                   -- 兆、億、萬、個 四組
  g := (trunc(n / (10000::numeric ^ (4 - i))) % 10000)::int;
  if g = 0 then if started then pending := true; end if; continue; end if;   -- 整組是 0：欠一個零
  t := icu_rbnf_format(g, 'zh_TW', '%spellout-cardinal-financial');          -- ICU 寫這一組
  t := regexp_replace(t, '(^|[^壹貳參肆伍陸柒捌玖])拾', '\1壹拾', 'g');      -- 規則 1：拾 → 壹拾
  if started and (pending or g < 1000) then s := s || '零'; end if;          -- 規則 2：跨組補零
  s := s || t || units[i];  started := true;  pending := (g % 10 = 0);
end loop;
```

再包一層處理圓角分（四捨五入到分；沒有角分寫「整」；不足一圓不寫「零圓」；負數加「負」）：

```text
0                | 新臺幣零圓整
0.05             | 新臺幣伍分
1234.56          | 新臺幣壹仟貳佰參拾肆圓伍角陸分
101000           | 新臺幣壹拾萬零壹仟圓整
120300405.6      | 新臺幣壹億貳仟零參拾萬零肆佰零伍圓陸角整
-88.8            | 負新臺幣捌拾捌圓捌角整
0.995            | 新臺幣壹圓整
9999999999999999 | 新臺幣玖仟玖佰玖拾玖兆玖仟玖佰玖拾玖億玖仟玖佰玖拾玖萬玖仟玖佰玖拾玖圓整
```

注意 `0.995` 先四捨五入成 1.00 才拼，所以是「壹圓整」。

**怎麼知道補的規則沒錯？**三件事交叉檢查：

- 另外寫一個**完全不用 ICU**、逐位數掃描 16 位數字的版本，跟「ICU＋補規則」版比對：**1～20,000 全部、再加固定種子的 5,000 筆 0～1e16 隨機整數，不一致 0 筆**，上限 9999999999999999 也相同。
- 1～20,000 之中，ICU 原樣與臺灣寫法**只有 10～19 這 10 個數字不同**（拾→壹拾）；拿掉臺灣規則後與 ICU 完全相同（不同筆數 0），證明只改了這兩件事。
- 2026-12-06 第一次驗證時，另用 Rust 獨立實作對 25,040 筆（資料集 40 筆＋整數 25,000 筆）比對，0 筆不一致（這次沒有重跑 Rust）。

### 9. 排序、搜尋與字形

**中文排序不需要 icu_ext**，PostgreSQL 的 ICU collation 本身就能做筆畫、注音、拼音排序。20 個常見姓氏：

```sql
CREATE COLLATION zh_stroke (provider = icu, locale = 'zh-TW-u-co-stroke');
SELECT string_agg(n, ' ' ORDER BY n COLLATE zh_stroke) FROM names;
```

```text
筆畫 zh-TW-u-co-stroke | 丁 王 吳 李 林 洪 張 許 郭 陳 曾 黃 楊 劉 歐陽 蔡 鄭 蕭 賴 謝
注音 zh-TW-u-co-zhuyin | 丁 賴 李 劉 林 郭 黃 洪 謝 蕭 許 張 鄭 陳 蔡 曾 歐陽 楊 吳 王
拼音 zh-CN-u-co-pinyin | 蔡 曾 陳 丁 郭 洪 黃 賴 李 林 劉 歐陽 王 吳 蕭 謝 許 楊 張 鄭
內建 "zh-Hant-TW-x-icu"| 丁 王 吳 李 林 洪 張 許 郭 陳 曾 黃 楊 劉 歐陽 蔡 鄭 蕭 賴 謝   （＝筆畫）
```

**PG 19 的目錄欄位**已經改名，舊文章寫的 `colliculocale`、`daticulocale` 會報錯 `column "colliculocale" does not exist`，要用 `colllocale`、`datlocale`。

非決定性 collation 可在比較時忽略差異：`さくら = サクラ`、`サクラ = ｻｸﾗ`（level2）都是 `true`。但 `臺灣 = 台灣`、`台湾 = 台灣`（level1）是 `false`：**ICU collation 不會把異體字（臺／台）或繁簡視為相同**，要做「臺台不分」的搜尋，請另存正規化欄位。

字形轉換 `icu_transform`：`Hant-Hans` 把「臺灣民國一百一十五年」轉成「台湾民国一百一十五年」；`Hans-Hant` 把「台湾」轉成「台灣」（不會變回「臺」）；`Han-Latin` 把「令和八年」轉成「lìng hé bā nián」（國語拼音，不是日文讀音）。

### 10. 手冊與實測的落差，以及 icu_transforms_list() 的原因

| # | 手冊／常見說法 | 實測（2026-12-14） |
|---|---|---|
| M1 | `icu_parse_date` 要 strictly match | 尾端多餘字被忽略、年號超過期間自動滾動（平成32年→2020-01-01） |
| M2 | 手冊寫 `icu_ext.timestamp_format` | 實際是 `icu_ext.timestamptz_format` |
| M3 | 沒寫 1582 年前的儒略曆 | ICU 的公曆在 1582-10-15 前用儒略曆：PG 的 `1582-10-14` 被寫成 `1582-10-04`。**古代日期不要用 ICU 格式化來顯示 PG 的日期** |
| M4 | 兩位數年視窗沒有說明 | 民國 10～35 年被推後 100 年；用 `Gyyy` 解決 |
| M5 | 舊文章 `pg_collation.colliculocale` | PG 19 是 `colllocale` |
| M6 | `icu_transforms_list()` 應回傳 transform ID | 共 756 筆，其中部分名稱被破壞（已回報 upstream） |
| M7 | Oracle 文件沒寫 ROC／日本曆的日期範圍 | ROC 1912-01-01 起、日本曆 1873-01-01 起，更早 ORA-01863（2026-12-06 驗證，這次沒重跑） |

**`icu_transforms_list()` 名稱殘缺的原因**：12 月 6 日記錄 756 筆中 7 筆名稱異常，這次的篩選找到 15 筆（如 `Bopomofo-Latin:i`）。追原始碼後確認：icu_ext 的 `icu_transform.c` 呼叫 `uenum_next(en, NULL, &status)` 丟掉了 ICU 回傳的長度，再用 `cstring_to_text()` 靠 NUL 結尾取字串；而 ICU 74.2 列出的 756 個 ID 中有 63 個後面沒有 NUL，若下一個位元組剛好是可列印的 ASCII，就會讀進緩衝區裡上一個較長名稱的尾巴（例如 `Any-Armenian` 變成 `Any-Armeniantin`），數量隨記憶體內容而變。修正只要 3 行：保留長度並改用 `cstring_to_text_with_len()`。PostgreSQL 19.0 + ICU 74.2 上，原版每次 9 筆殘缺、修正版 0 筆，與 ICU 直接列出的 756 筆完全一致；PostgreSQL 18.6 + ICU 76.1 也重現並修正。我們已經回報給作者：[issue #23](https://github.com/dverite/icu_ext/issues/23)、[PR #24](https://github.com/dverite/icu_ext/pull/24)。在合併之前，`icu_transforms_list()` 的結果請先不要直接信。

### 11. Oracle 26ai 一眼對照（取自 2026-12-06 驗證，這次沒有重跑）

> 對照環境：Oracle AI Database 26ai Free 23.26.4.0.0，只改 session 設定、不建立任何物件。

| 項目 | PostgreSQL + icu_ext（ICU 74.2） | Oracle 26ai |
|---|---|---|
| 民國曆 | `zh_TW@calendar=roc` | `NLS_CALENDAR='ROC Official'` |
| 民國前 | 民國前1年12月31日 | **ORA-01863**（1912 年以前不支援） |
| 民國年位數 | `y` 不補零（115）；`yyy` 三位 | `EEyy` 只剩兩位數；`EEyyy` 才是 115 |
| 日本年號 | 慶応以前也有 | 明治 6 年（1873）以前 ORA-01863 |
| 元年 | 日本 `Gy` 自動寫元年；民國不寫 | 都寫 01（令和01年） |
| 農曆 | 有 | 無（有佛曆） |
| 解析 | **寬鬆**，要自己防呆 | **預設嚴格**：2026-02-30 → ORA-01839 |
| 兩位數年視窗 | 有（民國 10～35 被推 100 年） | `RR` 才有視窗，`YY` 是本世紀 |
| 國字大寫 | 日期 `numbers=hantfin`；數字用 RBNF 財務規則集 | **沒有**，要自己寫 PL/SQL |
| 中文排序 | ICU collation：筆畫、注音、拼音、unihan | `NLS_SORT=TCHINESE_STROKE_M` 等 |

簡單說：**解析的嚴格度 Oracle 勝**；**曆法的涵蓋與國字大寫 PG + icu_ext 勝**。做 Oracle 到 PostgreSQL 遷移時，Oracle 的 NLS 設定要拆成三處：locale 字串（曆法與數字系統）、collation（排序與比較）、以及自己的防呆函式。

### 12. 限制與注意

1. **別把 icu 型別存在資料表裡**：用原生 `date`／`timestamptz`。
2. **ICU 版本會改變結果**：PG 的套件連結作業系統的 libicu，系統更新可能把 ICU 升級；用 ICU collation 建的索引，升級後要注意版本不一致的警告，必要時 `REINDEX`。這部分我們**只整理了流程，沒有實測**。
3. **解析預設寬鬆、沒有關閉參數**，請務必自行驗證。
4. **icu_ext 沒有包裝的功能**：兩位數年視窗、嚴格解析，要靠 pattern（`Gyyy`）與防呆函式補。
5. 繁簡與異體字（臺／台）不在 collation 的範圍。
6. 本文是**功能驗證**，沒有做效能測量；大表上用 `icu_strpos` 做模糊搜尋之前，請先量測。

### 在你自己的 PG 上重現

```bash
# 安裝 icu_ext 後
psql -d yourdb -c "CREATE EXTENSION icu_ext"
```

```sql
SELECT icu_format_date(date '2026-12-14', '{full}', 'zh_TW@calendar=roc');
SELECT icu_version(), icu_unicode_version();
```

把第二個查詢的結果跟本文對一下：ICU 主版本不同（例如 76 以後）時，農曆、年號、排序的細節都有可能跟我們的輸出不一樣。我們這次只確認 ICU 74.2／Unicode 15.1 下的行為。

## 連結與資料來源

- icu_ext 原始碼與手冊：[github.com/dverite/icu_ext](https://github.com/dverite/icu_ext)（日期時間功能另見該 repo 的 `README-datetime.md`；需要 PostgreSQL 11 以上並編譯時有 ICU）
- `icu_transforms_list()` 回報：[issue #23](https://github.com/dverite/icu_ext/issues/23)、[PR #24](https://github.com/dverite/icu_ext/pull/24)
- ICU：[icu.unicode.org](https://icu.unicode.org/)；CLDR 語系資料：[cldr.unicode.org](https://cldr.unicode.org/)
- 專欄下一篇：[PG extension 專欄｜permuteseq](/posts/pg19-permuteseq-german-tank-problem/)
- 系列相關：[PostgreSQL 19 一庫三模深度實測](/posts/pg19-pggql-rc1-oracle26ai-cte-benchmark/)、[PG 19 × Oracle 26ai 資料遷移實驗室](/posts/pg19-oracle-migration-lab/)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · ICU 74.2（Unicode 15.1）· icu_ext 1.11 · icu_rbnf0 0.1；Oracle 26ai 對照取自 2026-12-06 驗證。*
