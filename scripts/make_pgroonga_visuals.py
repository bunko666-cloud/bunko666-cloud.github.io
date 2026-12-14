# -*- coding: utf-8 -*-
"""PGroonga 專文 4 張 1600x900 日系白底編輯風圖卡（發行版）。數字取自 2026-12-14 實機執行；story 圖為虛構示意。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/pg19-pgroonga-chinese-full-text-search"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "Rocky Linux 10.3 · PG 19.0 · PGroonga 4.1.1 · Groonga 16.1.8 · 2026-12-14 實機驗證"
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

# story
img, d = base("story", "一個生活場景 · 示意圖", RED, "「找得到」還不夠：最相關的先出來，關鍵字標出來",
              "同一個搜尋框：子字串比對只回答「有沒有」，搜尋引擎還要排序、標示、認得同義詞（新聞皆為虛構）", tsize=42)
card(d, 72, 214, 780, 800, accent=RED, radius=14)
T(d, (96, 240), "LIKE '%台積電%'：有就列出來", F(25, True), RED, maxw=660, maxlines=1)
rows = ["新竹聯發科擴大半導體研發中心…", "台積電擴大先進封裝產能", "高雄鴻海檢討綠能節能方案…", "（臺積電 2 奈米試產：找不到）", "（TSMC expands…：找不到）"]
for i, s in enumerate(rows):
    T(d, (96, 306 + i * 70), s, F(22), MUTED if "找不到" not in s else RED, maxw=660, maxlines=1)
T(d, (96, 690), "順序隨機、沒有標示、臺／TSMC 都漏掉", F(21, True), INK, maxw=660, maxlines=1)
card(d, 820, 214, 1528, 800, accent=TEAL, radius=14)
T(d, (844, 240), "PGroonga：依相關度排名、標出關鍵字", F(25, True), TEAL, maxw=660, maxlines=1)
res = [("1", "台積電擴大先進封裝產能"), ("2", "封裝與測試：半導體後段製程入門"), ("3", "臺積電 2 奈米試產順利（同義詞）"), ("4", "TSMC expands advanced packaging（同義詞）")]
for i, (sc, s) in enumerate(res):
    y = 306 + i * 82
    d.rounded_rectangle([844, y, 904, y + 54], radius=10, fill=TEAL_BG); T(d, (862, y + 10), sc, F(24, True), TEAL, maxw=40, maxlines=1)
    T(d, (924, y + 12), s, F(22, True), INK, maxw=580, maxlines=1)
d.rounded_rectangle([844, 640, 1504, 700], radius=10, fill=SLATE_BG)
T(d, (864, 654), "<span class=\"keyword\">台積電</span>宣布擴大先進封裝…", FM(18, True), VIOLET, maxw=630, maxlines=1)
T(d, (844, 730), "斷詞 · 正規化 · 相關度 · 標示 · 同義詞", F(21, True), INK, maxw=660, maxlines=1)
img.save(f"{OUT}/pgroonga-story.png"); print("story")

# hero: pipeline
img, d = base("hero", "PG extension 專欄 · PGroonga 4.1.1", BLUE, "PGroonga：把一個真正的搜尋引擎放進 PostgreSQL",
              "從 pg_trgm／pg_bigm 的「片段比對」，再往前走四步", tsize=44)
steps = [(BLUE, "1 斷詞", "TokenBigram：中文兩字一組，英文以單字為單位", "臺積電發表 → 臺積 | 積電 | 電發 | 發表"),
         (TEAL, "2 正規化", "NormalizerAuto（NFKC）：全形→半形、大寫→小寫", "ＡＩ伺服器 → ai伺服器"),
         (VIOLET, "3 查詢語法", "&@~：OR、-排除、\"片語\"；同義詞展開", "tsmc → 台積電 OR 臺積電 OR TSMC"),
         (RED, "4 排序與標示", "pgroonga_score、highlight_html、snippet_html", "score 3 → 3 → 2 …")]
cw = 340; gap = 24
for i, (c, a, b, e) in enumerate(steps):
    x = 72 + i * (cw + gap)
    card(d, x, 224, x + cw, 640, accent=c, radius=14)
    T(d, (x + 24, 252), a, F(28, True), c, maxw=cw - 48, maxlines=1)
    T(d, (x + 24, 318), b, F(20), MUTED, maxw=cw - 48, maxlines=4, spacing=8)
    d.rounded_rectangle([x + 20, 500, x + cw - 20, 610], radius=10, fill=BGS[c])
    T(d, (x + 34, 516), e, FM(17, True), c, maxw=cw - 68, maxlines=3, spacing=6)
    if i < 3: arrow(d, x + cw + 2, 430, x + cw + gap - 2, LIGHT)
card(d, 72, 676, 1528, 800, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 698), "PG 19.0 用官方 PGDG 套件 postgresql19-pgdg-pgroonga 直接安裝；CREATE EXTENSION 不需要 preload", F(21, True), INK, maxw=1410, maxlines=1)
T(d, (98, 742), "注意：臺／台、簡繁不會自動對應（要 NormalizerTable 或同義詞）；資料庫是 C 語系也照常斷詞", F(20), MUTED, maxw=1410, maxlines=1)
img.save(f"{OUT}/pgroonga-hero.png"); print("hero")

# compare
img, d = base("compare", "同一份中文資料 · 實測", TEAL, "pg_trgm、pg_bigm、PGroonga：該用哪一個？",
              "子字串結果三者可以一樣；差別在正規化、排序、標示、同義詞，以及資料安全的代價", tsize=44)
rows = [("中文 2 字關鍵字", "索引全掃", "走索引", "走索引"),
        ("全形 ＡＩ ／ 小寫 tsmc", "tsmc 可（不分大小寫）", "tsmc 0 筆（分大小寫）", "都找到（NFKC）"),
        ("OR／排除／片語", "要自己寫", "要自己寫", "&@~ 一行"),
        ("相關度排序", "相似度 <->", "bigm_similarity", "pgroonga_score"),
        ("關鍵字標示、摘要", "沒有", "沒有", "highlight／snippet"),
        ("同義詞（台積電＝TSMC）", "沒有", "沒有", "pgroonga_query_expand"),
        ("C 語系資料庫的中文", "看不見", "正常", "正常"),
        ("索引存放", "PG 頁面＋WAL", "PG 頁面＋WAL", "Groonga 檔（預設不寫 WAL）")]
card(d, 72, 212, 1528, 810, accent=TEAL, radius=14)
xs = [112, 520, 860, 1190]
for x, h, c in zip(xs[1:], ["pg_trgm", "pg_bigm", "PGroonga"], [BLUE, VIOLET, TEAL]):
    T(d, (x, 236), h, F(26, True), c, maxw=320, maxlines=1)
d.line([(96, 280), (1504, 280)], fill=BORDER, width=2)
for i, r in enumerate(rows):
    y = 296 + i * 62
    if i % 2 == 1: d.rectangle([96, y - 6, 1504, y + 50], fill="#F8FAFC")
    T(d, (xs[0], y + 8), r[0], F(20, True), INK, maxw=390, maxlines=1)
    for j in range(1, 4):
        T(d, (xs[j], y + 8), r[j], F(19, j == 3), TEAL if j == 3 else MUTED, maxw=320, maxlines=1)
img.save(f"{OUT}/pgroonga-compare.png"); print("compare")

# wal
img, d = base("wal", "資料安全 · WAL 與複寫實測", RED, "PGroonga 的索引不在 PG 的頁面裡：備援之前先搞懂 WAL",
              "主機 5419 ＋ standby 5420（pg_basebackup -R）實測；PG 19.0、PGroonga 4.1.1", tsize=42)
cases = [(RED, "預設（不寫 PGroonga WAL）", "主機建索引、寫入", "standby 查詢報錯：", "PGrnLookupWithSize: object isn't found"),
         (TEAL, "pgroonga_wal_resource_manager", "兩台 preload＋enable_wal_resource_manager = on", "standby 即時查得到新資料；", "主機 REINDEX 後，壞掉的索引也恢復")]
for i, (c, a, b, e1, e2) in enumerate(cases):
    x = 72 + i * 744
    card(d, x, 216, x + 712, 520, accent=c, radius=14)
    T(d, (x + 24, 242), a, F(26, True), c, maxw=660, maxlines=1)
    T(d, (x + 24, 296), b, F(20), MUTED, maxw=660, maxlines=2, spacing=6)
    T(d, (x + 24, 380), e1, F(22, True), INK, maxw=660, maxlines=1)
    T(d, (x + 24, 424), e2, FM(19, True), c, maxw=660, maxlines=2, spacing=6)
notes = [(VIOLET, "WAL ≠ crash safe", "文件明講：寫 WAL 只為了複寫；當機後索引可能要 REINDEX"),
         (BLUE, "crash safer 仍是 experimental", "pgroonga_crash_safer＋enable_crash_safe，需 preload；本文沒測"),
         (INK, "大小要看檔案", "pg_relation_size(索引) = 0 bytes；資料在 base/<db>/pgrn*（實測 198 MB，含預先配置）")]
for i, (c, a, b) in enumerate(notes):
    x = 72 + i * 496
    card(d, x, 556, x + 464, 800, accent=c, radius=12)
    T(d, (x + 22, 580), a, F(23, True), c, maxw=420, maxlines=1)
    T(d, (x + 22, 628), b, F(19), MUTED, maxw=420, maxlines=4, spacing=6)
img.save(f"{OUT}/pgroonga-wal.png"); print("wal")
print("WARN:", WARN)
