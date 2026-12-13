# -*- coding: utf-8 -*-
"""《資料庫迷思破解》第二批 #6～#10（基本功與開發禁忌篇）5 張 1600x900 日系白底編輯風圖卡。
所有數字取自 /home/box/rustboy/查證資料/db-myths-06-10/results_rocky2_pg19.txt（rocky2 PostgreSQL 19.0 實機輸出），不另行推估。"""
import os, sys, math
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *

W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/db-myths"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}

def base(name, tag, tagcol, title, sub, foot, tsize=44):
    CUR["n"] = name
    img = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(img); topbar(d, W)
    pill(d, 72, 40, tag, F(20, True), tagcol, BGS[tagcol], padx=22, pady=6)
    b = T(d, (72, 96), title, F(tsize, True), INK, maxw=W - 144, maxlines=1)
    T(d, (72, b + 10), sub, F(23), MUTED, maxw=W - 144, maxlines=1)
    footer(d, W, H, foot, size=18, m=72)
    return img, d

def stat_card(d, x1, y1, x2, y2, c, label, big, desc, bigsize=40):
    card(d, x1, y1, x2, y2, accent=c, radius=14)
    T(d, (x1 + 22, y1 + 24), label, F(20, True), c, maxw=x2 - x1 - 44, maxlines=1)
    b = T(d, (x1 + 22, y1 + 56), big, FM(bigsize, True), INK, maxw=x2 - x1 - 44, maxlines=1)
    T(d, (x1 + 22, b + 12), desc, F(19), MUTED, maxw=x2 - x1 - 44, spacing=8, maxbottom=y2 - 10)

def save(img, n):
    img.save(f"{OUT}/{n}"); print("saved", n)


FOOT = "Verified 2026-12-13 · rocky2 PostgreSQL 19.0"

def hbar(d, x, y, w, frac, c, h=26):
    d.rounded_rectangle([x, y, x + w, y + h], radius=6, fill=SLATE_BG)
    d.rounded_rectangle([x, y, x + max(8, int(w * frac)), y + h], radius=6, fill=c)

# ============ 6. VIEW merging ============
img, d = base("m6", "資料庫迷思破解 06 · VIEW", BLUE, "迷思六：不要用 VIEW，會拖慢效能、不能走索引？",
              "普通 VIEW 會被優化器展開（view merging），計畫與直接查表一模一樣；真正擋住下推的是 OFFSET、LIMIT 這類「圍牆」", FOOT)
card(d, 72, 200, 1000, 790, accent=BLUE)
T(d, (98, 222), "同一題：customer_id = 42 的已付款訂單（58 筆，20 萬列表）", F(23, True), INK, maxw=880, maxlines=1)
rows6 = [(TEAL, "(a) 直接查表", "Bitmap Index Scan → Bitmap Heap Scan", "0.055 ms", "98 buffers", 0.055),
         (BLUE, "(b) 普通 VIEW v_active_orders", "計畫與 (a) 完全相同（已展開）", "0.033 ms", "98 buffers", 0.033),
         (RED, "(c) 圍牆 VIEW（OFFSET 0）", "Seq Scan 119,794 列 → 再濾掉 119,736 列", "12.282 ms", "1,554 buffers", 12.282)]
for i, (c, lab, plan, ms, buf, v) in enumerate(rows6):
    y = 272 + i * 168
    T(d, (98, y), lab, F(22, True), c, maxw=560, maxlines=1)
    T(d, (98, y + 36), plan, F(19), MUTED, maxw=560, maxlines=1)
    hbar(d, 98, y + 76, 560, v / 12.282, c)
    T(d, (690, y + 6), ms, FM(40, True), INK, maxw=290, maxlines=1)
    T(d, (690, y + 64), buf, FM(22), c, maxw=290, maxlines=1)
T(d, (98, 752), "長條為線性刻度；(a)(b) 約 0.03–0.06 ms 幾乎看不到——這正是重點。", F(18), MUTED, maxw=880, maxlines=1)
card(d, 1032, 200, 1528, 790, accent=VIOLET)
T(d, (1058, 222), "PG 15+ security_invoker", F(24, True), VIOLET, maxw=440, maxlines=1)
T(d, (1058, 262), "角色 m6_reader 只拿到 VIEW 的 SELECT 權限、沒拿到底層表", F(19), MUTED, maxw=444, maxlines=2, spacing=8)
code(d, 1058, 334, 1502, 404, "security_invoker = false", MUTED, size=21)
T(d, (1058, 414), "以 VIEW 擁有者權限執行 → 回傳 58 筆", F(20, True), INK, maxw=444, maxlines=1)
code(d, 1058, 464, 1502, 534, "security_invoker = true", VIOLET, size=21)
T(d, (1058, 544), "以呼叫者權限執行 → 42501 權限不足：", F(20, True), RED, maxw=444, maxlines=1)
T(d, (1058, 578), "orders_m6 的權限不足（permission denied）", F(18), RED, maxw=444, maxlines=1)
card(d, 1058, 630, 1502, 766, fill=VIOLET_BG, border=VIOLET_BG, radius=12)
T(d, (1078, 646), "開啟後計畫不變：仍是 Bitmap Index Scan，0.077 ms、98 buffers。VIEW 是介面層與權限邊界，不是效能黑洞。", F(19), INK, maxw=404, maxlines=4, spacing=8, maxbottom=760)
save(img, "myth-06-view-merging.png")

# ============ 7. FK index ============
img, d = base("m7", "資料庫迷思破解 07 · 外鍵", RED, "迷思七：不要建外鍵，靠程式檢查比較快？",
              "外鍵每列只多一次索引查找；真正拖慢 DELETE 的，是「子表的外鍵欄位沒有索引」", FOOT)
T(d, (72, 196), "● 刪沒有訂單的客戶（子表 20 萬列）", F(25, True), RED, maxw=700, maxlines=1)
T(d, (824, 196), "● 外鍵的寫入成本與換到的保護", F(25, True), TEAL, maxw=704, maxlines=1)
L7 = [(RED, "子表 customer_id 沒有索引：外鍵檢查要掃整張子表", "3.706 ms", "Trigger for constraint … time=3.706 calls=1；刪 2 位 7.806 ms（每位各掃一次）"),
      (TEAL, "CREATE INDEX ON orders_m7(customer_id) 之後", "0.034 ms", "同一個 DELETE（BEGIN…ROLLBACK）：觸發器 3.706 → 0.034 ms，約 109×"),
      (BLUE, "刪 2 位客戶，加索引前 → 後", "7.806 → 0.036 ms", "外鍵檢查次數一樣（calls=2），差的只是找子列的方法")]
R7 = [(VIOLET, "一次 INSERT … SELECT 1,000 列（第 2 輪）", "2.688 vs 1.495 ms", "有外鍵 vs 無外鍵；外鍵觸發器 1.113 ms／1,000 次 ≈ 每列 1 µs"),
      (BLUE, "1,000 次單列 INSERT（pgbench 單連線 × 3 輪）", "0.331–0.359 ms", "有外鍵平均延遲；無外鍵 0.331–0.341 ms，差異落在雜訊內"),
      (TEAL, "換到的保護", "孤兒 0 vs 1 筆", "有外鍵：插入不存在的客戶、刪除還有訂單的客戶都直接 ERROR 23503")]
y0, ch, gap = 244, 180, 12
for i, (c, lab, big, desc) in enumerate(L7):
    y = y0 + i * (ch + gap); stat_card(d, 72, y, 776, y + ch, c, lab, big, desc, bigsize=38)
for i, (c, lab, big, desc) in enumerate(R7):
    y = y0 + i * (ch + gap); stat_card(d, 824, y, 1528, y + ch, c, lab, big, desc, bigsize=38)
save(img, "myth-07-foreign-key-index.png")

# ============ 8. COUNT ============
img, d = base("m8", "資料庫迷思破解 08 · COUNT", TEAL, "迷思八：COUNT(*) 很慢，改寫 COUNT(1) 比較快？",
              "在 PostgreSQL 19，COUNT(1)、COUNT(id) 與 COUNT(*) 同速、計畫相同；COUNT(欄位) 會跳過 NULL，結果不是同一個數字", FOOT)
card(d, 72, 200, 1000, 790, accent=TEAL)
T(d, (98, 222), "20 萬列 orders_m8（coupon_code 約 30% 為 NULL）· 用戶端 7 輪中位數", F(22, True), INK, maxw=880, maxlines=1)
rows8 = [(TEAL, "COUNT(*)", "200,000", 3.469), (BLUE, "COUNT(1)", "200,000", 3.464),
         (VIOLET, "COUNT(id)", "200,000", 3.347), (RED, "COUNT(coupon_code)", "140,246", 5.584)]
for i, (c, lab, res, v) in enumerate(rows8):
    y = 278 + i * 116
    T(d, (98, y), lab, FM(24, True), c, maxw=320, maxlines=1)
    T(d, (430, y + 2), "結果 " + res, FM(21), INK if res == "200,000" else RED, maxw=260, maxlines=1)
    hbar(d, 98, y + 42, 640, v / 5.584, c, h=30)
    T(d, (764, y + 34), f"{v:.3f} ms", FM(30, True), INK, maxw=220, maxlines=1)
T(d, (98, 748), "長條為線性刻度。COUNT(coupon_code) 少了 59,754 筆 NULL——不是「另一種寫法」，是「另一個問題」。", F(18), MUTED, maxw=880, maxlines=1)
card(d, 1032, 200, 1528, 790, accent=BLUE)
T(d, (1058, 222), "EXPLAIN 看到的是同一個計畫", F(24, True), BLUE, maxw=444, maxlines=1)
code(d, 1058, 266, 1502, 392, "COUNT(*)  -> Output: count(*)\nCOUNT(1)  -> Output: count(*)\nCOUNT(id) -> Output: count(*)\nCOUNT(coupon_code) -> count(coupon_code)", BLUE, size=16, spacing=6)
ex = [("COUNT(*)", "13.040 ms"), ("COUNT(1)", "13.071 ms"), ("COUNT(id)", "12.991 ms"), ("COUNT(coupon)", "14.814 ms")]
T(d, (1058, 410), "EXPLAIN ANALYZE（第 2 次、含計時開銷）", F(19), MUTED, maxw=444, maxlines=1)
for i, (k, v) in enumerate(ex):
    y = 444 + i * 42
    T(d, (1058, y), k, FM(21), INK, maxw=240, maxlines=1)
    T(d, (1330, y), v, FM(21, True), INK, maxw=172, maxlines=1)
card(d, 1058, 628, 1502, 766, fill=TEAL_BG, border=TEAL_BG, radius=12)
T(d, (1078, 644), "四種都是 Seq Scan、讀同樣 1,416 個 buffer；PG 19 把 COUNT(1)、COUNT(id) 化簡成 count(*)。要數「列」就寫 COUNT(*)。", F(19), INK, maxw=404, maxlines=4, spacing=8, maxbottom=760)
save(img, "myth-08-count-star-vs-one.png")

# ============ 9. JOIN vs N+1 ============
img, d = base("m9", "資料庫迷思破解 09 · JOIN", VIOLET, "迷思九：不要在資料庫 JOIN，撈回程式跑迴圈比較好擴展？",
              "同樣拿 500 筆最新訂單＋客戶名：1 次 JOIN 對上 1 + 500 次查詢，時間差約 7.3 倍", FOOT)
card(d, 72, 200, 776, 640, accent=TEAL)
T(d, (98, 222), "資料庫內 JOIN", F(26, True), TEAL, maxw=650, maxlines=1)
T(d, (98, 270), "1 次往返", FM(34, True), INK, maxw=650, maxlines=1)
T(d, (98, 330), "3.248 ms", FM(64, True), TEAL, maxw=650, maxlines=1)
T(d, (98, 426), "7 輪中位數（2.815–3.652 ms）", F(20), MUTED, maxw=650, maxlines=1)
code(d, 98, 462, 750, 626, "Limit (rows=500)\n -> Nested Loop\n    Index Scan + Memoize + PK Index Scan\nExecution Time: 0.829 ms · 1,963 buffers", TEAL, size=18)
card(d, 824, 200, 1528, 640, accent=RED)
T(d, (850, 222), "程式迴圈 N+1", F(26, True), RED, maxw=650, maxlines=1)
T(d, (850, 270), "501 次往返", FM(34, True), INK, maxw=650, maxlines=1)
T(d, (850, 330), "23.842 ms", FM(64, True), RED, maxw=650, maxlines=1)
T(d, (850, 426), "7 輪中位數（23.248–24.265 ms）", F(20), MUTED, maxw=650, maxlines=1)
code(d, 850, 462, 1502, 626, "SELECT ... LIMIT 500;      -- 1 次\nfor each order:\n  SELECT full_name FROM customers_m9\n  WHERE id = ?;             -- 500 次", RED, size=19)
card(d, 72, 664, 1528, 790, fill=VIOLET_BG, border=VIOLET_BG, radius=14)
T(d, (98, 680), "這還是最理想的情況：同一台機器、本機 Unix socket，每次往返約 0.048 ms", F(23, True), VIOLET, maxw=1404, maxlines=1)
T(d, (98, 720), "每次往返的成本 × 501 次，會隨網路延遲、連線池等待與 ORM 開銷一起放大；資料庫的 Nested Loop / Hash Join 只付一次往返。", F(19), INK, maxw=1404, maxlines=2, spacing=8)
save(img, "myth-09-join-vs-n-plus-1.png")

# ============ 10. SELECT * ============
img, d = base("m10", "資料庫迷思破解 10 · SELECT *", INK, "迷思十：SELECT * 只是多打幾個字，反正沒差？",
              "SELECT * 讓覆蓋索引派不上用場、把 TOAST 大欄位整包搬出來，還會把 VIEW 的欄位清單「凍結」在建立那一刻", FOOT)
T(d, (72, 196), "● 10 萬篇文章（內文 4,000 字元、TOAST 503 MB）取 pg 類最新 50 篇", F(24, True), INK, maxw=1456, maxlines=1)
L10 = [(TEAL, "SELECT title：Index Only Scan", "0.023 ms · 1kB", "只讀 7 個 buffer；EXPLAIN SERIALIZE 輸出 1kB（本次 Heap Fetches: 50）"),
       (RED, "SELECT *：Index Scan＋回表＋解 TOAST", "0.168 ms · 199kB", "計畫只讀 6 buffer，但輸出時又讀 221 個 buffer（TOAST）"),
       (VIOLET, "用戶端實測（psycopg，50 筆，7 輪中位數）", "0.247 → 1.206 ms", "回傳 701 bytes → 202,502 bytes（約 289×）")]
y0, ch, gap = 240, 168, 12
for i, (c, lab, big, desc) in enumerate(L10):
    y = y0 + i * (ch + gap); stat_card(d, 72, y, 900, y + ch, c, lab, big, desc, bigsize=36)
card(d, 932, 240, 1528, 772, accent=BLUE)
T(d, (958, 262), "VIEW 欄位凍結實驗", F(24, True), BLUE, maxw=548, maxlines=1)
code(d, 958, 300, 1502, 446, "CREATE VIEW v_art AS\n  SELECT * FROM articles_m10;\nALTER TABLE articles_m10\n  ADD COLUMN subtitle text;", BLUE, size=18, spacing=6)
T(d, (958, 458), "\\d v_art 只有 5 欄：", F(20, True), INK, maxw=548, maxlines=1)
T(d, (958, 490), "id · category · created_at · title · body_text", FM(18), INK, maxw=548, maxlines=1)
T(d, (958, 522), "→ 新欄位 subtitle 不在 VIEW 裡", F(20, True), RED, maxw=548, maxlines=1)
T(d, (958, 568), "反過來刪欄位：", F(20, True), INK, maxw=548, maxlines=1)
code(d, 958, 602, 1502, 694, "ERROR 2BP01: cannot drop column body_text\n  … view v_art depends on column", RED, size=16, spacing=6)
T(d, (958, 708), "* 在建立時就展開成固定欄位清單。", F(19), MUTED, maxw=548, maxlines=2, spacing=6, maxbottom=766)
T(d, (72, 790), "小提醒：一般 EXPLAIN ANALYZE 不會解 TOAST（同一句只顯示 0.014 ms），要加 SERIALIZE 才看得到搬資料的成本。", F(18), MUTED, maxw=1456, maxlines=1)
save(img, "myth-10-select-star-toast.png")

print("WARN:", WARN if WARN else "none")
