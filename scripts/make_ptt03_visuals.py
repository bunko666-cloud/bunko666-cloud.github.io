# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #3：GROUP BY 之後沒有彙總的欄位拿哪一列。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt03-pg19-group-by-nondeterminism"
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
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 3 篇", RED, "GROUP BY 之後，沒有彙總的欄位到底拿哪一列？",
              "同一句 SELECT * FROM T1 GROUP BY name：昨天回 001，今天回 002？", tsize=42)
card(d, 72, 214, 520, 790, accent=BLUE, radius=14)
T(d, (96, 240), "資料表 T1", F(27, True), BLUE, maxw=400, maxlines=1)
rows = [("001", "alan"), ("002", "alan"), ("003", "bob")]
d.rounded_rectangle([96, 300, 496, 346], radius=8, fill=SLATE_BG)
T(d, (116, 310), "key", F(18, True), MUTED, maxw=120, maxlines=1); T(d, (286, 310), "name", F(18, True), MUTED, maxw=120, maxlines=1)
for i, (k, n) in enumerate(rows):
    y = 358 + i * 52
    if i < 2: d.rounded_rectangle([96, y, 496, y + 46], radius=8, fill=RED_BG)
    T(d, (116, y + 8), k, FM(21, True), INK, maxw=120, maxlines=1); T(d, (286, y + 8), n, FM(21, True), INK, maxw=180, maxlines=1)
T(d, (96, 540), "alan 這一組有兩列", F(22, True), RED, maxw=400, maxlines=1)
T(d, (96, 584), "key 該拿 001 還是 002？", F(22, True), INK, maxw=400, maxlines=1)
T(d, (96, 640), "資料庫沒有規定，兩個答案都「合理」", F(19), MUTED, maxw=400, maxlines=2, spacing=6)
card(d, 560, 214, 1040, 790, accent=VIOLET, radius=14)
T(d, (584, 240), "有些資料庫容許", F(27, True), VIOLET, maxw=420, maxlines=1)
d.rounded_rectangle([584, 300, 1016, 400], radius=10, fill=VIOLET_BG)
T(d, (604, 316), "回 001（今天）", F(21, True), INK, maxw=380, maxlines=1)
T(d, (604, 354), "或回 002（明天）", F(21, True), INK, maxw=380, maxlines=1)
T(d, (584, 440), "「看運氣」的答案", F(23, True), INK, maxw=420, maxlines=1)
T(d, (584, 490), "資料沒變、SQL 沒變，換個執行計畫或實體順序，結果就可能不同", F(19), MUTED, maxw=420, maxlines=4, spacing=8)
card(d, 1080, 214, 1528, 790, accent=TEAL, radius=14)
T(d, (1104, 240), "PostgreSQL 19", F(27, True), TEAL, maxw=400, maxlines=1)
d.rounded_rectangle([1104, 300, 1504, 470], radius=10, fill=RED_BG)
T(d, (1122, 316), "ERROR: 42803", F(22, True), RED, maxw=360, maxlines=1)
T(d, (1122, 356), 'column "t1.key" must appear in the GROUP BY clause or be used in an aggregate function', FM(14, True), INK, maxw=360, maxlines=4, spacing=6)
T(d, (1104, 500), "直接擋下來，逼你說清楚：", F(22, True), INK, maxw=400, maxlines=1)
T(d, (1104, 548), "要 min(key)？max(key)？\n還是整列依某個順序的第一筆？", F(21), INK, maxw=400, maxlines=3, spacing=8)
img.save(f"{OUT}/ptt03-hero.png"); print("hero")

# 2 三條路
img, d = base("rules", "PG 的規則 · 三條路", BLUE, "SELECT 清單裡的每個欄位，只有三種合法的身分",
              "不在 GROUP BY、又沒有被彙總 → 42803；函數相依只認主鍵", tsize=42)
items = [(BLUE, "1 寫進 GROUP BY", "GROUP BY dept, name", "每個 (dept, name) 一組，\n欄位就都確定了"),
         (TEAL, "2 用彙總函數", "min(key)　max(salary)\nany_value(name)\narray_agg(name ORDER BY ...)", "明確說「從這一組挑哪個值」"),
         (VIOLET, "3 GROUP BY 主鍵", "GROUP BY emp_id\nSELECT emp_id, name, dept", "主鍵決定整列，同表其他欄位\n不必再彙總（函數相依）")]
cw = 464; gap = 32
for i, (c, a, b, e) in enumerate(items):
    x = 72 + i * (cw + gap)
    card(d, x, 214, x + cw, 590, accent=c, radius=14)
    T(d, (x + 24, 240), a, F(28, True), c, maxw=cw - 48, maxlines=1)
    d.rounded_rectangle([x + 20, 306, x + cw - 20, 436], radius=10, fill=BGS[c])
    T(d, (x + 38, 324), b, FM(19, True), INK, maxw=cw - 76, maxlines=4, spacing=8)
    T(d, (x + 24, 470), e, F(21, True), INK, maxw=cw - 48, maxlines=3, spacing=8)
d.rounded_rectangle([72, 626, 1528, 780], radius=14, fill=RED_BG)
T(d, (100, 646), "實測的邊界：", F(24, True), RED, maxw=1400, maxlines=1)
T(d, (100, 692), "只是 UNIQUE NOT NULL 不算（uq.grp 仍然報 42803）；把主鍵拿掉（交易內），同一句馬上變成 42803；", F(21), INK, maxw=1400, maxlines=1)
T(d, (100, 730), "以 s.emp_id 分組再 JOIN 同一張表，s 的其他欄位照樣可以直接 SELECT。", F(21), INK, maxw=1400, maxlines=1)
img.save(f"{OUT}/ptt03-rules.png"); print("rules")

# 3 每組取一筆
img, d = base("pick", "每組取一筆 · 並列時會怎樣", TEAL, "想「每組取一筆」，這些寫法在並列時的表現",
              "資料：業務 70000 有兩人、研發 90000 有兩人；人資只有一人", tsize=42)
head = ["寫法", "並列時", "結果列數", "要 tiebreak？"]
cx = [96, 520, 920, 1180]
d.rounded_rectangle([72, 214, 1528, 264], radius=10, fill=SLATE_BG)
for x, h in zip(cx, head): T(d, (x, 226), h, F(20, True), MUTED, maxw=300, maxlines=1)
rows = [("DISTINCT ON (dept) ... ORDER BY dept, salary DESC", "挑其中一位（不確定）", "3", "要", RED),
        ("DISTINCT ON ... ORDER BY dept, salary DESC, emp_id", "固定挑 emp_id 最小", "3", "已有", TEAL),
        ("row_number() = 1", "挑其中一位（不確定）", "3", "要", RED),
        ("rank() = 1", "並列者全拿", "5", "不需要", BLUE),
        ("dense_rank() = 1", "並列者全拿", "5", "不需要", BLUE),
        ("(array_agg(name ORDER BY salary DESC, emp_id))[1]", "固定挑 emp_id 最小", "3", "已有", TEAL),
        ("ORDER BY salary DESC LIMIT 1", "挑其中一位（不確定）", "1", "要", RED),
        ("FETCH FIRST 1 ROW WITH TIES", "並列者全拿", "2", "不需要", BLUE)]
for i, (a, b, c, e, col) in enumerate(rows):
    y = 276 + i * 62
    d.rounded_rectangle([72, y, 1528, y + 54], radius=10, fill=BGS[col])
    T(d, (96, y + 14), a, FM(15, True), INK, maxw=400, maxlines=1)
    T(d, (520, y + 12), b, F(19, True), col, maxw=380, maxlines=1)
    T(d, (920, y + 12), c, F(19, True), INK, maxw=240, maxlines=1)
    T(d, (1180, y + 12), e, F(19, True), INK, maxw=300, maxlines=1)
T(d, (72, 790), "「結果列數」：前七列是每組一列（共 3 組），LIMIT 是整張表的前 1 列，WITH TIES 是整張表最高薪的並列者。", F(17), MUTED, maxw=1456, maxlines=1)
img.save(f"{OUT}/ptt03-pick.png"); print("pick")

# 4 搬家
img, d = base("move", "同一句 SQL · 資料沒改 · 結果卻變了", VIOLET, "只是 UPDATE 讓兩列搬了家，沒有 tiebreak 的結果就換了",
              "UPDATE staff SET name = name WHERE emp_id IN (1, 4)：值沒變，tuple 的實體位置變了", tsize=40)
head = ["查詢（沒有完整排序）", "UPDATE 前", "UPDATE 後"]
cx = [96, 700, 1100]
d.rounded_rectangle([72, 214, 1528, 264], radius=10, fill=SLATE_BG)
for x, h in zip(cx, head): T(d, (x, 226), h, F(20, True), MUTED, maxw=380, maxlines=1)
rows = [("DISTINCT ON (dept) ... ORDER BY dept, salary DESC　業務", "李大華（2）", "王小明（1）"),
        ("同上　研發", "張阿明（4）", "黃靜香（6）"),
        ("SELECT ... FROM staff LIMIT 1", "王小明（1）", "李大華（2）"),
        ("ORDER BY salary DESC LIMIT 1", "張阿明（4）", "黃靜香（6）"),
        ("業務 array_agg(name)", "{王小明,李大華,陳小美}", "{李大華,陳小美,王小明}")]
for i, (a, b, c) in enumerate(rows):
    y = 276 + i * 66
    d.rounded_rectangle([72, y, 1528, y + 58], radius=10, fill=VIOLET_BG if i % 2 == 0 else SLATE_BG)
    T(d, (96, y + 16), a, F(17, True), INK, maxw=590, maxlines=1)
    T(d, (700, y + 14), b, F(19, True), BLUE, maxw=380, maxlines=1)
    T(d, (1100, y + 14), c, F(19, True), RED, maxw=400, maxlines=1)
d.rounded_rectangle([72, 622, 780, 790], radius=14, fill=TEAL_BG)
T(d, (96, 640), "加上完整排序（含唯一的 tiebreak）", F(22, True), TEAL, maxw=660, maxlines=1)
T(d, (96, 686), "ORDER BY dept, salary DESC, emp_id：\nUPDATE 前後結果完全相同", F(20, True), INK, maxw=660, maxlines=3, spacing=8)
d.rounded_rectangle([812, 622, 1528, 790], radius=14, fill=RED_BG)
T(d, (836, 640), "平行計畫：any_value 連跑 6 次", F(22, True), RED, maxw=670, maxlines=1)
T(d, (836, 686), "6 次結果的 md5 全部不同；\nmin(id) 連跑 2 次完全相同", F(20, True), INK, maxw=670, maxlines=3, spacing=8)
img.save(f"{OUT}/ptt03-move.png"); print("move")
