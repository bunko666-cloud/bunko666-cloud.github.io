---
title: "找出還沒有進貨的供應商"
date: 2026-12-28T23:30:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "EXISTS", "NOT EXISTS"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想知道供應商名單裡，哪一家還沒有進貨紀錄。阿哲先看供應商和進貨兩張表，再用 EXISTS 找出至少有一筆進貨的供應商，用 NOT EXISTS 找出還沒有進貨的供應商。接著從進貨這一邊確認供應商都在名單裡，再把 NOT EXISTS 和 LEFT JOIN 留下空值的寫法、NOT IN 的寫法比較，三種都得到港口杯行。"
---

上一篇：[把同一組的品名接成一串](/posts/pg-27-string-agg/)

# 找出還沒有進貨的供應商

淑芬翻著供應商名單，問阿哲。

「名單上有三家供應商，可是我記得有一家這陣子都沒有進貨。要怎麼把這一家找出來。」

阿哲說：「可以用 EXISTS。EXISTS 後面放一句查詢，只要那句查詢找得到至少一列，條件就算成立。反過來，NOT EXISTS 是那句查詢一列都找不到時，條件才成立。」

老周說：「所以 NOT EXISTS 就是在找對不上的那一邊。」

阿哲說：「對。今天我們先看供應商和進貨兩張表，再用 EXISTS 找出至少有一筆進貨的供應商，用 NOT EXISTS 找出還沒有進貨的供應商。接著從進貨這一邊確認供應商都在名單裡，再把 NOT EXISTS 和 LEFT JOIN、NOT IN 的寫法比較。我們先進到 `island_light`。」

```
psql -d island_light
```

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

淑芬說：「供應商有山嵐茶行、港口杯行和青山紙品，一共三家。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

老周說：「五筆進貨裡，只有山嵐茶行和青山紙品。港口杯行沒有出現。」

阿哲說：「先用 EXISTS 找出至少有一筆進貨的供應商。外面從 vendor 一列一列看，裡面的查詢去 purchase 找 supplier 等於這一家名稱的進貨。」

```
SELECT v.name, v.city
FROM vendor v
WHERE EXISTS (SELECT 1 FROM purchase p WHERE p.supplier = v.name)
ORDER BY v.name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 青山紙品 | 台北
(2 rows)
```

淑芬說：「山嵐茶行和青山紙品，兩家都有進貨。」

阿哲說：「裡面寫 SELECT 1 就可以，因為 EXISTS 只在乎找不找得到，不在乎找到的那一列寫了什麼。山嵐茶行有兩筆進貨，結果裡也只出現一次，EXISTS 不會因為對到好幾筆就把供應商重複列出來。」

淑芬說：「那還沒有進貨的呢。」

阿哲說：「把 EXISTS 前面加上 NOT，就變成找不到任何一筆進貨的供應商。」

```
SELECT v.name, v.city
FROM vendor v
WHERE NOT EXISTS (SELECT 1 FROM purchase p WHERE p.supplier = v.name)
ORDER BY v.name;
```

```
   name   | city 
----------+------
 港口杯行 | 基隆
(1 row)
```

淑芬說：「港口杯行，在基隆。就是這一家。」

老周說：「兩家有進貨，一家沒有，加起來剛好三家。」

阿哲說：「也可以反過來，從進貨這一邊看。這次外面是 purchase，裡面去 vendor 找名稱等於這筆進貨 supplier 的供應商。」

```
SELECT p.item, p.qty, p.supplier
FROM purchase p
WHERE EXISTS (SELECT 1 FROM vendor v WHERE v.name = p.supplier)
ORDER BY p.item;
```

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

老周說：「五筆都在。」

阿哲說：「這是因為 purchase 的 supplier 有外鍵，指向 vendor 的 name，所以每一筆進貨的供應商都一定在名單裡。等一下看 `\d purchase` 時，可以看到這個外鍵。」

淑芬說：「不用 EXISTS，也可以找出港口杯行嗎。」

阿哲說：「可以。先用 LEFT JOIN 把供應商和進貨接起來。LEFT JOIN 會保留左邊 vendor 的每一家，對不到進貨的那一家，右邊的欄位就是空的。」

```
SELECT v.name, v.city, p.item
FROM vendor v
LEFT JOIN purchase p ON p.supplier = v.name
ORDER BY v.name, p.item;
```

```
   name   | city |  item  
----------+------+--------
 山嵐茶行 | 台中 | 咖啡豆
 山嵐茶行 | 台中 | 茶包
 港口杯行 | 基隆 | 
 青山紙品 | 台北 | 攪拌棒
 青山紙品 | 台北 | 糖包
 青山紙品 | 台北 | 紙杯
(6 rows)
```

老周說：「港口杯行那一列的 item 是空的。」

阿哲說：「對，只留下右邊是空的那幾列，就是沒有進貨的供應商。這裡檢查 p.supplier IS NULL。」

```
SELECT v.name, v.city
FROM vendor v
LEFT JOIN purchase p ON p.supplier = v.name
WHERE p.supplier IS NULL
ORDER BY v.name;
```

```
   name   | city 
----------+------
 港口杯行 | 基隆
(1 row)
```

淑芬說：「也是港口杯行，和 NOT EXISTS 一樣。」

阿哲說：「還有一種寫法是 NOT IN。括號裡列出所有進貨的 supplier，外面留下名稱不在這份清單裡的供應商。」

```
SELECT name, city
FROM vendor
WHERE name NOT IN (SELECT supplier FROM purchase)
ORDER BY name;
```

```
   name   | city 
----------+------
 港口杯行 | 基隆
(1 row)
```

老周說：「三種寫法都得到港口杯行。」

阿哲說：「這次結果相同。NOT EXISTS 直接寫出想問的問題，也就是這一家沒有任何一筆進貨，讀起來比較接近原本的意思。LEFT JOIN 要先接起來，再挑出空的那一邊。」

老周說：「最後確認資料有沒有變。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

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

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

老周說：「供應商還是三家，進貨還是五筆，內容也都一樣。」

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

```
\dv
```

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

```
\d vendor
```

```
             Table "public.vendor"
 Column | Type | Collation | Nullable | Default 
--------+------+-----------+----------+---------
 name   | text |           | not null | 
 city   | text |           |          | 
Indexes:
    "vendor_pkey" PRIMARY KEY, btree (name)
Referenced by:
    TABLE "purchase" CONSTRAINT "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

```
\d purchase
```

```
               Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default 
----------+---------+-----------+----------+---------
 item     | text    |           |          | 
 qty      | integer |           |          | 
 supplier | text    |           |          | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

```
\q
```

淑芬說：「三個索引和兩個檢視都還在，外鍵也還在，兩張表都沒有改變。」

阿哲把這幾句寫在一起。「`EXISTS (子查詢)` 在子查詢至少找到一列時成立，`NOT EXISTS (子查詢)` 在子查詢一列都找不到時成立。子查詢裡用 `p.supplier = v.name` 把裡面和外面連起來，裡面寫 `SELECT 1` 就可以。從 vendor 用 NOT EXISTS 找 purchase，就能找出還沒有進貨的供應商。同樣的結果也可以用 LEFT JOIN 接起來再寫 `WHERE p.supplier IS NULL`，或用 `NOT IN (SELECT supplier FROM purchase)` 得到。」

下面是實際在終端機跑過的畫面。

![第四十四篇終端機畫面：找出還沒有進貨的供應商](/images/posts/pg-28-exists/terminal.png)
