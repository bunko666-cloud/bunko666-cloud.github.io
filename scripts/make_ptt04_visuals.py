# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #4：每組取前 N 筆。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt04-pg19-top-n-per-group"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "Rocky Linux 10.3 · PostgreSQL 19.0 · 2026-12-14 實機驗證"
def base(name, tag, tagcol, title, sub, tsize=44):
    CUR["n"] = name
    img = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(img); topbar(d, W)
    pill(d, 72, 40, tag, F(20, True), tagcol, BGS[tagcol], padx=22, pady=6)
    b = T(d, (72, 96), title, F(tsize, True), INK, maxw=W - 144, maxlines=1)
    T(d, (72, b + 10), sub, F(23), MUTED, maxw=W - 144, maxlines=1)
    footer(d, W, H, FOOT, size=18, m=72)
    return img, d

# 1 hero
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 4 篇", BLUE, "每個區域業績前兩名：到底是 2 位，還是 3 位？",
              "北區 500、450、450、300——第二名並列的時候，「前兩名」要不要都留下來？", tsize=42)
card(d, 72, 214, 700, 790, accent=BLUE, radius=14)
T(d, (96, 240), "北區的業績", F(27, True), BLUE, maxw=560, maxlines=1)
rows = [("阿德", 500, BLUE_BG, "第 1 名"), ("小芳", 450, RED_BG, "第 2 名（並列）"), ("大偉", 450, RED_BG, "第 2 名（並列）"), ("小玲", 300, SLATE_BG, "第 4 名"), ("小傑", 100, SLATE_BG, "第 5 名")]
for i, (n, a, bg, t) in enumerate(rows):
    y = 300 + i * 66
    d.rounded_rectangle([96, y, 676, y + 56], radius=10, fill=bg)
    T(d, (116, y + 13), n, F(22, True), INK, maxw=100, maxlines=1); T(d, (230, y + 13), str(a), FM(22, True), INK, maxw=100, maxlines=1); T(d, (340, y + 14), t, F(19, True), MUTED, maxw=330, maxlines=1)
T(d, (96, 650), "第 2 名有兩個人，只拿兩列的話，\n要留誰？", F(22, True), INK, maxw=560, maxlines=3, spacing=8)
card(d, 740, 214, 1528, 790, accent=TEAL, radius=14)
T(d, (764, 240), "同一份資料（14 筆、5 個區域），「前 2 名」取到幾列？", F(25, True), TEAL, maxw=740, maxlines=1)
res = [("row_number() <= 2", "7 列", "每區剛好 2 列；並列時留誰要靠 tiebreak", BLUE), ("rank() <= 2", "9 列", "並列者全留（北區 3 列、南區 3 列）", TEAL), ("dense_rank() <= 2", "10 列", "名次不跳號：南區連 200 那位也進來", VIOLET)]
for i, (a, b, c, col) in enumerate(res):
    y = 308 + i * 148
    d.rounded_rectangle([764, y, 1504, y + 128], radius=12, fill=BGS[col])
    T(d, (790, y + 22), a, FM(22, True), col, maxw=360, maxlines=1)
    T(d, (1200, y + 14), b, F(40, True), col, maxw=280, maxlines=1)
    T(d, (790, y + 74), c, F(19, True), INK, maxw=680, maxlines=1)
T(d, (764, 746), "沒有誰對誰錯——要先決定「並列怎麼算」", F(21, True), INK, maxw=740, maxlines=1)
img.save(f"{OUT}/ptt04-hero.png"); print("hero")

# 2 rank trio
img, d = base("rank", "三種排名 · 並列時", VIOLET, "ROW_NUMBER、RANK、DENSE_RANK：並列時各自怎麼排",
              "實測：南區 900 有三人並列，後面還有 200 一位", tsize=44)
def table(x, title, col, rows):
    card(d, x, 214, x + 700, 650, accent=col, radius=14)
    T(d, (x + 24, 238), title, F(26, True), col, maxw=640, maxlines=1)
    hx = [24, 150, 270, 400, 520]
    d.rounded_rectangle([x + 16, 292, x + 684, 338], radius=8, fill=SLATE_BG)
    for h, cx in zip(["成員", "業績", "row_number", "rank", "dense_rank"], hx):
        T(d, (x + cx, 302), h, F(16, True), MUTED, maxw=120, maxlines=1)
    for i, r in enumerate(rows):
        y = 350 + i * 54
        if r[2] != r[3] or r[3] != r[4]: d.rounded_rectangle([x + 16, y - 4, x + 684, y + 44], radius=8, fill=VIOLET_BG)
        for v, cx in zip(r, hx):
            T(d, (x + cx, y + 6), str(v), FM(20, True), INK, maxw=120, maxlines=1)
table(72, "北區（第 2 名並列）", BLUE, [("阿德", 500, 1, 1, 1), ("大偉", 450, 2, 2, 2), ("小芳", 450, 3, 2, 2), ("小玲", 300, 4, 4, 3), ("小傑", 100, 5, 5, 4)])
table(828, "南區（第 1 名三人並列）", TEAL, [("阿忠", 900, 1, 1, 1), ("小琪", 900, 2, 1, 1), ("阿嘉", 900, 3, 1, 1), ("小宇", 200, 4, 4, 2)])
card(d, 72, 676, 1528, 790, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 696), "row_number：並列也硬分先後，誰先誰後沒有保證（北區這次大偉排在小芳前面）；rank：並列同名次，下一名跳號；dense_rank：並列同名次，下一名不跳號", F(19, True), INK, maxw=1410, maxlines=2, spacing=6)
T(d, (98, 748), "要「並列者全拿」就用 rank 或 WITH TIES；要「剛好 N 列」就要在 ORDER BY 最後加唯一的 tiebreak", F(19), MUTED, maxw=1410, maxlines=1)
img.save(f"{OUT}/ptt04-rank.png"); print("rank")

# 3 methods
img, d = base("methods", "同一個需求 · 六種寫法", TEAL, "每組前 N 名：六種寫法的行為與計畫形狀",
              "表一：小資料的行為；計畫形狀來自 20 萬列、100 區、有 (region, amount DESC) 索引的測試表", tsize=42)
head = ["寫法", "並列時", "沒有資料的組", "計畫形狀（只看形狀）"]
cx = [96, 520, 800, 1060]
d.rounded_rectangle([72, 214, 1528, 264], radius=10, fill=SLATE_BG)
for x, h in zip(cx, head): T(d, (x, 226), h, F(19, True), MUTED, maxw=440, maxlines=1)
rows = [("ROW_NUMBER() <= N", "靠 tiebreak 決定", "不會出現", "WindowAgg（Run Condition）← Index Only Scan", BLUE),
        ("RANK() <= N", "並列者全拿", "不會出現", "WindowAgg（Run Condition）← Index Only Scan", TEAL),
        ("LATERAL (... LIMIT N)", "靠 tiebreak 決定", "LEFT JOIN … ON true 才會保留", "Nested Loop → Limit → Index Only Scan", VIOLET),
        ("LATERAL (... WITH TIES)", "並列者全拿", "LEFT JOIN … ON true 才會保留", "Nested Loop → Limit → Index Only Scan", VIOLET),
        ("DISTINCT ON（N = 1）", "靠 tiebreak 決定", "不會出現", "Unique ← Index Only Scan", BLUE),
        ("相關子查詢 count(*) < N", "不加條件＝並列全拿", "不會出現；NULL 列會誤入", "Seq Scan + SubPlan（每列算一次）", RED)]
for i, (a, b, c, e, col) in enumerate(rows):
    y = 276 + i * 82
    d.rounded_rectangle([72, y, 1528, y + 72], radius=10, fill=BGS[col])
    T(d, (96, y + 22), a, FM(17, True), INK, maxw=410, maxlines=1)
    T(d, (520, y + 22), b, F(18, True), col, maxw=270, maxlines=1)
    T(d, (800, y + 14), c, F(17, True), INK, maxw=250, maxlines=2, spacing=4)
    T(d, (1060, y + 14), e, F(17, True), MUTED, maxw=450, maxlines=2, spacing=4)
T(d, (72, 790), "整張表的前 N 名（不分組）：Limit ← Sort，EXPLAIN ANALYZE 顯示 Sort Method: top-N heapsort。以上只比較形狀與結果，沒有量任何時間。", F(17), MUTED, maxw=1456, maxlines=1)
img.save(f"{OUT}/ptt04-methods.png"); print("methods")

# 4 traps
img, d = base("traps", "實測 · 六個常見坑", RED, "每組前 N 名，最常踩的六個坑",
              "每一個都在 PostgreSQL 19.0 上實際跑過", tsize=44)
items = [(RED, "1 沒有 QUALIFY", "syntax error at or near \"rn\"", "把視窗結果包進子查詢或 CTE 再篩"),
         (BLUE, "2 視窗函數放 WHERE", "42P20 window functions are\nnot allowed in WHERE", "別名 rn 在同層 WHERE 也不存在：42703"),
         (VIOLET, "3 NULL 排最前面", "ORDER BY amount DESC：\nNULL 變成第 1 名", "加 NULLS LAST，或先排除 NULL"),
         (TEAL, "4 前 20% 有三種答案", "A 班 10 人：ntile 2 人\npercent_rank 3 人、cume_dist 1 人", "沒有 FETCH FIRST n PERCENT"),
         (RED, "5 min(日期) 回 JOIN", "同一天兩筆：A 出現 2 列\n先 JOIN 再加總：60 → 120", "改用 row_number 或 DISTINCT ON + tiebreak"),
         (BLUE, "6 CROSS JOIN LATERAL", "沒有業績的離島整個消失", "要保留請用 LEFT JOIN LATERAL ... ON true")]
cw = 464; gap = 32
for i, (c, a, b, e) in enumerate(items):
    col = i % 3; row = i // 3
    x = 72 + col * (cw + gap); y = 214 + row * 290
    card(d, x, y, x + cw, y + 262, accent=c, radius=14)
    T(d, (x + 22, y + 24), a, F(24, True), c, maxw=cw - 44, maxlines=1)
    d.rounded_rectangle([x + 18, y + 80, x + cw - 18, y + 170], radius=10, fill=BGS[c])
    T(d, (x + 34, y + 94), b, F(18, True), INK, maxw=cw - 68, maxlines=3, spacing=6)
    T(d, (x + 22, y + 192), e, F(18), MUTED, maxw=cw - 44, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt04-traps.png"); print("traps")
