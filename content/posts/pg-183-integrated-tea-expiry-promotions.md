---
title: "綜合演練十三：茶葉保存期限與促銷安排"
date: 2026-12-29T10:00:57+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "保存期限", "分割表", "width_bucket"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "將茶葉批次依到期月份存入分割表，確認查詢只讀取需要的分割區，依剩餘天數設定促銷折扣，移出過期茶葉，再產生促銷與損失報表。最後 ROLLBACK，purchase 和 vendor 沒有改變。"
---

上一篇：[綜合演練十二：門市品茶會報名與候補](/posts/pg-182-integrated-tea-tasting-waitlist/)

# 綜合演練十三：茶葉保存期限與促銷安排

淑芬說：「倉庫裡有幾批茶葉快到期，也有已經過期的，我們要安排促銷，並把過期茶葉移出可販售的庫存。」

阿哲說：「這次依到期月份把茶葉分開放，再依剩餘天數決定折扣。」

老周說：「整場演練都在同一個交易裡，最後會全部退回。」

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

## 第一階段：依到期月份建立分割表並匯入茶葉

相關文章：[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[用分割表把資料依範圍分開放](/posts/pg-60-partition/)、[把檔案匯入資料表，再整筆退回](/posts/pg-33-copy-from/)

```
CREATE SCHEMA expiry_demo;
```

老周說：「建立獨立的 expiry_demo 結構描述，以 2027 年 1 月 10 日作為這次檢查日期。」

```
CREATE SCHEMA
```

```
CREATE TABLE expiry_demo.lots (
 lot text NOT NULL,
 tea text NOT NULL,
 qty integer NOT NULL CHECK (qty>0),
 cost integer NOT NULL CHECK (cost>=0),
 price integer NOT NULL CHECK (price>=0),
 expires date NOT NULL,
 PRIMARY KEY (lot,expires)
) PARTITION BY RANGE (expires);
```

淑芬說：「建立依到期日分割的茶葉批次表，保存成本和原價。主鍵包含分割鍵 expires。」

```
CREATE TABLE
```

```
CREATE TABLE expiry_demo.lots_2026_12
 PARTITION OF expiry_demo.lots
 FOR VALUES FROM ('2026-12-01') TO ('2027-01-01');
```

阿哲說：「建立 2026 年 12 月的分割區，範圍包含起始日，不包含結束日。」

```
CREATE TABLE
```

```
CREATE TABLE expiry_demo.lots_2027_01
 PARTITION OF expiry_demo.lots
 FOR VALUES FROM ('2027-01-01') TO ('2027-02-01');
```

老周說：「建立 2027 年 1 月的分割區。」

```
CREATE TABLE
```

```
CREATE TABLE expiry_demo.lots_2027_02
 PARTITION OF expiry_demo.lots
 FOR VALUES FROM ('2027-02-01') TO ('2027-03-01');
```

淑芬說：「建立 2027 年 2 月的分割區。」

```
CREATE TABLE
```

```
CREATE TABLE expiry_demo.lots_other
 PARTITION OF expiry_demo.lots DEFAULT;
```

阿哲說：「建立預設分割區，接收其他到期月份的批次。」

```
CREATE TABLE
```

```
\copy expiry_demo.lots FROM '匯入/茶葉到期批次.csv' WITH (FORMAT csv, HEADER)
```

老周說：「匯入七批茶葉。」

```
COPY 7
```

```
ALTER TABLE expiry_demo.lots
 ADD COLUMN discount integer NOT NULL DEFAULT 0
 CHECK (discount BETWEEN 0 AND 100);
```

淑芬說：「匯入後新增折扣欄位，讓每批茶葉預設為不打折，稍後再依到期日設定促銷。」

```
ALTER TABLE
```

```
SELECT lot,tea,qty,expires,tableoid::regclass AS partition
FROM expiry_demo.lots
ORDER BY lot;
```

阿哲說：「查看每批茶葉放進了哪個分割區。」

```
 lot |  tea   | qty |  expires   |        partition         
-----+--------+-----+------------+--------------------------
 L01 | 烏龍茶 |   2 | 2026-12-25 | expiry_demo.lots_2026_12
 L02 | 紅茶   |   3 | 2026-12-31 | expiry_demo.lots_2026_12
 L03 | 綠茶   |   4 | 2027-01-08 | expiry_demo.lots_2027_01
 L04 | 茉莉茶 |   5 | 2027-01-13 | expiry_demo.lots_2027_01
 L05 | 白茶   |   4 | 2027-01-22 | expiry_demo.lots_2027_01
 L06 | 普洱茶 |   6 | 2027-02-03 | expiry_demo.lots_2027_02
 L07 | 凍頂茶 |   3 | 2027-03-15 | expiry_demo.lots_other
(7 rows)
```

老周說：「七批茶葉依到期月份自動放進對應分割區，3 月到期的 L07 放在預設分割區。」

## 第二階段：確認分割區排除

相關文章：[用 EXPLAIN 看查詢怎麼執行](/posts/pg-40-explain/)、[用分割表把資料依範圍分開放](/posts/pg-60-partition/)

```
EXPLAIN (COSTS OFF)
SELECT lot,tea,expires
FROM expiry_demo.lots
WHERE expires>=DATE '2027-01-01'
 AND expires<DATE '2027-02-01';
```

淑芬說：「查詢 1 月到期的茶葉，用 EXPLAIN 看資料庫會讀取哪些分割區。」

```
                                        QUERY PLAN                                        
------------------------------------------------------------------------------------------
 Bitmap Heap Scan on lots_2027_01 lots
   Recheck Cond: ((expires >= '2027-01-01'::date) AND (expires < '2027-02-01'::date))
   ->  Bitmap Index Scan on lots_2027_01_pkey
         Index Cond: ((expires >= '2027-01-01'::date) AND (expires < '2027-02-01'::date))
(4 rows)
```

阿哲說：「計畫只讀取 1 月的分割區 lots_2027_01，其他分割區在規劃時就排除了。」

## 第三階段：更正到期日並計算促銷等級

相關文章：[用分割表把資料依範圍分開放](/posts/pg-60-partition/)、[看今天的日期，再算相差幾天](/posts/pg-21-date/)、[用 width_bucket 將訂購數量分成不同區間](/posts/pg-147-width-bucket/)、[用 CASE 把數量分成幾類](/posts/pg-13-case/)

```
UPDATE expiry_demo.lots
SET expires=DATE '2027-02-28'
WHERE lot='L07'
RETURNING lot,tea,expires;
```

老周說：「核對標籤後，發現 L07 的到期日應為 2 月 28 日，現在更正這一批的到期日。」

```
 lot |  tea   |  expires   
-----+--------+------------
 L07 | 凍頂茶 | 2027-02-28
(1 row)

UPDATE 1
```

淑芬說：「L07 的到期日已更正為 2027 年 2 月 28 日。」

```
SELECT lot,tea,expires,tableoid::regclass AS partition
FROM expiry_demo.lots
WHERE lot='L07';
```

阿哲說：「查看更正後 L07 所在的分割區。」

```
 lot |  tea   |  expires   |        partition         
-----+--------+------------+--------------------------
 L07 | 凍頂茶 | 2027-02-28 | expiry_demo.lots_2027_02
(1 row)
```

老周說：「L07 已從預設分割區移到 2 月的分割區。」

```
CREATE VIEW expiry_demo.tiers AS
SELECT lot,tea,qty,cost,price,expires,
 expires-DATE '2027-01-10' AS days_left,
 width_bucket(expires-DATE '2027-01-10',0,30,3)
   AS bucket,
 CASE
  WHEN expires<DATE '2027-01-10' THEN '過期'
  WHEN width_bucket(expires-DATE '2027-01-10',0,30,3)=1
    THEN '五折'
  WHEN width_bucket(expires-DATE '2027-01-10',0,30,3)=2
    THEN '七折'
  WHEN width_bucket(expires-DATE '2027-01-10',0,30,3)=3
    THEN '九折'
  ELSE '原價'
 END AS tier
FROM expiry_demo.lots;
```

淑芬說：「計算距離到期日還有幾天。0 到 29 天平均分成三段，分別是五折、七折和九折；到期日當天仍可販售。」

```
CREATE VIEW
```

```
SELECT lot,tea,days_left,bucket,tier
FROM expiry_demo.tiers
ORDER BY lot;
```

阿哲說：「查看各批次剩餘天數和處理等級。」

```
 lot |  tea   | days_left | bucket | tier 
-----+--------+-----------+--------+------
 L01 | 烏龍茶 |       -16 |      0 | 過期
 L02 | 紅茶   |       -10 |      0 | 過期
 L03 | 綠茶   |        -2 |      0 | 過期
 L04 | 茉莉茶 |         3 |      1 | 五折
 L05 | 白茶   |        12 |      2 | 七折
 L06 | 普洱茶 |        24 |      3 | 九折
 L07 | 凍頂茶 |        49 |      4 | 原價
(7 rows)
```

老周說：「L01、L02、L03 已過期。L04、L05、L06 分別剩 3、12、24 天，促銷等級是五折、七折、九折；L07 維持原價。」

## 第四階段：移出過期茶葉並設定促銷

相關文章：[用 CREATE TABLE LIKE 複製庫存表的結構](/posts/pg-143-create-table-like/)、[在 WITH 裡寫入資料並搬移已出貨的訂單](/posts/pg-135-writable-cte/)、[用 ATTACH 和 DETACH 接上或卸下分割區](/posts/pg-63-attach-detach/)、[用 UPDATE FROM 依另一張表修改資料](/posts/pg-111-update-from/)、[寫入或修改之後，把結果直接拿回來](/posts/pg-24-returning/)

```
CREATE TABLE expiry_demo.expired
 (LIKE expiry_demo.lots INCLUDING DEFAULTS);
```

淑芬說：「建立過期茶葉表，保存從目前仍在使用的月份中移出的過期批次。」

```
CREATE TABLE
```

```
ALTER TABLE expiry_demo.lots
 DETACH PARTITION expiry_demo.lots_2026_12;
```

阿哲說：「2026 年 12 月的批次全部已過期，將整個 12 月分割區卸下，資料仍保留在原本的資料表中。」

```
ALTER TABLE
```

老周說：「12 月分割區已卸下，接下來查詢上層的 lots 不會再包含這兩批茶葉。」

```
WITH removed AS (
 DELETE FROM expiry_demo.lots
 WHERE expires<DATE '2027-01-10'
 RETURNING lot,tea,qty,cost,price,expires,discount
)
INSERT INTO expiry_demo.expired
SELECT * FROM removed
RETURNING lot,tea,qty,expires;
```

淑芬說：「剩下的分割區中也有已過期的茶葉，將它們移到過期茶葉表。」

```
 lot | tea  | qty |  expires   
-----+------+-----+------------
 L03 | 綠茶 |   4 | 2027-01-08
(1 row)

INSERT 0 1
```

阿哲說：「1 月 8 日到期的 L03 也已移出，共有 4 包轉入過期茶葉表。」

```
UPDATE expiry_demo.lots AS l
SET discount=CASE t.tier
 WHEN '五折' THEN 50
 WHEN '七折' THEN 30
 WHEN '九折' THEN 10
 ELSE 0 END
FROM expiry_demo.tiers AS t
WHERE l.lot=t.lot AND l.expires=t.expires
RETURNING l.lot,l.tea,l.price,l.discount;
```

老周說：「依促銷等級寫回折扣百分比，五折減 50%，七折減 30%，九折減 10%。」

```
 lot |  tea   | price | discount 
-----+--------+-------+----------
 L04 | 茉莉茶 |   200 |       50
 L05 | 白茶   |   200 |       30
 L06 | 普洱茶 |   240 |       10
 L07 | 凍頂茶 |   300 |        0
(4 rows)

UPDATE 4
```

淑芬說：「四批可販售茶葉都寫入了折扣，其中 L07 的折扣是 0。」

## 第五階段：產生促銷與損失報表

相關文章：[先把查詢取個名字，再用 WITH 接著查](/posts/pg-12-with/)、[把兩句查詢的結果接在一起](/posts/pg-16-union/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)、[把查詢結果匯出成檔案](/posts/pg-32-copy/)、[綜合演練十二：門市品茶會報名與候補](/posts/pg-182-integrated-tea-tasting-waitlist/)

```
WITH report AS (
 SELECT CASE WHEN discount>0 THEN '促銷' ELSE '原價' END
          AS category,
        qty,qty*price AS original_value,
        qty*price*discount/100 AS reduction,
        0 AS loss_cost
 FROM expiry_demo.lots
 UNION ALL
 SELECT '過期',qty,qty*price,0,qty*cost
 FROM expiry_demo.lots_2026_12
 UNION ALL
 SELECT '過期',qty,qty*price,0,qty*cost
 FROM expiry_demo.expired
)
SELECT category,sum(qty) AS qty,
 sum(original_value) AS original_value,
 sum(reduction) AS reduction,
 sum(loss_cost) AS loss_cost
FROM report
GROUP BY category
ORDER BY category;
```

阿哲說：「彙總仍在販售的原價與促銷茶葉，以及兩處保存的過期茶葉。過期損失依成本計算。」

```
 category | qty | original_value | reduction | loss_cost 
----------+-----+----------------+-----------+-----------
 促銷     |  15 |           3240 |       884 |         0
 原價     |   3 |            900 |         0 |         0
 過期     |   9 |           1280 |         0 |       840
(3 rows)
```

老周說：「促銷茶葉共 15 包，若全部售出，比原價少收 884 元。過期茶葉共 9 包，依成本計算損失 840 元。」

```
COPY (
 SELECT lot,tea,qty,expires,price,discount,
 price*(100-discount)/100 AS sale_price
 FROM expiry_demo.lots
 WHERE discount!=0
 ORDER BY expires,lot
) TO STDOUT WITH (FORMAT csv, HEADER);
```

淑芬說：「匯出有折扣的茶葉，提供門市更新促銷標價。」

```
lot,tea,qty,expires,price,discount,sale_price
L04,茉莉茶,5,2027-01-13,200,50,100
L05,白茶,4,2027-01-22,200,30,140
L06,普洱茶,6,2027-02-03,240,10,216
```

阿哲說：「匯出了三批促銷茶葉，茉莉茶、白茶和普洱茶的促銷價分別是 100、140 和 216 元。」

## 第六階段：退回交易並確認原有資料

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
SELECT to_regnamespace('expiry_demo') IS NULL AS demo_removed;
```

阿哲說：「確認演練用的結構描述。」

```
 demo_removed 
--------------
 t
(1 row)
```

老周說：「結果是 t，expiry_demo 和裡面的分割表都已經不在了。」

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

淑芬說：「這次有三批茶葉參加促銷，過期茶葉共損失 840 元。卸下的 12 月分割區仍保留資料，方便核對損失。」

阿哲說：「整個月份都過期時，可以直接卸下該分割區；同一個月只有部分批次過期，就只移出那些批次。」

老周說：「今天的演練已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面。

![第一百九十九篇終端機畫面：綜合演練十三：茶葉保存期限與促銷安排](/images/posts/pg-183-integrated-tea-expiry-promotions/terminal.png)
