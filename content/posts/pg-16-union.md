---
title: "把兩句查詢的結果接在一起"
date: 2026-12-28T22:31:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "UNION", "UNION ALL"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "淑芬想把進貨裡的供應商和供應商表裡的名字合成一份。阿哲先分開看兩句來源查詢，再用 UNION 去掉重複、用 UNION ALL 留下重複，並加上標記欄，接著用 INTERSECT 和 EXCEPT 看兩邊共同有的和只有一邊有的名字。"
---

上一篇：[替常查的欄位加上索引](/posts/pg-15-index/)

# 把兩句查詢的結果接在一起

淑芬把兩張清單攤在桌上。

「進貨裡寫的是供應商，供應商表裡寫的是名字。我想把兩邊出現過的名字合成一份，重複的只留一次。」她說。「另外也想看看，如果重複的都留著，會變成幾列。」

老周說：「兩份名單接在一起，相同的名字只寫一次，這在帳上很常見。還沒有進貨的那一家，也會出現在合成後的名單裡。」

阿哲說：「可以。`UNION` 把兩句查詢的結果上下接在一起，並且去掉重複的列。`UNION ALL` 也是接在一起，但是重複的列會留著。我們先進到 `island_light`，把兩句來源查詢分開看。」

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

淑芬說：「進貨還是五筆。咖啡豆和茶包是山嵐茶行，攪拌棒、糖包和紙杯是青山紙品。供應商有三家，港口杯行在基隆，這五筆進貨裡沒有它。」

阿哲說：「要接在一起的，是進貨裡的供應商，和供應商表裡的名字。先各自查出來。」

```
SELECT supplier AS name FROM purchase ORDER BY name;
```

```
   name   
----------
 山嵐茶行
 山嵐茶行
 青山紙品
 青山紙品
 青山紙品
(5 rows)
```

老周說：「進貨的供應商有五列。山嵐茶行出現兩次，青山紙品出現三次。`supplier AS name` 把這一欄取名為 `name`，等一下和另一句的欄位名稱對得上。」

```
SELECT name FROM vendor ORDER BY name;
```

```
   name   
----------
 山嵐茶行
 港口杯行
 青山紙品
(3 rows)
```

淑芬說：「供應商表是三列，山嵐茶行、港口杯行、青山紙品，各一次。」

阿哲說：「現在用 `UNION` 把這兩句接起來。」

```
SELECT supplier AS name FROM purchase UNION SELECT name FROM vendor ORDER BY name;
```

```
   name   
----------
 山嵐茶行
 港口杯行
 青山紙品
(3 rows)
```

老周說：「`UNION` 寫在兩句 `SELECT` 中間。結果是三列，山嵐茶行、港口杯行、青山紙品。重複的名字只留一次。港口杯行雖然沒有出現在進貨裡，但是它在供應商表裡，所以也列出來了。」

「如果重複的不要去掉呢。」淑芬說。

```
SELECT supplier AS name FROM purchase UNION ALL SELECT name FROM vendor ORDER BY name;
```

```
   name   
----------
 山嵐茶行
 山嵐茶行
 山嵐茶行
 港口杯行
 青山紙品
 青山紙品
 青山紙品
 青山紙品
(8 rows)
```

阿哲說：「`UNION ALL` 把重複的列留著。進貨的五列加上供應商的三列，一共八列。山嵐茶行出現三次，是進貨的兩次加上供應商的一次。港口杯行只有一次。青山紙品出現四次，是進貨的三次加上供應商的一次。」

淑芬說：「`ORDER BY name` 寫在最後，排的是接好之後的結果，不是只排其中一句。」

老周說：「兩句的欄位數要一樣，型別也要能對上。結果的欄位名稱，用的是第一句的名稱。」

阿哲說：「也可以多帶一欄，標出這一列是從哪裡來的。」

```
SELECT item AS name, '進貨品項' AS kind FROM purchase UNION ALL SELECT name, '供應商' FROM vendor ORDER BY kind, name;
```

```
   name   |   kind   
----------+----------
 山嵐茶行 | 供應商
 港口杯行 | 供應商
 青山紙品 | 供應商
 咖啡豆   | 進貨品項
 攪拌棒   | 進貨品項
 糖包     | 進貨品項
 紙杯     | 進貨品項
 茶包     | 進貨品項
(8 rows)
```

淑芬說：「第一句拿出進貨品項，並加上 `進貨品項` 這個標記。第二句拿出供應商名字，並加上 `供應商` 這個標記。八列都在。`ORDER BY kind, name` 先照標記排，所以供應商三列在前面，進貨品項五列在後面。」

老周說：「接在一起之外，也可以看兩邊共同有的，或是只有一邊有的。」

```
SELECT supplier AS name FROM purchase INTERSECT SELECT name FROM vendor ORDER BY name;
```

```
   name   
----------
 山嵐茶行
 青山紙品
(2 rows)
```

阿哲說：「`INTERSECT` 留下兩句都有的名字。山嵐茶行和青山紙品兩邊都有，所以是兩列。港口杯行只在供應商表裡，沒有留下來。」

```
SELECT name FROM vendor EXCEPT SELECT supplier FROM purchase ORDER BY name;
```

```
   name   
----------
 港口杯行
(1 row)
```

淑芬說：「`EXCEPT` 留下前面那一句有、後面那一句沒有的名字。供應商表裡有、進貨裡沒有的，是港口杯行，一列。」

```
SELECT supplier FROM purchase EXCEPT SELECT name FROM vendor ORDER BY supplier;
```

```
 supplier 
----------
(0 rows)
```

老周說：「反過來，從進貨的供應商裡拿掉供應商表裡的名字，是零列。進貨裡的供應商，都在供應商表裡。`EXCEPT` 前後對調，結果可以不一樣。」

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

淑芬把這幾句寫在一起。「`UNION` 把兩句查詢的結果接在一起，並去掉重複。`UNION ALL` 接在一起，重複的留著。`INTERSECT` 留下兩邊都有的。`EXCEPT` 留下前面有、後面沒有的。」

老周說：「這次只是把查詢結果接起來看，資料沒有動。進貨仍然是五筆，茶包仍然是 28。三個索引和兩個檢視也都還在。」

下面是實際在終端機跑過的畫面。

![第三十二篇終端機畫面：把兩句查詢的結果接在一起](/images/posts/pg-16-union/terminal.png)
