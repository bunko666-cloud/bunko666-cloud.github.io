# -*- coding: utf-8 -*-
"""icu_ext 專文 4 張 1600x900 日系白底編輯風圖卡（發行版）。所有輸出字串取自 2026-12-14 實機驗證；
story 圖的支票樣式為示意。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *

W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/pg19-icu-ext-roc-era-chinese-numerals"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "Rocky Linux 10.3 · PG 19.0 · ICU 74.2 · icu_ext 1.11 · 2026-12-14 實機驗證"

def base(name, tag, tagcol, title, sub, tsize=46):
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

def feat_card(d, x1, y1, x2, y2, c, glyph, label, code_line, out_line, note):
    card(d, x1, y1, x2, y2, accent=c, radius=14)
    icon_dot(d, x1 + 24, y1 + 30, c, glyph)
    T(d, (x1 + 84, y1 + 38), label, F(26, True), c, maxw=x2 - x1 - 108, maxlines=1)
    b = T(d, (x1 + 24, y1 + 100), code_line, FM(17), MUTED, maxw=x2 - x1 - 48, maxlines=2, spacing=6)
    T(d, (x1 + 24, b + 14), out_line, F(30, True), INK, maxw=x2 - x1 - 48, maxlines=2, spacing=8)
    T(d, (x1 + 24, y2 - 56), note, F(19), MUTED, maxw=x2 - x1 - 48, maxlines=1)

# ===== 1. hero =====
img, d = base("hero", "PG extension spotlight · icu_ext 1.11 × icu_rbnf0 0.1", BLUE,
              "把 ICU 請進 PostgreSQL：民國年、和暦、國字大寫金額、筆畫排序",
              "一個 SQL 函式就能輸出臺灣與日本的報表格式——附坑點清單與實機輸出", tsize=44)
cw, gap, y1, y2 = 340, 24, 236, 640
xs = [72 + i * (cw + gap) for i in range(4)]
feat_card(d, xs[0], y1, xs[0] + cw, y2, BLUE, "民", "民國曆報表", "icu_format_date(d, fmt,\n 'zh_TW@calendar=roc')", "民國115年12月14日", "沒有「元年」，要自己補")
feat_card(d, xs[1], y1, xs[1] + cw, y2, RED, "和", "日本年號", "icu_format_date(d, fmt,\n 'ja_JP@calendar=japanese')", "令和元年5月1日", "平成31年4月30日 的隔天")
feat_card(d, xs[2], y1, xs[2] + cw, y2, TEAL, "壹", "國字大寫金額", "icu_rbnf_format(n,\n 'zh_TW', ruleset)", "新臺幣壹拾萬零壹仟圓整", "ICU 原樣：拾萬壹仟")
feat_card(d, xs[3], y1, xs[3] + cw, y2, VIOLET, "筆", "筆畫／注音排序", "ORDER BY n COLLATE\n \"zh-Hant-TW-x-icu\"", "丁 王 吳 李 林 洪 張…", "PG 19 內建，不需要擴充")
# 之下的一條說明
card(d, 72, 676, 1528, 746, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 694), "三個觀念：locale 管語言與地區 ／ calendar 管曆法（roc、japanese、chinese、buddhist）／ numbers 管數字系統（hantfin＝國字大寫）", F(21, True), INK, maxw=1410, maxlines=1)
img.save(f"{OUT}/icu-ext-hero.png"); print("saved hero")

# ===== 2. one date, five calendars =====
img, d = base("cal", "同一天，五種曆法", TEAL, "一個日期，五種寫法：只改 locale 字串，不動資料",
              "date '2026-12-14'，pattern 都是內建的 {full}；locale 後面加 @calendar=… 就換曆法", tsize=44)
cards = [
 (BLUE, "公曆", "zh_TW", "2026年12月14日 星期一"),
 (RED, "民國", "zh_TW@calendar=roc", "民國115年12月14日 星期一"),
 (TEAL, "日本年號", "ja_JP@calendar=japanese", "令和8年12月14日月曜日"),
 (VIOLET, "農曆", "zh_TW@calendar=chinese", "2026丙午年冬月初六 星期一"),
 (BLUE, "佛曆", "zh_TW@calendar=buddhist", "佛曆2569年12月14日星期一"),
]
cw, ch, gap = 464, 220, 32
pos = [(72 + (i % 3) * (cw + gap), 232 + (i // 3) * (ch + 28)) for i in range(5)]
for (c, lab, loc, out), (x, y) in zip(cards, pos):
    card(d, x, y, x + cw, y + ch, accent=c, radius=14)
    T(d, (x + 24, y + 30), lab, F(26, True), c, maxw=cw - 48, maxlines=1)
    code(d, x + 20, y + 76, x + cw - 20, y + 124, loc, c, size=19, pad=16)
    T(d, (x + 24, y + 144), out, F(28, True), INK, maxw=cw - 48, maxlines=2)
x, y = pos[0][0] + 2 * (cw + gap) - 0, pos[0][1]
x, y = 72 + 2 * (cw + gap) - (cw + gap) * 0, 232 + (ch + 28)
card(d, x, y, x + cw, y + ch, accent=INK, fill=SLATE_BG, radius=14)
T(d, (x + 24, y + 30), "再加 numbers=hantfin", F(26, True), INK, maxw=cw - 48, maxlines=1)
code(d, x + 20, y + 76, x + cw - 20, y + 124, "zh_TW@calendar=roc;numbers=hantfin", INK, size=17, pad=16)
T(d, (x + 24, y + 144), "民國壹佰壹拾伍年拾貳月拾肆日", F(25, True), INK, maxw=cw - 48, maxlines=2)
card(d, 72, 744, 1528, 800, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 758), "兩種 locale 寫法等價：zh_TW@calendar=roc;numbers=hantfin ＝ zh-TW-u-ca-roc-nu-hantfin（本次實測回傳 true）", F(21, True), INK, maxw=1410, maxlines=1)
img.save(f"{OUT}/icu-ext-five-calendars.png"); print("saved cal")

# ===== 3. 國字大寫金額 flow =====
img, d = base("twd", "國字大寫金額 · icu_rbnf0", RED, "ICU 先寫，臺灣規則再補兩刀：新臺幣 120,300,405.6 的大寫",
              "整數以「萬」為一組交給 ICU 財務規則集，組內的零 ICU 是對的；組與組之間、以及開頭的「拾」要自己補", tsize=40)
steps = [
 (BLUE, "① 切成四組", "120300405 → 億 / 萬 / 個", "億組  1\n萬組  2030\n個組  0405"),
 (TEAL, "② 每組丟給 ICU", "%spellout-cardinal-financial", "億組  壹\n萬組  貳仟零參拾\n個組  肆佰零伍"),
 (VIOLET, "③ 補臺灣規則", "組間補一個「零」；拾前補「壹」", "壹億貳仟零參拾萬零肆佰零伍"),
 (RED, "④ 加單位與角分", "圓、角、分；沒有角分寫「整」", "新臺幣壹億貳仟零參拾萬零肆佰零伍圓陸角整"),
]
sw, sg, sy = 340, 32, 232
for i, (c, lab, how, out) in enumerate(steps):
    x = 72 + i * (sw + sg)
    card(d, x, sy, x + sw, sy + 280, accent=c, radius=14)
    T(d, (x + 24, sy + 30), lab, F(26, True), c, maxw=sw - 48, maxlines=1)
    T(d, (x + 24, sy + 76), how, F(19), MUTED, maxw=sw - 48, maxlines=2, spacing=6)
    T(d, (x + 24, sy + 140), out, F(26, True), INK, maxw=sw - 48, maxlines=4, spacing=8)
    if i < 3:
        d.polygon([(x + sw + 6, sy + 126), (x + sw + 26, sy + 140), (x + sw + 6, sy + 154)], fill=LIGHT)
T(d, (72, 540), "ICU 原樣 vs 臺灣慣用寫法（icu_rbnf_format 直接輸出 vs 補規則後）", F(24, True), INK, maxw=1456, maxlines=1)
rows = [("10", "拾", "壹拾"), ("101000", "拾萬壹仟", "壹拾萬零壹仟"), ("100010000", "壹億壹萬", "壹億零壹萬"), ("1001000000", "拾億壹佰萬", "壹拾億零壹佰萬")]
cx = [72, 392, 892]
heads = [("數字", MUTED), ("ICU 原樣", RED), ("臺灣慣用（補規則後）", TEAL)]
for (h, c), x in zip(heads, cx):
    T(d, (x + 14, 584), h, F(20, True), c, maxw=450, maxlines=1)
for i, (n, a, b) in enumerate(rows):
    y = 618 + i * 42
    d.rounded_rectangle([72, y, 1528, y + 38], radius=8, fill=CARD if i % 2 == 0 else BG)
    T(d, (cx[0] + 14, y + 4), n, FM(22), INK, maxw=300, maxlines=1)
    T(d, (cx[1] + 14, y + 3), a, F(23), RED, maxw=480, maxlines=1)
    T(d, (cx[2] + 14, y + 3), b, F(23, True), TEAL, maxw=620, maxlines=1)
T(d, (72, 802), "交叉檢查：另寫一個不用 ICU、逐位數掃描的版本，對 1～20,000 與 5,000 筆隨機數（0～1e16），不一致 0 筆", F(19), MUTED, maxw=1456, maxlines=1)
img.save(f"{OUT}/icu-ext-twd-upper-flow.png"); print("saved twd")
# ===== 0. story: cheque + forms =====
img, d = base("story", "一個生活場景 · 示意圖", RED, "資料庫存的是 101000，支票上卻要寫「新臺幣壹拾萬零壹仟圓整」",
              "報表、表單、單據要的寫法和資料庫存的不一樣；icu_ext 讓 PostgreSQL 直接輸出這些在地格式", tsize=40)
# left: database values
card(d, 72, 232, 560, 720, accent=BLUE, radius=14)
T(d, (96, 258), "資料庫裡存的", F(24, True), BLUE, maxw=440, maxlines=1)
db = [("金額", "101000"), ("日期", "2026-12-14"), ("姓名", "陳 林 丁 王 …")]
for i, (k, v) in enumerate(db):
    y = 316 + i * 124
    T(d, (96, y), k, F(19), MUTED, maxw=400, maxlines=1)
    code(d, 96, y + 30, 536, y + 86, v, BLUE, size=26, pad=16)
d.polygon([(572, 462), (572, 492), (604, 477)], fill=LIGHT)
# right top: cheque
card(d, 620, 232, 1528, 470, accent=RED, radius=14)
T(d, (644, 256), "支票", F(24, True), RED, maxw=300, maxlines=1)
T(d, (644, 300), "新臺幣", F(26), INK, maxw=200, maxlines=1)
T(d, (760, 292), "壹拾萬零壹仟圓整", F(40, True), RED, maxw=740, maxlines=1)
d.line([(760, 352), (1300, 352)], fill=RED, width=2)
T(d, (644, 380), "日期：民國壹佰壹拾伍年拾貳月拾肆日", F(22), INK, maxw=840, maxlines=1)
T(d, (644, 424), "金額要寫成不易塗改的大寫字", F(19), MUTED, maxw=840, maxlines=1)
# right bottom: three small cards
sm = [(BLUE, "政府／銀行表單", "民國115年12月14日"), (TEAL, "日本客戶請款單", "令和8年12月14日"), (VIOLET, "姓名清冊", "丁 王 吳 李 林 …")]
sw = 286
for i, (c, lab, out) in enumerate(sm):
    x = 620 + i * (sw + 25)
    card(d, x, 494, x + sw, 720, accent=c, radius=14)
    T(d, (x + 22, 518), lab, F(23, True), c, maxw=sw - 44, maxlines=1)
    T(d, (x + 22, 580), out, F(25, True), INK, maxw=sw - 44, maxlines=2, spacing=8)
    T(d, (x + 22, 676), ["民國年", "日本年號", "依筆畫排序"][i], F(19), MUTED, maxw=sw - 44, maxlines=1)
card(d, 72, 748, 1528, 812, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 764), "icu_ext 把 ICU 的日期格式、數字拼讀與字元轉換，做成 PostgreSQL 的 SQL 函式", F(21, True), INK, maxw=1410, maxlines=1)
img.save(f"{OUT}/icu-ext-story.png"); print("saved story")

print("WARN:", WARN)
