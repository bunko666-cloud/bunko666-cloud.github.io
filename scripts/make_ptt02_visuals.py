# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #2：LEFT JOIN 條件放 ON 還是 WHERE。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt02-pg19-left-join-on-vs-where"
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

def mini_table(d, x, y, w, head, rows, col_x, hl=None, c=BLUE, rh=46):
    d.rounded_rectangle([x, y, x + w, y + rh], radius=8, fill=SLATE_BG)
    for cx, h in zip(col_x, head): T(d, (x + cx, y + 11), h, F(18, True), MUTED, maxw=150, maxlines=1)
    for i, r in enumerate(rows):
        yy = y + rh + 6 + i * rh
        if hl and i in hl: d.rounded_rectangle([x, yy, x + w, yy + rh - 4], radius=8, fill=hl[i])
        for cx, v in zip(col_x, r):
            col = MUTED if v == "NULL" else INK
            T(d, (x + cx, yy + 9), v, FM(19, True), col, maxw=150, maxlines=1)

# 1 hero: ON vs WHERE
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 2 篇", BLUE, "LEFT JOIN 的條件：寫在 ON 還是 WHERE？",
              "同一組資料、同一個條件 status = 'paid'：寫的位置不同，客戶的人數就不同", tsize=44)
card(d, 72, 214, 780, 790, accent=BLUE, radius=14)
T(d, (96, 240), "條件寫在 ON　→ 5 位客戶都在", F(27, True), BLUE, maxw=660, maxlines=1)
T(d, (96, 282), "LEFT JOIN orders o ON ... AND o.status = 'paid'", FM(17, True), MUTED, maxw=660, maxlines=1)
rows = [("小美", "101"), ("小美", "109"), ("阿明", "103"), ("阿明", "104"), ("大雄", "NULL"), ("靜香", "NULL"), ("胖虎", "NULL")]
hl = {4: BLUE_BG, 5: BLUE_BG, 6: BLUE_BG}
mini_table(d, 96, 330, 648, ["客戶", "訂單"], rows, [24, 240], hl=hl)
T(d, (96, 742), "沒有 paid 訂單的客戶，訂單欄位補 NULL，人還在", F(20, True), INK, maxw=650, maxlines=1)
card(d, 820, 214, 1528, 790, accent=RED, radius=14)
T(d, (844, 240), "條件寫在 WHERE　→ 只剩 2 位", F(27, True), RED, maxw=660, maxlines=1)
T(d, (844, 282), "LEFT JOIN orders o ON ... WHERE o.status = 'paid'", FM(17, True), MUTED, maxw=660, maxlines=1)
rows = [("小美", "101"), ("小美", "109"), ("阿明", "103"), ("阿明", "104")]
mini_table(d, 844, 330, 648, ["客戶", "訂單"], rows, [24, 240])
d.rounded_rectangle([844, 604, 1492, 724], radius=12, fill=RED_BG)
T(d, (868, 622), "大雄、靜香、胖虎不見了", F(24, True), RED, maxw=600, maxlines=1)
T(d, (868, 664), "補 NULL 的那一列，status 是 NULL，被 WHERE 丟掉", F(19), INK, maxw=600, maxlines=1)
T(d, (844, 742), "外連接實質上變成內連接（INNER JOIN）", F(20, True), INK, maxw=650, maxlines=1)
img.save(f"{OUT}/ptt02-hero.png"); print("hero")

# 2 邏輯順序
img, d = base("order", "怎麼想最不會錯 · 先配對，再過濾", TEAL, "ON 管「配不配得上」，WHERE 管「這一列留不留」",
              "邏輯上先做 JOIN（含 ON），沒配上的左表列用 NULL 補齊，最後才套 WHERE", tsize=42)
steps = [("1 FROM / JOIN", "ON 條件決定右表哪些列\n配得上左表這一列", BLUE), ("2 補 NULL", "左表列沒有任何配對時，\n右表欄位全補 NULL", TEAL),
         ("3 WHERE", "對整列做過濾；\n補出來的 NULL 也會被檢查", RED), ("4 GROUP BY / SELECT", "COUNT(*) 會把補 NULL 的\n那一列也算 1", VIOLET)]
bw = 330; gap = 45
for i, (t, s, c) in enumerate(steps):
    x = 72 + i * (bw + gap)
    card(d, x, 214, x + bw, 430, accent=c, radius=14)
    T(d, (x + 22, 240), t, F(25, True), c, maxw=bw - 44, maxlines=1)
    T(d, (x + 22, 300), s, F(20), INK, maxw=bw - 44, maxlines=4, spacing=8)
    if i < 3: arrow_x = x + bw; d.polygon([(arrow_x + 6, 330), (arrow_x + 6, 362), (arrow_x + gap - 6, 346)], fill=LIGHT)
rules = [(BLUE, "想「全部左表列都留著」", "對右表的條件寫在 ON"), (RED, "想「過濾左表」", "寫在 WHERE（寫在 ON 不會過濾左表）"),
         (TEAL, "想找「沒有配對」的左表列", "條件在 ON，WHERE 只檢查右表主鍵 IS NULL"), (VIOLET, "INNER JOIN", "ON 或 WHERE 結果與計畫都相同")]
for i, (c, a, b) in enumerate(rules):
    x = 72 + i * (bw + gap)
    d.rounded_rectangle([x, 462, x + bw, 696], radius=14, fill=BGS[c])
    T(d, (x + 22, 484), a, F(21, True), c, maxw=bw - 44, maxlines=2, spacing=6)
    T(d, (x + 22, 580), b, F(20, True), INK, maxw=bw - 44, maxlines=4, spacing=8)
T(d, (72, 732), "判斷口訣：這個條件是在描述「右表要怎麼配」，還是在描述「這一列要不要出現在結果」？", F(22, True), INK, maxw=1456, maxlines=1)
img.save(f"{OUT}/ptt02-order.png"); print("order")

# 3 六個陷阱
img, d = base("traps", "實測 · 六個常見陷阱", VIOLET, "對不上的報表，通常是這六件事之一",
              "數字都來自同一組 5 位客戶、8 張訂單的測試資料", tsize=44)
items = [(RED, "1 右表條件寫在 WHERE", "5 位客戶 → 2 位", "沒有 paid 訂單的客戶全消失"),
         (BLUE, "2 左表條件寫在 ON", "台北以外的客戶仍然全部出現", "ON 不會過濾左表，只是不配對"),
         (TEAL, "3 IS NULL 測錯欄位", "amount IS NULL 誤抓 3 號客戶", "要測右表主鍵 order_id"),
         (VIOLET, "4 COUNT(*) vs COUNT(欄位)", "沒訂單的靜香：1 vs 0", "COUNT(*) 把補 NULL 那列也算"),
         (RED, "5 一對多重複計算", "小美的總額 1300 → 1800", "再 JOIN 明細，訂單金額被重複加"),
         (BLUE, "6 NOT IN 遇到 NULL", "NOT IN：0 列；NOT EXISTS：1 列", "子查詢有一個 NULL，全部落選")]
cw = 464; gap = 32
for i, (c, a, b, e) in enumerate(items):
    col = i % 3; row = i // 3
    x = 72 + col * (cw + gap); y = 214 + row * 290
    card(d, x, y, x + cw, y + 262, accent=c, radius=14)
    T(d, (x + 22, y + 24), a, F(24, True), c, maxw=cw - 44, maxlines=1)
    d.rounded_rectangle([x + 18, y + 80, x + cw - 18, y + 160], radius=10, fill=BGS[c])
    T(d, (x + 34, y + 96), b, F(21, True), INK, maxw=cw - 68, maxlines=2, spacing=6)
    T(d, (x + 22, y + 184), e, F(19), MUTED, maxw=cw - 44, maxlines=2, spacing=6)
img.save(f"{OUT}/ptt02-traps.png"); print("traps")

# 4 計畫形狀
img, d = base("plan", "EXPLAIN 計畫形狀 · 不比較快慢", RED, "規劃器看得出來：這個 LEFT JOIN 其實是 INNER JOIN",
              "WHERE 的條件只要「右表為 NULL 時一定不成立」，外連接就會被化簡", tsize=42)
card(d, 72, 214, 780, 790, accent=BLUE, radius=14)
T(d, (96, 240), "LEFT JOIN", F(27, True), BLUE, maxw=660, maxlines=1)
plans = [("條件在 ON", "Hash Right Join", "外連接保留（左右對調的寫法）", BLUE), ("WHERE o.status = 'paid'", "Hash Join", "化簡成內連接", RED),
         ("WHERE o.order_id IS NOT NULL", "Hash Join", "化簡成內連接", RED), ("WHERE ... OR o.order_id IS NULL", "Hash Right Join", "不嚴格，外連接保留", BLUE),
         ("WHERE coalesce(o.status, 'none') = ...", "Hash Right Join", "不嚴格，外連接保留", BLUE), ("WHERE o.order_id IS NULL", "Hash Right Anti Join", "辨認成反連接", TEAL)]
for i, (a, b, e, c) in enumerate(plans):
    y = 296 + i * 80
    d.rounded_rectangle([96, y, 756, y + 68], radius=10, fill=BGS[c])
    T(d, (114, y + 8), a, FM(15, True), INK, maxw=630, maxlines=1)
    T(d, (114, y + 34), b, FM(18, True), c, maxw=250, maxlines=1); T(d, (390, y + 36), e, F(16, True), MUTED, maxw=360, maxlines=1)
card(d, 820, 214, 1528, 790, accent=VIOLET, radius=14)
T(d, (844, 240), "FULL JOIN（同一個化簡）", F(27, True), VIOLET, maxw=660, maxlines=1)
plans = [("沒有 WHERE", "Hash Full Join", "兩邊對不上的列都留", VIOLET), ("WHERE c.region = '台北'", "Hash Right Join", "只過濾左表 → 實質 LEFT", BLUE),
         ("WHERE o.status = 'paid'", "Hash Left Join", "只過濾右表 → 實質 RIGHT", TEAL), ("兩邊都過濾", "Hash Join", "實質 INNER", RED)]
for i, (a, b, e, c) in enumerate(plans):
    y = 296 + i * 80
    d.rounded_rectangle([844, y, 1504, y + 68], radius=10, fill=BGS[c])
    T(d, (862, y + 8), a, FM(15, True), INK, maxw=630, maxlines=1)
    T(d, (862, y + 34), b, FM(18, True), c, maxw=250, maxlines=1); T(d, (1130, y + 36), e, F(16, True), MUTED, maxw=360, maxlines=1)
d.rounded_rectangle([844, 640, 1504, 760], radius=12, fill=SLATE_BG)
T(d, (868, 656), "「Right」只是把左右表的角色對調，語意與 LEFT 相同；", F(18, True), INK, maxw=620, maxlines=1)
T(d, (868, 690), "要看的是有沒有變成不帶 Left/Right/Full 的 Hash Join", F(18, True), INK, maxw=620, maxlines=1)
img.save(f"{OUT}/ptt02-plan.png"); print("plan")
