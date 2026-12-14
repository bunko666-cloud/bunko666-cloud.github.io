# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #7：直轉橫（pivot）。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt07-pg19-pivot-filter-crosstab"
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
def table(d, x, y, cols, rows, widths, color, rh=44, hfont=17, bfont=17, hl=None):
    """cols: header list; rows: list of lists; hl: dict {(r,c): color} for highlighted cells"""
    hl = hl or {}
    xx = x
    d.rounded_rectangle([x, y, x + sum(widths), y + rh], radius=8, fill=BGS[color])
    for c, w in zip(cols, widths):
        T(d, (xx + 12, y + 11), c, F(hfont, True), color, maxw=w - 16, maxlines=1); xx += w
    for r, row in enumerate(rows):
        yy = y + rh * (r + 1); xx = x
        for ci, (v, w) in enumerate(zip(row, widths)):
            col = hl.get((r, ci), INK)
            if v is None: v = "NULL"; col = hl.get((r, ci), MUTED)
            if (r, ci) in hl: d.rounded_rectangle([xx + 2, yy + 3, xx + w - 2, yy + rh - 3], radius=6, fill=RED_BG)
            T(d, (xx + 12, yy + 11), str(v), FM(bfont, True) if str(v).replace('.','').replace('@','').replace('c','').isascii() else F(bfont, True), col, maxw=w - 16, maxlines=1); xx += w

# 1 hero：長 → 寬
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 7 篇", BLUE, "一人三列變一人一列：直轉橫，PostgreSQL 用 FILTER",
              "原貼：A 表是人，B 表是 (id, meta_id, meta_data) 的屬性表；想合併成 id、name、nickname、email、phone、sex", tsize=42)
card(d, 72, 214, 1528, 600, accent=BLUE, radius=14)
T(d, (96, 236), "B 表（一個屬性一列，9 列）", F(20, True), BLUE, maxw=500, maxlines=1)
rows = [[1,101,"a@example.com"],[1,102,"0987654321"],[1,103,"男"],[2,101,"b@example.com"],[2,102,"0912345678"],[2,103,"女"],[3,101,"c@example.com"],[3,102,"0911111111"],[3,103,"女"]]
table(d, 96, 272, ["id","meta_id","meta_data"], rows, [60,100,220], BLUE, rh=31, hfont=16, bfont=15)
T(d, (520, 400), "→", F(60, True), MUTED, maxw=80, maxlines=1)
T(d, (470, 470), "GROUP BY id\n＋ FILTER", F(19, True), MUTED, maxw=190, maxlines=2, spacing=6)
T(d, (700, 236), "一人一列（3 列）", F(20, True), TEAL, maxw=500, maxlines=1)
rows2 = [[1,"A","AA","a@example.com","0987654321","男"],[2,"B","BB","b@example.com","0912345678","女"],[3,"C","CC","c@example.com","0911111111","女"]]
table(d, 700, 272, ["id","name","nickname","email","phone","sex"], rows2, [50,70,100,180,140,60], TEAL, rh=44, hfont=16, bfont=15)
d.rounded_rectangle([700, 440, 1504, 580], radius=10, fill=SLATE_BG)
T(d, (720, 452), "max(meta_data) FILTER (WHERE meta_id = 101) AS email,\nmax(meta_data) FILTER (WHERE meta_id = 102) AS phone,\nmax(meta_data) FILTER (WHERE meta_id = 103) AS sex", FM(18, True), INK, maxw=770, maxlines=3, spacing=8)
cards = [("FILTER", "最短；每個彙總各帶自己的條件", BLUE), ("CASE ＋ max/sum", "全版本通用；結果與 FILTER 相同", VIOLET), ("LEFT JOIN × 3", "每個屬性 JOIN 一次；重複屬性會變兩列", TEAL), ("crosstab()", "contrib 擴充；用 2 參數版才不會移位", RED)]
for i, (a, b, c) in enumerate(cards):
    x = 72 + i * 372
    card(d, x, 626, x + 352, 800, accent=c, radius=14)
    T(d, (x + 22, 646), a, F(23, True), c, maxw=310, maxlines=1)
    d.rounded_rectangle([x + 16, 696, x + 336, 784], radius=10, fill=BGS[c])
    T(d, (x + 30, 712), b, F(18, True), INK, maxw=290, maxlines=3, spacing=6)
img.save(f"{OUT}/ptt07-hero.png"); print("hero")

# 2 crosstab 1 vs 2 args
img, d = base("crosstab", "tablefunc · crosstab()", RED, "crosstab 的 1 參數與 2 參數：缺類別時差在哪",
              "人 2 沒有電話（只有 101、103）；人 3 沒有 email（只有 102、103）。實測 PG 19.0 + tablefunc 1.0", tsize=42)
card(d, 72, 214, 520, 630, accent=BLUE, radius=14)
T(d, (96, 236), "來源（7 列）", F(20, True), BLUE, maxw=300, maxlines=1)
src = [[1,101,"a@example.com"],[1,102,"0987654321"],[1,103,"男"],[2,101,"b@example.com"],[2,103,"女"],[3,102,"0911111111"],[3,103,"女"]]
table(d, 92, 272, ["id","meta","data"], src, [50,70,260], BLUE, rh=34, hfont=15, bfont=14)
card(d, 544, 214, 1528, 420, accent=RED, radius=14)
T(d, (568, 232), "1 參數：crosstab('… ORDER BY 1, 2')", F(20, True), RED, maxw=900, maxlines=1)
hl1 = {(1,2):RED,(1,3):RED,(2,1):RED,(2,2):RED,(2,3):RED}
table(d, 568, 270, ["id","email","phone","sex"], [[1,"a@example.com","0987654321","男"],[2,"b@example.com","女",None],[3,"0911111111","女",None]], [60,200,200,120], RED, rh=34, hfont=16, bfont=15, hl=hl1)
T(d, (1220, 296), "值依出現順序\n往左填，不看類別", F(18, True), RED, maxw=290, maxlines=2, spacing=6)
card(d, 544, 434, 1528, 630, accent=TEAL, radius=14)
T(d, (568, 450), "2 參數：crosstab('…', 'SELECT meta_id FROM meta_type ORDER BY 1')", F(20, True), TEAL, maxw=940, maxlines=1)
table(d, 568, 488, ["id","email","phone","sex"], [[1,"a@example.com","0987654321","男"],[2,"b@example.com",None,"女"],[3,None,"0911111111","女"]], [60,200,200,120], TEAL, rh=34, hfont=16, bfont=15)
T(d, (1220, 516), "依類別清單放進\n固定的欄位，缺的是 NULL", F(18, True), TEAL, maxw=290, maxlines=2, spacing=6)
items = [(RED, "同一類別兩筆", "1 參數：後一筆擠進下一欄，sex 被擠掉\n2 參數：後一筆蓋掉前一筆"), (VIOLET, "類別不在清單", "category_sql 沒列的 104：\n整列被靜默丟掉"), (BLUE, "欄位數寫死", "XY900 投 5 次、只宣告 3 欄：\n第 4、5 次靜默消失")]
for i, (c, a, b) in enumerate(items):
    x = 72 + i * 496
    card(d, x, 650, x + 464, 806, accent=c, radius=14)
    T(d, (x + 22, 666), a, F(22, True), c, maxw=420, maxlines=1)
    d.rounded_rectangle([x + 16, 710, x + 448, 790], radius=10, fill=BGS[c])
    T(d, (x + 30, 722), b, F(17, True), INK, maxw=400, maxlines=3, spacing=6)
img.save(f"{OUT}/ptt07-crosstab.png"); print("crosstab")

# 3 dynamic columns
img, d = base("dynamic", "動態欄位", VIOLET, "SQL 的結果欄位在執行前就要決定：想動態，就先產生 SQL",
              "原貼（配方）：配方每種原料投入次數不同，橫向欄位要動態產生。實測：XY900 投 5 次，其他投 3 次", tsize=40)
steps = [("1 查出要幾欄", "SELECT DISTINCT seq …\n→ 1, 2, 3, 4, 5", BLUE), ("2 組出 SQL 文字", "format() ＋ string_agg()\n%I 保護欄名，%L 保護字串", VIOLET), ("3 執行", "psql 的 \\gexec\n或應用程式、函數內 EXECUTE", TEAL)]
for i, (a, b, c) in enumerate(steps):
    x = 72 + i * 500
    card(d, x, 214, x + 456, 384, accent=c, radius=14)
    T(d, (x + 22, 234), a, F(23, True), c, maxw=410, maxlines=1)
    d.rounded_rectangle([x + 16, 282, x + 440, 368], radius=10, fill=BGS[c])
    T(d, (x + 30, 296), b, F(18, True), INK, maxw=390, maxlines=3, spacing=6)
    if i < 2: T(d, (x + 462, 280), "→", F(40, True), MUTED, maxw=40, maxlines=1)
card(d, 72, 408, 1528, 600, accent=VIOLET, radius=14)
T(d, (96, 428), "產生出來的 SQL（\\gexec 執行後，結果就有 n1 … n5 五欄）", F(20, True), VIOLET, maxw=1400, maxlines=1)
d.rounded_rectangle([96, 468, 1504, 580], radius=10, fill=SLATE_BG)
T(d, (116, 480), "SELECT material, max(qty) FILTER (WHERE seq = 1) AS n1, … , max(qty) FILTER (WHERE seq = 5) AS n5\nFROM recipe_dyn GROUP BY material ORDER BY material", FM(17, True), INK, maxw=1370, maxlines=3, spacing=8)
alts = [("不要動態欄位", "array_agg(qty ORDER BY seq)\n→ {1.5,2.5,3.5,4.5,5.5}", TEAL), ("JSON 一個欄位", "jsonb_object_agg(seq, qty)\n缺一次：key 保留（\"1\",\"3\"）", BLUE), ("欄位數上限", "資料表 1600 欄\nSELECT 目標清單 1664 項", RED)]
for i, (a, b, c) in enumerate(alts):
    x = 72 + i * 496
    card(d, x, 624, x + 464, 800, accent=c, radius=14)
    T(d, (x + 22, 642), a, F(22, True), c, maxw=420, maxlines=1)
    d.rounded_rectangle([x + 16, 692, x + 448, 784], radius=10, fill=BGS[c])
    T(d, (x + 30, 708), b, FM(17, True), INK, maxw=400, maxlines=3, spacing=8)
img.save(f"{OUT}/ptt07-dynamic.png"); print("dynamic")

# 4 null / zero + totals
img, d = base("totals", "0 還是 NULL · 合計列", TEAL, "請假週報表：沒請假要顯示 0，還要有合計欄與合計列",
              "原貼（請假）：員工每月請假，依週統計；預期：張三 8、8、0、0 ／ 李四 6、0、0、8 ／ 王五 2、0、1、8", tsize=42)
card(d, 72, 214, 780, 610, accent=BLUE, radius=14)
T(d, (96, 234), "李四第 2 週（沒有請假）", F(20, True), BLUE, maxw=640, maxlines=1)
rows = [["count(*) FILTER (…)", "0"], ["sum(x) FILTER (…)", None], ["sum(CASE WHEN … THEN x END)", None], ["sum(CASE … THEN x ELSE 0 END)", "0"], ["coalesce(sum(x) FILTER (…), 0)", "0"], ["avg(x) FILTER (…)", None]]
table(d, 96, 272, ["寫法", "結果"], rows, [520, 120], BLUE, rh=40, hfont=17, bfont=16, hl={(1,1):RED,(2,1):RED,(5,1):RED})
T(d, (96, 566), "有列但時數是 NULL：count(*)=1、count(欄位)=0、sum=NULL", F(16), MUTED, maxw=660, maxlines=1)
card(d, 804, 214, 1528, 610, accent=TEAL, radius=14)
T(d, (828, 234), "GROUP BY ROLLUP (employe)：合計列 ＋ sum 合計欄", F(20, True), TEAL, maxw=680, maxlines=1)
rows = [["張三", 8, 8, 0, 0, 16], ["李四", 6, 0, 0, 8, 14], ["王五", 2, 0, 1, 8, 11], ["合計", 16, 8, 1, 16, 41]]
table(d, 828, 272, ["employe", "第一週", "第二週", "第三週", "第四週", "合計"], rows, [120, 110, 110, 110, 110, 100], TEAL, rh=44, hfont=16, bfont=16, hl={(3,0):RED})
T(d, (828, 520), "合計列用 GROUPING(employe) = 1 判斷；\n員工名是 NULL 的資料若用 coalesce 當標籤，\n會和合計列混成兩個「合計」", F(17, True), RED, maxw=680, maxlines=3, spacing=6)
items = [(BLUE, "條件放 WHERE", "沒請假的人整個消失\n放 FILTER：留下並補 0"), (VIOLET, "週的定義", "1 號起每 7 天 vs 日曆週：\n同一批資料結果不同"), (TEAL, "ROLLUP 只掃一次", "手寫 UNION ALL 掃兩次；\n結果 EXCEPT 兩向都是 0")]
for i, (c, a, b) in enumerate(items):
    x = 72 + i * 496
    card(d, x, 634, x + 464, 800, accent=c, radius=14)
    T(d, (x + 22, 652), a, F(22, True), c, maxw=420, maxlines=1)
    d.rounded_rectangle([x + 16, 700, x + 448, 784], radius=10, fill=BGS[c])
    T(d, (x + 30, 714), b, F(17, True), INK, maxw=400, maxlines=3, spacing=6)
img.save(f"{OUT}/ptt07-totals.png"); print("totals")


