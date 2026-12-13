---
title: "PG extension 專欄｜icu_ext：把民國年、和暦、農曆、國字大寫金額與筆畫排序，直接搬進 PostgreSQL 19 的 SQL"
date: 2026-12-14T06:50:00+08:00
draft: false
tags: ["PostgreSQL 19", "PostgreSQL extension", "icu_ext", "ICU", "民國曆", "日本年號", "國字大寫", "排序規則", "Oracle 26ai", "實機實測"]
categories: ["資料庫實戰"]
summary: "做臺灣與日本的報表，遲早會遇到民國年、令和、農曆、「新臺幣壹拾萬零壹仟圓整」與筆畫排序。icu_ext 把 ICU 函式庫的日期格式、解析、數字拼讀與字元轉換做成 SQL 函式與型別；我們在 rocky2（PG 19.0、ICU 74.2、icu_ext 1.11）重新跑一遍實機驗證：同一天五種曆法、民國 10～35 年被推後 100 年的解析陷阱、國字大寫的臺灣慣用寫法與交叉檢查，並對照 Oracle 26ai。"
---

![PG extension 專欄：icu_ext 把 ICU 請進 PostgreSQL](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-hero.png)

我以前常在課堂上介紹各種 PostgreSQL extension，這篇是這個「PG extension 專欄」的一篇：**icu_ext**。先講結論：

- 如果你的報表、單據、合約要輸出**民國年、日本年號、農曆、國字大寫日期**，icu_ext 一個函式就做完，不必在應用程式裡自己拼字串。
- **國字大寫金額**，ICU 的財務拼讀規則大方向是對的，但跟臺灣票據慣用寫法差兩處（開頭的「拾」前面不寫「壹」、跨「萬／億」組的「零」會漏）。這兩處可以用一個很小的 SQL 函式補齊，我們另外寫了約 70 行的 C 擴充 **icu_rbnf0**，讓 SQL 能指定拼讀規則集。
- 它不是沒有坑：**解析**（字串轉日期）才是危險的地方，民國 10～35 年會被默默推後 100 年，而且預設寬鬆解析，「平成 32 年」也收。本文把坑與解法都攤開。

> **資料說明**：本文所有 SQL 輸出，都是 **2026-12-14 06:47～06:48（臺北時間）在 rocky2 測試機重新實跑**的結果：PostgreSQL 19.0（x86_64，Rocky Linux）、ICU 74.2（Unicode 15.1）、icu_ext 1.11、icu_rbnf0 0.1，資料庫 `icu_ext_blog`（ICU 為預設 locale provider）。這次**只做功能驗證，沒有做效能測試**。Oracle 26ai 的對照取自 12 月 6 日第一次完整驗證（298 項課程檢查全 OK），這次沒有重跑，文中會標示。

## 1. 為什麼要把 ICU 放進資料庫？

臺灣與日本的業務系統有一批「格式在地化」的需求，過去常常被丟給應用層：

- **民國年報表**：政府機關、金融業的表單要寫「民國115年12月14日」，不是 2026-12-14。
- **和暦**：做日本客戶的系統，請款單要寫「令和8年12月14日」，而且 2019 年 4 月 30 日和 5 月 1 日要落在不同年號。
- **國字大寫金額與日期**：支票、合約要寫「新臺幣壹拾萬零壹仟圓整」、「民國壹佰壹拾伍年拾貳月拾肆日」，防竄改。
- **中文排序**：姓名要照筆畫或注音排，不是照碼位排。

這些都是 ICU（International Components for Unicode）本來就會做的事，資料來自 CLDR（Unicode 的語系資料庫）。PostgreSQL 本體只用 ICU 做**排序與比較**；日期格式、數字拼讀、字元轉換這些，要靠 **icu_ext**（作者 Daniel Vérité，授權是寬鬆的 PostgreSQL 風格授權，需要 PostgreSQL 11 以上且編譯時有 ICU）把它們包成 SQL 函式與型別。

把這件事放在資料庫裡的好處是：**同一份 SQL、同一份 ICU 版本，報表、匯出、BI 工具看到的結果一致**；壞處是多一個擴充要維護，以及 ICU 版本升級會改變結果（後面「限制」一節會講）。

## 2. 安裝與三個觀念：locale、calendar、numbers

icu_ext 是 C 擴充，用 PGXS 編譯。rocky2 上我們早就裝好了（PGDG 的 PG 19 套件、作業系統的 libicu），做法是：

```bash
# 需要 postgresql19-devel 與 libicu-devel
make PG_CONFIG=/usr/pgsql-19/bin/pg_config
sudo make install PG_CONFIG=/usr/pgsql-19/bin/pg_config
```

然後每個資料庫各自 `CREATE EXTENSION icu_ext;`。這次實測的環境輸出（來自驗證紀錄 S00）：

```text
server_version      | 19.0
icu_version         | 74.2
icu_unicode_version | 15.1
extension           | icu_ext 1.11
extension           | icu_rbnf0 0.1
db                  | icu_ext_blog provider=i locale=und
icu_ext GUC         | icu_ext.date_format, icu_ext.locale, icu_ext.timestamptz_format
zh locales          | 10 個：zh zh_Hans zh_Hans_CN zh_Hans_HK zh_Hans_MO zh_Hans_SG zh_Hant zh_Hant_HK zh_Hant_MO zh_Hant_TW
```

用 icu_ext 要先搞懂 locale 字串由三塊組成：

| 觀念 | 管什麼 | 寫在 locale 字串的哪裡 |
|---|---|---|
| **locale** | 語言與地區：月份、星期、紀元名稱怎麼寫 | `zh_TW`、`ja_JP`、`zh_CN` |
| **calendar** | 曆法：公曆、民國、日本年號、農曆、佛曆 | `@calendar=roc`、`japanese`、`chinese`、`buddhist` |
| **numbers** | 數字系統：阿拉伯數字、漢字、國字大寫 | `numbers=hantfin`（繁體財務＝國字大寫） |

ICU 接受兩種寫法：傳統的 `zh_TW@calendar=roc;numbers=hantfin`，以及 BCP 47 的 `zh-TW-u-ca-roc-nu-hantfin`。我們實測兩者輸出完全相同（比較結果 `true`）。本文一律用 `@` 寫法，跟 icu_ext 手冊一致。

> **別依賴預設 locale。** `icu_default_locale()` 由伺服器啟動時的環境決定。rocky2 這次回傳 `zh_TW`（伺服器在 zh_TW.UTF-8 環境啟動），12 月 6 日在另一台 Rocky 上是 `en_US_POSIX`（以 C.UTF-8 啟動）。同一個擴充、同一個 ICU，預設值卻不同——所以每次呼叫都明確傳 locale。

## 3. 同一個日期，五種曆法

先看最直觀的：同一天 `2026-12-14`，只改 locale 字串，不動資料，內建樣式 `{full}`：

![同一天五種曆法：公曆、民國、日本年號、農曆、佛曆](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-five-calendars.png)

```sql
select icu_format_date(date '2026-12-14', '{full}', 'zh_TW@calendar=roc');
```

```text
公曆 zh_TW         | 2026年12月14日 星期一
民國 roc           | 民國115年12月14日 星期一
日本年號 japanese  | 令和8年12月14日月曜日
農曆 chinese       | 2026丙午年冬月初六 星期一
佛曆 buddhist      | 佛曆2569年12月14日星期一
```

自訂樣式用 ICU 的 pattern 字母，跟 PostgreSQL 的 `to_char` 不同。幾個常用的：

```text
Gy年M月d日 EEEE  → 民國115年12月14日 星期一
y u r            → 115 2026 2026     （y 是民國年；u、r 是西元年）
yyy/MM/dd        → 115/12/14         （表單要三位數民國年）
GGGGy            → 民國115 / 民国115 / Minguo115   （zh_TW / zh_CN / en_US：紀元名稱跟「語言」走，不跟曆法走）
```

## 4. 民國曆：邊界與「元年」

民國曆的邊界以及 ICU 不寫「元年」這件事，臺灣的使用者一定會遇到：

```text
日期        | ICU 原樣            | 補「元年」後
1911-12-31  | 民國前1年12月31日   | 民國前1年12月31日
1912-01-01  | 民國1年1月1日       | 民國元年1月1日
2011-01-01  | 民國100年1月1日     | 民國100年1月1日
2026-12-14  | 民國115年12月14日   | 民國115年12月14日
```

**ICU 的民國曆永遠寫「民國1年」**（CLDR 只為日本年號定義了元年的寫法）。要「民國元年」，包一個小函式，用規則式 `^民國1年` 只改開頭，不會誤傷「民國11年」或「民國前1年」：

```sql
create function roc_format(d date) returns text language sql stable as $$
  select regexp_replace(icu_format_date(d, 'Gy年M月d日', 'zh_TW@calendar=roc'),
                        '^民國1年', '民國元年')
$$;
```

## 5. 日本年號：元年、改元當天與時區

```sql
select icu_format_date(d, 'Gy年M月d日', 'ja_JP@calendar=japanese') from ...;
```

```text
1868-01-25 | 慶応4年1月25日       （ICU 有明治以前的年號）
1912-07-29 | 明治45年7月29日
1912-07-30 | 大正元年7月30日
1926-12-24 | 大正15年12月24日
1926-12-25 | 昭和元年12月25日
1989-01-07 | 昭和64年1月7日
1989-01-08 | 平成元年1月8日
2019-04-30 | 平成31年4月30日
2019-05-01 | 令和元年5月1日
```

日本年號的「元年」由 pattern 決定：紀元字母 `G` **緊接** `y` 時，第 1 年寫「元」。實測 2019-05-01：

```text
Gy年 / GGGGy / y / yy / GGGGG.yy.MM.dd  →  令和元年 / 令和1 / 1 / 01 / R.01.05.01
```

所以要「元年」寫 `Gy年`；要純數字（資料交換）寫 `y`。這裡有三個坑：

1. **Java 舊寫法 `ja_JP_TRADITIONAL` ICU 不認得**，輸出只是西曆 `2019年5月1日`。一律用 `@calendar=japanese`。
2. **`numbers=jpan` 不轉年號年**：`令和8年十二月十四日`，月日變漢數字，年號年還是阿拉伯數字。
3. **時區**：`icu_format_datetime` 用 session 的時區。令和元年的第一秒（東京 2019-05-01 00:00）：

```text
台北時區看令和第一秒 | 平成31年4月30日 23:00
東京時區看令和第一秒 | 令和元年5月1日 0:00
```

處理日本資料，先 `set time zone 'Asia/Tokyo'`，或乾脆用 `date` 型別。另外照年號分組統計很好寫（從 1873 年起每年 1/1）：`明治:40, 大正:14, 昭和:63, 平成:30, 令和:7`。

## 6. 農曆、閏月與春節

農曆用 `calendar=chinese`。內建樣式會寫「冬月初六」，但自訂 pattern 的 `d` 是阿拉伯數字，「初六」只出現在內建樣式：

```text
zh_TW / zh_CN / ja_JP {full} | 2026丙午年冬月初六 星期一 / 2026丙午年十一月初六星期一 / 丙午年十一月六日月曜日
```

用 `U年MMMd` 看閏月（2025 年有閏六月）：

```text
2025-06-24 | 乙巳年五月29
2025-07-25 | 乙巳年閏六月1
2025-08-23 | 乙巳年七月1
2026-02-17 | 丙午年正月1
2026-12-14 | 丙午年冬月6
```

反過來，把「正月 1 日」的西元日期找出來，就是**春節**，一個查詢搞定，不用查表：

```sql
select d::date from generate_series(date '2026-01-01', date '2028-12-31', interval '1 day') g(d)
where icu_format_date(d::date, 'MMMd', 'zh_TW@calendar=chinese') = '正月1';
-- 2026-02-17 / 2027-02-07 / 2028-01-26
```

## 7. 解析：這才是真正的坑

格式化（日期轉字串）很安全；**解析**（字串轉日期）有三個陷阱，都是這次重跑親眼確認的。

### 陷阱一：民國 10～35 年被推後 100 年

ICU 對「兩位數的年」套用**世紀視窗**（以今天為準，約前 80 年～後 20 年），民國年也不例外。2026 年執行：

```text
民國9年1月1日   Gy年M月d日    | 1920-01-01   ✓（一位數不套視窗）
民國10年1月1日  Gy年M月d日    | 2021-01-01   ✗ 應為 1921
民國35年1月1日  Gy年M月d日    | 2046-01-01   ✗ 應為 1946
民國99年1月1日  Gy年M月d日    | 2010-01-01   ✓（剛好落在視窗內）
民國10年1月1日  Gyyy年M月d日  | 1921-01-01   ✓ 解法
民國35年1月1日  Gyyy年M月d日  | 1946-01-01   ✓ 解法
```

**結果會隨「今年」改變**，明年同一個查詢可能得到不同的答案，這種錯誤最難抓。**解法：pattern 寫 `Gyyy`**（三個 y＝年至少三位、不套視窗，兩位數照字面解析）。公曆也一樣：`46/12/14` 用 `yy/M/d` 解析得到 1946-12-14。

### 陷阱二：預設寬鬆（lenient）

```text
平成31年5月1日         | 2019-05-01   （平成只到 4 月 30 日，照收）
平成32年1月1日         | 2020-01-01   （平成沒有 32 年，照收）
2026/12/14 多餘的字    （y/M/d）| 2026-12-14   （尾巴雜訊被忽略）
民國115年2月30日       | ERROR: udat_parse failed: U_PARSE_ERROR   （不存在的日期會被拒）
民國元年1月1日         | ERROR: udat_parse failed: U_PARSE_ERROR   （民國沒有元年可以解析）
令和元年5月1日         | 2019-05-01   （日本年號的元年可以）
民國壹佰壹拾伍年拾貳月壹拾肆日（numbers=hantfin）| 2026-12-14   （國字大寫也能解析）
```

icu_ext 的手冊說 `icu_parse_date` 要「strictly match」，實測**尾端多餘字被忽略、年號超過期間會自動滾動**，而且沒有提供關掉寬鬆解析的參數。

### 陷阱三（也是解法）：解析 → 反格式化 → 比對

關不掉寬鬆，就自己防呆：解析出日期後，用標準 pattern 格式化回去，跟（正規化過的）原字串**一字不差**才接受。包成函式 `parse_roc_date`（全形轉半形、去空白、補元年、用 `Gyyy`），實測：

```text
民國115年12月14日          | 2026-12-14
民國元年1月1日             | 1912-01-01
民國10年1月1日             | 1921-01-01
民國１１５年１２月１４日    | 2026-12-14   （全形數字）
 民國115年12月14日          | 2026-12-14   （前後空白）
民國115年2月30日           | ERROR: udat_parse failed: U_PARSE_ERROR
民國115年12月14日 多餘     | ERROR: 不是合法的民國日期：民國115年12月14日 多餘（解析成 2026-12-14，反格式化為 民國115年12月14日）
民国115年12月14日          | ERROR: udat_parse failed: U_PARSE_ERROR   （簡體「民国」拒收，是業務決定）
```

函式本體約 10 行，核心就是：`d := icu_parse_date(t, 'Gyyy年M月d日', 'zh_TW@calendar=roc'); back := icu_format_date(d, 'Gy年M月d日', 'zh_TW@calendar=roc'); if back <> t then raise exception ...`。**匯入外部資料請用這種防呆，不要直接 cast。**

## 8. icu_date、icu_timestamptz 型別與三個 GUC

icu_ext 另外提供三個型別（`icu_date`、`icu_timestamptz`、`icu_interval`），**輸入輸出的文字格式由三個設定決定**，不必每次傳 locale 與 pattern：

| 設定（GUC） | 管什麼 | 預設 |
|---|---|---|
| `icu_ext.locale` | locale（含曆法） | 空（用 ICU 預設） |
| `icu_ext.date_format` | `icu_date` 的文字格式 | `{medium}` |
| `icu_ext.timestamptz_format` | `icu_timestamptz` 的文字格式 | `{medium}` |

```sql
begin;
set local icu_ext.locale = 'zh_TW@calendar=roc';
set local icu_ext.date_format = 'Gy年M月d日';
select '2026-12-14'::date::icu_date::text;        -- 民國115年12月14日
select '民國115年12月14日'::icu_date::date;        -- 2026-12-14
commit;
```

實測輸出：

```text
預設（未設定）                      | 2026年12月14日
民國 date_format                    | 民國115年12月14日
民國字串輸入 → date                 | 2026-12-14
和暦欄位（locale=ja_JP@japanese）   | 昭和64年1月7日 / 平成23年3月11日 / 平成31年4月30日 / 令和元年5月1日 / 令和8年12月14日
台北 session（timestamptz_format）  | 平成31年4月30日 23時00分
東京 session                        | 令和元年5月1日 0時00分
COMMIT 後（SET LOCAL 已還原）       | （locale 為空）/ [{medium}]
```

型別行為有幾個要記得：

- **手冊寫的 `icu_ext.timestamp_format` 不存在**：`SET LOCAL icu_ext.timestamp_format` 得到 `ERROR: invalid configuration parameter name`；實際叫 `icu_ext.timestamptz_format`（GUC 清單可由 `pg_settings` 查證）。
- `icu_date = date` 會報 `ERROR: operator is not unique: icu_date = date`（兩個方向都有隱含轉型），要寫 `d::date = date '…'`。
- `icu_date + icu_interval` 回傳 `icu_timestamptz`；`'25 months'::icu_interval` 是 `25 mons`，**不會**像內建 interval 換成 `2 years 1 mon`——因為「一年幾個月」依曆法而定（農曆閏年有 13 個月）。
- **月份加減是依曆法算的**：把 locale 設成農曆，2026-12-14（冬月初六）加 1 個月，得到 `丙午年臘月6`（西元 2027-01-13）；加 1 年得到 `丁未年冬月6`（西元 2027-12-03）。PostgreSQL 內建 `date + interval '1 month'` 永遠是公曆，得到 2027-01-14，**差一天**。
- 建議：資料表欄位仍用原生 `date`／`timestamptz`，icu 型別只放在輸出入那一層，並且用 `SET LOCAL` 包在交易裡（連線池尤其要注意設定外洩）。

## 8.5 實務組合：把外部的民國日期字串安全地匯進資料表

把前面三節串起來，就是一條很實用的清洗流程（我們在驗證資料集裡用的是同一套思路）：

1. **正規化**：全形數字轉半形（§icu_transform(s, 'Fullwidth-Halfwidth')§，實測 §２０２６年１２月１４日§ → §2026年12月14日§）、去掉前後空白、把「民國元年」換成「民國1年」。
2. **解析**：用 §Gyyy年M月d日§ 加 §zh_TW@calendar=roc§，避開兩位數年視窗。
3. **反格式化比對**：把解析出來的日期用標準 pattern 格式化回去，跟正規化後的原字串一字不差才收。這一步同時擋掉「平成32年」、尾巴雜訊與不合法的月日。
4. **失敗的列不要中斷整批**：包一層 §exception when others§，把錯誤變成 NULL 或寫進隔離表，事後人工檢視；整批匯入遇到一筆壞資料就全部回滾，通常不是你要的。
5. **進資料表的欄位用原生 §date§**：匯入完成之後，所有下游都不需要認得 icu_ext，只有最後的報表輸出層才呼叫 §icu_format_date§。

這個設計的好處是**ICU 的寬鬆行為被關在一個函式裡**，而不是散落在每一支匯入程式。業務規則（例如要不要接受簡體「民国」）也只需要改正規化那一行，不必動解析邏輯。

## 9. numbers=：國字大寫日期，icu_ext 本身就做得到

`numbers=` 改變日期裡的數字。同一個民國日期、pattern `GGGGy年M月d日`，12 種數字系統：

```text
latn     | 民國115年12月14日
hanidec  | 民國一一五年一二月一四日
hant     | 民國一百一十五年十二月十四日
hantfin  | 民國壹佰壹拾伍年拾貳月拾肆日
hans     | 民國一百一十五年十二月十四日
hansfin  | 民國壹佰壹拾伍年拾贰月拾肆日
jpan     | 民國百十五年十二月十四日
jpanfin  | 民國壱百拾伍年拾弐月拾四日
fullwide | 民國１１５年１２月１４日
roman    | 民國CXV年XII月XIV日
arab     | 民國١١٥年١٢月١٤日
thai     | 民國๑๑๕年๑๒月๑๔日
```

支票、合約上的**大寫日期**直接用 `zh_TW@calendar=roc;numbers=hantfin`：`民國壹佰壹拾伍年拾貳月拾肆日`。時分秒也會轉（14:05:06 → `拾肆:伍:陸`），西元年是 `貳仟零貳拾陸年`（hantfin）或 `二〇二六年`（hanidec）。注意 ICU 在日期的大寫裡會把 14 寫成「**拾**肆」，不寫「壹拾肆」——日期可以，金額就不行了，下一節說明。

## 10. 數字拼讀（RBNF）與 icu_rbnf0

icu_ext 的 `icu_number_spellout` 背後是 ICU 的 RBNF（Rule-Based Number Format）：

```text
spellout 1234 zh_TW               | 一千二百三十四
spellout 123456789 zh_CN          | 一亿二千三百四十五万六千七百八十九
spellout 105 zh_TW / zh_CN        | 一百零五 / 一百〇五
spellout 1234 ja                  | 千二百三十四
spellout 1234 + numbers=hantfin   | 一千二百三十四   （numbers= 對它無效）
```

問題是：每個語系有好幾組**規則集**（一般讀法、年份、序數、財務大寫），而 `icu_number_spellout` **只會用預設規則集**，`numbers=hantfin` 也沒用——所以 icu_ext 本身寫不出「壹仟貳佰參拾肆」。

我們補了一個很小的 C 擴充 **icu_rbnf0**（完整約 70 行），只提供兩個函式：

```sql
icu_rbnf_rulesets(locale text) returns text                 -- 列出公開規則集
icu_rbnf_format(n numeric, locale text, ruleset text default null) returns text
```

核心只有三步（ICU4C API）：`unum_open(UNUM_SPELLOUT, …)` 開 RBNF 格式器 → `unum_setTextAttribute(nf, UNUM_DEFAULT_RULESET, …)` 換規則集 → `unum_formatDecimal(nf, digits, -1, …)`。用 `formatDecimal`（傳 numeric 的十進位字串）而不是 `formatDouble`，大數與小數才不受浮點誤差影響。

規則集與同一個數字 2026 的寫法（rocky2 實測）：

```text
icu_rbnf_rulesets('zh_TW') | %spellout-numbering-year;%spellout-numbering;%spellout-cardinal-financial;%spellout-cardinal;%spellout-cardinal-alternate2;%spellout-ordinal;
zh_TW 2026 / numbering-year       | 二〇二六
zh_TW 2026 / numbering            | 二千零二十六
zh_TW 2026 / cardinal-financial   | 貳仟零貳拾陸
zh_TW 2026 / cardinal             | 二千零二十六
zh_TW 2026 / cardinal-alternate2  | 兩千零二十六
zh_TW 2026 / ordinal              | 第二千零二十六
```

同一個數字 1234567890123，財務規則集在不同地區的用字（**臺灣用「參」，香港與中國用「叁」，日本用「参」**）：

```text
zh_TW | 壹兆貳仟參佰肆拾伍億陸仟柒佰捌拾玖萬零壹佰貳拾參
zh_CN | 壹兆贰仟叁佰肆拾伍亿陆仟柒佰捌拾玖万零壹佰贰拾叁
zh_HK | 壹兆貳仟叁佰肆拾伍億陸仟柒佰捌拾玖萬零壹佰貳拾叁
ja_JP | 壱兆弐千参百四拾伍億六千七百八拾九萬壱百弐拾参
zh_TW alternate2 | 一兆兩千三百四十五億六千七百八十九萬零一百二十三
zh_TW ordinal    | 第一兆二千三百四十五億六千七百八十九萬零一百二十三
```

小提醒：**不要用繁簡轉換去「修」大寫字**。`icu_transform('叁', 'Hans-Hant')` 得到的是「叄」（U+53C4），不是臺灣用的「參」。規則集名稱寫錯會得到 `ERROR: setTextAttribute(DEFAULT_RULESET): U_ILLEGAL_ARGUMENT_ERROR`。

## 11. 國字大寫金額：ICU 先寫，臺灣規則補兩刀

![國字大寫金額流程：切四組、ICU 財務規則集、補臺灣規則、加單位](/images/posts/pg19-icu-ext-roc-era-chinese-numerals/icu-ext-twd-upper-flow.png)

把整個數字丟給 ICU 的財務規則集，跟臺灣票據習慣差兩處：

1. **「拾」前面不寫「壹」**：ICU 寫 10 → 「拾」（口語「十」的習慣）；金額為了防竄改，臺灣要寫「壹拾」。
2. **跨「萬／億」組的零常常漏掉**。

rocky2 實測（中：ICU 直接輸出；右：補規則後）：

```text
10          | 拾             | 壹拾
1010        | 壹仟零壹拾     | 壹仟零壹拾          （組內的零 ICU 本來就對）
100000      | 拾萬           | 壹拾萬
101000      | 拾萬壹仟       | 壹拾萬零壹仟
100000100   | 壹億零壹佰     | 壹億零壹佰          （這個 ICU 有寫零）
100010000   | 壹億壹萬       | 壹億零壹萬
1001000000  | 拾億壹佰萬     | 壹拾億零壹佰萬
1010101     | 壹佰零壹萬零壹佰零壹 | 壹佰零壹萬零壹佰零壹
```

做法是**以「萬」為一組**，把 0～9999 的每一組交給 ICU（組內的零 ICU 是對的），組與組之間自己處理：

```sql
for i in 1..4 loop                                   -- 兆、億、萬、個 四組
  g := (trunc(n / (10000::numeric ^ (4 - i))) % 10000)::int;
  if g = 0 then if started then pending := true; end if; continue; end if;   -- 整組是 0：欠一個零
  t := icu_rbnf_format(g, 'zh_TW', '%spellout-cardinal-financial');          -- ICU 寫這一組
  t := regexp_replace(t, '(^|[^壹貳參肆伍陸柒捌玖])拾', '\1壹拾', 'g');      -- 規則 1：拾 → 壹拾
  if started and (pending or g < 1000) then s := s || '零'; end if;          -- 規則 2：跨組補零
  s := s || t || units[i];  started := true;  pending := (g % 10 = 0);
end loop;
```

再包一層處理圓角分（四捨五入到分；沒有角分寫「整」；不足一圓不寫「零圓」；負數加「負」），實測輸出：

```text
0                | 新臺幣零圓整
0.5              | 新臺幣伍角整
0.05             | 新臺幣伍分
10.05            | 新臺幣壹拾圓零伍分
1234.56          | 新臺幣壹仟貳佰參拾肆圓伍角陸分
101000           | 新臺幣壹拾萬零壹仟圓整
1010101          | 新臺幣壹佰零壹萬零壹佰零壹圓整
120300405.6      | 新臺幣壹億貳仟零參拾萬零肆佰零伍圓陸角整
100010000        | 新臺幣壹億零壹萬圓整
-88.8            | 負新臺幣捌拾捌圓捌角整
0.995            | 新臺幣壹圓整
100000.1         | 新臺幣壹拾萬圓壹角整
9999999999999999 | 新臺幣玖仟玖佰玖拾玖兆玖仟玖佰玖拾玖億玖仟玖佰玖拾玖萬玖仟玖佰玖拾玖圓整
```

注意 `0.995` 先四捨五入成 1.00 才拼，所以是「壹圓整」。去掉「新臺幣」改用「元」也行：`twd_upper(1234.56, '', '元')` → `壹仟貳佰參拾肆元伍角陸分`。

**怎麼知道我們補的規則沒錯？** 做了三件事交叉檢查：

- 另外寫一個**完全不用 ICU**、逐位數掃描 16 位數字的版本（遇到 0 只記「欠零」，遇到下一個非零數字才補），跟「ICU＋補規則」版比對（這次 rocky2 實跑）：**1～20,000 全部、再加固定種子的 5,000 筆 0～1e16 隨機整數，不一致 0 筆**，上限 9999999999999999 也相同。
- 1～20,000 之中，ICU 原樣與臺灣寫法**只有 10～19 這 10 個數字不同**（拾→壹拾）；「拿掉臺灣規則（刪掉零、壹拾換回拾）」之後與 ICU 完全相同（不同筆數 0），證明我們只改了這兩件事（這次 rocky2 實跑）。
- 12 月 6 日第一次驗證時，另用 Rust 獨立實作對 25,040 筆（資料集 40 筆＋整數 25,000 筆）比對，0 筆不一致（這次沒有重跑 Rust）。

## 12. 排序、搜尋與字形：PG 本身就會，icu_ext 補細節

### 中文排序：PG 19 內建 ICU collation 就夠

不需要 icu_ext，PostgreSQL 的 ICU collation 本身就能做筆畫、注音、拼音排序。20 個常見姓氏，rocky2 實測：

```sql
create collation zh_stroke (provider = icu, locale = 'zh-TW-u-co-stroke');
select string_agg(n, ' ' order by n collate zh_stroke) from names;
```

```text
筆畫 zh-TW-u-co-stroke | 丁 王 吳 李 林 洪 張 許 郭 陳 曾 黃 楊 劉 歐陽 蔡 鄭 蕭 賴 謝
注音 zh-TW-u-co-zhuyin | 丁 賴 李 劉 林 郭 黃 洪 謝 蕭 許 張 鄭 陳 蔡 曾 歐陽 楊 吳 王
拼音 zh-CN-u-co-pinyin | 蔡 曾 陳 丁 郭 洪 黃 賴 李 林 劉 歐陽 王 吳 蕭 謝 許 楊 張 鄭
部首 zh-u-co-unihan    | 丁 劉 吳 張 曾 李 林 楊 歐陽 洪 王 蔡 蕭 許 謝 賴 郭 鄭 陳 黃
內建 "zh-Hant-TW-x-icu"| 丁 王 吳 李 林 洪 張 許 郭 陳 曾 黃 楊 劉 歐陽 蔡 鄭 蕭 賴 謝   （＝筆畫）
內建 "zh-x-icu"        | 蔡 曾 陳 丁 郭 洪 黃 賴 李 林 劉 歐陽 王 吳 蕭 謝 許 楊 張 鄭   （＝拼音）
預設 "C"（碼位）       | 丁 劉 吳 張 曾 李 林 楊 歐陽 洪 王 蔡 蕭 許 謝 賴 郭 鄭 陳 黃
日文 ja-JP             | あい アイ かな カナ がな さくら サクラ ｻｸﾗ ローマ 京都 桜 大阪 東京 名古屋
```

日文的順序是：平假名在片假名前、濁音在清音後、再來是漢字。**PG 19 的目錄欄位**已經改名，網路上舊文章寫的 `colliculocale`、`daticulocale` 在 PG 19 會直接報錯 `column "colliculocale" does not exist`，要用 `colllocale`、`datlocale`：

```text
ja-x-icu          provider=i colllocale=ja
zh-Hant-TW-x-icu  provider=i colllocale=zh-Hant-TW
zh-x-icu          provider=i colllocale=zh
本庫 pg_database  datlocprovider=i datlocale=und
```

### 非決定性 collation：比較時忽略差異

```text
さくら = サクラ（ja-u-ks-level2）  | true     （忽略平／片假名）
サクラ = ｻｸﾗ（level2）            | true     （忽略全／半形）
ABC = ＡＢＣ（level2）            | true
ＡＢＣ = abc（level1）            | true     （連大小寫也忽略）
臺灣 = 台灣（level1）             | false
台湾 = 台灣（level1）             | false
count(distinct) 把さくら/サクラ/ｻｸﾗ 算成 | 1
icu_strpos('サクラ咲く', 'さくら', 'ja-u-ks-level2') | 1
icu_compare('丁', '王', 'zh-TW-u-co-stroke')       | -1
icu_sort_key('丁', 'zh-TW-u-co-stroke')            | 4101050105
```

重點是中間兩個 false：**ICU collation 不會把異體字（臺／台）或繁簡（灣／湾）視為相同**。要做「臺台不分」的搜尋，請另存一個正規化欄位，這是資料設計問題，不是 ICU 的問題。

### 字形與寫法轉換 icu_transform

```text
Hant-Hans           | 臺灣民國一百一十五年 → 台湾民国一百一十五年
Hans-Hant           | 台湾 → 台灣           （不會變回「臺」）
Fullwidth-Halfwidth | ２０２６年１２月１４日 → 2026年12月14日
Han-Latin           | 令和八年 → lìng hé bā nián   （國語拼音，不是日文讀音）
Hiragana-Katakana   | こんにちは → コンニチハ
Hant-Hans（大寫）   | 壹貳參肆伍陸柒捌玖拾佰仟萬億圓 → 壹贰参肆伍陆柒捌玖拾佰仟万亿圆   （参，不是叁）
```

## 13. 手冊與實測落差、以及這次重跑的新發現

| # | 手冊／常見說法 | 實測（2026-12-14 rocky2 重跑） |
|---|---|---|
| M1 | `icu_parse_date` 要 strictly match，否則報錯 | **尾端多餘字被忽略、年號超過期間自動滾動**（平成32年→2020-01-01）；不存在的日期（2/30）才會報錯 |
| M2 | 手冊寫 `icu_ext.timestamp_format` | 實際是 `icu_ext.timestamptz_format`；寫舊名稱得到 `invalid configuration parameter name` |
| M3 | 沒寫年號與民國的邊界、1582 年前的儒略曆 | ICU 的公曆在 1582-10-15 前用儒略曆：PG 的 `1582-10-14` 被 ICU 寫成 `1582-10-04`，`1234-01-01` 寫成 `1233-12-25`。**古代日期不要用 ICU 格式化來顯示 PG 的日期** |
| M4 | ICU 有兩位數年視窗，但 icu_ext 沒說也沒包裝 | 民國 10～35 年被推後 100 年；用 `Gyyy` 解決 |
| M5 | 舊文章 `pg_collation.colliculocale` | PG 19 是 `colllocale`（舊欄位報 does not exist） |
| M6 | `icu_transforms_list()` 應回傳 transform ID | 共 756 筆，其中部分名稱被**破壞**（例如 `Hant-Hansja`、`Kannada-Bengalitin`）；見下方「新發現」（已回報 upstream） |
| M7 | Oracle 文件沒寫 ROC／日本曆的日期範圍 | ROC 1912-01-01 起、日本曆 1873-01-01 起，更早 ORA-01863（12-06 驗證，這次沒重跑） |

**這次重跑與 12 月 6 日相比的新發現**（誠實列出，沒有的就是沒有）：

- **`icu_default_locale()` 因機器而異**：rocky2 是 `zh_TW`，12-06 的機器是 `en_US_POSIX`。所有呼叫都明確傳 locale 就沒事。
- **`icu_transforms_list()` 的名稱破壞數量不固定，原因已追到（2026-12-14 補記）**：12-06 我們記錄 756 筆中 7 筆名稱異常，這次的篩選找到 15 筆（如 `Bopomofo-Latin:i`、`sat_Olck-sat_FONIPAMetsehaf`）。追原始碼後確認：icu_ext 的 `icu_transform.c` 呼叫 `uenum_next(en, NULL, &status)` 丟掉了 ICU 回傳的長度，再用 `cstring_to_text()` 靠 NUL 結尾取字串；而 ICU 74.2 的 `utrans_openIDs()` 列出的 756 個 ID 中有 63 個後面沒有 NUL，若下一個位元組剛好是可列印的 ASCII，`strlen()` 就讀進緩衝區裡上一個較長名稱的尾巴（例如 `Any-Armenian` 變成 `Any-Armeniantin`），數量隨記憶體內容而變。修正只要 3 行：保留長度並改用 `cstring_to_text_with_len()`。在 rocky2（PG 19.0 + ICU 74.2）原版每次 9 筆殘缺、修正版 0 筆，與 ICU 直接列出的 756 筆完全一致；PG 18.6 + ICU 76.1 也重現並修正。我們已經回報給作者：[issue #23](https://github.com/dverite/icu_ext/issues/23)、[PR #24](https://github.com/dverite/icu_ext/pull/24)。在合併之前，`icu_transforms_list()` 的結果請先不要直接信。
- **1～20,000 之中 ICU 原樣與臺灣大寫只差 10～19 這 10 個數字**：這是 12-06 沒有量化過的精確數字。
- **農曆 icu_interval 加一個月與公曆差一天**（臘月6＝2027-01-13，vs 公曆 2027-01-14）：12-06 講過原理，這次用 2026-12-14 另外算了一次。

## 14. Oracle 26ai 一眼對照（取自 12 月 6 日驗證，這次沒有重跑）

> 對照環境：Oracle AI Database 26ai Free 23.26.4.0.0，FREEPDB1，只改 session 設定、不建立任何物件。

| 項目 | PostgreSQL + icu_ext（ICU 74.2） | Oracle 26ai |
|---|---|---|
| 民國曆 | `zh_TW@calendar=roc` | `NLS_CALENDAR='ROC Official'` |
| 民國前 | 民國前1年12月31日 | **ORA-01863**（1912 年以前不支援） |
| 民國年位數 | `y` 不補零（115）；`yyy` 三位 | `EEyy` 只剩兩位數（中華民國15年）；`EEyyy` 才是 115 |
| 日本年號 | 慶応以前也有 | 明治 6 年（1873）以前 ORA-01863 |
| 元年 | 日本 `Gy` 自動寫元年；民國不寫 | 都寫 01（令和01年） |
| 農曆 | 有 | 無（有佛曆） |
| 解析 | **寬鬆**，要自己防呆 | **預設嚴格**：2026-02-30 → ORA-01839，格式不符 → ORA-01864 等 |
| 兩位數年視窗 | 有（民國 10～35 被推 100 年） | `RR` 才有視窗，`YY` 是本世紀 |
| 數字拼讀 | RBNF，數十種語言 | `TO_CHAR(…, 'JSP')` 只有英文 |
| 國字大寫 | 日期 `numbers=hantfin`；數字用 RBNF 財務規則集 | **沒有**，要自己寫 PL/SQL |
| 中文排序 | ICU collation：筆畫、注音、拼音、unihan | `NLS_SORT=TCHINESE_STROKE_M` 等 |

如果你正在做 Oracle 到 PostgreSQL 的遷移，這張表可以當檢查清單：Oracle 的 NLS 設定（日期語言、曆法、排序）在 PG 這邊要拆成三個地方處理——locale 字串（曆法與數字系統）、collation（排序與比較）、以及你自己的防呆函式（Oracle 預設嚴格而 ICU 寬鬆的差距）。

簡單說：**解析的嚴格度 Oracle 勝**（預設就會擋 2/30 與格式不符）；**曆法的涵蓋與國字大寫 PG + icu_ext 勝**（有農曆、有 RBNF、日期大寫一個參數搞定）。Oracle 要做臺灣金額大寫，我們用 PL/SQL 逐位數實作過同一套規則，10 個代表金額與 PostgreSQL 版完全相同。

## 15. 什麼時候該用、什麼時候不該用

**適合：**

- 輸出端的在地化：民國／和暦報表、單據、匯出檔，一份 SQL 讓所有下游一致。
- 國字大寫日期與金額（日期只靠 icu_ext；金額要加上 icu_rbnf0 或同等的 RBNF 規則集選擇）。
- 外部匯入的民國年、年號字串清洗——**搭配「解析→反格式化→比對」防呆**。
- 需要依曆法做月、年加減（農曆）。

**限制與注意：**

1. **別把 icu 型別存在資料表裡**：用原生 `date`／`timestamptz`，icu 型別只放輸出入層，備份還原與索引才不必認得 icu_ext。
2. **ICU 版本會改變結果**：PG 的 PGDG 套件連結作業系統的 libicu，`dnf update` 可能把 ICU 升級（CLDR 資料跟著變）；新年號、排序規則都可能受影響。用 ICU collation 建的索引，升級後要注意 collation 版本不一致的警告，必要時 `REINDEX`。這部分我們**只整理了流程，沒有實測**。
3. **不要把 ICU 當通用日期庫**：1582 年前的日期（儒略曆）會對不上 PG 的日期。
4. **解析預設寬鬆、沒有關閉參數**，請務必自行驗證。
5. **icu_ext 沒有包裝的功能**：兩位數年視窗（ICU 的 `udat_set2DigitYearStart`）、嚴格解析，要靠 pattern（`Gyyy`）與防呆函式補。
6. 繁簡與異體字（臺／台）**不在 collation 的範圍**，要另存正規化欄位。
7. 本文是**功能驗證**，沒有做效能測量；大表上用 `icu_strpos` 做每列掃描式的模糊搜尋之前，請先量測。

## 重現方式：在你自己的 PG 19 上跑一遍

我們的驗證腳本只有一個 SQL 檔，建庫與擴充安裝如下（ICU 當預設 locale provider；腳本內每一段都包 §BEGIN; … COMMIT;§，因為 rocky2 的 §~/.psqlrc§ 刻意把 AUTOCOMMIT 關掉，我們不用 §psql -X§ 去繞過它，而是養成明確寫交易的習慣）：

§§§bash
createdb -T template0 --locale-provider=icu --icu-locale=und --locale=C.UTF-8 --encoding=UTF8 icu_ext_blog
psql -d icu_ext_blog -c "create extension icu_ext"
§§§

跑完把 §select icu_version(), icu_unicode_version();§ 的結果跟本文對一下：ICU 主版本不同（例如 76 以後）時，農曆、年號、排序的細節都有可能跟我們的輸出不一樣，這正是「ICU 版本是一個要管理的相依」的證明。我們這次只確認 ICU 74.2／Unicode 15.1 下的行為。

## 16. 連結與資料來源

- icu_ext 原始碼與手冊：[github.com/dverite/icu_ext](https://github.com/dverite/icu_ext)（日期時間功能另見該 repo 的 `README-datetime.md`；需要 PostgreSQL 11 以上並編譯時有 ICU）
- ICU：[icu.unicode.org](https://icu.unicode.org/)；CLDR 語系資料：[cldr.unicode.org](https://cldr.unicode.org/)
- 本文驗證腳本是一支 SQL 檔（每一段都有顯式 `BEGIN; … COMMIT;`），在 rocky2 一次跑完，紀錄含時間戳；所有輸出都來自該次紀錄（2026-12-14 06:47～06:48，臺北時間）。
- 系列相關：[PostgreSQL 19 一庫三模深度實測](/posts/pg19-pggql-rc1-oracle26ai-cte-benchmark/)、[PG 19 × Oracle 26ai 資料遷移實驗室](/posts/pg19-oracle-migration-lab/)

*Verified 2026-12-14 · rocky2 · PostgreSQL 19.0 · ICU 74.2（Unicode 15.1）· icu_ext 1.11 · icu_rbnf0 0.1；Oracle 26ai 對照取自 2026-12-06 驗證。*
