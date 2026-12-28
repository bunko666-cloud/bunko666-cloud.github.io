---
title: "用清單分割把資料依供應商分開放"
date: 2026-12-29T01:52:02+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "分割表", "清單分割"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用分割表把資料依數量範圍分開放，這一篇用清單分割把資料依供應商分開放。阿哲在交易裡建立分割表 purchase_by_supplier，用 PARTITION BY LIST (supplier) 依供應商分割，再建立山嵐茶行和青山紙品兩個分割區，分割區用 FOR VALUES IN 列出負責的值。把 purchase 的五筆複製進去之後，用 tableoid::regclass 看出咖啡豆和茶包在山嵐茶行的分割區，攪拌棒、糖包和紙杯在青山紙品的分割區。查詢上層的資料表會把五筆一起列出來，也可以直接查詢青山紙品的分割區。對限定供應商是青山紙品的查詢使用 EXPLAIN，計畫只掃描青山紙品的分割區，沒有限定供應商的查詢則用 Append 掃描兩個分割區。放入港口杯行的資料時，因為沒有對應的分割區，出現找不到分割區的錯誤，再用 ROLLBACK TO SAVEPOINT 回到交易裡。接著建立 DEFAULT 分割區，再放入同一筆港口杯行的資料，這次寫入成功，並放在 DEFAULT 分割區。最後 ROLLBACK，分割表和分割區都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用分割表把資料依範圍分開放](/posts/pg-60-partition/)

# 用清單分割把資料依供應商分開放

淑芬說：「上一篇用分割表，把進貨依數量範圍分開放。我平常看進貨，更多時候是一家一家供應商來看。山嵐茶行的放一起，青山紙品的放一起，這樣比較順手。」

老周說：「對帳的時候也是這樣。我會把同一家供應商的進貨挑出來，一筆一筆核對。」

阿哲說：「分割表也可以依清單來分。上一篇用的是範圍，這一篇用的是清單。清單分割是把分割鍵的某幾個值列出來，交給某一個分割區。供應商的名稱不是一段範圍，而是一個一個的名稱，用清單分割比較合適。」

淑芬說：「那沒有列在清單裡的供應商怎麼辦。」

阿哲說：「可以另外準備一個 DEFAULT 分割區，沒有列在清單裡的值就放進那裡。今天先看看沒有 DEFAULT 分割區時會怎樣，再建立 DEFAULT 分割區看看差別。」

老周說：「今天會改到 purchase 和 vendor 嗎。」

阿哲說：「不會。我們在交易裡建立新的分割表，把 purchase 的資料複製過去看，看完之後 ROLLBACK，分割表和分割區都會退回。」

阿哲說：「先看一下目前所在的目錄，再進入 island_light。」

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
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

阿哲說：「先看一次 purchase，確認現在的資料。」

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

淑芬說：「五筆。咖啡豆 12 和茶包 28 是山嵐茶行，攪拌棒 80、糖包 30 和紙杯 40 是青山紙品。」

老周說：「也看一次 vendor。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。港口杯行目前沒有進貨。」

阿哲說：「看看目前有哪些資料表。」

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

淑芬說：「只有 purchase 和 vendor。」

阿哲說：「開始交易。」

```
BEGIN;
```

```
BEGIN
```

老周說：「回應是 BEGIN，提示變成 island_light=*>。」

阿哲說：「建立分割表 purchase_by_supplier，欄位和 purchase 一樣，是 item、qty、supplier。最後加上 PARTITION BY LIST (supplier)，表示依照 supplier 的清單來分割。」

```
CREATE TABLE purchase_by_supplier (item text, qty integer, supplier text) PARTITION BY LIST (supplier);
```

```
CREATE TABLE
```

淑芬說：「回應是 CREATE TABLE。和上一篇的差別，就是 RANGE 換成了 LIST。」

阿哲說：「對。接下來建立山嵐茶行的分割區 purchase_by_supplier_shanlan，用 FOR VALUES IN ('山嵐茶行') 寫明這個分割區負責山嵐茶行。」

```
CREATE TABLE purchase_by_supplier_shanlan PARTITION OF purchase_by_supplier FOR VALUES IN ('山嵐茶行');
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「再建立青山紙品的分割區 purchase_by_supplier_qingshan，負責青山紙品。」

```
CREATE TABLE purchase_by_supplier_qingshan PARTITION OF purchase_by_supplier FOR VALUES IN ('青山紙品');
```

```
CREATE TABLE
```

淑芬說：「兩個分割區都建立好了。IN 後面可以寫好幾個值嗎。」

阿哲說：「可以。如果想把兩家供應商放在同一個分割區，就在 IN 後面用逗號把兩個名稱列出來。今天一家供應商一個分割區，所以每個 IN 裡只寫一個名稱。」

老周說：「看一下 purchase_by_supplier，確認分割區。」

```
\d+ purchase_by_supplier
```

```
                              Partitioned table "public.purchase_by_supplier"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: LIST (supplier)
Partitions:
    purchase_by_supplier_qingshan FOR VALUES IN ('青山紙品')
    purchase_by_supplier_shanlan FOR VALUES IN ('山嵐茶行')
```

淑芬說：「標題寫著 Partitioned table，表示這是分割表。下面有 Partition key: LIST (supplier)，再下面的 Partitions 列出兩個分割區，一個負責青山紙品，一個負責山嵐茶行。」

阿哲說：「把 purchase 的五筆複製進 purchase_by_supplier。寫入的時候只要寫上層的資料表名稱，資料庫會依照供應商，把每一筆放進對應的分割區。」

```
INSERT INTO purchase_by_supplier SELECT item, qty, supplier FROM purchase;
```

```
INSERT 0 5
```

老周說：「INSERT 0 5，寫入五筆。」

阿哲說：「看看每一筆放在哪個分割區。tableoid 是每一列實際所在的資料表，轉成 regclass 之後會顯示資料表名稱，這裡把它取名為 part，並依供應商和品項排序。」

```
SELECT tableoid::regclass AS part, item, qty, supplier FROM purchase_by_supplier ORDER BY supplier, item;
```

```
             part              |  item  | qty | supplier 
-------------------------------+--------+-----+----------
 purchase_by_supplier_shanlan  | 咖啡豆 |  12 | 山嵐茶行
 purchase_by_supplier_shanlan  | 茶包   |  28 | 山嵐茶行
 purchase_by_supplier_qingshan | 攪拌棒 |  80 | 青山紙品
 purchase_by_supplier_qingshan | 糖包   |  30 | 青山紙品
 purchase_by_supplier_qingshan | 紙杯   |  40 | 青山紙品
(5 rows)
```

淑芬說：「咖啡豆 12 和茶包 28 在 purchase_by_supplier_shanlan。攪拌棒 80、糖包 30 和紙杯 40 在 purchase_by_supplier_qingshan。」

老周說：「同一家供應商的進貨，確實放在同一個分割區。」

阿哲說：「查詢上層的 purchase_by_supplier，看看五筆會不會一起列出來。」

```
SELECT item, qty, supplier FROM purchase_by_supplier ORDER BY item;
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

淑芬說：「五筆都在，順序和 purchase 一樣。雖然資料依供應商分開放在兩個分割區，查詢上層的資料表就能一起看到。」

阿哲說：「如果只想看青山紙品的分割區，也可以直接查詢 purchase_by_supplier_qingshan。」

```
SELECT item, qty, supplier FROM purchase_by_supplier_qingshan ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

老周說：「三筆，攪拌棒 80、糖包 30 和紙杯 40，都是青山紙品。直接查詢分割區，只會看到放在那個分割區裡的資料。」

淑芬說：「如果查詢上層的資料表，但是條件只限定一家供應商，資料庫會去看每一個分割區嗎。」

阿哲說：「用 EXPLAIN 看看。查詢 purchase_by_supplier，條件是 supplier 等於青山紙品。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase_by_supplier WHERE supplier = '青山紙品';
```

```
                                             QUERY PLAN                                             
----------------------------------------------------------------------------------------------------
 Seq Scan on purchase_by_supplier_qingshan purchase_by_supplier  (cost=0.00..20.62 rows=4 width=68)
   Filter: (supplier = '青山紙品'::text)
(2 rows)
```

老周說：「計畫只有一行 Seq Scan on purchase_by_supplier_qingshan，下面一行是 Filter，條件是 supplier 等於青山紙品。沒有出現山嵐茶行的分割區。」

阿哲說：「這是實際跑出來的計畫。條件限定青山紙品，青山紙品的資料只會在 purchase_by_supplier_qingshan，所以計畫裡只掃描這個分割區。這裡沒有增加資料，也沒有調整設定，就是這五筆資料跑出來的結果。」

淑芬說：「那沒有限定供應商的時候呢。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase_by_supplier;
```

```
                                                  QUERY PLAN                                                  
--------------------------------------------------------------------------------------------------------------
 Append  (cost=0.00..45.50 rows=1700 width=68)
   ->  Seq Scan on purchase_by_supplier_shanlan purchase_by_supplier_1  (cost=0.00..18.50 rows=850 width=68)
   ->  Seq Scan on purchase_by_supplier_qingshan purchase_by_supplier_2  (cost=0.00..18.50 rows=850 width=68)
(3 rows)
```

老周說：「這次是 Append，下面列出兩個 Seq Scan，分別掃描 purchase_by_supplier_shanlan 和 purchase_by_supplier_qingshan。」

阿哲說：「沒有限定供應商，就要把兩個分割區都看過，所以兩個分割區都出現在計畫裡。兩個計畫放在一起比較，可以看出條件限定一家供應商時的差別。」

阿哲說：「接著試一筆沒有列在清單裡的供應商。先設儲存點 before_unlisted，再放入杯蓋，數量 20，供應商港口杯行。港口杯行沒有自己的分割區。」

```
SAVEPOINT before_unlisted;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
INSERT INTO purchase_by_supplier VALUES ('杯蓋', 20, '港口杯行');
```

```
ERROR:  no partition of relation "purchase_by_supplier" found for row
DETAIL:  Partition key of the failing row contains (supplier) = (港口杯行).
```

淑芬說：「出現錯誤，說找不到 purchase_by_supplier 的分割區可以放這一列。下面一行說明，這一列的分割鍵 supplier 是港口杯行。提示變成 island_light=!>。」

阿哲說：「只有兩個分割區的時候，清單分割只接受列在清單裡的供應商。港口杯行不在清單裡，也沒有地方可以放，所以出現錯誤。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_unlisted;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK，提示回到 island_light=*>。」

阿哲說：「現在建立 DEFAULT 分割區 purchase_by_supplier_other。DEFAULT 分割區負責所有沒有列在其他分割區清單裡的值。」

```
CREATE TABLE purchase_by_supplier_other PARTITION OF purchase_by_supplier DEFAULT;
```

```
CREATE TABLE
```

淑芬說：「回應是 CREATE TABLE。再看一次 purchase_by_supplier。」

```
\d+ purchase_by_supplier
```

```
                              Partitioned table "public.purchase_by_supplier"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: LIST (supplier)
Partitions:
    purchase_by_supplier_qingshan FOR VALUES IN ('青山紙品')
    purchase_by_supplier_shanlan FOR VALUES IN ('山嵐茶行')
    purchase_by_supplier_other DEFAULT
```

老周說：「Partitions 下面多了一行 purchase_by_supplier_other DEFAULT，現在有三個分割區。」

阿哲說：「再放入剛才那一筆杯蓋，數量 20，供應商港口杯行。」

```
INSERT INTO purchase_by_supplier VALUES ('杯蓋', 20, '港口杯行');
```

```
INSERT 0 1
```

淑芬說：「這次是 INSERT 0 1，寫入成功了。」

阿哲說：「看看每一筆現在放在哪個分割區。」

```
SELECT tableoid::regclass AS part, item, qty, supplier FROM purchase_by_supplier ORDER BY supplier, item;
```

```
             part              |  item  | qty | supplier 
-------------------------------+--------+-----+----------
 purchase_by_supplier_shanlan  | 咖啡豆 |  12 | 山嵐茶行
 purchase_by_supplier_shanlan  | 茶包   |  28 | 山嵐茶行
 purchase_by_supplier_other    | 杯蓋   |  20 | 港口杯行
 purchase_by_supplier_qingshan | 攪拌棒 |  80 | 青山紙品
 purchase_by_supplier_qingshan | 糖包   |  30 | 青山紙品
 purchase_by_supplier_qingshan | 紙杯   |  40 | 青山紙品
(6 rows)
```

老周說：「六筆。杯蓋 20 的港口杯行在 purchase_by_supplier_other。山嵐茶行的兩筆和青山紙品的三筆，還是在各自的分割區。」

淑芬說：「有了 DEFAULT 分割區，沒有列在清單裡的供應商就有地方可以放，不會再出現錯誤。」

阿哲說：「數一下 purchase_by_supplier 有幾筆。」

```
SELECT count(*) FROM purchase_by_supplier;
```

```
 count 
-------
     6
(1 row)
```

老周說：「六筆，原本的五筆加上杯蓋這一筆。」

阿哲說：「看完了，ROLLBACK，把交易裡建立的分割表和分割區一起退回。」

```
ROLLBACK;
```

```
ROLLBACK
```

老周說：「提示回到 island_light=>。看看目前有哪些資料表。」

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

淑芬說：「只有 purchase 和 vendor，分割表和三個分割區都已經退回了。」

阿哲說：「再看一次 purchase。」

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

老周說：「還是五筆，數量和供應商都沒有變。」

淑芬說：「再看一次 vendor。」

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

淑芬說：「還是三家。」

阿哲說：「看看 purchase 的結構。」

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

老周說：「三個欄位，item、qty、supplier，兩個索引，還有指向 vendor 的外鍵，都和原本一樣。」

阿哲說：「看看索引。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

阿哲說：「看看檢視。」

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

淑芬說：「兩個檢視，purchase_with_city 和 vendor_purchase_count。」

阿哲說：「看看實體化檢視。」

```
\dm
```

```
Did not find any materialized views.
```

阿哲說：「看看序號。」

```
\ds
```

```
Did not find any sequences.
```

阿哲說：「看看函式和程序。」

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

阿哲說：「看看觸發器。」

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

老周說：「看看 domain。」

```
\dD
```

```
                        List of domains
 Schema | Name | Type | Collation | Nullable | Default | Check 
--------+------+------+-----------+----------+---------+-------
(0 rows)
```

阿哲說：「看看自己建立的資料型別。」

```
\dT
```

```
     List of data types
 Schema | Name | Description 
--------+------+-------------
(0 rows)
```

阿哲說：「最後看看 schema。」

```
\dn
```

```
      List of schemas
  Name  |       Owner       
--------+-------------------
 public | pg_database_owner
(1 row)
```

老周說：「沒有實體化檢視，沒有序號，沒有函式和程序，沒有觸發器，沒有 domain，沒有自己建立的型別，schema 只有 public。」

阿哲說：「看看目前安裝了哪些擴充。」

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

淑芬說：「只有 plpgsql。purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到清單分割可以把資料依供應商分開放。先建立上層的資料表，加上 PARTITION BY LIST (欄位)，再一個一個建立分割區，用 FOR VALUES IN 列出這個分割區負責的值。用描述資料表的指令可以看到分割鍵和各個分割區負責的值。寫入時只要寫上層的資料表，資料庫會依照供應商把每一筆放進對應的分割區，用 tableoid::regclass 可以看出每一筆實際放在哪裡。查詢上層的資料表會把各個分割區的資料一起列出來，也可以直接查詢某一個分割區。條件限定一家供應商時，EXPLAIN 的計畫只掃描對應的分割區，沒有限定供應商時則會掃描各個分割區。沒有 DEFAULT 分割區時，沒有列在清單裡的供應商會出現找不到分割區的錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。建立 DEFAULT 分割區之後，沒有列在清單裡的供應商就會放進 DEFAULT 分割區。」

下面是實際在終端機跑過的畫面。

![第七十七篇終端機畫面：用清單分割把資料依供應商分開放](/images/posts/pg-61-list-partition/terminal.png)
