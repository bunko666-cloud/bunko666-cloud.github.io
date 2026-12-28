---
title: "替兩張表加上規則，擋住對不上的資料"
date: 2026-12-28T18:08:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "主鍵", "外鍵"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "老周擔心供應商被重複寫入，或進貨寫到供應商表裡沒有的名字。阿哲替兩張表加上主鍵和外鍵，對不上的寫入會被擋下來。"
---

上一篇：[把供應商另放一張表，再對起來](/posts/pg-06-join/)

老周看著供應商那張表。

「城市已經另外放了。」他說。「可是如果有人把青山紙品再寫一次，或者進貨寫了一家供應商表裡沒有的名字，資料庫現在會不會擋下來？」

淑芬說：「供應商表裡，同一家只該有一列。進貨寫的供應商，也應該是供應商表裡已經有的。」

阿哲說：「可以替這兩張表加上規則。加上之後，對不上的寫入會被擋下來，原本已經對上的資料不會被改掉。」

```
psql -d island_light
```

```
\d vendor
```

```
             Table "public.vendor"
 Column | Type | Collation | Nullable | Default 
--------+------+-----------+----------+---------
 name   | text |           |          | 
 city   | text |           |          | 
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
```

淑芬說：「現在兩張表都還沒有這種規則。」

```
ALTER TABLE vendor ADD PRIMARY KEY (name);
```

```
ALTER TABLE
```

阿哲說：「`PRIMARY KEY` 是主鍵。這裡指定 `name`，同一家供應商的名字就不能出現兩次，這一欄也不能是空的。」

```
INSERT INTO vendor (name, city) VALUES ('青山紙品', '台北');
```

```
ERROR:  duplicate key value violates unique constraint "vendor_pkey"
DETAIL:  Key (name)=(青山紙品) already exists.
```

老周說：「青山紙品已經在表裡了，所以這一次沒有寫進去。」

```
ALTER TABLE purchase ADD CONSTRAINT purchase_supplier_fkey FOREIGN KEY (supplier) REFERENCES vendor (name);
```

```
ALTER TABLE
```

淑芬說：「`FOREIGN KEY` 是外鍵。進貨表的 `supplier`，要對到供應商表的 `name`。`REFERENCES vendor (name)` 就是這個意思。」

```
INSERT INTO purchase (item, qty, supplier) VALUES ('杯蓋', 10, '山邊杯行');
```

```
ERROR:  insert or update on table "purchase" violates foreign key constraint "purchase_supplier_fkey"
DETAIL:  Key (supplier)=(山邊杯行) is not present in table "vendor".
```

阿哲說：「山邊杯行不在供應商表裡，所以這筆進貨沒有寫進去。」

「如果要把還有進貨的供應商刪掉呢？」老周問。

```
DELETE FROM vendor WHERE name = '青山紙品';
```

```
ERROR:  update or delete on table "vendor" violates foreign key constraint "purchase_supplier_fkey" on table "purchase"
DETAIL:  Key (name)=(青山紙品) is still referenced from table "purchase".
```

淑芬說：「青山紙品還有進貨對著它，所以刪不掉。」

```
\d vendor
```

```
             Table "public.vendor"
 Column  | Type | Collation | Nullable | Default 
---------+------+-----------+----------+---------
 name    | text |           | not null | 
 city    | text |           |          | 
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
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

阿哲說：「`\d` 現在看得到主鍵和外鍵。`name` 這一欄也變成 `not null`，不能是空的。」

```
SELECT * FROM vendor ORDER BY name;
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
SELECT * FROM purchase ORDER BY item;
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

老周說：「被擋下來的那幾次，沒有改到原來的資料。供應商還是三家，進貨還是五筆。」

```
\q
```

淑芬把這幾句寫在一起。「主鍵用 `PRIMARY KEY`，同一家供應商不能重複。外鍵用 `FOREIGN KEY`，進貨的供應商必須已經在供應商表裡。還有進貨對著的供應商，也不能直接刪掉。」

下面是實際在終端機跑過的畫面。

![第二十三篇終端機畫面：替兩張表加上規則，擋住對不上的資料](/images/posts/pg-07-keys/terminal.png)
