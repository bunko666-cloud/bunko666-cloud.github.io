# -*- coding: utf-8 -*-
"""PTT 真實問題 × PG 19 #9：假日期與年資。4 張 1600x900 日系白底編輯風圖卡。數字取自 2026-12-14 實機執行。"""
import os, sys
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *
W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/ptt09-pg19-fake-dates-seniority"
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


# 1 hero：三種假日期
img, d = base("hero", "PTT 真實問題 × PG 19 · 第 9 篇", RED, "日期欄位裡的「假日期」：1900-01-01、20160231、1050229",
              "哨兵、不存在的日子、民國年字串——看起來像日期，其實不是；PG 19 的 ::date 與 to_date 各怎麼反應", tsize=40)
cols = [(RED, "哨兵日期", "離職日 1900-01-01 = 還在職", [("平均在職天數（含哨兵）", "−15,429"), ("改成 NULL 後", "1,665"), ("2013 年底在職（漏掉哨兵）", "3,546 / 9,809")], "不是 NULL 也不是錯，所以最難抓"),
        (BLUE, "不存在的日子", "文字 '20160231'", [("'20160231'::date", "22008 錯誤"), ("to_date('2016-02-30', …)", "22008 錯誤"), ("to_date('20160228x', …)", "2016-02-28（吃掉）")], "PG 19 不會進位成 3/2，但 to_date 很寬鬆"),
        (VIOLET, "民國年字串", "'1050229'（= 2016-02-29）", [("'1050229'::date", "22008 錯誤"), ("'1040229'::date", "0104-02-29"), ("'990101'::date", "1999-01-01")], "把民國當西元：好日期被擋、壞日期被放行")]
for i, (c, a, sub, rows, note) in enumerate(cols):
    x = 72 + i * 492
    card(d, x, 214, x + 464, 610, accent=c, radius=14)
    T(d, (x + 22, 232), a, F(26, True), c, maxw=420, maxlines=1)
    T(d, (x + 22, 274), sub, F(18, True), INK, maxw=420, maxlines=1)
    for k, (l, r) in enumerate(rows):
        y = 324 + k * 84
        d.rounded_rectangle([x + 18, y, x + 446, y + 70], radius=10, fill=BGS[c])
        T(d, (x + 32, y + 8), l, F(16), MUTED, maxw=400, maxlines=1)
        T(d, (x + 32, y + 34), r, F(22, True), c, maxw=400, maxlines=1)
    T(d, (x + 22, 570), note, F(16, True), INK, maxw=420, maxlines=1)
cards(d, [(BLUE, "找出壞資料", "pg_input_is_valid(s, 'date')\npg_input_error_info 給錯誤碼與原因"), (TEAL, "擋住新資料", "CHECK 或 DOMAIN；先 NOT VALID 再 VALIDATE\n改成 date 型別最乾淨"), (VIOLET, "民國年", "年 + 1911 再驗證\n不要直接 ::date")], y0=632, y1=806, fs=16)
img.save(f"{OUT}/ptt09-hero.png"); print("hero")

# 2 在職
img, d = base("service", "原貼 · 哨兵日期", RED, "2013、2014 年底還在職的人：離職日 1900-01-01 要當成「還沒離職」",
              "到職日 <= 基準日 <= 離職日（離職當天算在職）；哨兵與 NULL 都代表還在職", tsize=38)
card(d, 72, 214, 1000, 610, accent=RED, radius=14)
emps = [("王一", 2010.2, None), ("李二", 2012.5, 2013.99), ("張三", 2011.0, 2013.999), ("趙四", 2013.999, None), ("錢五", 2014.0, None), ("孫六", 2009.3, 2014.999),
        ("周七", 2013.4, 2014.5), ("吳八", 2014.2, 2014.9), ("鄭九", 2008.6, 2015.0), ("馮十", 2015.0, None), ("陳十一", 2011.8, None), ("褚十二", 2014.35, 2014.3)]
x0, x1, y0 = 190, 970, 270
def X(v): return int(x0 + (v - 2008) / (2016 - 2008) * (x1 - x0))
for yv in range(2008, 2017):
    d.line([X(yv), 250, X(yv), 590], fill=SLATE_BG, width=1)
    T(d, (X(yv) - 16, 228), str(yv), F(14), MUTED, maxw=50, maxlines=1)
for k, (nm, s, e) in enumerate(emps):
    y = y0 + k * 26
    T(d, (88, y - 2), nm, F(15, True), INK, maxw=90, maxlines=1)
    end = e if e is not None else 2016.0
    end = max(end, s + 0.04)
    col = BLUE if e is None else (RED if e < s else VIOLET)
    d.rounded_rectangle([X(s), y, X(end), y + 16], radius=6, fill=BGS[col], outline=col, width=2)
    if e is None: T(d, (X(2016.0) - 90, y - 1), "1900-01-01", FM(13, True), RED, maxw=90, maxlines=1)
for v, lab in [(2013.999, "2013-12-31"), (2014.999, "2014-12-31")]:
    d.line([X(v), 250, X(v), 590], fill=RED, width=3)
    T(d, (X(v) - 40, 592), lab, F(14, True), RED, maxw=100, maxlines=1)
card(d, 1024, 214, 1528, 610, accent=BLUE, radius=14)
T(d, (1048, 232), "12 人，兩個基準日", F(20, True), BLUE, maxw=460, maxlines=1)
rows = [("正確", "7 人 / 6 人", TEAL), ("只比 BETWEEN", "4 人 / 2 人", RED), ("離職日用 >", "6 人 / 5 人", RED), ("漏掉 NULL", "6 人 / 5 人", RED)]
for i, (a, b, c) in enumerate(rows):
    y = 276 + i * 62
    d.rounded_rectangle([1048, y, 1504, y + 50], radius=10, fill=BGS[c])
    T(d, (1064, y + 12), a, F(19, True), INK, maxw=240, maxlines=1)
    T(d, (1290, y + 11), b, F(20, True), c, maxw=200, maxlines=1)
T(d, (1048, 530), "2 萬人大表：2013 年底 9,809 人，\n只比 BETWEEN 只算出 3,546 人", F(17, True), INK, maxw=450, maxlines=2, spacing=6)
cards(d, [(RED, "哨兵 → NULL", "UPDATE … SET leave_date = NULL\n再加 CHECK（離職日 >= 到職日）"), (BLUE, "NULLIF 統一處理", "coalesce(nullif(leave, '1900-01-01'),\n'infinity') >= 基準日"), (TEAL, "daterange（#8）", "daterange(到職, nullif(離職,哨兵), '[]') @> 基準日\n離職早於到職 → 22000")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt09-service.png"); print("service")

# 3 年資
img, d = base("seniority", "原貼 · 年資", TEAL, "到職 2017-02-01、離職 2018-01-31：1 年 0 月 0 天；到 2020-04-01：3 年 2 月 1 天",
              "離職當天也算在職，所以 age() 的結束日要 +1 天；差一天，差一個月", tsize=36)
card(d, 72, 214, 780, 610, accent=TEAL, radius=14)
T(d, (96, 232), "age(離職日, 到職日) 與 age(離職日 + 1, 到職日)", F(18, True), TEAL, maxw=670, maxlines=1)
rows = [("2017-02-01 → 2018-01-31", "11 mons 30 days", "1 year", "364 / 365 天"), ("2017-02-01 → 2020-04-01", "3 years 2 mons", "3 years 2 mons 1 day", "1155 / 1156 天")]
for i, (a, b, c, dd) in enumerate(rows):
    y = 272 + i * 150
    T(d, (96, y), a, FM(17, True), INK, maxw=660, maxlines=1)
    d.rounded_rectangle([96, y + 34, 750, y + 74], radius=8, fill=RED_BG); T(d, (110, y + 42), "不加 1：" + b, F(18, True), RED, maxw=620, maxlines=1)
    d.rounded_rectangle([96, y + 82, 750, y + 122], radius=8, fill=TEAL_BG); T(d, (110, y + 90), "加 1（含離職日）：" + c, F(18, True), TEAL, maxw=620, maxlines=1)
T(d, (96, 580), "date 相減是整數天；月份邊界相減 = 11、38（只數跨過幾個月份）", F(16), MUTED, maxw=660, maxlines=1)
card(d, 804, 214, 1528, 610, accent=VIOLET, radius=14)
T(d, (828, 232), "月底與 age() 的兩個細節", F(20, True), VIOLET, maxw=660, maxlines=1)
items = [("1/31 + 1 個月", "2017-02-28"), ("1/31 + 2 個月（一次加）", "2017-03-31"), ("先 +1 個月再 +1 個月", "2017-03-28"), ("generate_series 逐月累加", "1/31 → 2/28 → 3/28 …")]
for i, (a, b) in enumerate(items):
    y = 276 + i * 52
    d.rounded_rectangle([828, y, 1504, y + 44], radius=10, fill=VIOLET_BG)
    T(d, (844, y + 10), a, F(17, True), INK, maxw=330, maxlines=1)
    T(d, (1180, y + 9), b, FM(17, True), VIOLET, maxw=310, maxlines=1)
T(d, (828, 498), "34,038 組日期比對 age() 與「到職 + n 個月」：\n到職在 1 號 → 完全一致；其他日 → 天數常差 1 天", F(16, True), INK, maxw=670, maxlines=2, spacing=6)
T(d, (828, 556), "age() 約 25% 無法用「到職 + 月 + 天」原路還原", F(16, True), RED, maxw=670, maxlines=1)
cards(d, [(TEAL, "到職都在 1 號", "age(離職 + 1, 到職) 與月份加法完全一致\n原貼適用"), (RED, "月底到職要定規則", "1/31 的滿一個月是 2/28 還是 3/1\n先寫清楚，再選函數"), (VIOLET, "justify_interval", "把 30 天當 1 個月、360 天當 1 年\n400 天 → 1 year 1 mon 10 days（實際 3 天）")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt09-seniority.png"); print("seniority")

# 4 驗證 + 特休
img, d = base("leave", "驗證函數 · 特休範例", BLUE, "四種驗證寫法完全一致；特休天數用級距表算（簡化範例，非法律意見）",
              "約 13.9 萬個字串、兩萬名員工，用 EXCEPT 兩個方向比對：差異都是 0", tsize=36)
card(d, 72, 214, 780, 610, accent=BLUE, radius=14)
T(d, (96, 232), "8 位數日期字串 109,938 個有效", F(20, True), BLUE, maxw=670, maxlines=1)
meth = [("pg_input_is_valid", "109,938"), ("例外處理 make_date", "109,938"), ("純算術（閏年規則）", "109,938"), ("to_date 再轉回字串比對", "109,938")]
for i, (a, b) in enumerate(meth):
    y = 276 + i * 56
    d.rounded_rectangle([96, y, 756, y + 46], radius=10, fill=BLUE_BG)
    T(d, (112, y + 11), a, F(18, True), INK, maxw=380, maxlines=1)
    T(d, (560, y + 10), b, F(20, True), BLUE, maxw=180, maxlines=1)
T(d, (96, 510), "閏年：1900 不是、2000 是、2100 不是；1–3000 年\n規則與日曆實測互相 EXCEPT 都是 0（共 727 個閏年）", F(16, True), INK, maxw=670, maxlines=2, spacing=6)
card(d, 804, 214, 1528, 610, accent=TEAL, radius=14)
T(d, (828, 232), "特休天數（滿幾個月 → 幾天）", F(20, True), TEAL, maxw=660, maxlines=1)
steps = [(0, 0), (6, 3), (12, 7), (24, 10), (36, 14), (60, 15), (120, 16)]
bx0, by1 = 860, 560
for i, (m, dd) in enumerate(steps):
    xx = bx0 + i * 92
    h = dd * 16
    d.rounded_rectangle([xx, by1 - h - 4, xx + 70, by1], radius=8, fill=TEAL_BG, outline=TEAL, width=3)
    T(d, (xx + 14, by1 - h - 34), str(dd), F(20, True), TEAL, maxw=50, maxlines=1)
    T(d, (xx + 2, by1 + 8), (str(m) + " 月") if m < 120 else "10 年起", F(14), MUTED, maxw=80, maxlines=1)
T(d, (828, 270), "10 年起每多 1 年 +1 天，最多 30 天（24 年）", F(16, True), INK, maxw=670, maxlines=1)
cards(d, [(BLUE, "CASE 與級距表", "兩種寫法 0 ~ 600 個月 EXCEPT = 0\n級距改動只要改表"), (TEAL, "週年日用 hire + n 個月", "到職 2017-02-01：2017-08-01 起 3 天、\n2018-02-01 起 7 天 … 2027-02-01 起 16 天"), (RED, "月底到職", "2017-08-31 滿 6 個月 = 2018-02-28\n378 筆滿月數差 1，特休天數差 0")], y0=632, y1=806, fs=15)
img.save(f"{OUT}/ptt09-leave.png"); print("leave")
