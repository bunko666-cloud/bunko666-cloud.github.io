# -*- coding: utf-8 -*-
"""pg_trgm / pg_bigm 專文 5 張 1600x900 日系白底編輯風圖卡（發行版）。數字取自 2026-12-14 實機執行；story 圖為虛構示意。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *

W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/pg19-pg-trgm-typo-tolerant-search"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "Rocky Linux 10.3 · PG 19.0 · pg_trgm 1.6 · pg_bigm 1.2 · 2026-12-14 實機驗證"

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

def varrow(d, x, y1, y2, col=LIGHT):
    d.line([(x, y1), (x, y2 - 10)], fill=col, width=3)
    d.polygon([(x - 8, y2 - 12), (x + 8, y2 - 12), (x, y2)], fill=col)

def chips(d, x, y, items, col, font, h=44, gap=10, pad=14, fg=None):
    """items: list of strings; returns end x"""
    for s in items:
        w = int(d.textlength(s, font=font)) + pad * 2
        d.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=BGS[col])
        d.text((x + pad, y + h // 2), s, font=font, fill=fg or col, anchor="lm")
        x += w + gap
    return x

# ===== 0. story =====
img, d = base("story", "一個生活場景 · 示意圖", RED, "客人把店名打錯一個字，資料庫要不要認得？",
              "同一張店家表、同一個打錯的字：「=」與 LIKE 找不到，trigram／bigram 找得到（店名皆為虛構情境）", tsize=42)
qs = [("頂泰豐", "想找「鼎泰豐」", BLUE), ("Rocky Linx", "想找「Rocky Linux」", TEAL), ("postgre", "想找「PostgreSQL 實戰」", VIOLET)]
cw = 464; gap = 32
for i, (q, hint, c) in enumerate(qs):
    x = 72 + i * (cw + gap)
    card(d, x, 216, x + cw, 520, accent=c, radius=14)
    T(d, (x + 24, 244), "客人輸入", F(19), MUTED, maxw=cw - 48, maxlines=1)
    d.rounded_rectangle([x + 24, 280, x + cw - 24, 344], radius=12, fill=BGS[c])
    T(d, (x + 44, 292), q, F(32, True), c, maxw=cw - 88, maxlines=1)
    T(d, (x + 24, 366), hint, F(20), MUTED, maxw=cw - 48, maxlines=1)
    d.line([(x + 24, 410), (x + cw - 24, 410)], fill=BORDER, width=2)
    T(d, (x + 24, 426), "name = '…'　→　0 筆", FM(20, True), RED, maxw=cw - 48, maxlines=1)
    T(d, (x + 24, 464), "name LIKE '…%'　→　0 筆", FM(20, True), RED, maxw=cw - 48, maxlines=1)
card(d, 72, 560, 1528, 800, accent=TEAL, radius=14)
T(d, (98, 586), "幫客人「猜」的做法：把字串切成小片段，比對重疊的比例", F(27, True), INK, maxw=1400, maxlines=1)
T(d, (98, 640), "英文錯字：pg_trgm（切成 3 個字一組）　·　中文店名：pg_bigm（切成 2 個字一組）", F(23), MUTED, maxw=1400, maxlines=1)
T(d, (98, 690), "這篇用 PG 19 實機驗證：兩個模組各自擅長什麼、在中文上哪裡會踩坑、索引怎麼選。", F(21), MUTED, maxw=1400, maxlines=1)
T(d, (98, 736), "重點發現：中文能不能用 pg_trgm，取決於資料庫的 LC_CTYPE；pg_bigm 不受影響。", F(21, True), TEAL, maxw=1400, maxlines=1)
img.save(f"{OUT}/pgtrgm-story.png"); print("saved story")

# ===== 1. hero: pg_trgm vs pg_bigm =====
img, d = base("hero", "PG extension 專欄 · pg_trgm 1.6 vs pg_bigm 1.2", BLUE, "pg_trgm 與 pg_bigm：同一個點子，兩種切法",
              "把字串切成片段再比對。切 3 個字或 2 個字，決定了它擅長英文還是中文", tsize=44)
rows = [("切法", "3 個字一組（trigram）", "2 個字一組（bigram）"),
        ("索引", "GIN 或 GiST", "只有 GIN"),
        ("支援的運算子", "LIKE · ILIKE · ~ · ~* · = · % · <->", "LIKE · =%（ILIKE、~ 走不了索引）"),
        ("大小寫", "不分大小寫", "區分大小寫"),
        ("中文（C 語系資料庫）", "切不出片段，% 永遠 0 筆", "照常運作，與 LC_CTYPE 無關"),
        ("1–2 個字的關鍵字", "LIKE '%台積%'：索引全掃", "LIKE '%台積%'：正常用索引"),
        ("最近鄰排序（KNN）", "GiST：ORDER BY <-> 走索引", "沒有"),
        ("索引大小（3 萬筆）", "GIN 2312 kB", "GIN 968 kB")]
x0, c1, c2, c3 = 72, 72, 400, 980
card(d, 72, 212, 1528, 810, accent=BLUE, radius=14)
T(d, (400, 236), "pg_trgm", F(26, True), BLUE, maxw=500, maxlines=1)
T(d, (980, 236), "pg_bigm", F(26, True), TEAL, maxw=500, maxlines=1)
d.line([(96, 280), (1504, 280)], fill=BORDER, width=2)
rh = 64
for i, (a, b, c) in enumerate(rows):
    y = 296 + i * rh
    if i % 2 == 1: d.rectangle([96, y - 6, 1504, y + rh - 12], fill="#F8FAFC")
    T(d, (112, y + 8), a, F(21, True), INK, maxw=270, maxlines=1)
    T(d, (400, y + 8), b, F(20), MUTED, maxw=560, maxlines=1)
    T(d, (980, y + 8), c, F(20), MUTED, maxw=520, maxlines=1)
img.save(f"{OUT}/pgtrgm-hero.png"); print("saved hero")

# ===== 2. 怎麼切 + 相似度 =====
img, d = base("split", "怎麼切、怎麼算分 · 實測 show_trgm() / show_bigm()", VIOLET, "鼎泰豐打成頂泰豐：兩種切法，算出來的分數不一樣",
              "相似度 ＝ 共有片段數 ÷ 總片段數；pg_trgm 的分母是聯集，pg_bigm 的分母是較大那一邊", tsize=42)
def half(x, w, c, name, a, b, ga, gb, share, score, note):
    card(d, x, 214, x + w, 800, accent=c, radius=14)
    T(d, (x + 24, 240), name, F(28, True), c, maxw=w - 48, maxlines=1)
    T(d, (x + 24, 296), "鼎泰豐", F(22, True), INK, maxw=200, maxlines=1)
    chips(d, x + 24, 332, ga, c, FM(21, True), h=46)
    T(d, (x + 24, 404), "頂泰豐（客人打錯）", F(22, True), INK, maxw=400, maxlines=1)
    chips(d, x + 24, 440, gb, c, FM(21, True), h=46)
    d.line([(x + 24, 516), (x + w - 24, 516)], fill=BORDER, width=2)
    T(d, (x + 24, 538), "共有的片段：" + share, F(22, True), INK, maxw=w - 48, maxlines=1)
    T(d, (x + 24, 590), score, F(56, True), c, maxw=w - 48, maxlines=1)
    T(d, (x + 24, 676), note, F(20), MUTED, maxw=w - 48, maxlines=3, spacing=6)
half(72, 704, BLUE, "pg_trgm（3 個字一組，頭補 2 個、尾補 1 個空白）", "", "", ["__鼎", "_鼎泰", "鼎泰豐", "泰豐 "], ["__頂", "_頂泰", "頂泰豐", "泰豐 "], "泰豐_（1 個；_ 代表補的空白）", "1 ÷ 7 ＝ 0.143",
     "低於預設門檻 0.3，% 找不到；實測把門檻降到 0.15 還是 0 筆，降到 0.14 才冒出鼎泰豐。")
half(824, 704, TEAL, "pg_bigm（2 個字一組，頭尾補空白）", "", "", ["_鼎", "鼎泰", "泰豐", "豐_"], ["_頂", "頂泰", "泰豐", "豐_"], "泰豐、豐_（2 個；_ 代表補的空白）", "2 ÷ 4 ＝ 0.500",
     "超過預設門檻 0.3，=% 直接找到。同一組字串：片段越短，錯一個字損失的比例越小。")
img.save(f"{OUT}/pgtrgm-split.png"); print("saved split")

# ===== 3. locale =====
img, d = base("locale", "中文的關鍵陷阱 · 資料庫的 LC_CTYPE", RED, "同樣是 UTF-8 資料庫：LC_CTYPE 是 C，pg_trgm 就看不見中文",
              "實測 show_trgm('鼎泰豐') 與 show_bigm('鼎泰豐')；資料庫編碼都是 UTF8，只有 ctype 不同", tsize=40)
card(d, 72, 214, 780, 560, accent=TEAL, radius=14)
T(d, (96, 240), "LC_CTYPE ＝ zh_TW.UTF-8（也包含 C.utf8、en_US.utf8、ICU）", F(21, True), TEAL, maxw=660, maxlines=1)
T(d, (96, 296), "show_trgm('鼎泰豐')", FM(20, True), INK, maxw=660, maxlines=1)
T(d, (96, 332), "4 個（顯示成雜湊值 0x9c6cad…）", F(20), MUTED, maxw=660, maxlines=1)
T(d, (96, 392), "similarity('鼎泰豐','鼎泰豐 信義店')", FM(18, True), INK, maxw=660, maxlines=1)
T(d, (96, 428), "0.500", F(34, True), TEAL, maxw=660, maxlines=1)
T(d, (96, 496), "漢字被當成「字母數字」，照常切 trigram", F(20), MUTED, maxw=660, maxlines=1)
card(d, 820, 214, 1528, 560, accent=RED, radius=14)
T(d, (844, 240), "LC_CTYPE ＝ C（libc 或 builtin C）", F(21, True), RED, maxw=660, maxlines=1)
T(d, (844, 296), "show_trgm('鼎泰豐')", FM(20, True), INK, maxw=660, maxlines=1)
T(d, (844, 332), "{}　（空陣列，0 個）", F(20), MUTED, maxw=660, maxlines=1)
T(d, (844, 392), "similarity('鼎泰豐','鼎泰豐')", FM(18, True), INK, maxw=660, maxlines=1)
T(d, (844, 428), "0.000", F(34, True), RED, maxw=660, maxlines=1)
T(d, (844, 496), "連完全相同的字串也是 0；LIKE 仍然正確，只是索引幫不上忙", F(20), MUTED, maxw=660, maxlines=1)
card(d, 72, 596, 1528, 800, accent=TEAL, radius=14)
T(d, (96, 620), "pg_bigm 不看 LC_CTYPE", F(26, True), TEAL, maxw=1400, maxlines=1)
T(d, (96, 672), "同樣在 C 語系：show_bigm('鼎泰豐') ＝ 4 個片段；name =% '頂泰豐' 找到鼎泰豐；LIKE '%台積%' 走索引。", F(22), INK, maxw=1400, maxlines=1)
T(d, (96, 722), "所以先查 SELECT datctype FROM pg_database WHERE datname = current_database();", FM(19, True), MUTED, maxw=1400, maxlines=1)
T(d, (96, 758), "若是 C，要用 pg_trgm 處理中文就得換資料庫；要不要換，由你的系統決定。", F(20), MUTED, maxw=1400, maxlines=1)
img.save(f"{OUT}/pgtrgm-locale.png"); print("saved locale")

# ===== 4. index choice =====
img, d = base("index", "索引怎麼選 · 實測 EXPLAIN", TEAL, "你的查詢長什麼樣，決定該用誰、建什麼索引",
              "從左到右：先看資料是中文還是英文，再看你要的是「包含」、「像」還是「最近的幾筆」", tsize=44)
def box(x, y, w, h, c, a, b=None):
    card(d, x, y, x + w, y + h, accent=c, radius=12)
    T(d, (x + 20, y + 18), a, F(22, True), c, maxw=w - 40, maxlines=2, spacing=4)
    if b: T(d, (x + 20, y + 78), b, F(18), MUTED, maxw=w - 40, maxlines=3, spacing=5)
box(72, 230, 300, 150, BLUE, "資料以英文、拉丁字為主？", "ILIKE、~ 正規表示式、不分大小寫")
box(72, 430, 300, 150, TEAL, "資料以中文為主，或含 1–2 字關鍵字？", "LIKE '%台積%'、與 LC_CTYPE 無關")
box(72, 630, 300, 150, VIOLET, "兩種都要？", "同一欄可以各建一個索引，由規劃器選")
arrow(d, 380, 305, 450, BLUE); arrow(d, 380, 505, 450, TEAL)
box(460, 230, 520, 150, BLUE, "pg_trgm ＋ GIN（gin_trgm_ops）", "LIKE／ILIKE／~／% 都走索引；索引 2312 kB（3 萬筆）")
box(460, 430, 520, 150, TEAL, "pg_bigm ＋ GIN（gin_bigm_ops）", "LIKE '%台積%'、'%積%' 都走索引；索引 968 kB；ILIKE／~ 走不了")
box(460, 630, 520, 150, VIOLET, "pg_trgm 與 pg_bigm 並存", "實測可同欄各建一個；pg_bigm 1.1 起可與 pg_trgm 共存")
arrow(d, 986, 305, 1050, BLUE)
box(1060, 230, 468, 150, RED, "要「最像的前 5 筆」？", "ORDER BY name <-> '…' LIMIT 5")
d.rounded_rectangle([1060, 400, 1528, 580], radius=12, fill=BLUE_BG)
T(d, (1084, 418), "pg_trgm ＋ GiST（gist_trgm_ops）", F(22, True), BLUE, maxw=420, maxlines=2, spacing=4)
T(d, (1084, 494), "KNN 走 Index Scan ＋ Order By；GIN 與 pg_bigm 做不到，會變成 Seq Scan ＋ Sort", F(17), MUTED, maxw=420, maxlines=3, spacing=5)
d.rounded_rectangle([1060, 630, 1528, 780], radius=12, fill=SLATE_BG)
T(d, (1084, 650), "注意", F(22, True), INK, maxw=420, maxlines=1)
T(d, (1084, 694), "關鍵字少於 3 字（pg_trgm）時 GIN 沒有片段可查：規劃器通常選 Seq Scan；硬走索引就是整個索引掃一遍。", F(17), MUTED, maxw=420, maxlines=3, spacing=5)
img.save(f"{OUT}/pgtrgm-index-choice.png"); print("saved index")
print("WARN:", WARN)

