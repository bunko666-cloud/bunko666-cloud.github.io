---
title: "用 ANY 和 ALL 把資料和子查詢的結果做比較"
date: 2026-12-29T07:08:14+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "子查詢", "ANY", "ALL"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 WITH CHECK OPTION 限制透過檢視寫入的資料，這一篇用 ANY 和 ALL 把數量和子查詢傳回的多筆資料比較，再看子查詢含有空值或沒有資料時的結果。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 WITH CHECK OPTION 限制透過檢視寫入的資料](/posts/pg-127-view-check-option/)

# 用 ANY 和 ALL 把資料和子查詢的結果做比較

淑芬說：「我想找出數量比某些參考值大的品項，有時也想找比所有參考值都大的品項，要怎麼寫。」

阿哲說：「可以用子查詢搭配 ANY 或 ALL。ANY 是至少有一筆比較成立，ALL 是每一筆比較都成立。」

老周說：「那我們準備兩張示範表來看看。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「還是示範用的採購目錄。」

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
CREATE TABLE stock_demo (item text, qty integer);
```

老周說：「建立品項示範表 stock_demo。」

```
CREATE TABLE
```

```
INSERT INTO stock_demo VALUES
 ('咖啡豆',12),('茶包',28),('糖包',30),('紙杯',40),('攪拌棒',80);
```

淑芬說：「放入五個品項，數量分別是 12、28、30、40 和 80。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
CREATE TABLE reference_demo (id integer, qty integer);
```

老周說：「再建立 reference_demo，放要拿來比較的參考數量。」

```
CREATE TABLE
```

```
INSERT INTO reference_demo VALUES (1,20),(2,30),(3,50);
```

淑芬說：「放入三個參考數量。」

```
INSERT 0 3
```

阿哲說：「回覆 INSERT 0 3。」

```
SELECT * FROM reference_demo ORDER BY id;
```

老周說：「看看參考數量。」

```
 id | qty 
----+-----
  1 |  20
  2 |  30
  3 |  50
(3 rows)
```

淑芬說：「參考數量是 20、30 和 50。」

```
SELECT item, qty FROM stock_demo
WHERE qty > ANY (SELECT qty FROM reference_demo)
ORDER BY qty;
```

阿哲說：「先用大於 ANY，找出至少比一個參考數量大的品項。」

```
  item  | qty 
--------+-----
 茶包   |  28
 糖包   |  30
 紙杯   |  40
 攪拌棒 |  80
(4 rows)
```

老周說：「有茶包 28、糖包 30、紙杯 40 和攪拌棒 80。這四個都比 20 大，只有咖啡豆 12 沒有出現。」

```
SELECT item, qty FROM stock_demo
WHERE qty > ALL (SELECT qty FROM reference_demo)
ORDER BY qty;
```

淑芬說：「改成大於 ALL，找出比每一個參考數量都大的品項。」

```
  item  | qty 
--------+-----
 攪拌棒 |  80
(1 row)
```

阿哲說：「只剩攪拌棒 80，因為只有它比 20、30 和 50 都大。」

```
SELECT item, qty,
 qty = ANY (SELECT qty FROM reference_demo) AS equal_any,
 qty <> ALL (SELECT qty FROM reference_demo) AS different_all
FROM stock_demo ORDER BY qty;
```

老周說：「再比較等於 ANY 和不等於 ALL。」

```
  item  | qty | equal_any | different_all 
--------+-----+-----------+---------------
 咖啡豆 |  12 | f         | t
 茶包   |  28 | f         | t
 糖包   |  30 | t         | f
 紙杯   |  40 | f         | t
 攪拌棒 |  80 | f         | t
(5 rows)
```

淑芬說：「只有糖包 30 的 equal_any 是 t，因為參考數量裡有 30。等於 ANY 和 IN 的意思相同。其他四個品項的 different_all 是 t，表示它們和每一個參考數量都不同。」

```
INSERT INTO reference_demo VALUES (4,NULL);
```

阿哲說：「在參考表加入一筆空值。」

```
INSERT 0 1
```

老周說：「回覆 INSERT 0 1。」

```
SELECT item, qty,
 qty > ANY (SELECT qty FROM reference_demo) AS greater_any,
 qty > ALL (SELECT qty FROM reference_demo) AS greater_all
FROM stock_demo ORDER BY qty;
```

淑芬說：「把大於 ANY 和大於 ALL 的結果直接列出來。」

```
  item  | qty | greater_any | greater_all 
--------+-----+-------------+-------------
 咖啡豆 |  12 |             | f
 茶包   |  28 | t           | f
 糖包   |  30 | t           | f
 紙杯   |  40 | t           | f
 攪拌棒 |  80 | t           | 
(5 rows)
```

阿哲說：「咖啡豆 12 的 greater_any 是空白，也就是空值，因為它和其他參考數量比較都不成立，和空值比較則無法確定。茶包、糖包、紙杯和攪拌棒的 greater_any 仍是 t。攪拌棒 80 的 greater_all 變成空值，其他四個都是 f。WHERE 只會留下結果為 t 的資料。」

```
SELECT
 12 > ANY (SELECT qty FROM reference_demo WHERE id = 99) AS any_empty,
 12 > ALL (SELECT qty FROM reference_demo WHERE id = 99) AS all_empty;
```

老周說：「最後看看子查詢沒有傳回任何資料時會怎樣。」

```
 any_empty | all_empty 
-----------+-----------
 f         | t
(1 row)
```

淑芬說：「any_empty 是 f，all_empty 是 t。沒有任何一筆可以讓比較成立，所以 ANY 是假；也沒有任何一筆讓比較不成立，所以 ALL 是真。」

```
ROLLBACK;
```

阿哲說：「示範結束，退回整個交易。」

```
ROLLBACK
```

老周說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.stock_demo') IS NULL AS stock_removed,
       to_regclass('public.reference_demo') IS NULL AS reference_removed;
```

淑芬說：「確認兩張示範資料表。」

```
 stock_removed | reference_removed 
---------------+-------------------
 t             | t
(1 row)
```

阿哲說：「兩個欄位都是 t，示範資料表已經不在了。」

```
\dt
```

老周說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

淑芬說：「只有 purchase 和 vendor。」

```
\di
```

阿哲說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

老周說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

淑芬說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

阿哲說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

老周說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

阿哲說：「看一下進貨。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

淑芬說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

阿哲說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

老周說：「大於 ANY 只要比子查詢中的至少一筆大，大於 ALL 則要比每一筆都大。」

淑芬說：「這次大於 ANY 找到四個品項，大於 ALL 只找到攪拌棒。加入空值後，有兩個比較結果變成空值。」

阿哲說：「如果子查詢可能沒有資料，也要記得 ANY 會得到假，ALL 會得到真。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十四篇終端機畫面：用 ANY 和 ALL 把資料和子查詢的結果做比較](/images/posts/pg-128-any-all-subquery/terminal.png)
