---
title: "用資料表空間把資料放到指定目錄"
date: 2026-12-29T05:48:07+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "資料表空間", "TABLESPACE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用事件觸發器在 DDL 發生時做事，這一篇用資料表空間把資料放到指定目錄。先準備一個空目錄 tablespace-120，擁有者改成 postgres，權限是 700。用超級使用者連進 island_light，反斜線 db 原本只列出 pg_default 和 pg_global。建立資料表空間 ts120_demo 指向這個目錄後，反斜線 db 多了 ts120_demo 和它的位置。在 ts120_demo 建立示範資料表 cup_space_demo，寫入紙杯、杯蓋、杯套三筆，用反斜線 d 加號看到 Tablespace 是 ts120_demo，再用 pg_tablespace_location 查出目錄。接著在 ts120_demo 建立索引 cup_space_demo_name_idx，反斜線 d 加號也標出索引的 tablespace。最後刪掉示範資料表和資料表空間，反斜線 db 回到原本兩個，purchase 和 vendor 沒有改變。"
---

上一篇：[用事件觸發器在 DDL 發生時做事](/posts/pg-103-event-trigger/)

# 用資料表空間把資料放到指定目錄

淑芬說：「資料庫的資料平常都放在同一個地方。如果有一批資料想放到另一個目錄，例如另一顆磁碟，PostgreSQL 做得到嗎。」

阿哲說：「做得到。PostgreSQL 用資料表空間，也就是 tablespace，替一個目錄取一個名字。建立資料表或索引的時候指定這個名字，資料就會放到那個目錄。」

老周說：「那原本的資料會被搬走嗎。」

阿哲說：「不會。沒有指定資料表空間的資料表，仍然放在預設的資料表空間。今天只建立示範用的資料表空間和示範資料表，最後都會刪掉，purchase 和 vendor 不動。」

淑芬說：「建立資料表空間需要什麼準備。」

阿哲說：「通常需要超級使用者，而且指定的目錄要先存在、是空的，擁有者要是執行 PostgreSQL 的作業系統使用者 postgres。我先在示範目錄底下準備了 tablespace-120，沒有用系統的資料目錄。」

```
pwd
```

老周說：「先看一下所在的目錄。」

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

淑芬說：「還是示範用的採購目錄。」

```
ls -ld ../../../tablespace-120
```

阿哲說：「從這裡往上三層就是示範目錄，看看準備好的 tablespace-120。」

```
drwx------ 2 postgres postgres 4096 Dec 29 05:46 ../../../tablespace-120
```

老周說：「目錄在，權限是 drwx------，擁有者和群組都是 postgres。」

```
sudo -u postgres psql -d island_light
```

淑芬說：「接著連進資料庫。」

阿哲說：「用超級使用者的身分連進 island_light。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「連上了，是 PostgreSQL 19.0。」

```
\db
```

淑芬說：「提示最後是井字號，表示現在是超級使用者。」

阿哲說：「用反斜線 db 列出目前的資料表空間。」

```
       List of tablespaces
    Name    |  Owner   | Location 
------------+----------+----------
 pg_default | postgres | 
 pg_global  | postgres | 
(2 rows)
```

老周說：「只有兩個，pg_default 和 pg_global，擁有者都是 postgres，Location 是空的。」

```
CREATE TABLESPACE ts120_demo LOCATION '/workspace/2026/12/28/第二次工作目錄/示範/tablespace-120';
```

淑芬說：「Location 是空的，表示它們在哪裡。」

阿哲說：「這兩個是 PostgreSQL 內建的，放在資料庫叢集自己的資料目錄裡，所以不另外列出位置。現在建立 ts120_demo，LOCATION 指向剛才那個目錄。」

```
CREATE TABLESPACE
```

老周說：「回覆 CREATE TABLESPACE。」

```
\db
```

淑芬說：「再列一次資料表空間。」

```
                               List of tablespaces
    Name    |  Owner   |                         Location                         
------------+----------+----------------------------------------------------------
 pg_default | postgres | 
 pg_global  | postgres | 
 ts120_demo | postgres | /workspace/2026/12/28/第二次工作目錄/示範/tablespace-120
(3 rows)
```

阿哲說：「多了 ts120_demo，擁有者是 postgres，Location 是示範目錄底下的 tablespace-120。」

```
CREATE TABLE cup_space_demo (cup_id integer, cup_name text) TABLESPACE ts120_demo;
```

老周說：「接著建立一張示範資料表，指定放在這個資料表空間。」

```
CREATE TABLE
```

淑芬說：「回覆 CREATE TABLE。句子最後的 TABLESPACE ts120_demo，就是指定存放位置。」

```
INSERT INTO cup_space_demo VALUES (1, '紙杯'), (2, '杯蓋'), (3, '杯套');
```

阿哲說：「寫入三筆，紙杯、杯蓋和杯套。」

```
INSERT 0 3
```

老周說：「回覆 INSERT 0 3，寫入了三筆。」

```
SELECT cup_id, cup_name FROM cup_space_demo ORDER BY cup_id;
```

淑芬說：「查出來看看。」

```
 cup_id | cup_name 
--------+----------
      1 | 紙杯
      2 | 杯蓋
      3 | 杯套
(3 rows)
```

阿哲說：「三筆都在，1 是紙杯，2 是杯蓋，3 是杯套。」

```
\d+ cup_space_demo
```

老周說：「資料看得到了，怎麼知道它放在哪個資料表空間。」

阿哲說：「用反斜線 d 加號看 cup_space_demo 的詳細資料。」

```
                                       Table "public.cup_space_demo"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 cup_id   | integer |           |          |         | plain    |             |              | 
 cup_name | text    |           |          |         | extended |             |              | 
Tablespace: "ts120_demo"
Access method: heap
```

淑芬說：「欄位下面多了一行 Tablespace，內容是 ts120_demo，最後一行是 Access method: heap。」

```
SELECT spcname, pg_tablespace_location(oid) AS location FROM pg_tablespace ORDER BY spcname;
```

老周說：「也可以反過來，從資料表空間查出它的目錄嗎。」

阿哲說：「可以。從 pg_tablespace 讀出名稱，再用 pg_tablespace_location 查出每個資料表空間的目錄。」

```
  spcname   |                         location                         
------------+----------------------------------------------------------
 pg_default | 
 pg_global  | 
 ts120_demo | /workspace/2026/12/28/第二次工作目錄/示範/tablespace-120
(3 rows)
```

淑芬說：「ts120_demo 的 location 是示範目錄底下的 tablespace-120，pg_default 和 pg_global 的 location 是空的。」

```
CREATE INDEX cup_space_demo_name_idx ON cup_space_demo (cup_name) TABLESPACE ts120_demo;
```

阿哲說：「索引也可以指定資料表空間。在 cup_space_demo 的 cup_name 上建立 cup_space_demo_name_idx，放在 ts120_demo。」

```
CREATE INDEX
```

老周說：「回覆 CREATE INDEX。」

```
\d+ cup_space_demo
```

淑芬說：「再看一次 cup_space_demo 的詳細資料。」

```
                                       Table "public.cup_space_demo"
  Column  |  Type   | Collation | Nullable | Default | Storage  | Compression | Stats target | Description 
----------+---------+-----------+----------+---------+----------+-------------+--------------+-------------
 cup_id   | integer |           |          |         | plain    |             |              | 
 cup_name | text    |           |          |         | extended |             |              | 
Indexes:
    "cup_space_demo_name_idx" btree (cup_name), tablespace "ts120_demo"
Tablespace: "ts120_demo"
Access method: heap
```

阿哲說：「多了 Indexes 一段，cup_space_demo_name_idx 是 btree (cup_name)，後面寫著 tablespace ts120_demo。資料表本身的 Tablespace 仍然是 ts120_demo。」

```
DROP TABLE cup_space_demo;
```

老周說：「示範結束了，先刪掉示範資料表。」

```
DROP TABLE
```

淑芬說：「回覆 DROP TABLE。索引屬於這張資料表，會一起刪掉。」

```
DROP TABLESPACE ts120_demo;
```

阿哲說：「再刪掉資料表空間 ts120_demo。」

```
DROP TABLESPACE
```

老周說：「回覆 DROP TABLESPACE。」

```
\db
```

淑芬說：「再列一次資料表空間。」

```
       List of tablespaces
    Name    |  Owner   | Location 
------------+----------+----------
 pg_default | postgres | 
 pg_global  | postgres | 
(2 rows)
```

阿哲說：「回到原本的兩個，pg_default 和 pg_global，沒有 ts120_demo 了。」

```
\dt
```

老周說：「看看剩下的資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

淑芬說：「只剩 purchase 和 vendor。」

```
\di
```

阿哲說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

老周說：「是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

淑芬說：「檢視呢。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

阿哲說：「還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

老周說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

淑芬說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

阿哲說：「看一下進貨。」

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

老周說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

淑芬說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

阿哲說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

```
ls -ld ../../../tablespace-120
```

老周說：「離開 psql 之後，再看一次那個目錄。」

```
drwx------ 2 postgres postgres 4096 Dec 29 05:47 ../../../tablespace-120
```

淑芬說：「目錄還在，擁有者仍然是 postgres。資料表空間刪掉了，空目錄留了下來，等一下再把它移除。」

阿哲說：「資料表空間只是替目錄取一個名字。建立資料表或索引時加上 TABLESPACE，就能決定資料放在哪個目錄，查詢的寫法不用改變。」

老周說：「今天準備了 tablespace-120，建立 ts120_demo，把 cup_space_demo 和它的索引放進去，用反斜線 d 加號和 pg_tablespace_location 確認位置。最後示範資料表和資料表空間都刪掉了，purchase 和 vendor 沒有改變。」

淑芬說：「以後如果有資料想放到另一個目錄，我就知道可以用資料表空間來指定。」

下面是實際在終端機跑過的畫面。

![第一百二十篇終端機畫面：用資料表空間把資料放到指定目錄](/images/posts/pg-104-tablespace/terminal.png)
