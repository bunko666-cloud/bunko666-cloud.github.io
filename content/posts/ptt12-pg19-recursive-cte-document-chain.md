---
title: "PTT 真實問題 × PG 19（十二）：從付款單一路往回找所有相關單據——WITH RECURSIVE 走單據鏈、防環與重複計算"
date: 2026-12-14T13:23:51+08:00
draft: false
categories: ["資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "SQL", "PTT", "遞迴查詢", "WITH RECURSIVE", "CYCLE", "ERP", "單據鏈"]
description: "ERP 的單據鏈：從付款單找應付憑單，再找請購、採購、進貨。用 WITH RECURSIVE 向上、向下走，帶出路徑與深度；分批進貨又合併開票造成的重複路徑與 UNION／UNION ALL；PG 14 起的 SEARCH 與 CYCLE；環與無窮遞迴的防護；數量加總為什麼會重複算；根與葉；閉包表與 ltree。全部在 PostgreSQL 19.0 實測。"
cover:
  image: "/images/posts/ptt12-pg19-recursive-cte-document-chain/ptt12-hero.png"
  alt: "單據鏈：請購、採購、進貨、憑單、付款，以及一條不該存在的回指"
---

> **PTT 真實問題 × PG 19** 系列第 12 篇，也是這個系列的最後一篇。這個系列從 PTT Database 板挑真實的發問，在 PostgreSQL 19.0 上照原樣重現、驗證，再整理成能直接用的寫法。
> 這一篇的原文：[鼎新ERP查詢相關單據](https://www.ptt.cc/bbs/Database/M.1746455792.A.D20.html)。
> 前幾篇：[（一）同交易 DELETE 後 INSERT 唯一鍵衝突](/posts/ptt01-pg19-delete-insert-unique-violation/)、[（二）LEFT JOIN 的條件放 ON 還是 WHERE](/posts/ptt02-pg19-left-join-on-vs-where/)、[（三）GROUP BY 的不確定性](/posts/ptt03-pg19-group-by-nondeterminism/)、[（四）每組取前 N 筆](/posts/ptt04-pg19-top-n-per-group/)、[（五）用 LAG 找出變化](/posts/ptt05-pg19-lag-change-detection/)、[（六）連續區段與 NULL 往下填](/posts/ptt06-pg19-gaps-islands-fill-down/)、[（七）行列轉置](/posts/ptt07-pg19-pivot-filter-crosstab/)、[（八）區間重疊與 EXCLUDE](/posts/ptt08-pg19-range-overlap-exclude/)、[（九）假日期與年資](/posts/ptt09-pg19-fake-dates-seniority/)、[（十）狀態優先順序](/posts/ptt10-pg19-status-priority/)、[（十一）HAVING 條件式計數](/posts/ptt11-pg19-having-conditional-count/)。

## 月底對帳：這張付款單，到底是為了什麼買的？

小陳在一家製造業公司的財務部。月底對帳，老闆指著一張付款單問：「這筆錢，對應的是哪幾張進貨？當初是誰請購的？」

ERP 的查詢畫面一次只看一張單據：點開付款單，看到兩張應付憑單；點進憑單，看到進貨單；再點進進貨單，看到採購單；再往上，才是請購單。每一層都可能分成好幾張，點到第四層，小陳已經記不得剛才看過哪一張了。他把單號一個一個抄到 Excel 裡，抄了一個小時。

小陳在 PTT 發文問：能不能寫一個 SQL，從付款單一路往回找，把所有相關單據一次找齊？原作者的做法是「先查第一層，拿結果當條件查第二層，一直查到沒有為止」，他想知道有沒有更好的方法。

有。這種「沿著關聯，一層一層往下走（或往上走），走到沒有為止」的問題，SQL 有專門的語法：**遞迴查詢（¦WITH RECURSIVE¦）**。不過單據鏈有幾個地方很容易寫錯：同一張單據可能有好幾條路徑、資料裡可能有環、加總數量會重複算。這一篇把這些都在 PostgreSQL 19.0 上跑一遍。

## 先看結論（白話版）

1. **一個 ¦WITH RECURSIVE¦ 就夠了**：一段「起點」，加一段「自己引用自己的遞迴段」，往下走或往上走只差在 ¦parent_id¦ 與 ¦child_id¦ 對調。這兩個欄位各要一個索引。
2. **單據鏈是「有向圖」，不是樹**：分批進貨、合併開票，會讓同一張單據有好幾條路徑。大表上，沿路徑走出 198,536 列，真正不重複的（請購單, 單據）配對只有 163,922 個。
3. **用 ¦UNION¦ 去重，遞迴裡只能放單號**。多放 ¦depth¦ 或 ¦path¦，去重就失效；只放單號的 ¦UNION¦ 同時也是「已拜訪集合」，遇到環也會自己停下來。
4. **沿著路徑加總數量，會重複算**：小資料上 100 變成 200；大表上，「進貨後未開票」的合計是 -793,644，正確答案是 155,172，有 9,000 張採購單算錯。出現負數就是警訊。
5. **資料裡可能有環**。沒有防護的遞迴不會自己停，而且列數會加倍成長。PG 14 起的 ¦CYCLE¦ 子句、只放單號的 ¦UNION¦、深度上限，都能擋住；測試時請設好 ¦statement_timeout¦。
6. **¦SEARCH DEPTH FIRST／BREADTH FIRST¦ 只管排序，不去重**；在 19.0 上與 ¦CYCLE¦ 可以一起用。
7. **六種做法互相比對**（逐層 JOIN、遞迴 UNION、UNION ALL 加 DISTINCT、CYCLE、閉包表、反方向往上）：在 163,922 個配對上，結果完全一致（互相 ¦EXCEPT¦ 兩個方向都是 0）。
8. **預先算好的閉包表**這份資料約 17 MB，可以取代遞迴；但物化路徑與 ¦ltree¦ 只適合樹，單據鏈是有向圖，不適合。

![單據鏈：請購、採購、進貨、憑單、付款，以及一條不該存在的回指](/images/posts/ptt12-pg19-recursive-cte-document-chain/ptt12-hero.png)

---

## 一、原貼：從付款單一路往回找

原文描述的需求很直接：

- 從**付款單**的單身，找出所有相關的**應付憑單**；
- 從應付憑單的單身，找出所有相關的**請購單**；
- 從請購單的單身，找出所有相關的**採購單**；
- 從採購單的單身，找出所有相關的**進貨單**。

原作者的做法，是把第一個查詢的結果當成條件，再查下一層，一直做到找不到新單據為止。他想問的是：有沒有更好的方法？

回覆有兩類：一類是「用 ETL 或排程把單據之間的關係另外存一張表，空間換時間」，另一類是「定時掃描、整理成關係表，再用預存程序查」。這兩個方向都沒有錯，這一篇會把它們放在最後比較（第十節）；但在那之前，先看 SQL 本身能做到什麼：**單據之間的關聯本來就是一張「誰接在誰後面」的表，沿著這張表一層一層往下或往上走，正是遞迴查詢（`WITH RECURSIVE`）的工作。**

原文沒有貼表結構。ERP 的單據通常是在單身記「來源單別、來源單號」，我們把它抽象成兩張表：

- `demo_doc`：每張單據一列，有單號與數量；
- `demo_link`：每個「上一張 → 下一張」一列，附上這條關聯帶過去的數量。

單號前綴代表單據種類：PR 請購單、PO 採購單、GR 進貨單、RT 進貨退回單、AP 應付憑單、PAY 付款單。資料刻意做成真實會遇到的樣子：

- **一張採購單分兩次進貨**（PO-1 → GR-1、GR-2）；
- **兩次進貨合併開成一張憑單**（GR-1、GR-2 → AP-1）；
- **兩張請購單合併成一張採購單**（PR-B、PR-C → PO-2）；
- **進貨後又退回一部分**（GR-3 → RT-1）；
- **憑單還沒付款**（AP-2 沒有付款單）；
- **一張完全孤立的請購單**（PR-Z）。

```sql
CREATE TABLE demo_doc (doc_id text PRIMARY KEY, qty numeric NOT NULL);
CREATE TABLE demo_link (
  parent_id text NOT NULL REFERENCES demo_doc,
  child_id  text NOT NULL REFERENCES demo_doc,
  qty       numeric NOT NULL,
  PRIMARY KEY (parent_id, child_id)
);
CREATE INDEX ON demo_link (child_id);

INSERT INTO demo_doc VALUES
 ('PR-A',100),('PR-B',60),('PR-C',40),('PR-Z',20),
 ('PO-1',100),('PO-2',100),
 ('GR-1',60),('GR-2',40),('GR-3',80),('RT-1',10),
 ('AP-1',100),('AP-2',70),('PAY-1',100);
INSERT INTO demo_link VALUES
 ('PR-A','PO-1',100),('PR-B','PO-2',60),('PR-C','PO-2',40),
 ('PO-1','GR-1',60),('PO-1','GR-2',40),('PO-2','GR-3',80),
 ('GR-3','RT-1',10),
 ('GR-1','AP-1',60),('GR-2','AP-1',40),('GR-3','AP-2',70),
 ('AP-1','PAY-1',100);
```

注意索引：向下走用 `parent_id` 找，向上走用 `child_id` 找，所以主鍵（parent_id, child_id）之外，要再補一個 `child_id` 的索引。

## 二、往上、往下：WITH RECURSIVE 的基本形

遞迴查詢有兩段，用 `UNION ALL` 接起來：**起點**（非遞迴的那段）和**遞迴段**（自己引用自己）。每一輪，遞迴段只看「上一輪新產生的列」，產生新列，直到某一輪沒有新列為止。

先做原文的需求：從付款單 PAY-1 往上找。同時記下**深度**（離起點幾層）和**路徑**（一路經過哪些單據）：

```sql
WITH RECURSIVE up AS (
  SELECT l.parent_id AS doc_id, 1 AS depth, ARRAY[l.child_id, l.parent_id] AS path
  FROM demo_link l WHERE l.child_id = 'PAY-1'
  UNION ALL
  SELECT l.parent_id, up.depth + 1, up.path || l.parent_id
  FROM up JOIN demo_link l ON l.child_id = up.doc_id
)
SELECT doc_id, depth, path FROM up ORDER BY depth, path;
```

```text
 doc_id | depth |            path
--------+-------+-----------------------------
 AP-1   |     1 | {PAY-1,AP-1}
 GR-1   |     2 | {PAY-1,AP-1,GR-1}
 GR-2   |     2 | {PAY-1,AP-1,GR-2}
 PO-1   |     3 | {PAY-1,AP-1,GR-1,PO-1}
 PO-1   |     3 | {PAY-1,AP-1,GR-2,PO-1}
 PR-A   |     4 | {PAY-1,AP-1,GR-1,PO-1,PR-A}
 PR-A   |     4 | {PAY-1,AP-1,GR-2,PO-1,PR-A}
```

結果裡 **PO-1 與 PR-A 各出現了兩次**：路徑是 PAY-1 → AP-1 → GR-1 → PO-1，以及 PAY-1 → AP-1 → GR-2 → PO-1。因為 PO-1 分兩次進貨、再合併開成一張憑單，從憑單往回走就有兩條路都會回到 PO-1。單據只有一張，路徑卻有兩條，這是整篇的主線，後面會一再碰到。

往下走只是把 `parent_id` 與 `child_id` 對調。這次從請購單 PR-A 出發：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id, 0 AS depth, ARRAY['PR-A'] AS path
  UNION ALL
  SELECT l.child_id, down.depth + 1, down.path || l.child_id
  FROM down JOIN demo_link l ON l.parent_id = down.doc_id
)
SELECT doc_id, depth, path FROM down ORDER BY depth, path;
```

```text
 doc_id | depth |            path
--------+-------+-----------------------------
 PR-A   |     0 | {PR-A}
 PO-1   |     1 | {PR-A,PO-1}
 GR-1   |     2 | {PR-A,PO-1,GR-1}
 GR-2   |     2 | {PR-A,PO-1,GR-2}
 AP-1   |     3 | {PR-A,PO-1,GR-1,AP-1}
 AP-1   |     3 | {PR-A,PO-1,GR-2,AP-1}
 PAY-1  |     4 | {PR-A,PO-1,GR-1,AP-1,PAY-1}
 PAY-1  |     4 | {PR-A,PO-1,GR-2,AP-1,PAY-1}
```

AP-1、PAY-1 各出現兩次，原因同上，方向相反。

## 三、UNION 與 UNION ALL：去重要看「比較哪些欄位」

很自然的想法是：把 `UNION ALL` 換成 `UNION`，讓重複的單據自動消失。可以，但有一個陷阱：**`UNION` 比較的是整列，你多放了 `depth` 或 `path`，兩條路徑就不再相同，去重等於沒做。**

三個寫法放在一起看：

```sql
-- 只放 doc_id：真的去重
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION
  SELECT l.child_id FROM down JOIN demo_link l ON l.parent_id = down.doc_id
)
SELECT doc_id FROM down ORDER BY doc_id;

-- 多放一個 depth：同一張單據的兩條路徑 depth 相同，所以還是會去重（碰巧）
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id, 0 AS depth
  UNION
  SELECT l.child_id, down.depth + 1 FROM down JOIN demo_link l ON l.parent_id = down.doc_id
)
SELECT doc_id, depth FROM down ORDER BY depth, doc_id;

-- UNION ALL：每條路徑一列，用 count 看各單據有幾條路
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id, 0 AS depth
  UNION ALL
  SELECT l.child_id, down.depth + 1 FROM down JOIN demo_link l ON l.parent_id = down.doc_id
)
SELECT doc_id, count(*) AS paths, min(depth) AS min_depth, max(depth) AS max_depth
FROM down GROUP BY doc_id ORDER BY min(depth), doc_id;
```

```text
 doc_id
--------
 AP-1
 GR-1
 GR-2
 PAY-1
 PO-1
 PR-A

 doc_id | depth
--------+-------
 PR-A   |     0
 PO-1   |     1
 GR-1   |     2
 GR-2   |     2
 AP-1   |     3
 PAY-1  |     4

 doc_id | paths | min_depth | max_depth
--------+-------+-----------+-----------
 PR-A   |     1 |         0 |         0
 PO-1   |     1 |         1 |         1
 GR-1   |     1 |         2 |         2
 GR-2   |     1 |         2 |         2
 AP-1   |     2 |         3 |         3
 PAY-1  |     2 |         4 |         4
```

第二個查詢加了 `depth` 還是去重成功，只是因為這份資料裡，兩條路徑到達同一張單據時深度剛好相同。只要有一條路徑比較長（例如某張單據可以從 PO 直接開憑單，也可以經過進貨再開憑單），同一張單據就會帶著不同的 depth 各留一列。**要做「看過就不再走」的去重，遞迴裡只能放單號（以及你要識別的起點），不要放 depth、path 這類會因路徑而不同的欄位。**

另外，只放 `doc_id` 的 `UNION` 還有一個副作用：它同時也是「已拜訪集合」，所以**遇到環也會自己停下來**（第六節會用到）。代價是你拿不到路徑和深度。

![同一張單據兩條路：UNION、UNION ALL 與數量加總](/images/posts/ptt12-pg19-recursive-cte-document-chain/ptt12-paths.png)

## 四、往上又往下：一張單據的「所有相關單據」

原文真正想要的，其實不是單一方向，而是「這張單據牽涉到的所有單據」。把連結當成**沒有方向**的邊，用 `UNION`（只放 doc_id）當作已拜訪集合，從任何一張單據出發，都會走遍它所在的整個連通群：

```sql
WITH RECURSIVE rel AS (
  SELECT 'GR-1'::text AS doc_id
  UNION
  SELECT CASE WHEN l.parent_id = rel.doc_id THEN l.child_id ELSE l.parent_id END
  FROM rel JOIN demo_link l ON rel.doc_id IN (l.parent_id, l.child_id)
)
SELECT doc_id FROM rel ORDER BY doc_id;

WITH RECURSIVE rel AS (
  SELECT 'RT-1'::text AS doc_id
  UNION
  SELECT CASE WHEN l.parent_id = rel.doc_id THEN l.child_id ELSE l.parent_id END
  FROM rel JOIN demo_link l ON rel.doc_id IN (l.parent_id, l.child_id)
)
SELECT doc_id FROM rel ORDER BY doc_id;
```

```text
 doc_id
--------
 AP-1
 GR-1
 GR-2
 PAY-1
 PO-1
 PR-A

 doc_id
--------
 AP-2
 GR-3
 PO-2
 PR-B
 PR-C
 RT-1
```

從 GR-1 出發找到 PR-A、PO-1、GR-1、GR-2、AP-1、PAY-1；從退貨單 RT-1 出發，找到的是另一群：PR-B、PR-C、PO-2、GR-3、RT-1、AP-2。兩群互不相干。

這個寫法有一個要提防的地方：**如果有一張「樞紐單據」把很多單據串在一起（例如一張很大的總括採購單），整個群會變得非常大。** 實務上建議加上深度上限，或限定單據種類。

## 五、SEARCH：讓結果按深度優先或廣度優先排好

PostgreSQL 14 起，遞迴查詢可以直接加 `SEARCH` 子句，不用自己維護路徑陣列來排序。`DEPTH FIRST` 是一條路走到底再回頭（適合畫成縮排的樹），`BREADTH FIRST` 是一層一層來：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-B'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link l ON l.parent_id = down.doc_id
) SEARCH DEPTH FIRST BY doc_id SET ord
SELECT doc_id, ord FROM down ORDER BY ord;

WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link l ON l.parent_id = down.doc_id
) SEARCH BREADTH FIRST BY doc_id SET ord
SELECT doc_id, ord FROM down ORDER BY ord;
```

```text
 doc_id |              ord
--------+-------------------------------
 PR-B   | {(PR-B)}
 PO-2   | {(PR-B),(PO-2)}
 GR-3   | {(PR-B),(PO-2),(GR-3)}
 AP-2   | {(PR-B),(PO-2),(GR-3),(AP-2)}
 RT-1   | {(PR-B),(PO-2),(GR-3),(RT-1)}

 doc_id |    ord
--------+-----------
 PR-A   | (0,PR-A)
 PO-1   | (1,PO-1)
 GR-1   | (2,GR-1)
 GR-2   | (2,GR-2)
 AP-1   | (3,AP-1)
 AP-1   | (3,AP-1)
 PAY-1  | (4,PAY-1)
 PAY-1  | (4,PAY-1)
```

`ord` 欄位在深度優先時是「一路走來的路徑」，在廣度優先時是「（層數, 單號）」。PG 19.0 上兩種都能用，結果和預期一致。注意 PR-A 那一個查詢，AP-1 與 PAY-1 仍然各出現兩次：`SEARCH` 只管排序，**不管去重**。

## 六、環：資料錯了，遞迴就停不下來

單據鏈理論上不會有環，但資料會出錯：手 key 錯單號、用「複製單據」功能時把來源指到自己的下游、改單之後忘了清掉舊關聯。只要有一條錯誤的關聯，**遞迴就不會有「沒有新列」的那一輪**。

我們故意做一份錯誤資料：把應付憑單 AP-1 錯誤地「回指」到採購單 PO-1，形成 PO-1 → GR → AP-1 → PO-1 的環：

```sql
CREATE TABLE demo_link_bad AS SELECT * FROM demo_link;
ALTER TABLE demo_link_bad ADD PRIMARY KEY (parent_id, child_id);
CREATE INDEX ON demo_link_bad (child_id);
INSERT INTO demo_link_bad VALUES ('AP-1', 'PO-1', 0);
```

**沒有防護的遞迴不會自己停。** 它會不斷產生新列，把結果寫進暫存檔，直到磁碟被填滿（我們在測試機上實際遇過一次：一個寫錯的檢查查詢沒有設逾時，把暫存空間吃光，查詢被中止後空間才還回來）。所以以下每個會「可能跑不完」的示範，都先設了安全網；**請你自己試的時候也一樣**：

- `SET LOCAL statement_timeout = '…'`：超過時間就中止；
- `SET LOCAL temp_file_limit = '…'`：暫存檔超過大小就中止（需要超級使用者權限）；
- 把可能出錯的查詢包在 `SAVEPOINT` 裡，出錯後 `ROLLBACK TO` 回來，交易還能繼續。

![一條錯誤的回指與五種保護](/images/posts/ptt12-pg19-recursive-cte-document-chain/ptt12-cycle.png)

### 保護一：外層 LIMIT

遞迴查詢是「按需取用」的：外層只要拿夠列數，後面的就不會再算。所以只想瞄一眼時，加 `LIMIT` 不會卡住，而且能看到錯誤的樣子：PO-1 在深度 4 又出現了，接著 GR-1 在深度 5 再來一次：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id, 0 AS depth
  UNION ALL
  SELECT l.child_id, down.depth + 1 FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
)
SELECT doc_id, depth FROM down LIMIT 12;
```

```text
 doc_id | depth
--------+-------
 PR-A   |     0
 PO-1   |     1
 GR-1   |     2
 GR-2   |     2
 AP-1   |     3
 AP-1   |     3
 PAY-1  |     4
 PAY-1  |     4
 PO-1   |     4
 PO-1   |     4
 GR-1   |     5
 GR-1   |     5
```

### 保護二：逾時（沒有 LIMIT、要算完整結果時的最後防線）

```sql
SAVEPOINT guard;
SET LOCAL statement_timeout = '300ms';
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
)
SELECT count(*) FROM down;
ROLLBACK TO guard;
```

```text
ERROR:  57014: canceling statement due to statement timeout
```

錯誤代碼 57014 就是被逾時擋下來。要注意的是，這個環還會讓列數**加倍成長**：PO-1 有兩條路到 AP-1，每繞一圈，路徑數就乘以二，所以它不是慢慢爬，而是爆炸，逾時要設得短。

### 保護三：深度上限

在遞迴段加 `WHERE depth < N`。簡單、在所有版本都能用，但它是「走到上限才停」，環上的單據會被重複走到上限為止：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id, 0 AS depth
  UNION ALL
  SELECT l.child_id, down.depth + 1 FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
  WHERE down.depth < 8
)
SELECT depth, count(*) AS rows, count(DISTINCT doc_id) AS docs FROM down GROUP BY depth ORDER BY depth;
```

```text
 depth | rows | docs
-------+------+------
     0 |    1 |    1
     1 |    1 |    1
     2 |    2 |    2
     3 |    2 |    1
     4 |    4 |    2
     5 |    4 |    2
     6 |    4 |    1
     7 |    8 |    2
     8 |    8 |    2
```

每繞一圈（三層），列數就加倍（1、1、2、2、4、4、4、8、8）。上限設 8 還能忍受，設成 30 就是 2 的十次方等級。上限要設成「正常單據鏈最長有幾層」，不要隨便寫大數字。

### 保護四：CYCLE 子句（PG 14 起）

`CYCLE doc_id SET is_cycle USING path` 的意思是：「如果某一列的 `doc_id` 已經出現在這條路徑上，就把 `is_cycle` 標成真，並且**不要再從這一列往下走**。」路徑由 PostgreSQL 自己維護：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT doc_id, is_cycle, path FROM down ORDER BY array_length(path, 1), path::text;
```

```text
 doc_id | is_cycle |                 path
--------+----------+---------------------------------------
 PR-A   | f        | {(PR-A)}
 PO-1   | f        | {(PR-A),(PO-1)}
 GR-1   | f        | {(PR-A),(PO-1),(GR-1)}
 GR-2   | f        | {(PR-A),(PO-1),(GR-2)}
 AP-1   | f        | {(PR-A),(PO-1),(GR-1),(AP-1)}
 AP-1   | f        | {(PR-A),(PO-1),(GR-2),(AP-1)}
 PAY-1  | f        | {(PR-A),(PO-1),(GR-1),(AP-1),(PAY-1)}
 PO-1   | t        | {(PR-A),(PO-1),(GR-1),(AP-1),(PO-1)}
 PAY-1  | f        | {(PR-A),(PO-1),(GR-2),(AP-1),(PAY-1)}
 PO-1   | t        | {(PR-A),(PO-1),(GR-2),(AP-1),(PO-1)}
```

兩列 PO-1 被標成 `t`，它們是「第二次回到 PO-1」，遞迴到此為止。注意 AP-1 出現兩次但**不是**環：兩條路徑各自走過 AP-1 一次，路徑上沒有重複的單據，所以不會被標記。環是「同一條路徑上重複」，不是「同一張單據被不同路徑碰到」。

只要不含環的結果，在外層篩掉 `is_cycle` 就好：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT doc_id, count(*) AS paths FROM down WHERE NOT is_cycle GROUP BY doc_id ORDER BY doc_id;
```

```text
 doc_id | paths
--------+-------
 AP-1   |     2
 GR-1   |     1
 GR-2   |     1
 PAY-1  |     2
 PO-1   |     1
 PR-A   |     1
```

### 保護五：第三節的 UNION（已拜訪集合）

只放 `doc_id` 的 `UNION` 本來就是「看過就不再走」，有環也一樣會停：

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION
  SELECT l.child_id FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
)
SELECT doc_id FROM down ORDER BY doc_id;
```

```text
 doc_id
--------
 AP-1
 GR-1
 GR-2
 PAY-1
 PO-1
 PR-A
```

### SEARCH 與 CYCLE 可以一起用，標記值也能自訂

```sql
WITH RECURSIVE down AS (
  SELECT 'PR-A'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link_bad l ON l.parent_id = down.doc_id
) SEARCH DEPTH FIRST BY doc_id SET ord
  CYCLE doc_id SET looped TO 'Y' DEFAULT 'N' USING route
SELECT doc_id, looped, ord FROM down ORDER BY ord;
```

```text
 doc_id | looped |                  ord
--------+--------+---------------------------------------
 PR-A   | N      | {(PR-A)}
 PO-1   | N      | {(PR-A),(PO-1)}
 GR-1   | N      | {(PR-A),(PO-1),(GR-1)}
 AP-1   | N      | {(PR-A),(PO-1),(GR-1),(AP-1)}
 PAY-1  | N      | {(PR-A),(PO-1),(GR-1),(AP-1),(PAY-1)}
 PO-1   | Y      | {(PR-A),(PO-1),(GR-1),(AP-1),(PO-1)}
 GR-2   | N      | {(PR-A),(PO-1),(GR-2)}
 AP-1   | N      | {(PR-A),(PO-1),(GR-2),(AP-1)}
 PAY-1  | N      | {(PR-A),(PO-1),(GR-2),(AP-1),(PAY-1)}
 PO-1   | Y      | {(PR-A),(PO-1),(GR-2),(AP-1),(PO-1)}
```

向上走也會遇到同一個環：

```sql
WITH RECURSIVE up AS (
  SELECT 'PO-1'::text AS doc_id
  UNION ALL
  SELECT l.parent_id FROM up JOIN demo_link_bad l ON l.child_id = up.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT doc_id, is_cycle, path FROM up ORDER BY array_length(path, 1), path::text;
```

```text
 doc_id | is_cycle |             path
--------+----------+-------------------------------
 PO-1   | f        | {(PO-1)}
 AP-1   | f        | {(PO-1),(AP-1)}
 PR-A   | f        | {(PO-1),(PR-A)}
 GR-1   | f        | {(PO-1),(AP-1),(GR-1)}
 GR-2   | f        | {(PO-1),(AP-1),(GR-2)}
 PO-1   | t        | {(PO-1),(AP-1),(GR-1),(PO-1)}
 PO-1   | t        | {(PO-1),(AP-1),(GR-2),(PO-1)}
```

### 順便做資料品質檢查：哪些單據在環上？

每張單據都當一次起點往下走，被 `CYCLE` 標記的單據就是「走回頭」的位置，也就是環上的單據：

```sql
WITH RECURSIVE walk AS (
  SELECT doc_id FROM demo_doc
  UNION ALL
  SELECT l.child_id FROM walk JOIN demo_link_bad l ON l.parent_id = walk.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT DISTINCT doc_id AS doc_on_cycle FROM walk WHERE is_cycle ORDER BY 1;
```

```text
 doc_on_cycle
--------------
 AP-1
 GR-1
 GR-2
 PO-1
```

PO-1、GR-1、GR-2、AP-1 四張單據，正是我們製造的那個環。PR-A 和 PAY-1 雖然連著環，但不在環上，所以不會出現。

## 七、數量：沿著路徑加總，會重複算

ERP 查單據鏈，最後通常是為了回答數量問題：「這張採購單還有多少沒到貨？到貨的有多少還沒開票？」

這裡有一個很容易踩的坑。想知道「從 PO-1 往下，應付憑單的數量加起來是多少」，用 `UNION ALL` 走完所有路徑再加總，AP-1 因為有兩條路徑，會被加兩次：

```sql
WITH RECURSIVE down AS (
  SELECT 'PO-1'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN demo_link l ON l.parent_id = down.doc_id
)
SELECT count(*) AS paths_reaching_ap, sum(d.qty) AS qty_by_path
FROM down JOIN demo_doc d USING (doc_id) WHERE d.doc_id LIKE 'AP-%';

WITH RECURSIVE down AS (
  SELECT 'PO-1'::text AS doc_id
  UNION
  SELECT l.child_id FROM down JOIN demo_link l ON l.parent_id = down.doc_id
)
SELECT count(*) AS docs_reaching_ap, sum(d.qty) AS qty_distinct
FROM down JOIN demo_doc d USING (doc_id) WHERE d.doc_id LIKE 'AP-%';
```

```text
 paths_reaching_ap | qty_by_path
-------------------+-------------
                 2 |         200

 docs_reaching_ap | qty_distinct
------------------+--------------
                1 |          100
```

沿路徑加總得到 200，單據去重後才是 100（採購數量就是 100，正確）。**要加總數量，先把「走得到哪些單據」去重成集合，再回頭對單據加總。**

如果只要問「每張採購單未進貨多少、進貨後還沒開票多少」，其實**不用遞迴**：只要一層一層看直接關聯就夠了。進貨量是 PO → GR 關聯的數量加總；已退貨是 GR → RT；已開票是 GR → AP：

```sql
SELECT po.doc_id AS po, po.qty AS ordered,
       coalesce(sum(g.qty), 0) AS received,
       po.qty - coalesce(sum(g.qty), 0) AS remaining_unreceived,
       coalesce(sum(g.qty), 0)
         - coalesce(sum(r.qty), 0)
         - coalesce(sum(a.qty), 0) AS received_not_invoiced
FROM demo_doc po
LEFT JOIN demo_link g ON g.parent_id = po.doc_id AND g.child_id LIKE 'GR-%'
LEFT JOIN LATERAL (SELECT sum(qty) AS qty FROM demo_link WHERE parent_id = g.child_id AND child_id LIKE 'RT-%') r ON true
LEFT JOIN LATERAL (SELECT sum(qty) AS qty FROM demo_link WHERE parent_id = g.child_id AND child_id LIKE 'AP-%') a ON true
WHERE po.doc_id LIKE 'PO-%'
GROUP BY po.doc_id, po.qty ORDER BY po.doc_id;
```

```text
  po  | ordered | received | remaining_unreceived | received_not_invoiced
------+---------+----------+----------------------+-----------------------
 PO-1 |     100 |      100 |                    0 |                     0
 PO-2 |     100 |       80 |                   20 |                     0
```

PO-2 訂 100、只到 80，還有 20 沒到；到貨的 80 退了 10、開了 70，所以沒有「已進貨未開票」。PO-1 全數進貨、全數開票。

## 八、根單據與葉單據

**根**是沒有上一張的單據（這份資料裡就是請購單），**葉**是沒有下一張的單據（付款單、退貨單，以及還沒往下走的憑單）。兩個都是「有沒有人指向我／我有沒有指向別人」：

```sql
SELECT d.doc_id,
       NOT EXISTS (SELECT 1 FROM demo_link WHERE child_id = d.doc_id)  AS is_root,
       NOT EXISTS (SELECT 1 FROM demo_link WHERE parent_id = d.doc_id) AS is_leaf
FROM demo_doc d ORDER BY d.doc_id;
```

```text
 doc_id | is_root | is_leaf
--------+---------+---------
 AP-1   | f       | f
 AP-2   | f       | t
 GR-1   | f       | f
 GR-2   | f       | f
 GR-3   | f       | f
 PAY-1  | f       | t
 PO-1   | f       | f
 PO-2   | f       | f
 PR-A   | t       | f
 PR-B   | t       | f
 PR-C   | t       | f
 PR-Z   | t       | t
 RT-1   | f       | t
```

PR-Z 同時是根也是葉：孤立的單據。AP-2 是葉但不是 PAY：憑單還沒付款，這正是對帳時最想找的那一類。

接著用遞迴，找出每張單據**最上游的根**。向上走到不能再走為止，終點就是根；同一張單據可能有好幾個根（PO-2 同時來自 PR-B 與 PR-C）：

```sql
WITH RECURSIVE up AS (
  SELECT doc_id, doc_id AS cur FROM demo_doc
  UNION
  SELECT up.doc_id, l.parent_id FROM up JOIN demo_link l ON l.child_id = up.cur
)
SELECT doc_id, array_agg(cur ORDER BY cur) AS roots
FROM up
WHERE NOT EXISTS (SELECT 1 FROM demo_link WHERE child_id = up.cur)
GROUP BY doc_id ORDER BY doc_id;
```

```text
 doc_id |    roots
--------+-------------
 AP-1   | {PR-A}
 AP-2   | {PR-B,PR-C}
 GR-1   | {PR-A}
 GR-2   | {PR-A}
 GR-3   | {PR-B,PR-C}
 PAY-1  | {PR-A}
 PO-1   | {PR-A}
 PO-2   | {PR-B,PR-C}
 PR-A   | {PR-A}
 PR-B   | {PR-B}
 PR-C   | {PR-C}
 PR-Z   | {PR-Z}
 RT-1   | {PR-B,PR-C}
```

## 九、放大：十六萬筆資料、六種做法互相比對

小資料看得懂，但要確認寫法沒有漏單據，還是得在大一點的資料上比。下面用一段固定公式產生資料（不用亂數，每次結果相同）：

- 3 萬張請購單；前 1 萬張採購單各由兩張請購單合併而來，共 2 萬張採購單；
- 3 萬張進貨單；前 1 萬張採購單分兩次進貨；每 7 張進貨單短交 20%；每 25 張進貨單有一張退貨；
- 每 10 張進貨單有一張沒開憑單；憑單最前面 1 萬張每張合併兩次進貨；
- 每 13 張憑單有一張沒付款；付款單最前面 5 千張各合併兩張憑單。

```sql
CREATE TABLE doc (
  doc_id   text PRIMARY KEY,
  doc_type text NOT NULL CHECK (doc_type IN ('PR', 'PO', 'GR', 'RT', 'AP', 'PAY')),
  qty      numeric NOT NULL
);
CREATE TABLE doc_link (
  parent_id text NOT NULL REFERENCES doc (doc_id),
  child_id  text NOT NULL REFERENCES doc (doc_id),
  qty       numeric NOT NULL,
  PRIMARY KEY (parent_id, child_id),
  CHECK (parent_id <> child_id)
);
CREATE INDEX doc_link_child_idx ON doc_link (child_id);

CREATE TEMP TABLE s_pr AS
SELECT i, 'PR-' || lpad(i::text, 6, '0') AS id, 10 + abs(hashint4(i)) % 90 AS qty,
       ((i - 1) % 20000) + 1 AS j
FROM generate_series(1, 30000) AS g(i);

CREATE TEMP TABLE s_po AS
SELECT j, 'PO-' || lpad(j::text, 6, '0') AS id, sum(qty)::int AS qty FROM s_pr GROUP BY j;

CREATE TEMP TABLE s_gr AS
SELECT k, 'GR-' || lpad(k::text, 6, '0') AS id, p.j, p.id AS po_id,
       CASE WHEN p.j > 10000 THEN p.qty
            WHEN k <= 20000  THEN (p.qty + 1) / 2
            ELSE p.qty - (p.qty + 1) / 2 END AS base_qty
FROM generate_series(1, 30000) AS g(k)
JOIN s_po p ON p.j = ((k - 1) % 20000) + 1;
ALTER TABLE s_gr ADD COLUMN qty int;
UPDATE s_gr SET qty = CASE WHEN k % 7 = 0 THEN base_qty * 8 / 10 ELSE base_qty END;

CREATE TEMP TABLE s_rt AS
SELECT k / 25 AS n, 'RT-' || lpad((k / 25)::text, 5, '0') AS id, id AS gr_id, greatest(1, qty / 10) AS qty
FROM s_gr WHERE k % 25 = 0;

CREATE TEMP TABLE s_apl AS
SELECT g.id AS gr_id, ((g.k - 1) % 20000) + 1 AS m, g.qty - coalesce(r.qty, 0) AS qty
FROM s_gr g LEFT JOIN s_rt r ON r.gr_id = g.id
WHERE g.k % 10 <> 0;
CREATE TEMP TABLE s_ap AS
SELECT m, 'AP-' || lpad(m::text, 6, '0') AS id, sum(qty)::int AS qty FROM s_apl GROUP BY m;

CREATE TEMP TABLE s_payl AS
SELECT id AS ap_id, ((m - 1) % 15000) + 1 AS n, qty FROM s_ap WHERE m % 13 <> 0;
CREATE TEMP TABLE s_pay AS
SELECT n, 'PAY-' || lpad(n::text, 6, '0') AS id, sum(qty)::int AS qty FROM s_payl GROUP BY n;

INSERT INTO doc SELECT id, 'PR', qty FROM s_pr;
INSERT INTO doc SELECT id, 'PO', qty FROM s_po;
INSERT INTO doc SELECT id, 'GR', qty FROM s_gr;
INSERT INTO doc SELECT id, 'RT', qty FROM s_rt;
INSERT INTO doc SELECT id, 'AP', qty FROM s_ap;
INSERT INTO doc SELECT id, 'PAY', qty FROM s_pay;

INSERT INTO doc_link SELECT r.id, 'PO-' || lpad(r.j::text, 6, '0'), r.qty FROM s_pr r;
INSERT INTO doc_link SELECT po_id, id, qty FROM s_gr;
INSERT INTO doc_link SELECT gr_id, id, qty FROM s_rt;
INSERT INTO doc_link SELECT l.gr_id, 'AP-' || lpad(l.m::text, 6, '0'), l.qty FROM s_apl l;
INSERT INTO doc_link SELECT ap_id, 'PAY-' || lpad(n::text, 6, '0'), qty FROM s_payl;
ANALYZE doc; ANALYZE doc_link;
```

```sql
SELECT doc_type, count(*) AS docs, sum(qty) AS total_qty FROM doc GROUP BY doc_type
ORDER BY array_position(ARRAY['PR','PO','GR','RT','AP','PAY'], doc_type);
SELECT count(*) AS links FROM doc_link;
```

```text
 doc_type | docs  | total_qty
----------+-------+-----------
 PR       | 30000 |   1631731
 PO       | 20000 |   1631731
 GR       | 30000 |   1583433
 RT       |  1200 |      5760
 AP       | 18000 |   1422501
 PAY      | 12808 |   1314794

 links
--------
 104815
```

共六種單據、104,815 條關聯。要驗證的是：**每張請購單往下游能走到的所有單據（含自己）**，一共 163,922 個「（請購單, 單據）」配對。我們用六種完全不同的做法算，再互相比對。

- **做法 0（對照組）**：逐層 JOIN，這份資料固定五層，直接寫五段 `UNION`；
- **做法 1**：遞迴 `UNION`，只放（起點, 單號）；
- **做法 2**：遞迴 `UNION ALL` 加 `depth`，最後 `DISTINCT`；
- **做法 3**：遞迴 `UNION ALL` 加 `CYCLE`，最後 `DISTINCT`；
- **做法 4**：閉包表（closure table）：用迴圈一層一層往表裡加，直到沒有新列；
- **做法 5**：反方向，從每張單據往上遞迴，只留終點是請購單的。

```sql
CREATE TEMP TABLE m0 AS
SELECT r.doc_id AS root, r.doc_id AS doc_id FROM doc r WHERE r.doc_type = 'PR'
UNION
SELECT r.doc_id, l1.child_id FROM doc r JOIN doc_link l1 ON l1.parent_id = r.doc_id WHERE r.doc_type = 'PR'
UNION
SELECT r.doc_id, l2.child_id FROM doc r JOIN doc_link l1 ON l1.parent_id = r.doc_id
  JOIN doc_link l2 ON l2.parent_id = l1.child_id WHERE r.doc_type = 'PR'
UNION
SELECT r.doc_id, l3.child_id FROM doc r JOIN doc_link l1 ON l1.parent_id = r.doc_id
  JOIN doc_link l2 ON l2.parent_id = l1.child_id JOIN doc_link l3 ON l3.parent_id = l2.child_id WHERE r.doc_type = 'PR'
UNION
SELECT r.doc_id, l4.child_id FROM doc r JOIN doc_link l1 ON l1.parent_id = r.doc_id
  JOIN doc_link l2 ON l2.parent_id = l1.child_id JOIN doc_link l3 ON l3.parent_id = l2.child_id
  JOIN doc_link l4 ON l4.parent_id = l3.child_id WHERE r.doc_type = 'PR';

CREATE TEMP TABLE m1 AS
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id FROM doc WHERE doc_type = 'PR'
  UNION
  SELECT down.root, l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
)
SELECT root, doc_id FROM down;

CREATE TEMP TABLE m2_raw AS
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id, 0 AS depth FROM doc WHERE doc_type = 'PR'
  UNION ALL
  SELECT down.root, l.child_id, down.depth + 1 FROM down JOIN doc_link l ON l.parent_id = down.doc_id
)
SELECT root, doc_id, depth FROM down;
CREATE TEMP TABLE m2 AS SELECT DISTINCT root, doc_id FROM m2_raw;

CREATE TEMP TABLE m3 AS
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id FROM doc WHERE doc_type = 'PR'
  UNION ALL
  SELECT down.root, l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT DISTINCT root, doc_id FROM down WHERE NOT is_cycle;
```

```sql
CREATE TABLE closure_down (
  root text NOT NULL, doc_id text NOT NULL, depth int NOT NULL,
  PRIMARY KEY (root, doc_id)
);
INSERT INTO closure_down SELECT doc_id, doc_id, 0 FROM doc WHERE doc_type = 'PR';
DO $$
DECLARE n int; d int := 0;
BEGIN
  LOOP
    d := d + 1;
    INSERT INTO closure_down
    SELECT c.root, l.child_id, d FROM closure_down c JOIN doc_link l ON l.parent_id = c.doc_id
    WHERE c.depth = d - 1
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS n = ROW_COUNT;
    RAISE NOTICE 'level % added % rows', d, n;
    EXIT WHEN n = 0;
  END LOOP;
END $$;
CREATE TEMP TABLE m4 AS SELECT root, doc_id FROM closure_down;

CREATE TEMP TABLE m5 AS
WITH RECURSIVE up AS (
  SELECT doc_id AS start_id, doc_id AS cur FROM doc
  UNION
  SELECT up.start_id, l.parent_id FROM up JOIN doc_link l ON l.child_id = up.cur
)
SELECT up.cur AS root, up.start_id AS doc_id FROM up JOIN doc d ON d.doc_id = up.cur AND d.doc_type = 'PR';
```

```text
NOTICE:  00000: level 1 added 30000 rows
NOTICE:  00000: level 2 added 50000 rows
NOTICE:  00000: level 3 added 29000 rows
NOTICE:  00000: level 4 added 24922 rows
NOTICE:  00000: level 5 added 0 rows
```

閉包表的迴圈印出了每一層新增的列數：第一層 30,000（請購 → 採購）、第二層 50,000（採購 → 進貨，其中 1 萬張採購分兩次進貨）、第三層 29,000（憑單與退貨單）、第四層 24,922（付款單），第五層沒有新列，迴圈結束。

```sql
SELECT 'm0 逐層 JOIN' AS method, count(*) AS rows FROM m0
UNION ALL SELECT 'm1 UNION', count(*) FROM m1
UNION ALL SELECT 'm2 UNION ALL+DISTINCT', count(*) FROM m2
UNION ALL SELECT 'm3 CYCLE+DISTINCT', count(*) FROM m3
UNION ALL SELECT 'm4 closure table', count(*) FROM m4
UNION ALL SELECT 'm5 upstream', count(*) FROM m5;

SELECT count(*) AS rows_before_distinct, count(DISTINCT (root, doc_id)) AS distinct_pairs, max(depth) AS max_depth FROM m2_raw;
```

```text
        method         |  rows
-----------------------+--------
 m0 逐層 JOIN          | 163922
 m1 UNION              | 163922
 m2 UNION ALL+DISTINCT | 163922
 m3 CYCLE+DISTINCT     | 163922
 m4 closure table      | 163922
 m5 upstream           | 163922

 rows_before_distinct | distinct_pairs | max_depth
----------------------+----------------+-----------
               198536 |         163922 |         4
```

```sql
SELECT 'm1' AS method,
  (SELECT count(*) FROM (SELECT * FROM m0 EXCEPT SELECT * FROM m1) x) AS ref_minus_method,
  (SELECT count(*) FROM (SELECT * FROM m1 EXCEPT SELECT * FROM m0) x) AS method_minus_ref
UNION ALL
SELECT 'm2' AS method,
  (SELECT count(*) FROM (SELECT * FROM m0 EXCEPT SELECT * FROM m2) x) AS ref_minus_method,
  (SELECT count(*) FROM (SELECT * FROM m2 EXCEPT SELECT * FROM m0) x) AS method_minus_ref
UNION ALL
SELECT 'm3' AS method,
  (SELECT count(*) FROM (SELECT * FROM m0 EXCEPT SELECT * FROM m3) x) AS ref_minus_method,
  (SELECT count(*) FROM (SELECT * FROM m3 EXCEPT SELECT * FROM m0) x) AS method_minus_ref
UNION ALL
SELECT 'm4' AS method,
  (SELECT count(*) FROM (SELECT * FROM m0 EXCEPT SELECT * FROM m4) x) AS ref_minus_method,
  (SELECT count(*) FROM (SELECT * FROM m4 EXCEPT SELECT * FROM m0) x) AS method_minus_ref
UNION ALL
SELECT 'm5' AS method,
  (SELECT count(*) FROM (SELECT * FROM m0 EXCEPT SELECT * FROM m5) x) AS ref_minus_method,
  (SELECT count(*) FROM (SELECT * FROM m5 EXCEPT SELECT * FROM m0) x) AS method_minus_ref;
```

```text
 method | ref_minus_method | method_minus_ref
--------+------------------+------------------
 m1     |                0 |                0
 m2     |                0 |                0
 m3     |                0 |                0
 m4     |                0 |                0
 m5     |                0 |                0
```

六種做法的列數相同，兩個方向的 `EXCEPT` 都是 0 列：**結果完全一致**。`UNION ALL` 在去重前有 198,536 列，比不重複的 163,922 多出 34,614 列，這些就是「同一張單據、不同路徑」的重複；最大深度是 4（五層單據）。

閉包表的大小：

```sql
SELECT d.doc_type, count(*) AS pairs, count(DISTINCT c.root) AS roots, max(c.depth) AS max_depth
FROM closure_down c JOIN doc d ON d.doc_id = c.doc_id GROUP BY d.doc_type
ORDER BY array_position(ARRAY['PR','PO','GR','RT','AP','PAY'], d.doc_type);
SELECT pg_size_pretty(pg_total_relation_size('closure_down')) AS closure_size;
```

```text
 doc_type | pairs | roots | max_depth
----------+-------+-------+-----------
 PR       | 30000 | 30000 |         0
 PO       | 30000 | 30000 |         1
 GR       | 50000 | 30000 |         2
 RT       |  2000 |  1200 |         3
 AP       | 27000 | 27000 |         3
 PAY      | 24922 | 24922 |         4

 closure_size
--------------
 17 MB
```

![六種做法互相比對、閉包表與 EXPLAIN 形狀](/images/posts/ptt12-pg19-recursive-cte-document-chain/ptt12-methods.png)

### 根與葉：三種寫法也一致

`NOT EXISTS`、`LEFT JOIN ... IS NULL`、`EXCEPT` 三種寫法，找根與找葉各自互相比對：

```sql
CREATE TEMP TABLE roots_a AS SELECT doc_id FROM doc d WHERE NOT EXISTS (SELECT 1 FROM doc_link l WHERE l.child_id = d.doc_id);
CREATE TEMP TABLE roots_b AS SELECT d.doc_id FROM doc d LEFT JOIN doc_link l ON l.child_id = d.doc_id WHERE l.child_id IS NULL;
CREATE TEMP TABLE roots_c AS SELECT doc_id FROM doc EXCEPT SELECT child_id FROM doc_link;
CREATE TEMP TABLE leaves_a AS SELECT doc_id FROM doc d WHERE NOT EXISTS (SELECT 1 FROM doc_link l WHERE l.parent_id = d.doc_id);
CREATE TEMP TABLE leaves_b AS SELECT d.doc_id FROM doc d LEFT JOIN doc_link l ON l.parent_id = d.doc_id WHERE l.parent_id IS NULL;
CREATE TEMP TABLE leaves_c AS SELECT doc_id FROM doc EXCEPT SELECT parent_id FROM doc_link;

SELECT (SELECT count(*) FROM roots_a) AS roots_a, (SELECT count(*) FROM roots_b) AS roots_b, (SELECT count(*) FROM roots_c) AS roots_c,
       (SELECT count(*) FROM (SELECT * FROM roots_a EXCEPT SELECT * FROM roots_b) x) + (SELECT count(*) FROM (SELECT * FROM roots_b EXCEPT SELECT * FROM roots_c) x) AS roots_diff,
       (SELECT count(*) FROM leaves_a) AS leaves_a, (SELECT count(*) FROM leaves_b) AS leaves_b, (SELECT count(*) FROM leaves_c) AS leaves_c,
       (SELECT count(*) FROM (SELECT * FROM leaves_a EXCEPT SELECT * FROM leaves_b) x) + (SELECT count(*) FROM (SELECT * FROM leaves_b EXCEPT SELECT * FROM leaves_c) x) AS leaves_diff;

SELECT d.doc_type, count(*) FILTER (WHERE r.doc_id IS NOT NULL) AS roots, count(*) FILTER (WHERE l.doc_id IS NOT NULL) AS leaves, count(*) AS docs
FROM doc d LEFT JOIN roots_a r USING (doc_id) LEFT JOIN leaves_a l USING (doc_id)
GROUP BY d.doc_type ORDER BY array_position(ARRAY['PR','PO','GR','RT','AP','PAY'], d.doc_type);
```

```text
 roots_a | roots_b | roots_c | roots_diff | leaves_a | leaves_b | leaves_c | leaves_diff
---------+---------+---------+------------+----------+----------+----------+-------------
   30000 |   30000 |   30000 |          0 |    17793 |    17793 |    17793 |           0

 doc_type | roots | leaves | docs
----------+-------+--------+-------
 PR       | 30000 |      0 | 30000
 PO       |     0 |      0 | 20000
 GR       |     0 |   2400 | 30000
 RT       |     0 |   1200 |  1200
 AP       |     0 |   1385 | 18000
 PAY      |     0 |  12808 | 12808
```

根都是請購單（3 萬張），葉有 17,793 張：付款單 12,808、退貨單 1,200、**還沒付款的憑單 1,385**、**進貨後既沒開票也沒退貨的進貨單 2,400**。最後兩類，就是對帳要追的重點。

### 數量：三種算法

對 2 萬張採購單，各算「未進貨數量」與「進貨後未開票數量」：

- **做法 X**：只看直接關聯，加總（不需要遞迴）；
- **做法 Y**：遞迴走到下游，單據去重，再依種類加總單據自己的數量；
- **做法 N**：遞迴 `UNION ALL`，沿著路徑加總（第七節的陷阱）。

```sql
CREATE TEMP TABLE q_x AS
SELECT po.doc_id AS po, po.qty AS ordered,
       coalesce(g.received, 0) AS received,
       po.qty - coalesce(g.received, 0) AS remaining_unreceived,
       coalesce(g.received, 0) - coalesce(g.returned, 0) - coalesce(g.invoiced, 0) AS received_not_invoiced
FROM doc po
LEFT JOIN LATERAL (
  SELECT sum(l.qty) AS received,
         sum((SELECT sum(r.qty) FROM doc_link r WHERE r.parent_id = l.child_id AND r.child_id LIKE 'RT-%')) AS returned,
         sum((SELECT sum(a.qty) FROM doc_link a WHERE a.parent_id = l.child_id AND a.child_id LIKE 'AP-%')) AS invoiced
  FROM doc_link l WHERE l.parent_id = po.doc_id
) g ON true
WHERE po.doc_type = 'PO';

CREATE TEMP TABLE q_y AS
WITH RECURSIVE down AS (
  SELECT doc_id AS po, doc_id FROM doc WHERE doc_type = 'PO'
  UNION
  SELECT down.po, l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
), agg AS (
  SELECT down.po,
         sum(d.qty) FILTER (WHERE d.doc_type = 'GR') AS received,
         sum(d.qty) FILTER (WHERE d.doc_type = 'RT') AS returned,
         sum(d.qty) FILTER (WHERE d.doc_type = 'AP') AS invoiced
  FROM down JOIN doc d ON d.doc_id = down.doc_id GROUP BY down.po
)
SELECT po.doc_id AS po, po.qty AS ordered, coalesce(a.received, 0) AS received,
       po.qty - coalesce(a.received, 0) AS remaining_unreceived,
       coalesce(a.received, 0) - coalesce(a.returned, 0) - coalesce(a.invoiced, 0) AS received_not_invoiced
FROM doc po LEFT JOIN agg a ON a.po = po.doc_id WHERE po.doc_type = 'PO';

CREATE TEMP TABLE q_n AS
WITH RECURSIVE down AS (
  SELECT doc_id AS po, doc_id FROM doc WHERE doc_type = 'PO'
  UNION ALL
  SELECT down.po, l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
), agg AS (
  SELECT down.po,
         sum(d.qty) FILTER (WHERE d.doc_type = 'GR') AS received,
         sum(d.qty) FILTER (WHERE d.doc_type = 'RT') AS returned,
         sum(d.qty) FILTER (WHERE d.doc_type = 'AP') AS invoiced
  FROM down JOIN doc d ON d.doc_id = down.doc_id GROUP BY down.po
)
SELECT po.doc_id AS po, po.qty AS ordered, coalesce(a.received, 0) AS received,
       po.qty - coalesce(a.received, 0) AS remaining_unreceived,
       coalesce(a.received, 0) - coalesce(a.returned, 0) - coalesce(a.invoiced, 0) AS received_not_invoiced
FROM doc po LEFT JOIN agg a ON a.po = po.doc_id WHERE po.doc_type = 'PO';

SELECT (SELECT count(*) FROM (SELECT * FROM q_x EXCEPT SELECT * FROM q_y) x) AS x_minus_y,
       (SELECT count(*) FROM (SELECT * FROM q_y EXCEPT SELECT * FROM q_x) x) AS y_minus_x,
       (SELECT count(*) FROM (SELECT * FROM q_x EXCEPT SELECT * FROM q_n) x) AS x_minus_naive,
       (SELECT count(*) FROM (SELECT * FROM q_n EXCEPT SELECT * FROM q_x) x) AS naive_minus_x;
```

```text
 x_minus_y | y_minus_x | x_minus_naive | naive_minus_x
-----------+-----------+---------------+---------------
         0 |         0 |          9000 |          9000
```

X 與 Y 兩個方向的 `EXCEPT` 都是 0：直接關聯加總，與「遞迴去重再加總」結果一致。但做法 N 與它們有 9,000 列不同：

```sql
SELECT count(*) AS pos, count(*) FILTER (WHERE remaining_unreceived > 0) AS pos_with_unreceived,
       sum(remaining_unreceived) AS total_unreceived,
       count(*) FILTER (WHERE received_not_invoiced > 0) AS pos_not_invoiced,
       sum(received_not_invoiced) AS total_not_invoiced
FROM q_x;

SELECT 'correct' AS method, sum(received_not_invoiced) AS total_not_invoiced, sum(remaining_unreceived) AS total_unreceived FROM q_x
UNION ALL SELECT 'naive path-sum', sum(received_not_invoiced), sum(remaining_unreceived) FROM q_n;

SELECT x.po, x.received_not_invoiced AS correct, n.received_not_invoiced AS naive
FROM q_x x JOIN q_n n USING (po) WHERE x.received_not_invoiced <> n.received_not_invoiced ORDER BY po LIMIT 5;

SELECT count(*) AS pos_wrong FROM q_x x JOIN q_n n USING (po) WHERE x.received_not_invoiced <> n.received_not_invoiced;

SELECT sum(g.qty - coalesce((SELECT sum(r.qty) FROM doc_link r WHERE r.parent_id = g.doc_id AND r.child_id LIKE 'RT-%'), 0)) AS uninvoiced_gr_net
FROM doc g WHERE g.doc_type = 'GR'
AND NOT EXISTS (SELECT 1 FROM doc_link a WHERE a.parent_id = g.doc_id AND a.child_id LIKE 'AP-%');
```

```text
  pos  | pos_with_unreceived | total_unreceived | pos_not_invoiced | total_not_invoiced
-------+---------------------+------------------+------------------+--------------------
 20000 |                4285 |            48298 |             2000 |             155172

     method     | total_not_invoiced | total_unreceived
----------------+--------------------+------------------
 correct        |             155172 |            48298
 naive path-sum |            -793644 |            48298

    po     | correct | naive
-----------+---------+-------
 PO-000001 |       0 |  -134
 PO-000002 |       0 |  -155
 PO-000003 |       0 |  -180
 PO-000004 |       0 |  -143
 PO-000005 |       0 |  -175

 pos_wrong
-----------
      9000

 uninvoiced_gr_net
-------------------
            155172
```

正確的結果：2 萬張採購單裡有 4,285 張還有未進貨數量，合計 48,298；有 2,000 張有「進貨後未開票」，合計 155,172。最後一個查詢用完全不同的方式（直接找沒有憑單的進貨單、扣掉退貨）獨立驗算，也是 155,172。

「沿著路徑加總」的做法 N，未進貨數量剛好正確（因為採購 → 進貨沒有重複路徑），但「進貨後未開票」變成 **-793,644**：有 9,000 張採購單因為「分兩次進貨、合併開票」，憑單被加了兩次，扣出負數。**一個負的未開票數量，通常就是重複計算的警訊。**

## 十、髒資料：放大版的環

回到第六節的環。在這份大資料上，故意讓 50 張應付憑單錯誤地回指到自己的採購單（形成 50 個環）：

```sql
CREATE TEMP TABLE doc_link_dirty AS SELECT * FROM doc_link;
ALTER TABLE doc_link_dirty ADD PRIMARY KEY (parent_id, child_id);
CREATE INDEX ON doc_link_dirty (child_id);
INSERT INTO doc_link_dirty
SELECT doc_id, 'PO-' || substr(doc_id, 4), 0 FROM doc WHERE doc_type = 'AP' ORDER BY doc_id LIMIT 50;
ANALYZE doc_link_dirty;
SELECT (SELECT count(*) FROM doc_link) AS clean_links, (SELECT count(*) FROM doc_link_dirty) AS dirty_links;
```

```text
 clean_links | dirty_links
-------------+-------------
      104815 |      104865
```

沒有保護的遞迴，只要碰到其中一張，就停不下來。這裡用逾時擋下：

```sql
SAVEPOINT guard;
SET LOCAL statement_timeout = '500ms';
WITH RECURSIVE down AS (
  SELECT doc_id FROM doc WHERE doc_id = 'PR-000001'
  UNION ALL
  SELECT l.child_id FROM down JOIN doc_link_dirty l ON l.parent_id = down.doc_id
)
SELECT count(*) FROM down;
ROLLBACK TO guard;
```

```text
ERROR:  57014: canceling statement due to statement timeout
```

三種有保護的做法（UNION 已拜訪集合、CYCLE、深度上限 12），對全部請購單往下找，再與乾淨資料的閉包表比對：環不會讓「走得到的單據」變多或變少，三者都與乾淨結果完全一致：

```sql
CREATE TEMP TABLE d1 AS
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id FROM doc WHERE doc_type = 'PR'
  UNION
  SELECT down.root, l.child_id FROM down JOIN doc_link_dirty l ON l.parent_id = down.doc_id
)
SELECT root, doc_id FROM down;

CREATE TEMP TABLE d2 AS
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id FROM doc WHERE doc_type = 'PR'
  UNION ALL
  SELECT down.root, l.child_id FROM down JOIN doc_link_dirty l ON l.parent_id = down.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT DISTINCT root, doc_id FROM down WHERE NOT is_cycle;

CREATE TEMP TABLE d3_raw AS
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id, 0 AS depth FROM doc WHERE doc_type = 'PR'
  UNION ALL
  SELECT down.root, l.child_id, down.depth + 1 FROM down JOIN doc_link_dirty l ON l.parent_id = down.doc_id
  WHERE down.depth < 12
)
SELECT root, doc_id, depth FROM down;
CREATE TEMP TABLE d3 AS SELECT DISTINCT root, doc_id FROM d3_raw;

SELECT 'd1 UNION' AS method, count(*) AS rows FROM d1
UNION ALL SELECT 'd2 CYCLE+DISTINCT', count(*) FROM d2
UNION ALL SELECT 'd3 depth<12 +DISTINCT', count(*) FROM d3
UNION ALL SELECT 'd3 depth<12, rows before DISTINCT', count(*) FROM d3_raw;
```

```text
              method               |  rows
-----------------------------------+--------
 d1 UNION                          | 163922
 d2 CYCLE+DISTINCT                 | 163922
 d3 depth<12 +DISTINCT             | 163922
 d3 depth<12, rows before DISTINCT | 206696
```

```sql
SELECT 'd1' AS method,
  (SELECT count(*) FROM (SELECT root, doc_id FROM closure_down EXCEPT SELECT * FROM d1) x) AS clean_minus_method,
  (SELECT count(*) FROM (SELECT * FROM d1 EXCEPT SELECT root, doc_id FROM closure_down) x) AS method_minus_clean
UNION ALL
SELECT 'd2' AS method,
  (SELECT count(*) FROM (SELECT root, doc_id FROM closure_down EXCEPT SELECT * FROM d2) x) AS clean_minus_method,
  (SELECT count(*) FROM (SELECT * FROM d2 EXCEPT SELECT root, doc_id FROM closure_down) x) AS method_minus_clean
UNION ALL
SELECT 'd3' AS method,
  (SELECT count(*) FROM (SELECT root, doc_id FROM closure_down EXCEPT SELECT * FROM d3) x) AS clean_minus_method,
  (SELECT count(*) FROM (SELECT * FROM d3 EXCEPT SELECT root, doc_id FROM closure_down) x) AS method_minus_clean;
```

```text
 method | clean_minus_method | method_minus_clean
--------+--------------------+--------------------
 d1     |                  0 |                  0
 d2     |                  0 |                  0
 d3     |                  0 |                  0
```

深度上限 12 的做法在去重前有 206,696 列，比不重複的 163,922 多了 42,774 列，其中一部分是環上的重複繞圈。

找出所有在環上的單據，用兩種不同的做法（第六節的 `CYCLE` 標記，以及「從每個起點算可達集合，看能不能走回自己」），結果互相比對：

```sql
CREATE TEMP TABLE c1 AS
WITH RECURSIVE walk AS (
  SELECT doc_id FROM doc
  UNION ALL
  SELECT l.child_id FROM walk JOIN doc_link_dirty l ON l.parent_id = walk.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT DISTINCT doc_id FROM walk WHERE is_cycle;

CREATE TEMP TABLE c2 AS
WITH RECURSIVE reach AS (
  SELECT parent_id AS start_id, child_id AS doc_id FROM doc_link_dirty
  UNION
  SELECT reach.start_id, l.child_id FROM reach JOIN doc_link_dirty l ON l.parent_id = reach.doc_id
)
SELECT DISTINCT start_id AS doc_id FROM reach WHERE doc_id = start_id;

SELECT (SELECT count(*) FROM c1) AS cycle_docs_by_cycle_clause, (SELECT count(*) FROM c2) AS cycle_docs_by_reach,
       (SELECT count(*) FROM (SELECT * FROM c1 EXCEPT SELECT * FROM c2) x) + (SELECT count(*) FROM (SELECT * FROM c2 EXCEPT SELECT * FROM c1) x) AS diff;

SELECT d.doc_type, count(*) AS docs_on_cycles FROM c1 JOIN doc d USING (doc_id) GROUP BY d.doc_type
ORDER BY array_position(ARRAY['PR','PO','GR','RT','AP','PAY'], d.doc_type);
```

```text
 cycle_docs_by_cycle_clause | cycle_docs_by_reach | diff
----------------------------+---------------------+------
                        200 |                 200 |    0

 doc_type | docs_on_cycles
----------+----------------
 PO       |             50
 GR       |            100
 AP       |             50
```

兩種做法都找出 200 張單據：50 個環，每個環上有 1 張採購單、2 張進貨單（分兩次進貨）、1 張憑單。這個查詢可以直接做成每天跑的資料品質檢查，把「不該有環」的假設變成能被驗證的事實。

回到原文的需求，在大資料上也能一次做完。從付款單 PAY-000001 出發，不分方向找出所有相關單據，並依種類統計：

```sql
WITH RECURSIVE rel AS (
  SELECT 'PAY-000001'::text AS doc_id
  UNION
  SELECT CASE WHEN l.parent_id = rel.doc_id THEN l.child_id ELSE l.parent_id END
  FROM rel JOIN doc_link l ON rel.doc_id IN (l.parent_id, l.child_id)
)
SELECT d.doc_type, count(*) AS docs, array_agg(rel.doc_id ORDER BY rel.doc_id) FILTER (WHERE d.doc_type IN ('PAY','AP','PR')) AS ids
FROM rel JOIN doc d USING (doc_id) GROUP BY d.doc_type
ORDER BY array_position(ARRAY['PR','PO','GR','RT','AP','PAY'], d.doc_type);
```

```text
 doc_type | docs |               ids
----------+------+---------------------------------
 PR       |    3 | {PR-000001,PR-015001,PR-020001}
 PO       |    2 | [NULL]
 GR       |    3 | [NULL]
 AP       |    2 | {AP-000001,AP-015001}
 PAY      |    1 | {PAY-000001}
```

PAY-000001 合併了兩張憑單（AP-000001 與 AP-015001），這兩張憑單分別來自兩張不同的採購單，採購單又各由請購單合併而來，所以牽涉到的請購單有 3 張（PR-000001、PR-015001、PR-020001）、採購單 2 張、進貨單 3 張。從一張付款單出發，一次就找到完整的單據群。

## 十一、預先算好：閉包表、物化路徑與 ltree

回頭看原文的兩個回覆（ETL、排程維護關係表）：它們就是「把遞迴的結果預先存起來」，常見的有三種形式。

**閉包表（closure table）**：就是第九節做法 4 的 `closure_down`：存每一對（祖先, 後代）與距離。查「某張單據的所有下游」變成對 `root` 的單純索引查詢，不用遞迴。這份資料 16 萬列、約 17 MB。代價是：資料變動時要維護它。新增一條關聯，要補上「所有祖先 × 所有後代」的組合；刪除更麻煩。適合「寫入少、查詢多」，通常用排程每天重建，或用觸發程序增量維護。

**物化路徑（materialized path）**：每張單據存一條「從根走到這裡」的路徑字串，例如 `/PR-A/PO-1/GR-1`，查下游用前綴比對。**只適合樹，不適合單據鏈**：一張單據有多個上游（合併）時，一個欄位存不下所有路徑。

**ltree 擴充**：PostgreSQL 內建的 `ltree` 型別，是物化路徑的專用型別，有祖先／後代運算子與 GiST／B-tree 索引支援。它同樣受限於「一個節點一條路徑」。這個環境的 PostgreSQL 19.0 有提供 `ltree` 擴充，但資料庫裡沒有安裝，所以這一篇只說明、沒有實測。

結論：**單據鏈是「有向圖」（一張單據可以有多個上游與下游），不是樹**。能直接支援它的是遞迴查詢和閉包表；物化路徑與 ltree 比較適合組織圖、分類目錄這類樹。要不要預先算好，取決於查詢頻率與資料變動頻率，而不是遞迴「慢不慢」這個問題。

## 十二、EXPLAIN：只看形狀

不計時，只看計畫的形狀。從單一單據出發，向下遞迴：

```sql
EXPLAIN (COSTS OFF)
WITH RECURSIVE down AS (
  SELECT 'PR-000001'::text AS doc_id
  UNION
  SELECT l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
) SELECT doc_id FROM down;

EXPLAIN (COSTS OFF)
WITH RECURSIVE down AS (
  SELECT 'PR-000001'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
) CYCLE doc_id SET is_cycle USING path
SELECT doc_id FROM down WHERE NOT is_cycle;

EXPLAIN (COSTS OFF)
WITH RECURSIVE down AS (
  SELECT 'PR-000001'::text AS doc_id
  UNION ALL
  SELECT l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
) SEARCH DEPTH FIRST BY doc_id SET ord
SELECT doc_id FROM down ORDER BY ord;

EXPLAIN (COSTS OFF)
WITH RECURSIVE up AS (
  SELECT 'PAY-000001'::text AS doc_id
  UNION
  SELECT l.parent_id FROM up JOIN doc_link l ON l.child_id = up.doc_id
) SELECT doc_id FROM up;
```

```text
                              QUERY PLAN
-----------------------------------------------------------------------
 CTE Scan on down
   CTE down
     ->  Recursive Union
           ->  Result
           ->  Nested Loop
                 ->  WorkTable Scan on down down_1
                 ->  Index Only Scan using doc_link_pkey on doc_link l
                       Index Cond: (parent_id = down_1.doc_id)

                              QUERY PLAN
-----------------------------------------------------------------------
 CTE Scan on down
   Filter: (NOT is_cycle)
   CTE down
     ->  Recursive Union
           ->  Result
           ->  Nested Loop
                 ->  WorkTable Scan on down down_1
                       Filter: (NOT is_cycle)
                 ->  Index Only Scan using doc_link_pkey on doc_link l
                       Index Cond: (parent_id = down_1.doc_id)

                              QUERY PLAN
-----------------------------------------------------------------------
 Sort
   Sort Key: down.ord
   CTE down
     ->  Recursive Union
           ->  Result
           ->  Nested Loop
                 ->  WorkTable Scan on down down_1
                 ->  Index Only Scan using doc_link_pkey on doc_link l
                       Index Cond: (parent_id = down_1.doc_id)
   ->  CTE Scan on down

                              QUERY PLAN
-----------------------------------------------------------------------
 CTE Scan on up
   CTE up
     ->  Recursive Union
           ->  Result
           ->  Nested Loop
                 ->  WorkTable Scan on up up_1
                 ->  Index Scan using doc_link_child_idx on doc_link l
                       Index Cond: (child_id = up_1.doc_id)
```

形狀很固定：**`Recursive Union`** 把「起點」（左邊的 `Result` 或掃描）與「遞迴段」（右邊）接起來；遞迴段裡的 **`WorkTable Scan`** 讀的是「上一輪新產生的列」，每一輪用它去 JOIN 關聯表。向下走用 `doc_link_pkey`（parent_id 在索引最前面），向上走用 `doc_link_child_idx`，這正是第一節說兩個方向各需要一個索引的原因。

`CYCLE` 會多一個欄位 `is_cycle`，並在 `WorkTable Scan` 上加 `Filter: (NOT is_cycle)`：已經標記成環的列不會再當成下一輪的輸入。`SEARCH DEPTH FIRST` 則是在最外層多一個 `Sort`。

一次對全部請購單向下找時，形狀會變成 Hash Join：

```sql
EXPLAIN (COSTS OFF)
WITH RECURSIVE down AS (
  SELECT doc_id AS root, doc_id FROM doc WHERE doc_type = 'PR'
  UNION
  SELECT down.root, l.child_id FROM down JOIN doc_link l ON l.parent_id = down.doc_id
) SELECT root, doc_id FROM down;
```

```text
                        QUERY PLAN
----------------------------------------------------------
 CTE Scan on down
   CTE down
     ->  Recursive Union
           ->  Seq Scan on doc
                 Filter: (doc_type = 'PR'::text)
           ->  Hash Join
                 Hash Cond: (down_1.doc_id = l.parent_id)
                 ->  WorkTable Scan on down down_1
                 ->  Hash
                       ->  Seq Scan on doc_link l
```

起點很少時，planner 選 Nested Loop 加索引；起點有三萬個時，改成「把整張 `doc_link` 做成雜湊表」，每一輪用 `WorkTable Scan` 去探測。兩種形狀都是正常的。

## 十三、怎麼選：一張對照表

| 問題 | 建議寫法 | 要注意 |
|---|---|---|
| 從一張單據往下／往上找所有單據 | `WITH RECURSIVE`，起點加條件 | 向下索引 parent_id，向上索引 child_id |
| 要深度與路徑 | 自己帶 `depth`、`path`；或用 `SEARCH`／`CYCLE` | `SEARCH` 只排序、不去重 |
| 同一張單據不要重複 | `UNION`（只放單號），或外層 `DISTINCT` | `UNION` 多放 depth／path 就沒有去重的效果 |
| 加總數量 | 先去重成單據集合，再加總；或直接用直接關聯 | 沿路徑加總會重複算，出現負數就是警訊 |
| 怕資料有環 | `CYCLE`、只放單號的 `UNION`、深度上限 | 一定要有保護；測試時設 `statement_timeout` 與 `temp_file_limit` |
| 找根、找葉 | `NOT EXISTS`（最直白） | `NOT IN` 遇到 NULL 會得到空結果，別用 |
| 查詢很頻繁、資料很少變 | 閉包表，排程重建 | 單據鏈是有向圖，別用物化路徑／ltree |

回到原文：從付款單往回找所有相關單據，**不需要 ETL，一個 `WITH RECURSIVE` 就夠了**，前提是單據之間的關聯有一張乾淨的表、兩個方向的索引、對環與重複路徑有保護。真的有查詢壓力時，再把結果預先存成閉包表。

*這是「PTT 真實問題 × PG 19」系列的最後一篇。十二篇都是在同一個流程下完成的：照原樣重現問題、在 PostgreSQL 19.0 上驗證、整理成能直接用的寫法。*

Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。大表資料為自行產生。
