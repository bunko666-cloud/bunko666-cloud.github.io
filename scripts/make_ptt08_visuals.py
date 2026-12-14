# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #8：區間重疊。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt08-pg19-range-overlap-exclude"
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
def bar(d, x0, x1, y, h, col, label=None, fill=None):
    d.rounded_rectangle([x0, y, x1, y + h], radius=8, fill=fill or BGS[col], outline=col, width=3)
    if label: T(d, (x0 + 10, y + max(1, (h - 22) // 2)), label, F(14, True), col, maxw=max(20, x1 - x0 - 14), maxlines=1)
def cards(d, items, y0=640, y1=806, n=3, fs=17):
    cw = (1456 - (n - 1) * 32) // n
    for i, (c, a, b) in enumerate(items):
        x = 72 + i * (cw + 32)
        card(d, x, y0, x + cw, y1, accent=c, radius=14)
        T(d, (x + 22, y0 + 18), a, F(22, True), c, maxw=cw - 44, maxlines=1)
        d.rounded_rectangle([x + 16, y0 + 62, x + cw - 16, y1 - 16], radius=10, fill=BGS[c])
        T(d, (x + 30, y0 + 76), b, F(fs, True), INK, maxw=cw - 60, maxlines=3, spacing=6)

# 1 hero：九種關係（取六種）
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 8 篇", BLUE, "兩段時間重疊嗎？a.start < b.end AND b.start < a.end",
              "不管是部分重疊、包含、被包含、完全相同，一個式子全部答對；只有首尾相接與有空隙是「不重疊」", tsize=42)
card(d, 72, 214, 1528, 610, accent=BLUE, radius=14)
cases = [("部分重疊", (1, 5), (3, 8), True, True), ("b 在 a 裡面", (1, 10), (3, 6), True, True), ("a 在 b 裡面", (3, 6), (1, 10), True, False),
         ("完全相同", (2, 7), (2, 7), True, True), ("首尾相接", (1, 5), (5, 8), False, True), ("有空隙", (1, 4), (6, 9), False, False)]
T(d, (96, 232), "半開區間 [開始, 結束)；右側的「只檢查 b 的端點」是常見的錯誤寫法", F(18), MUTED, maxw=900, maxlines=1)
T(d, (900, 232), "正確", F(18, True), BLUE, maxw=100, maxlines=1)
T(d, (1040, 232), "只檢查 b 的端點", F(18, True), RED, maxw=200, maxlines=1)
for i, (name, a, b, correct, w1) in enumerate(cases):
    y = 270 + i * 54
    T(d, (96, y + 8), name, F(19, True), INK, maxw=170, maxlines=1)
    sx = 280; unit = 52
    bar(d, sx + a[0] * unit, sx + a[1] * unit, y, 22, BLUE, "a")
    bar(d, sx + b[0] * unit, sx + b[1] * unit, y + 25, 22, VIOLET, "b")
    T(d, (900, y + 8), "重疊" if correct else "不重疊", F(19, True), BLUE if correct else MUTED, maxw=120, maxlines=1)
    bad = (w1 != correct)
    if bad: d.rounded_rectangle([1030, y + 2, 1250, y + 44], radius=8, fill=RED_BG, outline=RED, width=2)
    T(d, (1040, y + 8), ("重疊" if w1 else "不重疊") + ("（錯）" if bad else ""), F(19, True), RED if bad else MUTED, maxw=200, maxlines=1)
T(d, (1290, 270), "實測 9 種關係：\n只檢查端點 2 題錯\n用 <= 當半開 1 題錯\n range && 0 題錯", F(18, True), INK, maxw=220, maxlines=4, spacing=8)
cards(d, [(BLUE, "公式", "a.s < b.e AND b.s < a.e\n含尾的日期改成 <="), (VIOLET, "語意先決定", "半開 [s, e)：相接不算重疊\n含尾 [s, e]：同一天算重疊"), (TEAL, "或直接用範圍型別", "daterange(s, e) && daterange(…)\n含尾：第三個參數 '[]'")], y0=632, y1=806)
img.save(f"{OUT}/ptt08-hero.png"); print("hero")

# 2 bounds / NULL / operators
img, d = base("ranges", "範圍型別 · 邊界 · NULL", TEAL, "[) 與 []、NULL 結束日，以及 &&、@>、-|-",
              "同一組日期，半開與含尾得到相反答案；NULL 結束日直接比較會得到 NULL，整列被丟掉", tsize=42)
card(d, 72, 214, 780, 610, accent=TEAL, radius=14)
T(d, (96, 234), "3/1~3/5 與 3/5~3/9（首尾相接）", F(20, True), TEAL, maxw=660, maxlines=1)
for k, (lab, res, col) in enumerate([("'[)' 半開（預設）", "&& false　-|- true", BLUE), ("'[]' 含尾", "&& true", RED)]):
    y = 290 + k * 150
    T(d, (96, y), lab, F(19, True), col, maxw=300, maxlines=1)
    unit = 70; x0 = 110
    bar(d, x0, x0 + 4 * unit, y + 40, 26, BLUE, "3/1 … 3/5" + (")" if k == 0 else "]"))
    bar(d, x0 + 4 * unit - (0 if k == 0 else 0), x0 + 8 * unit, y + 72, 26, VIOLET, "3/5 … 3/9" + (")" if k == 0 else "]"))
    T(d, (460, y), res, F(19, True), col, maxw=300, maxlines=1)
T(d, (96, 556), "日期是離散型別：[3/1, 3/5] 會被規格化成 [3/1, 3/6)", FM(16, True), MUTED, maxw=660, maxlines=1)
card(d, 804, 214, 1528, 610, accent=RED, radius=14)
T(d, (828, 234), "NULL 結束日 = 還沒結束（4 份合約）", F(20, True), RED, maxw=680, maxlines=1)
rows = [("a.s < b.e AND b.s < a.e", "0 對", RED), ("coalesce(e, 'infinity')", "3 對", TEAL), ("daterange(s, e) &&", "3 對", TEAL), ("(e IS NULL OR …)", "3 對", TEAL)]
for i, (a, b, c) in enumerate(rows):
    y = 288 + i * 66
    d.rounded_rectangle([828, y, 1504, y + 52], radius=10, fill=BGS[c])
    T(d, (846, y + 14), a, FM(18, True), INK, maxw=420, maxlines=1)
    T(d, (1330, y + 12), b, F(22, True), c, maxw=150, maxlines=1)
T(d, (828, 560), "正確答案：甲乙、乙丙、乙丁。甲與丙只是首尾相接，不算", F(18, True), INK, maxw=680, maxlines=1)
ops = [(BLUE, "&&　重疊", "daterange(…) && daterange(…)\n空區間跟誰都不重疊"), (VIOLET, "@>　<@　包含", "range @> date／range\n某一天落在哪些期間"), (TEAL, "-|-　相鄰　* 交集", "[1/1,2/1) -|- [2/1,3/1)\n交集用 *，聯集 + 要連續")]
cards(d, ops, y0=632, y1=806)
img.save(f"{OUT}/ptt08-ranges.png"); print("ranges")

# 3 EXCLUDE concurrency
img, d = base("exclude", "EXCLUDE · 兩個連線", RED, "沒有限制：兩個人都訂到；有 EXCLUDE：第二個人等到第一個人結束，然後失敗",
              "A 先 INSERT 10:00–12:00 還沒 COMMIT，1 秒後 B 想訂 11:00–13:00（同一房間）", tsize=36)
for k, (title, col, kind) in enumerate([("沒有限制的表", BLUE, "plain"), ("EXCLUDE USING gist (room WITH =, during WITH &&)", RED, "ex")]):
    x0 = 72 + k * 740
    card(d, x0, 214, x0 + 716, 610, accent=col, radius=14)
    T(d, (x0 + 22, 232), title, F(19, True), col, maxw=670, maxlines=1)
    for t in range(4):
        xx = x0 + 110 + t * 150
        d.line([xx, 286, xx, 560], fill=SLATE_BG, width=2)
        T(d, (xx - 12, 262), str(t) + "s", F(16), MUTED, maxw=60, maxlines=1)
    T(d, (x0 + 24, 330), "A", F(26, True), BLUE, maxw=60, maxlines=1)
    T(d, (x0 + 24, 450), "B", F(26, True), VIOLET, maxw=60, maxlines=1)
    bar(d, x0 + 110, x0 + 110 + 450, 316, 56, BLUE, "BEGIN · INSERT（持有，3 秒）")
    d.rounded_rectangle([x0 + 110 + 450, 316, x0 + 110 + 470, 372], radius=6, fill=BLUE)
    T(d, (x0 + 110 + 396, 376), "COMMIT", F(16, True), BLUE, maxw=100, maxlines=1)
    if kind == "plain":
        bar(d, x0 + 260, x0 + 300, 436, 56, VIOLET, "")
        T(d, (x0 + 310, 440), "INSERT 0 1 → COMMIT（沒有被擋）", F(17, True), VIOLET, maxw=380, maxlines=2)
        T(d, (x0 + 24, 530), "結果：兩筆重疊的訂位都存在\n重疊時段 11:00–12:00", F(18, True), INK, maxw=670, maxlines=2, spacing=8)
    else:
        bar(d, x0 + 260, x0 + 560, 436, 56, RED, "等待 transactionid 鎖（約 2 秒）", fill=RED_BG)
        d.rounded_rectangle([x0 + 560, 436, x0 + 580, 492], radius=6, fill=RED)
        T(d, (x0 + 250, 498), "ERROR 23P01：違反排除限制", F(16, True), RED, maxw=400, maxlines=1)
        T(d, (x0 + 24, 540), "結果：只有 A 的訂位；A 若改成 ROLLBACK，B 等完後成功", F(18, True), INK, maxw=670, maxlines=2, spacing=8)
cards(d, [(BLUE, "先檢查再寫入", "READ COMMITTED：兩邊都看到 0 筆衝突\n→ 兩筆都寫入；SERIALIZABLE：後送出者 40001"), (RED, "EXCLUDE", "只在真的重疊時才等；首尾相接不等\n錯誤碼 23P01"), (TEAL, "要記得", "NULL 房間不衝突；空區間不衝突\nON CONFLICT DO UPDATE 不支援")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt08-exclude.png"); print("exclude")

# 4 sweep + PG19 support
img, d = base("sweep", "掃描線 · PG 19 的時態限制", VIOLET, "同一天最多幾個產品？掃描線；以及 PG 19.0 的 WITHOUT OVERLAPS 支援到哪",
              "原貼：Amy 最多同時 3 種（1/3 與 1/4 並列）、Jack 最多 2 種（2/4）", tsize=38)
card(d, 72, 214, 820, 610, accent=VIOLET, radius=14)
T(d, (96, 232), "Amy 每天幾種產品（同產品先用 range_agg 合併）", F(19, True), VIOLET, maxw=700, maxlines=1)
vals = [2, 2, 3, 3, 2, 1, 1, 1, 0, 1, 1]
days = ["1/1","1/2","1/3","1/4","1/5","1/6","1/7","1/8","1/9","1/10","1/11"]
for i, v in enumerate(vals):
    x = 110 + i * 62
    hgt = v * 78
    col = RED if v == 3 else VIOLET
    if hgt: d.rounded_rectangle([x, 560 - hgt, x + 48, 560], radius=8, fill=RED_BG if v == 3 else VIOLET_BG, outline=col, width=3)
    T(d, (x + 18, 560 - hgt - 30 if hgt else 520), str(v), F(20, True), col, maxw=30, maxlines=1)
    T(d, (x + 2, 570), days[i], F(15), MUTED, maxw=56, maxlines=1)
T(d, (96, 258), "原貼答案寫 1/4；實際 1/3 也是 3 種", F(17, True), RED, maxw=700, maxlines=1)
card(d, 844, 214, 1528, 610, accent=TEAL, radius=14)
T(d, (868, 232), "PostgreSQL 19.0 實測", F(20, True), TEAL, maxw=620, maxlines=1)
rows = [("PRIMARY KEY (…, valid WITHOUT OVERLAPS)", "支援", TEAL), ("UNIQUE (…, valid WITHOUT OVERLAPS)", "支援", TEAL), ("FOREIGN KEY (…, PERIOD …)  預設動作", "支援", TEAL),
        ("PERIOD 外鍵 ON DELETE CASCADE／SET NULL／RESTRICT", "0A000", RED), ("UPDATE／DELETE … FOR PORTION OF", "語法錯誤", RED), ("start、end 兩欄直接做 WITHOUT OVERLAPS", "語法錯誤", RED)]
for i, (a, b, c) in enumerate(rows):
    y = 270 + i * 50
    d.rounded_rectangle([868, y, 1504, y + 42], radius=10, fill=BGS[c])
    T(d, (882, y + 9), a, F(16, True), INK, maxw=480, maxlines=1)
    T(d, (1384, y + 8), b, F(18, True), c, maxw=110, maxlines=1)
T(d, (868, 580), "需要 btree_gist；範圍欄位可以是 multirange 或產生欄位", F(16), MUTED, maxw=640, maxlines=1)
cards(d, [(VIOLET, "數 DISTINCT", "同一產品兩筆重疊：Jack 2/4 有 3 列、2 種\n先 range_agg 合併再掃描"), (BLUE, "事件 +1 / −1", "結束日 + 1 當結束事件；同時刻先處理 −1\n累計的最大值就是最多同時"), (TEAL, "range_agg（#6）", "合併重疊與相鄰的區間\n5000 筆 → 700 段，兩種寫法完全一致")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt08-sweep.png"); print("sweep")

