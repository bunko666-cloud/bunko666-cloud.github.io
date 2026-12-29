---
title: "用 unistr 和 normalize 統一匯入商品文字的編碼形式"
date: 2026-12-29T09:09:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "文字處理", "Unicode", "unistr", "normalize"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 date_add 和 date_subtract 安排跨日光節約時間的送貨，這一篇用 unistr 將 Unicode 編碼轉成文字，再用 normalize 和 IS NORMALIZED 比較及統一看起來相同的文字。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 date_add 和 date_subtract 安排跨日光節約時間的送貨](/posts/pg-168-date-add-subtract-timezone/)

# 用 unistr 和 normalize 統一匯入商品文字的編碼形式

淑芬說：「有些匯入檔把商品名稱存成 Unicode 編碼，看起來一樣的名字，比對時卻不相等。」

阿哲說：「可以用 unistr 轉成文字，再用 normalize 統一編碼形式。」

老周說：「我們用幾筆示範文字試試看。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

```
psql -d island_light
```

老周說：「接著連進資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。」

```
BEGIN;
```

阿哲說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE unicode_demo (
 id integer PRIMARY KEY,
 encoded text
);
```

老周說：「建立示範表，存放用 Unicode 編碼表示的商品文字。」

```
CREATE TABLE
```

```
INSERT INTO unicode_demo VALUES
 (1,'\8336\5305'),
 (2,'caf\00E9'),
 (3,'cafe\0301'),
 (4,'\+020BB7'),
 (5,NULL);
```

淑芬說：「放入五筆資料，其中第二筆和第三筆用不同的編碼方式表示 café，第四筆是需要六位編碼的較少見漢字。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
SELECT id, encoded,
 unistr(encoded) AS decoded,
 char_length(unistr(encoded)) AS chars,
 octet_length(unistr(encoded)) AS bytes
FROM unicode_demo ORDER BY id;
```

老周說：「用 unistr 把編碼轉成文字，並計算字元數和位元組數。」

```
 id |  encoded   | decoded | chars | bytes 
----+------------+---------+-------+-------
  1 | \8336\5305 | 茶包    |     2 |     6
  2 | caf\00E9   | café    |     4 |     5
  3 | cafe\0301  | café    |     5 |     6
  4 | \+020BB7   | 𠮷      |     1 |     4
  5 |            |         |       |      
(5 rows)
```

淑芬說：「茶包是 2 個字元、6 個位元組。兩個 café 看起來一樣，但分別是 4 個和 5 個字元。空值轉出來仍是空值。」

```
SELECT a.id AS first_id, b.id AS second_id,
 unistr(a.encoded) = unistr(b.encoded) AS same_text,
 normalize(unistr(b.encoded), NFC) = unistr(a.encoded) AS same_after_nfc
FROM unicode_demo a
JOIN unicode_demo b ON a.id = 2 AND b.id = 3;
```

阿哲說：「比較這兩種 café，再把第三筆用 NFC 正規化後比較。」

```
 first_id | second_id | same_text | same_after_nfc 
----------+-----------+-----------+----------------
        2 |         3 | f         | t
(1 row)
```

老周說：「原本比較是 f，正規化後變成 t。NFC 會把字母和後面的重音符號組成一個字元。」

```
SELECT id,
 unistr(encoded) IS NFC NORMALIZED AS nfc,
 unistr(encoded) IS NFD NORMALIZED AS nfd
FROM unicode_demo
WHERE id IN (2,3)
ORDER BY id;
```

淑芬說：「檢查這兩筆文字屬於哪一種正規化形式。」

```
 id | nfc | nfd 
----+-----+-----
  2 | t   | f
  3 | f   | t
(2 rows)
```

阿哲說：「第二筆是 NFC，第三筆是 NFD。NFD 會把字母和重音符號分開表示。」

```
SELECT unistr('AB') AS plain_text,
 unistr('\FF21\FF22') AS fullwidth,
 normalize(unistr('\FF21\FF22'), NFKC) AS compatible;
```

老周說：「再看看一般英文字母和全形英文字母。」

```
 plain_text | fullwidth | compatible 
------------+-----------+------------
 AB         | ＡＢ      | AB
(1 row)
```

淑芬說：「一般的 AB 保持原樣。全形的 ＡＢ 經過 NFKC 正規化後，也會變成一般的 AB。」

```
UPDATE unicode_demo
SET encoded = '\7DA0\8336'
WHERE id = 5
RETURNING id, encoded, unistr(encoded) AS decoded;
```

阿哲說：「替第五筆補上綠茶的編碼。」

```
 id |  encoded   | decoded 
----+------------+---------
  5 | \7DA0\8336 | 綠茶
(1 row)

UPDATE 1
```

老周說：「第五筆現在轉出來是綠茶。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.unicode_demo') IS NULL AS demo_removed;
```

老周說：「確認示範資料表。」

```
 demo_removed 
--------------
 t
(1 row)
```

淑芬說：「結果是 t，示範資料表已經不在了。」

```
\dt
```

阿哲說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor。」

```
\di
```

淑芬說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

阿哲說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

阿哲說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

老周說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

淑芬說：「看一下進貨。」

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(5 rows)
```

阿哲說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

老周說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「匯入商品名稱時先統一編碼形式，比較和尋找商品會比較不容易漏掉。」

老周說：「NFKC 會把全形字母也換成一般字母，決定要用哪一種形式前，先確認是否需要保留原本的寫法。」

淑芬說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百八十五篇終端機畫面：用 unistr 和 normalize 統一匯入商品文字的編碼形式](/images/posts/pg-169-unistr-normalize/terminal.png)
