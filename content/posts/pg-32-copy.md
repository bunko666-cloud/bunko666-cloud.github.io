---
title: "把查詢結果匯出成檔案"
date: 2026-12-28T23:44:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "COPY", "CSV", "匯出"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想把進貨資料交給外面的人，對方要用試算表打開。阿哲用 psql 的用戶端 copy 指令把 purchase 整張表匯出成 CSV，加上 HEADER，離開 psql 後用 cat 看檔案內容。接著把一個查詢的結果匯出成另一個檔案，只留下品項和數量，並照品項排序。最後比較 COPY TO STDOUT 和用戶端 copy 的 TO STDOUT，兩者都把結果印在畫面上，沒有寫檔。全程只匯出，最後確認資料沒有改變。"
---

上一篇：[用 ROLLUP 同時看分組和小計](/posts/pg-31-rollup/)

# 把查詢結果匯出成檔案

淑芬拿著手機走過來，對阿哲說：「外面的人想看我們這週的進貨，可是他們不用資料庫，只會用試算表。我總不能一筆一筆抄給他們吧。」

阿哲說：「不用抄。把查詢結果匯出成 CSV 檔，試算表就能直接打開。」

老周說：「匯出之後，資料庫裡的資料會不會被動到。」

阿哲說：「不會。匯出只是讀出來寫成檔案，資料表本身不會改變。今天只做匯出，不做匯入。」

阿哲先看一下目前所在的目錄，以及準備放匯出檔的 `匯出` 資料夾。

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
ls 匯出
```

淑芬說：「資料夾是空的。」

阿哲說：「對，等一下匯出的檔案都會放在這裡。先進到 `island_light`，看一下進貨。」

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

老周說：「五筆，和我手上的單子一樣。」

阿哲說：「要把整張表匯出，用 `\copy`。前面有一個反斜線，它是 psql 的指令，不是 SQL，所以結尾不用分號。檔案會寫在我們這一端，也就是執行 psql 的這個目錄底下。」

```
\copy purchase TO '匯出/進貨.csv' WITH (FORMAT csv, HEADER)
```

```
COPY 5
```

淑芬說：「COPY 5，表示寫出了五筆。」

阿哲說：「`FORMAT csv` 指定用逗號分隔，`HEADER` 會在第一列加上欄位名稱。離開 psql，用 `cat` 看一下檔案。」

```
\q
```

```
cat 匯出/進貨.csv
```

```
item,qty,supplier
紙杯,40,青山紙品
糖包,30,青山紙品
攪拌棒,80,青山紙品
咖啡豆,12,山嵐茶行
茶包,28,山嵐茶行
```

老周說：「第一列是 item、qty、supplier，下面五筆都在。不過順序和剛才查詢的不一樣。」

阿哲說：「因為這一句沒有指定排序，匯出的是資料表目前存放的順序。如果要照某個順序，就匯出查詢的結果。」

淑芬說：「對方其實只想看品項和數量，供應商不用給。」

阿哲說：「那就只選 item 和 qty，並照品項排序。再進一次 psql。」

```
psql -d island_light
```

```
\copy (SELECT item, qty FROM purchase ORDER BY item) TO '匯出/品項數量.csv' WITH (FORMAT csv, HEADER true)
```

```
COPY 5
```

阿哲說：「查詢要放在括號裡，寫在 `\copy` 和 `TO` 之間。`HEADER true` 和剛才的 `HEADER` 意思相同，兩種寫法都可以。」

```
\q
```

```
cat 匯出/品項數量.csv
```

```
item,qty
咖啡豆,12
攪拌棒,80
糖包,30
紙杯,40
茶包,28
```

淑芬說：「只有兩欄，而且照品項排好了。這個就可以交出去。」

老周說：「我看別人的寫法是 COPY，沒有反斜線，這兩個差在哪裡。」

阿哲說：「COPY 是 SQL 指令，結尾要分號，而且寫檔案時是寫在資料庫伺服器那一端。`\copy` 是 psql 的指令，寫在我們這一端。如果 COPY 後面寫 TO STDOUT，結果就送到用戶端，直接印在畫面上，不會寫檔。」

```
psql -d island_light
```

```
COPY purchase TO STDOUT WITH (FORMAT csv, HEADER);
```

```
item,qty,supplier
紙杯,40,青山紙品
糖包,30,青山紙品
攪拌棒,80,青山紙品
咖啡豆,12,山嵐茶行
茶包,28,山嵐茶行
```

阿哲說：「`\copy` 也可以寫 TO STDOUT。」

```
\copy purchase TO STDOUT WITH (FORMAT csv, HEADER)
```

```
item,qty,supplier
紙杯,40,青山紙品
糖包,30,青山紙品
攪拌棒,80,青山紙品
咖啡豆,12,山嵐茶行
茶包,28,山嵐茶行
```

淑芬說：「兩個印出來的內容一樣。」

阿哲說：「印到畫面上時，兩者看起來相同。差別在寫檔案的時候，`\copy` 寫在用戶端，一般使用者就能用；COPY 寫檔案是寫在伺服器上，需要比較高的權限。我們這次要的檔案在自己的目錄裡，所以用 `\copy`。在 psql 裡用 `\!` 執行 `ls`，看看匯出的檔案。」

```
\! ls -l 匯出
```

```
total 8
-rw-r--r-- 1 box box  65 Dec 28 23:43 品項數量.csv
-rw-r--r-- 1 box box 139 Dec 28 23:43 進貨.csv
```

老周說：「兩個檔案都在。最後確認一下資料表。」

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
SELECT count(*) FROM purchase;
```

```
 count 
-------
     5
(1 row)
```

```
SELECT count(*) FROM vendor;
```

```
 count 
-------
     3
(1 row)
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
\q
```

老周說：「進貨還是五筆，供應商還是三家，索引和檢視也都還在。」

阿哲把這幾句寫在一起。「`\copy purchase TO '匯出/進貨.csv' WITH (FORMAT csv, HEADER)` 把整張表匯出成 CSV，第一列是欄位名稱。`\copy (SELECT item, qty FROM purchase ORDER BY item) TO '匯出/品項數量.csv' WITH (FORMAT csv, HEADER true)` 把查詢結果匯出，可以只選需要的欄位，也可以排序。`\copy` 是 psql 的指令，檔案寫在用戶端。`COPY purchase TO STDOUT` 是 SQL，把結果印在畫面上，不寫檔。」

淑芬說：「這樣我就不用一筆一筆抄了，直接把檔案交出去就好。」

下面是實際在終端機跑過的畫面。

![第四十八篇終端機畫面：把查詢結果匯出成檔案](/images/posts/pg-32-copy/terminal.png)
