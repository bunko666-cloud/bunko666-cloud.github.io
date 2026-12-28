---
title: "資料已存在就改，不存在就新增"
date: 2026-12-28T23:33:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "INSERT", "ON CONFLICT"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬整理供應商名單，有的是新的供應商，有的是已經在名單裡、只是城市要更新。阿哲先看 vendor 和它的主鍵，再在交易裡用 INSERT ... ON CONFLICT 示範。新的供應商會直接新增，已經存在的供應商用 DO NOTHING 就不改，用 DO UPDATE 就改成新的城市，也可以加上 WHERE，只在城市真的不同時才改。最後 ROLLBACK，名單回到原來的三家。"
---

上一篇：[找出還沒有進貨的供應商](/posts/pg-28-exists/)

# 資料已存在就改，不存在就新增

淑芬拿著一份整理好的供應商名單，問阿哲。

「這份名單裡，有一家是新的供應商，也有一家本來就在我們的名單裡，只是城市寫得不一樣。我不知道哪一家已經存在，要先查一次再決定新增還是修改嗎。」

阿哲說：「可以不用先查。INSERT 後面加上 ON CONFLICT，資料庫會自己判斷。要寫入的那一列如果和已經存在的資料衝突，就照 ON CONFLICT 後面寫的方式處理。DO NOTHING 是什麼都不做，DO UPDATE 是改成新的內容。」

老周說：「不存在就新增，已存在就看我們要不要改。這樣一份名單就能用同一種寫法處理。」

阿哲說：「對。今天我們用供應商表 vendor 來試，因為 vendor 的 name 是主鍵，同一個名稱不會出現兩次，剛好可以拿來判斷衝突。我們在交易裡做，最後撤回，名單不會改變。先進到 `island_light`。」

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

淑芬說：「現在有山嵐茶行在台中、港口杯行在基隆、青山紙品在台北。」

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

阿哲說：「下面的 Indexes 寫著 vendor_pkey PRIMARY KEY, btree (name)，表示 name 是主鍵。主鍵本身就是唯一的，所以 ON CONFLICT 可以直接指定 (name)，不用另外加限制。」

老周說：「先開始一個交易。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「提示變成了 `island_light=*>`，表示現在在交易裡。先寫入一家新的供應商，山城杯行，在新竹。」

```
INSERT INTO vendor (name, city) VALUES ('山城杯行', '新竹')
ON CONFLICT (name) DO NOTHING
RETURNING name, city;
```

```
   name   | city 
----------+------
 山城杯行 | 新竹
(1 row)

INSERT 0 1
```

淑芬說：「RETURNING 拿回了山城杯行和新竹，下面的 INSERT 0 1 表示新增了一列。」

阿哲說：「山城杯行原本不在名單裡，沒有衝突，所以這一句就和一般的 INSERT 一樣，直接新增。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山城杯行 | 新竹
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(4 rows)
```

老周說：「交易裡變成四家了。」

淑芬說：「如果寫入的是已經存在的供應商呢。」

阿哲說：「我們再寫一次山嵐茶行，城市故意寫成台北。這次一樣用 DO NOTHING。」

```
INSERT INTO vendor (name, city) VALUES ('山嵐茶行', '台北')
ON CONFLICT (name) DO NOTHING
RETURNING name, city;
```

```
 name | city 
------+------
(0 rows)

INSERT 0 0
```

老周說：「沒有拿回任何一列，INSERT 0 0 表示沒有新增。」

阿哲說：「山嵐茶行的名稱已經存在，和主鍵衝突了。DO NOTHING 遇到衝突就跳過這一句，不會出錯，也不會改原本的資料。RETURNING 只會拿回真的寫入或修改的列，所以這裡是 0 列。」

```
SELECT name, city FROM vendor WHERE name = '山嵐茶行';
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
(1 row)
```

淑芬說：「山嵐茶行還是台中，沒有被改成台北。」

阿哲說：「如果已存在的時候，希望改成新的城市，就把 DO NOTHING 換成 DO UPDATE。EXCLUDED 代表這次想寫入、卻因為衝突沒有寫進去的那一列。EXCLUDED.city 就是這次帶來的城市。」

```
INSERT INTO vendor (name, city) VALUES ('山嵐茶行', '南投')
ON CONFLICT (name) DO UPDATE SET city = EXCLUDED.city
RETURNING name, city;
```

```
   name   | city 
----------+------
 山嵐茶行 | 南投
(1 row)

INSERT 0 1
```

淑芬說：「拿回來的是山嵐茶行和南投。」

阿哲說：「這次遇到衝突，資料庫改成修改原本那一列，把 city 設成 EXCLUDED.city，也就是南投。INSERT 後面的數字是 1，表示有一列被新增或修改。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山城杯行 | 新竹
 山嵐茶行 | 南投
 港口杯行 | 基隆
 青山紙品 | 台北
(4 rows)
```

老周說：「山嵐茶行變成南投了，還是四家，沒有多出一列。」

淑芬說：「如果帶來的城市和原本一樣，也會去改嗎。」

阿哲說：「可以在 DO UPDATE 後面加上 WHERE，只在條件成立時才修改。這裡用 IS DISTINCT FROM 比較原本的 city 和新帶來的 EXCLUDED.city，兩個不同時條件才成立。先試港口杯行，城市還是基隆。」

```
INSERT INTO vendor (name, city) VALUES ('港口杯行', '基隆')
ON CONFLICT (name) DO UPDATE SET city = EXCLUDED.city
WHERE vendor.city IS DISTINCT FROM EXCLUDED.city
RETURNING name, city;
```

```
 name | city 
------+------
(0 rows)

INSERT 0 0
```

老周說：「0 列，INSERT 0 0。城市一樣，就沒有修改。」

阿哲說：「對，港口杯行原本就是基隆，條件不成立，所以這一列不動。再用同一個寫法，把港口杯行的城市寫成花蓮。」

```
INSERT INTO vendor (name, city) VALUES ('港口杯行', '花蓮')
ON CONFLICT (name) DO UPDATE SET city = EXCLUDED.city
WHERE vendor.city IS DISTINCT FROM EXCLUDED.city
RETURNING name, city;
```

```
   name   | city 
----------+------
 港口杯行 | 花蓮
(1 row)

INSERT 0 1
```

淑芬說：「這次城市不同，港口杯行改成花蓮了。」

```
SELECT name, city FROM vendor ORDER BY name;
```

```
   name   | city 
----------+------
 山城杯行 | 新竹
 山嵐茶行 | 南投
 港口杯行 | 花蓮
 青山紙品 | 台北
(4 rows)
```

老周說：「交易裡是山城杯行新竹、山嵐茶行南投、港口杯行花蓮、青山紙品台北。」

阿哲說：「這些都是練習，現在撤回。」

```
ROLLBACK;
```

```
ROLLBACK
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

淑芬說：「山城杯行不見了，山嵐茶行回到台中，港口杯行回到基隆，又是原來的三家。」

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

老周說：「進貨還是五筆，內容也一樣。」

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

淑芬說：「三個索引和兩個檢視都還在，vendor 還是只有主鍵，沒有多出新的限制。」

阿哲把這幾句寫在一起。「`INSERT ... ON CONFLICT (name) DO NOTHING` 在名稱已經存在時跳過，不新增也不修改。`ON CONFLICT (name) DO UPDATE SET city = EXCLUDED.city` 在名稱已經存在時，把城市改成這次帶來的城市。`EXCLUDED` 代表這次想寫入的那一列。DO UPDATE 後面可以加 `WHERE`，例如 `WHERE vendor.city IS DISTINCT FROM EXCLUDED.city`，只在城市不同時才修改。ON CONFLICT 指定的欄位要有唯一限制或主鍵，vendor 的 name 是主鍵，所以不用另外加。這次都在交易裡做，最後用 `ROLLBACK` 撤回，練習用的資料沒有改變。」

下面是實際在終端機跑過的畫面。

![第四十五篇終端機畫面：資料已存在就改，不存在就新增](/images/posts/pg-29-upsert/terminal.png)
