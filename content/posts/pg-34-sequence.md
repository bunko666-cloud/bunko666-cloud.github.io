---
title: "用序號產生連續的編號"
date: 2026-12-28T23:54:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "SEQUENCE", "序號", "nextval", "交易"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇把檔案匯入資料表再整筆退回，這一篇用序號產生連續的編號。阿哲先看目前的進貨，並用 ds 確認還沒有序號，再在交易裡建立 purchase_no_seq，從 1 開始。接著用 nextval 連續取出 1、2、3，用 currval 看這個連線最近拿到的號碼，用 d 看序號的設定。然後用 setval 把序號設成 10，下一次 nextval 得到 11。再把 nextval 放進查詢的欄位，五筆進貨各自得到 12 到 16，沒有寫入 purchase。最後 ROLLBACK，序號跟著消失，ds 又顯示沒有序號，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

# 用序號產生連續的編號

老周把進貨清單放在桌上，對阿哲說：「這五筆進貨只有品名、數量和供應商。如果以後每一筆都要有一個編號，而且編號要一個接一個，不要重複，要怎麼產生。」

阿哲說：「可以用序號。序號是資料庫裡專門負責發號碼的物件，每次跟它要一個號碼，它就給下一個。」

淑芬說：「那會不會改到現在的進貨資料。」

阿哲說：「今天只練習序號本身，不把號碼寫進 purchase。而且序號在交易裡建立，最後整筆退回，序號也不會留下來。」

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

阿哲說：「五筆，和之前一樣。先看看資料庫裡有沒有序號。列出序號用反斜線 ds。」

```
\ds
```

```
Did not find any sequences.
```

老周說：「還沒有序號。」

阿哲說：「對。現在開始一個交易，再建立序號。」

```
BEGIN;
```

```
BEGIN
```

```
CREATE SEQUENCE purchase_no_seq START 1;
```

```
CREATE SEQUENCE
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。序號的名字是 purchase_no_seq，START 1 表示從 1 開始。」

```
\ds
```

```
              List of sequences
 Schema |      Name       |   Type   | Owner 
--------+-----------------+----------+-------
 public | purchase_no_seq | sequence | box
(1 row)
```

老周說：「清單裡出現了 purchase_no_seq，型別是 sequence。」

阿哲說：「序號建好了，還不會自己發號碼。要號碼的時候，呼叫 nextval，括號裡放序號的名字。」

```
SELECT nextval('purchase_no_seq');
```

```
 nextval 
---------
       1
(1 row)
```

```
SELECT nextval('purchase_no_seq');
```

```
 nextval 
---------
       2
(1 row)
```

```
SELECT nextval('purchase_no_seq');
```

```
 nextval 
---------
       3
(1 row)
```

淑芬說：「三次分別得到 1、2、3，每次都比上一次多 1。」

阿哲說：「如果想知道這個連線最近一次從這個序號拿到的號碼，用 currval。currval 只是查看，不會往前走。」

```
SELECT currval('purchase_no_seq');
```

```
 currval 
---------
       3
(1 row)
```

老周說：「是 3，就是剛才最後拿到的號碼。」

阿哲說：「currval 要在這個連線已經用 nextval 拿過號碼之後才能用。我們是先拿了三次，所以看得到。再用反斜線 d 加上序號名稱，看它的設定。」

```
\d purchase_no_seq
```

```
                      Sequence "public.purchase_no_seq"
  Type  | Start | Minimum |       Maximum       | Increment | Cycles? | Cache 
--------+-------+---------+---------------------+-----------+---------+-------
 bigint |     1 |       1 | 9223372036854775807 |         1 | no      |     1
```

淑芬說：「型別是 bigint，起點是 1，最小值是 1，每次增加 1，不會循環。」

阿哲說：「這些是建立時沒有另外指定，資料庫給的預設值。我們只寫了 START 1。」

老周說：「如果編號不是從目前的位置繼續，而是想從某個號碼之後開始，可以嗎。」

阿哲說：「可以，用 setval 把序號設到指定的號碼。例如設成 10。」

```
SELECT setval('purchase_no_seq', 10);
```

```
 setval 
--------
     10
(1 row)
```

```
SELECT nextval('purchase_no_seq');
```

```
 nextval 
---------
      11
(1 row)
```

淑芬說：「設成 10 之後，下一次 nextval 得到 11，不是 10。」

阿哲說：「對。setval 寫成這樣，表示 10 已經用過了，所以下一個號碼是 11。」

老周說：「那如果要把號碼放在每一筆進貨旁邊看，要一筆一筆呼叫嗎。」

阿哲說：「不用。可以把 nextval 寫在 SELECT 的欄位裡，查詢回傳幾列，序號就往前走幾次。這一句只是查詢，不會寫入 purchase。」

```
SELECT nextval('purchase_no_seq') AS purchase_no, item, qty, supplier FROM purchase ORDER BY item;
```

```
 purchase_no |  item  | qty | supplier 
-------------+--------+-----+----------
          12 | 咖啡豆 |  12 | 山嵐茶行
          13 | 攪拌棒 |  80 | 青山紙品
          14 | 糖包   |  30 | 青山紙品
          15 | 紙杯   |  40 | 青山紙品
          16 | 茶包   |  28 | 山嵐茶行
(5 rows)
```

淑芬說：「五筆進貨旁邊各有一個號碼，從 12 排到 16，照品名的順序。」

```
SELECT currval('purchase_no_seq');
```

```
 currval 
---------
      16
(1 row)
```

老周說：「最近拿到的是 16，就是最後一列的號碼。」

阿哲說：「練習到這裡。序號是在這個交易裡建立的，現在退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

```
\ds
```

```
Did not find any sequences.
```

淑芬說：「又顯示沒有序號了。建立序號這件事，跟著交易一起退回了。」

阿哲說：「再跟它要一次號碼看看。」

```
SELECT nextval('purchase_no_seq');
```

```
ERROR:  relation "purchase_no_seq" does not exist
LINE 1: SELECT nextval('purchase_no_seq');
                       ^
```

老周說：「說 purchase_no_seq 不存在。序號真的不見了。」

阿哲說：「這次是因為序號本身是在這個交易裡建立的，退回交易，序號也一起消失。如果序號早就存在，只是在交易裡呼叫 nextval，情況就不一樣，這次沒有示範那種情形。」

老周說：「最後把進貨、供應商、索引和檢視都看一次。」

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

阿哲把這幾句寫在一起。「CREATE SEQUENCE purchase_no_seq START 1 建立一個從 1 開始的序號。nextval 每次給下一個號碼，currval 看這個連線最近拿到的號碼。setval 把序號設到指定的號碼，設成 10 之後，下一次 nextval 是 11。nextval 也可以寫在 SELECT 的欄位裡，每一列拿到一個號碼，不會寫入資料表。序號在交易裡建立，ROLLBACK 之後序號消失。」

淑芬說：「這樣以後要替進貨編連續的號碼，就知道號碼是怎麼一個一個發出來的。」

下面是實際在終端機跑過的畫面。

![第五十篇終端機畫面：用序號產生連續的編號](/images/posts/pg-34-sequence/terminal.png)
