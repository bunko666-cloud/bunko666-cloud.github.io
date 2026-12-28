---
title: "把檔案匯入資料表，再整筆退回"
date: 2026-12-28T23:49:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "COPY", "CSV", "匯入", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇把進貨匯出成 CSV，這一篇把檔案匯入資料表。阿哲先用 cat 看匯出的進貨檔和兩份準備匯入的檔案，再在交易裡用 psql 的用戶端 copy 指令把 CSV 匯入 purchase，看過新增的列之後 ROLLBACK，資料回到五筆。接著匯入兩筆新的進貨，供應商都已經在 vendor 裡。然後示範檔案只有部分欄位時，在資料表名稱後面列出欄位。最後匯入一筆供應商不在 vendor 裡的資料，外鍵擋下來，交易變成中止狀態，用 SAVEPOINT 退回那一段。最後確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[把查詢結果匯出成檔案](/posts/pg-32-copy/)

# 把檔案匯入資料表，再整筆退回

淑芬把上一篇匯出的檔案又拿出來，對阿哲說：「外面的人把檔案看完了。如果他們整理好一份新的進貨清單，用 CSV 傳回來，我們要怎麼放進資料表。」

阿哲說：「匯出用 TO，匯入就用 FROM。一樣用 psql 的用戶端 copy 指令，前面有一個反斜線。」

老周說：「匯入會直接寫進資料表。萬一檔案內容不對，不就改到正式的資料了。」

阿哲說：「所以先在交易裡匯入。看過結果，確認只是練習，就整筆退回。今天每一次匯入都放在交易裡，最後都退回。」

阿哲先看一下目前所在的目錄，以及匯出和匯入兩個資料夾。

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
ls 匯出 匯入
```

```
匯入:
新進貨.csv  未登記供應商.csv

匯出:
品項數量.csv  進貨.csv
```

淑芬說：「匯出裡面是上一篇留下的兩個檔案，匯入裡面是這次準備的兩份。」

阿哲說：「先用 cat 把三個檔案都看一遍，再決定怎麼匯入。」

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

```
cat 匯入/新進貨.csv
```

```
item,qty,supplier
牛奶,6,山嵐茶行
吸管,50,港口杯行
```

```
cat 匯入/未登記供應商.csv
```

```
item,qty,supplier
餅乾,15,海邊雜貨
```

老周說：「三個檔案的第一列都是欄位名稱。新進貨有牛奶和吸管，未登記供應商那一份寫的是海邊雜貨。」

阿哲說：「海邊雜貨不在供應商表裡，等一下會用到。先進到 island_light，看一下目前的進貨。」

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

阿哲說：「五筆。先開始一個交易，再把上一篇匯出的進貨檔匯入。」

```
BEGIN;
```

```
BEGIN
```

```
\copy purchase FROM '匯出/進貨.csv' WITH (FORMAT csv, HEADER)
```

```
COPY 5
```

淑芬說：「COPY 5，表示讀進了五筆。提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「FROM 後面是檔案路徑。FORMAT csv 表示檔案用逗號分隔，HEADER 表示第一列是欄位名稱，不要當成資料。這一句是 psql 的指令，結尾不用分號，而且要寫在同一行。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item, qty;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
(10 rows)
```

```
SELECT count(*) FROM purchase;
```

```
 count 
-------
    10
(1 row)
```

老周說：「每一筆都變成兩列了，一共十筆。」

阿哲說：「匯入是把檔案裡的列加進去，不會先清掉原本的資料，也不會因為內容相同就跳過。品項沒有設成不能重複，所以同一筆可以再進來一次。這份檔案本來就是從這張表匯出的，再匯入就重複了。」

淑芬說：「那如果真的要匯入，就要先看檔案裡是不是已經有的資料。」

阿哲說：「對。這次是練習，所以退回。」

```
ROLLBACK;
```

```
ROLLBACK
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

老周說：「回到五筆了。提示也回到 island_light=>。」

阿哲說：「接著看新進貨那一份。裡面的山嵐茶行和港口杯行，都已經在供應商表裡。」

```
BEGIN;
```

```
BEGIN
```

```
\copy purchase FROM '匯入/新進貨.csv' WITH (FORMAT csv, HEADER)
```

```
COPY 2
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 吸管   |  50 | 港口杯行
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 牛奶   |   6 | 山嵐茶行
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(7 rows)
```

淑芬說：「多了吸管和牛奶，變成七筆。港口杯行本來還沒有進貨，現在也出現了。」

阿哲說：「供應商在 vendor 裡，外鍵就允許寫入。看完之後一樣退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「上一篇還有一份品項數量，只有 item 和 qty 兩欄，沒有供應商。這種檔案也能匯入嗎。」

阿哲說：「可以，但要告訴資料庫檔案裡是哪幾欄。在資料表名稱後面用括號列出欄位，順序要和檔案裡的欄位順序相同。」

```
BEGIN;
```

```
BEGIN
```

```
\copy purchase (item, qty) FROM '匯出/品項數量.csv' WITH (FORMAT csv, HEADER)
```

```
COPY 5
```

```
SELECT item, qty, supplier FROM purchase ORDER BY item, supplier;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 咖啡豆 |  12 | 
 攪拌棒 |  80 | 青山紙品
 攪拌棒 |  80 | 
 糖包   |  30 | 青山紙品
 糖包   |  30 | 
 紙杯   |  40 | 青山紙品
 紙杯   |  40 | 
 茶包   |  28 | 山嵐茶行
 茶包   |  28 | 
(10 rows)
```

淑芬說：「又是十筆，可是新進來的那五筆，供應商是空的。」

阿哲說：「檔案沒有供應商這一欄，沒有列出的欄位就填空值。supplier 允許空值，外鍵也不會擋空的供應商。如果之後要補上供應商，就要另外處理。這次也是練習，退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「最後那一份，供應商寫海邊雜貨。」

阿哲說：「先開始交易，並記一個位置。匯入失敗時，可以只退回到這個位置。」

```
BEGIN;
```

```
BEGIN
```

```
SAVEPOINT before_import;
```

```
SAVEPOINT
```

```
\copy purchase FROM '匯入/未登記供應商.csv' WITH (FORMAT csv, HEADER)
```

```
ERROR:  insert or update on table "purchase" violates foreign key constraint "purchase_supplier_fkey"
DETAIL:  Key (supplier)=(海邊雜貨) is not present in table "vendor".
```

淑芬說：「被擋下來了。訊息說海邊雜貨不在 vendor 裡。」

阿哲說：「外鍵要求 purchase 的 supplier 必須是 vendor 裡已經有的名稱。整份檔案都沒有寫進去。注意提示變成 island_light=!>，驚嘆號表示交易已經中止。」

```
SELECT count(*) FROM purchase;
```

```
ERROR:  current transaction is aborted, commands ignored until end of transaction block
```

老周說：「連查詢都不讓我做了。」

阿哲說：「交易中止之後，後面的指令都會被忽略，直到交易結束，或退回到一個儲存點。剛才記了 before_import，所以退回到那裡。」

```
ROLLBACK TO SAVEPOINT before_import;
```

```
ROLLBACK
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

淑芬說：「提示回到 island_light=*>，查詢也可以做了，還是五筆。」

阿哲說：「如果沒有先記儲存點，就要用 ROLLBACK 結束整個交易。現在交易還開著，再退回一次，離開交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「最後把資料表、索引和檢視都看一次。」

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

老周說：「進貨還是五筆，供應商還是三家，內容也和開始時一樣。索引和檢視都還在。」

阿哲把這幾句寫在一起。「\copy purchase FROM '匯出/進貨.csv' WITH (FORMAT csv, HEADER) 把 CSV 匯入資料表，檔案裡的列是加上去的，不會取代原本的資料。放在 BEGIN 和 ROLLBACK 之間，就可以先看結果再整筆退回。檔案只有部分欄位時，寫成 \copy purchase (item, qty) FROM ...，沒有列出的欄位填空值。供應商不在 vendor 裡時，外鍵會擋下匯入，交易變成中止狀態。先記 SAVEPOINT，失敗後用 ROLLBACK TO SAVEPOINT 退回那一段，就可以繼續。」

淑芬說：「這樣以後收到檔案，可以先在交易裡匯入看看，不對就退回，不會動到正式的資料。」

下面是實際在終端機跑過的畫面。

![第四十九篇終端機畫面：把檔案匯入資料表，再整筆退回](/images/posts/pg-33-copy-from/terminal.png)
