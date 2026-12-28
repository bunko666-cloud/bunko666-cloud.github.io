---
title: "用運算式索引替算出來的值建索引"
date: 2026-12-29T01:19:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "索引", "運算式索引"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用部分索引只替符合條件的資料列建索引，這一篇用運算式索引替算出來的值建索引。阿哲在交易裡先列出 qty 乘以 2、lower(item)、item 接上 supplier 三個算出來的值，再替 qty 乘以 2 建立運算式索引 purchase_double_qty_idx，查看 purchase 的結構時看到 btree ((qty * 2))，pg_indexes 的 indexdef 也看得到這個運算式。查詢 qty 乘以 2 等於 60 找到糖包，EXPLAIN 的計畫是 Seq Scan，查 qty 等於 30 的計畫也是 Seq Scan，因為資料表只有五筆。接著建立 lower(item) 和 item 接上 supplier 兩個運算式索引，函式寫法不必多加括號，運算子寫法要多加一層括號。故意少寫括號建立索引，出現 syntax error，提示變成 island_light=!>，再用 ROLLBACK TO SAVEPOINT 回到交易裡。最後 ROLLBACK，三個新索引都退回，進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用部分索引只替符合條件的資料列建索引](/posts/pg-52-partial-index/)

# 用運算式索引替算出來的值建索引

淑芬說：「我有時候查進貨，不是直接看數量，而是先把數量換算一下。例如每一包都要準備兩份，我就會想找數量乘以二剛好是六十的品項。」

老周說：「第三十一篇替 qty 建的索引，放進去的是 qty 本身的值。上一篇的部分索引，也是放 qty 的值，只是只收符合條件的列。如果查的是算出來的值，索引裡放的也是欄位本身嗎。」

阿哲說：「可以不是。建立索引的時候，括號裡不一定要寫欄位名稱，也可以寫一個運算式，例如 qty 乘以 2。這樣索引裡放的就是每一列算出來的結果。這種索引叫做運算式索引。」

淑芬說：「那原本的索引會被換掉嗎。」

阿哲說：「不會。運算式索引是另外建立的，原本的 purchase_qty_idx 和 purchase_supplier_idx 都會留著。今天在交易裡建立，看完之後再退回，不動 purchase 和 vendor。」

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

淑芬說：「五筆。咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

阿哲說：「再看一次 purchase 的結構。」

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

老周說：「下面的 Indexes 有兩個，purchase_qty_idx 和 purchase_supplier_idx，括號裡都是欄位名稱。」

阿哲說：「再用 \di 看一次目前所有的索引。」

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

老周說：「三個索引，purchase_qty_idx、purchase_supplier_idx，還有 vendor 的主鍵 vendor_pkey。」

阿哲說：「好。開始交易。」

```
BEGIN;
```

```
BEGIN
```

淑芬說：「提示從 island_light=> 變成 island_light=*>，表示現在在交易裡。」

阿哲說：「建立運算式索引之前，先把幾個算出來的值列出來看看。數量乘以 2、品項轉成小寫的 lower(item)，還有品項接上供應商的 item || supplier。」

```
SELECT item, qty, qty * 2 AS double_qty, lower(item) AS lower_item, item || supplier AS item_supplier FROM purchase ORDER BY item;
```

```
  item  | qty | double_qty | lower_item | item_supplier  
--------+-----+------------+------------+----------------
 咖啡豆 |  12 |         24 | 咖啡豆     | 咖啡豆山嵐茶行
 攪拌棒 |  80 |        160 | 攪拌棒     | 攪拌棒青山紙品
 糖包   |  30 |         60 | 糖包       | 糖包青山紙品
 紙杯   |  40 |         80 | 紙杯       | 紙杯青山紙品
 茶包   |  28 |         56 | 茶包       | 茶包山嵐茶行
(5 rows)
```

老周說：「double_qty 是 24、160、60、80、56，剛好都是數量的兩倍。乘以二等於六十的，是糖包，它的數量是 30。」

淑芬說：「lower_item 那一欄，看起來和 item 一模一樣。」

阿哲說：「對。lower 會把英文字母轉成小寫，我們的品項都是中文，沒有英文字母，所以算出來的值和原本一樣。item_supplier 那一欄，是品項和供應商接在一起，例如咖啡豆山嵐茶行、糖包青山紙品。」

阿哲說：「現在建立第一個運算式索引。CREATE INDEX 後面寫索引名稱 purchase_double_qty_idx，ON purchase 後面的括號裡寫 (qty * 2)。因為 qty * 2 是運算式，外面要再多一層括號，所以看起來是兩層括號。」

```
CREATE INDEX purchase_double_qty_idx ON purchase ((qty * 2));
```

```
CREATE INDEX
```

阿哲說：「顯示 CREATE INDEX，表示建立好了。用 \d purchase 看看。」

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
    "purchase_double_qty_idx" btree ((qty * 2))
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「Indexes 多了一行 purchase_double_qty_idx，後面寫著 btree ((qty * 2))，括號裡是運算式，不是欄位名稱。原本的兩個索引也還在。」

淑芬說：「所以這個索引裡放的，是每一列數量乘以二的結果。」

阿哲說：「對。再查 pg_indexes 這個系統檢視，看 indexdef 這一欄。」

```
SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'purchase' ORDER BY indexname;
```

```
        indexname        |                                     indexdef                                      
-------------------------+-----------------------------------------------------------------------------------
 purchase_double_qty_idx | CREATE INDEX purchase_double_qty_idx ON public.purchase USING btree (((qty * 2)))
 purchase_qty_idx        | CREATE INDEX purchase_qty_idx ON public.purchase USING btree (qty)
 purchase_supplier_idx   | CREATE INDEX purchase_supplier_idx ON public.purchase USING btree (supplier)
(3 rows)
```

老周說：「purchase_double_qty_idx 的定義最後是 (((qty * 2)))，括號比我們寫的還多一層。另外兩個索引的定義，括號裡是 qty 和 supplier。」

阿哲說：「對。pg_indexes 顯示定義時，會把運算式外面再包一層括號，所以看到三層括號。內容一樣是 qty 乘以 2。」

淑芬說：「那我來查數量乘以二等於六十的品項。」

```
SELECT item, qty, qty * 2 AS double_qty FROM purchase WHERE qty * 2 = 60 ORDER BY item;
```

```
 item | qty | double_qty 
------+-----+------------
 糖包 |  30 |         60
(1 row)
```

淑芬說：「找到一筆，糖包，數量 30，double_qty 是 60。」

阿哲說：「用 EXPLAIN 看看這個查詢的計畫。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase WHERE qty * 2 = 60;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.07 rows=1 width=68)
   Filter: ((qty * 2) = 60)
(2 rows)
```

老周說：「計畫寫的是 Seq Scan on purchase，下面一行是 Filter: ((qty * 2) = 60)。沒有出現索引掃描。」

阿哲說：「是的。purchase 只有五筆，從頭讀一遍的成本很低，規劃器就選了 Seq Scan，沒有用剛建立的運算式索引。這是這張小表上實際出現的計畫，我們照實記下來。」

老周說：「糖包的數量是 30。如果直接查 qty 等於 30，會不會用到這個運算式索引。」

```
EXPLAIN SELECT item, qty, supplier FROM purchase WHERE qty = 30;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=1 width=68)
   Filter: (qty = 30)
(2 rows)
```

淑芬說：「這一次也是 Seq Scan，下面一行是 Filter: (qty = 30)。」

阿哲說：「這一次兩種查詢的計畫都是 Seq Scan，所以從計畫上看不出差別。不過可以從寫法來看：運算式索引記的是 qty 乘以 2，查詢條件寫 qty 乘以 2 等於 60，兩邊是同一個運算式。直接寫 qty 等於 30，條件裡只有 qty 本身，和索引裡的運算式不一樣。之後資料變多，規劃器可能會改選別的做法，到時候再看計畫就知道了。」

淑芬說：「剛剛看到的 lower(item)，也可以拿來建運算式索引嗎。」

阿哲說：「可以。函式呼叫的寫法，外面不必再多加括號，直接寫 lower(item) 就可以。」

```
CREATE INDEX purchase_lower_item_idx ON purchase (lower(item));
```

```
CREATE INDEX
```

老周說：「顯示 CREATE INDEX。品項接上供應商的寫法呢。」

阿哲說：「item || supplier 用的是 || 這個運算子，和 qty * 2 一樣，外面要再多一層括號。」

```
CREATE INDEX purchase_item_supplier_idx ON purchase ((item || supplier));
```

```
CREATE INDEX
```

阿哲說：「也顯示 CREATE INDEX。用 \d purchase 看看三個運算式索引。」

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
    "purchase_double_qty_idx" btree ((qty * 2))
    "purchase_item_supplier_idx" btree ((item || supplier))
    "purchase_lower_item_idx" btree (lower(item))
    "purchase_qty_idx" btree (qty)
    "purchase_supplier_idx" btree (supplier)
Foreign-key constraints:
    "purchase_supplier_fkey" FOREIGN KEY (supplier) REFERENCES vendor(name)
```

老周說：「Indexes 有五行。purchase_lower_item_idx 後面是 btree (lower(item))，只有一層括號。purchase_item_supplier_idx 後面是 btree ((item || supplier))，有兩層括號。原本的兩個索引也還在。」

淑芬說：「函式的寫法和運算子的寫法，括號的層數不一樣。」

阿哲說：「對。再查一次 pg_indexes。」

```
SELECT indexname, indexdef FROM pg_indexes WHERE tablename = 'purchase' ORDER BY indexname;
```

```
         indexname          |                                           indexdef                                            
----------------------------+-----------------------------------------------------------------------------------------------
 purchase_double_qty_idx    | CREATE INDEX purchase_double_qty_idx ON public.purchase USING btree (((qty * 2)))
 purchase_item_supplier_idx | CREATE INDEX purchase_item_supplier_idx ON public.purchase USING btree (((item || supplier)))
 purchase_lower_item_idx    | CREATE INDEX purchase_lower_item_idx ON public.purchase USING btree (lower(item))
 purchase_qty_idx           | CREATE INDEX purchase_qty_idx ON public.purchase USING btree (qty)
 purchase_supplier_idx      | CREATE INDEX purchase_supplier_idx ON public.purchase USING btree (supplier)
(5 rows)
```

老周說：「五行。lower(item) 的定義最後是 (lower(item))，另外兩個運算式索引的定義最後是 (((qty * 2))) 和 (((item || supplier)))。」

阿哲說：「對。用品項接上供應商來查一次。」

```
SELECT item, supplier, item || supplier AS item_supplier FROM purchase WHERE item || supplier = '糖包青山紙品';
```

```
 item | supplier | item_supplier 
------+----------+---------------
 糖包 | 青山紙品 | 糖包青山紙品
(1 row)
```

淑芬說：「找到一筆，糖包，青山紙品，接起來是糖包青山紙品。」

阿哲說：「用 EXPLAIN 看看這個查詢的計畫。」

```
EXPLAIN SELECT item, supplier FROM purchase WHERE item || supplier = '糖包青山紙品';
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.07 rows=1 width=64)
   Filter: ((item || supplier) = '糖包青山紙品'::text)
(2 rows)
```

老周說：「計畫也是 Seq Scan on purchase，下面一行是 Filter，條件是 item 接上 supplier 等於糖包青山紙品。」

阿哲說：「對。這一次也是 Seq Scan，沒有出現索引掃描。三次 EXPLAIN 的計畫都是 Seq Scan。」

淑芬說：「如果 qty * 2 外面忘了多加括號，會怎麼樣。」

阿哲說：「先設一個 SAVEPOINT，名字叫 before_syntax，再故意少寫括號試試看。」

```
SAVEPOINT before_syntax;
```

```
SAVEPOINT
```

```
CREATE INDEX purchase_bad_idx ON purchase (qty * 2);
```

```
ERROR:  syntax error at or near "*"
LINE 1: CREATE INDEX purchase_bad_idx ON purchase (qty * 2);
                                                       ^
```

老周說：「出現 ERROR，寫著 syntax error at or near，後面指出是乘號。下一行把那一句列出來，再用一個記號指在乘號的位置。」

淑芬說：「提示也從 island_light=*> 變成 island_light=!>，表示交易裡剛剛有錯誤。」

阿哲說：「對。運算子寫成運算式索引時，外面要多一層括號，少了就會出現語法錯誤。回到 SAVEPOINT before_syntax，就可以繼續在交易裡做事。」

```
ROLLBACK TO SAVEPOINT before_syntax;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=*> 了。」

阿哲說：「好。退回整個交易。」

```
ROLLBACK;
```

```
ROLLBACK
```

淑芬說：「提示回到 island_light=>，交易結束了。」

阿哲說：「看看資料表。」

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

老周說：「只有 purchase 和 vendor 兩張。」

阿哲說：「看看 purchase 的資料。」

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

淑芬說：「還是五筆，咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

阿哲說：「看看 vendor。」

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

老周說：「三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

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

淑芬說：「Indexes 只剩 purchase_qty_idx 和 purchase_supplier_idx，三個運算式索引都退回了。」

阿哲說：「看看索引清單。」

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

阿哲說：「看看函式。」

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

老周說：「看看自己建立的型別。」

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

老周說：「索引是 purchase_qty_idx、purchase_supplier_idx、vendor_pkey，檢視是 purchase_with_city 和 vendor_purchase_count。沒有實體化檢視，沒有序號，沒有自己建立的函式，沒有觸發器，沒有 domain，也沒有自己建立的型別，schema 只有 public。」

淑芬說：「purchase 和 vendor 都沒有被改到。」

阿哲說：「好。今天看到 CREATE INDEX 的括號裡寫運算式，就能建立運算式索引，替算出來的值建索引。運算子的寫法，例如 (qty * 2) 和 (item || supplier)，外面要多一層括號；函式的寫法，例如 lower(item)，不必多加括號。查看 purchase 的結構和 pg_indexes 的 indexdef，都看得到索引裡的運算式，原本的索引也會一起留著。我們的品項都是中文，lower(item) 算出來和原本一樣。在這張只有五筆的表上，三次 EXPLAIN 看到的計畫都是 Seq Scan，沒有用到索引，我們就照實際的計畫記下來。直接查 qty 的條件，和索引裡 qty 乘以 2 的運算式不一樣。少寫括號時會出現 syntax error，提示會變成 island_light=!>，用 ROLLBACK TO SAVEPOINT 可以回到先前設好的位置。」

下面是實際在終端機跑過的畫面。

![第六十九篇終端機畫面：用運算式索引替算出來的值建索引](/images/posts/pg-53-expression-index/terminal.png)
