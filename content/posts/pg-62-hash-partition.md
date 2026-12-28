---
title: "用雜湊分割把資料分散到幾個分割區"
date: 2026-12-29T01:56:26+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "分割表", "雜湊分割"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用清單分割把資料依供應商分開放，這一篇用雜湊分割把資料分散到幾個分割區。阿哲在交易裡建立分割表 purchase_by_hash，用 PARTITION BY HASH (item) 依品項分割，再建立兩個分割區，分割區用 FOR VALUES WITH (MODULUS 2, REMAINDER 0) 和 REMAINDER 1 寫明除數和餘數。把 purchase 的五筆複製進去之後，用 tableoid::regclass 看出咖啡豆、紙杯和茶包在餘數 0 的分割區，攪拌棒和糖包在餘數 1 的分割區，數一數分別是三筆和兩筆。查詢上層的資料表會把五筆一起列出來，也可以直接查詢餘數 0 的分割區。對限定品項是咖啡豆的查詢使用 EXPLAIN，計畫只掃描餘數 0 的分割區，沒有限定品項的查詢則用 Append 掃描兩個分割區。建立餘數 2 的分割區時，因為餘數必須小於除數，出現錯誤；再建立一個餘數 0 的分割區時，因為和既有的分割區重疊，也出現錯誤，兩次都用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，分割表和分割區都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用清單分割把資料依供應商分開放](/posts/pg-61-list-partition/)

# 用雜湊分割把資料分散到幾個分割區

淑芬說：「上一篇用清單分割，把進貨依供應商分開放。同一家供應商的進貨會放在同一個分割區，這樣看很清楚。」

老周說：「不過有時候我們不是要同一類的放在一起，而是希望資料平均分散到幾個地方。」

阿哲說：「這種情況可以用雜湊分割。雜湊分割不會看分割鍵落在哪一段範圍，也不會看它是不是列在哪一個清單裡。資料庫會先把分割鍵算出一個雜湊值，再用這個雜湊值除以一個除數，看餘數是多少，就放進負責那個餘數的分割區。」

淑芬說：「除數和餘數，聽起來像在做除法。」

阿哲說：「就是除法。如果除數是 2，餘數只會是 0 或 1，所以會有兩個分割區。如果除數是 3，餘數會是 0、1 或 2，就會有三個分割區。今天用除數 2，分成兩個分割區。」

老周說：「那分割鍵要用哪一個欄位。」

阿哲說：「用品項 item。上一篇用供應商，這一篇換成品項，看看不同品項會分散到哪裡。」

淑芬說：「今天會改到 purchase 和 vendor 嗎。」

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

阿哲說：「建立分割表 purchase_by_hash，欄位和 purchase 一樣，是 item、qty、supplier。最後加上 PARTITION BY HASH (item)，表示依照 item 的雜湊值來分割。」

```
CREATE TABLE purchase_by_hash (item text, qty integer, supplier text) PARTITION BY HASH (item);
```

```
CREATE TABLE
```

淑芬說：「回應是 CREATE TABLE。和上一篇的差別，就是 LIST 換成了 HASH，括號裡的欄位換成了 item。」

阿哲說：「對。接下來建立第一個分割區 purchase_by_hash_0，用 FOR VALUES WITH (MODULUS 2, REMAINDER 0) 寫明除數是 2，這個分割區負責餘數 0。」

```
CREATE TABLE purchase_by_hash_0 PARTITION OF purchase_by_hash FOR VALUES WITH (MODULUS 2, REMAINDER 0);
```

```
CREATE TABLE
```

老周說：「回應是 CREATE TABLE。」

阿哲說：「再建立第二個分割區 purchase_by_hash_1，除數一樣是 2，負責餘數 1。」

```
CREATE TABLE purchase_by_hash_1 PARTITION OF purchase_by_hash FOR VALUES WITH (MODULUS 2, REMAINDER 1);
```

```
CREATE TABLE
```

淑芬說：「兩個分割區都建立好了。每個分割區都要寫一樣的除數嗎。」

阿哲說：「對，同一張雜湊分割表的分割區，除數要一致。餘數則每個分割區負責一個，不能重複。」

老周說：「看一下 purchase_by_hash，確認分割區。」

```
\d+ purchase_by_hash
```

```
                                Partitioned table "public.purchase_by_hash"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: HASH (item)
Partitions:
    purchase_by_hash_0 FOR VALUES WITH (modulus 2, remainder 0)
    purchase_by_hash_1 FOR VALUES WITH (modulus 2, remainder 1)
```

淑芬說：「標題寫著 Partitioned table，表示這是分割表。下面有 Partition key: HASH (item)，再下面的 Partitions 列出兩個分割區，一個是 modulus 2, remainder 0，一個是 modulus 2, remainder 1。」

阿哲說：「把 purchase 的五筆複製進 purchase_by_hash。寫入的時候只要寫上層的資料表名稱，資料庫會依照 item 的雜湊值除以 2 的餘數，把每一筆放進對應的分割區。」

```
INSERT INTO purchase_by_hash SELECT item, qty, supplier FROM purchase;
```

```
INSERT 0 5
```

老周說：「INSERT 0 5，寫入五筆。」

阿哲說：「看看每一筆放在哪個分割區。tableoid 是每一列實際所在的資料表，轉成 regclass 之後會顯示資料表名稱，這裡把它取名為 part，並依分割區和品項排序。」

```
SELECT tableoid::regclass AS part, item, qty, supplier FROM purchase_by_hash ORDER BY part, item;
```

```
        part        |  item  | qty | supplier 
--------------------+--------+-----+----------
 purchase_by_hash_0 | 咖啡豆 |  12 | 山嵐茶行
 purchase_by_hash_0 | 紙杯   |  40 | 青山紙品
 purchase_by_hash_0 | 茶包   |  28 | 山嵐茶行
 purchase_by_hash_1 | 攪拌棒 |  80 | 青山紙品
 purchase_by_hash_1 | 糖包   |  30 | 青山紙品
(5 rows)
```

淑芬說：「咖啡豆 12、紙杯 40 和茶包 28 在 purchase_by_hash_0。攪拌棒 80 和糖包 30 在 purchase_by_hash_1。」

老周說：「和上一篇不一樣。上一篇同一家供應商的進貨放在同一個分割區，這裡咖啡豆和茶包雖然都是山嵐茶行，卻和紙杯放在一起，而青山紙品的三筆也分到了兩個分割區。」

阿哲說：「對。雜湊分割看的是品項算出來的餘數，不是供應商，所以不會把同一家供應商的資料放在一起。它的用意是把資料分散開。」

阿哲說：「數一數每個分割區各有幾筆。」

```
SELECT tableoid::regclass AS part, count(*) FROM purchase_by_hash GROUP BY tableoid ORDER BY part;
```

```
        part        | count 
--------------------+-------
 purchase_by_hash_0 |     3
 purchase_by_hash_1 |     2
(2 rows)
```

淑芬說：「purchase_by_hash_0 有三筆，purchase_by_hash_1 有兩筆。五筆分成三筆和兩筆，兩個分割區都有資料。」

阿哲說：「查詢上層的 purchase_by_hash，看看五筆會不會一起列出來。」

```
SELECT item, qty, supplier FROM purchase_by_hash ORDER BY item;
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

淑芬說：「五筆都在，順序和 purchase 一樣。雖然資料分散在兩個分割區，查詢上層的資料表就能一起看到。」

阿哲說：「如果只想看餘數 0 的分割區，也可以直接查詢 purchase_by_hash_0。」

```
SELECT item, qty, supplier FROM purchase_by_hash_0 ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 紙杯   |  40 | 青山紙品
 茶包   |  28 | 山嵐茶行
(3 rows)
```

老周說：「三筆，咖啡豆 12、紙杯 40 和茶包 28，和剛才看到的一樣。直接查詢分割區，只會看到放在那個分割區裡的資料。」

淑芬說：「如果查詢上層的資料表，但是條件只限定一個品項，資料庫會去看每一個分割區嗎。」

阿哲說：「用 EXPLAIN 看看。查詢 purchase_by_hash，條件是 item 等於咖啡豆。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase_by_hash WHERE item = '咖啡豆';
```

```
                                     QUERY PLAN                                      
-------------------------------------------------------------------------------------
 Seq Scan on purchase_by_hash_0 purchase_by_hash  (cost=0.00..20.62 rows=4 width=68)
   Filter: (item = '咖啡豆'::text)
(2 rows)
```

老周說：「計畫只有一行 Seq Scan on purchase_by_hash_0，下面一行是 Filter，條件是 item 等於咖啡豆。沒有出現 purchase_by_hash_1。」

阿哲說：「這是實際跑出來的計畫。條件限定 item 等於咖啡豆，咖啡豆的雜湊值除以 2 的餘數只有一個，所以資料庫知道只要看一個分割區。剛才看到咖啡豆在 purchase_by_hash_0，計畫裡也只掃描這個分割區。這裡沒有增加資料，也沒有調整設定，就是這五筆資料跑出來的結果。」

淑芬說：「那沒有限定品項的時候呢。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase_by_hash;
```

```
                                          QUERY PLAN                                           
-----------------------------------------------------------------------------------------------
 Append  (cost=0.00..45.50 rows=1700 width=68)
   ->  Seq Scan on purchase_by_hash_0 purchase_by_hash_1  (cost=0.00..18.50 rows=850 width=68)
   ->  Seq Scan on purchase_by_hash_1 purchase_by_hash_2  (cost=0.00..18.50 rows=850 width=68)
(3 rows)
```

老周說：「這次是 Append，下面列出兩個 Seq Scan，分別掃描 purchase_by_hash_0 和 purchase_by_hash_1。」

阿哲說：「沒有限定品項，就要把兩個分割區都看過，所以兩個分割區都出現在計畫裡。兩個計畫放在一起比較，可以看出條件限定分割鍵時的差別。」

阿哲說：「接著試兩個建立分割區時會出錯的情況。第一個是餘數不小於除數。先設儲存點 before_bad_remainder，再建立 purchase_by_hash_2，除數寫 2，餘數也寫 2。」

```
SAVEPOINT before_bad_remainder;
```

```
SAVEPOINT
```

老周說：「回應是 SAVEPOINT。」

```
CREATE TABLE purchase_by_hash_2 PARTITION OF purchase_by_hash FOR VALUES WITH (MODULUS 2, REMAINDER 2);
```

```
ERROR:  remainder for hash partition must be less than modulus
```

淑芬說：「出現錯誤，說雜湊分割區的餘數必須小於除數。提示變成 island_light=!>。」

阿哲說：「除數是 2 的時候，餘數只會是 0 或 1，不會有餘數 2。所以餘數 2 不能拿來建立分割區。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_bad_remainder;
```

```
ROLLBACK
```

老周說：「回應是 ROLLBACK，提示回到 island_light=*>。」

阿哲說：「第二個是餘數重疊。設儲存點 before_overlap，再建立 purchase_by_hash_again，除數 2，餘數 0。餘數 0 已經由 purchase_by_hash_0 負責了。」

```
SAVEPOINT before_overlap;
```

```
SAVEPOINT
```

淑芬說：「回應是 SAVEPOINT。」

```
CREATE TABLE purchase_by_hash_again PARTITION OF purchase_by_hash FOR VALUES WITH (MODULUS 2, REMAINDER 0);
```

```
ERROR:  partition "purchase_by_hash_again" would overlap partition "purchase_by_hash_0"
LINE 1: ...sh_again PARTITION OF purchase_by_hash FOR VALUES WITH (MODU...
                                                             ^
```

老周說：「出現錯誤，說 purchase_by_hash_again 會和 purchase_by_hash_0 重疊。下面還有一行指出出錯的位置，提示又變成 island_light=!>。」

阿哲說：「同一個餘數只能交給一個分割區。如果兩個分割區都負責餘數 0，資料庫就不知道該把餘數 0 的資料放進哪一個，所以不允許重疊。」

阿哲說：「回到剛才的儲存點。」

```
ROLLBACK TO SAVEPOINT before_overlap;
```

```
ROLLBACK
```

淑芬說：「回應是 ROLLBACK，提示回到 island_light=*>。再看一次 purchase_by_hash。」

```
\d+ purchase_by_hash
```

```
                                Partitioned table "public.purchase_by_hash"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 item     | text    |           |          |         | extended |             |              | 
 qty      | integer |           |          |         | plain    |             |              | 
 supplier | text    |           |          |         | extended |             |              | 
Partition key: HASH (item)
Partitions:
    purchase_by_hash_0 FOR VALUES WITH (modulus 2, remainder 0)
    purchase_by_hash_1 FOR VALUES WITH (modulus 2, remainder 1)
```

老周說：「Partitions 下面還是只有兩個分割區，剛才兩個出錯的分割區都沒有建立起來。」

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

淑芬說：「只有 purchase 和 vendor，分割表和兩個分割區都已經退回了。」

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

阿哲說：「好。今天看到雜湊分割可以把資料分散到幾個分割區。先建立上層的資料表，加上 PARTITION BY HASH (欄位)，再一個一個建立分割區，用 FOR VALUES WITH (MODULUS 除數, REMAINDER 餘數) 寫明除數和這個分割區負責的餘數。用描述資料表的指令可以看到分割鍵和各個分割區的除數與餘數。寫入時只要寫上層的資料表，資料庫會依照分割鍵的雜湊值除以除數的餘數，把每一筆放進對應的分割區，用 tableoid::regclass 可以看出每一筆實際放在哪裡。雜湊分割不會把同一家供應商的資料放在一起，而是把資料分散開。查詢上層的資料表會把各個分割區的資料一起列出來，也可以直接查詢某一個分割區。條件限定分割鍵 item 時，EXPLAIN 的計畫只掃描一個分割區，沒有限定品項時則會掃描各個分割區。餘數不小於除數，或者餘數和既有的分割區重疊，都會出現錯誤，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第七十八篇終端機畫面：用雜湊分割把資料分散到幾個分割區](/images/posts/pg-62-hash-partition/terminal.png)
