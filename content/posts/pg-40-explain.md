---
title: "用 EXPLAIN 看查詢怎麼執行"
date: 2026-12-29T00:23:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "EXPLAIN", "查詢計畫"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇用遞迴的 WITH 一層一層往下找，這一篇用 EXPLAIN 看查詢怎麼執行。阿哲先在 SELECT 前面加上 EXPLAIN，看 purchase 整張表的查詢計畫，說明 Seq Scan、cost、rows 和 width 的意思。接著看 qty 大於等於 30 和 supplier 等於青山紙品兩個條件，計畫多了一行 Filter，雖然 qty 和 supplier 都有索引，計畫仍然是 Seq Scan。然後看 purchase 和 vendor 的 JOIN，計畫是 Hash Join，下面分成兩邊。再用 EXPLAIN ANALYZE 實際執行一次 SELECT，看到 actual time、實際列數、Rows Removed by Filter、Buffers、Planning Time 和 Execution Time，並說明 ANALYZE 會真的執行，所以不用在寫入的句子上。最後用 EXPLAIN (FORMAT TEXT) 確認預設就是文字格式，並確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[用遞迴的 WITH 一層一層往下找](/posts/pg-39-recursive/)

# 用 EXPLAIN 看查詢怎麼執行

老周看著阿哲查進貨資料，問：「同一句查詢，有時候一下子就出來，有時候要等比較久。資料庫收到查詢以後，到底是怎麼去找資料的，看得到嗎。」

阿哲說：「看得到。在查詢前面加上 EXPLAIN，PostgreSQL 就會把打算怎麼執行這句查詢的步驟列出來，這份步驟叫做查詢計畫。EXPLAIN 本身只列出計畫，不會把查詢的結果列出來。」

淑芬說：「第三十一篇替 qty 和 supplier 加上索引的時候，有說過索引是給查詢找資料用的。那加上 EXPLAIN，就可以看到查詢有沒有用到索引嗎。」

阿哲說：「可以，計畫裡會寫出是怎麼讀資料表的。不過要先說好，我們的表很小，只有幾筆，規劃器可能覺得從頭讀一遍比較划算，就算有索引也不一定會用。今天就照畫面上實際出現的計畫來看。全程只查詢，不建立也不刪除索引。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「先從最簡單的開始，看讀出 purchase 整張表的計畫。」

```
EXPLAIN SELECT * FROM purchase;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.05 rows=5 width=68)
(1 row)
```

淑芬說：「只有一行，寫著 Seq Scan on purchase，後面括號裡有 cost、rows 和 width。」

阿哲說：「Seq Scan 是循序掃描，就是從資料表的開頭一列一列往後讀。cost 是規劃器估出來的成本，0.00 是開始之前的成本，1.05 是做完這一步的成本。這個成本是用來比較不同計畫的數字，不是毫秒。rows=5 是估計會得到 5 列，width=68 是估計每一列平均大約 68 個位元組。」

老周說：「所以這一句的計畫，就是把 purchase 從頭讀到尾。」

阿哲說：「對。接著加上條件，看數量大於等於 30 的計畫。」

```
EXPLAIN SELECT * FROM purchase WHERE qty >= 30;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=2 width=68)
   Filter: (qty >= 30)
(2 rows)
```

淑芬說：「還是 Seq Scan on purchase，下面多了一行 Filter: (qty >= 30)，而且往右縮排。」

阿哲說：「Filter 表示讀出來的每一列，都要用 qty >= 30 檢查一次，不符合的就丟掉。rows 從 5 變成 2，是規劃器估計符合條件的有 2 列。」

老周說：「qty 不是有索引嗎，怎麼沒有用索引。」

阿哲說：「計畫寫的是 Seq Scan，所以這一次規劃器選的是從頭讀一遍，沒有用索引。purchase 只有五筆，讀完整張表的成本很低，規劃器就選了這個做法。之後資料變多，規劃器可能會改選別的做法，到時候再看計畫就知道了。」

淑芬說：「那換成用 supplier 查青山紙品呢。」

```
EXPLAIN SELECT * FROM purchase WHERE supplier = '青山紙品';
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=1 width=68)
   Filter: (supplier = '青山紙品'::text)
(2 rows)
```

老周說：「也是 Seq Scan，Filter 是 supplier = '青山紙品'，後面多了 ::text，估計的 rows 是 1。」

阿哲說：「::text 是 PostgreSQL 標出來的型別，表示這個值當成 text 來比較。supplier 也有索引，不過這一次計畫一樣是 Seq Scan。」

淑芬說：「如果把兩張表接起來查，計畫會不會比較長。」

阿哲說：「來看看。把 purchase 和 vendor 用 supplier 等於 name 接起來，列出品項、數量和城市。」

```
EXPLAIN SELECT p.item, p.qty, v.city FROM purchase p JOIN vendor v ON p.supplier = v.name;
```

```
                             QUERY PLAN                              
---------------------------------------------------------------------
 Hash Join  (cost=1.07..2.14 rows=5 width=68)
   Hash Cond: (p.supplier = v.name)
   ->  Seq Scan on purchase p  (cost=0.00..1.05 rows=5 width=68)
   ->  Hash  (cost=1.03..1.03 rows=3 width=64)
         ->  Seq Scan on vendor v  (cost=0.00..1.03 rows=3 width=64)
(5 rows)
```

老周說：「最上面是 Hash Join，下面有 Hash Cond，再下面有兩個箭頭，一個指向 purchase，一個指向 vendor。」

阿哲說：「計畫是一棵樹，縮排越深的步驟越先做，做完再把結果交給上一層。兩個箭頭就是 Hash Join 的兩邊。第一邊是 Seq Scan on purchase p，從頭讀 purchase。第二邊先 Seq Scan on vendor v，讀出 vendor，再交給上面的 Hash，把 vendor 的資料做成雜湊表。Hash Join 再用 Hash Cond 寫的 p.supplier = v.name，把兩邊對起來。估計的結果是 5 列。」

淑芬說：「所以看計畫要從縮排最深的地方開始看，再一層一層往上看。」

阿哲說：「對，這樣比較容易看出資料是怎麼一步一步交上去的。」

老周說：「剛才的 rows 都是估計的，實際跑起來是幾列，看得到嗎。」

阿哲說：「可以，在 EXPLAIN 後面加上 ANALYZE。不過要注意，EXPLAIN ANALYZE 會真的把查詢執行一次，再把實際的時間和列數寫在計畫旁邊。SELECT 只讀資料，執行一次沒有關係，如果是寫入的句子，就不要用 EXPLAIN ANALYZE。」

```
EXPLAIN ANALYZE SELECT * FROM purchase WHERE qty >= 30;
```

```
                                              QUERY PLAN                                              
------------------------------------------------------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.06 rows=2 width=68) (actual time=0.036..0.037 rows=3.00 loops=1)
   Filter: (qty >= 30)
   Rows Removed by Filter: 2
   Buffers: shared hit=1
 Planning Time: 0.106 ms
 Execution Time: 0.064 ms
(6 rows)
```

淑芬說：「第一行後面多了一個括號，寫著 actual time=0.036..0.037 rows=3.00 loops=1。」

阿哲說：「actual time 是實際花的時間，單位是毫秒，前面是這一開始拿到第一列的時間，後面是做完這一步的時間。rows=3.00 是實際得到的列數，loops=1 是這一步執行了 1 次。前面估計的 rows 是 2，實際是 3，估計和實際不一定一樣。」

老周說：「下面還有 Rows Removed by Filter: 2，和 Buffers: shared hit=1。」

阿哲說：「Rows Removed by Filter: 2 表示有 2 列不符合 qty >= 30，被 Filter 丟掉了。Buffers: shared hit=1 表示這一次讀了 1 個資料頁，而且這個資料頁已經在記憶體裡，不用再從磁碟讀。」

淑芬說：「最後兩行是 Planning Time: 0.106 ms 和 Execution Time: 0.064 ms。」

阿哲說：「Planning Time 是規劃器做出計畫花的時間，Execution Time 是實際執行花的時間，單位都是毫秒。這些時間很短，同一句再跑一次，數字也可能不一樣。」

老周說：「剛才的計畫都是一行一行的文字，EXPLAIN 可以換成別的格式嗎。」

阿哲說：「可以，例如 FORMAT JSON。不過文字格式比較好讀，而且本來就是預設的格式。寫上 FORMAT TEXT 看看。」

```
EXPLAIN (FORMAT TEXT) SELECT * FROM purchase;
```

```
                       QUERY PLAN                        
---------------------------------------------------------
 Seq Scan on purchase  (cost=0.00..1.05 rows=5 width=68)
(1 row)
```

淑芬說：「和第一句的結果一樣。」

阿哲說：「對，不寫格式的時候，用的就是 FORMAT TEXT。」

淑芬說：「最後確認一下資料。」

阿哲說：「好，看看進貨和供應商。」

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
\ds
```

```
Did not find any sequences.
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

老周說：「進貨還是五筆，供應商還是三家。索引和檢視都和原來一樣，沒有序號，資料表也只有 purchase 和 vendor 兩張。」

淑芬說：「今天看到的計畫都是 Seq Scan，之後資料多了，再來看看計畫會不會不一樣。」

阿哲說：「好。今天先學會用 EXPLAIN 看查詢打算怎麼執行，再用 EXPLAIN ANALYZE 看 SELECT 實際執行的時間和列數。」

下面是實際在終端機跑過的畫面。

![第五十六篇終端機畫面：用 EXPLAIN 看查詢怎麼執行](/images/posts/pg-40-explain/terminal.png)
