# -*- coding: utf-8 -*-
"""hll 專文 4 張 1600x900 日系白底編輯風圖卡（發行版）。數字取自 2026-12-14 實機執行；story 圖的資料為模擬的虛構網站訪客。"""
import os, sys, math
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/pg19-hll-hyperloglog-unique-visitors"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "Rocky Linux 10.3 · PG 19.0 · hll 2.21 · 2026-12-14 實機驗證"
def base(name, tag, tagcol, title, sub, tsize=44):
    CUR["n"] = name
    img = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(img); topbar(d, W)
    pill(d, 72, 40, tag, F(20, True), tagcol, BGS[tagcol], padx=22, pady=6)
    b = T(d, (72, 96), title, F(tsize, True), INK, maxw=W - 144, maxlines=1)
    T(d, (72, b + 10), sub, F(23), MUTED, maxw=W - 144, maxlines=1)
    footer(d, W, H, FOOT, size=18, m=72)
    return img, d
def arrow(d, x1, y, x2, col=LIGHT):
    d.line([(x1, y), (x2 - 10, y)], fill=col, width=3)
    d.polygon([(x2 - 12, y - 8), (x2 - 12, y + 8), (x2, y)], fill=col)

# story: 30 days of visitors
img, d = base("story", "一個生活場景 · 模擬資料", RED, "「今天有幾個不重複的訪客？」每天加起來，會是錯的",
              "30 天、148 萬次造訪、30 萬個會員（模擬資料）：三種算法的 30 天不重複人數", tsize=42)
cols = [(RED, "把 30 天的每日人數加起來", "1,190,060", "同一個人天天來，被數了很多次", "錯得離譜：是正解的 4.2 倍"),
        (INK, "count(DISTINCT user_id)", "283,463", "正確答案；要掃全部 148 萬筆原始資料", "表 51 MB，要記住每個 ID"),
        (TEAL, "合併 30 個每日 sketch", "274,952", "hll_union_agg：每天一個 1,287 bytes 的小東西", "誤差 −3.0%；30 天合計約 38 KB")]
cw = 460; gap = 40
for i, (c, a, n, b, e) in enumerate(cols):
    x = 72 + i * (cw + gap)
    card(d, x, 214, x + cw, 760, accent=c if c != INK else BLUE, radius=14)
    T(d, (x + 28, 242), a, F(24, True), c if c != INK else BLUE, maxw=cw - 56, maxlines=2)
    T(d, (x + 28, 340), n, F(70, True), c if c != INK else INK, maxw=cw - 56, maxlines=1)
    T(d, (x + 28, 470), b, F(22), MUTED, maxw=cw - 56, maxlines=3, spacing=8)
    d.rounded_rectangle([x + 24, 640, x + cw - 24, 724], radius=10, fill=BGS[c])
    T(d, (x + 42, 660), e, F(21, True), c if c != INK else INK, maxw=cw - 84, maxlines=2, spacing=6)
T(d, (72, 790), "不重複人數是「集合」的性質：每天的集合可以合併（聯集），但每天的「人數」不能相加。", F(24, True), INK, maxw=1456, maxlines=1)
img.save(f"{OUT}/hll-story.png"); print("story")

# hero: how it works
img, d = base("hero", "PG extension 專欄 · hll 2.21", BLUE, "HyperLogLog：用 1.3 KB 估計幾百萬個不重複值",
              "把每個 ID 雜湊成一串位元；開頭的 0 越多，代表「看過越多不同的 ID」", tsize=44)
steps = [(BLUE, "1 雜湊", "hll_hash_text / integer / bigint", "user 8841 → 64 位元雜湊值"),
         (TEAL, "2 分桶", "用前 11 個位元挑一個暫存器，一共 2048 個", "桶 #361（log2m = 11）"),
         (VIOLET, "3 記最大值", "每個桶只記「剩下位元的前導 0 個數」的最大值，5 bit", "桶 #361：max 5 → 只保留 5"),
         (RED, "4 估計", "取調和平均並做偏差修正，就是估計值", "hll_cardinality：標準誤差 1.04/√2048 ≈ 2.3%")]
cw = 340; gap = 24
for i, (c, a, b, e) in enumerate(steps):
    x = 72 + i * (cw + gap)
    card(d, x, 224, x + cw, 640, accent=c, radius=14)
    T(d, (x + 24, 252), a, F(28, True), c, maxw=cw - 48, maxlines=1)
    T(d, (x + 24, 318), b, F(20), MUTED, maxw=cw - 48, maxlines=4, spacing=8)
    d.rounded_rectangle([x + 20, 500, x + cw - 20, 610], radius=10, fill=BGS[c])
    T(d, (x + 34, 516), e, F(18, True), c, maxw=cw - 68, maxlines=3, spacing=6)
    if i < 3: arrow(d, x + cw + 2, 430, x + cw + gap - 2, LIGHT)
card(d, 72, 676, 1528, 800, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 698), "大小固定：2,048 個 × 5 bit ＝ 1,280 bytes（外加 7 bytes 標頭），不管有 1 萬或 1 千萬個不同的人", F(21, True), INK, maxw=1410, maxlines=1)
T(d, (98, 742), "兩個 sketch 合併：每個桶取較大值（hll_union）。所以每天的 sketch 可以合併成每週、每月", F(20), MUTED, maxw=1410, maxlines=1)
img.save(f"{OUT}/hll-hero.png"); print("hero")

# error chart: measured vs theory over log2m (n=100k, 30 trials each, regwidth 5)
data = [(4,26.00,20.70),(5,18.38,16.78),(6,13.00,10.25),(7,9.19,8.70),(8,6.50,6.40),(9,4.60,4.60),(10,3.25,2.72),(11,2.30,2.00),(12,1.63,1.41),(13,1.15,1.07),(14,0.81,0.66),(15,0.57,1.09),(16,0.41,0.31)]
img, d = base("error", "實測 · 每個點 30 次試驗", VIOLET, "誤差：理論 1.04/√m 與實測幾乎重合",
              "n = 100,000 個不同的 ID；橫軸 log2m（暫存器數 m = 2^log2m），縱軸為相對誤差（%）", tsize=44)
card(d, 72, 212, 1010, 800, accent=VIOLET, radius=14)
px0, py0, px1, py1 = 150, 290, 980, 730
def X(l): return px0 + (l - 4) * (px1 - px0) / 12
def Y(v): return py1 - (math.log10(v) - math.log10(0.2)) * (py1 - py0) / (math.log10(30) - math.log10(0.2))
for v in [0.3, 1, 3, 10, 30]:
    d.line([(px0, Y(v)), (px1, Y(v))], fill=(232, 236, 241), width=1)
    T(d, (96, Y(v) - 12), f"{v}%", F(17), MUTED, maxw=60, maxlines=1)
for l in range(4, 17):
    T(d, (X(l) - 8, py1 + 10), str(l), F(17), MUTED, maxw=40, maxlines=1)
T(d, (px1 - 150, py1 + 38), "log2m", F(18, True), MUTED, maxw=150, maxlines=1)
pts_t = [(X(l), Y(t)) for l, t, m in data]; pts_m = [(X(l), Y(m)) for l, t, m in data]
d.line(pts_t, fill=VIOLET, width=4)
d.line(pts_m, fill=TEAL, width=4)
for (x, y) in pts_t: d.ellipse([x - 6, y - 6, x + 6, y + 6], fill=VIOLET)
for (x, y) in pts_m: d.ellipse([x - 6, y - 6, x + 6, y + 6], fill=TEAL)
T(d, (px0 + 20, 236), "● 理論 1.04/√m", F(21, True), VIOLET, maxw=300, maxlines=1)
T(d, (px0 + 320, 236), "● 實測（RMS）", F(21, True), TEAL, maxw=300, maxlines=1)
card(d, 1040, 212, 1528, 800, accent=TEAL, radius=14)
T(d, (1064, 238), "預設 hll(11,5)，各基數", F(23, True), TEAL, maxw=440, maxlines=1)
rows = [("n", "試驗", "RMS 誤差"), ("100", "30", "0.00%（精確）"), ("1,000", "30", "1.22%"), ("10,000", "30", "1.59%"), ("100,000", "30", "2.00%"), ("1,000,000", "10", "2.48%"), ("10,000,000", "3", "2.71%")]
for i, (a, b, c) in enumerate(rows):
    y = 292 + i * 52
    f = F(20, True) if i == 0 else F(21)
    T(d, (1064, y), a, f, INK, maxw=150, maxlines=1); T(d, (1220, y), b, f, MUTED, maxw=70, maxlines=1); T(d, (1300, y), c, f, INK, maxw=220, maxlines=1)
d.rounded_rectangle([1064, 680, 1504, 776], radius=10, fill=TEAL_BG)
T(d, (1082, 692), "log2m 每加 1：大小 ×2、誤差 ÷√2", F(21, True), TEAL, maxw=410, maxlines=1)
T(d, (1082, 728), "1M 的 10 次試驗中，最大誤差 6.05%", F(19), MUTED, maxw=410, maxlines=1)
img.save(f"{OUT}/hll-error.png"); print("error")

# representation transitions
img, d = base("repr", "EMPTY → EXPLICIT → SPARSE → FULL", RED, "一個 sketch 會長大，但有上限",
              "預設 hll(11,5,-1,1)：實測各階段切換點與位元組數（含 4 bytes 的 varlena 標頭）", tsize=44)
card(d, 72, 212, 1528, 560, accent=RED, radius=14)
segs = [(RED, "EMPTY", "0 個", "7 B"), (BLUE, "EXPLICIT", "1 – 160 個", "15 – 1,287 B（8 B／ID，精確）"), (TEAL, "SPARSE", "161 – 768 個", "321 B 起，隨暫存器變多"), (VIOLET, "FULL", "769 個以上", "固定 1,287 B")]
ws = [140, 420, 400, 456]
x = 104
for (c, a, b, e), w in zip(segs, ws):
    d.rounded_rectangle([x, 268, x + w - 8, 340], radius=10, fill=BGS[c])
    T(d, (x + 14, 284), a, F(24, True), c, maxw=w - 36, maxlines=1)
    T(d, (x + 8, 366), b, F(21, True), INK, maxw=w - 24, maxlines=1)
    T(d, (x + 8, 410), e, F(19), MUTED, maxw=w - 24, maxlines=3, spacing=6)
    x += w
T(d, (104, 500), "EMPTY / EXPLICIT 的估計值是精確的；SPARSE / FULL 才是估計", F(21, True), INK, maxw=1380, maxlines=1)
card(d, 72, 584, 1528, 800, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 606), "切換點可以調：expthresh=0 跳過 EXPLICIT（第 1 個就是 SPARSE）；sparseon=0 直接 FULL", F(20, True), INK, maxw=1410, maxlines=1)
T(d, (98, 648), "log2m=10：EXPLICIT 到 80、FULL 從 409 起 647 B；log2m=14：SPARSE 從 1,281、FULL 從 5,035 起 10,247 B", F(19), MUTED, maxw=1410, maxlines=1)
T(d, (98, 690), "FULL 大小 ＝ regwidth × 2^log2m ÷ 8 ＋ 7 bytes；本機 PG 19 的 hll 接受 log2m 0–17、regwidth 0–7", F(19), MUTED, maxw=1410, maxlines=1)
T(d, (98, 732), "EXPLICIT 轉 SPARSE 時位元組數會「掉下來」（1,287 → 321），因為 SPARSE 只存非零暫存器", F(19), MUTED, maxw=1410, maxlines=1)
img.save(f"{OUT}/hll-repr.png"); print("repr")
