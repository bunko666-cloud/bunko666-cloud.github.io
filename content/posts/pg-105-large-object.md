---
title: "用大型物件存放二進位資料"
date: 2026-12-29T05:52:39+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "大型物件", "lo_import"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用資料表空間把資料放到指定目錄，這一篇用大型物件存放二進位資料。先準備一個 54 位元組的小檔案杯套標籤-121.txt。連進 island_light 並開始交易後，用反斜線 lo_import 把檔案匯入成大型物件，回覆 lo_import 23033。建立示範資料表 label_file_demo，把這個 oid 記下來，再用 lo_from_bytea 從一段文字建立第二個大型物件 23039。反斜線 dl 和 pg_largeobject_metadata 都列出這兩個大型物件，擁有者是 box。用 lo_get 讀回內容，再用反斜線 lo_export 把第一個大型物件匯出成檔案。最後用 lo_unlink 刪掉兩個大型物件，刪掉示範資料表並提交，大型物件數量是 0，purchase 和 vendor 沒有改變。"
---

上一篇：[用資料表空間把資料放到指定目錄](/posts/pg-104-tablespace/)

# 用大型物件存放二進位資料

淑芬說：「供應商有時候會附一份標籤檔或圖片。這種檔案不一定是表格，可以直接放進 PostgreSQL 嗎。」

阿哲說：「可以。PostgreSQL 有大型物件，也就是 large object。它把一整份內容當成二進位資料存起來，每一個大型物件有一個編號，叫做 oid。」

老周說：「那資料表裡要存什麼。」

阿哲說：「資料表只要存 oid。要讀內容的時候，再用 oid 把大型物件拿出來。今天用一個小的文字檔示範，文字檔也是一種二進位內容，而且讀回來比較容易核對。」

淑芬說：「示範會留下東西嗎。」

阿哲說：「不會。整個示範放在一個交易裡，最後刪掉示範的大型物件和示範資料表，再提交。purchase 和 vendor 不動。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
ls -l 杯套標籤-121.txt
```

阿哲說：「我先準備了一個小檔案杯套標籤-121.txt，看看它的大小。」

```
-rw-r--r-- 1 box box 54 Dec 29 05:52 杯套標籤-121.txt
```

老周說：「檔案在，大小是 54 位元組，擁有者是 box。」

```
cat 杯套標籤-121.txt
```

淑芬說：「看看裡面寫了什麼。」

```
島嶼百貨 杯套標籤
品名：杯套
數量：60
```

阿哲說：「三行，第一行是島嶼百貨 杯套標籤，第二行是品名：杯套，第三行是數量：60。」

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

阿哲說：「先開始一個交易。」

```
BEGIN
```

老周說：「回覆 BEGIN。提示從等號大於變成等號星號大於，表示現在在交易裡。」

```
\lo_import '杯套標籤-121.txt'
```

淑芬說：「把檔案匯入成大型物件。」

阿哲說：「用反斜線 lo_import，後面寫檔名。這是 psql 的指令，由用戶端讀取檔案再送進資料庫。」

```
lo_import 23033
```

老周說：「回覆 lo_import 23033。23033 就是這個大型物件的 oid。」

```
CREATE TABLE label_file_demo (label_name text, file_oid oid);
```

淑芬說：「建立一張示範資料表，用來記下 oid。」

```
CREATE TABLE
```

阿哲說：「回覆 CREATE TABLE。label_file_demo 有兩個欄位，label_name 是名稱，file_oid 是 oid。」

```
INSERT INTO label_file_demo SELECT '杯套標籤', oid FROM pg_largeobject_metadata;
```

老周說：「把剛才匯入的 oid 寫進示範資料表。」

```
INSERT 0 1
```

淑芬說：「回覆 INSERT 0 1，寫入了一筆。」

```
SELECT lo_from_bytea(0, convert_to('杯套第二版：數量改成 72', 'UTF8')) AS second_oid;
```

阿哲說：「大型物件也可以不用檔案，直接從一段資料建立。用 lo_from_bytea，把文字杯套第二版：數量改成 72 轉成位元組存進去。」

```
 second_oid 
------------
      23039
(1 row)
```

老周說：「回覆的 second_oid 是 23039，這是第二個大型物件的 oid。」

```
INSERT INTO label_file_demo SELECT '杯套第二版', oid FROM pg_largeobject_metadata WHERE oid NOT IN (SELECT file_oid FROM label_file_demo);
```

淑芬說：「把第二個 oid 也寫進示範資料表。條件是還沒記在資料表裡的 oid。」

```
INSERT 0 1
```

阿哲說：「回覆 INSERT 0 1。」

```
SELECT label_name, file_oid FROM label_file_demo ORDER BY file_oid;
```

老周說：「看看示範資料表。」

```
 label_name | file_oid 
------------+----------
 杯套標籤   |    23033
 杯套第二版 |    23039
(2 rows)
```

淑芬說：「兩筆，杯套標籤的 file_oid 是 23033，杯套第二版的 file_oid 是 23039。」

```
\dl
```

阿哲說：「用反斜線 dl 列出大型物件。」

```
        Large objects
  ID   | Owner | Description 
-------+-------+-------------
 23033 | box   | 
 23039 | box   | 
(2 rows)
```

老周說：「列出兩個，ID 是 23033 和 23039，擁有者都是 box，Description 是空的。」

```
SELECT oid, lomowner::regrole AS owner FROM pg_largeobject_metadata ORDER BY oid;
```

淑芬說：「也可以直接查系統目錄嗎。」

阿哲說：「可以。大型物件的資料放在 pg_largeobject，清單和擁有者放在 pg_largeobject_metadata。」

```
  oid  | owner 
-------+-------
 23033 | box
 23039 | box
(2 rows)
```

老周說：「一樣是兩個，oid 23033 和 23039，owner 都是 box。」

```
SELECT label_name, octet_length(lo_get(file_oid)) AS bytes, convert_from(lo_get(file_oid), 'UTF8') AS content FROM label_file_demo ORDER BY file_oid;
```

淑芬說：「把內容讀回來看看。」

阿哲說：「用 lo_get 依 oid 讀出內容，用 octet_length 算位元組數，再用 convert_from 轉成文字。」

```
 label_name | bytes |         content         
------------+-------+-------------------------
 杯套標籤   |    54 | 島嶼百貨 杯套標籤      +
            |       | 品名：杯套             +
            |       | 數量：60               +
            |       | 
 杯套第二版 |    33 | 杯套第二版：數量改成 72
(2 rows)
```

老周說：「杯套標籤是 54 位元組，內容分三行顯示，每一行後面的加號表示這一行還沒結束，後面還有內容。杯套第二版是 33 位元組，內容是杯套第二版：數量改成 72。」

```
SELECT file_oid AS export_oid FROM label_file_demo WHERE label_name = '杯套標籤' \gset
```

淑芬說：「我想把第一個大型物件匯出成檔案。先把它的 oid 存到 psql 的變數 export_oid，這一句用反斜線 gset，所以沒有印出結果。」

```
\lo_export :export_oid '杯套標籤-121-匯出.txt'
```

阿哲說：「用反斜線 lo_export，把變數 export_oid 指到的大型物件寫成杯套標籤-121-匯出.txt。」

```
lo_export
```

老周說：「回覆 lo_export，匯出完成。」

```
SELECT lo_unlink(file_oid) AS unlinked FROM label_file_demo ORDER BY file_oid;
```

淑芬說：「示範結束了，用 lo_unlink 刪掉示範資料表記下的兩個大型物件。」

```
 unlinked 
----------
        1
        1
(2 rows)
```

阿哲說：「兩列 unlinked 都是 1，表示兩個大型物件都刪掉了。」

```
\dl
```

老周說：「再列一次大型物件。」

```
      Large objects
 ID | Owner | Description 
----+-------+-------------
(0 rows)
```

淑芬說：「一個都沒有了，結果是 0 rows。」

```
DROP TABLE label_file_demo;
```

阿哲說：「刪掉示範資料表。」

```
DROP TABLE
```

老周說：「回覆 DROP TABLE。」

```
COMMIT;
```

淑芬說：「提交交易。」

```
COMMIT
```

阿哲說：「回覆 COMMIT。」

```
SELECT count(*) AS large_objects FROM pg_largeobject_metadata;
```

老周說：「提交之後，數一下大型物件。」

```
 large_objects 
---------------
             0
(1 row)
```

淑芬說：「large_objects 是 0，沒有留下大型物件。」

```
\dt
```

阿哲說：「看看剩下的資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只剩 purchase 和 vendor。」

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

阿哲說：「是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「檢視呢。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「還是 purchase_with_city 和 vendor_purchase_count。」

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

```
cat 杯套標籤-121-匯出.txt
```

阿哲說：「離開 psql 之後，看看匯出的檔案。」

```
島嶼百貨 杯套標籤
品名：杯套
數量：60
```

老周說：「內容和原本的檔案一樣，三行，島嶼百貨 杯套標籤、品名：杯套、數量：60。」

```
rm 杯套標籤-121.txt 杯套標籤-121-匯出.txt
```

淑芬說：「把這次準備的檔案和匯出的檔案一起移除。」

```
ls
```

阿哲說：「再列一次目錄。」

```
供應商.txt  匯入  匯出        本週進貨.txt  舊單
```

老周說：「只剩供應商.txt、匯入、匯出、本週進貨.txt 和舊單，示範用的兩個檔案都不在了。」

阿哲說：「大型物件把整份內容存在資料庫裡，資料表只要記 oid。匯入可以用反斜線 lo_import，也可以用 lo_from_bytea 從資料建立；讀回用 lo_get，匯出用反斜線 lo_export，刪除用 lo_unlink。」

老周說：「今天匯入了杯套標籤-121.txt，得到 23033，又用 lo_from_bytea 建立了 23039，兩個 oid 都記在 label_file_demo。讀回和匯出的內容都和原本一樣。最後兩個大型物件、示範資料表和示範檔案都清掉了，purchase 和 vendor 沒有改變。」

淑芬說：「以後供應商附的標籤檔，我就知道可以存成大型物件，資料表裡只記它的 oid。」

下面是實際在終端機跑過的畫面。

![第一百二十一篇終端機畫面：用大型物件存放二進位資料](/images/posts/pg-105-large-object/terminal.png)
