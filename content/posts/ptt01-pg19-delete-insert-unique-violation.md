---
title: "先 DELETE 再 INSERT，為什麼說「資料重複」？交易裡的 PostgreSQL 19 唯一鍵解剖"
date: 2026-12-14T10:50:06+08:00
draft: false
tags: ["PostgreSQL", "PostgreSQL 19", "MVCC", "unique constraint", "MERGE", "INSERT ON CONFLICT", "PTT 真實問題 × PG 19"]
categories: ["資料庫實戰"]
summary: "一個流傳多年的說法是「DELETE 還沒 commit，所以 INSERT 同一個鍵會重複」。在 PostgreSQL 19 上實測：單一交易裡先 DELETE 再 INSERT 同一個鍵完全沒問題；真正會出錯的是五種藏在 NOT EXISTS 後面的情況，以及兩個連線同時搶同一個鍵。最後用 MERGE 與 ON CONFLICT 取代 DELETE + INSERT。"
---

> **「PTT 真實問題 × PG 19」系列第 1 篇。** 這個系列從 PTT Database 板上真實出現過的問題出發，用 PostgreSQL 19 實機重現、一步一步拆開來看資料庫到底看到了什麼。這一篇的靈感來自這則老問題：[交易時先 Delete 再 Insert 出現違反條件約束](https://www.ptt.cc/bbs/Database/M.1456816355.A.7F3.html)。

![先 DELETE 再 INSERT，為什麼說資料重複？](/images/posts/ptt01-pg19-delete-insert-unique-violation/ptt01-hero.png)

## 一個很台灣的辦公室故事

小美是中小企業的資訊窗口。每天早上 8 點之前，ERP 會把「今天的料號清單」匯出到 A 表；報表系統讀的是 B 表。兩張表都有一個 8 碼英數的料號 `id`，B 表的 `id` 是主鍵。

小美的同步流程很直覺，她怕做一半停電，所以包在交易裡：

```sql
BEGIN;
DELETE FROM b;                                   -- 先清空舊的
INSERT INTO b (id, c1, c2)                       -- 再把 A 的資料放進去
SELECT id, c1, c2 FROM a
WHERE NOT EXISTS (SELECT 1 FROM b WHERE b.id = a.id);   -- 保險：已經有的不要重複放
COMMIT;
```

某天早上，這段程式突然丟出：

```
ERROR:  duplicate key value violates unique constraint "b_pkey"
DETAIL:  Key (id)=(A0000002) already exists.
```

奇怪了，B 明明剛剛才清空，而且還有 `NOT EXISTS` 在擋重複。更怪的是，**把 `DELETE` 拿掉**，同一段 `INSERT` 反而不會報錯。

她問了同事，同事很有把握：「DELETE 還沒 commit，舊資料還在，當然不能 INSERT 一樣的鍵啊。」於是她改成「先複製一份 B 到 C、分段 commit」，程式越寫越長，卻還是心裡不踏實。

這個說法聽起來很合理，但在 PostgreSQL 裡**是錯的**。今天我們用 PostgreSQL 19 把它拆開來看，也順便看看小美的報錯到底是哪裡來的。

## 先說結論（白話版）

1. **同一個交易看得見自己做的 DELETE。** 你刪掉的列，在你自己眼中已經不存在，所以再 INSERT 一樣的鍵是可以的。小美的寫法，如果資料本身沒問題，**一次都不會報錯**。
2. **「還沒 commit」只對別人有意義。** 另一個連線看得見舊列、也看不見你新插的列；它想插同一個鍵時會排隊等你，等你 commit 之後才知道自己有沒有撞到。
3. **所以小美的錯誤另有原因。** 她的 `NOT EXISTS` 在「B 還有舊資料」的時候替她擋掉了很多問題；一旦先把 B 清空，這道保險就失效，藏在來源資料裡的問題才浮出來。
4. **不需要複製到 C、不需要分段 commit。** PostgreSQL 的 `MERGE` 與 `INSERT ... ON CONFLICT DO UPDATE` 就是為這件事設計的，比「刪光再插」更安全，來源有問題時會明確告訴你，而不是悄悄吞掉。

## 交易看見了什麼：一張圖

![時間線：兩個連線與同一個鍵](/images/posts/ptt01-pg19-delete-insert-unique-violation/ptt01-timeline.png)

- 左邊那條（你）：DELETE → INSERT → COMMIT，一路順暢。
- 右邊那條（別的連線）：在你 COMMIT 之前，它看到的還是舊資料；想動同一個鍵就得**排隊**。你 COMMIT 以後它才醒來，這時它會發現「鍵已經被你換成新資料」，視它用的寫法而定，會得到錯誤、被悄悄略過，或正確地變成更新。

PostgreSQL 做這件事的方法叫 MVCC（多版本並行控制）：資料列從來不是「就地改寫」，DELETE 只是在舊列上蓋一個「第 N 號交易刪除」的章，INSERT 則是另外放一列新的。每個人拿自己的「快照」去看，決定哪一列算數。你自己這筆交易（第 N 號）看舊列，就會判定「我自己刪的，不算」。

![heap 與 xmin/xmax](/images/posts/ptt01-pg19-delete-insert-unique-violation/ptt01-heap.png)

## 真正會報錯的五種情況

小美的程式沒問題，但她的資料可能有問題。下面五種，都是我在 PostgreSQL 19 上實際重現過、**「不刪除時沒事，先刪除反而報錯」**的情況：

![五個原因](/images/posts/ptt01-pg19-delete-insert-unique-violation/ptt01-causes.png)

1. **來源表自己有重複的鍵。** A 如果沒有真的設唯一限制，同一個 `id` 出現兩次。B 還有舊資料時，`NOT EXISTS` 看到 B 已有該鍵就略過了；B 清空後，兩筆都要插，第二筆撞第一筆。（注意：同一句 INSERT 內的重複，`NOT EXISTS` 看的是「語句開始時」的快照，永遠擋不到。）
2. **B 其實還有第二個唯一限制。** 例如 `email` 也設了 UNIQUE。A 裡兩個不同的 `id` 帶了相同的 email；B 有舊資料時被 `NOT EXISTS`（只比 id）略過，清空後就撞了。
3. **比對規則（collation）不一致。** B 的鍵用不分大小寫的規則，A 分大小寫：「ab000001」與「AB000001」在 A 是兩筆、在 B 是同一個。
4. **觸發程序（trigger）在背後寫別的表。** 你以為只動 B，其實 trigger 還寫了一張紀錄表，而那張紀錄表有自己的主鍵。錯誤訊息的 CONTEXT 會直接告訴你是哪個函式、哪一行。
5. **DEFERRABLE INITIALLY DEFERRED。** 唯一鍵被設成「延到 COMMIT 才檢查」。你的 INSERT 全都成功，直到最後一刻 COMMIT 才爆，整個交易還會被一起回滾。

> **看錯誤訊息的小訣竅：** PostgreSQL 的唯一鍵錯誤會直接寫出**是哪條限制（constraint 名稱）、哪個欄位、哪個值**。第一件事不是猜，是看 `"b_pkey"` 還是 `"b2_c1_key"`，它會告訴你是哪一個鍵撞了。

## 兩個人同時做，會怎樣？

如果夜間排程與人工補跑同時各做一次「DELETE 再 INSERT 同一批鍵」，才是「還沒 commit」真正出現的地方。我用兩個 psql 連線，在三種隔離等級下各跑一遍（細節在後半段）：

| 情境 | 第二個連線的結果 |
|---|---|
| READ COMMITTED（預設）、鍵原本就存在 | DELETE 先排隊；等第一個 COMMIT 後刪到 0 列，接著 INSERT 報 `23505` |
| 同上，但 INSERT 帶 `WHERE NOT EXISTS` | **不報錯，但自己要寫的資料被悄悄丟掉**（INSERT 0 0） |
| REPEATABLE READ / SERIALIZABLE | `40001` 序列化失敗，**重試整個交易就好** |
| `INSERT ... ON CONFLICT DO UPDATE` | 排隊後變成更新，沒有錯誤 |
| `MERGE`（鍵已存在） | 排隊後重新判斷為「已存在」，正確更新 |

最麻煩的是第二列：**沒有錯誤訊息，但資料不是你以為的那樣**。這是 `NOT EXISTS` 防重複在並行下最容易被忽略的副作用。

## 正確的做法：不要刪，讓資料庫比對

「刪光再插」其實有兩個問題：一是上面那些五花八門的失敗；二是即使整個在一個交易內完成，也會讓**交易期間**的 B 一直「被你鎖著」，其他人想更新同一批鍵都得排隊。更自然的寫法是讓資料庫自己比對：

**只要「有就更新、沒有就新增」**（不刪除 A 沒有的列）：

```sql
BEGIN;
INSERT INTO b (id, c1, c2)
SELECT id, c1, c2 FROM a
ON CONFLICT (id) DO UPDATE
   SET c1 = EXCLUDED.c1, c2 = EXCLUDED.c2;
COMMIT;
```

**要 B 變得跟 A 完全一樣**（更新、新增、並且刪除 A 裡已經沒有的列），PostgreSQL 17 以後用 `MERGE` 一次完成：

```sql
BEGIN;
MERGE INTO b
USING a ON b.id = a.id
WHEN MATCHED THEN
  UPDATE SET c1 = a.c1, c2 = a.c2
WHEN NOT MATCHED BY TARGET THEN
  INSERT (id, c1, c2) VALUES (a.id, a.c1, a.c2)
WHEN NOT MATCHED BY SOURCE THEN
  DELETE;
COMMIT;
```

兩者都有一個好處：**如果 A 有重複的鍵，它們不會悄悄被吞掉，而是明確報錯**（`21000`：command cannot affect row a second time）。這不是壞事。問題被早點抓出來，比日後報表默默錯一筆好得多。你再決定要用哪一筆（例如 `DISTINCT ON (id) ... ORDER BY id, c2 DESC`）。

## 小結

- 「DELETE 還沒 commit」**不是**同一個交易裡 INSERT 失敗的原因；同一個交易看得到自己的刪除。
- 它只是別的連線排隊等待的原因。
- 想知道自己的錯誤是哪一種，讀 `constraint` 名稱與 `CONTEXT`；五種原因加並行，幾乎涵蓋了「不刪沒事、刪了才錯」的所有情況。
- 同步兩張表時，優先用 `MERGE` 或 `ON CONFLICT DO UPDATE`，不要刪光再插，更不需要複製到暫存表分段 commit。

---

## 下半場：硬核驗證

> 以下全部在 Rocky Linux 10.3、PostgreSQL 19.0 實機執行（2026-12-14），只做功能驗證，沒有任何效能或計時測試。我的 psql 設定是 AUTOCOMMIT off，所以所有腳本都有明確的 `BEGIN`／`COMMIT`。原貼沒有說明 A 表是否真的有唯一限制、有沒有 trigger，所以下面不是「推論作者的資料庫有什麼問題」，而是列出**會讓這個寫法出錯的機制**，並逐一重現。

### 0. 可重現的資料

```sql
CREATE EXTENSION IF NOT EXISTS pageinspect;      -- 看 heap 用；需要 contrib

BEGIN;
CREATE TABLE b (id char(8) PRIMARY KEY, c1 text, c2 int);
CREATE TABLE a (id char(8),               c1 text, c2 int);   -- 故意不設主鍵（來源通常沒有）
INSERT INTO b VALUES ('A0000001','old-1',1),('A0000002','old-2',2),('A0000003','old-3',3);
INSERT INTO a VALUES ('A0000002','new-2',20),('A0000003','new-3',30),
                     ('A0000004','new-4',40),('A0000005','new-5',50);
COMMIT;
```

### 1. 基準：單一連線，先 DELETE 再 INSERT 同一個鍵

```sql
BEGIN;
DELETE FROM b;                                  -- DELETE 3
SELECT count(*) FROM b;                         -- 0：自己看不到自己刪的
INSERT INTO b (id, c1, c2)
SELECT id, c1, c2 FROM a
WHERE NOT EXISTS (SELECT 1 FROM b WHERE b.id = a.id);   -- INSERT 0 4
COMMIT;
```

結果：DELETE 3、count 0、INSERT 0 4，最後 B 是 A0000002..5 的 new 版本。沒有錯誤。對照組：不先 DELETE，同一個 INSERT 只補了 A0000004、A0000005（INSERT 0 2）。沒有 `NOT EXISTS`、先 DELETE 後 INSERT，一樣是 4 列。連 `TRUNCATE` 都可以放進交易，ROLLBACK 後 4 列照舊。

### 2. 用 pageinspect 看資料列：舊列為什麼不算數

在交易內查 `txid_current()` 是 7013；舊資料是 7012 提交的：

| 步驟 | heap 狀態（t_xmin / t_xmax） | 說明 |
|---|---|---|
| DELETE 前 | 3 列：7012 / 0 | 活著 |
| DELETE 後 | 3 列：7012 / **7013** | 被「我自己」蓋章刪除，自己看不到，別人在我 commit 前仍看得到 |
| 重新 INSERT 同鍵 | 另外多 2 列（xmin 7013 / xmax 0）；舊列仍在 | 索引（btree）中同一個鍵新舊各一個條目，共 5 個條目 |

唯一性檢查發現舊條目的 xmax 是**自己的交易號**時，就視為已刪除，不算衝突；這就是為什麼單一交易裡可以「刪完再插」。（實際上在 VACUUM 清掉舊列之前，索引裡新舊條目並存。）

### 3. 五種會失敗的情況，逐項重現

每一項都是「不先刪：成功（或被 NOT EXISTS 悄悄略過）」對「先刪：23505」。

| # | 情況 | 不先刪 | 先刪 |
|---|---|---|---|
| 1 | 來源 `a_stage` 有重複 `A0000002` | INSERT 0 1（重複的被「B 已有」擋住） | `23505` `"b_pkey"` Key (id)=(A0000002) |
| 1b | 同一句 INSERT 內來源就有兩筆 A0000009 | — | `23505` `"b_pkey"` Key (id)=(A0000009)（即使有 NOT EXISTS） |
| 2 | B 另有 `c1 UNIQUE`，A 兩個不同 id 同值 | INSERT 0 0 | `23505` `"b2_c1_key"` Key (c1)=(dup@example) |
| 3 | B 的鍵是不分大小寫的 ICU collation，A 有 ab000001 / AB000001 | INSERT 0 0 | `23505` `"b_ci_pkey"` Key (id)=(AB000001) |
| 4 | B 上 BEFORE INSERT trigger 寫紀錄表（紀錄表 id 為 PK） | INSERT 0 2 | `23505` `"b3_log_pkey"`，CONTEXT: `PL/pgSQL function b3_log_ins() line 3 at SQL statement` |
| 5 | B 的主鍵是 `DEFERRABLE INITIALLY DEFERRED` | 同鍵兩列 INSERT 0 2 **成功** | **COMMIT 時** `23505` `"b4_pkey"`，交易回滾（之後 count = 0） |

第 3 項用到的非決定性 collation 長這樣：

```sql
CREATE COLLATION ci (provider = icu, locale = 'und-u-ks-level2', deterministic = false);
CREATE TABLE b_ci (id text COLLATE ci PRIMARY KEY, c1 text);
```

第 5 項補充：若在交易內執行 `SET CONSTRAINTS ALL IMMEDIATE`，錯誤就會在第二個 INSERT 當場出現，而不是等到 COMMIT。

### 4. 兩個連線：時間線與阻塞

我用三個 psql 連線：S1、S2 負責動作，S3 專門查 `pg_stat_activity` 與 `pg_blocking_pids()`。以預設 READ COMMITTED、鍵 A0000002 已存在為例（c1）：

| 步驟 | 連線 | 動作 | 結果 |
|---|---|---|---|
| 1 | S1 | BEGIN; DELETE ... WHERE id='A0000002'; INSERT 同鍵（值 s1-new） | DELETE 1、INSERT 0 1（未 commit） |
| 2 | S2 | BEGIN; DELETE ... WHERE id='A0000002' | **卡住**；S3 看到 `wait_event_type = Lock`，`pg_blocking_pids = {S1 的 pid}` |
| 3 | S1 | COMMIT | S2 的 DELETE 醒來：**DELETE 0**（S2 的 DELETE 語句快照是在 S1 提交之前拍的，那時 S1 新插的列還不存在，所以什麼也刪不到） |
| 4 | S2 | INSERT 同鍵 | `ERROR 23505 ... "b_pkey"` Key (id)=(A0000002) already exists |

換成 `INSERT ... WHERE NOT EXISTS`：步驟 4 變成 **INSERT 0 0**，沒有報錯，S2 的資料沒有進去，最後保留的是 S1 的版本。

完整的兩連線結果（全部用 b 表重設資料後各跑一次）：

| 情境 | 結果 |
|---|---|
| c1 RC、鍵已存在、plain INSERT | S2 DELETE 卡住 → DELETE 0 → INSERT `23505 b_pkey` |
| c1b 同上，INSERT 帶 NOT EXISTS | S2 DELETE 0、INSERT 0 0（無錯誤，S2 的值遺失） |
| c2 RC、鍵原本不存在（A0000099）、S1 COMMIT | S2 DELETE 0（不用等）、S2 INSERT 卡住 → S1 COMMIT 後 `23505 b_pkey` |
| c2b 同上、S1 改 ROLLBACK | S2 INSERT 0 1 |
| c3 S1 **只 DELETE**（未 commit） | S1 看到 0 列，S2 仍看到 old-2；S2 INSERT 卡住；S1 COMMIT 後 INSERT 0 1 |
| c3b 同 c3，S1 改 ROLLBACK | S2 INSERT `23505`（舊列還在） |
| c4 REPEATABLE READ、鍵已存在 | S2 DELETE 卡住 → `ERROR 40001: could not serialize access due to concurrent delete`；ROLLBACK 後新交易重試成功 |
| c5 SERIALIZABLE、鍵已存在 | 同 40001 concurrent delete |
| c5b SERIALIZABLE、新鍵、NOT EXISTS | S2 INSERT 卡住 → `40001: could not serialize access due to read/write dependencies among transactions`，Reason code: Canceled on identification as a pivot, during conflict in checking；HINT: The transaction might succeed if retried. |
| c5c REPEATABLE READ、新鍵、plain INSERT | `23505 b_pkey`（不是 40001） |

c3、c3b 是 「DELETE 還沒 commit」說法**真正成立的場景**：S1 的刪除還沒結束，S2 看不到也撞不到，插入同鍵就必須等 S1 的結果。S1 提交，S2 通過；S1 回滾，舊列復活，S2 撞上它。

兩個小提醒：

- REPEATABLE READ 與 SERIALIZABLE 的 `40001` 是「請整個交易重來」的訊號，應用程式要有重試機制；它不是 bug。
- REPEATABLE READ 下對「新鍵」做 plain INSERT 撞唯一鍵時，PostgreSQL 回的是 `23505` 而不是 `40001`（c5c）。要不要把唯一鍵衝突當成可重試，是應用層的決定。（我只測了 REPEATABLE READ 這一格。）

### 5. UPDATE 改鍵：立即檢查與 DEFERRABLE

另一種常見做法是「不刪，直接把鍵 +1」。唯一鍵預設是**逐列**立即檢查，所以結果與更新順序有關：

```sql
BEGIN;
CREATE TABLE t_imm (id int UNIQUE);
INSERT INTO t_imm VALUES (1),(2),(3);
COMMIT;

BEGIN;
UPDATE t_imm SET id = id + 1;    -- ERROR 23505 "t_imm_id_key" Key (id)=(2) already exists（先更新到 1→2 就撞）
ROLLBACK;

BEGIN;
UPDATE t_imm SET id = id - 1;    -- UPDATE 3：1,2,3 → 0,1,2，剛好依序騰出位子
COMMIT;
```

互換兩列（`SET id = 3 - id WHERE id IN (1,2)`）在立即檢查下同樣失敗。把唯一鍵改成 `DEFERRABLE INITIALLY DEFERRED`，互換與 +1 都成功（檢查延到 COMMIT）。

有一個容易誤會的細節：`DEFERRABLE INITIALLY IMMEDIATE` 的 `id = id + 1` **也成功**，因為可延遲的唯一約束是在**語句結束**時檢查，而不是逐列檢查；若要跨多個語句，才需要 `SET CONSTRAINTS 名稱 DEFERRED`。

另一個限制：可延遲的唯一約束**不能當 `ON CONFLICT` 的仲裁者**：

```
ERROR:  ON CONFLICT does not support deferrable unique constraints/exclusion constraints as arbiters
（SQLSTATE 55000）
```

同一張表用 `MERGE` 則可以正常插入。

### 6. ON CONFLICT 與 MERGE 的結果

**ON CONFLICT DO UPDATE**（上面的 b 與 a）：

```sql
BEGIN;
INSERT INTO b (id, c1, c2)
SELECT id, c1, c2 FROM a
ON CONFLICT (id) DO UPDATE SET c1 = EXCLUDED.c1, c2 = EXCLUDED.c2
RETURNING id, c1, (xmax = 0) AS inserted;
COMMIT;
```

回傳 4 列：A0000002、A0000003 為 `inserted = f`（更新），A0000004、A0000005 為 `t`（新增）；A0000001 保留不動，因為 A 裡沒有它。

**MERGE**（含 PG 17 的 `NOT MATCHED BY SOURCE` 與 `merge_action()`）：

```sql
BEGIN;
MERGE INTO b USING a ON b.id = a.id
WHEN MATCHED THEN UPDATE SET c1 = a.c1, c2 = a.c2
WHEN NOT MATCHED BY TARGET THEN INSERT (id, c1, c2) VALUES (a.id, a.c1, a.c2)
WHEN NOT MATCHED BY SOURCE THEN DELETE
RETURNING merge_action(), b.id;
COMMIT;
```

5 個動作：DELETE A0000001、UPDATE A0000002、A0000003、INSERT A0000004、A0000005（MERGE 5），之後 B 與 A 完全一致。

**來源有重複鍵時：**

| 寫法 | 結果 |
|---|---|
| `ON CONFLICT DO UPDATE` | `21000 ON CONFLICT DO UPDATE command cannot affect row a second time`，HINT: Ensure that no rows proposed for insertion within the same command have duplicate constrained values. |
| `MERGE`（重複鍵已存在於目標） | `21000 MERGE command cannot affect row a second time`，HINT: Ensure that not more than one source row matches any one target row. |
| `MERGE`（重複鍵目標沒有，要 INSERT 兩次） | `23505 b_pkey` Key (id)=(A0000009) |

在 MERGE 的來源先去重就能解決，例如 `USING (SELECT DISTINCT ON (id) id, c1, c2 FROM a ORDER BY id, c2 DESC) AS a`（實測 MERGE 2）。

**並行行為（兩連線、READ COMMITTED，鍵 A0000099 在 S1 提交前不存在）：**

| 寫法 | S2 結果 |
|---|---|
| `INSERT ... ON CONFLICT DO UPDATE` | 排隊 → S1 COMMIT 後 INSERT 0 1（轉為更新），無錯誤，最後值是 S2 的 |
| `MERGE` | 排隊 → S1 COMMIT 後 `23505 b_pkey`（MERGE 先判斷「不存在」所以走 INSERT） |
| `MERGE`（鍵在 S1 開始前已存在） | 排隊 → MERGE 1（重新評估為 MATCHED，更新成功） |
| `ON CONFLICT DO UPDATE` + REPEATABLE READ、新鍵 | `40001 could not serialize access due to concurrent update` |

所以：**「有就更新、沒有就新增」要保證不報錯，ON CONFLICT 比 MERGE 更穩**（唯一鍵是它的仲裁者，專門處理這個競爭）；要做完整同步（含刪除），用 MERGE，並讓應用程式能處理偶發的 `23505`／`40001` 重試。

### 7. 限制與誠實聲明

- 這是**功能**驗證，沒有量任何效能，也沒有比較誰比較快。
- 原貼並未提供 A 表定義、trigger、定序等資訊，因此上述五種是**可能的機制**，而不是對原作者資料庫的診斷。
- 測試的是 PostgreSQL 19.0（Rocky Linux 10.3）；`NOT MATCHED BY SOURCE` 需要 PG 17 以上。

### 延伸閱讀（同系列與專欄）

- [PostgreSQL 19 × hll：不重複訪客數怎麼算才不爆記憶體](/posts/pg19-hll-hyperloglog-unique-visitors/)
- [PostgreSQL 19 × PGroonga：中文全文檢索](/posts/pg19-pgroonga-chinese-full-text-search/)
- PostgreSQL 官方文件：[MERGE](https://www.postgresql.org/docs/current/sql-merge.html)、[INSERT … ON CONFLICT](https://www.postgresql.org/docs/current/sql-insert.html)、[CREATE TABLE（DEFERRABLE）](https://www.postgresql.org/docs/current/sql-createtable.html)、[交易隔離](https://www.postgresql.org/docs/current/transaction-iso.html)

*Verified 2026-12-14 · Rocky Linux 10.3 · PostgreSQL 19.0 · 功能驗證，無效能測試。*
