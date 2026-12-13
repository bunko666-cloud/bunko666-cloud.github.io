# -*- coding: utf-8 -*-
"""《資料庫迷思破解》公益系列 5 張 1600x900 日系白底編輯風圖卡。
所有數字取自 /home/box/rustboy/ 既有實測紀錄（來源寫在每張圖的頁尾與文章內），不另行推估。"""
import os, sys, math
sys.path.insert(0, "/home/box/rustboy/課程/sql-in-a-month-of-lunches/scripts")
from PIL import Image, ImageDraw
from jp_style import *

W, H = 1600, 900
OUT = "/home/box/rustboy/blog/static/images/posts/db-myths"
os.makedirs(OUT, exist_ok=True)
BGS = {BLUE: BLUE_BG, RED: RED_BG, TEAL: TEAL_BG, VIOLET: VIOLET_BG, INK: SLATE_BG}

def base(name, tag, tagcol, title, sub, foot, tsize=44):
    CUR["n"] = name
    img = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(img); topbar(d, W)
    pill(d, 72, 40, tag, F(20, True), tagcol, BGS[tagcol], padx=22, pady=6)
    b = T(d, (72, 96), title, F(tsize, True), INK, maxw=W - 144, maxlines=1)
    T(d, (72, b + 10), sub, F(23), MUTED, maxw=W - 144, maxlines=1)
    footer(d, W, H, foot, size=18, m=72)
    return img, d

def stat_card(d, x1, y1, x2, y2, c, label, big, desc, bigsize=40):
    card(d, x1, y1, x2, y2, accent=c, radius=14)
    T(d, (x1 + 22, y1 + 24), label, F(20, True), c, maxw=x2 - x1 - 44, maxlines=1)
    b = T(d, (x1 + 22, y1 + 56), big, FM(bigsize, True), INK, maxw=x2 - x1 - 44, maxlines=1)
    T(d, (x1 + 22, b + 12), desc, F(19), MUTED, maxw=x2 - x1 - 44, spacing=8, maxbottom=y2 - 10)

def save(img, n):
    img.save(f"{OUT}/{n}"); print("saved", n)

# ============ 1. index trade-off ============
img, d = base("m1", "資料庫迷思破解 01 · 索引", BLUE, "迷思一：索引加越多，查詢就越快？",
              "讀得快是真的，但每條索引都要付寫入、空間與「選錯工具」的代價——同一顆 PG 19 上的實測對照",
              "Verified 2026-12-13 · rocky2 / Rocky PG 19.0 · 熱快取相對量測")
# column headers
T(d, (72, 196), "● 用對的索引：讀取端的收穫", F(26, True), TEAL, maxw=700, maxlines=1)
T(d, (824, 196), "● 用錯或用太多：寫入與規劃的代價", F(26, True), RED, maxw=704, maxlines=1)
L = [(TEAL, "部分覆蓋索引（status='cancelled' 佔 3%）", "38.968 → 0.030 ms", "Parallel Seq Scan 30,536 → Index Only Scan 4 buffers"),
     (BLUE, "同樣的需求，索引大小差多少", "2,400 kB vs 105 MB", "部分覆蓋索引 vs 全覆蓋 INCLUDE 索引（約小 44×）；複合索引 71 MB"),
     (VIOLET, "PG 19 B-Tree Skip Scan 跳過前導欄", "26.381 → 0.527 ms", "不必為第二欄再建一條索引：30,460 → 131 buffers")]
R = [(RED, "在常被 UPDATE 的欄位上建索引（25 萬次更新）", "HOT 73.57% → 0.00%", "總體積 22 MB → 42 MB（1.91×），索引 2,200 kB → 5,672 kB"),
     (RED, "jsonb_path_ops 遇到 .** 萬用路徑", "14,062 > 10,000 buf", "全索引掃描讀的頁比 Seq Scan 還多；path_ops 也不支援 ? 運算子"),
     (RED, "裝了 intarray 之後寫 @>", "GIN 索引 → Seq Scan", "@> 被解析成 _int_contains，原本的 array_ops 索引直接用不到")]
y0, ch, gap = 244, 180, 12
for i, (c, lab, big, desc) in enumerate(L):
    y = y0 + i * (ch + gap); stat_card(d, 72, y, 776, y + ch, c, lab, big, desc, bigsize=38)
for i, (c, lab, big, desc) in enumerate(R):
    y = y0 + i * (ch + gap); stat_card(d, 824, y, 1528, y + ch, c, lab, big, desc, bigsize=38)
save(img, "myth-01-index-tradeoff.png")

# ============ 2. NOT IN null trap ============
img, d = base("m2", "資料庫迷思破解 02 · 排除查詢", RED, "迷思二：NOT IN 和 NOT EXISTS 結果都一樣？",
              "黑名單裡只要混進 1 個 NULL，NOT IN 就會「安靜地」回傳 0 筆；欄位可為 NULL 時還會掉下效能斷崖",
              "Verified 2026-12-13 · rocky2 PG 19.0（20 萬 × 2 萬含 1 NULL）· Rocky PG 19.0 perf48")
card(d, 72, 216, 776, 760, accent=RED)
T(d, (98, 236), "正確性：一個 NULL 讓整批結果歸零", F(26, True), INK, maxw=650, maxlines=1)
code(d, 98, 276, 750, 386, "WHERE customer_id NOT IN (\n  SELECT customer_id FROM refund_blacklist)", RED, size=22)
T(d, (98, 404), "NOT IN（hashed SubPlan）", F(21, True), RED, maxw=640, maxlines=1)
T(d, (98, 438), "0 筆 · 12.167 ms", FM(40, True), RED, maxw=640, maxlines=1)
code(d, 98, 506, 750, 616, "WHERE NOT EXISTS (SELECT 1 FROM refund_blacklist r\n  WHERE r.customer_id = c.customer_id)", TEAL, size=22)
T(d, (98, 634), "NOT EXISTS（Hash Anti Join）", F(21, True), TEAL, maxw=640, maxlines=1)
T(d, (98, 668), "180,001 筆 · 19.741 ms", FM(40, True), TEAL, maxw=640, maxlines=1)
card(d, 824, 216, 1528, 760, accent=VIOLET)
T(d, (850, 236), "效能：可為 NULL 的 NOT IN 不會變成 Anti Join", F(26, True), INK, maxw=650, maxlines=1)
T(d, (850, 274), "外層 2,000 列 × 子查詢 N 列，work_mem 64kB，中位數", F(19), MUTED, maxw=650, maxlines=1)
rows = [("子查詢 1 萬列", 647.3, 0.8), ("子查詢 10 萬列", 6407, 4.5), ("子查詢 100 萬列", 49949, 39.9)]
mx = math.log10(49949)
for i, (lab, a, b) in enumerate(rows):
    y = 316 + i * 118
    T(d, (850, y), lab, F(21, True), INK, maxw=300, maxlines=1)
    for j, (v, c, nm) in enumerate([(a, RED, "NOT IN"), (b, TEAL, "NOT EXISTS")]):
        yy = y + 36 + j * 36
        wbar = max(6, int(330 * max(0.0, math.log10(v) + 0.2) / (mx + 0.2)))
        d.rounded_rectangle([850, yy, 850 + wbar, yy + 24], radius=6, fill=c)
        val = (f"{v:,.0f} ms" if v >= 100 else f"{v} ms")
        T(d, (850 + wbar + 14, yy - 4), val + "  " + nm, F(19), c, maxw=1500 - 864 - wbar, maxlines=1)
card(d, 850, 672, 1502, 740, fill=VIOLET_BG, border=VIOLET_BG, radius=12)
T(d, (872, 688), "外層 100 萬列時：非 hashed SubPlan 直接撞上 120 秒逾時", F(21, True), VIOLET, maxw=610, maxlines=1)
T(d, (72, 780), "長條為對數刻度。不同 work_mem 只是把斷崖往後推：1M 子查詢要 work_mem ≥ 約 29,860 kB（hash_mem_multiplier=2）才會改成 hashed SubPlan。", F(19), MUTED, maxw=1456, maxlines=1)
save(img, "myth-02-not-in-null-trap.png")

# ============ 3. OFFSET vs keyset ============
img, d = base("m3", "資料庫迷思破解 03 · 分頁", TEAL, "迷思三：分頁用 OFFSET 最簡單，資料多了再說？",
              "OFFSET 必須先算出再丟掉前 N 列——延遲跟著頁數線性長大；Keyset 游標在任何深度都一樣快",
              "Verified 2026-12-13 · Rocky VM PG 19.0 perf48 · 100 萬列、每頁 20 筆 · 熱快取")
# chart area
cx1, cy1, cx2, cy2 = 140, 300, 930, 700
card(d, 72, 216, 980, 790, accent=BLUE)
pos = [0, 1000, 10000, 100000, 500000, 900000]
series = [(RED, "M1 OFFSET（回表）", [0.032, 0.098, 0.700, 6.606, 34.393, 60.396]),
          (VIOLET, "M2 OFFSET（覆蓋索引）", [0.031, 0.073, 0.428, 3.925, 19.926, 35.681]),
          (TEAL, "M4 Keyset row value", [0.042, 0.044, 0.041, 0.038, 0.040, 0.038])]
ymax = 70.0
for gv in [0, 10, 20, 30, 40, 50, 60, 70]:
    yy = cy2 - (cy2 - cy1) * gv / ymax
    d.line([(cx1, yy), (cx2, yy)], fill=BORDER, width=1)
    t = f"{gv}"; d.text((cx1 - 14 - d.textlength(t, font=FM(17)), yy - 11), t, font=FM(17), fill=LIGHT)
d.text((cx1 - 4, cy1 - 34), "延遲 ms", font=F(17, True), fill=MUTED)
for p in [0, 100000, 500000, 900000]:
    xx = cx1 + (cx2 - cx1) * p / 900000
    t = f"{p:,}"; d.text((xx - d.textlength(t, font=FM(16)) / 2, cy2 + 10), t, font=FM(16), fill=LIGHT)
d.text((cx2 - d.textlength("OFFSET 位置（列）", font=F(17, True)), cy2 + 36), "OFFSET 位置（列）", font=F(17, True), fill=MUTED)
for c, nm, vals in series:
    pts = [(cx1 + (cx2 - cx1) * p / 900000, cy2 - (cy2 - cy1) * v / ymax) for p, v in zip(pos, vals)]
    d.line(pts, fill=c, width=5, joint="curve")
    for x, y in pts: d.ellipse([x - 6, y - 6, x + 6, y + 6], fill=c)
lx = 170
for c, nm, vals in series:
    d.rounded_rectangle([lx, 242, lx + 22, 256], radius=4, fill=c)
    d.text((lx + 30, 236), nm, font=F(18, True), fill=c); lx += 40 + d.textlength(nm, font=F(18, True)) + 10
T(d, (720, cy1 + 30), "60.396 ms", FM(22, True), RED, maxw=200, maxlines=1)
T(d, (720, cy2 - 52), "0.038 ms", FM(22, True), TEAL, maxw=200, maxlines=1)
ks = [(RED, "位置 900,000：M1 vs M4", "約 1,600×", "60.4 ms vs 0.038 ms（單連線）"),
      (BLUE, "讀取的緩衝區塊（第 1 次 EXPLAIN）", "128,231 vs 6", "M1 OFFSET 掃過 900,020 列；Keyset 只讀 20 列"),
      (TEAL, "4 連線吞吐（位置 900,000）", "54 → 106,692 tps", "M1 OFFSET vs M4 Keyset（pgbench -c4）"),
      (VIOLET, "陷阱：OR 展開卻沒加範圍條件", "62.6 ms", "M5 條件落在 Filter；補範圍條件（M6）0.048 ms")]
for i, (c, lab, big, desc) in enumerate(ks):
    y = 216 + i * 150
    stat_card(d, 1012, y, 1528, y + 142, c, lab, big, desc, bigsize=30)
save(img, "myth-03-offset-vs-keyset.png")

# ============ 4. multimodel boundaries ============
img, d = base("m4", "資料庫迷思破解 04 · 一庫多模", VIOLET, "迷思四：做圖查詢或 GraphRAG，一定要另外架圖庫與向量庫？",
              "同一顆 PostgreSQL 19 裡，關聯表、pgvector 與 pggql 各有守備範圍——看題型選引擎，不是看流行語", 
              "Verified 2026-12-13 · rocky2 PG 19.0 · pg_gql 1.0.0-rc1 · vector 1.0.0 · 熱快取", tsize=40)
cw4 = (W - 144 - 3 * 18) // 4
quad = [(BLUE, "原生關聯表 + B-tree", "1–2 跳點查、固定 JOIN", "0.26 ms", ["Q1 單點 1→{1,2}：53 筆", "pggql 同題 5.07 ms", "3 跳洗錢三角 11.09 ms", "pggql 同題 24.49 ms"]),
        (TEAL, "pgvector HNSW", "單跳語意 FAQ", "0.356 ms", ["單跳 10 題召回 10/10", "shared hit = 119", "4 跳因果題召回 0/10", "→ 多跳不是它的強項"]),
        (VIOLET, "pggql（ISO GQL）", "多跳最短路徑", "4.30 ms", ["ANY SHORTEST 4 跳", "Recursive CTE 33.70–38.45 ms", "CTE 溢寫 8.8 MiB；pggql temp 0", "快 8–9 倍"]),
        (RED, "Hybrid GraphRAG", "2–4 跳因果問答", "1.664 ms", ["HNSW 種子 + pggql 1..4 跳", "4 跳召回 0/10 → 9/10", "shared hit 121（只 +2）", "雙層 RLS、pg_dump 一次還原"])]
for i, (c, eng, use, big, items) in enumerate(quad):
    x1 = 72 + i * (cw4 + 18)
    card(d, x1, 212, x1 + cw4, 640, accent=c)
    T(d, (x1 + 22, 232), eng, F(25, True), c, maxw=cw4 - 44, maxlines=1)
    pill(d, x1 + 22, 274, use, F(18, True), c, BGS[c], padx=14, pady=5)
    T(d, (x1 + 22, 328), big, FM(46, True), INK, maxw=cw4 - 44, maxlines=1)
    for j, it in enumerate(items):
        yy = 410 + j * 52
        d.ellipse([x1 + 24, yy + 10, x1 + 34, yy + 20], fill=c)
        T(d, (x1 + 46, yy), it, F(19), INK, maxw=cw4 - 68, maxlines=1)
card(d, 72, 664, 1528, 790, fill=SLATE_BG, border=BORDER, radius=14)
T(d, (98, 682), "誠實的邊界（pggql 1.0.0-rc1）", F(22, True), INK, maxw=600, maxlines=1)
T(d, (98, 722), "屬性條件尚未下推到自建 jsonb 索引（Q1 5.07 → 4.96 ms）· 圖儲存 11,112 KiB 約為關聯表 2,936 KiB 的 3.8× · 單句 INSERT 上限 4 個 pattern · 仍是 rc 版", F(19), MUTED, maxw=1404, maxlines=2, spacing=8)
save(img, "myth-04-multimodel-boundaries.png")

# ============ 5. shared_buffers vs IO ============
img, d = base("m5", "資料庫迷思破解 05 · 參數調校", INK, "迷思五：把 shared_buffers 調大，資料庫就會飛起來？",
              "在我們的 VM 實測裡，shared_buffers 幾乎不是槓桿；真正決定吞吐的是 I/O 與「業務能容忍掉多少資料」",
              "Verified 2026-12-13 · Rocky VM PG 19.0 · 單一虛擬磁碟相對量測", tsize=42)
T(d, (72, 196), "● 動 shared_buffers：差異落在雜訊內，甚至變慢", F(25, True), MUTED, maxw=700, maxlines=1)
T(d, (824, 196), "● 動 I/O 與耐久性：量級改變", F(25, True), BLUE, maxw=704, maxlines=1)
L = [(LIGHT, "完整 OLTP 調法拿掉 shared_buffers 1GB（c16）", "6,742 vs 6,802 tps", "完整調法 vs 拿掉 1GB 後，中位數沒有下降"),
     (LIGHT, "olap 設定（含 shared_buffers 1GB、WAL 預設，c16）", "4,300 → 4,443 tps", "預設 128MB vs 1GB；範圍 2,115～6,408 與 2,077～6,429 重疊"),
     (RED, "記憶體上限 2G 時 256MB → 1GB（select-only）", "113,331 → 98,078", "−13%：命中率 64.6% → 76.5%，每次讀取卻變慢（推論雙重快取）")]
R = [(BLUE, "synchronous_commit=off（c1，可能遺失最後一小段）", "604.3 → 8,770.2 tps", "OLTP 調法單連線受 commit fsync 限制；c16 6,718.8 → 31,586.0"),
     (TEAL, "wal_compression=lz4（零資料遺失風險）", "2,089 → 2,962 tps", "WAL 2,971 → 744 MB（−75%），p95 6.2 → 3.7 ms"),
     (VIOLET, "磁碟限速 3000 IOPS（記憶體上限 1G）", "87,798 → 1,697 tps", "select-only −98%：這才是「I/O 成為瓶頸」的樣子")]
y0, ch, gap = 240, 152, 8
for i, (c, lab, big, desc) in enumerate(L):
    y = y0 + i * (ch + gap); stat_card(d, 72, y, 776, y + ch, c, lab, big, desc, bigsize=30)
for i, (c, lab, big, desc) in enumerate(R):
    y = y0 + i * (ch + gap); stat_card(d, 824, y, 1528, y + ch, c, lab, big, desc, bigsize=30)
card(d, 72, 718, 1528, 808, fill=BLUE_BG, border=BLUE_BG, radius=14)
T(d, (98, 734), "調校起點：先問「這套系統能容忍掉多少資料？」", F(23, True), BLUE, maxw=1404, maxlines=1)
T(d, (98, 770), "金融核心：同步提交 + 複寫 + 歸檔 PITR，靠實體磁碟陣列分散 I/O　｜　論壇、日誌：可考慮 synchronous_commit=off（最多約 0.6 秒）", F(18), INK, maxw=1404, maxlines=1)
save(img, "myth-05-shared-buffers-io.png")

print("WARN:", WARN if WARN else "none")
