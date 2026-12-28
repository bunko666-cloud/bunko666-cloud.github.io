---
title: "用 CLUSTER 依索引順序重寫資料表"
date: 2026-12-29T04:19:22+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "CLUSTER", "索引", "ctid"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 VACUUM 清掉已刪除的資料列，這一篇用 CLUSTER 依索引順序重寫資料表。建立示範資料表 cluster_demo，id 依 5、2、8、1、6、3、7、4 寫入，並在 id 上建立索引。照 ctid 看，存放順序和寫入順序一樣。CLUSTER 指定這個索引之後，存放順序變成 1 到 8，資料表定義裡的索引後面多了 CLUSTER。之後寫入的 9 和 0 接在最後面。不指定索引再執行 CLUSTER，仍依上次的索引排成 0 到 9。在 BEGIN 之後執行 CLUSTER 沒有出現錯誤，交易裡排好了，ROLLBACK 之後又回到 12、10 接在最後面的順序。另一張沒有 CLUSTER 過的資料表，不指定索引時出現 there is no previously clustered index。最後刪除示範資料表，purchase 和 vendor 沒有改變。"
---

上一篇：[用 VACUUM 清掉已刪除的資料列](/posts/pg-87-vacuum/)

# 用 CLUSTER 依索引順序重寫資料表

淑芬說：「上一篇用 VACUUM 清掉已刪除的資料列。資料列在資料表裡存放的順序，會跟某個欄位的大小順序一樣嗎。」

阿哲說：「不一定。新寫入的資料列通常放在有空位的地方，存放順序和寫入的先後有關，不會自動照某個欄位排好。」

老周說：「如果希望資料列照某個索引的順序存放，要怎麼做。」

阿哲說：「用 CLUSTER。CLUSTER 會依指定的索引順序，把整張資料表重寫一次。重寫之後，照那個索引讀取很多筆資料時，資料列在磁碟上比較靠近。」

淑芬說：「上一篇的 VACUUM FULL 也會重寫整張資料表。兩者差在哪裡。」

阿哲說：「VACUUM FULL 重寫資料表，是為了把空出來的空間還回去，不保證資料列照哪個順序放。CLUSTER 重寫資料表，是為了讓資料列依索引的順序存放。兩者執行期間都會鎖住資料表。」

老周說：「今天會對 purchase 和 vendor 執行 CLUSTER 嗎。」

阿哲說：「不會。今天另外建立示範資料表，CLUSTER 只在示範資料表上做，最後把它們刪掉。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

老周說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天也用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「提示是 island_light=>，已經連進 island_light。」

```
CREATE TABLE cluster_demo (id integer, item text);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。cluster_demo 有 id 和 item 兩欄。」

阿哲說：「寫進八筆，id 故意不照大小順序：5、2、8、1、6、3、7、4。」

```
INSERT INTO cluster_demo VALUES (5, '咖啡豆'), (2, '攪拌棒'), (8, '糖包'), (1, '紙杯'), (6, '茶包'), (3, '奶精'), (7, '杯蓋'), (4, '吸管');
```

```
INSERT 0 8
```

淑芬說：「INSERT 0 8，寫進了八筆。」

阿哲說：「在 id 上建立索引 cluster_demo_id_idx。等一下 CLUSTER 會依這個索引的順序重寫資料表。」

```
CREATE INDEX cluster_demo_id_idx ON cluster_demo (id);
```

```
CREATE INDEX
```

老周說：「回覆 CREATE INDEX。」

阿哲說：「ctid 是資料列在資料表裡的實體位置，前面是頁號，後面是這一頁裡的第幾筆。照 ctid 排序，看到的就是資料列實際存放的順序。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
 ctid  | id |  item  
-------+----+--------
 (0,1) |  5 | 咖啡豆
 (0,2) |  2 | 攪拌棒
 (0,3) |  8 | 糖包
 (0,4) |  1 | 紙杯
 (0,5) |  6 | 茶包
 (0,6) |  3 | 奶精
 (0,7) |  7 | 杯蓋
 (0,8) |  4 | 吸管
(8 rows)
```

淑芬說：「照 ctid 看下來，id 是 5、2、8、1、6、3、7、4，和寫入的順序一樣，不是照 id 排的。」

阿哲說：「用反斜線 d 看 cluster_demo 的定義，順便看索引那一行。」

```
\d cluster_demo
```

```
            Table "public.cluster_demo"
 Column |  Type   | Collation | Nullable | Default 
--------+---------+-----------+----------+---------
 id     | integer |           |          | 
 item   | text    |           |          | 
Indexes:
    "cluster_demo_id_idx" btree (id)
```

老周說：「Indexes 底下寫著 cluster_demo_id_idx btree (id)，後面沒有別的字。這個索引還沒有被 CLUSTER 用過。」

阿哲說：「對 cluster_demo 執行 CLUSTER，用 USING 指定 cluster_demo_id_idx。」

```
CLUSTER cluster_demo USING cluster_demo_id_idx;
```

```
CLUSTER
```

淑芬說：「回覆 CLUSTER。」

阿哲說：「再用同一個查詢，照 ctid 看一次。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
 ctid  | id |  item  
-------+----+--------
 (0,1) |  1 | 紙杯
 (0,2) |  2 | 攪拌棒
 (0,3) |  3 | 奶精
 (0,4) |  4 | 吸管
 (0,5) |  5 | 咖啡豆
 (0,6) |  6 | 茶包
 (0,7) |  7 | 杯蓋
 (0,8) |  8 | 糖包
(8 rows)
```

老周說：「照 ctid 看下來，id 變成 1、2、3、4、5、6、7、8。資料表已經依索引的順序重寫了。」

阿哲說：「再看一次 cluster_demo 的定義。」

```
\d cluster_demo
```

```
            Table "public.cluster_demo"
 Column |  Type   | Collation | Nullable | Default 
--------+---------+-----------+----------+---------
 id     | integer |           |          | 
 item   | text    |           |          | 
Indexes:
    "cluster_demo_id_idx" btree (id) CLUSTER
```

淑芬說：「索引那一行變成 cluster_demo_id_idx btree (id) CLUSTER，後面多了 CLUSTER。資料庫記下了這張資料表上次是依哪個索引排列的。」

阿哲說：「CLUSTER 只整理執行當下的資料列。之後再寫入，看看新的資料列會放在哪裡。寫進 id 9 和 id 0。」

```
INSERT INTO cluster_demo VALUES (9, '封口貼'), (0, '提袋');
```

```
INSERT 0 2
```

老周說：「INSERT 0 2，寫進了兩筆。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
  ctid  | id |  item  
--------+----+--------
 (0,1)  |  1 | 紙杯
 (0,2)  |  2 | 攪拌棒
 (0,3)  |  3 | 奶精
 (0,4)  |  4 | 吸管
 (0,5)  |  5 | 咖啡豆
 (0,6)  |  6 | 茶包
 (0,7)  |  7 | 杯蓋
 (0,8)  |  8 | 糖包
 (0,9)  |  9 | 封口貼
 (0,10) |  0 | 提袋
(10 rows)
```

淑芬說：「前面八筆仍是 1 到 8，新寫入的 9 和 0 接在最後面，放在 (0,9) 和 (0,10)。後來寫入的資料列不會自動排進索引的順序。」

阿哲說：「再執行一次 CLUSTER，這次只寫資料表名稱，不指定索引。」

```
CLUSTER cluster_demo;
```

```
CLUSTER
```

老周說：「回覆 CLUSTER，沒有出現錯誤。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
  ctid  | id |  item  
--------+----+--------
 (0,1)  |  0 | 提袋
 (0,2)  |  1 | 紙杯
 (0,3)  |  2 | 攪拌棒
 (0,4)  |  3 | 奶精
 (0,5)  |  4 | 吸管
 (0,6)  |  5 | 咖啡豆
 (0,7)  |  6 | 茶包
 (0,8)  |  7 | 杯蓋
 (0,9)  |  8 | 糖包
 (0,10) |  9 | 封口貼
(10 rows)
```

淑芬說：「id 變成 0、1、2、3、4、5、6、7、8、9。沒有指定索引，也照上次用過的 cluster_demo_id_idx 重新排列了。」

阿哲說：「再寫進 id 12 和 id 10，準備看 CLUSTER 放在交易裡會怎麼樣。」

```
INSERT INTO cluster_demo VALUES (12, '杯墊'), (10, '湯匙');
```

```
INSERT 0 2
```

老周說：「INSERT 0 2。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
  ctid  | id |  item  
--------+----+--------
 (0,1)  |  0 | 提袋
 (0,2)  |  1 | 紙杯
 (0,3)  |  2 | 攪拌棒
 (0,4)  |  3 | 奶精
 (0,5)  |  4 | 吸管
 (0,6)  |  5 | 咖啡豆
 (0,7)  |  6 | 茶包
 (0,8)  |  7 | 杯蓋
 (0,9)  |  8 | 糖包
 (0,10) |  9 | 封口貼
 (0,11) | 12 | 杯墊
 (0,12) | 10 | 湯匙
(12 rows)
```

淑芬說：「12 和 10 接在最後面，放在 (0,11) 和 (0,12)，又不是照 id 排的。」

阿哲說：「上一篇看到 VACUUM 不能放在交易裡。先用 BEGIN 開始交易，再在交易裡執行 CLUSTER。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回覆 BEGIN，提示變成 island_light=*>，表示正在交易裡。」

```
CLUSTER cluster_demo;
```

```
CLUSTER
```

淑芬說：「回覆 CLUSTER，提示仍是 island_light=*>，沒有出現錯誤。在這個版本裡，CLUSTER 可以在交易裡執行。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
  ctid  | id |  item  
--------+----+--------
 (0,1)  |  0 | 提袋
 (0,2)  |  1 | 紙杯
 (0,3)  |  2 | 攪拌棒
 (0,4)  |  3 | 奶精
 (0,5)  |  4 | 吸管
 (0,6)  |  5 | 咖啡豆
 (0,7)  |  6 | 茶包
 (0,8)  |  7 | 杯蓋
 (0,9)  |  8 | 糖包
 (0,10) |  9 | 封口貼
 (0,11) | 10 | 湯匙
 (0,12) | 12 | 杯墊
(12 rows)
```

老周說：「在交易裡照 ctid 看，id 是 0 到 9，接著 10、12。交易裡已經依索引的順序排好了。」

阿哲說：「用 ROLLBACK 取消這個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK，提示變回 island_light=>。」

```
SELECT ctid, id, item FROM cluster_demo ORDER BY ctid;
```

```
  ctid  | id |  item  
--------+----+--------
 (0,1)  |  0 | 提袋
 (0,2)  |  1 | 紙杯
 (0,3)  |  2 | 攪拌棒
 (0,4)  |  3 | 奶精
 (0,5)  |  4 | 吸管
 (0,6)  |  5 | 咖啡豆
 (0,7)  |  6 | 茶包
 (0,8)  |  7 | 杯蓋
 (0,9)  |  8 | 糖包
 (0,10) |  9 | 封口貼
 (0,11) | 12 | 杯墊
 (0,12) | 10 | 湯匙
(12 rows)
```

老周說：「最後兩筆又回到 12、10。ROLLBACK 之後，交易裡做的 CLUSTER 也取消了，資料列回到交易開始前的存放順序。」

阿哲說：「cluster_demo 可以刪掉了。接著另外建立一張沒有 CLUSTER 過的資料表，看看不指定索引會怎麼樣。」

```
DROP TABLE cluster_demo;
```

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

```
CREATE TABLE cluster_plain (id integer);
```

```
CREATE TABLE
```

老周說：「回覆 CREATE TABLE。cluster_plain 只有 id 一欄。」

```
INSERT INTO cluster_plain VALUES (3), (1), (2);
```

```
INSERT 0 3
```

淑芬說：「INSERT 0 3，寫進了 3、1、2。」

```
CREATE INDEX cluster_plain_id_idx ON cluster_plain (id);
```

```
CREATE INDEX
```

老周說：「回覆 CREATE INDEX。cluster_plain 有索引，但還沒有對它執行過 CLUSTER。」

阿哲說：「對 cluster_plain 執行 CLUSTER，不指定索引。」

```
CLUSTER cluster_plain;
```

```
ERROR:  there is no previously clustered index for table "cluster_plain"
```

淑芬說：「出現 ERROR: there is no previously clustered index for table "cluster_plain"。這張資料表沒有上次 CLUSTER 用過的索引，所以不指定索引時不知道要依哪個索引排列。提示仍是 island_light=>，因為這一句不在交易裡。」

阿哲說：「看一下 cluster_plain 的存放順序有沒有改變。」

```
SELECT ctid, id FROM cluster_plain ORDER BY ctid;
```

```
 ctid  | id 
-------+----
 (0,1) |  3
 (0,2) |  1
 (0,3) |  2
(3 rows)
```

老周說：「照 ctid 看，id 仍是 3、1、2，和寫入的順序一樣，沒有被重寫。」

阿哲說：「cluster_plain 也可以刪掉了。」

```
DROP TABLE cluster_plain;
```

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。」

```
\dt
```

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor，cluster_demo 和 cluster_plain 都已經不在了。」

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

淑芬說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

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

老周說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「擴充仍只有 plpgsql。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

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

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

淑芬說：「今天用 CLUSTER 依索引順序重寫資料表。cluster_demo 的 id 依 5、2、8、1、6、3、7、4 寫入，照 ctid 看，存放順序和寫入順序一樣。CLUSTER 指定 cluster_demo_id_idx 之後，存放順序變成 1 到 8，資料表定義裡的索引後面多了 CLUSTER。之後寫入的 9 和 0 接在最後面。不指定索引再執行 CLUSTER，仍依上次的索引排成 0 到 9。在 BEGIN 之後執行 CLUSTER 沒有出現錯誤，交易裡排好了，ROLLBACK 之後又回到 12、10 接在最後面的順序。cluster_plain 沒有 CLUSTER 過，不指定索引時出現 there is no previously clustered index，存放順序仍是 3、1、2。最後刪除示範資料表，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百零四篇終端機畫面：用 CLUSTER 依索引順序重寫資料表](/images/posts/pg-88-cluster/terminal.png)
