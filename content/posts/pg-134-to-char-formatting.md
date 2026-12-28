---
title: "用 to_char 調整數字和日期時間的顯示格式"
date: 2026-12-29T07:27:32+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "to_char", "格式化"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 security_barrier 讓檢視先套用自己的條件，這一篇用 to_char 調整金額和日期時間的格式，比較空白、零和 FM 的差別，整理成進貨單文字，再把格式化的文字轉回數字和日期。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 security_barrier 讓檢視先套用自己的條件](/posts/pg-133-security-barrier/)

# 用 to_char 調整數字和日期時間的顯示格式

淑芬說：「我想把進貨金額加上千分位，固定顯示兩位小數，再加上訂貨日期，做成進貨單。」

阿哲說：「可以用 to_char。9 和 0 都會決定數字的位置，0 會補上零；前面加上 FM，可以去掉多餘的空白和零。」

老周說：「那我們準備幾種不同的金額。」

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
CREATE TABLE format_demo (id integer, item text, amount numeric, ordered timestamp);
```

老周說：「建立示範表 format_demo，記錄品項、金額和訂貨時間。」

```
CREATE TABLE
```

```
INSERT INTO format_demo VALUES
 (1,'咖啡豆',12345.678,'2026-03-05 14:07:09'),
 (2,'茶包',350,'2026-03-06 08:30:00'),
 (3,'紙杯',-80.5,'2026-03-07 00:15:00'),
 (4,'糖包',0.5,NULL);
```

淑芬說：「放入四筆資料，包含負數、小於 1 的金額，以及沒有訂貨時間的糖包。」

```
INSERT 0 4
```

阿哲說：「回覆 INSERT 0 4。」

```
SELECT item,
 '[' || to_char(amount,'999,999.99') || ']' AS padded,
 '[' || to_char(amount,'FM999,999.99') || ']' AS trimmed
FROM format_demo ORDER BY id;
```

老周說：「比較沒有 FM 和有 FM 的結果。方括號是為了讓空白看得出來。」

```
  item  |    padded     |   trimmed   
--------+---------------+-------------
 咖啡豆 | [  12,345.68] | [12,345.68]
 茶包   | [     350.00] | [350.]
 紙杯   | [     -80.50] | [-80.5]
 糖包   | [        .50] | [.5]
(4 rows)
```

淑芬說：「沒有 FM 時，前面會補空白。加上 FM 後空白不見了，咖啡豆的 12345.678 顯示為 12,345.68。不過茶包變成 350.，後面留了一個小數點；糖包則顯示成 .5。」

```
SELECT item,
 '[' || to_char(amount,'FM000,000.00') || ']' AS zero_filled,
 '[' || to_char(amount,'FM999,999.99') || ']' AS optional_digits
FROM format_demo ORDER BY id;
```

阿哲說：「再比較用 0 和用 9 的格式。」

```
  item  |  zero_filled  | optional_digits 
--------+---------------+-----------------
 咖啡豆 | [012,345.68]  | [12,345.68]
 茶包   | [000,350.00]  | [350.]
 紙杯   | [-000,080.50] | [-80.5]
 糖包   | [000,000.50]  | [.5]
(4 rows)
```

老周說：「用 0 時，不足的位數會補零。茶包是 000,350.00，糖包保留兩位小數，是 000,000.50。」

```
SELECT amount,
 to_char(amount,'FM999.99') AS narrow,
 pg_typeof(to_char(amount,'FM999.99')) AS result_type
FROM format_demo ORDER BY id;
```

淑芬說：「把整數部分縮成三位，並看看 to_char 傳回的型別。」

```
  amount   | narrow | result_type 
-----------+--------+-------------
 12345.678 | ###.## | text
       350 | 350.   | text
     -80.5 | -80.5  | text
       0.5 | .5     | text
(4 rows)
```

阿哲說：「咖啡豆超過位數，顯示為 ###.##，沒有出現錯誤訊息。傳回的型別是 text，所以適合用來顯示，計算時還是用原本的數字。」

```
SELECT item,
 to_char(ordered,'YYYY-MM-DD HH24:MI:SS') AS hour24,
 to_char(ordered,'FMMM/FMDD HH12:MI AM') AS hour12
FROM format_demo ORDER BY id;
```

老周說：「比較 24 小時制和 12 小時制的日期時間。」

```
  item  |       hour24        |    hour12    
--------+---------------------+--------------
 咖啡豆 | 2026-03-05 14:07:09 | 3/5 02:07 PM
 茶包   | 2026-03-06 08:30:00 | 3/6 08:30 AM
 紙杯   | 2026-03-07 00:15:00 | 3/7 12:15 AM
 糖包   |                     | 
(4 rows)
```

淑芬說：「咖啡豆是 2026-03-05 14:07:09，12 小時制是 3/5 02:07 PM。紙杯的 00:15 顯示為 12:15 AM。這裡的 FM 只作用在後面緊接的月份或日期，所以小時仍保留前面的零。糖包沒有訂貨時間，兩欄都是空值。」

```
SELECT item,
 '進貨單 ' || to_char(ordered,'YYYYMMDD') || '-' || to_char(id,'FM000')
 || '，金額 ' || to_char(amount,'FM999,999.00') || ' 元' AS receipt
FROM format_demo WHERE ordered IS NOT NULL ORDER BY id;
```

阿哲說：「把日期、編號和金額合成進貨單文字。」

```
  item  |                receipt                 
--------+----------------------------------------
 咖啡豆 | 進貨單 20260305-001，金額 12,345.68 元
 茶包   | 進貨單 20260306-002，金額 350.00 元
 紙杯   | 進貨單 20260307-003，金額 -80.50 元
(3 rows)
```

老周說：「第一筆是進貨單 20260305-001，金額 12,345.68 元。這次小數部分用 00，所以茶包的金額是 350.00。」

```
SELECT to_number('12,345.68','FM999,999.99') AS parsed_amount,
 to_date('2026/03/05','YYYY/MM/DD') AS parsed_date,
 to_timestamp('2026-03-05 14:07:09','YYYY-MM-DD HH24:MI:SS')::timestamp
   AS parsed_time;
```

淑芬說：「最後把格式化的文字轉回數字、日期和時間。」

```
 parsed_amount | parsed_date |     parsed_time     
---------------+-------------+---------------------
      12345.68 | 2026-03-05  | 2026-03-05 14:07:09
(1 row)
```

阿哲說：「to_number 得到 12345.68，to_date 得到 2026-03-05，to_timestamp 再轉成 timestamp 後是 2026-03-05 14:07:09。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.format_demo') IS NULL AS format_removed;
```

阿哲說：「確認示範資料表。」

```
 format_removed 
----------------
 t
(1 row)
```

老周說：「結果是 t，示範資料表已經不在了。」

```
\dt
```

淑芬說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只有 purchase 和 vendor。」

```
\di
```

老周說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

阿哲說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

淑芬說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

老周說：「看一下進貨。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

阿哲說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「金額如果要固定顯示兩位小數，小數部分可以用 00，前面再加上 FM 去掉多餘的空白。」

阿哲說：「這次茶包用 FM999,999.99 會留下小數點，改用 FM999,999.00 後就是 350.00。」

老周說：「格式的位數也要預留足夠，避免出現井字號。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百五十篇終端機畫面：用 to_char 調整數字和日期時間的顯示格式](/images/posts/pg-134-to-char-formatting/terminal.png)
