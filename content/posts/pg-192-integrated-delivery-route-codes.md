---
title: "綜合演練二十二：配送路線編碼整理"
date: 2026-12-29T10:43:40+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "配送路線", "陣列", "字串"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "匯入配送路線編碼，統一新舊路線編號，替換停用站點並保留停靠順序，合併連續的相同站點，再產生各路線的配送報表。演練結束後退回整個交易。"
---

上一篇：[綜合演練二十一：門市商品評價與客訴整理](/posts/pg-191-integrated-store-reviews-complaints/)

# 綜合演練二十二：配送路線編碼整理

淑芬說：「今天的配送路線是舊系統和新系統分別匯出的，有些路線還寫著已經停用的門市，出發前要整理好給司機。」

阿哲說：「我們先拆開路線編碼，換成現行的路線和站點，再依原本的停靠順序產生各路線報表。」

老周說：「整個演練都在同一個交易中進行，結束時退回交易。」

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

## 第一階段：匯入並拆解配送路線編碼

相關文章：[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)、[用 split_part 拆開送貨編碼並找出缺漏資料](/posts/pg-141-split-part/)、[用 regexp_count 和 regexp_instr 統計並定位訂單編號](/posts/pg-149-regexp-count/)

```
BEGIN;
```

阿哲說：「開始一個交易，這次配送路線整理演練最後會全部退回。」

```
BEGIN
```

```
CREATE SCHEMA rt;
```

老周說：「建立這次配送路線整理用的 rt 結構描述。」

```
CREATE SCHEMA
```

```
CREATE TEMP TABLE route_in (
 src_id integer PRIMARY KEY,
 raw text NOT NULL
);
```

淑芬說：「建立暫存表，接收舊系統和新系統匯出的路線資料。」

```
CREATE TABLE
```

```
\copy route_in FROM '匯入/路線.csv' WITH (FORMAT csv, HEADER)
```

阿哲說：「匯入路線檔。每筆以直線分成路線編號、區域、站點和各站包裹數。」

```
COPY 7
```

老周說：「匯入了 7 筆路線資料。」

```
SELECT src_id,raw,
 regexp_count(raw,'[|]') AS separators
FROM route_in
WHERE regexp_count(raw,'[|]')<>3
ORDER BY src_id;
```

淑芬說：「完整資料應有 4 個欄位，也就是 3 個分隔符號。先找出欄位不足的資料。」

```
 src_id |      raw      | separators 
--------+---------------+------------
      7 | RT07|台中|C01 |          2
(1 row)
```

阿哲說：「第 7 筆 RT07 只有 2 個分隔符號，缺少各站包裹數，先留在原始匯入資料中，等配送人員補齊。」

```
CREATE TABLE rt.imported AS
SELECT src_id,
 split_part(raw,'|',1) AS source_route,
 split_part(raw,'|',2) AS area,
 string_to_array(split_part(raw,'|',3),'>') AS stops,
 string_to_array(split_part(raw,'|',4),'>') AS parcels
FROM route_in
WHERE regexp_count(raw,'[|]')=3;
```

老周說：「拆出完整資料的四個欄位，並把站點和包裹數分別轉成陣列。」

```
SELECT 6
```

淑芬說：「拆解並保存了 6 筆完整格式的路線。包裹數陣列和站點陣列依相同順序一一對應。」

```
SELECT src_id,source_route,area,stops,parcels
FROM rt.imported
ORDER BY src_id;
```

阿哲說：「查看拆解結果。」

```
 src_id | source_route | area |     stops     | parcels 
--------+--------------+------+---------------+---------
      1 | OL01         | 台北 | {T01,T09,T03} | {6,4,5}
      2 | RT02         | 台北 | {T02,T09,T01} | {3,2,7}
      3 | OL03         | 台中 | {C01,C02,C03} | {5,8,4}
      4 | RT04         | 台北 | {T01,T99}     | {2,3}
      5 | RT05         | 台中 | {C02,C03}     | {6}
      6 | RT06         | 台中 | {C02,C09,C01} | {4,3,2}
(6 rows)
```

老周說：「每筆路線都拆成四個欄位。RT05 有兩個站點，卻只有一個包裹數，稍後會再檢查。」

## 第二階段：統一路線編號並替換停用站點

相關文章：[用 starts_with 找出舊商品編碼並以 overlay 更換](/posts/pg-161-starts-with-overlay/)、[用 array_replace 更換組合商品裡的品項](/posts/pg-144-array-replace/)、[用 array_positions 找出配送路線中的站點](/posts/pg-148-array-positions/)、[把多個值放進一個陣列](/posts/pg-35-array/)

```
CREATE TABLE rt.routes AS
SELECT src_id,source_route,
 CASE WHEN starts_with(source_route,'OL')
   THEN overlay(source_route PLACING 'RT' FROM 1 FOR 2)
   ELSE source_route
 END AS route,
 area,stops,parcels
FROM rt.imported;
```

淑芬說：「找出舊系統以 OL 開頭的路線編號，把前兩個字元換成現行的 RT，保留後面的編號。」

```
SELECT 6
```

```
SELECT source_route,route
FROM rt.routes
ORDER BY src_id;
```

阿哲說：「查看路線編號的轉換結果。」

```
 source_route | route 
--------------+-------
 OL01         | RT01
 RT02         | RT02
 OL03         | RT03
 RT04         | RT04
 RT05         | RT05
 RT06         | RT06
(6 rows)
```

老周說：「舊編號 OL01 和 OL03 已轉成 RT01 和 RT03，原本就是 RT 開頭的路線維持不變。」

```
CREATE TABLE rt.stops (
 stop text PRIMARY KEY,
 name text NOT NULL,
 area text NOT NULL,
 replacement text REFERENCES rt.stops
);
```

淑芬說：「建立站點主檔。停用站點會記錄承接配送的替代站點。」

```
CREATE TABLE
```

```
INSERT INTO rt.stops VALUES
 ('T01','台北車站店','台北',NULL),
 ('T02','中山店','台北',NULL),
 ('T03','松山店','台北',NULL),
 ('C01','台中車站店','台中',NULL),
 ('C02','西屯店','台中',NULL),
 ('C03','北屯店','台中',NULL),
 ('T09','萬華舊店','台北','T02'),
 ('C09','南屯舊店','台中','C03');
```

阿哲說：「加入目前使用的站點，以及兩個已停用的站點。」

```
INSERT 0 8
```

```
SELECT route,
 array_positions(stops,'T09') AS t09_positions,
 array_positions(stops,'C09') AS c09_positions
FROM rt.routes
WHERE 'T09'=ANY(stops) OR 'C09'=ANY(stops)
ORDER BY route;
```

老周說：「找出停用站點在各路線中的位置。」

```
 route | t09_positions | c09_positions 
-------+---------------+---------------
 RT01  | {2}           | {}
 RT02  | {2}           | {}
 RT06  | {}            | {2}
(3 rows)
```

淑芬說：「RT01 和 RT02 的第二站都是停用的 T09，RT06 的第二站是停用的 C09。空陣列表示這條路線沒有出現該站點。」

```
DO '
DECLARE
 m record;
BEGIN
 FOR m IN
   SELECT stop,replacement
   FROM rt.stops
   WHERE replacement IS NOT NULL
   ORDER BY stop
 LOOP
   UPDATE rt.routes
   SET stops=array_replace(stops,m.stop,m.replacement);
 END LOOP;
END;
';
```

阿哲說：「讀取站點主檔中所有停用站點，逐一替換成指定的承接站點，其他站點的順序不變。原始內容仍保留在 rt.imported。」

```
DO
```

```
SELECT r.route,i.stops AS original,r.stops AS cleaned
FROM rt.routes AS r
JOIN rt.imported AS i USING (src_id)
WHERE r.stops<>i.stops
ORDER BY r.route;
```

老周說：「比較替換前後的站點陣列。」

```
 route |   original    |    cleaned    
-------+---------------+---------------
 RT01  | {T01,T09,T03} | {T01,T02,T03}
 RT02  | {T02,T09,T01} | {T02,T02,T01}
 RT06  | {C02,C09,C01} | {C02,C03,C01}
(3 rows)
```

淑芬說：「T09 換成 T02，C09 換成 C03。RT02 替換後連續兩站都是 T02，等檢查完資料再處理。」

## 第三階段：保留異常路線並展開站點

相關文章：[把供應商另放一張表，再對起來](/posts/pg-06-join/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[用 WITH ORDINALITY 保留展開資料的順序](/posts/pg-124-with-ordinality/)、[用 LATERAL 讓後面的查詢用到前面的每一列](/posts/pg-37-lateral/)

```
CREATE TABLE rt.issues AS
SELECT r.route,'包裹數與站點數不符'::text AS issue
FROM rt.routes AS r
WHERE cardinality(r.stops)<>cardinality(r.parcels)
UNION ALL
SELECT DISTINCT r.route,'未知站點或區域不符'::text
FROM rt.routes AS r
CROSS JOIN LATERAL unnest(r.stops) AS u(stop)
LEFT JOIN rt.stops AS s ON s.stop=u.stop
WHERE s.stop IS NULL OR s.area<>r.area;
```

阿哲說：「檢查站點數和包裹筆數是否一致，以及每個站點是否存在於該路線的區域。」

```
SELECT 2
```

```
SELECT route,issue
FROM rt.issues
ORDER BY route,issue;
```

老周說：「列出需要配送人員確認的路線。」

```
 route |       issue        
-------+--------------------
 RT04  | 未知站點或區域不符
 RT05  | 包裹數與站點數不符
(2 rows)
```

淑芬說：「RT04 含有主檔沒有的 T99，RT05 的站點數和包裹筆數不符。這兩條路線先保留，不列入司機的配送明細。」

```
CREATE TABLE rt.expanded AS
SELECT r.route,r.area,u.pos::integer AS pos,
 u.stop,s.name,
 r.parcels[u.pos::integer]::integer AS parcels
FROM rt.routes AS r
CROSS JOIN LATERAL
 unnest(r.stops) WITH ORDINALITY AS u(stop,pos)
JOIN rt.stops AS s ON s.stop=u.stop
WHERE NOT EXISTS (
 SELECT 1 FROM rt.issues AS e WHERE e.route=r.route
);
```

阿哲說：「保存展開後的配送明細。」

```
SELECT 12
```

老周說：「其餘 4 條路線展開成 12 筆停靠資料。WITH ORDINALITY 提供的位置從 1 開始，用來取出同一位置的包裹數。」

下面是實際在終端機跑過的畫面，第一部分是匯入配送路線、替換停用站點和展開站點。

![第二百零八篇終端機畫面：綜合演練二十二：配送路線編碼整理（第一至第三階段）](/images/posts/pg-192-integrated-delivery-route-codes/terminal-1.png)

## 第四階段：合併連續的相同站點

相關文章：[用 array_positions 找出配送路線中的站點](/posts/pg-148-array-positions/)、[在每一列旁邊寫出名次和分組累計](/posts/pg-19-window/)、[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[誰換了部門？用 LAG 看「上一列」，不必自己跟自己 JOIN](/posts/ptt05-pg19-lag-change-detection/)

```
SELECT route,stop,name,
 array_positions(
   (SELECT stops FROM rt.routes AS r
    WHERE r.route=e.route),stop
 ) AS positions
FROM rt.expanded AS e
GROUP BY route,stop,name
HAVING count(*)>1
ORDER BY route,stop;
```

淑芬說：「找出替換後在同一條路線重複出現的站點。」

```
 route | stop |  name  | positions 
-------+------+--------+-----------
 RT02  | T02  | 中山店 | {1,2}
(1 row)
```

阿哲說：「替換後只有 RT02 重複，而且第 1 站和第 2 站都是中山店。」

```
CREATE TABLE rt.final_stops AS
WITH previous AS (
 SELECT e.*,
   lag(stop) OVER (
     PARTITION BY route ORDER BY pos
   ) AS prev
 FROM rt.expanded AS e
), groups AS (
 SELECT *,
   sum(CASE WHEN prev IS DISTINCT FROM stop
            THEN 1 ELSE 0 END)
   OVER (PARTITION BY route ORDER BY pos) AS grp
 FROM previous
)
SELECT route,area,
 row_number() OVER (
   PARTITION BY route ORDER BY grp
 )::integer AS pos,
 stop,name,
 sum(parcels)::integer AS parcels
FROM groups
GROUP BY route,area,grp,stop,name;
```

老周說：「用 lag 取得前一站，和目前站點不同時就開始新的一組，再把同一組的包裹加總並重新編排停靠順序。」

```
SELECT 11
```

淑芬說：「12 筆停靠資料合併後剩 11 筆。我們只合併連續的相同站點，若路線中途離開某站後又回來，仍會保留兩次停靠。」

```
SELECT route,pos,stop,name,parcels
FROM rt.final_stops
WHERE route='RT02'
ORDER BY pos;
```

阿哲說：「查看原本出現重複站點的 RT02。」

```
 route | pos | stop |    name    | parcels 
-------+-----+------+------------+---------
 RT02  |   1 | T02  | 中山店     |       5
 RT02  |   2 | T01  | 台北車站店 |       7
(2 rows)
```

老周說：「RT02 的中山店把 3 件和 2 件合成 5 件，下一站台北車站店改成第 2 站，仍是 7 件。」

## 第五階段：產生路線報表並核對包裹

相關文章：[把同一組的品名接成一串](/posts/pg-27-string-agg/)、[用 array_sort 排列貨架上的庫存數量](/posts/pg-152-array-sort/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[把多個值放進一個陣列](/posts/pg-35-array/)

```
SELECT route,area,
 count(*) AS stops,
 sum(parcels) AS parcels,
 string_agg(name,' → ' ORDER BY pos) AS itinerary
FROM rt.final_stops
GROUP BY route,area
ORDER BY route;
```

淑芬說：「產生每條路線的配送順序和包裹總數。」

```
 route | area | stops | parcels |          itinerary           
-------+------+-------+---------+------------------------------
 RT01  | 台北 |     3 |      15 | 台北車站店 → 中山店 → 松山店
 RT02  | 台北 |     2 |      12 | 中山店 → 台北車站店
 RT03  | 台中 |     3 |      17 | 台中車站店 → 西屯店 → 北屯店
 RT06  | 台中 |     3 |       9 | 西屯店 → 北屯店 → 台中車站店
(4 rows)
```

阿哲說：「台北和台中共有 4 條可配送路線，分別需要配送 15、12、17 和 9 件包裹。」

```
SELECT route,
 array_agg(parcels ORDER BY pos) AS delivery_order,
 array_sort(array_agg(parcels),true) AS largest_first
FROM rt.final_stops
GROUP BY route
ORDER BY route;
```

老周說：「保留實際配送順序，另外列出由多到少的包裹數，協助安排裝車時注意大批包裹。」

```
 route | delivery_order | largest_first 
-------+----------------+---------------
 RT01  | {6,4,5}        | {6,5,4}
 RT02  | {5,7}          | {7,5}
 RT03  | {5,8,4}        | {8,5,4}
 RT06  | {4,3,2}        | {4,3,2}
(4 rows)
```

淑芬說：「配送順序沒有改變。另一欄只是把包裹數由多到少排列，讓倉庫知道哪一站的包裹最多。」

```
SELECT
 (SELECT sum(p.value::integer)
  FROM rt.imported AS i
  CROSS JOIN LATERAL unnest(i.parcels) AS p(value)
  JOIN rt.routes AS r USING (src_id)
  WHERE NOT EXISTS (
   SELECT 1 FROM rt.issues AS e WHERE e.route=r.route
  )
 ) AS original_parcels,
 (SELECT sum(parcels) FROM rt.final_stops)
   AS final_parcels;
```

阿哲說：「核對通過檢查的路線，在清理和合併前後的包裹總數。」

```
 original_parcels | final_parcels 
------------------+---------------
               53 |            53
(1 row)
```

老周說：「通過檢查的路線，整理前後都是 53 件包裹，合併站點沒有漏掉包裹。」

```
COPY (
 SELECT route,area,pos,stop,name,parcels
 FROM rt.final_stops
 ORDER BY route,pos
) TO STDOUT WITH (FORMAT csv, HEADER);
```

淑芬說：「依路線和停靠順序匯出可用的配送明細。」

```
route,area,pos,stop,name,parcels
RT01,台北,1,T01,台北車站店,6
RT01,台北,2,T02,中山店,4
RT01,台北,3,T03,松山店,5
RT02,台北,1,T02,中山店,5
RT02,台北,2,T01,台北車站店,7
RT03,台中,1,C01,台中車站店,5
RT03,台中,2,C02,西屯店,8
RT03,台中,3,C03,北屯店,4
RT06,台中,1,C02,西屯店,4
RT06,台中,2,C03,北屯店,3
RT06,台中,3,C01,台中車站店,2
```

阿哲說：「匯出了 11 筆配送明細。RT04、RT05 和缺少欄位的 RT07 需要另外確認，沒有列入這份明細。」

## 第六階段：退回演練並確認原有資料

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
ROLLBACK;
```

老周說：「演練結束，退回整個交易。」

```
ROLLBACK
```

淑芬說：「回覆 ROLLBACK。」

```
SELECT to_regnamespace('rt') IS NULL AS demo_removed;
```

阿哲說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，rt 已經移除。」

```
\dt
```

淑芬說：「看看現在有哪些資料表。」

```
          List of tables
 Schema |   Name   | Type  | Owner 
--------+----------+-------+-------
 public | purchase | table | box
 public | vendor   | table | box
(2 rows)
```

阿哲說：「只有 purchase 和 vendor。」

```
\di
```

老周說：「索引呢。」

```
                      List of indexes
 Schema |         Name          | Type  | Owner |  Table   
--------+-----------------------+-------+-------+----------
 public | purchase_qty_idx      | index | box   | purchase
 public | purchase_supplier_idx | index | box   | purchase
 public | vendor_pkey           | index | box   | vendor
(3 rows)
```

淑芬說：「索引還是 purchase_qty_idx、purchase_supplier_idx 和 vendor_pkey。」

```
\dv
```

阿哲說：「再看檢視。」

```
                 List of views
 Schema |         Name          | Type | Owner 
--------+-----------------------+------+-------
 public | purchase_with_city    | view | box
 public | vendor_purchase_count | view | box
(2 rows)
```

老周說：「檢視還是 purchase_with_city 和 vendor_purchase_count。」

```
\dx
```

淑芬說：「擴充呢。」

```
                          List of installed extensions
  Name   | Version | Default version |   Schema   |         Description          
---------+---------+-----------------+------------+------------------------------
 plpgsql | 1.0     | 1.0             | pg_catalog | PL/pgSQL procedural language
(1 row)
```

阿哲說：「只有 plpgsql。」

```
SELECT item, qty, supplier FROM purchase ORDER BY item;
```

老周說：「看一下進貨。」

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

淑芬說：「進貨仍是五筆，咖啡豆 12 山嵐茶行、攪拌棒 80 青山紙品、糖包 30 青山紙品、紙杯 40 青山紙品、茶包 28 山嵐茶行。」

```
SELECT name, city FROM vendor ORDER BY name;
```

阿哲說：「供應商呢。」

```
   name   | city 
----------+------
 山嵐茶行 | 台中
 港口杯行 | 基隆
 青山紙品 | 台北
(3 rows)
```

老周說：「供應商仍是三家，山嵐茶行在台中，港口杯行在基隆，青山紙品在台北。」

## 演練回顧

淑芬說：「這次先找出格式或站點有問題的路線，再把其餘路線交給司機，停用站點的包裹也依主檔轉到承接的門市。」

阿哲說：「停靠順序和各站包裹數都能對上，4 條可用路線整理前後都是 53 件包裹。」

老周說：「今天的演練資料已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，第二部分是合併連續站點、產生路線報表和退回演練。

![第二百零八篇終端機畫面：綜合演練二十二：配送路線編碼整理（第四至第六階段）](/images/posts/pg-192-integrated-delivery-route-codes/terminal-2.png)
