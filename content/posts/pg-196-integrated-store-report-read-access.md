---
title: "綜合演練二十六：門市報表的唯讀權限"
date: 2026-12-29T11:00:43+08:00
draft: false
tags: ["輕鬆技術文章", "PostgreSQL", "綜合演練", "權限", "資料列層級安全性", "門市報表"]
categories: ["輕鬆技術文章"]
series: ["輕鬆技術文章"]
summary: "用群組角色集中管理門市報表的唯讀權限，以欄位權限隱藏成本，用資料列層級安全性限制各門市只能查看自己的資料，並在收回臨時支援權限後稽核。演練結束後退回整個交易。"
---

上一篇：[綜合演練二十五：門市查詢變慢的索引檢查](/posts/pg-195-integrated-store-query-index-check/)

# 綜合演練二十六：門市報表的唯讀權限

淑芬說：「我想讓各門市查看自己的銷售報表，但不能看到成本或其他門市的資料，臨時支援人員用完權限後也要收回。」

阿哲說：「我們用一個群組角色集中授予欄位讀取權限，再用資料列層級安全性區分門市，最後切換不同角色逐一驗證。」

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
sudo -u postgres psql -d island_light
```

老周說：「平常連線的身分不能建立角色，這次用 postgres 進入資料庫。」

```
psql (19.0 (Debian 19.0-2.pgdg13+1))
Type "help" for help.
```

淑芬說：「連上了，是 PostgreSQL 19.0。這次使用具有超級使用者權限的 postgres。」

## 第一階段：建立門市報表與示範角色

相關文章：[用角色和權限限制誰能讀寫資料表](/posts/pg-64-privileges/)、[用 schema 把資料表分開放](/posts/pg-43-schema/)、[先改看看，再決定留下或撤回](/posts/pg-08-transaction/)

```
BEGIN;
```

阿哲說：「開始一個交易，門市報表、示範角色和權限最後會全部退回。」

```
BEGIN
```

```
CREATE SCHEMA sr;
```

```
CREATE SCHEMA
```

```
CREATE TABLE sr.sales (
 id integer PRIMARY KEY,
 store text NOT NULL,
 item text NOT NULL,
 revenue integer NOT NULL,
 cost integer NOT NULL
);
```

老周說：「建立門市銷售報表，營業額和成本的單位都是元。」

```
CREATE TABLE
```

```
INSERT INTO sr.sales VALUES
 (1,'台北車站店','阿里山烏龍茶',3000,1800),
 (2,'台北車站店','日月潭紅茶',2600,1500),
 (3,'台中車站店','桂花烏龍',3400,2000),
 (4,'台中車站店','阿里山烏龍茶',1500,900);
```

淑芬說：「加入台北車站店和台中車站店各兩款茶品的銷售資料。」

```
INSERT 0 4
```

```
CREATE ROLE sr_readers NOLOGIN;
```

阿哲說：「建立不能登入的群組角色，集中管理共同的報表讀取權限。」

```
CREATE ROLE
```

```
CREATE ROLE sr_taipei NOLOGIN;
```

老周說：「建立台北車站店使用的示範角色。」

```
CREATE ROLE
```

```
CREATE ROLE sr_taichung NOLOGIN;
```

淑芬說：「建立台中車站店使用的示範角色。」

```
CREATE ROLE
```

```
CREATE ROLE sr_support NOLOGIN;
```

阿哲說：「建立臨時支援用的示範角色。這些角色都不能登入，這次在交易中切換身分來測試。」

```
CREATE ROLE
```

```
GRANT sr_readers TO sr_taipei,sr_taichung,sr_support;
```

老周說：「把三個示範角色加入讀取報表的群組。」

```
GRANT ROLE
```

```
GRANT USAGE ON SCHEMA sr TO sr_readers;
```

淑芬說：「允許群組使用 sr 結構描述。」

```
GRANT
```

```
GRANT SELECT ON sr.sales TO sr_readers;
```

阿哲說：「先模擬原本開放整張報表的狀態。」

```
GRANT
```

```
SET ROLE sr_taipei;
```

老周說：「切換成台北車站店的角色。」

```
SET
```

```
SELECT store,item,revenue,cost
FROM sr.sales
ORDER BY id;
```

淑芬說：「查看原本的權限能讀到哪些內容。」

```
   store    |     item     | revenue | cost 
------------+--------------+---------+------
 台北車站店 | 阿里山烏龍茶 |    3000 | 1800
 台北車站店 | 日月潭紅茶   |    2600 | 1500
 台中車站店 | 桂花烏龍     |    3400 | 2000
 台中車站店 | 阿里山烏龍茶 |    1500 |  900
(4 rows)
```

阿哲說：「原本開放整張表時，台北車站店的角色能看到兩家門市的四筆資料，也能看到成本。」

```
RESET ROLE;
```

```
RESET
```

## 第二階段：限制欄位與各門市的資料列

相關文章：[用角色和權限限制誰能讀寫資料表](/posts/pg-64-privileges/)、[用資料列層級安全性限制角色只能看到部分資料](/posts/pg-65-row-security/)

```
REVOKE SELECT ON sr.sales FROM sr_readers;
```

老周說：「收回整張表的讀取權限，重新設定門市需要的欄位。」

```
REVOKE
```

```
GRANT SELECT (id,store,item,revenue)
 ON sr.sales TO sr_readers;
```

淑芬說：「只開放編號、門市、品項和營業額，不開放成本。」

```
GRANT
```

```
ALTER TABLE sr.sales
 ENABLE ROW LEVEL SECURITY;
```

阿哲說：「開啟資料列層級安全性。」

```
ALTER TABLE
```

```
SET ROLE sr_taipei;
```

```
SET
```

```
SELECT store,item,revenue
FROM sr.sales
ORDER BY id;
```

老周說：「尚未建立政策時，先用台北車站店的角色查詢。」

```
 store | item | revenue 
-------+------+---------
(0 rows)
```

淑芬說：「結果是 0 筆。開啟資料列層級安全性後，如果還沒有政策，一般角色看不到任何資料列。」

```
RESET ROLE;
```

```
RESET
```

```
CREATE POLICY taipei_sales ON sr.sales
 FOR SELECT TO sr_taipei
 USING (store='台北車站店');
```

阿哲說：「讓台北車站店只能讀取自己的銷售資料。」

```
CREATE POLICY
```

```
CREATE POLICY taichung_sales ON sr.sales
 FOR SELECT TO sr_taichung
 USING (store='台中車站店');
```

老周說：「讓台中車站店只能讀取自己的銷售資料。」

```
CREATE POLICY
```

```
CREATE POLICY support_sales ON sr.sales
 FOR SELECT TO sr_support
 USING (store='台北車站店');
```

淑芬說：「臨時支援只負責台北車站店，也只開放這家門市。」

```
CREATE POLICY
```

## 第三階段：切換門市角色驗證讀取範圍

相關文章：[用資料列層級安全性限制角色只能看到部分資料](/posts/pg-65-row-security/)、[加上供應商，再分組來看](/posts/pg-05-group-by/)

```
SET ROLE sr_taipei;
```

阿哲說：「開始逐一用示範角色驗證。超級使用者會略過資料列層級安全性；資料表擁有者預設也會略過，除非設定 FORCE ROW LEVEL SECURITY，但即使強制套用，超級使用者仍會略過。」

```
SET
```

```
SELECT current_user,store,sum(revenue) AS revenue
FROM sr.sales
GROUP BY store;
```

老周說：「查看台北車站店的營業額。」

```
 current_user |   store    | revenue 
--------------+------------+---------
 sr_taipei    | 台北車站店 |    5600
(1 row)
```

淑芬說：「台北車站店只看到自己的報表，營業額合計 5600 元。」

```
SELECT store,item,revenue
FROM sr.sales
WHERE store='台中車站店';
```

阿哲說：「台北車站店試著指定查詢台中車站店。」

```
 store | item | revenue 
-------+------+---------
(0 rows)
```

老周說：「即使指定台中車站店，也查不到任何資料。」

```
RESET ROLE;
```

```
RESET
```

```
SET ROLE sr_taichung;
```

淑芬說：「切換成台中車站店的角色。」

```
SET
```

```
SELECT current_user,store,sum(revenue) AS revenue
FROM sr.sales
GROUP BY store;
```

阿哲說：「用同樣的報表查詢台中車站店。」

```
 current_user |   store    | revenue 
--------------+------------+---------
 sr_taichung  | 台中車站店 |    4900
(1 row)
```

老周說：「同一句報表查詢換成台中車站店的角色後，只顯示台中車站店，營業額合計 4900 元。」

```
RESET ROLE;
```

```
RESET
```

```
SELECT current_user,count(*) AS all_rows
FROM sr.sales;
```

淑芬說：「回到原本的 postgres 身分，查看全部資料的筆數。」

```
 current_user | all_rows 
--------------+----------
 postgres     |        4
(1 row)
```

阿哲說：「postgres 是超級使用者，略過了資料列政策，所以看到全部 4 筆。」

## 第四階段：確認無法讀取成本或修改報表

相關文章：[用角色和權限限制誰能讀寫資料表](/posts/pg-64-privileges/)、[交易裡先記一個位置，出錯只退回那一段](/posts/pg-09-savepoint/)

```
SET ROLE sr_taichung;
```

老周說：「再用台中車站店的角色測試不允許的操作。」

```
SET
```

```
SAVEPOINT before_cost;
```

```
SAVEPOINT
```

```
SELECT item,cost FROM sr.sales;
```

淑芬說：「試著讀取成本。」

```
ERROR:  permission denied for table sales
```

阿哲說：「讀取成本被拒絕了，因為群組沒有 cost 欄位的讀取權限。」

```
ROLLBACK TO SAVEPOINT before_cost;
```

```
ROLLBACK
```

```
SAVEPOINT before_write;
```

```
SAVEPOINT
```

```
UPDATE sr.sales
SET revenue=0
WHERE id=3;
```

老周說：「試著修改自己門市的營業額。」

```
ERROR:  permission denied for table sales
```

淑芬說：「修改營業額也被拒絕了。台中車站店雖然能看到自己的資料，仍然不能修改。」

```
ROLLBACK TO SAVEPOINT before_write;
```

```
ROLLBACK
```

```
RESET ROLE;
```

```
RESET
```

## 第五階段：結束臨時支援並稽核權限

相關文章：[用角色和權限限制誰能讀寫資料表](/posts/pg-64-privileges/)

```
SET ROLE sr_support;
```

阿哲說：「臨時支援結束前，確認支援角色目前能看到的資料。」

```
SET
```

```
SELECT current_user,id,store
FROM sr.sales
ORDER BY id;
```

```
 current_user | id |   store    
--------------+----+------------
 sr_support   |  1 | 台北車站店
 sr_support   |  2 | 台北車站店
(2 rows)
```

老周說：「臨時支援角色目前能看到台北車站店的 2 筆資料。」

```
RESET ROLE;
```

```
RESET
```

```
REVOKE sr_readers FROM sr_support;
```

淑芬說：「支援工作結束，把支援角色移出報表群組，收回共同的讀取權限。」

```
REVOKE ROLE
```

```
SET ROLE sr_support;
```

```
SET
```

```
SAVEPOINT before_support_check;
```

```
SAVEPOINT
```

```
SELECT id,store FROM sr.sales;
```

阿哲說：「再次用支援角色讀取報表。」

```
ERROR:  permission denied for schema sr
LINE 1: SELECT id,store FROM sr.sales;
                             ^
```

老周說：「移出群組後，支援角色連 sr 結構描述都不能使用，查詢被拒絕了。」

```
ROLLBACK TO SAVEPOINT before_support_check;
```

```
ROLLBACK
```

```
RESET ROLE;
```

```
RESET
```

```
DROP POLICY support_sales ON sr.sales;
```

淑芬說：「同時移除臨時支援使用的政策。」

```
DROP POLICY
```

```
SELECT r.rolname,
 pg_has_role(r.rolname,'sr_readers','USAGE')
   AS in_group,
 has_table_privilege
   (r.rolname,'sr.sales','SELECT') AS all_cols,
 has_column_privilege
   (r.rolname,'sr.sales','revenue','SELECT')
   AS revenue,
 has_column_privilege
   (r.rolname,'sr.sales','cost','SELECT') AS cost,
 has_table_privilege
   (r.rolname,'sr.sales','UPDATE') AS can_update
FROM pg_roles AS r
WHERE r.rolname IN
 ('sr_taipei','sr_taichung','sr_support')
ORDER BY r.rolname;
```

阿哲說：「稽核三個角色的群組成員資格，以及讀取和修改權限。」

```
   rolname   | in_group | all_cols | revenue | cost | can_update 
-------------+----------+----------+---------+------+------------
 sr_support  | f        | f        | f       | f    | f
 sr_taichung | t        | f        | t       | f    | f
 sr_taipei   | t        | f        | t       | f    | f
(3 rows)
```

老周說：「兩家門市仍屬於報表群組，能讀取營業額，不能讀取成本或修改資料。all_cols 是 f，表示沒有整張表的讀取權限。支援角色的權限全部是 f。」

```
SELECT policyname,roles,cmd,qual
FROM pg_policies
WHERE schemaname='sr'
ORDER BY policyname;
```

淑芬說：「稽核仍在使用的資料列政策。」

```
   policyname   |     roles     |  cmd   |             qual             
----------------+---------------+--------+------------------------------
 taichung_sales | {sr_taichung} | SELECT | (store = '台中車站店'::text)
 taipei_sales   | {sr_taipei}   | SELECT | (store = '台北車站店'::text)
(2 rows)
```

阿哲說：「只剩下台北和台中的兩條讀取政策，臨時支援的政策已經移除。」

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
SELECT
 to_regnamespace('sr') IS NULL AS schema_removed,
 (SELECT count(*) FROM pg_roles
  WHERE rolname IN ('sr_readers','sr_taipei',
   'sr_taichung','sr_support')) AS demo_roles;
```

阿哲說：「確認示範結構描述和四個示範角色都已移除。」

```
 schema_removed | demo_roles 
----------------+------------
 t              |          0
(1 row)
```

老周說：「schema_removed 是 t，demo_roles 是 0，示範結構描述和四個示範角色都已移除。」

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

淑芬說：「欄位權限決定能讀哪些欄位，資料列政策決定能讀哪些資料列，群組角色讓共同權限比較容易一起授予和收回。」

阿哲說：「稽核時除了查看權限清單，也要用實際受限的角色測試讀取和寫入，才能確認門市真正能做什麼。」

老周說：「今天的演練資料和示範角色已經退回，purchase 和 vendor 沒有改變。」

下面是實際在終端機跑過的畫面，記錄門市報表權限的設定、驗證、稽核和退回。

![第二百一十二篇終端機畫面：綜合演練二十六：門市報表的唯讀權限](/images/posts/pg-196-integrated-store-report-read-access/terminal.png)
