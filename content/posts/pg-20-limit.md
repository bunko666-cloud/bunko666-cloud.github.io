---
title: "只取出前面幾筆，再從後面接著看"
date: 2026-12-28T22:47:14+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "LIMIT", "OFFSET"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想先看數量最多的兩筆進貨，再從後面接著看。阿哲用 LIMIT 取出前面兩筆，用 OFFSET 跳過前面的列再取下一段，也看沒有 ORDER BY 時 LIMIT 拿到的是哪兩筆，再把 WHERE 和 LIMIT 一起用，最後用 FETCH FIRST 寫出和 LIMIT 相同的意思。"
---

上一篇：[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)

# 只取出前面幾筆，再從後面接著看

淑芬把這週的進貨單攤在桌上，手指點著數量那一欄。

「五筆不算多，可是我想先看數量最多的兩筆，再看接下來的兩筆，最後看剩下的。」她說。「一次全部列出來也可以，只是我想知道怎麼一段一段地看。」

老周說：「帳冊也常這樣翻。先看最前面幾筆，記到哪裡，下一次就從那裡接著往下看。」

阿哲說：「在查詢後面加上 `LIMIT`，就是只取出前面幾筆。再加上 `OFFSET`，就是先跳過幾筆，再從後面接著取。要這樣一段一段看，得先把順序排好。我們先進到 `island_light`。」

```
psql -d island_light
```

阿哲說：「先把五筆照數量由大排到小，看看完整的順序。」

```
SELECT item, qty, supplier FROM purchase ORDER BY qty DESC;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
 糖包   |  30 | 青山紙品
 茶包   |  28 | 山嵐茶行
 咖啡豆 |  12 | 山嵐茶行
(5 rows)
```

淑芬說：「由大到小是攪拌棒 80、紙杯 40、糖包 30、茶包 28、咖啡豆 12。這就是我要一段一段看的順序。」

阿哲說：「要取前面兩筆，就在最後加上 `LIMIT 2`。」

```
SELECT item, qty, supplier FROM purchase ORDER BY qty DESC LIMIT 2;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
(2 rows)
```

老周說：「只剩兩列，攪拌棒 80 和紙杯 40，就是剛才排好的前兩筆。」

阿哲說：「`LIMIT 2` 的意思是最多取出兩列。資料庫先照 `ORDER BY qty DESC` 排好，再從排好的結果裡取前面兩列。表裡的五筆都還在，只是這次查詢只拿回兩列。」

淑芬說：「接下來的兩筆呢。」

```
SELECT item, qty, supplier FROM purchase ORDER BY qty DESC LIMIT 2 OFFSET 2;
```

```
 item | qty | supplier 
------+-----+----------
 糖包 |  30 | 青山紙品
 茶包 |  28 | 山嵐茶行
(2 rows)
```

阿哲說：「`OFFSET 2` 是先跳過排好的前兩筆，也就是攪拌棒和紙杯。`LIMIT 2` 再從第三筆開始取兩筆，所以拿到糖包 30 和茶包 28。」

老周說：「跳過四筆，應該就只剩最後一筆了。」

```
SELECT item, qty, supplier FROM purchase ORDER BY qty DESC OFFSET 4 LIMIT 2;
```

```
  item  | qty | supplier 
--------+-----+----------
 咖啡豆 |  12 | 山嵐茶行
(1 row)
```

淑芬說：「只剩一列，咖啡豆 12。`LIMIT` 寫 2，結果只有一列。」

阿哲說：「`OFFSET 4` 跳過前四筆，後面只剩咖啡豆一筆。`LIMIT 2` 是最多兩列，剩下的不到兩列，就只拿回剩下的，不會補出別的列。這句把 `OFFSET` 寫在 `LIMIT` 前面，意思和前面那句一樣，兩個都可以寫。」

老周說：「這幾句都先寫了 `ORDER BY`。如果不寫，直接 `LIMIT 2`，會拿到哪兩筆。」

```
SELECT item, qty, supplier FROM purchase LIMIT 2;
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  40 | 青山紙品
 糖包 |  30 | 青山紙品
(2 rows)
```

淑芬說：「拿到的是紙杯 40 和糖包 30，不是數量最多的攪拌棒和紙杯。」

阿哲說：「沒有 `ORDER BY`，資料庫不保證哪幾列排在前面。這次畫面拿到紙杯和糖包，是這次的結果，不能當成以後每次都會這樣。再跑一次看看。」

```
SELECT item, qty, supplier FROM purchase LIMIT 2;
```

```
 item | qty | supplier 
------+-----+----------
 紙杯 |  40 | 青山紙品
 糖包 |  30 | 青山紙品
(2 rows)
```

老周說：「第二次也是紙杯和糖包，和第一次一樣。」

阿哲說：「兩次一樣，也不代表它有保證。這張表只有五筆，這兩次剛好拿到同樣的兩列。資料變多、資料被改過，或資料庫換一種讀法，沒有 `ORDER BY` 的結果就可能換掉。要讓取出的那一段固定下來，就要寫 `ORDER BY`，由 `ORDER BY` 決定誰在前面。」

淑芬說：「如果只想看青山紙品，再取數量比較多的兩筆，可以一起寫嗎。」

```
SELECT item, qty, supplier FROM purchase WHERE supplier = '青山紙品' ORDER BY qty DESC LIMIT 2;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
(2 rows)
```

老周說：「青山紙品有三筆，攪拌棒 80、紙杯 40、糖包 30。這裡拿到攪拌棒和紙杯，糖包沒有出現。」

阿哲說：「可以一起寫。`WHERE supplier = '青山紙品'` 先留下青山紙品的三筆，`ORDER BY qty DESC` 把這三筆由大排到小，`LIMIT 2` 再取前面兩筆。順序是先篩選，再排序，最後才截取。」

淑芬說：「我在別的地方看過 `FETCH FIRST`，那是不是另一種寫法。」

```
SELECT item, qty, supplier FROM purchase ORDER BY qty DESC FETCH FIRST 2 ROWS ONLY;
```

```
  item  | qty | supplier 
--------+-----+----------
 攪拌棒 |  80 | 青山紙品
 紙杯   |  40 | 青山紙品
(2 rows)
```

阿哲說：「是。`FETCH FIRST 2 ROWS ONLY` 是標準寫法，意思和 `LIMIT 2` 一樣。這次在 PostgreSQL 19 跑出來，也是攪拌棒 80 和紙杯 40，和剛才的 `LIMIT 2` 相同。兩種寫法都可以用。」

老周說：「看完了，資料有沒有被改到。」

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
SELECT item, qty FROM purchase WHERE item = '茶包';
```

```
 item | qty 
------+-----
 茶包 |  28
(1 row)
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
\q
```

淑芬說：「進貨仍然是五筆，茶包仍然是 28，供應商仍然是三家。三個索引和兩個檢視也都還在。」

老周把這幾句寫在一起。「`LIMIT` 只取出前面幾筆。`OFFSET` 先跳過幾筆，再從後面接著取。剩下的不到 `LIMIT` 寫的筆數，就只拿回剩下的。沒有 `ORDER BY` 時，哪幾列在前面沒有保證，要讓截取的那一段固定，就要寫 `ORDER BY`。`WHERE` 可以和 `ORDER BY`、`LIMIT` 一起用，先篩選，再排序，最後截取。`FETCH FIRST 2 ROWS ONLY` 和 `LIMIT 2` 意思相同。」

下面是實際在終端機跑過的畫面。

![第三十六篇終端機畫面：只取出前面幾筆，再從後面接著看](/images/posts/pg-20-limit/terminal.png)
