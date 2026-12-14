# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #11：HAVING 條件式計數。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt11-pg19-having-conditional-count"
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
def cards(d, items, y0=640, y1=806, n=3, fs=17):
    cw = (1456 - (n - 1) * 32) // n
    for i, (c, a, b) in enumerate(items):
        x = 72 + i * (cw + 32)
        card(d, x, y0, x + cw, y1, accent=c, radius=14)
        T(d, (x + 22, y0 + 18), a, F(22, True), c, maxw=cw - 44, maxlines=1)
        d.rounded_rectangle([x + 16, y0 + 62, x + cw - 16, y1 - 16], radius=10, fill=BGS[c])
        T(d, (x + 30, y0 + 76), b, F(fs, True), INK, maxw=cw - 60, maxlines=3, spacing=6)
SC = {90: TEAL, 95: TEAL, 92: TEAL, 85: BLUE, 80: BLUE, 75: BLUE, 70: RED, 65: RED, 60: RED}

# 1 hero：原貼成績單
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 11 篇", RED, "至少 2 科高於 85，而且沒有任何一科低於 75：誰符合？",
              "面試題：三位學生、每人三科；「高於 85」不含 85，「低於 75」不含 75", tsize=40)
studs = [("aaa", [("math", 90), ("chem", 75), ("eng", 70)], "1 科 > 85，有 70", False),
         ("bbb", [("chem", 85), ("math", 95), ("eng", 90)], "2 科 > 85，最低 85", True),
         ("ccc", [("eng", 65), ("chem", 80), ("math", 75)], "0 科 > 85，有 65", False),
         ("ddd", [("math", 95), ("eng", 92), ("chem", 60)], "2 科 > 85，但有 60", False)]
for i, (nm, subs, note, ok) in enumerate(studs):
    x = 72 + i * 366
    c = TEAL if ok else (VIOLET if nm == "ddd" else BLUE)
    card(d, x, 214, x + 342, 610, accent=c, radius=14)
    T(d, (x + 22, 230), nm + ("（補的例子）" if nm == "ddd" else ""), F(26, True), c, maxw=300, maxlines=1)
    for k, (sj, sc) in enumerate(subs):
        y = 282 + k * 62
        col = SC[sc]
        d.rounded_rectangle([x + 20, y, x + 322, y + 52], radius=10, fill=BGS[col], outline=col, width=2)
        T(d, (x + 36, y + 13), sj, FM(18, True), INK, maxw=120, maxlines=1)
        T(d, (x + 240, y + 10), str(sc), FM(24, True), col, maxw=70, maxlines=1)
    T(d, (x + 22, 478), note, F(17, True), INK, maxw=300, maxlines=1)
    T(d, (x + 22, 524), "符合" if ok else "不符合", F(28, True), TEAL if ok else RED, maxw=300, maxlines=1)
cards(d, [(TEAL, "正確答案：bbb", "HAVING min(score) >= 75\nAND 高於 85 的科目數 >= 2"), (RED, "先 WHERE score >= 75", "原資料上剛好也是 bbb\n補上 ddd 後多列出 ddd"), (BLUE, "大表 10 萬名學生", "正確 1,962 人\n先 WHERE 過濾：30,928 人")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt11-hero.png"); print("hero")

# 2 where vs having
img, d = base("where", "WHERE 篩列 · HAVING 篩組", RED, "「沒有任何一科低於 75」不能先用 WHERE 刪掉低分的列",
              "WHERE 改變了每一組裡有哪些列；判斷整組的條件，要在分組之後用 HAVING", tsize=38)
card(d, 72, 214, 780, 610, accent=RED, radius=14)
T(d, (96, 232), "ddd：95、92、60", F(22, True), RED, maxw=660, maxlines=1)
T(d, (96, 276), "全部資料：最低分 60 → 不符合", F(19, True), INK, maxw=660, maxlines=1)
d.rounded_rectangle([96, 316, 756, 372], radius=10, fill=TEAL_BG); T(d, (112, 330), "HAVING min(score) >= 75 → 看得到 60", F(18, True), TEAL, maxw=630, maxlines=1)
T(d, (96, 392), "WHERE score >= 75 之後：只剩 95、92，最低分 92", F(19, True), INK, maxw=660, maxlines=1)
d.rounded_rectangle([96, 432, 756, 488], radius=10, fill=RED_BG); T(d, (112, 446), "條件「沒有低於 75」永遠成立 → ddd 被列出", F(18, True), RED, maxw=630, maxlines=1)
T(d, (96, 512), "過濾後的最低分：aaa 75、bbb 85、ccc 75、ddd 92\n原本：aaa 70、bbb 85、ccc 65、ddd 60", F(16), MUTED, maxw=660, maxlines=2, spacing=6)
card(d, 804, 214, 1528, 610, accent=BLUE, radius=14)
T(d, (828, 232), "10 萬名學生：兩個條件一起", F(22, True), BLUE, maxw=680, maxlines=1)
rows = [("正確：HAVING 同時檢查兩個條件", "1,962 人", TEAL), ("陷阱：先 WHERE score >= 75", "30,928 人", RED), ("陷阱多出來的", "28,966 人", RED), ("陷阱漏掉的", "0 人", BLUE)]
for i, (a, b, c) in enumerate(rows):
    y = 280 + i * 76
    d.rounded_rectangle([828, y, 1504, y + 62], radius=10, fill=BGS[c])
    T(d, (844, y + 18), a, F(18, True), INK, maxw=440, maxlines=1)
    T(d, (1300, y + 14), b, F(24, True), c, maxw=190, maxlines=1)
cards(d, [(BLUE, "「至少 N 個符合」", "只問符合的列數時，先 WHERE 篩也可以\n兩種寫法都是 30,928 人，差集 0"), (RED, "「沒有不符合的」", "靠的正是不符合的列\n先刪掉，條件就永遠成立"), (TEAL, "同時要組的其他資訊", "科目數、平均分會被改掉\n學生 2：6 科 61.7 → 2 科 90.0")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt11-where.png"); print("where")

# 3 null
img, d = base("null", "NULL · 全部 / 都沒有", VIOLET, "分數有 NULL 時，「所有科目都 >= 75」有三種解讀",
              "NULL 的比較結果是「未知」：既不算低於 75，也不算不低於 75；先決定 NULL 代表什麼", tsize=38)
cols = [(BLUE, "嚴格：8,015 人", "每一列都要確定 >= 75", "count(*) =\ncount(*) FILTER (>= 75)", "NULL 當不合格\ncoalesce(score, 0)：也是 8,015"),
        (TEAL, "忽略 NULL：10,008 人", "NULL 不算，但至少要有一個分數", "bool_and(score >= 75)\nmin(score) >= 75", "全部都是 NULL 的\n1,005 人不算"),
        (RED, "寬鬆：11,013 人", "只要沒有確定低於 75", "count(*) FILTER (< 75) = 0\ncount(score) = count FILTER", "全部都是 NULL 的人\n也通過：11,013 − 10,008 = 1,005")]
for i, (c, a, sub, code, note) in enumerate(cols):
    x = 72 + i * 492
    card(d, x, 214, x + 464, 610, accent=c, radius=14)
    T(d, (x + 22, 232), a, F(26, True), c, maxw=420, maxlines=1)
    T(d, (x + 22, 276), sub, F(18, True), INK, maxw=420, maxlines=1)
    d.rounded_rectangle([x + 18, y0 := 322, x + 446, 432], radius=10, fill=BGS[c])
    T(d, (x + 32, 336), code, FM(18, True), c, maxw=400, maxlines=3, spacing=6)
    T(d, (x + 22, 456), note, F(17, True), INK, maxw=420, maxlines=2, spacing=6)
    T(d, (x + 22, 540), "沒有 NULL 的資料：四種寫法都是 9,347 人", F(15), MUTED, maxw=420, maxlines=1)
cards(d, [(VIOLET, "count(*) 與 count(col)", "count(*) 數列；count(score) 只數非 NULL\n學生 4：5 列，非 NULL 4 個"), (BLUE, "bool_and 與 NULL", "bool_and(true, NULL) = true\n全部 NULL → NULL；有 false → false"), (RED, "sum(CASE) 少了 ELSE", "沒有符合的列時 sum 回 NULL，不是 0\ncount(...) FILTER 回 0")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt11-null.png"); print("null")

# 4 division + equivalence
img, d = base("division", "關聯除法 · 八種寫法", TEAL, "買齊 P1、P2、P3 的客戶：五種寫法都是 4,618 位",
              "關聯除法就是「對每一組，檢查一組條件是否全部成立」；原題的八種寫法也全部一致", tsize=38)
card(d, 72, 214, 780, 610, accent=TEAL, radius=14)
T(d, (96, 232), "五種寫法（48,625 位客戶）", F(20, True), TEAL, maxw=660, maxlines=1)
ms = [("HAVING count(DISTINCT ...) = 3", "先限定在指定產品內"), ("NOT EXISTS ... NOT EXISTS", "沒有一個指定產品是沒買的"), ("EXCEPT", "指定產品扣掉買過的，剩下空的"), ("每個產品各一個 FILTER", "三個條件 AND"), ("array_agg(...) @> 指定產品", "陣列包含")]
for i, (a, b) in enumerate(ms):
    y = 276 + i * 58
    d.rounded_rectangle([96, y, 756, y + 48], radius=10, fill=TEAL_BG)
    T(d, (112, y + 12), a, F(18, True), INK, maxw=400, maxlines=1)
    T(d, (500, y + 13), b, F(15), MUTED, maxw=250, maxlines=1)
T(d, (96, 570), "互相 EXCEPT 兩向都是 0", F(16, True), TEAL, maxw=660, maxlines=1)
card(d, 804, 214, 1528, 610, accent=BLUE, radius=14)
T(d, (828, 232), "沒先限定產品範圍", F(20, True), BLUE, maxw=680, maxlines=1)
d.rounded_rectangle([828, 276, 1504, 346], radius=10, fill=RED_BG)
T(d, (844, 286), "count(DISTINCT product) >= 3", F(17, True), INK, maxw=440, maxlines=1)
T(d, (1300, 284), "28,083 位", F(24, True), RED, maxw=190, maxlines=1)
T(d, (844, 316), "買了任意三種以上的客戶也算進去", F(15), MUTED, maxw=440, maxlines=1)
d.rounded_rectangle([828, 358, 1504, 428], radius=10, fill=TEAL_BG)
T(d, (844, 368), "先 JOIN 指定產品，再數", F(17, True), INK, maxw=440, maxlines=1)
T(d, (1300, 366), "4,618 位", F(24, True), TEAL, maxw=190, maxlines=1)
T(d, (828, 452), "原題大表：八種寫法都是 1,962 人", F(20, True), BLUE, maxw=680, maxlines=1)
T(d, (828, 492), "min + sum(CASE)、FILTER、count(CASE)、bool_and、\n子查詢、NOT bool_or、視窗函數、INTERSECT\n互相 EXCEPT 兩向都是 0", F(17, True), INK, maxw=680, maxlines=3, spacing=6)
cards(d, [(TEAL, "HAVING 不能用別名", "HAVING high >= 2 → 42703\nORDER BY high 可以"), (BLUE, "沒有 GROUP BY 的 HAVING", "整張表是一組\n條件不成立 → 回傳 0 列"), (VIOLET, "EXPLAIN 只看形狀", "HAVING 出現在聚合節點的 Filter\nWHERE 出現在掃描節點的 Filter")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt11-division.png"); print("division")
