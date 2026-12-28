---
title: "用預備語句重複執行同一句查詢"
date: 2026-12-29T03:21:22+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "預備語句", "PREPARE"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用游標逐筆讀取查詢結果，這一篇用預備語句重複執行同一句查詢。阿哲用 PREPARE 預備 purchase_by_supplier，依供應商查 purchase，參數的寫法留在終端機畫面裡。EXECUTE 帶入山嵐茶行得到咖啡豆和茶包，帶入青山紙品得到攪拌棒、糖包和紙杯。pg_prepared_statements 列出名稱和參數型別。再預備有兩個參數的 purchase_by_supplier_item，分別查到青山紙品的紙杯和山嵐茶行的茶包。DEALLOCATE 釋放 purchase_by_supplier 之後，再執行它出現預備語句不存在的錯誤。釋放剩下的預備語句後，pg_prepared_statements 是 0 rows，離開後新的連線查到筆數 0，purchase 和 vendor 沒有改變。"
---

上一篇：[用游標逐筆讀取查詢結果](/posts/pg-78-cursor/)

# 用預備語句重複執行同一句查詢

淑芬說：「上一篇用游標逐筆讀取查詢結果。我在想，如果同一句查詢要換不同的供應商再查一次，每次都重寫整句，有點麻煩。」

阿哲說：「可以用預備語句。先用 PREPARE 把一句查詢準備好，條件的位置先留成參數。之後用 EXECUTE 帶入不同的值，重複執行同一句。不用了，再用 DEALLOCATE 釋放。」

老周說：「這和上一篇的游標有什麼不同。」

阿哲說：「游標是把一份查詢結果留著，一段一段往下讀。預備語句是把一句查詢留著，每次帶入不同的值再執行，每次得到的是那一次的結果。」

淑芬說：「參數在畫面上怎麼寫。」

阿哲說：「PostgreSQL 的參數寫成錢字號加數字，第一個參數是錢字號加 1，第二個參數是錢字號加 2。預備語句本身的寫法在下面的終端機畫面裡看得到，正文用文字說明參數。」

老周說：「今天會改 purchase 和 vendor 嗎。」

阿哲說：「不會。只讀這兩張表，不寫入，也不建立示範資料表。預備語句不需要交易，今天不開交易。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

阿哲說：「先看一下目前所在的目錄。這裡是示範用的採購目錄。今天用平常的 box 身分連進 island_light。」

```
psql -d island_light
```

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

老周說：「提示是 island_light=>，最後是大於號。」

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

淑芬說：「五筆。照品項排序，依序是咖啡豆 12、攪拌棒 80、糖包 30、紙杯 40、茶包 28。」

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

老周說：「三家。山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

阿哲說：「先預備第一句。名稱是 purchase_by_supplier，括號裡寫 text，表示這一句有一個文字參數。AS 後面是查詢 purchase 的品項、數量和供應商，條件是供應商等於那個參數，再照品項排序。這一句分成兩行輸入，第二行前面的提示是 island_light->，表示這一句還沒結束。參數在畫面上寫成錢字號加數字 1，這兩行的樣子在下面的終端機畫面裡。」

```
PREPARE
```

淑芬說：「顯示 PREPARE，表示這一句已經預備好了。還沒有列出資料。」

阿哲說：「對。PREPARE 只是把查詢準備好。要看到結果，再用 EXECUTE 帶入值。」

```
EXECUTE purchase_by_supplier('山嵐茶行');
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
(2 rows)
```

老周說：「兩筆，咖啡豆 12 和茶包 28。供應商都是山嵐茶行。」

```
EXECUTE purchase_by_supplier('青山紙品');
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 糖包   |  30 | 青山紙品
 紙杯   |  40 | 青山紙品
(3 rows)
```

淑芬說：「三筆，攪拌棒 80、糖包 30、紙杯 40。供應商都是青山紙品。」

阿哲說：「同一句預備語句，換一個值再執行，就得到另一家供應商的進貨。不用重新寫查詢。」

```
SELECT name, parameter_types, from_sql FROM pg_prepared_statements ORDER BY name;
```

```
         name         | parameter_types | from_sql 
----------------------+-----------------+----------
 purchase_by_supplier | {text}          | t
(1 row)
```

老周說：「一筆，名稱是 purchase_by_supplier，參數型別是 {text}，from_sql 是 t。」

阿哲說：「這裡只選名稱、參數型別和 from_sql，沒有選 statement 欄位，因為 statement 欄位會把參數的錢字號一起列出來。from_sql 是 t，表示這一句是用 SQL 的 PREPARE 預備的。再預備第二句，名稱是 purchase_by_supplier_item，括號裡寫 text, text，表示有兩個文字參數。條件是供應商等於第一個參數，而且品項等於第二個參數。這一句分成三行輸入，後面兩行前面的提示都是 island_light->。兩個參數在畫面上分別寫成錢字號加數字 1 和錢字號加數字 2，這三行的樣子也在終端機畫面裡。」

```
PREPARE
```

```
EXECUTE purchase_by_supplier_item('青山紙品', '紙杯');
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  40 | 青山紙品
(1 row)
```

淑芬說：「一筆，紙杯 40，供應商是青山紙品。」

```
EXECUTE purchase_by_supplier_item('山嵐茶行', '茶包');
```

```
 item | qty | supplier 
------+-----+----------
 茶包 |  28 | 山嵐茶行
(1 row)
```

老周說：「一筆，茶包 28，供應商是山嵐茶行。兩個條件都對上，才會列出來。」

```
SELECT name, parameter_types, from_sql FROM pg_prepared_statements ORDER BY name;
```

```
           name            | parameter_types | from_sql 
---------------------------+-----------------+----------
 purchase_by_supplier      | {text}          | t
 purchase_by_supplier_item | {text,text}     | t
(2 rows)
```

淑芬說：「兩筆。purchase_by_supplier 的參數型別是 {text}，purchase_by_supplier_item 的參數型別是 {text,text}。兩句的 from_sql 都是 t。」

```
DEALLOCATE purchase_by_supplier;
```

```
DEALLOCATE
```

阿哲說：「用 DEALLOCATE 釋放 purchase_by_supplier。顯示 DEALLOCATE。」

```
SELECT name, parameter_types, from_sql FROM pg_prepared_statements ORDER BY name;
```

```
           name            | parameter_types | from_sql 
---------------------------+-----------------+----------
 purchase_by_supplier_item | {text,text}     | t
(1 row)
```

老周說：「只剩一筆，purchase_by_supplier_item。purchase_by_supplier 已經不在清單裡了。」

```
EXECUTE purchase_by_supplier('山嵐茶行');
```

```
ERROR:  prepared statement "purchase_by_supplier" does not exist
```

淑芬說：「失敗了。錯誤寫著 prepared statement "purchase_by_supplier" does not exist，意思是這個預備語句不存在。剛才已經釋放它了。」

阿哲說：「這個錯誤不在交易裡，提示還是 island_light=>，所以不用儲存點，也不用 ROLLBACK，後面的指令可以繼續。」

```
DEALLOCATE purchase_by_supplier_item;
```

```
DEALLOCATE
```

阿哲說：「再釋放剩下的 purchase_by_supplier_item。顯示 DEALLOCATE。」

```
SELECT name FROM pg_prepared_statements;
```

```
 name 
------
(0 rows)
```

老周說：「0 rows，只有欄位名稱 name，沒有資料列。這個連線裡已經沒有預備語句了。」

阿哲說：「預備語句屬於目前這個連線。離開之前先釋放乾淨，再用反斜線 dt 看資料表。」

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

淑芬說：「只剩 purchase 和 vendor。」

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

老周說：「進貨仍是五筆，順序和內容都和開始時一樣。」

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

淑芬說：「供應商仍是三家。」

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

阿哲說：「purchase 的欄位沒有變，索引仍是 purchase_qty_idx 和 purchase_supplier_idx，外鍵仍指向 vendor。」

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

淑芬說：「擴充仍只有 plpgsql。」

```
psql -d island_light -c "SELECT count(*) AS prepared_count FROM pg_prepared_statements;"
```

```
 prepared_count 
----------------
              0
(1 row)
```

阿哲說：「離開 psql 之後，再開一個新的 psql，只查預備語句的筆數。結果是 0，新的連線裡也沒有預備語句。」

老周說：「今天看到用預備語句重複執行同一句查詢。PREPARE 預備 purchase_by_supplier，有一個文字參數。EXECUTE 帶入山嵐茶行，得到咖啡豆和茶包；帶入青山紙品，得到攪拌棒、糖包和紙杯。pg_prepared_statements 列出 purchase_by_supplier，參數型別是 {text}。再預備有兩個文字參數的 purchase_by_supplier_item，分別查到青山紙品的紙杯和山嵐茶行的茶包，這時清單裡有兩句。DEALLOCATE 釋放 purchase_by_supplier 之後，清單只剩 purchase_by_supplier_item，再執行 purchase_by_supplier，錯誤寫著預備語句不存在。釋放剩下的一句之後，pg_prepared_statements 是 0 rows。離開之後新的連線查到預備語句筆數 0，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。預備語句裡參數的寫法，可以在這個畫面裡看到。

![第九十五篇終端機畫面：用預備語句重複執行同一句查詢](/images/posts/pg-79-prepared/terminal.png)
