# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #5：用 LAG 偵測變化。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt05-pg19-lag-change-detection"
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
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 5 篇", BLUE, "誰換了單位？不必自己跟自己 JOIN，看「上一列」就好",
              "員工 3 的單位：94 年 B、95 年 C、96 年 C、97 年 C —— 變化只發生在 95 年這一列", tsize=40)
card(d, 72, 214, 780, 790, accent=BLUE, radius=14)
T(d, (96, 240), "員工 3：每一列和它的上一列比", F(26, True), BLUE, maxw=660, maxlines=1)
yrs = [(94, "B", None), (95, "C", "B"), (96, "C", "C"), (97, "C", "C")]
for i, (y, u, p) in enumerate(yrs):
    x = 100 + i * 168
    chg = p is not None and p != u
    col = RED if chg else (TEAL if p else MUTED)
    d.rounded_rectangle([x, 310, x + 150, 436], radius=14, fill=RED_BG if chg else SLATE_BG, outline=col, width=3 if chg else 1)
    T(d, (x + 18, 322), str(y) + " 年", F(22, True), INK, maxw=120, maxlines=1)
    T(d, (x + 18, 352), u, F(36, True), col, maxw=100, maxlines=1)
    T(d, (x + 18, 400), "lag = " + (p if p else "NULL"), FM(16, True), MUTED, maxw=130, maxlines=1)
    if i: d.line([x - 18, 370, x - 4, 370], fill=MUTED, width=3)
T(d, (100, 456), "95 年：C 與上一列的 B 不同 → 這一列就是「換單位」", F(20, True), RED, maxw=660, maxlines=1)
T(d, (100, 500), "再往後看（LEAD），就能把「換之前的那一列」也帶出來", F(20, True), INK, maxw=660, maxlines=1)
d.rounded_rectangle([96, 560, 756, 770], radius=12, fill=SLATE_BG)
T(d, (116, 576), "unit IS DISTINCT FROM lag(unit) OVER (\n   PARTITION BY id ORDER BY year)", FM(20, True), INK, maxw=620, maxlines=3, spacing=8)
T(d, (116, 672), "PARTITION BY id：每位員工各自比較\nORDER BY year：「上一列」＝上一年", F(19, True), MUTED, maxw=620, maxlines=3, spacing=8)
card(d, 820, 214, 1528, 790, accent=TEAL, radius=14)
T(d, (844, 240), "原貼要的結果（6 列），實測完全相同", F(26, True), TEAL, maxw=660, maxlines=1)
rows = [(1, 99, "A", True), (1, 98, "B", False), (3, 95, "C", True), (3, 94, "B", False), (4, 97, "A", True), (4, 96, "B", False)]
d.rounded_rectangle([844, 300, 1504, 346], radius=8, fill=SLATE_BG)
for h, cx in zip(["id", "year", "unit", "角色"], [868, 980, 1100, 1220]): T(d, (cx, 310), h, F(18, True), MUTED, maxw=200, maxlines=1)
for i, (a, b, c, n) in enumerate(rows):
    y = 360 + i * 58
    d.rounded_rectangle([844, y, 1504, y + 50], radius=8, fill=RED_BG if n else BLUE_BG)
    for v, cx in zip([a, b, c], [868, 980, 1100]): T(d, (cx, y + 10), str(v), FM(22, True), INK, maxw=100, maxlines=1)
    T(d, (1220, y + 12), "換單位後的新單位" if n else "換之前的那一列", F(18, True), RED if n else BLUE, maxw=270, maxlines=1)
T(d, (844, 724), "got EXCEPT want = 0 列，want EXCEPT got = 0 列", F(21, True), INK, maxw=660, maxlines=1)
T(d, (844, 756), "（員工 2 一直在 B 單位，沒有出現）", F(18), MUTED, maxw=660, maxlines=1)
img.save(f"{OUT}/ptt05-hero.png"); print("hero")

# 2 NULL
img, d = base("null", "NULL 與第一列", RED, "比較「有沒有變」：<> 看不見 NULL，IS DISTINCT FROM 要小心第一列",
              "emp_null 資料：員工 1：B → NULL → A；員工 2：全是 NULL；員工 3：A、A、NULL", tsize=38)
card(d, 72, 214, 520, 790, accent=VIOLET, radius=14)
T(d, (96, 238), "資料（單位）", F(24, True), VIOLET, maxw=400, maxlines=1)
data = [("1", ["B", "NULL", "A"]), ("2", ["NULL", "NULL", "NULL"]), ("3", ["A", "A", "NULL"])]
for i, (e, us) in enumerate(data):
    y = 292 + i * 150
    T(d, (96, y), "員工 " + e, F(20, True), INK, maxw=120, maxlines=1)
    for j, u in enumerate(us):
        x = 96 + j * 132
        d.rounded_rectangle([x, y + 38, x + 116, y + 98], radius=10, fill=VIOLET_BG if u == "NULL" else SLATE_BG)
        T(d, (x + 16, y + 52), u, FM(22, True), VIOLET if u == "NULL" else INK, maxw=100, maxlines=1)
        T(d, (x + 16, y + 106), str(97 + j), F(15), MUTED, maxw=100, maxlines=1)
opts = [("unit <> prev", "0 列", "只要有 NULL，比較結果就是未知，全漏掉", RED),
        ("IS DISTINCT FROM（沒排除第一列）", "5 列", "員工 1、3 的第一列被誤當成「變化」；員工 2 的第一列卻沒被列出", VIOLET),
        ("IS DISTINCT FROM ＋ 有上一列", "3 列", "員工 1：B→NULL、NULL→A；員工 3：A→NULL", TEAL)]
for i, (a, b, c, col) in enumerate(opts):
    y = 214 + i * 188
    card(d, 552, y, 1528, y + 170, accent=col, radius=14)
    T(d, (576, y + 26), a, FM(21, True), col, maxw=700, maxlines=1)
    T(d, (1330, y + 20), b, F(44, True), col, maxw=170, maxlines=1)
    T(d, (576, y + 86), c, F(20, True), INK, maxw=720, maxlines=2, spacing=8)
T(d, (576, 768), "「有上一列」要另外判斷：lag(year) IS NOT NULL，或 row_number() > 1，不要用 lag(unit) IS NOT NULL", F(19, True), MUTED, maxw=950, maxlines=1)
img.save(f"{OUT}/ptt05-null.png"); print("null")

# 3 runs
img, d = base("runs", "連續相同狀態 · 持續時間", TEAL, "把連續相同的狀態收成一段，再用 LEAD 算持續多久",
              "設備 d1：08:00 up、08:05 up、08:10 down、08:20 down、08:25 up、09:00 up（現在 09:30）", tsize=40)
card(d, 72, 214, 1528, 560, accent=TEAL, radius=14)
T(d, (96, 238), "d1 的事件與三段狀態", F(24, True), TEAL, maxw=500, maxlines=1)
t0, t1 = 8*60, 9*60+30
def X(m): return 110 + (m - t0) / (t1 - t0) * 1370
ev = [(8*60, "up"), (8*60+5, "up"), (8*60+10, "down"), (8*60+20, "down"), (8*60+25, "up"), (9*60, "up")]
segs = [(8*60, 8*60+10, "up", "10 分", BLUE), (8*60+10, 8*60+25, "down", "15 分", RED), (8*60+25, 9*60+30, "up", "1 小時 5 分（仍進行中）", BLUE)]
for a, b, s, lab, col in segs:
    d.rounded_rectangle([X(a), 300, X(b) - 4, 380], radius=12, fill=BGS[col], outline=col, width=2)
    T(d, (X(a) + 14, 312), s, FM(24, True), col, maxw=300, maxlines=1)
    T(d, (X(a) + 14, 346), lab, F(18, True), INK, maxw=max(120, X(b) - X(a) - 30), maxlines=1)
for m, s in ev:
    d.ellipse([X(m) - 9, 410, X(m) + 9, 428], fill=BLUE if s == "up" else RED)
    T(d, (X(m) - 28, 436), "%02d:%02d" % (m // 60, m % 60), FM(16, True), MUTED, maxw=80, maxlines=1)
T(d, (96, 486), "每一段的持續時間 ＝ 下一段的開始時間 − 這一段的開始時間（最後一段沒有下一段，用「現在」補）", F(19, True), INK, maxw=1400, maxlines=1)
T(d, (96, 516), "注意：「最後一筆事件」不是「狀態結束」——d1 第一段 up 最後一筆在 08:05，但 08:10 才換成 down", F(18), MUTED, maxw=1400, maxlines=1)
steps = [("1 變化旗標", "chg = (status IS DISTINCT FROM\n      lag(status))::int", BLUE),
         ("2 累計加總", "run_no = sum(chg) OVER\n  (PARTITION BY device\n   ORDER BY ts, id)", VIOLET),
         ("3 分組彙總", "GROUP BY device, run_no\n→ min(ts)、max(ts)、count(*)", TEAL),
         ("4 LEAD 算時間", "lead(start_ts) OVER\n (PARTITION BY device\n  ORDER BY start_ts)", RED)]
for i, (a, b, col) in enumerate(steps):
    x = 72 + i * 372
    card(d, x, 590, x + 352, 790, accent=col, radius=14)
    T(d, (x + 20, 610), a, F(22, True), col, maxw=310, maxlines=1)
    d.rounded_rectangle([x + 16, 654, x + 336, 774], radius=10, fill=BGS[col])
    T(d, (x + 28, 664), b, FM(16, True), INK, maxw=300, maxlines=4, spacing=6)
img.save(f"{OUT}/ptt05-runs.png"); print("runs")

# 4 traps
img, d = base("traps", "實測 · 六個細節", VIOLET, "LAG / LEAD / LAST_VALUE 常見的六個細節",
              "每一個都在 PostgreSQL 19.0 上實際跑過", tsize=44)
items = [(RED, "1 ORDER BY 有並列", "ts 相同的兩列，沒有 tiebreak：\n一次沒改值的 UPDATE，lag 就換答案", "ORDER BY ts, id（加唯一欄位）"),
         (BLUE, "2 LAST_VALUE 預設 frame", "預設只到「目前這列」：\nlast_value 回傳自己（94, 95, 96, 97）", "ROWS BETWEEN UNBOUNDED PRECEDING\nAND UNBOUNDED FOLLOWING"),
         (TEAL, "3 IGNORE NULLS", "PG 19.0 支援 lag、lead、first_value、\nlast_value、nth_value；寫在 ) 與 OVER 之間", "row_number、sum 會報 0A000 / 42809"),
         (VIOLET, "4 default 只管「出界」", "lag(unit, 1, '(first)')：\n上一列是 NULL 時，回傳的仍是 NULL", "default 型別不合：22P02"),
         (RED, "5 自我 JOIN year + 1", "缺 96 年的員工 5（95 A、97 B）：\nJOIN 找不到，LAG 找得到（差 1 列）", "要相鄰就用 NOT EXISTS 或 LAG"),
         (BLUE, "6 只用 EXISTS", "「同員工有別的單位」：列出 11 列\n（要的是 6 列）", "整位員工的所有列都會被列出")]
cw = 464; gap = 32
for i, (c, a, b, e) in enumerate(items):
    col = i % 3; row = i // 3
    x = 72 + col * (cw + gap); y = 214 + row * 290
    card(d, x, y, x + cw, y + 262, accent=c, radius=14)
    T(d, (x + 22, y + 24), a, F(23, True), c, maxw=cw - 44, maxlines=1)
    d.rounded_rectangle([x + 18, y + 76, x + cw - 18, y + 176], radius=10, fill=BGS[c])
    T(d, (x + 32, y + 90), b, F(17, True), INK, maxw=cw - 64, maxlines=3, spacing=6)
    T(d, (x + 22, y + 192), e, F(17), MUTED, maxw=cw - 44, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt05-traps.png"); print("traps")
