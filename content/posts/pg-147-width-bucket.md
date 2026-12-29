---
title: "用 width_bucket 將訂購數量分成不同區間"
date: 2026-12-29T08:05:01+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "統計", "width_bucket"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 IS JSON 檢查匯入的文字格式，這一篇用 width_bucket 將訂購數量分成等寬區間或自訂門檻，統計各區間筆數，並標出異常和未記錄的數量。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 IS JSON 檢查匯入的文字格式](/posts/pg-146-is-json/)

# 用 width_bucket 將訂購數量分成不同區間

淑芬說：「我想看看訂單大多是小量還是大量，方便安排包裝。」

阿哲說：「可以用 width_bucket，把數量放進不同的區間，並傳回區間編號。」

老周說：「邊界剛好相等的數字也要一起準備，看看會算在哪一段。」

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
CREATE TABLE order_qty_demo (id integer PRIMARY KEY, item text, qty integer);
```

老周說：「建立訂購數量示範表 order_qty_demo。」

```
CREATE TABLE
```

```
INSERT INTO order_qty_demo VALUES
 (1,'杯蓋',-1),
 (2,'糖包',0),
 (3,'茶包',19),
 (4,'咖啡豆',20),
 (5,'紙杯',45),
 (6,'攪拌棒',80),
 (7,'餐巾紙',100),
 (8,'紙袋',NULL);
```

淑芬說：「放入八筆資料，其中包含一筆誤填的負數和一筆沒有記錄數量的訂單。」

```
INSERT 0 8
```

阿哲說：「回覆 INSERT 0 8。」

```
SELECT id, item, qty,
 width_bucket(qty, 0, 80, 4) AS bucket
FROM order_qty_demo ORDER BY id;
```

老周說：「把 0 到 80 平均分成四段，每段 20。」

```
 id |  item  | qty | bucket 
----+--------+-----+--------
  1 | 杯蓋   |  -1 |      0
  2 | 糖包   |   0 |      1
  3 | 茶包   |  19 |      1
  4 | 咖啡豆 |  20 |      2
  5 | 紙杯   |  45 |      3
  6 | 攪拌棒 |  80 |      5
  7 | 餐巾紙 | 100 |      5
  8 | 紙袋   |     |       
(8 rows)
```

淑芬說：「0 和 19 在第 1 段，20 進入第 2 段，45 在第 3 段。小於 0 的是第 0 段，等於或大於 80 的是第 5 段。沒有數量的紙袋，結果是空值。」

```
SELECT width_bucket(qty, 0, 80, 4) AS bucket,
 count(*) AS orders,
 sum(qty) AS total_qty
FROM order_qty_demo
GROUP BY 1
ORDER BY 1;
```

阿哲說：「依區間統計訂單筆數和數量。」

```
 bucket | orders | total_qty 
--------+--------+-----------
      0 |      1 |        -1
      1 |      2 |        19
      2 |      1 |        20
      3 |      1 |        45
      5 |      2 |       180
        |      1 |          
(6 rows)
```

老周說：「第 1 段有兩筆，共 19。第 5 段也有兩筆，共 180。第 4 段沒有訂單，所以這裡沒有出現。」

```
SELECT id, item, qty,
 width_bucket(qty, ARRAY[10,30,80]) AS custom_bucket,
 width_bucket(qty, 80, 0, 4) AS reverse_bucket
FROM order_qty_demo ORDER BY id;
```

淑芬說：「改用 10、30、80 三個自訂門檻，同時看看從 80 往 0 反方向分段的結果。」

```
 id |  item  | qty | custom_bucket | reverse_bucket 
----+--------+-----+---------------+----------------
  1 | 杯蓋   |  -1 |             0 |              5
  2 | 糖包   |   0 |             0 |              5
  3 | 茶包   |  19 |             1 |              4
  4 | 咖啡豆 |  20 |             1 |              4
  5 | 紙杯   |  45 |             2 |              2
  6 | 攪拌棒 |  80 |             3 |              1
  7 | 餐巾紙 | 100 |             3 |              0
  8 | 紙袋   |     |               |               
(8 rows)
```

阿哲說：「自訂門檻中，小於 10 是第 0 段，80 以上是第 3 段。反方向分段從高往低算，攪拌棒的 80 在第 1 段，比 80 多的 100 則是第 0 段。」

```
SELECT b.bucket,
 count(o.id) AS orders
FROM generate_series(0,5) AS b(bucket)
LEFT JOIN order_qty_demo o
 ON width_bucket(o.qty, 0, 80, 4) = b.bucket
GROUP BY b.bucket
ORDER BY b.bucket;
```

老周說：「用 generate_series 補上原本四段分法中沒有訂單的區間。」

```
 bucket | orders 
--------+--------
      0 |      1
      1 |      2
      2 |      1
      3 |      1
      4 |      0
      5 |      2
(6 rows)
```

淑芬說：「第 4 段現在顯示 0 筆。沒有記錄數量的紙袋不在這六段裡。」

```
SELECT item, qty,
 CASE
   WHEN qty < 0 THEN '異常'
   WHEN width_bucket(qty, ARRAY[10,30,80]) = 0 THEN '少量'
   WHEN width_bucket(qty, ARRAY[10,30,80]) = 1 THEN '一般'
   WHEN width_bucket(qty, ARRAY[10,30,80]) = 2 THEN '中量'
   WHEN width_bucket(qty, ARRAY[10,30,80]) = 3 THEN '大量'
   ELSE '未記錄'
 END AS level
FROM order_qty_demo
ORDER BY id;
```

阿哲說：「用 CASE 把自訂門檻的結果轉成容易看懂的名稱，負數另外標示。」

```
  item  | qty | level  
--------+-----+--------
 杯蓋   |  -1 | 異常
 糖包   |   0 | 少量
 茶包   |  19 | 一般
 咖啡豆 |  20 | 一般
 紙杯   |  45 | 中量
 攪拌棒 |  80 | 大量
 餐巾紙 | 100 | 大量
 紙袋   |     | 未記錄
(8 rows)
```

老周說：「杯蓋是異常，糖包是少量，茶包和咖啡豆是一般，紙杯是中量，攪拌棒和餐巾紙是大量，紙袋是未記錄。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT to_regclass('public.order_qty_demo') IS NULL AS demo_removed;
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

阿哲說：「區間一樣寬時，指定起點、終點和段數就好；需要不同寬度時，可以傳入由小到大排列的門檻。」

老周說：「這次分成四段，等於終點 80 的資料卻被放在第 5 段，解讀時要注意。」

淑芬說：「今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百六十三篇終端機畫面：用 width_bucket 將訂購數量分成不同區間](/images/posts/pg-147-width-bucket/terminal.png)
