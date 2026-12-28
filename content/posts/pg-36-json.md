---
title: "把一筆資料寫成 JSON"
date: 2026-12-29T00:03:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "JSON", "jsonb"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇把多個值放進一個陣列，這一篇把一筆資料寫成 JSON。阿哲先看目前的進貨，再用 json 和 jsonb 直接寫出一段 JSON，比較兩者的差別。接著用 row_to_json 和 to_jsonb 把每一列進貨轉成 JSON，用 jsonb_build_object 自己挑要放進去的欄位。然後用箭頭取出其中一個欄位，比較一個箭頭和兩個箭頭的結果與型別，並把取出的數量轉回整數來計算。再用 jsonb_agg 把多筆 JSON 收成一個 JSON 陣列，加上 GROUP BY 讓每個供應商一列。最後用包含運算子檢查一段 JSON 有沒有包含另一段，也把它放進 WHERE，並確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[把多個值放進一個陣列](/posts/pg-35-array/)

# 把一筆資料寫成 JSON

淑芬拿著手機，對阿哲說：「剛才有個系統要我們把進貨資料交出去，對方說要 JSON 格式。我知道一列有品名、數量和供應商，可是不知道在資料庫裡要怎麼把它寫成 JSON。」

阿哲說：「JSON 是把一筆資料寫成一個物件，每個值前面都有一個名稱，例如品名是咖啡豆、數量是 12。PostgreSQL 可以直接把資料列轉成 JSON，也可以從 JSON 裡把某個欄位取出來。」

老周說：「這樣會不會要在資料表裡多加一個 JSON 欄位。」

阿哲說：「不會。今天的 JSON 都是在查詢裡算出來的，查完就結束，不改資料表，也不改資料。」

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

阿哲說：「五筆，和之前一樣。先自己寫一段 JSON 看看。JSON 物件用大括號包起來，名稱和值之間用冒號，每一組之間用逗號。名稱和文字值都用雙引號包住，數字不用。整段外面用單引號包住，後面加上兩個冒號和型別名稱，就是把它轉成那個型別。」

```
SELECT '{"item":"咖啡豆","qty":12}'::json;
```

```
            json            
----------------------------
 {"item":"咖啡豆","qty":12}
(1 row)
```

淑芬說：「結果和寫進去的一樣，順序也沒變。」

阿哲說：「PostgreSQL 有兩種 JSON 型別，json 和 jsonb。json 照原樣保存文字，jsonb 會先整理過再保存。同一段內容轉成 jsonb 看看。」

```
SELECT '{"item":"咖啡豆","qty":12}'::jsonb;
```

```
             jsonb             
-------------------------------
 {"qty": 12, "item": "咖啡豆"}
(1 row)
```

老周說：「內容一樣，可是 qty 跑到前面了，冒號後面也多了空格。」

阿哲說：「對，jsonb 不保留原本的順序和空白，所以顯示出來的樣子可能和寫進去的不同。好處是 jsonb 比較方便查詢和比對，後面用到的取出和包含，都是 jsonb 常用的做法。」

淑芬說：「那每一列進貨要怎麼變成 JSON。」

阿哲說：「用 row_to_json，把一整列交給它，欄位名稱就會變成 JSON 裡的名稱。這裡替 purchase 取一個別名 p，再把 p 交給 row_to_json。」

```
SELECT row_to_json(p) FROM purchase p ORDER BY item;
```

```
                   row_to_json                    
--------------------------------------------------
 {"item":"咖啡豆","qty":12,"supplier":"山嵐茶行"}
 {"item":"攪拌棒","qty":80,"supplier":"青山紙品"}
 {"item":"糖包","qty":30,"supplier":"青山紙品"}
 {"item":"紙杯","qty":40,"supplier":"青山紙品"}
 {"item":"茶包","qty":28,"supplier":"山嵐茶行"}
(5 rows)
```

淑芬說：「每一列都變成一個 JSON 物件，裡面有 item、qty 和 supplier。」

阿哲說：「如果要直接得到 jsonb，用 to_jsonb。」

```
SELECT to_jsonb(p) FROM purchase p ORDER BY item;
```

```
                       to_jsonb                        
-------------------------------------------------------
 {"qty": 12, "item": "咖啡豆", "supplier": "山嵐茶行"}
 {"qty": 80, "item": "攪拌棒", "supplier": "青山紙品"}
 {"qty": 30, "item": "糖包", "supplier": "青山紙品"}
 {"qty": 40, "item": "紙杯", "supplier": "青山紙品"}
 {"qty": 28, "item": "茶包", "supplier": "山嵐茶行"}
(5 rows)
```

老周說：「三個欄位都在，只是順序變成 qty、item、supplier。」

淑芬說：「如果對方只要品名和數量，不要供應商，可以嗎。」

阿哲說：「可以，用 jsonb_build_object。它的參數一對一對寫，前面是名稱，後面是值。名稱寫 'item'，值寫欄位 item，這樣就只放我們挑的欄位。」

```
SELECT item, jsonb_build_object('item', item, 'qty', qty) AS doc FROM purchase ORDER BY item;
```

```
  item  |              doc              
--------+-------------------------------
 咖啡豆 | {"qty": 12, "item": "咖啡豆"}
 攪拌棒 | {"qty": 80, "item": "攪拌棒"}
 糖包   | {"qty": 30, "item": "糖包"}
 紙杯   | {"qty": 40, "item": "紙杯"}
 茶包   | {"qty": 28, "item": "茶包"}
(5 rows)
```

淑芬說：「doc 裡只有 item 和 qty，旁邊還留著原本的 item 可以對照。」

老周說：「寫成 JSON 之後，如果只想看其中一個欄位，要怎麼拿出來。」

阿哲說：「在 jsonb 後面寫一個箭頭，再寫欄位名稱。一個箭頭取出來的還是 JSON，兩個箭頭取出來的是文字。兩個放在一起比較。」

```
SELECT to_jsonb(p) -> 'supplier' AS supplier_json, to_jsonb(p) ->> 'supplier' AS supplier_text FROM purchase p ORDER BY item;
```

```
 supplier_json | supplier_text 
---------------+---------------
 "山嵐茶行"    | 山嵐茶行
 "青山紙品"    | 青山紙品
 "青山紙品"    | 青山紙品
 "青山紙品"    | 青山紙品
 "山嵐茶行"    | 山嵐茶行
(5 rows)
```

淑芬說：「左邊的山嵐茶行前後有雙引號，右邊沒有。」

阿哲說：「雙引號表示左邊還是 JSON 裡的文字。用 pg_typeof 看一下兩者的型別。」

```
SELECT pg_typeof('{"item":"咖啡豆","qty":12}'::jsonb -> 'item') AS arrow_type, pg_typeof('{"item":"咖啡豆","qty":12}'::jsonb ->> 'item') AS arrow_text_type;
```

```
 arrow_type | arrow_text_type 
------------+-----------------
 jsonb      | text
(1 row)
```

老周說：「一個箭頭是 jsonb，兩個箭頭是 text。」

阿哲說：「如果取出來之後要拿來計算，通常用兩個箭頭，得到文字之後再轉成需要的型別。例如取出 qty，轉成 integer，再加 1。」

```
SELECT (to_jsonb(p) ->> 'qty')::integer + 1 AS qty_plus_one FROM purchase p ORDER BY item;
```

```
 qty_plus_one 
--------------
           13
           81
           31
           41
           29
(5 rows)
```

淑芬說：「12 變成 13，80 變成 81，每一筆都加了 1。表示取出來的數量可以當數字用。」

阿哲說：「括號要包住取出的結果，再寫兩個冒號和 integer，表示先取出、再轉型，最後才加 1。」

老周說：「上一篇用 array_agg 把多個值收成一個陣列。JSON 也可以把多筆收在一起嗎。」

阿哲說：「可以，用 jsonb_agg。它把每一筆 JSON 收成一個 JSON 陣列，JSON 陣列用方括號包起來。在函數裡加上 ORDER BY item，陣列裡的順序就照品名排。」

```
SELECT jsonb_agg(jsonb_build_object('item', item, 'qty', qty) ORDER BY item) AS docs FROM purchase;
```

```
                                                                         docs                                                                          
-------------------------------------------------------------------------------------------------------------------------------------------------------
 [{"qty": 12, "item": "咖啡豆"}, {"qty": 80, "item": "攪拌棒"}, {"qty": 30, "item": "糖包"}, {"qty": 40, "item": "紙杯"}, {"qty": 28, "item": "茶包"}]
(1 row)
```

淑芬說：「五筆都在同一個方括號裡，每一筆是一個大括號的物件。」

阿哲說：「加上 GROUP BY supplier，就讓每個供應商各自一個 JSON 陣列。」

```
SELECT supplier, jsonb_agg(jsonb_build_object('item', item, 'qty', qty) ORDER BY item) AS docs FROM purchase GROUP BY supplier ORDER BY supplier;
```

```
 supplier |                                           docs                                            
----------+-------------------------------------------------------------------------------------------
 山嵐茶行 | [{"qty": 12, "item": "咖啡豆"}, {"qty": 28, "item": "茶包"}]
 青山紙品 | [{"qty": 80, "item": "攪拌棒"}, {"qty": 30, "item": "糖包"}, {"qty": 40, "item": "紙杯"}]
(2 rows)
```

老周說：「山嵐茶行的陣列裡有咖啡豆和茶包，青山紙品的陣列裡有攪拌棒、糖包和紙杯。港口杯行沒有進貨，所以沒有出現。」

淑芬說：「如果要檢查一段 JSON 裡有沒有某一組名稱和值，要怎麼問。」

阿哲說：「用包含運算子，寫法和上一篇陣列的包含一樣。左邊的 JSON 有沒有包含右邊的 JSON，有就是 t，沒有就是 f。」

```
SELECT '{"item":"咖啡豆","qty":12}'::jsonb @> '{"item":"咖啡豆"}'::jsonb AS contains_coffee;
```

```
 contains_coffee 
-----------------
 t
(1 row)
```

```
SELECT '{"item":"咖啡豆","qty":12}'::jsonb @> '{"item":"茶包"}'::jsonb AS contains_tea;
```

```
 contains_tea 
--------------
 f
(1 row)
```

老周說：「左邊的 item 是咖啡豆，所以包含咖啡豆是 t，包含茶包是 f。」

阿哲說：「包含也可以放在 WHERE 裡。把每一列轉成 jsonb，再檢查它有沒有包含供應商是山嵐茶行。」

```
SELECT item, qty, supplier FROM purchase WHERE to_jsonb(purchase) @> '{"supplier":"山嵐茶行"}'::jsonb ORDER BY item;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
 茶包   |  28 | 山嵐茶行
(2 rows)
```

淑芬說：「挑出了咖啡豆和茶包，都是山嵐茶行的。這和直接寫 supplier 等於山嵐茶行的結果一樣，只是這裡是用 JSON 的方式來比對。」

阿哲說：「這些都只是查詢，最後把進貨、供應商、索引和檢視都看一次。」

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
\ds
```

```
Did not find any sequences.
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

老周說：「進貨還是五筆，供應商還是三家，內容也和開始時一樣。索引和檢視都還在，也沒有多出序號。」

阿哲把這幾句寫在一起。「一段 JSON 文字後面加上兩個冒號和 json 或 jsonb，就轉成 JSON。json 照原樣保存，jsonb 會整理過，不保留原本的順序和空白。row_to_json 把一整列轉成 json，to_jsonb 把一整列轉成 jsonb。jsonb_build_object 一對一對寫名稱和值，只放挑出來的欄位。一個箭頭取出的是 jsonb，兩個箭頭取出的是 text。jsonb_agg 把多筆 JSON 收成一個 JSON 陣列，加上 GROUP BY 就讓每一組各自一個陣列。包含運算子檢查左邊的 JSON 有沒有包含右邊的 JSON。」

淑芬說：「這樣一筆進貨就能寫成 JSON，要挑欄位、要取出其中一個值、要把多筆收在一起，都可以在查詢裡完成。」

下面是實際在終端機跑過的畫面。

![第五十二篇終端機畫面：把一筆資料寫成 JSON](/images/posts/pg-36-json/terminal.png)
