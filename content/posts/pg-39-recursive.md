---
title: "用遞迴的 WITH 一層一層往下找"
date: 2026-12-29T00:19:00+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "WITH RECURSIVE", "遞迴"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "上一篇替資料表和欄位加上說明，這一篇用遞迴的 WITH 一層一層往下找。阿哲先用 WITH RECURSIVE 從 1 數到 5，說明起點查詢、UNION ALL 和遞迴查詢各自的角色，再在遞迴時順便累加，得到 1、3、6、10、15 的累計。接著用 VALUES 在查詢裡面寫一棵門市用品的分類樹，不建立資料表，先列出分類和上一層，再從最上層開始一層一層往下找，並加上 depth 欄位表示第幾層。然後把走過的分類串成 path，也從飲品開始只往下找飲品底下的分類。最後和第四十六篇的 generate_series 比較，並確認進貨仍是五筆，供應商仍是三家。"
---

上一篇：[替資料表和欄位加上說明](/posts/pg-38-comment/)

# 用遞迴的 WITH 一層一層往下找

淑芬拿著一張紙走過來，紙上畫著門市用品的分類。最上面寫著門市用品，下面分成飲品和耗材，飲品下面有咖啡和茶，耗材下面有紙杯和攪拌棒。她說：「這種一層包一層的分類，我想從最上面開始，一層一層往下找出來。資料表裡沒有存這個分類，只是想先試試看。」

阿哲說：「可以用遞迴的 WITH，也就是 WITH RECURSIVE。它會先做出起點，再拿剛剛做出來的結果，去找下一層，找到沒有下一層為止。分類不用存進資料表，直接在查詢裡用 VALUES 寫出來就可以。」

老周說：「遞迴聽起來有點難，可以先從簡單的開始嗎。」

阿哲說：「可以。先用遞迴從 1 數到 5，看清楚它怎麼一輪一輪往下走。今天全程只查詢，不建立資料表，也不寫入。先看一下目前所在的目錄，再進入 island_light。」

```
pwd
```

```
/workspace/2026/12/28/第二次工作目錄/示範/home/island/採購
```

```
psql -d island_light
```

阿哲說：「第一句是這樣寫的。」

```
WITH RECURSIVE nums AS (SELECT 1 AS n UNION ALL SELECT n + 1 FROM nums WHERE n < 5) SELECT n FROM nums;
```

```
 n 
---
 1
 2
 3
 4
 5
(5 rows)
```

淑芬說：「結果是 1 到 5，一列一個數字。」

阿哲說：「這一句分成三個部分。WITH RECURSIVE 後面的 nums 是這個暫存結果的名字。括號裡 UNION ALL 前面的 SELECT 1 AS n 是起點，先做出 1。UNION ALL 後面的 SELECT n + 1 FROM nums WHERE n < 5 是遞迴的部分，它從 nums 讀上一輪的結果，每個數字加 1，而且只在上一輪的數字小於 5 時才繼續。最後括號外面的 SELECT n FROM nums 把整個結果拿出來。」

老周說：「所以第一輪是 1，第二輪把 1 加 1 變成 2，一直到做出 5。5 不小於 5，就不再往下，停在這裡。」

阿哲說：「對。遞迴查詢每一輪只看上一輪新做出來的列，新的一輪沒有做出任何列時，遞迴就結束了。」

阿哲說：「既然每一輪都知道上一輪的數字，也可以順便把數字累加起來。這一句比較長，我分成幾行輸入。」

```
WITH RECURSIVE nums AS (
    SELECT 1 AS n, 1 AS total
    UNION ALL
    SELECT n + 1, total + n + 1 FROM nums WHERE n < 5
)
SELECT n, total FROM nums;
```

```
 n | total 
---+-------
 1 |     1
 2 |     3
 3 |     6
 4 |    10
 5 |    15
(5 rows)
```

淑芬說：「total 是 1、3、6、10、15。1 加 2 是 3，再加 3 是 6，再加 4 是 10，再加 5 是 15，確實是一路累加下來的。」

阿哲說：「起點多了一欄 total，一開始是 1。遞迴的部分寫 total + n + 1，就是上一輪的累計，加上這一輪的新數字。這樣每一輪都帶著前面累加的結果往下走。」

老周說：「那分類要怎麼放進去。」

阿哲說：「先把淑芬紙上的分類，用 VALUES 寫成兩欄，一欄是分類名稱 name，一欄是它的上一層 parent。最上面的門市用品沒有上一層，parent 寫 NULL。這一段放在 WITH RECURSIVE 裡面，取名為 tree，不會建立資料表。」

```
WITH RECURSIVE tree(name, parent) AS (
    VALUES ('門市用品', NULL),
           ('飲品', '門市用品'),
           ('耗材', '門市用品'),
           ('咖啡', '飲品'),
           ('茶', '飲品'),
           ('紙杯', '耗材'),
           ('攪拌棒', '耗材')
)
SELECT name, parent FROM tree;
```

```
   name   |  parent  
----------+----------
 門市用品 | 
 飲品     | 門市用品
 耗材     | 門市用品
 咖啡     | 飲品
 茶       | 飲品
 紙杯     | 耗材
 攪拌棒   | 耗材
(7 rows)
```

淑芬說：「七個分類都在，每一個旁邊寫著它的上一層。門市用品的上一層是空的。」

阿哲說：「這時候 tree 只是一張平平的清單，還沒有分出層次。接下來在後面再接一個 walk，從最上層開始，一層一層往下找，並加上 depth 欄位，表示這是第幾層。」

```
WITH RECURSIVE tree(name, parent) AS (
    VALUES ('門市用品', NULL),
           ('飲品', '門市用品'),
           ('耗材', '門市用品'),
           ('咖啡', '飲品'),
           ('茶', '飲品'),
           ('紙杯', '耗材'),
           ('攪拌棒', '耗材')
),
walk AS (
    SELECT name, parent, 1 AS depth FROM tree WHERE parent IS NULL
    UNION ALL
    SELECT t.name, t.parent, w.depth + 1 FROM tree t JOIN walk w ON t.parent = w.name
)
SELECT depth, name, parent FROM walk ORDER BY depth, name;
```

```
 depth |   name   |  parent  
-------+----------+----------
     1 | 門市用品 | 
     2 | 耗材     | 門市用品
     2 | 飲品     | 門市用品
     3 | 咖啡     | 飲品
     3 | 攪拌棒   | 耗材
     3 | 紙杯     | 耗材
     3 | 茶       | 飲品
(7 rows)
```

老周說：「第 1 層是門市用品，第 2 層是耗材和飲品，第 3 層是咖啡、攪拌棒、紙杯和茶。」

阿哲說：「walk 的起點是 parent IS NULL 的那一列，也就是門市用品，depth 寫 1。遞迴的部分把 tree 和上一輪的 walk 接起來，條件是 tree 的 parent 等於上一輪的 name，也就是找出上一輪那些分類的下一層，depth 就加 1。第二輪找到耗材和飲品，第三輪找到它們下面的四個分類，第四輪找不到下一層，就停了。」

淑芬說：「這裡的 RECURSIVE 寫在 WITH 後面，tree 自己沒有用到遞迴，也可以嗎。」

阿哲說：「可以。WITH 後面只要寫一次 RECURSIVE，後面用逗號接起來的每一個暫存結果，都可以在自己的定義裡用到自己的名字。tree 只是用 VALUES 列出分類，真正一層一層往下找的是 walk。」

阿哲說：「除了層數，也可以把從最上層走到這裡的路線記下來，看起來會更像一棵樹。」

```
WITH RECURSIVE tree(name, parent) AS (
    VALUES ('門市用品', NULL),
           ('飲品', '門市用品'),
           ('耗材', '門市用品'),
           ('咖啡', '飲品'),
           ('茶', '飲品'),
           ('紙杯', '耗材'),
           ('攪拌棒', '耗材')
),
walk AS (
    SELECT name, 1 AS depth, name::text AS path FROM tree WHERE parent IS NULL
    UNION ALL
    SELECT t.name, w.depth + 1, w.path || ' > ' || t.name FROM tree t JOIN walk w ON t.parent = w.name
)
SELECT depth, path FROM walk ORDER BY path;
```

```
 depth |           path           
-------+--------------------------
     1 | 門市用品
     2 | 門市用品 > 耗材
     3 | 門市用品 > 耗材 > 攪拌棒
     3 | 門市用品 > 耗材 > 紙杯
     2 | 門市用品 > 飲品
     3 | 門市用品 > 飲品 > 咖啡
     3 | 門市用品 > 飲品 > 茶
(7 rows)
```

淑芬說：「path 把路線寫出來了，例如門市用品 > 飲品 > 咖啡，一看就知道咖啡在飲品下面，飲品在門市用品下面。」

阿哲說：「起點的 path 就是門市用品自己。遞迴的部分用 || 把上一輪的 path、一個大於號和這一層的名稱接起來。最後用 ORDER BY path 排序，同一個上層底下的分類就排在一起了。」

老周說：「如果我只想看飲品底下有哪些分類，不想從最上面開始呢。」

阿哲說：「把起點換掉就可以。起點改成 name = '飲品' 的那一列，後面的遞迴不用改，它一樣是找上一輪的下一層。」

```
WITH RECURSIVE tree(name, parent) AS (
    VALUES ('門市用品', NULL),
           ('飲品', '門市用品'),
           ('耗材', '門市用品'),
           ('咖啡', '飲品'),
           ('茶', '飲品'),
           ('紙杯', '耗材'),
           ('攪拌棒', '耗材')
),
walk AS (
    SELECT name, 1 AS depth FROM tree WHERE name = '飲品'
    UNION ALL
    SELECT t.name, w.depth + 1 FROM tree t JOIN walk w ON t.parent = w.name
)
SELECT depth, name FROM walk ORDER BY depth, name;
```

```
 depth | name 
-------+------
     1 | 飲品
     2 | 咖啡
     2 | 茶
(3 rows)
```

淑芬說：「只有飲品、咖啡和茶三列。飲品自己算第 1 層，咖啡和茶是它的下一層。」

老周說：「耗材那一邊沒有出現，因為起點是飲品，只會從飲品往下找。」

阿哲說：「第四十六篇用過 generate_series 產生一串數字。如果只是要 1 到 5 這樣的連續數字，generate_series 寫起來比較短。」

```
SELECT n FROM generate_series(1, 5) AS g(n);
```

```
 n 
---
 1
 2
 3
 4
 5
(5 rows)
```

老周說：「結果和第一句一樣，都是 1 到 5。」

阿哲說：「對。只是產生連續的數字或日期，用 generate_series 就夠了。遞迴的 WITH 比較適合每一輪要根據上一輪的結果決定下一步的情況，例如剛才的累計，或是分類這種一層接一層、事先不知道有幾層的資料。」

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

淑芬說：「分類是寫在查詢裡的，查完就不會留下，之後真的要把分類存起來，再另外規劃。」

阿哲說：「對。今天先用遞迴的 WITH，從起點開始一層一層往下找，也看到了每一層的層數和路線。」

下面是實際在終端機跑過的畫面。

![第五十五篇終端機畫面：用遞迴的 WITH 一層一層往下找](/images/posts/pg-39-recursive/terminal.png)
