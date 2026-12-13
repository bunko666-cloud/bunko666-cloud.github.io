# -*- coding: utf-8 -*-
"""permuteseq 專文 3 張 1600x900 日系白底編輯風圖卡。所有數字取自 rocky2 2026-12-14 實機執行紀錄
（/rustboy/permuteseq-blog/logs/permuteseq-demo-20261214-073556.log）；散點圖資料為同次執行匯出的
tank_results.csv（k=20，各 300 次）。"""
import os, sys, json, random
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *

W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/pg19-permuteseq-german-tank-problem"
DATA = "/workspace/permuteseq-blog/data/tank_k20_estimates.json"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "rocky2 · PG 19.0 · permuteseq 1.2 · 2026-12-14 實機驗證"

def base(name, tag, tagcol, title, sub, tsize=44):
    CUR["n"] = name
    img = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(img); topbar(d, W)
    pill(d, 72, 40, tag, F(20, True), tagcol, BGS[tagcol], padx=22, pady=6)
    b = T(d, (72, 96), title, F(tsize, True), INK, maxw=W - 144, maxlines=1)
    T(d, (72, b + 10), sub, F(23), MUTED, maxw=W - 144, maxlines=1)
    footer(d, W, H, FOOT, size=18, m=72)
    return img, d

def icon_dot(d, x, y, c, glyph):
    d.ellipse([x, y, x + 44, y + 44], fill=BGS[c])
    d.text((x + 22, y + 22), glyph, font=F(24, True), fill=c, anchor="mm")

# ===== 1. hero =====
img, d = base("hero", "PG extension 專欄 · permuteseq 1.2", BLUE,
              "流水號會洩漏你的訂單量：用 permuteseq 讓德國坦克估計法失效",
              "抽到幾個編號，就能估出總數；把編號換成「排列後」的值，估計就只剩範圍上限", tsize=42)
cw, gap, y1, y2 = 340, 24, 236, 650
xs = [72 + i * (cw + gap) for i in range(4)]
def card4(x, c, glyph, label, l1, big, l2, note):
    card(d, x, y1, x + cw, y2, accent=c, radius=14)
    icon_dot(d, x + 24, y1 + 30, c, glyph)
    T(d, (x + 84, y1 + 38), label, F(26, True), c, maxw=cw - 108, maxlines=1)
    b = T(d, (x + 24, y1 + 100), l1, F(18), MUTED, maxw=cw - 48, maxlines=4, spacing=4)
    T(d, (x + 24, y1 + 206), big, F(34, True), INK, maxw=cw - 48, maxlines=1)
    T(d, (x + 24, y1 + 270), l2, F(19), MUTED, maxw=cw - 48, maxlines=3, spacing=6)
    T(d, (x + 24, y2 - 52), note, F(18), c, maxw=cw - 48, maxlines=1)
card4(xs[0], BLUE, "坦", "德國坦克問題", "抽 k 個編號，最大值 m，估計總數＝", "m + m/k − 1", "二戰盟軍用序號估出坦克月產量，比情報準", "估計式只需要「編號連續」")
card4(xs[1], RED, "漏", "循序 ID 的洩漏", "連號訂單 50,000 筆，隨機看到 10 個", "估計 49,242", "真實總數 50,000，誤差 1.5%；k=20 平均誤差 3.7%", "k=100 平均誤差 0.7%")
card4(xs[2], TEAL, "排", "排列後的 ID", "同一批訂單，編號改用 permute_nextval（範圍 1～1,000,000）", "估計 1,049,549", "估到的是範圍上限，不是 50,000", "300 次平均 1,001,062")
card4(xs[3], VIOLET, "鍵", "四個函式", "permute_nextval\nreverse_permute\nrange_encrypt_element\nrange_decrypt_element", "Feistel × 9 輪", "加上 cycle-walking，輸出保證落在原範圍", "不是密碼學級保證")
card(d, 72, 686, 1528, 760, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 706), "10,000 個值 → 10,000 個不重複輸出、解回原值 0 筆錯誤、README 範例逐字相同；同一把金鑰＝同一個排列，金鑰要當密碼管", F(21, True), INK, maxw=1410, maxlines=1)
img.save(f"{OUT}/permuteseq-hero.png"); print("saved hero")

# ===== 2. tank estimator strip chart =====
sets = json.load(open(DATA))
img, d = base("tank", "德國坦克估計法 · 300 次重複", RED, "同樣抽 20 個編號，估計值落在哪裡？",
              "每個點是一次「抽 20 個編號 → 估計值 = m + m/k − 1」；真實訂單數固定 50,000", tsize=44)
card(d, 72, 216, 1528, 640, radius=14)
x0, x1 = 400, 1490
vmax = 1_200_000
def X(v): return x0 + (x1 - x0) * v / vmax
rows = [("循序 ID", "1, 2, 3 … 50,000", sets["plain"], BLUE, "平均估計 49,981"),
        ("排列後，範圍 1～1,000,000", "permute_nextval", sets["perm_b"], RED, "平均估計 1,001,062"),
        ("排列後，範圍剛好 1～50,000", "號碼用完時", sets["perm_a"], TEAL, "平均估計 50,231")]
ys = [320, 440, 560]
# axis
for v in range(0, vmax + 1, 200_000):
    xx = X(v); d.line([(xx, 270), (xx, 606)], fill=BORDER, width=1)
    T(d, (xx - 30, 612), f"{v:,}" if v else "0", F(16), LIGHT, maxw=90, maxlines=1)
rnd = random.Random(20261214)
ov = Image.new("RGBA", (W, H), (0, 0, 0, 0)); od = ImageDraw.Draw(ov)
for (lab, sub, vals, col, avg), y in zip(rows, ys):
    d.line([(72 + 24, y + 46), (x1, y + 46)], fill=BORDER, width=1)
    T(d, (96, y - 30), lab, F(22, True), col, maxw=290, maxlines=2, spacing=4)
    T(d, (96, y + 22), avg, F(18), MUTED, maxw=290, maxlines=1)
    for v in vals:
        cx, cy = X(v), y + rnd.uniform(-26, 26)
        r = 5
        h = col.lstrip("#"); rgb = tuple(int(h[i:i+2], 16) for i in (0, 2, 4))
        od.ellipse([cx - r, cy - r, cx + r, cy + r], fill=rgb + (110,))
img.paste(ov, (0, 0), ov); d = ImageDraw.Draw(img)
xn = X(50_000)
d.line([(xn, 262), (xn, 606)], fill=INK, width=2)
T(d, (xn + 8, 226), "真實 N = 50,000", F(19, True), INK, maxw=240, maxlines=1)
T(d, (X(1_000_000) - 150, 226), "範圍上限 1,000,000", F(19, True), RED, maxw=260, maxlines=1)
d.line([(X(1_000_000), 262), (X(1_000_000), 606)], fill=RED, width=1)
# bottom stats: mean abs error by k (plain)
T(d, (72, 660), "循序 ID：抽的編號越多，估得越準（300 次平均絕對誤差）", F(22, True), INK, maxw=1456, maxlines=1)
ks = [(5, "13.8%"), (10, "6.6%"), (20, "3.7%"), (50, "1.5%"), (100, "0.7%")]
cwid, cg = 270, 26
for i, (k, e) in enumerate(ks):
    x = 72 + i * (cwid + cg)
    card(d, x, 704, x + cwid, 800, accent=BLUE, radius=12)
    T(d, (x + 22, 722), f"抽 {k} 個", F(20), MUTED, maxw=cwid - 40, maxlines=1)
    T(d, (x + 22, 752), e, F(30, True), BLUE, maxw=cwid - 40, maxlines=1)
img.save(f"{OUT}/permuteseq-tank-estimates.png"); print("saved tank")

# ===== 3. how a range is permuted =====
img, d = base("map", "範圍排列 · range_encrypt_element", TEAL, "第 i 筆訂單 → 對外編號：同一範圍內一對一換位",
              "範圍 1～10,000、金鑰 123456789012345：一次實跑，全部 10,000 個值都驗過", tsize=44)
# left: mapping
card(d, 72, 216, 640, 760, accent=BLUE, radius=14)
T(d, (96, 244), "前 10 筆", F(24, True), BLUE, maxw=500, maxlines=1)
T(d, (96, 282), "原始序號", F(18), MUTED, maxw=200, maxlines=1)
T(d, (470, 282), "對外編號", F(18), MUTED, maxw=140, maxlines=1)
enc = [4191, 1429, 5236, 2236, 7298, 7188, 7051, 747, 4043, 6656]
for i, e in enumerate(enc):
    y = 322 + i * 40
    d.rounded_rectangle([96, y, 190, y + 32], radius=8, fill=BLUE_BG)
    T(d, (96 + 47 - 11 * len(str(i + 1)) / 1.2, y + 3), str(i + 1), FM(20, True), BLUE, maxw=90, maxlines=1)
    d.rounded_rectangle([470, y, 580, y + 32], radius=8, fill=TEAL_BG)
    T(d, (470 + 55 - 6.5 * len(str(e)), y + 3), str(e), FM(20, True), TEAL, maxw=110, maxlines=1)
    d.line([(198, y + 16), (462, y + 16)], fill=LIGHT, width=2)
    d.polygon([(462, y + 10), (462, y + 22), (472, y + 16)], fill=LIGHT)
T(d, (96, 728), "連號 1、2、3 之間看不出關係", F(18), MUTED, maxw=520, maxlines=1)
# right: how
steps = [(VIOLET, "① 算區塊大小", "範圍 10,000 需要 14 位元，左右各 7 位元（依原始碼推算）"),
         (BLUE, "② Feistel 九輪", "round 函式是 PG 內部的 hash_uint32，子金鑰取自 64 位元金鑰"),
         (RED, "③ cycle-walking", "結果若超出 1～10,000，就再換一輪，直到落進範圍"),
         ]
sx, sw = 676, 852
for i, (c, lab, txt) in enumerate(steps):
    y = 216 + i * 112
    card(d, sx, y, sx + sw, y + 98, accent=c, radius=12)
    T(d, (sx + 24, y + 22), lab, F(23, True), c, maxw=240, maxlines=1)
    T(d, (sx + 250, y + 24), txt, F(20), INK, maxw=sw - 276, maxlines=2, spacing=6)
# verification grid
T(d, (sx, 566), "同一次實跑的驗證結果", F(22, True), INK, maxw=800, maxlines=1)
vs = [("10,000", "輸入個數"), ("10,000", "不重複輸出"), ("1 ～ 10,000", "最小～最大"), ("0", "解回原值錯誤")]
vw, vg = 195, 24
for i, (big, lab) in enumerate(vs):
    x = sx + i * (vw + vg)
    card(d, x, 606, x + vw, 704, accent=TEAL, radius=12)
    T(d, (x + 16, 624), big, F(26, True), TEAL, maxw=vw - 28, maxlines=1)
    T(d, (x + 16, 666), lab, F(18), MUTED, maxw=vw - 28, maxlines=1)
T(d, (sx, 722), "換一把金鑰（K2）：同樣 10,000 個值，只有 2 個位置碰巧相同——這是隨機排列的預期", F(19), MUTED, maxw=sw, maxlines=2, spacing=6)
img.save(f"{OUT}/permuteseq-range-mapping.png"); print("saved map")
print("WARN:", WARN)
