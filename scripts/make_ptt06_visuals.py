# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #6：gaps and islands 與 NULL 往下補。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt06-pg19-gaps-islands-fill-down"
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

# 1 hero：islands
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 6 篇", BLUE, "編號斷了幾段？id 減 row_number，同一段的答案一樣",
              "id：1、2、3、5、6、8、9、10 —— 三段連續（島），兩個缺口（4 與 7）", tsize=42)
card(d, 72, 214, 1528, 560, accent=BLUE, radius=14)
ids = [1, 2, 3, None, 5, 6, None, 8, 9, 10]
colors = {0: BLUE, 1: RED, 2: TEAL}
grp = {1: 0, 2: 0, 3: 0, 5: 1, 6: 1, 8: 2, 9: 2, 10: 2}
rn = {1: 1, 2: 2, 3: 3, 5: 4, 6: 5, 8: 6, 9: 7, 10: 8}
for i in range(10):
    n = i + 1
    x = 110 + i * 140
    if n in grp:
        c = colors[grp[n]]
        d.rounded_rectangle([x, 270, x + 112, 350], radius=14, fill=BGS[c], outline=c, width=3)
        T(d, (x + 14, 280), "id " + str(n), F(20, True), INK, maxw=90, maxlines=1)
        T(d, (x + 14, 312), "rn " + str(rn[n]), FM(18, True), MUTED, maxw=90, maxlines=1)
        T(d, (x + 30, 372), str(n - rn[n]), F(34, True), c, maxw=60, maxlines=1)
    else:
        d.rounded_rectangle([x, 270, x + 112, 350], radius=14, outline=MUTED, width=2)
        T(d, (x + 14, 288), "id " + str(n), F(20), MUTED, maxw=90, maxlines=1)
        T(d, (x + 14, 316), "缺", F(20, True), RED, maxw=90, maxlines=1)
T(d, (96, 436), "id − row_number() ＝ 同一段連續的 id 會得到同一個數字（0、1、2）→ GROUP BY 這個數字，取 min(id)、max(id)", F(20, True), INK, maxw=1400, maxlines=1)
T(d, (96, 476), "結果：1–3、5–6、8–10 ；缺口 4、7 ；原貼的自我 JOIN 做法也得到同樣三段，但 8 列資料產生了 22 列配對", F(19), MUTED, maxw=1400, maxlines=1)
rows = [("row_number 差值", "GROUP BY id − rn", BLUE), ("LAG 旗標 ＋ 累計", "要 coalesce 第一列", VIOLET), ("range_agg（PG 14+）", "{[1,4),[5,7),[8,11)}", TEAL), ("NOT EXISTS", "找起點再找終點", RED)]
for i, (a, b, c) in enumerate(rows):
    x = 72 + i * 372
    card(d, x, 590, x + 352, 790, accent=c, radius=14)
    T(d, (x + 22, 612), a, F(23, True), c, maxw=310, maxlines=1)
    d.rounded_rectangle([x + 16, 662, x + 336, 770], radius=10, fill=BGS[c])
    T(d, (x + 30, 690), b, FM(18, True), INK, maxw=290, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt06-hero.png"); print("hero")

# 2 fill down
img, d = base("filldown", "NULL 往下補", TEAL, "1, NULL, NULL, 5, NULL, NULL, 8…：LAG 只補得到一格，count() 補得完",
              "原貼：希望 1,1,1,5,5,5,8,8,8。做法：count(val) 累計當分組鍵，每組第一個值就是要補的值", tsize=38)
vals = [1, None, None, 5, None, None, 8, None, None]
cnt = [1, 1, 1, 2, 2, 2, 3, 3, 3]
filled = [1, 1, 1, 5, 5, 5, 8, 8, 8]
lagonly = [1, 1, None, 5, 5, None, 8, 8, None]
card(d, 72, 214, 1528, 600, accent=TEAL, radius=14)
labels = [("val", BLUE), ("count(val) 累計 → 分組", VIOLET), ("first_value → 補好的值", TEAL), ("只用 LAG：coalesce(val, lag(val))", RED)]
for r, (lab, col) in enumerate(labels):
    y = 250 + r * 82
    T(d, (96, y + 14), lab, F(19, True), col, maxw=330, maxlines=1)
    for i in range(9):
        x = 440 + i * 112
        if r == 0: txt = "NULL" if vals[i] is None else str(vals[i]); null = vals[i] is None
        elif r == 1: txt = str(cnt[i]); null = False
        elif r == 2: txt = str(filled[i]); null = False
        else: txt = "NULL" if lagonly[i] is None else str(lagonly[i]); null = lagonly[i] is None
        bad = (r == 3 and null)
        fill = RED_BG if bad else (SLATE_BG if null else BGS[col])
        d.rounded_rectangle([x, y, x + 100, y + 64], radius=10, fill=fill, outline=RED if bad else None, width=2)
        T(d, (x + 14, y + 16), txt, FM(21, True), RED if bad else (MUTED if null else INK), maxw=84, maxlines=1)
T(d, (96, 580 - 4), "", F(10), INK, maxw=10, maxlines=1)
T(d, (96, 566), "LAG 只看相鄰的上一列，連續兩個以上的 NULL，第二個起就補不到（紅框）", F(18, True), RED, maxw=1400, maxlines=1)
cards = [("count() ＋ first_value", "全版本可用", BLUE), ("last_value … IGNORE NULLS", "PG 19.0 支援（第 5 篇）", TEAL), ("遞迴 CTE", "逐列往下帶；要有 row_number", VIOLET), ("相關子查詢", "往前找最近的非 NULL", RED)]
for i, (a, b, c) in enumerate(cards):
    x = 72 + i * 372
    card(d, x, 636, x + 352, 790, accent=c, radius=14)
    T(d, (x + 20, 656), a, F(21, True), c, maxw=312, maxlines=1)
    d.rounded_rectangle([x + 16, 702, x + 336, 770], radius=10, fill=BGS[c])
    T(d, (x + 30, 722), b, F(18, True), INK, maxw=290, maxlines=1)
img.save(f"{OUT}/ptt06-filldown.png"); print("filldown")

# 3 methods
img, d = base("methods", "同一個需求 · 多種寫法", VIOLET, "島、缺口、補值：各種寫法的差別與計畫形狀",
              "計畫形狀來自 14 萬列的 id 表與 5 萬列的感測表；只看形狀，沒有量任何時間", tsize=42)
head = ["需求", "寫法", "特點", "計畫形狀"]
cx = [96, 360, 760, 1130]
d.rounded_rectangle([72, 214, 1528, 264], radius=10, fill=SLATE_BG)
for x, h in zip(cx, head): T(d, (x, 226), h, F(19, True), MUTED, maxw=380, maxlines=1)
rows = [("島（連續 id）", "id − row_number()", "有重複值要改 dense_rank", "HashAggregate ← WindowAgg ← Index Only Scan", BLUE),
        ("島（容忍缺口）", "LAG 差距 > 門檻才切段", "第一列旗標要 coalesce", "HashAggregate ← WindowAgg ×2 ← Index Only Scan", VIOLET),
        ("島（區間合併）", "range_agg(int4range…)", "重複、相鄰自動合併", "ProjectSet ← Aggregate ← Seq Scan", TEAL),
        ("缺口", "generate_series 反向比對", "可指定頭尾範圍", "Hash Anti Join", BLUE),
        ("缺口", "LEAD；或 multirange 相減", "頭尾缺口要補哨兵列", "WindowAgg ← Index Only Scan", VIOLET),
        ("補值", "count() ＋ first_value", "全版本可用；要 PARTITION BY", "兩層 WindowAgg ＋ Incremental Sort", TEAL),
        ("補值", "IGNORE NULLS（PG 19）", "最短；frame 預設到目前列", "單一 WindowAgg ← Index Scan", BLUE),
        ("補值", "遞迴 CTE／相關子查詢", "遞迴逐列；子查詢用索引往回找", "Recursive Union／SubPlan ← Index Scan Backward", RED)]
for i, (a, b, c, e, col) in enumerate(rows):
    y = 276 + i * 62
    d.rounded_rectangle([72, y, 1528, y + 54], radius=10, fill=BGS[col])
    T(d, (96, y + 14), a, F(18, True), col, maxw=250, maxlines=1)
    T(d, (360, y + 14), b, FM(16, True), INK, maxw=390, maxlines=1)
    T(d, (760, y + 14), c, F(17, True), INK, maxw=360, maxlines=1)
    T(d, (1130, y + 14), e, F(15, True), MUTED, maxw=390, maxlines=1)
T(d, (72, 782), "各寫法之間用 EXCEPT 比對：兩個方向的差集都是 0 列（14 萬列的島、6 萬個缺口、5 萬列的補值）", F(17), MUTED, maxw=1456, maxlines=1)
img.save(f"{OUT}/ptt06-methods.png"); print("methods")

# 4 traps
img, d = base("traps", "實測 · 六個細節", RED, "島與補值最常踩的六個坑", "每一個都在 PostgreSQL 19.0 上實際跑過", tsize=44)
items = [(RED, "1 日期有重複", "row_number 差值：切成 3 段互相重疊\n（12-01~12-06、12-01~12-09、12-03~12-06）", "改用 dense_rank，或先 DISTINCT"),
         (BLUE, "2 LAG 旗標的第一列", "第一列旗標是 NULL，累計加總也是 NULL：\n1–3 被切成 1 和 2–3，共 4 段", "旗標用 coalesce(…, 0)"),
         (TEAL, "3 缺資料的日子", "學生 s5 缺 12-05 的資料：\n日曆天連續及格 5 天；只算列數是 9", "要日曆天就用日期減 row_number"),
         (VIOLET, "4 忘了 PARTITION BY", "s2 開頭的 NULL 被補成 s1 最後的 21.5\n（s3 也被補成 19.5）", "PARTITION BY sensor（count 與 first_value 都要）"),
         (RED, "5 LAG 只補一格", "1, NULL, NULL → 1, 1, NULL\n連續兩個以上的 NULL 補不到", "count() 分組鍵或 IGNORE NULLS"),
         (BLUE, "6 LEAD 看不到頭尾缺口", "預期 1..12：LEAD 只找到 4、7\n缺 11–12（尾端）", "補哨兵列 0 與 13，或用 generate_series")]
cw = 464; gap = 32
for i, (c, a, b, e) in enumerate(items):
    col = i % 3; row = i // 3
    x = 72 + col * (cw + gap); y = 214 + row * 290
    card(d, x, y, x + cw, y + 262, accent=c, radius=14)
    T(d, (x + 22, y + 24), a, F(23, True), c, maxw=cw - 44, maxlines=1)
    d.rounded_rectangle([x + 18, y + 76, x + cw - 18, y + 176], radius=10, fill=BGS[c])
    T(d, (x + 32, y + 90), b, F(17, True), INK, maxw=cw - 64, maxlines=3, spacing=6)
    T(d, (x + 22, y + 192), e, F(17), MUTED, maxw=cw - 44, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt06-traps.png"); print("traps")
