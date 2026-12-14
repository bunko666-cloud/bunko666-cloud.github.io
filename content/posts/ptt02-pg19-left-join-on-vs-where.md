---
title: "LEFT JOIN 的條件放 ON 還是 WHERE？月底對帳少了三位客戶的 PostgreSQL 19 實測"
date: 2026-12-14T11:17:10+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "LEFT JOIN", "NULL", "FULL JOIN", "LATERAL", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "同一個條件 status = 'paid'，寫在 ON 與寫在 WHERE，5 位客戶變成 2 位。在 PostgreSQL 19 上用同一組資料實測：外連接如何悄悄變成內連接、找沒有訂單的客戶（IS NULL）該怎麼寫、多層 LEFT JOIN、COUNT 與一對多重複計算、NULL 與 NOT IN、EXPLAIN 的計畫化簡、FULL JOIN，以及用 LATERAL 取每位客戶最新一筆。"
---

> **「PTT 真實問題 × PG 19」系列第 2 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現，一步一步看資料庫到底怎麼想。這一篇的靈感來自這則老問題：[詢問 SQL 結果（LEFT JOIN 的條件寫在 ON 與寫在 WHERE 有什麼不同）](https://www.ptt.cc/bbs/Database/M.1452252401.A.AE6.html)；同樣的疑問在 2023 年又出現過一次（[left join 表格後 where 的問題](https://www.ptt.cc/bbs/Database/M.1682531943.A.203.html)），可見這是 SQL 路上人人會踩的一個坑。上一篇在這裡：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)

![LEFT JOIN 的條件：寫在 ON 還是 WHERE](/images/posts/ptt02-pg19-left-join-on-vs-where/ptt02-hero.png)

## 月底對帳，少了三位客戶

月底了，業務助理小美要交一張「各客戶本月已付款訂單」的對帳表。老闆交代得很清楚：**每一位客戶都要列出來，沒有付款訂單的就留空**，他要拿這張表去追人。

小美想：客戶表 LEFT JOIN 訂單表，再加上「只看已付款」，簡單：

```sql
SELECT c.name, o.order_id, o.status
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.status = 'paid';
```

交出去之後，老闆皺著眉頭回來：「大雄、靜香、胖虎呢？他們明明是我們的客戶。」小美盯著螢幕想不通：我用的是 LEFT JOIN 啊，LEFT JOIN 不就是「左邊的都留著」嗎？

這就是十年前 PTT 上那位初學者的疑問：**條件寫在 `ON` 和寫在 `WHERE`，結果會不一樣嗎？為什麼？** 今天我們用一組 5 位客戶、8 張訂單的小資料，在 PostgreSQL 19 上把它一次講清楚。

## 先說結論（白話版）

把 LEFT JOIN 想成兩個動作，**順序固定**：

![ON 管配不配得上，WHERE 管這一列留不留](/images/posts/ptt02-pg19-left-join-on-vs-where/ptt02-order.png)

1. **先配對（JOIN，含 ON）。** 對左表的每一列，去右表找「配得上」的列。ON 裡的條件，是在定義「怎樣才算配得上」。找不到任何一列時，PostgreSQL **用一列全是 NULL 的右表資料補上**，這樣左表的這一列才不會消失。
2. **再過濾（WHERE）。** 配對（含補出來的 NULL 列）都完成之後，WHERE 才對**整個結果**逐列檢查，沒通過的就丟掉。

於是：

- 條件寫在 `ON`：沒有 paid 訂單的客戶，會被補上一列 NULL，**人還在**。
- 條件寫在 `WHERE`：那一列補出來的 NULL，`status` 是 NULL，`NULL = 'paid'` 不是 true，被丟掉，**人就不見了**。外連接的效果完全被抵消，實質上變成 INNER JOIN。

| 你想要的 | 條件寫在哪 |
|---|---|
| 左表全部保留，右表只配符合條件的 | 右表的條件寫在 `ON` |
| 過濾左表（例如只看台北客戶） | 左表的條件寫在 `WHERE`（寫在 ON 不會過濾左表！） |
| 找「沒有配對到」的左表列 | 條件寫在 `ON`，`WHERE` 只放「右表主鍵 IS NULL」 |
| INNER JOIN | ON 或 WHERE 都一樣，結果與計畫都相同 |

一句話口訣：**這個條件是在描述「右表要怎麼配」，還是在描述「這一列要不要出現在結果」？** 前者放 ON，後者放 WHERE。

## 六個常見陷阱

![六個常見陷阱](/images/posts/ptt02-pg19-left-join-on-vs-where/ptt02-traps.png)

1. **右表條件寫在 WHERE**——就是小美遇到的狀況。連軟刪除旗標（例如 `is_deleted = false`）寫在 WHERE，也一樣把沒有訂單的客戶弄不見。
2. **左表條件寫在 ON**——想「只看台北客戶」，卻寫成 `ON ... AND c.region = '台北'`：結果所有客戶仍然全部出現，只是非台北客戶沒配到任何訂單。ON 不會過濾左表。
3. **找「沒有訂單的客戶」，IS NULL 測錯欄位。** 要測右表**一定不為 NULL**的欄位（主鍵）。若測的是可能為 NULL 的欄位（像金額），有訂單但金額是 NULL 的客戶會被誤判成「沒有訂單」。
4. **COUNT(*) 和 COUNT(欄位) 不一樣。** 沒有訂單的客戶，LEFT JOIN 後仍有一列（補出來的 NULL 列）：`COUNT(*)` 算 1，`COUNT(o.order_id)` 才是 0。
5. **再 LEFT JOIN 一個「一對多」的表，金額被重複加總。** 一張訂單有三個明細，JOIN 之後那張訂單就出現三次，`SUM(amount)` 就加了三次。
6. **NOT IN 遇到 NULL。** 子查詢結果只要有一個 NULL，`NOT IN` 就整個回傳空。要「不在裡面」請用 `NOT EXISTS`。

## 一張圖看懂：規劃器也知道

PostgreSQL 的規劃器看得出「這個 WHERE 把補 NULL 的列全部濾光了」，於是**直接把 LEFT JOIN 改成 INNER JOIN 來執行**。你可以用 `EXPLAIN` 看到：

![EXPLAIN 計畫形狀](/images/posts/ptt02-pg19-left-join-on-vs-where/ptt02-plan.png)

（這裡只看計畫的形狀，不比較快慢。）

## 小結

- 想保留左表全部：**右表的條件放 ON**。
- 條件放 WHERE 之後，要自問：「右表補出來的 NULL 那一列，能不能通過這個條件？」不能，這個 LEFT JOIN 就已經變成 INNER JOIN 了。
- 要找「沒有配到」的列，請用 `LEFT JOIN ... WHERE 右表主鍵 IS NULL` 或 `NOT EXISTS`，兩者在 PostgreSQL 中被辨認成同一種 Anti Join。
- 一對多的 JOIN 之後要彙總，先彙總再 JOIN，或用 LATERAL。
- 「最新一筆」之類的需求，LATERAL 寫起來最直接。

---

## 下半場：硬核驗證

> 以下全部在 Rocky Linux 10.3、PostgreSQL 19.0 實機執行（2026-12-14），只做功能驗證與計畫形狀觀察，沒有任何效能或計時比較。我的 psql 設定是 AUTOCOMMIT off，所以腳本都有明確的 `BEGIN`／`COMMIT`；下面為了好讀省略。原貼沒有交代資料與資料庫細節，這裡用自己設計的資料還原它的概念。

### 0. 可重現的資料

```sql
BEGIN;
CREATE TABLE customers (customer_id int PRIMARY KEY, name text NOT NULL, region text NOT NULL);
CREATE TABLE orders (order_id int PRIMARY KEY, customer_id int REFERENCES customers, status text NOT NULL,
                     amount int, ordered_on date NOT NULL, is_deleted boolean NOT NULL DEFAULT false);
CREATE TABLE order_items (item_id int PRIMARY KEY, order_id int NOT NULL REFERENCES orders, sku text NOT NULL, qty int NOT NULL);
CREATE TABLE shipments (ship_id int PRIMARY KEY, order_id int NOT NULL REFERENCES orders, carrier text NOT NULL, shipped_on date NOT NULL);
INSERT INTO customers VALUES (1,'小美','台北'),(2,'阿明','台中'),(3,'大雄','高雄'),(4,'靜香','台北'),(5,'胖虎','台中');
INSERT INTO orders VALUES
 (101,1,'paid',500,'2026-11-05',false),      (102,1,'cancelled',300,'2026-11-10',false),
 (103,2,'paid',800,'2026-11-12',false),      (104,2,'paid',200,'2026-12-01',true),   -- 104 已軟刪除
 (105,3,'shipped',NULL,'2026-11-20',false),  (106,5,'cancelled',100,'2026-11-15',false),
 (107,NULL,'paid',50,'2026-12-02',false),                                            -- 107 訪客單，沒有客戶
 (109,1,'paid',500,'2026-12-05',false);
INSERT INTO order_items VALUES (1,101,'A-01',2),(2,101,'B-07',1),(3,102,'A-01',1),(4,103,'C-03',1),
                               (5,103,'C-04',2),(6,103,'C-05',1),(7,105,'B-07',5),(8,109,'A-01',1);
INSERT INTO shipments VALUES (1,101,'黑貓','2026-11-06'),(2,101,'新竹','2026-11-07'),(3,103,'黑貓','2026-11-13'),(4,105,'新竹','2026-11-21');
ANALYZE customers; ANALYZE orders; ANALYZE order_items; ANALYZE shipments;
COMMIT;
```

資料的設計是故意的：4 號靜香**完全沒有訂單**；3 號大雄只有一張**金額是 NULL** 的出貨單；5 號胖虎只有取消單；2 號阿明有一張**已軟刪除**的訂單；107 是**沒有客戶**的訪客單；1 號小美有兩張同樣 500 元的訂單。

### 1. ON 與 WHERE：同一個條件，不同的結果

```sql
-- 案例一：條件寫在 ON
SELECT c.customer_id, c.name, o.order_id, o.status FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id AND o.status = 'paid' ORDER BY 1, 3;
-- 案例二：條件寫在 WHERE
SELECT c.customer_id, c.name, o.order_id, o.status FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id WHERE o.status = 'paid' ORDER BY 1, 3;
```

| 案例一（ON）：7 列 | 案例二（WHERE）：4 列 |
|---|---|
| 小美 101 paid、小美 109 paid | 小美 101 paid、小美 109 paid |
| 阿明 103 paid、阿明 104 paid | 阿明 103 paid、阿明 104 paid |
| 大雄 NULL、靜香 NULL、胖虎 NULL | （3 位客戶消失） |

原貼的情境是「右表完全不符合條件」，我用一個不存在的狀態 `'refunded'` 還原：

```sql
SELECT 'ON' AS form, count(*) FROM customers c LEFT JOIN orders o ON o.customer_id = c.customer_id AND o.status = 'refunded'
UNION ALL
SELECT 'WHERE', count(*) FROM customers c LEFT JOIN orders o ON o.customer_id = c.customer_id WHERE o.status = 'refunded';
```

結果是 `ON = 5`、`WHERE = 0`：條件寫在 ON，筆數等於左表筆數；寫在 WHERE，一列都不剩。這正是當年討論裡的一句話：「假設 B 不滿足條件，案例一的筆數是 A，案例二是 0」。

**補救嘗試：`WHERE o.status = 'paid' OR o.order_id IS NULL`** 得到 5 列：靜香（沒有訂單）回來了，但**大雄與胖虎仍然消失**（他們有訂單，只是不是 paid），所以它與「條件寫在 ON」並不等價。

**軟刪除旗標**也是同一個道理：

| 寫法 | 結果 |
|---|---|
| `WHERE o.is_deleted = false` | 6 列，靜香消失（104 也被濾掉） |
| `ON ... AND o.is_deleted = false` | 7 列，靜香留著，104 不出現 |

**左表的條件寫在 ON，不會過濾左表：**

| 寫法 | 結果 |
|---|---|
| `ON o.customer_id = c.customer_id AND c.region = '台北'` | 7 列：5 位客戶全在，只有小美的訂單（3 列）配得到，阿明、大雄、靜香、胖虎的訂單欄位都是 NULL |
| `WHERE c.region = '台北'` | 4 列：小美 3 列 + 靜香 |

**INNER JOIN：** 條件寫 ON 或 WHERE，結果都是 4 列（小美 101、109；阿明 103、104），計畫也完全相同（見第 6 節）。

### 2. IS NULL 反連接：找「沒有……」的客戶

```sql
-- A 沒有任何訂單的客戶
SELECT c.customer_id, c.name FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id WHERE o.order_id IS NULL;
-- B 沒有「已付款」訂單的客戶：條件放 ON，IS NULL 放 WHERE
SELECT c.customer_id, c.name FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id AND o.status = 'paid' WHERE o.order_id IS NULL;
```

| 寫法 | 結果 |
|---|---|
| A | 靜香 |
| B | 大雄、靜香、胖虎 |
| C 錯：`WHERE o.order_id IS NULL AND o.status <> 'paid'` | **0 列**（IS NULL 與 `<>` 互相矛盾） |
| D 錯：`WHERE o.amount IS NULL` | 大雄、靜香（大雄有訂單 105，金額是 NULL，被誤判成沒有訂單） |
| `NOT EXISTS`（無條件／paid） | 靜香；大雄、靜香、胖虎，與 A、B 相同 |

計畫形狀：A 與 `NOT EXISTS` 都是 `Hash Right Anti Join`；D 因為 `amount IS NULL` 在補出來的 NULL 列上也成立（不是「嚴格」條件），所以保持外連接：

```
 Hash Right Join
   Hash Cond: (o.customer_id = c.customer_id)
   Filter: (o.amount IS NULL)
```

### 3. 多層 LEFT JOIN：每一層的條件放在哪

客戶 → 訂單 → 出貨，兩層 LEFT JOIN，沒有任何過濾時是 9 列。然後在不同位置放入「只看黑貓出貨」：

```sql
-- B 條件在第二個 ON
... LEFT JOIN shipments s ON s.order_id = o.order_id AND s.carrier = '黑貓'
-- C 條件在 WHERE
... LEFT JOIN shipments s ON s.order_id = o.order_id WHERE s.carrier = '黑貓'
-- E 用括號把 orders JOIN shipments 包成一組，整組再 LEFT JOIN 到客戶
SELECT ... FROM customers c
LEFT JOIN (orders o JOIN shipments s ON s.order_id = o.order_id AND s.carrier = '黑貓') ON o.customer_id = c.customer_id;
```

| 寫法 | 列數 | 結果 |
|---|---|---|
| 沒有過濾 | 9 | 小美 101 有兩次出貨（黑貓、新竹），所以 101 出現兩列 |
| B：第二個 ON | 8 | 客戶、訂單全留；非黑貓的出貨欄位變 NULL（大雄 105 的新竹出貨也變 NULL） |
| C：WHERE | 2 | 兩層外連接都消失，只剩小美 101、阿明 103 |
| D：`WHERE o.status = 'paid'` | 5 | 第一層消失（只剩有 paid 訂單的客戶），第二層（出貨）仍是外連接：101 兩列、109、103、104 |
| E：括號包組 | 5 | **客戶全留**，只有小美、阿明配到黑貓出貨訂單，其餘三位是 NULL |

B 與 E 的差別要注意：B 保留「每一張訂單」，E 只保留「有黑貓出貨的訂單」，客戶都在。想要的是哪一個，要先想清楚。

### 4. COUNT(*)、COUNT(欄位) 與一對多重複計算

```sql
SELECT c.customer_id, c.name,
       count(*) AS cnt_star, count(o.order_id) AS cnt_orders, count(o.amount) AS cnt_amount,
       sum(o.amount) AS sum_amount, coalesce(sum(o.amount), 0) AS sum_or_0
FROM customers c LEFT JOIN orders o ON o.customer_id = c.customer_id AND NOT o.is_deleted
GROUP BY 1, 2 ORDER BY 1;
```

| customer_id | name | cnt_star | cnt_orders | cnt_amount | sum_amount | sum_or_0 |
|---|---|---|---|---|---|---|
| 1 | 小美 | 3 | 3 | 3 | 1300 | 1300 |
| 2 | 阿明 | 1 | 1 | 1 | 800 | 800 |
| 3 | 大雄 | 1 | 1 | **0** | NULL | 0 |
| 4 | 靜香 | **1** | **0** | 0 | NULL | 0 |
| 5 | 胖虎 | 1 | 1 | 1 | 100 | 100 |

靜香沒有訂單，`COUNT(*)` 卻是 1（補出來的那一列）；`COUNT(o.order_id)` 才是 0。大雄有一張訂單但金額是 NULL，`SUM` 回傳 NULL，需要 `COALESCE`。

再多 LEFT JOIN 一個一對多的明細表之後：

```sql
SELECT c.customer_id, c.name, count(*) AS joined_rows, count(DISTINCT o.order_id) AS orders,
       sum(o.amount) AS wrong_sum, sum(DISTINCT o.amount) AS distinct_trap
FROM customers c LEFT JOIN orders o ON o.customer_id = c.customer_id AND NOT o.is_deleted
LEFT JOIN order_items i ON i.order_id = o.order_id GROUP BY 1, 2 ORDER BY 1;
```

| name | joined_rows | orders | wrong_sum | distinct_trap | 正確總額 |
|---|---|---|---|---|---|
| 小美 | 4 | 3 | **1800** | **800** | 1300 |
| 阿明 | 3 | 1 | **2400** | 800 | 800 |
| 大雄 | 1 | 1 | NULL | NULL | 0 |
| 靜香 | 1 | 0 | NULL | NULL | 0 |
| 胖虎 | 1 | 1 | 100 | 100 | 100 |

阿明一張 800 元的訂單有三個明細，被加了三次變 2400。`SUM(DISTINCT amount)` 看起來像解法，**但小美有兩張同樣 500 元的訂單，DISTINCT 把其中一張吃掉了**，得到 800 而不是 1300，是更隱蔽的錯。修法是**先各自彙總再 JOIN**：

```sql
SELECT c.customer_id, c.name, coalesce(o.n_orders, 0) AS n_orders, coalesce(o.total, 0) AS total, coalesce(i.n_items, 0) AS n_items
FROM customers c
LEFT JOIN (SELECT customer_id, count(*) AS n_orders, sum(amount) AS total FROM orders WHERE NOT is_deleted GROUP BY customer_id) o ON o.customer_id = c.customer_id
LEFT JOIN (SELECT o2.customer_id, sum(i2.qty) AS n_items FROM orders o2 JOIN order_items i2 ON i2.order_id = o2.order_id
           WHERE NOT o2.is_deleted GROUP BY o2.customer_id) i ON i.customer_id = c.customer_id
ORDER BY 1;
```

結果：小美 3 張／1300／5 件、阿明 1／800／4、大雄 1／0／5、靜香 0／0／0、胖虎 1／100／0。（用 `LEFT JOIN LATERAL` 做小計，結果完全相同。）

### 5. NULL 的三值邏輯

| 運算式 | 結果 |
|---|---|
| `NULL = NULL`、`NULL <> 'x'` | NULL（不是 true，WHERE 不會留） |
| `NULL IS NULL`、`NULL IS NOT DISTINCT FROM NULL`、`1 IS DISTINCT FROM NULL` | true |
| `4 NOT IN (1, 2, NULL)` | **NULL** |
| `4 NOT IN (1, 2)` | true |
| `1 NOT IN (1, 2, NULL)` | false |

- **LEFT JOIN 後用 `<>`：** `WHERE o.status <> 'paid'` 回傳 3 列（102、105、106），靜香（補出來的 NULL）不在；改成 `IS DISTINCT FROM 'paid'` 回傳 4 列，靜香回來了。
- **欄位本身有 NULL：** `WHERE amount <> 300` 回傳 6 列，沒有金額是 NULL 的 105；`IS DISTINCT FROM 300` 回傳 7 列。
- **JOIN 鍵是 NULL：** 訪客單 107 的 `customer_id` 是 NULL，`ON c.customer_id = o.customer_id` 永遠配不到任何客戶（`NULL = 任何值` 都不是 true），所以在「訂單 LEFT JOIN 客戶」裡 107 的客戶欄位是 NULL。
**NOT IN 與 NOT EXISTS：**

| 寫法 | 結果 |
|---|---|
| `NOT IN (SELECT customer_id FROM orders)` | **0 列**（107 的 customer_id 是 NULL） |
| `NOT IN (... WHERE customer_id IS NOT NULL)` | 靜香 |
| `NOT EXISTS (...)` | 靜香 |

### 6. EXPLAIN：外連接被化簡

用 `EXPLAIN (COSTS OFF)` 看計畫形狀。同一個查詢，只改條件位置：

| 寫法 | 計畫的連接節點 |
|---|---|
| 條件在 ON | `Hash Right Join`（orders 在外層掃描、customers 建 Hash，語意仍是 LEFT JOIN） |
| `WHERE o.status = 'paid'` | `Hash Join`（**化簡成內連接**） |
| `WHERE o.order_id IS NOT NULL` | `Hash Join` |
| `WHERE o.status = 'paid' OR o.order_id IS NULL` | `Hash Right Join`，條件變成 `Filter` |
| `WHERE coalesce(o.status, 'none') = 'paid'` | `Hash Right Join` + Filter |
| `WHERE o.status IS DISTINCT FROM 'paid'` | `Hash Right Join` + Filter |
| `WHERE o.order_id IS NULL` | `Hash Right Anti Join` |
| INNER JOIN，條件在 ON 或 WHERE | 兩個計畫完全相同：`Hash Join`，orders 上有 `Filter: (status = 'paid'::text)` |

白話：只要 WHERE 的條件在「右表欄位是 NULL」時**一定不成立**（嚴格條件），規劃器就知道補出來的 NULL 列必死無疑，直接把外連接改成內連接；條件若會讓 NULL 通過（OR ... IS NULL、COALESCE、IS DISTINCT FROM），外連接就保留。

多層的情況：

```
-- 出貨條件在第二個 ON（兩層都保留外連接）
 Hash Left Join
   ->  Hash Right Join
         ...
-- 出貨條件在 WHERE（兩層都化簡）
 Hash Join
   ->  Hash Join
         ...
-- WHERE o.status = 'paid'（只有第一層化簡）
 Hash Left Join
   ->  Hash Join
         ...
```

出貨條件放在 WHERE 時，**連第一層（客戶 → 訂單）也被化簡了**，因為出貨的連接條件 `s.order_id = o.order_id` 本身要求 `o.order_id` 不是 NULL；而只對 orders 做 WHERE 時，第二層（出貨）仍然是 Left Join。

### 7. FULL JOIN 加過濾

FULL JOIN 兩邊對不上的列都留，客戶表與訂單表會得到 9 列：靜香（沒有訂單）與訪客單 107（沒有客戶）都出現。

| 寫法 | 列數 | 結果與計畫 |
|---|---|---|
| 沒有 WHERE | 9 | `Hash Full Join` |
| `WHERE c.region = '台北'` | 4 | 小美 3 列 + 靜香，訪客單消失；計畫是 `Hash Right Join`（實質 LEFT JOIN） |
| `WHERE o.status = 'paid'` | 5 | 靜香消失，訪客單 107 還在；`Hash Left Join`（實質 RIGHT JOIN） |
| 兩邊都過濾 | 2 | `Hash Join`（實質 INNER JOIN） |
| 條件放 ON：`ON ... AND o.status = 'paid'` | 11 | **孤兒列**：102、105、106、107 都出現在「客戶是 NULL」的列，但其中 102、105、106 其實有客戶，只是不符合 ON 的條件 |
| 先在子查詢過濾 `(SELECT * FROM orders WHERE status = 'paid') o` 再 FULL JOIN | 8 | 客戶全留，paid 訂單全留，訪客單 107 也在 |

FULL JOIN 最適合的用途是**對帳**：`WHERE c.customer_id IS NULL OR o.order_id IS NULL` 一次找出兩邊對不上的列，結果是靜香與 107。

### 8. LATERAL：取每位客戶「最新的一筆」

```sql
SELECT c.customer_id, c.name, l.order_id, l.ordered_on, l.status
FROM customers c
LEFT JOIN LATERAL (
  SELECT o.order_id, o.ordered_on, o.status FROM orders o
  WHERE o.customer_id = c.customer_id AND NOT o.is_deleted
  ORDER BY o.ordered_on DESC, o.order_id DESC LIMIT 1) l ON true
ORDER BY 1;
```

| customer_id | name | order_id | ordered_on | status |
|---|---|---|---|---|
| 1 | 小美 | 109 | 2026-12-05 | paid |
| 2 | 阿明 | 103 | 2026-11-12 | paid |
| 3 | 大雄 | 105 | 2026-11-20 | shipped |
| 4 | 靜香 | NULL | NULL | NULL |
| 5 | 胖虎 | 106 | 2026-11-15 | cancelled |

重點：

- `LEFT JOIN LATERAL ... ON true` 保留沒有訂單的靜香；改成 `CROSS JOIN LATERAL`（或 `JOIN LATERAL ... ON true`）靜香就消失了（4 列）。
- **過濾放在 LATERAL 裡面還是外面，結果不同。** 阿明最新的一張是已刪除的 104：過濾（`NOT o.is_deleted`）寫在 LATERAL 裡面，取到 103；若先取最新一張再於外面 `WHERE l.is_deleted = false`，取到的是 104，被濾掉，阿明整個消失（0 列）。這是「先取、再過濾」與「先過濾、再取」的差別。
- `ORDER BY` 要加上唯一的 tie-break（這裡是 `order_id DESC`），同一天有兩張訂單時結果才穩定。
- 改成 `LIMIT 2` 就是每位客戶最近兩張（小美：109、102）。
- 用 `DISTINCT ON` 與 `ROW_NUMBER() OVER (PARTITION BY ...)` 寫出同一個結果，三者互相做 `EXCEPT` 比對，四個方向都是 0 列，結果完全一致。
- 計畫形狀：`Nested Loop Left Join` → `Limit` → `Sort` → `Seq Scan on orders`（Filter 同時含 `NOT is_deleted` 與 `customer_id = c.customer_id`）。

### 9. 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能，計畫只看形狀（`COSTS OFF`），表很小，因此計畫的選擇（Hash Join）不代表大表的情況。
- 原貼沒有說明資料與資料庫，這裡的資料是自己設計的，用來還原「ON 與 WHERE 結果不同」的概念。
- 外連接化簡是規劃器的行為，語意本身不受影響：化簡前後的結果一定一樣，改變結果的是你把條件寫在哪裡。

### 延伸閱讀

- 上一篇：[先 DELETE 再 INSERT，為什麼說「資料重複」？](/posts/ptt01-pg19-delete-insert-unique-violation/)
- PostgreSQL 官方文件：[FROM 子句與 JOIN](https://www.postgresql.org/docs/current/queries-table-expressions.html)、[LATERAL 子查詢](https://www.postgresql.org/docs/current/queries-table-expressions.html#QUERIES-LATERAL)、[比較函式與運算子（IS DISTINCT FROM）](https://www.postgresql.org/docs/current/functions-comparison.html)、[子查詢運算式（NOT IN / NOT EXISTS）](https://www.postgresql.org/docs/current/functions-subquery.html)、[EXPLAIN](https://www.postgresql.org/docs/current/sql-explain.html)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
