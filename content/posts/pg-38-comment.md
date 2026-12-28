---
title: "替資料表和欄位加上說明"
date: 2026-12-29T00:16:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "COMMENT ON", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 LATERAL 讓後面的查詢用到前面的每一列，這一篇用 COMMENT ON 替資料表和欄位加上說明。阿哲先用反斜線 d 加號看 purchase 的欄位說明，再用反斜線 dt 加號看資料表的說明，確認目前都還沒有說明。接著開始交易，替 purchase 資料表、qty 欄位、supplier 欄位、vendor 資料表和 purchase_with_city 檢視加上說明，再用反斜線指令和 obj_description、col_description 把說明讀回來。然後改寫 qty 欄位的說明，並把 vendor 資料表的說明設成 NULL 拿掉。最後用 ROLLBACK 回到交易開始前，確認說明都沒有留下，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)

# 替資料表和欄位加上說明

淑芬走過來看阿哲的畫面，問：「purchase 這張表，光看名字知道是進貨，可是 qty 到底是用什麼單位算的，過一陣子我自己也會忘記。有沒有地方可以寫一句說明，放在資料庫裡面。」

阿哲說：「有。PostgreSQL 可以用 COMMENT ON 替資料表、欄位、檢視這些東西加上說明。說明跟著資料庫一起存，之後用 psql 看結構，或是用函數去查，都看得到。」

老周說：「那說明寫錯了，或是想先試寫看看，能不能反悔。」

阿哲說：「可以。COMMENT ON 也可以放在交易裡面。我們先在交易裡加上說明，看過之後用 ROLLBACK 回到開始前，這樣資料庫不會留下這次寫的說明。」

阿哲先看一下目前所在的目錄，再進入 island_light。

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先看看現在有沒有說明。反斜線 d 後面加一個加號，再接資料表名稱，會比平常的反斜線 d 多列出幾欄，最後一欄 Description 就是欄位的說明。」

```
\d+ purchase
```

```
                                          Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
Access method: heap
```

淑芬說：「Description 那一欄三個欄位都是空的，目前沒有欄位說明。」

阿哲說：「對。不過這裡要注意一件事，反斜線 d 加號列出的是欄位的說明，資料表本身的說明不會出現在這裡。要看資料表的說明，可以用反斜線 dt 加號，它列出資料表時，最後也有一欄 Description。」

```
\dt+
```

```
                                    List of tables
 Schema |   Name   | Type  | Owner | Persistence | Access method | Size  | Description 
--------+----------+-------+-------+-------------+---------------+-------+-------------
 public | purchase | table | box   | permanent   | heap          | 48 kB | 
 public | vendor   | table | box   | permanent   | heap          | 16 kB | 
(2 rows)
```

老周說：「purchase 和 vendor 的 Description 也都是空的。兩張表和它們的欄位，目前都還沒有說明。」

阿哲說：「好，那我們開始交易，再來寫說明。」

```
BEGIN;
```

```
BEGIN
```

阿哲說：「提示從 island_light=> 變成了 island_light=*>，中間多了一個星號，表示現在在交易裡面。先替 purchase 資料表加說明，寫法是 COMMENT ON TABLE，接資料表名稱，再寫 IS 和用單引號括起來的說明。」

```
COMMENT ON TABLE purchase IS '門市向供應商進貨的紀錄，一筆一列';
```

```
COMMENT
```

淑芬說：「回了一個 COMMENT，表示寫進去了。」

阿哲說：「接著替欄位加說明。欄位要用 COMMENT ON COLUMN，名稱寫成資料表名稱、一個點、欄位名稱。先寫 qty，再寫 supplier。」

```
COMMENT ON COLUMN purchase.qty IS '進貨數量';
```

```
COMMENT
```

```
COMMENT ON COLUMN purchase.supplier IS '供應商名稱，對應 vendor 的 name';
```

```
COMMENT
```

老周說：「supplier 的說明寫了它對應 vendor 的 name，這樣以後看的人就知道這兩個欄位是接在一起的。」

阿哲說：「再替 vendor 資料表加說明，也替檢視 purchase_with_city 加說明。檢視要用 COMMENT ON VIEW。」

```
COMMENT ON TABLE vendor IS '供應商名單，一家一列';
```

```
COMMENT
```

```
COMMENT ON VIEW purchase_with_city IS '進貨加上供應商所在城市';
```

```
COMMENT
```

淑芬說：「寫好了，來看看它們出現在哪裡。」

阿哲說：「先用反斜線 d 加號看 purchase。」

```
\d+ purchase
```

```
                                                    Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target |           Description           
----------+---------+-----------+----------+---------+----------+-------------+--------------+---------------------------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 進貨數量
 supplier | text    |           |          |         | extended |             |              | 供應商名稱，對應 vendor 的 name
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
Access method: heap
```

淑芬說：「qty 那一列出現了進貨數量，supplier 那一列出現了供應商名稱，對應 vendor 的 name。item 沒有寫說明，所以還是空的。」

阿哲說：「再用反斜線 dt 加號看資料表的說明。」

```
\dt+
```

```
                                               List of tables
 Schema |   Name   | Type  | Owner | Persistence | Access method | Size  |           Description            
--------+----------+-------+-------+-------------+---------------+-------+----------------------------------
 public | purchase | table | box   | permanent   | heap          | 48 kB | 門市向供應商進貨的紀錄，一筆一列
 public | vendor   | table | box   | permanent   | heap          | 16 kB | 供應商名單，一家一列
(2 rows)
```

老周說：「purchase 旁邊寫著門市向供應商進貨的紀錄，一筆一列，vendor 旁邊寫著供應商名單，一家一列。」

阿哲說：「檢視的說明用反斜線 dv 加號來看。」

```
\dv+
```

```
                                         List of views
 Schema |         Name          | Type | Owner | Persistence |  Size   |      Description       
--------+-----------------------+------+-------+-------------+---------+------------------------
 public | purchase_with_city    | view | box   | permanent   | 0 bytes | 進貨加上供應商所在城市
 public | vendor_purchase_count | view | box   | permanent   | 0 bytes | 
(2 rows)
```

淑芬說：「purchase_with_city 旁邊有說明，另一個檢視沒有寫，所以是空的。」

阿哲說：「除了反斜線指令，也可以用 SQL 把說明讀回來。obj_description 讀資料表或檢視的說明，括號裡寫名稱轉成 regclass。這一句比較長，我分成三行輸入，後面兩行前面的提示是 island_light-*>，表示這一句還沒結束，而且還在交易裡面。」

```
SELECT obj_description('purchase'::regclass) AS purchase_comment,
       obj_description('vendor'::regclass) AS vendor_comment,
       obj_description('purchase_with_city'::regclass) AS view_comment;
```

```
         purchase_comment         |    vendor_comment    |      view_comment      
----------------------------------+----------------------+------------------------
 門市向供應商進貨的紀錄，一筆一列 | 供應商名單，一家一列 | 進貨加上供應商所在城市
(1 row)
```

老周說：「三個說明都讀回來了，和剛才反斜線指令看到的一樣。」

阿哲說：「欄位的說明用 col_description，第一個參數是資料表，第二個參數是欄位的編號。欄位編號可以從 pg_attribute 取得，條件寫 attnum 大於 0，只看一般欄位，再加上 NOT attisdropped，不列出已經刪掉的欄位。」

```
SELECT a.attname, col_description(a.attrelid, a.attnum) AS comment
FROM pg_attribute a
WHERE a.attrelid = 'purchase'::regclass AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;
```

```
 attname  |             comment             
----------+---------------------------------
 item     | 
 qty      | 進貨數量
 supplier | 供應商名稱，對應 vendor 的 name
(3 rows)
```

淑芬說：「三個欄位一列一個，qty 和 supplier 有說明，item 是空白。」

淑芬又說：「qty 我想寫得更清楚一點，說明數量是以包裝單位計算。」

阿哲說：「要改說明，就再用一次 COMMENT ON，寫上新的說明，舊的說明會被換掉。」

```
COMMENT ON COLUMN purchase.qty IS '進貨數量，以包裝單位計算';
```

```
COMMENT
```

老周說：「如果某個說明不想要了，要怎麼拿掉。」

阿哲說：「把說明設成 NULL，就會拿掉。我們把 vendor 資料表的說明拿掉看看。」

```
COMMENT ON TABLE vendor IS NULL;
```

```
COMMENT
```

阿哲說：「再看一次欄位和資料表的說明。」

```
\d+ purchase
```

```
                                                    Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target |           Description           
----------+---------+-----------+----------+---------+----------+-------------+--------------+---------------------------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 進貨數量，以包裝單位計算
 supplier | text    |           |          |         | extended |             |              | 供應商名稱，對應 vendor 的 name
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
Access method: heap
```

```
\dt+
```

```
                                               List of tables
 Schema |   Name   | Type  | Owner | Persistence | Access method | Size  |           Description            
--------+----------+-------+-------+-------------+---------------+-------+----------------------------------
 public | purchase | table | box   | permanent   | heap          | 48 kB | 門市向供應商進貨的紀錄，一筆一列
 public | vendor   | table | box   | permanent   | heap          | 16 kB | 
(2 rows)
```

淑芬說：「qty 的說明換成了進貨數量，以包裝單位計算。vendor 的 Description 又變回空的了。」

老周說：「這次是試寫，最後要回到開始前。」

阿哲說：「對，用 ROLLBACK。」

```
ROLLBACK;
```

```
ROLLBACK
```

阿哲說：「提示回到 island_light=>，星號不見了，交易結束了。再看一次說明。」

```
\d+ purchase
```

```
                                          Table "public.purchase"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Indexes:
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
Access method: heap
```

```
\dt+
```

```
                                    List of tables
 Schema |   Name   | Type  | Owner | Persistence | Access method | Size  | Description 
--------+----------+-------+-------+-------------+---------------+-------+-------------
 public | purchase | table | box   | permanent   | heap          | 48 kB | 
 public | vendor   | table | box   | permanent   | heap          | 16 kB | 
(2 rows)
```

```
\dv+
```

```
                                    List of views
 Schema |         Name          | Type | Owner | Persistence |  Size   | Description 
--------+-----------------------+------+-------+-------------+---------+-------------
 public | purchase_with_city    | view | box   | permanent   | 0 bytes | 
 public | vendor_purchase_count | view | box   | permanent   | 0 bytes | 
(2 rows)
```

```
SELECT obj_description('purchase'::regclass) AS purchase_comment,
       obj_description('vendor'::regclass) AS vendor_comment,
       obj_description('purchase_with_city'::regclass) AS view_comment;
```

```
 purchase_comment | vendor_comment | view_comment 
------------------+----------------+--------------
                  |                | 
(1 row)
```

老周說：「欄位的說明、資料表的說明、檢視的說明都回到空的。ROLLBACK 把交易裡寫的說明都收回去了，連中間改過和拿掉的也一起回到開始前的樣子。」

阿哲說：「再確認資料和結構。」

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
\ds
```

```
Did not find any sequences.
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

淑芬說：「進貨還是五筆，供應商還是三家，內容也和開始時一樣。索引都還在，也沒有多出序號。」

阿哲把這幾句寫在一起。「COMMENT ON TABLE 替資料表加說明，COMMENT ON COLUMN 替欄位加說明，欄位名稱寫成資料表名稱加點再加欄位名稱，COMMENT ON VIEW 替檢視加說明。再用一次 COMMENT ON 寫新的說明，就會換掉舊的說明。把說明設成 NULL，就會拿掉說明。反斜線 d 加號看得到欄位的說明，資料表的說明要用反斜線 dt 加號，檢視的說明要用反斜線 dv 加號。obj_description 讀資料表或檢視的說明，col_description 讀欄位的說明。COMMENT ON 可以放在交易裡，ROLLBACK 之後，交易裡加上、改過或拿掉的說明都會回到交易開始前。」

老周說：「以後真的要留下說明時，看過內容沒問題，再用 COMMIT 就可以了。今天先試寫，所以用 ROLLBACK。」

淑芬說：「這樣資料表和欄位旁邊都能放一句說明，之後回頭看，也知道每一欄是什麼意思。」

下面是實際在終端機跑過的畫面。

![第五十四篇終端機畫面：替資料表和欄位加上說明](/images/posts/pg-38-comment/terminal.png)
