# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #1：交易內先 DELETE 再 INSERT 同一個鍵。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt01-pg19-delete-insert-unique-violation"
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
def arrow(d, x1, y, x2, col=LIGHT):
    d.line([(x1, y), (x2 - 10, y)], fill=col, width=3)
    d.polygon([(x2 - 12, y - 8), (x2 - 12, y + 8), (x2, y)], fill=col)

# 1 hero: 同一個交易看自己 vs 別人看你
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 1 篇", BLUE, "先 DELETE 再 INSERT，為什麼說「資料重複」？",
              "原貼的疑問：我不是已經全部刪掉了嗎？——同一個交易裡，你自己看得到自己的 DELETE", tsize=42)
card(d, 72, 214, 780, 790, accent=BLUE, radius=14)
T(d, (96, 240), "你自己（同一個交易）", F(27, True), BLUE, maxw=660, maxlines=1)
rows = [("BEGIN", "", INK), ("DELETE FROM b", "→ 看到 0 列", BLUE), ("INSERT ... SELECT ...", "→ 成功 4 列", BLUE), ("COMMIT", "", INK)]
for i, (a, b, c) in enumerate(rows):
    y = 304 + i * 76
    d.rounded_rectangle([96, y, 740, y + 56], radius=10, fill=BLUE_BG if b else SLATE_BG)
    T(d, (116, y + 12), a, FM(21, True), INK, maxw=380, maxlines=1)
    T(d, (500, y + 12), b, F(21, True), c, maxw=230, maxlines=1)
T(d, (96, 640), "舊的那幾列還在頁面裡，只是被標上「我刪的」", F(21), MUTED, maxw=650, maxlines=2, spacing=6)
T(d, (96, 706), "對我自己是看不見的，所以不算重複", F(22, True), INK, maxw=650, maxlines=1)
card(d, 820, 214, 1528, 790, accent=RED, radius=14)
T(d, (844, 240), "別的連線（還沒 commit 之前）", F(27, True), RED, maxw=660, maxlines=1)
rows = [("SELECT", "→ 還看得到舊資料 3 列", MUTED), ("INSERT 同一個鍵", "→ 卡住，等你", RED), ("你 COMMIT", "→ 才放行（可能 23505）", RED), ("你 ROLLBACK", "→ 舊列還在，23505", RED)]
for i, (a, b, c) in enumerate(rows):
    y = 304 + i * 76
    d.rounded_rectangle([844, y, 1504, y + 56], radius=10, fill=RED_BG if i else SLATE_BG)
    T(d, (864, y + 12), a, FM(20, True), INK, maxw=300, maxlines=1)
    T(d, (1130, y + 12), b, F(19, True), c, maxw=370, maxlines=1)
T(d, (844, 640), "「DELETE 還沒 commit」這句話，對『別人』才成立", F(22, True), INK, maxw=660, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt01-hero.png"); print("hero")

# 2 heap view
img, d = base("heap", "資料庫實際看到的 · 堆積頁面", TEAL, "同一個交易內：DELETE 之後 INSERT，頁面裡有什麼？",
              "xmin = 誰寫入的交易 ID、xmax = 誰刪除的交易 ID；我的交易 ID 是 7013（實測）", tsize=40)
panels = [("1 刪除前", [("(0,1)", "7012", "0"), ("(0,2)", "7012", "0"), ("(0,3)", "7012", "0")], BLUE),
          ("2 DELETE 之後", [("(0,1)", "7012", "7013"), ("(0,2)", "7012", "7013"), ("(0,3)", "7012", "7013")], VIOLET),
          ("3 重新 INSERT 之後", [("(0,1)", "7012", "7013"), ("(0,2)", "7012", "7013"), ("(0,3)", "7012", "7013"), ("(0,4)", "7013", "0"), ("(0,5)", "7013", "0")], TEAL)]
cw = 460; gap = 38
for i, (t, rows, c) in enumerate(panels):
    x = 72 + i * (cw + gap)
    card(d, x, 214, x + cw, 640, accent=c, radius=14)
    T(d, (x + 24, 238), t, F(26, True), c, maxw=cw - 48, maxlines=1)
    for j, (h, a, b) in enumerate([("位置", "xmin", "xmax")] + rows):
        y = 296 + j * 52
        f = F(18, True) if j == 0 else FM(20, True)
        col = MUTED if j == 0 else INK
        new = (j > 0 and a == "7013")
        if new: d.rounded_rectangle([x + 16, y - 6, x + cw - 16, y + 38], radius=8, fill=TEAL_BG)
        elif j > 0 and b == "7013": d.rounded_rectangle([x + 16, y - 6, x + cw - 16, y + 38], radius=8, fill=VIOLET_BG)
        T(d, (x + 36, y), h, f, col, maxw=120, maxlines=1); T(d, (x + 170, y), a, f, col, maxw=110, maxlines=1); T(d, (x + 300, y), b, f, col, maxw=110, maxlines=1)
card(d, 72, 668, 1528, 790, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 696), "xmax = 7013 的舊列：被「我」刪除，對我不可見，唯一性檢查直接略過。我看到的是 (0,4)(0,5) 兩個新列", F(20, True), INK, maxw=1410, maxlines=1)
T(d, (98, 738), "索引裡同一個鍵暫時有新舊兩筆；commit 之後別人只看得到新的，舊的等 VACUUM 回收", F(19), MUTED, maxw=1410, maxlines=1)
img.save(f"{OUT}/ptt01-heap.png"); print("heap")

# 3 causes
img, d = base("causes", "真正會失敗的原因 · 實測", RED, "原貼的寫法在 PG 19 上會失敗，通常是這五件事之一",
              "每一個都是「先 DELETE 之後 NOT EXISTS 擋不住了」——不先刪就被擋掉，藏起來了", tsize=40)
items = [(BLUE, "1 來源本身有重複鍵", "a_stage 有兩筆 A0000002", "23505 b_pkey\nKey (id)=(A0000002) already exists"),
         (TEAL, "2 還有第二個唯一限制", "兩個不同 ID 卻同一個 email", "23505 b2_c1_key\nKey (c1)=(dup@example)"),
         (VIOLET, "3 比對規則不同", "B 不分大小寫、A 分大小寫", "23505 b_ci_pkey\nab000001 與 AB000001"),
         (RED, "4 觸發程序寫了別張表", "記錄表也有唯一鍵", "23505 b3_log_pkey\nCONTEXT: PL/pgSQL b3_log_ins()"),
         (INK, "5 DEFERRABLE 延後檢查", "INSERT 成功，COMMIT 才失敗", "23505 b4_pkey (at COMMIT)\n整筆交易 rollback")]
cw = 280; gap = 14
for i, (c, a, b, e) in enumerate(items):
    x = 72 + i * (cw + gap)
    cc = c if c != INK else BLUE
    card(d, x, 214, x + cw, 740, accent=cc, radius=14)
    T(d, (x + 18, 238), a, F(22, True), cc, maxw=cw - 36, maxlines=2, spacing=6)
    T(d, (x + 18, 340), b, F(19), MUTED, maxw=cw - 36, maxlines=3, spacing=6)
    d.rounded_rectangle([x + 14, 470, x + cw - 14, 700], radius=10, fill=BGS[c])
    T(d, (x + 26, 486), e, FM(16, True), cc, maxw=cw - 52, maxlines=7, spacing=8)
T(d, (72, 766), "共同點：錯誤訊息裡的「限制名稱」才是線索——它指出到底是哪一個唯一鍵、哪一張表", F(22, True), INK, maxw=1456, maxlines=1)
img.save(f"{OUT}/ptt01-causes.png"); print("causes")

# 4 concurrency timeline
img, d = base("timeline", "兩個連線 · READ COMMITTED · 實測時間線", VIOLET, "兩個人同時做「先刪再插」：第二個人在 INSERT 才失敗",
              "同一個鍵 A0000002；時間由上往下（S1、S2 各自一個交易）", tsize=42)
card(d, 72, 214, 1528, 800, accent=VIOLET, radius=14)
lx = [440, 1060]
T(d, (lx[0] - 60, 238), "S1", F(30, True), BLUE, maxw=200, maxlines=1); T(d, (lx[1] - 60, 238), "S2", F(30, True), RED, maxw=200, maxlines=1)
for x, c in zip(lx, [BLUE, RED]): d.line([(x, 290), (x, 780)], fill=c, width=4)
ev = [(0, 310, "BEGIN；DELETE 鍵 → DELETE 1", BLUE), (0, 372, "INSERT 同一個鍵 → INSERT 0 1（未 commit）", BLUE),
      (1, 440, "BEGIN；DELETE 同一個鍵 → 卡住（等 S1）", RED),
      (0, 520, "COMMIT", BLUE),
      (1, 580, "（放行）DELETE 0 ——那一列已被 S1 換掉", RED),
      (1, 650, "INSERT 同一個鍵", RED),
      (1, 712, "ERROR 23505 duplicate key ... b_pkey", RED)]
for side, y, t, c in ev:
    x = lx[side]
    d.ellipse([x - 9, y + 8, x + 9, y + 26], fill=c)
    if side == 0:
        d.rounded_rectangle([x - 340, y, x - 24, y + 48], radius=10, fill=BGS[c]); T(d, (x - 326, y + 11), t, F(17, True), c, maxw=290, maxlines=2, spacing=2)
    else:
        d.rounded_rectangle([x + 24, y, x + 400, y + 48], radius=10, fill=BGS[c]); T(d, (x + 36, y + 11), t, F(17, True), c, maxw=352, maxlines=2, spacing=2)
d.rounded_rectangle([590, 520, 760, 566], radius=10, fill=VIOLET_BG); T(d, (606, 531), "← S2 這時才放行", F(18, True), VIOLET, maxw=110, maxlines=1)
d.rounded_rectangle([500, 640, 1000, 770], radius=12, fill=SLATE_BG)
T(d, (524, 654), "最後留下的是 S1 的版本；S2 的 INSERT 失敗、交易要 rollback", F(19, True), INK, maxw=460, maxlines=2, spacing=6)
T(d, (524, 724), "若 S2 用原貼的 NOT EXISTS 寫法：不報錯，但寫入悄悄被丟掉", F(18), MUTED, maxw=460, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt01-timeline.png"); print("timeline")
