---
title: "用 regexp_count 和 regexp_instr 統計並定位訂單編號"
date: 2026-12-29T08:10:22+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "字串", "regexp_count", "regexp_instr"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 array_positions 找出配送路線中的站點，這一篇用 regexp_count 計算送貨備註中的訂單編號，再用 regexp_instr 找出編號的位置，並彙總所有備註。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 array_positions 找出配送路線中的站點](/posts/pg-148-array-positions/)

# 用 regexp_count 和 regexp_instr 統計並定位訂單編號

淑芬說：「有些送貨備註裡寫了好幾個訂單編號，我想統計總共有幾張，也想找到每個編號的位置。」

阿哲說：「regexp_count 可以計算符合規則的次數，regexp_instr 可以找出位置。」

老周說：「有人會把編號寫成小寫，這也要一起處理。」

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
CREATE TABLE note_demo (id integer PRIMARY KEY, note text);
```

老周說：「建立送貨備註示範表 note_demo。」

```
CREATE TABLE
```

```
INSERT INTO note_demo VALUES
 (1,'PO-101 送咖啡豆，PO-102 送茶包，po-103 送糖包'),
 (2,'PO-201 送紙杯'),
 (3,'今天休息'),
 (4,''),
 (5,NULL),
 (6,'aaaa');
```

淑芬說：「放入六筆資料，包含多個訂單、單一訂單、沒有訂單、空字串、空值，以及一段用來測試重複字元的文字。」

```
INSERT 0 6
```

阿哲說：「回覆 INSERT 0 6。」

```
SELECT * FROM note_demo ORDER BY id;
```

老周說：「先看原始備註。」

```
 id |                     note                      
----+-----------------------------------------------
  1 | PO-101 送咖啡豆，PO-102 送茶包，po-103 送糖包
  2 | PO-201 送紙杯
  3 | 今天休息
  4 | 
  5 | 
  6 | aaaa
(6 rows)
```

淑芬說：「第一筆有兩個大寫的 PO 和一個小寫的 po。第四筆是剛才放入的空字串，第五筆是空值。」

```
SELECT id,
 regexp_count(note, 'PO-[0-9]+') AS sensitive,
 regexp_count(note, 'PO-[0-9]+', 1, 'i') AS ignore_case
FROM note_demo ORDER BY id;
```

阿哲說：「計算 PO- 後面接著一個以上數字的次數，並比較是否區分大小寫。」

```
 id | sensitive | ignore_case 
----+-----------+-------------
  1 |         2 |           3
  2 |         1 |           1
  3 |         0 |           0
  4 |         0 |           0
  5 |           |            
  6 |         0 |           0
(6 rows)
```

老周說：「預設會區分大小寫，第一筆只算到 2 次。加上 i 忽略大小寫後是 3 次。空字串算出 0 次，空值則傳回空值。」

```
SELECT id,
 regexp_count(note, 'PO-[0-9]+', 1, 'i') AS from_start,
 regexp_count(note, 'PO-[0-9]+', 8, 'i') AS from_eighth
FROM note_demo WHERE id = 1;
```

淑芬說：「改從第一筆備註的第 8 個字元開始計算。」

```
 id | from_start | from_eighth 
----+------------+-------------
  1 |          3 |           2
(1 row)
```

阿哲說：「跳過第一個編號後，剩下 2 次。」

```
SELECT n AS occurrence,
 regexp_instr(note, 'PO-[0-9]+', 1, n, 0, 'i') AS start_position,
 regexp_instr(note, 'PO-[0-9]+', 1, n, 1, 'i') AS after_end,
 regexp_substr(note, 'PO-[0-9]+', 1, n, 'i') AS order_code
FROM note_demo
CROSS JOIN LATERAL generate_series(1, regexp_count(note, 'PO-[0-9]+', 1, 'i')) AS n
WHERE id = 1
ORDER BY n;
```

老周說：「依符合的次數逐一列出每個編號，以及它開始的位置和結束後的下一個位置。」

```
 occurrence | start_position | after_end | order_code 
------------+----------------+-----------+------------
          1 |              1 |         7 | PO-101
          2 |             13 |        19 | PO-102
          3 |             24 |        30 | po-103
(3 rows)
```

淑芬說：「regexp_instr 預設或指定 0 時，傳回編號開始的位置，三個編號分別從第 1、13、24 個字元開始。指定 1 時，傳回結束後的下一個位置，例如 PO-101 有 6 個字元，所以是第 7 個位置。regexp_substr 則取出編號本身。」

```
SELECT id,
 regexp_count(note, 'aa') AS pair_count,
 regexp_instr(note, 'PO-[0-9]+') AS first_order
FROM note_demo
WHERE id IN (2,3,5,6)
ORDER BY id;
```

阿哲說：「看看 aaaa 裡會算出幾個 aa，以及找不到訂單編號時的位置。」

```
 id | pair_count | first_order 
----+------------+-------------
  2 |          0 |           1
  3 |          0 |           0
  5 |            |            
  6 |          2 |           0
(4 rows)
```

老周說：「aaaa 只算出 2 個 aa，因為每次符合的部分不會重疊。第三筆沒有訂單，regexp_instr 傳回 0；第二筆的訂單從第 1 個字元開始。」

```
SELECT coalesce(sum(regexp_count(note, 'PO-[0-9]+', 1, 'i')), 0) AS all_orders,
 count(*) FILTER (WHERE regexp_count(note, 'PO-[0-9]+', 1, 'i') > 0) AS notes_with_orders
FROM note_demo;
```

淑芬說：「彙總所有備註中的訂單編號數量。」

```
 all_orders | notes_with_orders 
------------+-------------------
          4 |                 2
(1 row)
```

阿哲說：「共有 4 個訂單編號，分布在 2 筆備註中。sum 會略過空值。」

```
ROLLBACK;
```

老周說：「示範結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.note_demo') IS NULL AS demo_removed;
```

阿哲說：「確認示範資料表。」

```
 demo_removed 
--------------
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

淑芬說：「要知道有幾個就用 regexp_count，要知道在哪裡就用 regexp_instr，要取出內容就用 regexp_substr。」

阿哲說：「這次加總是 4 張訂單。大小寫都算進去，才不會漏掉小寫的 po-103。」

老周說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十五篇終端機畫面：用 regexp_count 和 regexp_instr 統計並定位訂單編號](/images/posts/pg-149-regexp-count/terminal.png)
