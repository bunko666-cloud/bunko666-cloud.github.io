---
title: "用正規表示式比對文字"
date: 2026-12-29T00:47:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "正規表示式", "regexp_replace"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用觸發器在寫入時自動做事，這一篇用正規表示式比對文字。阿哲用 ~ 和結尾符號找出以包結尾的品名，用 ^ 和方括號找出開頭是山或青的供應商，用 !~ 找出沒有包的品名，再用一段英文字示範 ~* 不分大小寫。接著用 regexp_like 把每一列比對的結果列成 t 或 f，用 regexp_replace 換掉一段文字，用 substring 搭配正規表示式和 regexp_substr 取出符合的一段，用 regexp_split_to_table 把一段文字拆成幾列。全部都是查詢，沒有改資料，最後進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用觸發器在寫入時自動做事](/posts/pg-45-trigger/)

# 用正規表示式比對文字

淑芬說：「第二十一篇用 LIKE 找出品名結尾是包的，第三十四篇用 substring 照位置取出一段名字。如果我想照比較複雜的樣子找，例如開頭是山或是青的供應商，或者把符合的那一段換掉、取出來，要怎麼做。」

阿哲說：「可以用正規表示式。正規表示式是用一些特別的符號寫出文字的樣子，例如 ^ 表示開頭，方括號表示其中任何一個字，直線表示或者。PostgreSQL 用 ~ 比對正規表示式，另外還有幾個函式可以換掉、取出、拆開文字。」

老周說：「帳務這邊常常要把一段文字拆開，或者把名字後面的字去掉再對帳。如果查詢的時候就能做，就不用先另外整理一份。」

阿哲說：「對，這些都只是查詢，不會改到表裡的資料。今天一樣一樣來看。先看一下目前所在的目錄，再進入 island_light。」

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

淑芬說：「五筆，咖啡豆、攪拌棒、糖包、紙杯、茶包。」

阿哲說：「先找出以包結尾的品名。正規表示式裡，包後面加上 \Z，表示包要在文字的最後面。」

```
SELECT item, qty, supplier FROM purchase WHERE item ~ '包\Z' ORDER BY item;
```

```
 item | qty | supplier 
------+-----+----------
 糖包 |  30 | 青山紙品
 茶包 |  28 | 山嵐茶行
(2 rows)
```

老周說：「出來的是糖包和茶包，和當時用 LIKE 找出來的一樣。」

阿哲說：「結果一樣，寫法不一樣。LIKE 用 % 表示任何一段文字，正規表示式用的符號比較多，可以寫出更多樣子。接下來就看 LIKE 不好寫的。」

淑芬說：「例如開頭是山或是青的供應商。」

```
SELECT name, city FROM vendor WHERE name ~ '^[山青]' ORDER BY name;
```

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 青山紙品 | 台北
(2 rows)
```

老周說：「山嵐茶行和青山紙品出來了，港口杯行沒有出來。」

阿哲說：「對。^ 表示文字的開頭，[山青] 表示山或青其中一個字。所以這一句是找開頭是山或青的名字。直線也可以表示或者，寫成 ^(山|青) 意思相同。」

淑芬說：「那反過來，找出沒有包的品名呢。」

```
SELECT item, qty, supplier FROM purchase WHERE item !~ '包' ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

老周說：「!~ 出來的是咖啡豆、攪拌棒、紙杯，三筆。」

阿哲說：「~ 是符合，!~ 是不符合。前面用 ~ 找到有包的糖包和茶包，這裡用 !~ 找到沒有包的另外三筆。」

淑芬說：「英文有大小寫，正規表示式會分嗎。」

阿哲說：「~ 會分大小寫，~* 不分大小寫。我們的品名和供應商都是中文，沒有大小寫，所以用一段英文字 Tea-Bag 來示範。」

```
SELECT 'Tea-Bag' AS label, 'Tea-Bag' ~ 'tea' AS case_sensitive, 'Tea-Bag' ~* 'tea' AS case_insensitive;
```

```
  label  | case_sensitive | case_insensitive 
---------+----------------+------------------
 Tea-Bag | f              | t
(1 row)
```

老周說：「Tea-Bag 裡的 T 是大寫，用小寫的 tea 去比，~ 是 f，~* 是 t。」

阿哲說：「對，f 表示不符合，t 表示符合。~* 不分大小寫，所以小寫的 tea 也能對上大寫開頭的 Tea。」

淑芬說：「剛才都是用 WHERE 挑出符合的列。如果想每一列都列出來，旁邊寫符合或不符合呢。」

```
SELECT item, qty, regexp_like(item, '包') AS has_bao FROM purchase ORDER BY item;
```

```
  item  | qty | has_bao 
--------+-----+---------
 咖啡豆 |  12 | f
 攪拌棒 |  80 | f
 糖包   |  30 | t
 紙杯   |  40 | f
 茶包   |  28 | t
(5 rows)
```

老周說：「五筆都在，has_bao 這一欄糖包和茶包是 t，其他三筆是 f。」

阿哲說：「regexp_like 回傳的是符合或不符合，放在 SELECT 裡，就可以在每一列旁邊看到結果。」

淑芬說：「接下來是換掉一段文字。」

阿哲說：「用 regexp_replace。把品名裡的包換成包(袋裝)，看看結果。」

```
SELECT item, regexp_replace(item, '包', '包(袋裝)') AS replaced FROM purchase ORDER BY item;
```

```
  item  |  replaced  
--------+------------
 咖啡豆 | 咖啡豆
 攪拌棒 | 攪拌棒
 糖包   | 糖包(袋裝)
 紙杯   | 紙杯
 茶包   | 茶包(袋裝)
(5 rows)
```

老周說：「糖包變成糖包(袋裝)，茶包變成茶包(袋裝)，其他三筆沒有變。」

阿哲說：「對，沒有符合的就保持原樣。這只是查詢結果裡的樣子，purchase 裡的品名沒有改。」

淑芬說：「供應商名字後面的行或品，也可以去掉嗎。」

```
SELECT name, city, regexp_replace(name, '(行|品)', '') AS short_name FROM vendor ORDER BY name;
```

```
   name   | city | short_name 
----------+------+------------
 山嵐茶行 | 台中 | 山嵐茶
 港口杯行 | 基隆 | 港口杯
 青山紙品 | 台北 | 青山紙
(3 rows)
```

老周說：「山嵐茶行變成山嵐茶，港口杯行變成港口杯，青山紙品變成青山紙。」

阿哲說：「(行|品) 表示行或品，換成空字串，就是去掉。括號把這一段包起來，直線在括號裡表示或者。」

淑芬說：「如果不是換掉，而是把符合的那一段取出來呢。」

```
SELECT item, substring(item FROM '.包') AS from_substring, regexp_substr(item, '.包') AS from_regexp_substr FROM purchase ORDER BY item;
```

```
  item  | from_substring | from_regexp_substr 
--------+----------------+--------------------
 咖啡豆 |                | 
 攪拌棒 |                | 
 糖包   | 糖包           | 糖包
 紙杯   |                | 
 茶包   | 茶包           | 茶包
(5 rows)
```

老周說：「兩欄的結果一樣，糖包取出糖包，茶包取出茶包，其他三筆是空白。」

阿哲說：「.包 表示任何一個字後面跟著包。substring 第三十四篇用過，當時 FROM 後面寫的是位置，這裡 FROM 後面寫的是正規表示式，就會取出符合的那一段。regexp_substr 也是取出符合的那一段，兩種寫法在這裡結果相同。沒有符合的時候，結果是空白，也就是 NULL。」

淑芬說：「還有拆開文字。」

阿哲說：「用 regexp_split_to_table。先把用逗號隔開的咖啡豆,糖包,茶包拆開。」

```
SELECT regexp_split_to_table('咖啡豆,糖包,茶包', ',') AS part;
```

```
  part  
--------
 咖啡豆
 糖包
 茶包
(3 rows)
```

老周說：「拆成三列，咖啡豆、糖包、茶包。」

阿哲說：「第二個參數是分隔的樣子，這裡是逗號。再試一次用空白隔開的。」

```
SELECT regexp_split_to_table('山嵐茶行 台中', ' ') AS part;
```

```
   part   
----------
 山嵐茶行
 台中
(2 rows)
```

淑芬說：「山嵐茶行 台中拆成兩列，山嵐茶行和台中。」

阿哲說：「對，分隔的樣子也可以是空白。拆出來的每一段各佔一列。」

老周說：「這些查詢有沒有改到資料。」

阿哲說：「最後確認一下。」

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
\dm
```

```
Did not find any materialized views.
```

```
\ds
```

```
Did not find any sequences.
```

```
\df
```

```
                       List of functions
 Schema | Name | Result data type | Argument data types | Type 
--------+------+------------------+---------------------+------
(0 rows)
```

```
SELECT event_object_table, trigger_name FROM information_schema.triggers;
```

```
 event_object_table | trigger_name 
--------------------+--------------
(0 rows)
```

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

老周說：「進貨還是五筆，咖啡豆是 12，供應商還是三家。索引和檢視都和原來一樣，沒有實體化檢視，也沒有序號。沒有自己建立的函式，也沒有觸發器。schema 只有 public，資料表只有 purchase 和 vendor。」

淑芬說：「以後要照樣子找文字、換掉一段、取出一段或拆開一段，就可以用正規表示式。」

阿哲說：「好。今天看到 ~ 是符合，!~ 是不符合，~* 不分大小寫。^ 表示開頭，\Z 表示結尾，方括號表示其中一個字，直線表示或者。換掉用 regexp_replace，取出用 substring 或 regexp_substr，拆開用 regexp_split_to_table。」

下面是實際在終端機跑過的畫面。

![第六十二篇終端機畫面：用正規表示式比對文字](/images/posts/pg-46-regex/terminal.png)
