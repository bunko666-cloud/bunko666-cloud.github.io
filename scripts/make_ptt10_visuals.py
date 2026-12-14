# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #10：依優先順序彙總狀態。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt10-pg19-status-priority"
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

# 1 hero
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 10 篇", RED, "同一張單有 Fail、Pending、OK：狀態只能顯示一個，顯示哪個？",
              "不是字母順序，是業務的優先順序：Fail > Pending > OK；把它寫進 SQL", tsize=40)
cols = [(BLUE, "原貼資料", "同一單號多筆明細（8 筆）", [("A（3 筆）　合計 500", "OK · Pending · OK"), ("B（2 筆）　合計 200", "OK · Fail"), ("C（3 筆）　合計 300", "OK · OK · OK")], "原查詢在 PG 19 → 42803 錯誤"),
        (RED, "字母順序 ≠ 優先順序", "min(status) / max(status)", [("A　min / max", "OK / Pending"), ("B　min / max", "Fail / OK"), ("C　min / max", "OK / OK")], "A 要用 max 才對、B 要用 min 才對"),
        (TEAL, "依優先序 Fail > Pending > OK", "換成數字取最小，再換回名稱", [("A", "Pending"), ("B", "Fail"), ("C", "OK")], "三張單都對了，合計照常 sum")]
for i, (c, a, sub, rows, note) in enumerate(cols):
    x = 72 + i * 492
    card(d, x, 214, x + 464, 610, accent=c, radius=14)
    T(d, (x + 22, 232), a, F(26, True), c, maxw=420, maxlines=1)
    T(d, (x + 22, 274), sub, F(18, True), INK, maxw=420, maxlines=1)
    for k, (l, r) in enumerate(rows):
        y = 324 + k * 84
        d.rounded_rectangle([x + 18, y, x + 446, y + 70], radius=10, fill=BGS[c])
        T(d, (x + 32, y + 8), l, F(16), MUTED, maxw=400, maxlines=1)
        T(d, (x + 32, y + 34), r, F(22, True), c, maxw=400, maxlines=1)
    T(d, (x + 22, 570), note, F(16, True), INK, maxw=420, maxlines=1)
cards(d, [(BLUE, "min(CASE ...)", "Fail=1、Pending=2、OK=3\n取最小，再用陣列換回名稱"), (VIOLET, "bool_or 一串 CASE", "有 Fail 就 Fail、\n有 Pending 就 Pending、全 OK 才 OK"), (TEAL, "規則表 + LEFT JOIN", "status_rank 放優先序\n新增狀態 = INSERT 一列")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt10-hero.png"); print("hero")

# 2 methods
img, d = base("methods", "20 萬筆 · 九種寫法", BLUE, "九種寫法、39,767 張單：互相 EXCEPT，兩個方向都是 0",
              "合計與狀態逐列相同；另用獨立算法驗證有 Fail 的單 8,851、Pending 且無 Fail 的單 19,617", tsize=38)
card(d, 72, 214, 1000, 610, accent=BLUE, radius=14)
T(d, (96, 232), "九種寫法（每張單：合計 + 狀態）", F(20, True), BLUE, maxw=880, maxlines=1)
ms = [("1 min(CASE)", "換成數字取最小", BLUE), ("2 bool_or", "有 Fail 就 Fail", BLUE), ("3 規則表", "join + min(prio)", TEAL),
      ("4 array_position", "陣列位置當數字", VIOLET), ("5 enum", "min(status_e)", VIOLET), ("6 DISTINCT ON", "每單取第一列", TEAL),
      ("7 row_number", "視窗取第 1 名", TEAL), ("8 LATERAL", "LIMIT 1", TEAL), ("9 EXISTS", "有沒有 Fail", BLUE)]
for k, (a, b, c) in enumerate(ms):
    x = 96 + (k % 3) * 296; y = 272 + (k // 3) * 100
    d.rounded_rectangle([x, y, x + 280, y + 86], radius=12, fill=BGS[c], outline=c, width=3)
    T(d, (x + 16, y + 12), a, F(20, True), c, maxw=250, maxlines=1)
    T(d, (x + 16, y + 48), b, F(17), INK, maxw=250, maxlines=1)
T(d, (96, 584), "r_case 對其他八種，各比兩個方向：16 個差集，全部 0 列", F(16, True), INK, maxw=880, maxlines=1)
card(d, 1024, 214, 1528, 610, accent=TEAL, radius=14)
T(d, (1048, 232), "每張單的最終狀態", F(20, True), TEAL, maxw=460, maxlines=1)
dist = [("Fail", 8851, RED), ("Pending", 19617, VIOLET), ("OK", 11299, TEAL)]
for i, (nm, v, c) in enumerate(dist):
    y = 290 + i * 86
    T(d, (1048, y), nm, F(19, True), INK, maxw=120, maxlines=1)
    wbar = int(v / 19617 * 300)
    d.rounded_rectangle([1048, y + 34, 1048 + wbar, y + 58], radius=8, fill=BGS[c], outline=c, width=3)
    T(d, (1048 + wbar + 12, y + 32), f"{v:,}", F(20, True), c, maxw=140, maxlines=1)
T(d, (1048, 556), "合計 39,767 張單（20 萬筆明細）", F(17, True), INK, maxw=450, maxlines=1)
cards(d, [(BLUE, "獨立驗證", "有 Fail 的單 8,851\nPending 且無 Fail 的單 19,617"), (TEAL, "取整列也一致", "DISTINCT ON、row_number、array_agg、\nLATERAL、min(ARRAY)、min(ROW) 挑同一筆"), (VIOLET, "髒資料版也一致", "5 種寫法互比 0 列\n46 張整張都不認識 → NULL")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt10-methods.png"); print("methods")

# 3 ties
img, d = base("ties", "平手 · 決勝規則", RED, "同一張單兩筆 Fail：沒寫決勝規則，答案取決於實體順序",
              "39,767 張單裡有 12,963 張挑到不同的明細列；狀態不同的是 0 張——所以平常看不出來", tsize=38)
card(d, 72, 214, 900, 610, accent=RED, radius=14)
T(d, (96, 232), "單 1：四個步驟，兩筆 Fail", F(20, True), RED, maxw=780, maxlines=1)
steps = [("S1", "OK", "09:00", TEAL, ""), ("S2", "Fail", "09:10", RED, "timeout"), ("S3", "Fail", "09:05", RED, "disk full"), ("S4", "Pending", "09:20", VIOLET, "")]
for i, (s, st, tm, c, note) in enumerate(steps):
    y = 276 + i * 62
    d.rounded_rectangle([96, y, 876, y + 52], radius=10, fill=BGS[c], outline=c, width=2)
    T(d, (112, y + 13), s, FM(19, True), INK, maxw=50, maxlines=1)
    T(d, (180, y + 12), st, F(21, True), c, maxw=130, maxlines=1)
    T(d, (340, y + 14), tm, FM(18, True), INK, maxw=100, maxlines=1)
    T(d, (480, y + 14), note, F(18), MUTED, maxw=380, maxlines=1)
d.rounded_rectangle([96, 532, 480, 590], radius=10, fill=TEAL_BG); T(d, (112, 546), "ORDER BY …, ts → S3 disk full", F(17, True), TEAL, maxw=360, maxlines=1)
d.rounded_rectangle([492, 532, 876, 590], radius=10, fill=BLUE_BG); T(d, (508, 546), "ORDER BY …, ts DESC → S2 timeout", F(17, True), BLUE, maxw=360, maxlines=1)
card(d, 924, 214, 1528, 610, accent=VIOLET, radius=14)
T(d, (948, 232), "單 2：兩筆 Fail 同一秒", F(20, True), VIOLET, maxw=560, maxlines=1)
T(d, (948, 276), "id 5 · S1 · bad label · 10:00:00\nid 6 · S2 · bad barcode · 10:00:00", F(18, True), INK, maxw=560, maxlines=2, spacing=8)
T(d, (948, 350), "時間也平手，只剩 id 能決勝", F(18, True), VIOLET, maxw=560, maxlines=1)
d.rounded_rectangle([948, 410, 1504, 586], radius=12, fill=RED_BG)
T(d, (968, 424), "把資料倒著存一份再各做一次", F(17, True), INK, maxw=520, maxlines=1)
T(d, (968, 462), "12,963", F(46, True), RED, maxw=240, maxlines=1)
T(d, (1210, 478), "/ 39,767 張單\n挑到不同的明細列", F(17, True), RED, maxw=280, maxlines=2, spacing=6)
T(d, (968, 540), "狀態不同：0 張", F(17, True), TEAL, maxw=520, maxlines=1)
cards(d, [(BLUE, "DISTINCT ON", "ORDER BY 單號, 優先序, ts, id\n最後一欄用唯一值收尾"), (TEAL, "array_agg(...)[1]", "(array_agg(s ORDER BY …))[1]\n整列或欄位都能取"), (VIOLET, "min(ROW(...))", "PG 19.0 可用，回傳匿名 record\n要 ::text::具名型別才能取欄位")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt10-ties.png"); print("ties")

# 4 unknown
img, d = base("unknown", "不認識的狀態", VIOLET, "不認識的狀態與 NULL：四個常見的寫法陷阱",
              "先決定政策（略過？標記？），再選寫法；髒資料會改變整張單的狀態", tsize=40)
tr = [(RED, "CASE ... ELSE 0", "不認識的變成最優先", "每張單都有不認識的明細 → 5 張單全部 prio 0"),
      (RED, "串尾 ELSE 'OK'", "整張都不認識卻說成 OK", "C 單：ELSE 'OK' → OK；無 ELSE → NULL"),
      (VIOLET, "INNER JOIN 規則表", "不認識的明細連數量一起丟", "A 合計 300 → 100；C 單整張消失"),
      (BLUE, "ORDER BY prio DESC", "NULL 排最前面", "要加 NULLS LAST，否則選到 Skipped / fail")]
for i, (c, a, b, e) in enumerate(tr):
    x = 72 + (i % 2) * 468; y = 214 + (i // 2) * 204
    card(d, x, y, x + 444, y + 188, accent=c, radius=14)
    T(d, (x + 22, y + 16), a, F(22, True), c, maxw=400, maxlines=1)
    T(d, (x + 22, y + 58), b, F(18, True), INK, maxw=400, maxlines=1)
    d.rounded_rectangle([x + 16, y + 104, x + 428, y + 172], radius=10, fill=BGS[c])
    T(d, (x + 28, y + 114), e, F(16, True), c, maxw=388, maxlines=2, spacing=6)
card(d, 1024, 214, 1528, 610, accent=TEAL, radius=14)
T(d, (1048, 232), "大表的髒資料版", F(22, True), TEAL, maxw=460, maxlines=1)
T(d, (1048, 272), "Skipped 4,000 · NULL 2,020 · 小寫 fail 920", F(16, True), INK, maxw=460, maxlines=1)
st = [("含不認識明細的單", "6,371", VIOLET), ("狀態因此改變的單", "720", RED), ("整張都不認識 → NULL", "46", BLUE)]
for i, (a, b, c) in enumerate(st):
    y = 316 + i * 92
    d.rounded_rectangle([1048, y, 1504, y + 78], radius=10, fill=BGS[c])
    T(d, (1064, y + 8), a, F(16), MUTED, maxw=420, maxlines=1)
    T(d, (1064, y + 32), b, F(30, True), c, maxw=400, maxlines=1)
T(d, (1048, 594), "", F(14), MUTED, maxw=450, maxlines=1)
cards(d, [(TEAL, "略過並另外數出來", "NOT EXISTS 找不在規則表的資料\nNOT IN 會漏掉 NULL（4 vs 6）"), (BLUE, "外鍵 + NOT NULL", "外鍵不管 NULL；舊表用\nNOT VALID，清完再 VALIDATE"), (VIOLET, "enum 的順序", "ADD VALUE 預設加最後\n要寫 BEFORE；不能 DROP VALUE")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt10-unknown.png"); print("unknown")
