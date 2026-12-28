---
title: "替常查的欄位加上索引"
date: 2026-12-28T22:25:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "索引", "CREATE INDEX"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬常常查某一家供應商的進貨，也常常挑數量比較多的品項。阿哲先列出目前的索引，看到主鍵自動帶的 vendor_pkey，再替進貨的供應商和數量欄位各建一個索引，並確認查詢結果和資料都沒有改變。"
---

上一篇：[在交易裡刪掉資料，再撤回](/posts/pg-14-delete/)

# 替常查的欄位加上索引

淑芬又在查青山紙品的進貨。

「我常常要看某一家供應商送了什麼，也常常要挑出數量比較多的品項。」她說。「每次都從頭找，資料以後變多了，會不會愈來愈慢。」

老周說：「帳冊後面如果有目錄，要找哪一頁就先翻目錄，不用一頁一頁看過去。資料庫裡有沒有類似的東西。」

阿哲說：「有。索引就是資料庫的目錄。`CREATE INDEX` 替某一個欄位建一個索引，之後用那個欄位來找資料，資料庫可以先查索引。主鍵在建立的時候，也會自動帶一個索引。我們先用 `\di` 看看現在有哪些索引。」

```
psql -d island_light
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

阿哲說：「進貨還是這五筆。先看索引。」

```
\di
```

```
                List of indexes
 Schema |    Name     | Type  | Owner | Table  
--------+-------------+-------+-------+--------
 public | vendor_pkey | index | box   | vendor
(1 row)
```

淑芬說：「`\di` 列出索引。現在只有一個 `vendor_pkey`，在供應商 `vendor` 這張表上。」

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

老周說：「`\d vendor` 下面的 `Indexes` 寫著 `"vendor_pkey" PRIMARY KEY, btree (name)`。第二十三篇把供應商名稱設成主鍵的時候，這個索引就一起建好了。`btree` 是這個索引的種類，PostgreSQL 預設用的就是它。」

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
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

淑芬說：「進貨 `purchase` 這張表沒有 `Indexes` 這一段，只有外鍵 `purchase_supplier_fkey`。外鍵是規則，不是索引。所以進貨這張表現在沒有索引。」

阿哲說：「那就替常查的供應商欄位加一個。」

```
CREATE INDEX purchase_supplier_idx ON purchase (supplier);
```

```
CREATE INDEX
```

```
\di
```

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(2 rows)
```

老周說：「`CREATE INDEX` 後面是索引的名字 `purchase_supplier_idx`，`ON purchase (supplier)` 表示建在進貨這張表的供應商欄位上。現在 `\di` 列出兩個索引，新的這個在 `purchase` 上。」

```
SELECT item, qty, supplier FROM purchase WHERE supplier = '青山紙品' ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

淑芬說：「查青山紙品的進貨，寫法跟以前一樣，得到攪拌棒 80、糖包 30、紙杯 40。加上索引不會改變查詢的寫法，也不會改變查出來的結果。」

「數量也常常拿來挑。」老周說。

```
CREATE INDEX purchase_qty_idx ON purchase (qty);
```

```
CREATE INDEX
```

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

阿哲說：「`purchase_qty_idx` 建在數量 `qty` 上。現在 `\di` 列出三個索引，進貨這張表有兩個。」

```
SELECT item, qty FROM purchase WHERE qty >= 30 ORDER BY qty;
```

```
  item  | qty 
--------+-----
 糖包   |  30
 紙杯   |  40
 攪拌棒 |  80
(3 rows)
```

淑芬說：「數量至少 30 的，照數量排，是糖包 30、紙杯 40、攪拌棒 80。咖啡豆 12 和茶包 28 不到 30，所以沒有列出來。」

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

老周說：「再看一次 `\d purchase`，現在多了 `Indexes` 這一段，列出 `"purchase_qty_idx" btree (qty)` 和 `"purchase_supplier_idx" btree (supplier)`。外鍵 `purchase_supplier_fkey` 也還在。」

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

```
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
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
\q
```

淑芬把這幾句寫在一起。「`\di` 列出索引。`\d` 加上表名，可以看到這張表有哪些索引。`CREATE INDEX` 名字 `ON` 表名，後面括號裡寫欄位，就替那個欄位加上索引。」

老周說：「這次建了兩個索引，都留著。進貨的資料沒有動，仍然是五筆，茶包仍然是 28，兩個檢視也都還在。」

下面是實際在終端機跑過的畫面。

![第三十一篇終端機畫面：替常查的欄位加上索引](/images/posts/pg-15-index/terminal.png)
