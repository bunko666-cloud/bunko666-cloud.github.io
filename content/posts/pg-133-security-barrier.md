---
title: "用 security_barrier 讓檢視先套用自己的條件"
date: 2026-12-29T07:25:08+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "檢視", "security_barrier"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用 INSTEAD OF 觸發器寫入合併兩張表的檢視，這一篇比較一般檢視和 security_barrier 檢視的執行計畫，看看使用者自訂函式和內建比較條件分別在哪一步執行。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[用 INSTEAD OF 觸發器寫入合併兩張表的檢視](/posts/pg-132-instead-of-trigger/)

# 用 security_barrier 讓檢視先套用自己的條件

淑芬說：「如果做一個只顯示公開品項的檢視，查詢的人加上其他條件時，會先套用檢視自己的條件嗎。」

阿哲說：「一般檢視不一定。PostgreSQL 為了加快查詢，可能先執行查詢者加上的條件。建立檢視時加上 security_barrier，就會先套用檢視的條件，再執行這些可能透露資料的條件。」

老周說：「那我們用執行計畫來比較。」

```
pwd
```

淑芬說：「先看一下所在的目錄。」

```
/workspace/2026/12/29/第一次工作目錄/示範/home/island/採購
```

阿哲說：「還是今天工作目錄裡的採購目錄。」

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

阿哲說：「開始一個交易，等一下全部退回。」

```
BEGIN
```

```
CREATE TABLE barrier_demo (id integer, item text, qty integer, visible boolean);
```

老周說：「建立示範表 barrier_demo，用 visible 記錄品項是否公開。」

```
CREATE TABLE
```

```
INSERT INTO barrier_demo VALUES
 (1,'咖啡豆',12,true),(2,'茶包',28,true),
 (3,'糖包',60,false),(4,'紙杯',40,true),(5,'攪拌棒',80,false);
```

淑芬說：「放入五個品項，其中糖包和攪拌棒不公開。」

```
INSERT 0 5
```

阿哲說：「回覆 INSERT 0 5。」

```
ANALYZE barrier_demo;
```

老周說：「收集這張示範表的統計資料。」

```
ANALYZE
```

```
CREATE FUNCTION check_qty_demo(q integer) RETURNS boolean
LANGUAGE plpgsql IMMUTABLE COST 0.0001
AS 'BEGIN RETURN q > 20; END;';
```

淑芬說：「建立自訂函式 check_qty_demo，判斷數量是否大於 20。COST 設得很低，讓規劃器認為它很省成本。」

```
CREATE FUNCTION
```

```
CREATE VIEW plain_item_demo AS
SELECT id, item, qty FROM barrier_demo WHERE visible;
```

阿哲說：「建立一般檢視，只顯示公開的品項。」

```
CREATE VIEW
```

```
CREATE VIEW barrier_item_demo WITH (security_barrier = true) AS
SELECT id, item, qty FROM barrier_demo WHERE visible;
```

老周說：「建立相同條件的另一個檢視，加上 security_barrier。」

```
CREATE VIEW
```

```
SELECT relname, reloptions FROM pg_class
WHERE relnamespace = 'public'::regnamespace
 AND relname IN ('plain_item_demo','barrier_item_demo')
ORDER BY relname;
```

淑芬說：「看看兩個檢視的設定。」

```
      relname      |       reloptions        
-------------------+-------------------------
 barrier_item_demo | {security_barrier=true}
 plain_item_demo   | 
(2 rows)
```

阿哲說：「barrier_item_demo 是 security_barrier=true，plain_item_demo 沒有設定。」

```
SELECT proname, proleakproof FROM pg_proc
WHERE pronamespace = 'public'::regnamespace
 AND proname = 'check_qty_demo';
```

老周說：「看看這個自訂函式有沒有被標記為 LEAKPROOF。」

```
    proname     | proleakproof 
----------------+--------------
 check_qty_demo | f
(1 row)
```

淑芬說：「proleakproof 是 f。自訂函式預設不會被標記為 LEAKPROOF，也就是不能保證它不會透過錯誤或其他方式透露收到的資料。」

```
EXPLAIN (COSTS OFF)
SELECT * FROM plain_item_demo WHERE check_qty_demo(qty);
```

阿哲說：「看一般檢視搭配這個函式的執行計畫。」

```
                 QUERY PLAN                  
---------------------------------------------
 Seq Scan on barrier_demo
   Filter: (visible AND check_qty_demo(qty))
(2 rows)
```

老周說：「visible 和 check_qty_demo(qty) 放在同一個 Filter 裡。規劃器可以把兩個條件合在一起，自訂函式可能先於檢視條件執行。」

```
EXPLAIN (COSTS OFF)
SELECT * FROM barrier_item_demo WHERE check_qty_demo(qty);
```

淑芬說：「再看 security_barrier 檢視。」

```
                   QUERY PLAN                    
-------------------------------------------------
 Subquery Scan on barrier_item_demo
   Filter: check_qty_demo(barrier_item_demo.qty)
   ->  Seq Scan on barrier_demo
         Filter: visible
(4 rows)
```

阿哲說：「這裡分成兩層。下面先讀取 barrier_demo，只用 visible 篩選；上面的 Subquery Scan 再執行 check_qty_demo。」

```
SELECT * FROM barrier_item_demo WHERE check_qty_demo(qty) ORDER BY id;
```

老周說：「實際查詢這個檢視。」

```
 id | item | qty 
----+------+-----
  2 | 茶包 |  28
  4 | 紙杯 |  40
(2 rows)
```

淑芬說：「只有茶包 28 和紙杯 40。糖包和攪拌棒雖然數量也大於 20，但不在這個檢視裡。」

```
EXPLAIN (COSTS OFF)
SELECT * FROM barrier_item_demo WHERE qty > 20;
```

阿哲說：「把自訂函式換成直接比較 qty > 20。」

```
             QUERY PLAN             
------------------------------------
 Seq Scan on barrier_demo
   Filter: (visible AND (qty > 20))
(2 rows)
```

老周說：「兩個條件又放在同一個 Filter 裡。整數的內建比較是 LEAKPROOF，所以 security_barrier 檢視仍允許規劃器把它和檢視條件合併。」

```
ALTER VIEW barrier_item_demo SET (security_barrier = false);
```

淑芬說：「關閉這個檢視的 security_barrier。」

```
ALTER VIEW
```

```
EXPLAIN (COSTS OFF)
SELECT * FROM barrier_item_demo WHERE check_qty_demo(qty);
```

阿哲說：「再用自訂函式看一次執行計畫。」

```
                 QUERY PLAN                  
---------------------------------------------
 Seq Scan on barrier_demo
   Filter: (visible AND check_qty_demo(qty))
(2 rows)
```

老周說：「現在和一開始的一般檢視相同，兩個條件合併在同一個 Filter 裡。」

```
ROLLBACK;
```

淑芬說：「示範結束，退回整個交易。」

```
ROLLBACK
```

阿哲說：「回覆 ROLLBACK。」

```
SELECT count(*) AS remaining FROM pg_class
WHERE relnamespace = 'public'::regnamespace
 AND relname IN ('barrier_demo','plain_item_demo','barrier_item_demo');
```

老周說：「確認示範資料表和兩個檢視。」

```
 remaining 
-----------
         0
(1 row)
```

淑芬說：「remaining 是 0，示範資料表和兩個檢視都已經不在了。」

```
\dt
```

阿哲說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

老周說：「只有 purchase 和 vendor。」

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

阿哲說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

老周說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

淑芬說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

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

阿哲說：「如果檢視是用來限制別人能看到哪些資料，可以考慮加上 security_barrier，也不要把原本資料表的讀取權限直接給對方。」

老周說：「這次開啟時，自訂函式在檢視篩選之後才執行；關閉後，兩個條件又合併在一起。」

淑芬說：「security_barrier 可能限制一些查詢最佳化，所以要依用途決定。今天的示範已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百四十九篇終端機畫面：用 security_barrier 讓檢視先套用自己的條件](/images/posts/pg-133-security-barrier/terminal.png)
