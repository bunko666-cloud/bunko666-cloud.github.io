# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #12：遞迴 CTE 與單據鏈。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt12-pg19-recursive-cte-document-chain"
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
def arrow(d, p, q, col, w=3, dashed=False):
    import math
    (x0, y0), (x1, y1) = p, q
    if dashed:
        L = math.hypot(x1 - x0, y1 - y0); n = int(L // 14)
        for i in range(0, n, 2):
            a = i / n; b = min((i + 1) / n, 1)
            d.line([(x0 + (x1 - x0) * a, y0 + (y1 - y0) * a), (x0 + (x1 - x0) * b, y0 + (y1 - y0) * b)], fill=col, width=w)
    else:
        d.line([p, q], fill=col, width=w)
def head(d, q, direction, col, s=11):
    x, y = q
    if direction == "r": pts = [(x, y), (x - s * 1.6, y - s), (x - s * 1.6, y + s)]
    elif direction == "d": pts = [(x, y), (x - s, y - s * 1.6), (x + s, y - s * 1.6)]
    elif direction == "l": pts = [(x, y), (x + s * 1.6, y - s), (x + s * 1.6, y + s)]
    else: pts = [(x, y), (x - s, y + s * 1.6), (x + s, y + s * 1.6)]
    d.polygon(pts, fill=col)
NW, NH = 150, 46
def node(d, cx, cy, label, col, sub=None):
    d.rounded_rectangle([cx - NW // 2, cy - NH // 2, cx + NW // 2, cy + NH // 2], radius=10, fill=BGS[col], outline=col, width=2)
    T(d, (cx - NW // 2 + 18, cy - 14), label, FM(20, True), INK, maxw=NW - 30, maxlines=1)
def edge(d, a, b, col, w=3, dashed=False):
    (ax, ay), (bx, by) = a, b
    p = (ax + NW // 2, ay); q = (bx - NW // 2 - 2, by)
    arrow(d, p, q, col, w, dashed); head(d, q, "r", col)

# 1 hero
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 12 篇（最後一篇）", RED, "從付款單一路往回找：單據鏈是有向圖，不是樹",
              "分批進貨、合併開票，讓同一張單據有兩條路；一條錯誤的回指，讓遞迴停不下來", tsize=42)
card(d, 72, 200, 1528, 618, accent=BLUE, radius=14)
cx = [175, 475, 775, 1075, 1375]
for i, (nm, c) in enumerate([("請購 PR", BLUE), ("採購 PO", TEAL), ("進貨 GR", VIOLET), ("憑單 AP", RED), ("付款 PAY", BLUE)]):
    T(d, (cx[i] - 60, 214), nm, F(20, True), c, maxw=140, maxlines=1)
N = {"PR-A": (cx[0], 335, BLUE), "PR-B": (cx[0], 440, BLUE), "PR-C": (cx[0], 500, BLUE), "PR-Z": (cx[0], 575, INK),
     "PO-1": (cx[1], 335, TEAL), "PO-2": (cx[1], 470, TEAL),
     "GR-1": (cx[2], 300, VIOLET), "GR-2": (cx[2], 370, VIOLET), "GR-3": (cx[2], 470, VIOLET),
     "AP-1": (cx[3], 335, RED), "AP-2": (cx[3], 440, RED), "RT-1": (cx[3], 525, VIOLET), "PAY-1": (cx[4], 335, BLUE)}
E = [("PR-A", "PO-1"), ("PR-B", "PO-2"), ("PR-C", "PO-2"), ("PO-1", "GR-1"), ("PO-1", "GR-2"), ("PO-2", "GR-3"),
     ("GR-1", "AP-1"), ("GR-2", "AP-1"), ("GR-3", "AP-2"), ("GR-3", "RT-1"), ("AP-1", "PAY-1")]
for a, b in E:
    hot = (a, b) in [("PO-1", "GR-1"), ("PO-1", "GR-2"), ("GR-1", "AP-1"), ("GR-2", "AP-1")]
    edge(d, N[a][:2], N[b][:2], RED if hot else MUTED, 4 if hot else 2)
for k, (x, y, c) in N.items(): node(d, x, y, k, c)
# bad back edge AP-1 -> PO-1 (dashed, violet)
ax, ay = N["AP-1"][0], N["AP-1"][1]; px, py = N["PO-1"][0], N["PO-1"][1]
arrow(d, (ax, ay - NH // 2), (ax, 252), VIOLET, 4, True); arrow(d, (ax, 252), (px, 252), VIOLET, 4, True); arrow(d, (px, 252), (px, py - NH // 2 - 2), VIOLET, 4, True)
head(d, (px, py - NH // 2 - 2), "d", VIOLET)
T(d, (600, 258), "錯誤回指 AP-1 → PO-1（環）", F(17, True), VIOLET, maxw=330, maxlines=1)
T(d, (790, 566), "PR-Z：孤立單據，同時是根與葉", F(16), MUTED, maxw=360, maxlines=1)
cards(d, [(RED, "兩條路到同一張單據", "PO-1 → GR-1 / GR-2 → AP-1\n沿路徑走 8 列，去重後 6 張"), (VIOLET, "環會讓遞迴停不下來", "CYCLE 標記、UNION 已拜訪集合\n深度上限、逾時，都能擋住"), (TEAL, "六種做法互相 EXCEPT", "163,922 個（請購單, 單據）配對\n兩個方向都是 0 列差異")], y0=640, y1=806, fs=17)
img.save(f"{OUT}/ptt12-hero.png"); print("hero")

# 2 chain
img, d = base("chain", "WITH RECURSIVE · 路徑與數量", RED, "同一張單據兩條路：UNION、UNION ALL 與數量加總",
              "去重只能放單號；沿路徑加總數量，分批進貨又合併開票的單據會被加兩次", tsize=40)
card(d, 72, 214, 780, 610, accent=BLUE, radius=14)
T(d, (96, 232), "從 PR-A 往下：小資料 8 列 vs 6 張", F(22, True), BLUE, maxw=660, maxlines=1)
rows = [("UNION ALL（每條路一列）", "8 列", RED), ("UNION（只放 doc_id）", "6 列", TEAL), ("UNION（多放 depth）", "6 列", BLUE), ("AP-1、PAY-1 的路徑數", "各 2 條", VIOLET)]
for i, (a, b, c) in enumerate(rows):
    y = 282 + i * 68
    d.rounded_rectangle([96, y, 756, y + 56], radius=10, fill=BGS[c])
    T(d, (112, y + 16), a, F(19, True), INK, maxw=420, maxlines=1)
    T(d, (580, y + 12), b, F(24, True), c, maxw=160, maxlines=1)
T(d, (96, 564), "UNION 比較整列：多放 path 就不會去重", F(16), MUTED, maxw=660, maxlines=1)
card(d, 804, 214, 1528, 610, accent=RED, radius=14)
T(d, (828, 232), "數量：沿路徑加總 vs 單據去重", F(22, True), RED, maxw=680, maxlines=1)
rows = [("小資料 PO-1 的憑單數量", "200 vs 100", RED), ("大表 UNION ALL 列數", "198,536", RED), ("大表不重複配對", "163,922", TEAL), ("進貨後未開票合計", "-793,644 vs 155,172", RED), ("算錯的採購單", "9,000 / 20,000", VIOLET)]
for i, (a, b, c) in enumerate(rows):
    y = 276 + i * 58
    d.rounded_rectangle([828, y, 1504, y + 52], radius=10, fill=BGS[c])
    T(d, (844, y + 14), a, F(18, True), INK, maxw=400, maxlines=1)
    T(d, (1190, y + 10), b, F(22, True), c, maxw=300, maxlines=1)
T(d, (828, 572), "負的未開票數量，通常就是重複計算", F(16), MUTED, maxw=680, maxlines=1)
cards(d, [(BLUE, "要加總：先去重", "把走得到的單據去重成集合\n再對單據自己的數量加總"), (TEAL, "只問直接關聯：不用遞迴", "未進貨 = 訂購量 − 進貨關聯加總\n獨立驗算 155,172 一致"), (VIOLET, "SEARCH 不去重", "DEPTH FIRST／BREADTH FIRST 只排序\nAP-1 仍然出現兩次")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt12-paths.png"); print("paths")

# 3 cycle
img, d = base("cycle", "環 · 無窮遞迴 · CYCLE", VIOLET, "一條錯誤的回指，讓遞迴停不下來：五種保護",
              "沒有防護的遞迴不會自己停，列數還會加倍成長；測試時先設好 statement_timeout 與 temp_file_limit", tsize=40)
card(d, 72, 214, 640, 610, accent=VIOLET, radius=14)
T(d, (96, 232), "PR-A 往下，經過環", F(22, True), VIOLET, maxw=500, maxlines=1)
def small(x, y, label, col): node(d, x, y, label, col)
small(190, 330, "PR-A", BLUE); small(190, 450, "PO-1", TEAL); small(420, 390, "GR-1/2", VIOLET); small(420, 520, "AP-1", RED)
arrow(d, (190, 353), (190, 425), MUTED, 3); head(d, (190, 427), "d", MUTED)
arrow(d, (265, 450), (345, 400), RED, 3); head(d, (347, 399), "r", RED)
arrow(d, (420, 413), (420, 495), RED, 3); head(d, (420, 497), "d", RED)
arrow(d, (345, 520), (190, 520), VIOLET, 3, True); arrow(d, (190, 520), (190, 478), VIOLET, 3, True); head(d, (190, 476), "u", VIOLET)
T(d, (96, 568), "is_cycle = t 的兩列：第二次回到 PO-1", F(16, True), VIOLET, maxw=520, maxlines=1)
card(d, 664, 214, 1528, 610, accent=BLUE, radius=14)
T(d, (688, 232), "五種保護，小資料 PR-A", F(22, True), BLUE, maxw=800, maxlines=1)
rows = [("外層 LIMIT 12", "取到 12 列就停", BLUE), ("statement_timeout 300ms", "57014 逾時中止", RED), ("深度上限 depth < 8", "列數 1,1,2,2,4,4,4,8,8", VIOLET), ("CYCLE ... SET is_cycle", "10 列，2 列標 t", TEAL), ("UNION（只放 doc_id）", "6 張單據，自己停", TEAL)]
for i, (a, b, c) in enumerate(rows):
    y = 276 + i * 58
    d.rounded_rectangle([688, y, 1504, y + 52], radius=10, fill=BGS[c])
    T(d, (704, y + 14), a, F(18, True), INK, maxw=330, maxlines=1)
    T(d, (1050, y + 14), b, F(18, True), c, maxw=440, maxlines=1)
T(d, (688, 572), "環是「同一條路徑上重複」，不是「兩條路碰到同一張」", F(16), MUTED, maxw=800, maxlines=1)
cards(d, [(VIOLET, "大表 50 個環", "50 張憑單回指自己的採購單\n環上的單據 200 張：PO 50、GR 100、AP 50"), (TEAL, "三種保護結果相同", "UNION、CYCLE、depth<12 都是 163,922\n與乾淨資料的閉包表差集為 0"), (RED, "深度上限的代價", "depth<12 去重前 206,696 列\n比 163,922 多了 42,774 列")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt12-cycle.png"); print("cycle")

# 4 methods
img, d = base("methods", "六種做法 · 預先算好 · EXPLAIN", TEAL, "六種做法 163,922 個配對完全一致，閉包表約 17 MB",
              "逐層 JOIN、遞迴 UNION、UNION ALL、CYCLE、閉包表、反方向往上；互相 EXCEPT 兩個方向都是 0", tsize=40)
card(d, 72, 214, 780, 610, accent=TEAL, radius=14)
T(d, (96, 232), "104,815 條關聯 · 6 種單據", F(22, True), TEAL, maxw=660, maxlines=1)
ms = [("m0 逐層 JOIN（對照組）", "163,922"), ("m1 遞迴 UNION", "163,922"), ("m2 UNION ALL + DISTINCT", "163,922"), ("m3 CYCLE + DISTINCT", "163,922"), ("m4 閉包表（迴圈五輪）", "163,922"), ("m5 從每張單據往上", "163,922")]
for i, (a, b) in enumerate(ms):
    y = 276 + i * 50
    d.rounded_rectangle([96, y, 756, y + 42], radius=10, fill=TEAL_BG)
    T(d, (112, y + 10), a, F(18, True), INK, maxw=440, maxlines=1)
    T(d, (580, y + 8), b, F(22, True), TEAL, maxw=160, maxlines=1)
T(d, (96, 580), "閉包表每層新增 30,000 / 50,000 / 29,000 / 24,922", F(15), MUTED, maxw=660, maxlines=1)
card(d, 804, 214, 1528, 610, accent=BLUE, radius=14)
T(d, (828, 232), "EXPLAIN 只看形狀", F(22, True), BLUE, maxw=680, maxlines=1)
d.rounded_rectangle([828, 280, 1504, 470], radius=10, fill=BLUE_BG)
T(d, (846, 292), "CTE Scan on down\n  -> Recursive Union\n       -> Result（起點）\n       -> Nested Loop\n            -> WorkTable Scan on down\n            -> Index Only Scan doc_link_pkey", FM(16, True), INK, maxw=640, maxlines=6, spacing=8)
T(d, (828, 490), "向下用 parent_id 索引，向上用 child_id 索引\nCYCLE：WorkTable Scan 加 Filter: NOT is_cycle\nSEARCH DEPTH FIRST：外層多一個 Sort\n起點三萬個時改成 Hash Join", F(16, True), INK, maxw=680, maxlines=4, spacing=8)
cards(d, [(TEAL, "根與葉：三種寫法一致", "NOT EXISTS、LEFT JOIN、EXCEPT\n根 30,000（全是請購單）、葉 17,793"), (BLUE, "閉包表", "16 萬列、約 17 MB\n適合寫入少、查詢多；用排程重建"), (VIOLET, "物化路徑與 ltree", "只適合樹；單據鏈是有向圖\n本機 ltree 可用但未安裝，未實測")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt12-methods.png"); print("methods")
