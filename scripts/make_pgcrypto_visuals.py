# -*- coding: utf-8 -*-
"""pgcrypto 專文 5 張 1600x900 日系白底編輯風圖卡（發行版）。數字與輸出取自 2026-12-14 實機執行；
story 圖的姓名、號碼均為虛構示意。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *

W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/pg19-pgcrypto-protect-national-id"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}
FOOT = "Rocky Linux 10.3 · PG 19.0 · pgcrypto 1.4 · 2026-12-14 實機驗證"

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

def arrow(d, x1, y, x2, col=LIGHT):
    d.line([(x1, y), (x2 - 10, y)], fill=col, width=3)
    d.polygon([(x2 - 12, y - 8), (x2 - 12, y + 8), (x2, y)], fill=col)

def varrow(d, x, y1, y2, col=LIGHT):
    d.line([(x, y1), (x, y2 - 10)], fill=col, width=3)
    d.polygon([(x - 8, y2 - 12), (x + 8, y2 - 12), (x, y2)], fill=col)

# ===== 0. story: 外洩的兩種結果 =====
img, d = base("story", "一個生活場景 · 示意圖", RED, "客戶資料外洩的那一天：拿到的是名單，還是一堆亂碼",
              "同一張客戶表被人整份帶走；差別只在欄位有沒有先鎖起來（姓名與號碼皆為虛構）", tsize=42)
def table(x, y, w, c, head, rows, mono_cols, hdr):
    card(d, x, y, x + w, y + 390, accent=c, radius=14)
    T(d, (x + 24, y + 28), head, F(26, True), c, maxw=w - 48, maxlines=1)
    cols = hdr
    cx = x + 24
    for (label, cw) in cols:
        T(d, (cx, y + 78), label, F(18), MUTED, maxw=cw, maxlines=1)
        cx += cw
    d.line([(x + 24, y + 108), (x + w - 24, y + 108)], fill=BORDER, width=2)
    for i, r in enumerate(rows):
        cx = x + 24
        for j, ((label, cw), v) in enumerate(zip(cols, r)):
            T(d, (cx, y + 128 + i * 56), v, FM(20, True) if j in mono_cols else F(21), INK if c == BLUE else INK, maxw=cw - 8, maxlines=1)
            cx += cw
T(d, (72, 214), "沒有加密：整份名單直接可讀", F(24, True), RED, maxw=700, maxlines=1)
table(72, 252, 700, RED, "customers（外洩檔）", [
    ("林小春", "A212345679", "0900-000-001"), ("陳大同", "B123456780", "0900-000-002"),
    ("王小明", "F134567896", "0900-000-003"), ("張美玲", "H245678902", "0900-000-004"),
    ("李阿福", "K156789014", "0900-000-005")], {1, 2},
    [("姓名", 150), ("身分證字號", 280), ("電話", 240)])
T(d, (828, 214), "pgcrypto 加密後：同一份檔案只剩亂碼", F(24, True), TEAL, maxw=700, maxlines=1)
table(828, 252, 700, TEAL, "customers（外洩檔）", [
    ("林小春", "\\xc30d04090302…", "\\xc30d04090302…"), ("陳大同", "\\xc30d04090302…", "\\xc30d04090302…"),
    ("王小明", "\\xc30d04090302…", "\\xc30d04090302…"), ("張美玲", "\\xc30d04090302…", "\\xc30d04090302…"),
    ("李阿福", "\\xc30d04090302…", "\\xc30d04090302…")], {1, 2},
    [("姓名", 150), ("身分證字號（密文）", 290), ("電話（密文）", 240)])
card(d, 72, 668, 1528, 790, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 690), "加密不是把名單變不見，而是讓「拿到名單」不等於「拿到身分證字號」。", F(24, True), INK, maxw=1410, maxlines=1)
T(d, (98, 734), "鑰匙放哪裡，才是真正的功課——本文後半有四層做法。", F(21), MUTED, maxw=1410, maxlines=1)
img.save(f"{OUT}/pgcrypto-story.png"); print("saved story")

# ===== 1. hero: 四種工具 =====
img, d = base("hero", "PG extension 專欄 · pgcrypto 1.4", BLUE, "pgcrypto：該用雜湊、加密、還是密碼雜湊？",
              "四種工具看起來都叫「加密」，用途完全不同：用錯了，資料一樣會被還原", tsize=44)
cw, gap, y1, y2 = 340, 24, 224, 690
xs = [72 + i * (cw + gap) for i in range(4)]
def tool(x, c, glyph, label, fn, what, ex, exl, warn):
    card(d, x, y1, x + cw, y2, accent=c, radius=14)
    icon_dot(d, x + 24, y1 + 30, c, glyph)
    T(d, (x + 84, y1 + 38), label, F(26, True), c, maxw=cw - 108, maxlines=1)
    T(d, (x + 24, y1 + 100), fn, FM(18, True), INK, maxw=cw - 48, maxlines=2, spacing=4)
    T(d, (x + 24, y1 + 168), what, F(19), MUTED, maxw=cw - 48, maxlines=4, spacing=6)
    d.rounded_rectangle([x + 24, y1 + 290, x + cw - 24, y1 + 350], radius=10, fill=BGS[c])
    T(d, (x + 36, y1 + 296), ex, FM(17, True), c, maxw=cw - 72, maxlines=1)
    T(d, (x + 36, y1 + 324), exl, F(15), MUTED, maxw=cw - 72, maxlines=1)
    T(d, (x + 24, y1 + 372), warn, F(18, True), c, maxw=cw - 48, maxlines=3, spacing=6)
tool(xs[0], BLUE, "指", "雜湊 digest", "digest(x, 'sha256')", "一次把資料壓成固定長度的指紋，不能還原。但 ID 空間小，會被窮舉。", "51ff20a57253…", "A123456789 的 SHA-256", "身分證字號空間僅約 5 億，單純雜湊擋不住")
tool(xs[1], VIOLET, "鑰", "HMAC / 盲索引", "hmac(x, key, 'sha256')", "有金鑰的指紋。沒有金鑰就無法窮舉；同值同結果，可拿來建索引做等值查詢。", "a1808ed3d9ab…", "兩筆重複註冊的索引值相同", "只能查「等於」；同值會被看出是同一個")
tool(xs[2], TEAL, "鎖", "加密 pgp_*", "pgp_sym_encrypt(x, key)", "有鑰匙才能還原；每次加密結果都不同，所以不能直接 WHERE。", "\\xc30d04070302…", "10 字元 → 76 bytes", "鑰匙放哪裡，決定它有沒有用")
tool(xs[3], RED, "碼", "密碼雜湊 crypt", "crypt(pw, gen_salt('bf', 10))", "故意算得慢、自帶隨機鹽，只拿來「驗證」密碼，不拿來還原。", "$2a$10$QoLRPM9r…", "bf：輸出固定 60 字元", "只能存使用者密碼，不是拿來存身分證")
card(d, 72, 716, 1528, 790, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (98, 736), "PG 19.0 contrib 的 pgcrypto 1.4：共 37 個函式；密碼雜湊已含 sha256crypt、sha512crypt；fips_mode() 回傳 f", F(21, True), INK, maxw=1410, maxlines=1)
img.save(f"{OUT}/pgcrypto-hero.png"); print("saved hero")

# ===== 2. 盲索引 =====
img, d = base("blind", "加密欄位怎麼查 · 盲索引", VIOLET, "密文每次都不同，那怎麼用身分證字號查客戶？",
              "多存一欄「用金鑰算出來的指紋」，查詢時用同一把金鑰算一次再比對", tsize=44)
card(d, 72, 216, 790, 590, accent=BLUE, radius=14)
T(d, (96, 244), "寫入：同一個號碼存兩份", F(25, True), BLUE, maxw=660, maxlines=1)
d.rounded_rectangle([96, 306, 330, 366], radius=12, fill=BLUE_BG); T(d, (112, 322), "F134567896", FM(24, True), BLUE, maxw=200, maxlines=1)
arrow(d, 336, 336, 400, BLUE)
d.rounded_rectangle([404, 296, 760, 346], radius=10, fill=TEAL_BG); T(d, (420, 308), "pgp_sym_encrypt → nid_enc", FM(17, True), TEAL, maxw=330, maxlines=1)
d.rounded_rectangle([404, 360, 760, 410], radius=10, fill=VIOLET_BG); T(d, (420, 372), "hmac(…, 索引金鑰) → nid_idx", FM(17, True), VIOLET, maxw=330, maxlines=1)
T(d, (96, 440), "nid_enc：每次不同，只用來還原", F(19), MUTED, maxw=660, maxlines=1)
T(d, (96, 476), "nid_idx：同值同結果，建 B-tree 索引", F(19), MUTED, maxw=660, maxlines=1)
T(d, (96, 520), "實測：5,006 筆 → 5,006 種密文、5,005 種索引值", F(19, True), INK, maxw=660, maxlines=1)
card(d, 810, 216, 1528, 590, accent=TEAL, radius=14)
T(d, (834, 244), "查詢：算一次指紋，走索引", F(25, True), TEAL, maxw=660, maxlines=1)
d.rounded_rectangle([834, 306, 1068, 366], radius=12, fill=TEAL_BG); T(d, (850, 322), "客人說的號碼", F(22, True), TEAL, maxw=200, maxlines=1)
arrow(d, 1074, 336, 1138, TEAL)
d.rounded_rectangle([1142, 306, 1504, 366], radius=12, fill=VIOLET_BG); T(d, (1158, 324), "hmac(號碼, 索引金鑰)", FM(18, True), VIOLET, maxw=330, maxlines=1)
varrow(d, 1322, 372, 420, VIOLET)
d.rounded_rectangle([1142, 424, 1504, 484], radius=12, fill=BLUE_BG); T(d, (1158, 432), "WHERE nid_idx = …", FM(18, True), BLUE, maxw=330, maxlines=1)
T(d, (1158, 458), "Bitmap Index Scan（實測）", F(16), MUTED, maxw=330, maxlines=1)
T(d, (834, 520), "改成解密後比對：Seq Scan，每一列都要解密", F(19), MUTED, maxw=660, maxlines=1)
cw, gap = 464, 32
items = [(RED, "只能查「等於」", "不能 LIKE、不能範圍、不能排序"), (RED, "等值會洩漏", "重複註冊的兩列，索引值一模一樣（實測 #3、#6）"), (VIOLET, "金鑰要分開", "索引金鑰與資料金鑰各一把；外洩＝可被窮舉")]
for i, (c, a, b) in enumerate(items):
    x = 72 + i * (cw + gap)
    card(d, x, 620, x + cw, 800, accent=c, radius=12)
    T(d, (x + 22, 646), a, F(23, True), c, maxw=cw - 44, maxlines=1)
    T(d, (x + 22, 692), b, F(19), MUTED, maxw=cw - 44, maxlines=3, spacing=6)
img.save(f"{OUT}/pgcrypto-blind-index.png"); print("saved blind")

# ===== 3. 公鑰 =====
img, d = base("pubkey", "公鑰加密 · pgp_pub_encrypt", TEAL, "前台只能「鎖」，後台才有「開」的鑰匙",
              "前台只放公鑰：就算前台被入侵，攻擊者也解不開自己存進去的資料", tsize=44)
cols = [(BLUE, "前台／網站", "只有公鑰", "pgp_pub_encrypt(資料, 公鑰)", "能加密、不能解密"),
        (TEAL, "資料庫", "只有密文", "bytea：460 bytes／筆", "同一明文兩次，密文不同"),
        (VIOLET, "後台", "私鑰＋密碼", "pgp_pub_decrypt(密文, 私鑰, 密碼)", "唯一能解開的地方")]
cw = 440; gx = [72, 580, 1088]
for (c, a, b, fn, note), x in zip(cols, gx):
    card(d, x, 224, x + cw, 520, accent=c, radius=14)
    T(d, (x + 24, 252), a, F(28, True), c, maxw=cw - 48, maxlines=1)
    d.rounded_rectangle([x + 24, 306, x + cw - 24, 362], radius=12, fill=BGS[c]); T(d, (x + 44, 320), b, F(24, True), c, maxw=cw - 88, maxlines=1)
    T(d, (x + 24, 392), fn, FM(17, True), INK, maxw=cw - 48, maxlines=2, spacing=6)
    T(d, (x + 24, 462), note, F(20), MUTED, maxw=cw - 48, maxlines=1)
arrow(d, 516, 372, 576, LIGHT); arrow(d, 1024, 372, 1084, LIGHT)
T(d, (72, 548), "實測的邊界", F(24, True), INK, maxw=800, maxlines=1)
errs = [(RED, "用公鑰去解密", "Cannot decrypt with public key"), (RED, "用私鑰去加密", "Refusing to encrypt with secret key"),
        (RED, "私鑰沒給密碼 / 給錯密碼", "Need password for secret key / Wrong key or corrupt data"), (VIOLET, "gpg 2.4 預設 AEAD 封包", "pgcrypto 讀不了，先用 setpref 移除 AEAD 偏好")]
ew = 350; eg = 18
for i, (c, a, b) in enumerate(errs):
    x = 72 + i * (ew + eg)
    card(d, x, 590, x + ew, 800, accent=c, radius=12)
    T(d, (x + 18, 612), a, F(20, True), c, maxw=ew - 36, maxlines=2, spacing=4)
    T(d, (x + 18, 680), b, FM(15, True), INK, maxw=ew - 36, maxlines=4, spacing=6)
img.save(f"{OUT}/pgcrypto-public-key.png"); print("saved pubkey")

# ===== 4. 四層金鑰 =====
img, d = base("layers", "金鑰管理 · 四層做法", VIOLET, "加密只是一半：金鑰怎麼放，才是真正的功課",
              "從最容易做到最嚴謹；層層疊加，依資料的風險選擇做到哪一層", tsize=44)
layers = [(BLUE, "L1", "金鑰用「參數」傳，不寫在 SQL 裡", "字面值會出現在 pg_stat_activity、錯誤日誌的 STATEMENT、EXPLAIN；bind 參數不會", "實測：LITERAL-KEY 看得到、BIND-KEY 只剩 $1 $2"),
          (TEAL, "L2", "收緊日誌與監控", "log_statement 不要 all（開了連 bind 參數也會被記）、log_parameter_max_length = 0；日誌當機敏檔", "實測：Parameters: $2 = 'ALL-BIND-KEY-H'"),
          (VIOLET, "L3", "金鑰放資料庫內的受限函式", "SECURITY DEFINER 函式讀金鑰；應用程式角色只有 EXECUTE，連金鑰表都讀不到", "代價：金鑰與資料同一個庫、同一份 pg_dump"),
          (RED, "L4", "金鑰放資料庫外：app 或 KMS", "信封加密：每筆資料一把 DEK，DEK 用 KEK 包起來，附 key_version，輪替只重包 DEK", "實測：輪替後資料密文不變")]
for i, (c, tag, a, b, e) in enumerate(layers):
    y = 216 + i * 128
    card(d, 72, y, 1100, y + 112, accent=c, radius=12)
    d.rounded_rectangle([96, y + 28, 164, y + 84], radius=12, fill=BGS[c]); T(d, (112, y + 36), tag, F(30, True), c, maxw=60, maxlines=1)
    T(d, (186, y + 14), a, F(23, True), INK, maxw=890, maxlines=1)
    T(d, (186, y + 50), b, F(16), MUTED, maxw=890, maxlines=2, spacing=4)
    T(d, (186, y + 86), e, F(15, True), c, maxw=890, maxlines=1)
T(d, (1140, 216), "依風險選擇", F(26, True), INK, maxw=390, maxlines=1)
recs = [(BLUE, "一般系統", "L1 ＋ L2"), (VIOLET, "個資（身分證、電話）", "L3"), (RED, "金融級", "L4")]
for i, (c, a, b) in enumerate(recs):
    y = 268 + i * 126
    card(d, 1140, y, 1528, y + 108, accent=c, radius=12)
    T(d, (1164, y + 22), a, F(22, True), c, maxw=340, maxlines=1)
    T(d, (1164, y + 62), b, F(30, True), INK, maxw=340, maxlines=1)
card(d, 1140, 652, 1528, 800, fill=SLATE_BG, border=SLATE_BG, radius=12)
T(d, (1162, 672), "依「資料外洩的損失」與「能接受的複雜度」決定，沒有標準答案", F(19, True), INK, maxw=350, maxlines=4, spacing=6)
img.save(f"{OUT}/pgcrypto-key-layers.png"); print("saved layers")
print("WARN:", WARN)
