---
title: "番外篇：四張工單，一個下午"
description: "技術小說番外篇，互動問答特輯。一個週日下午，線上技術頻道裡接連跳出四張工單，謙哥與 RustBoy 在對話串裡現場回覆，用同一個下午把兩套新版本的本事一次聊完。"
weight: 17
hideMeta: true
ShowToc: false
---

> 本篇為番外篇，互動問答特輯，不列入十六部正傳。文中所有照片、PDF、CSV 與 Excel 檔案，都是為了示範而自行產生的合成樣本，店名與單號也全屬虛構。每一段 SQL 與 CLI 輸出，都在 PostgreSQL 19.0 上實際跑過。

## 開場：週日下午的頻道

週日下午兩點多，線上技術頻道「資料庫現場」裡原本很安靜，只有幾個人在閒聊天氣。接著，四張工單在一個小時內接連跳了出來。

頻道裡的老面孔都知道，遇到這種時候，謙哥和 RustBoy 通常會直接在對話串裡回覆，而且回覆裡一定附上能原樣重跑的指令。這天下午也不例外。

**RustBoy**　14:05
今天頻道開一個小實驗。`baseniao` 0.2.0 和 `lingjiaoxiao` 0.2.0 剛上線，與其寫長篇介紹，不如直接接大家手上的問題。有卡住的地方，直接貼上來。

**謙哥**　14:06
原則只有一句：資料不出庫，運算貼著資料跑。檔案本來就在資料庫裡，就讓資料庫把它處理完。至於沒有資料庫的同事，同一套 Rust Core 也同步輸出了獨立 CLI，連非工程師也能用。

**謙哥**　14:07
今天的回覆會盡量短，一段問題、一段指令、一段結果。看完之後，希望大家能直接複製到自己的環境裡試一次，而不是只記得功能名稱。

**值班工程師 老周**　14:07
我會把每一段輸出都對一次，有不一致的地方再提出來。

**值班工程師 老周**　14:08
我先插一句。頻道裡常有人問，為什麼一定要在資料庫裡做這些事。照片、PDF、Excel 不是交給專門的桌面軟體就好。

**謙哥**　14:09
桌面軟體處理 1 份檔案很方便，處理每週固定重複的 200 份就開始累。更麻煩的是，資料從資料庫匯出、交給另一支程式、再把結果搬回來，每一步都可能換了版本、漏了檔案，或是把不該外流的內容帶到別台電腦上。如果運算就在資料旁邊完成，這些搬運就全省了。

**RustBoy**　14:10
而且今天的 4 張工單剛好涵蓋 4 種檔案：照片、條碼、PDF、Excel。大家可以一邊看，一邊對照自己手上的情況。

---

## 工單 1：巡檢照片裡的座標

**門市營運 PM 小綠**　14:11
求救。我們要把 4 家門市的巡檢照片放到內部公告，結果同事發現原始照片裡帶著拍攝座標。另外相簿裡同一張照片被縮圖、轉存好幾次，重複圖越來越多。有沒有辦法不把照片搬去外部服務就處理掉。

**值班工程師 老周**　14:12
巡檢照片這件事，我補充一個風險。照片上傳到公告系統之後，如果平台沒有主動移除中繼資料，任何下載原圖的人都能看到拍攝地點。與其期待每個平台都會幫忙清，不如在出門前自己先處理掉。

**謙哥**　14:12
而且座標只是其中一種。拍攝時間、手機型號、修圖軟體名稱，都可能透露內部作業的細節。所以與其逐一挑欄位刪，不如像現在這樣整批重新編碼，讓所有中繼資料一起消失，畫面本身不變。

**RustBoy**　14:13
有。先看照片裡到底藏了什麼。我用一張自己合成的巡檢照片示範，尺寸 960 × 600，裡面寫入了相機資訊與台北附近的 GPS 座標。

```sql
BEGIN;
SET LOCAL statement_timeout = '60s';
SET LOCAL temp_file_limit = '256MB';

SELECT baseniao_img_inspect(img) FROM photos
WHERE name = 'store_inspect_taipei.jpg';
COMMIT;
```

```json
{"width": 960, "format": "jpeg", "height": 600,
 "has_gps": true, "byte_len": 40512, "has_exif": true,
 "color_type": "Rgb8", "exif_tag_count": 10}
```

**門市營運 PM 小綠**　14:15
`has_exif` 和 `has_gps` 都是 true，10 個標籤。果然有。

**RustBoy**　14:16
接著清掉。`baseniao_img_strip_exif` 會重新編碼影像，把 EXIF、GPS、XMP 一起拿掉。要輸出 JPEG 或 WebP 都可以。

```sql
SELECT baseniao_img_inspect(
         baseniao_img_strip_exif(img, '{"format":"jpeg","quality":85}')) AS jpg,
       baseniao_img_inspect(
         baseniao_img_strip_exif(img, '{"format":"webp"}')) AS webp
FROM photos WHERE name = 'store_inspect_taipei.jpg';
```

```json
jpg : {"format": "jpeg", "byte_len": 44634, "has_exif": false, "has_gps": false, "exif_tag_count": 0}
webp: {"format": "webp", "byte_len": 127446, "has_exif": false, "has_gps": false, "exif_tag_count": 0}
```

**謙哥**　14:18
注意 JPEG 清完之後從 40,512 位元組變成 44,634 位元組。清除中繼資料靠的是重新編碼，檔案大小不一定變小，這是正常的。如果在意體積，下一步再用縮圖。

**RustBoy**　14:19
縮圖會維持長寬比，順便也會拿掉 EXIF。指定最大寬高 480，960 × 600 就變成 480 × 300。

```sql
SELECT baseniao_img_inspect(
         baseniao_img_resize(img, 480, 480, '{"format":"png"}'))
FROM photos WHERE name = 'store_inspect_taipei.jpg';
-- {"width": 480, "format": "png", "height": 300, "byte_len": 37286, "has_exif": false}
```

**門市營運 PM 小綠**　14:21
縮圖的尺寸想確認一下。我們公告欄的縮圖寬度是 480，原圖比例不同的照片會不會被拉扁。

**RustBoy**　14:22
不會。`baseniao_img_resize` 會維持長寬比，把照片縮到不超過指定的最大寬度與最大高度。這次原圖是 960 × 600，比例 8 比 5，縮完是 480 × 300，比例不變。如果原圖是直式照片，高度就會先碰到上限，寬度再依比例縮小。

**RustBoy**　14:23
內部公告的照片，最好再加上用途標記。`baseniao_img_watermark` 可以壓上半透明文字，位置有斜向、右下與置中三種。

```sql
SELECT baseniao_img_watermark(img, 'QINGHE STORE - INTERNAL',
         '{"position":"diagonal","opacity":0.35,"color":"#ffffff","format":"png"}')
FROM photos WHERE name = 'store_inspect_taipei.jpg';
```

{{< figure src="/images/novel/v020-qa/01_baseniao_exif_watermark.png" alt="合成巡檢照片加上斜向半透明浮水印 QINGHE STORE - INTERNAL" caption="圖 QA-1　PostgreSQL 19.0 以 baseniao 0.2.0 直接輸出的浮水印 PNG（960 × 600，234,997 位元組）。斜向半透明字樣 QINGHE STORE - INTERNAL 重複鋪在畫面上，輸出已不含任何 EXIF。" >}}

**門市營運 PM 小綠**　14:24
圖收到。重複照片的部分呢。用檔名或 SHA-256 比對，縮圖過的版本完全對不上。

**RustBoy**　14:25
這就要用感知雜湊。`baseniao_img_phash` 算出 64 位元的 pHash，再用 `baseniao_img_phash_distance` 算兩個雜湊之間的漢明距離。距離越小，畫面越像。

```sql
WITH v AS (
  SELECT img,
         baseniao_img_strip_exif(img, '{"format":"jpeg","quality":60}') AS recomp,
         baseniao_img_resize(img, 320, 320, '{"format":"png"}') AS resized
  FROM photos WHERE name = 'store_inspect_taipei.jpg')
SELECT baseniao_img_phash(img) AS h_orig,
       baseniao_img_phash_distance(baseniao_img_phash(img), baseniao_img_phash(recomp))  AS d_recomp,
       baseniao_img_phash_distance(baseniao_img_phash(img), baseniao_img_phash(resized)) AS d_resize,
       baseniao_img_phash_distance(baseniao_img_phash(img),
         baseniao_img_phash((SELECT img FROM photos WHERE name = 'distinct.png'))) AS d_distinct
FROM v;
```

```text
      h_orig      | d_recomp | d_resize | d_distinct
------------------+----------+----------+------------
 bbb3c4444c3a33d3 |        0 |        0 |         38
```

**值班工程師 老周**　14:27
pHash 和 SHA-256 的差別，可以再用一句話說清楚嗎。

**謙哥**　14:27
SHA-256 看的是位元組。只要重新存檔一次，哪怕畫面看起來一模一樣，指紋也會完全不同。pHash 看的是畫面結構，先把圖縮小、轉成灰階，再比較明暗分布的頻率特徵，所以縮圖、重新壓縮之後，結果仍然接近。兩者搭配使用最好：SHA-256 找完全相同的檔案，pHash 找看起來相同的照片。

**門市營運 PM 小綠**　14:28
品質降到 60 重新壓縮，距離 0。縮到 320 寬，距離也是 0。完全不同的圖，距離 38。這樣門檻抓在 5 以內，就能把重複圖挑出來。

**謙哥**　14:29
對。實務上可以先把每張照片的 pHash 存成一個欄位，之後新照片進來，只要跟既有的雜湊算距離就好。

**RustBoy**　14:30
如果照片還在資料夾裡，還沒進資料庫，門市同事可以直接用 CLI 批次處理，連子資料夾一起掃，原檔不會被覆寫。

```bash
baseniao batch img-strip-exif ./raw_photos -r -o ./clean_photos \
  -j 4 --report-json ./batch_report.json
```

```text
batch complete: total=4 succeeded=4 failed=0 jobs=4 elapsed_ms=16.50
```

我準備了 4 張合成照片，放在 `store_a` 與 `store_b` 兩個子資料夾，處理前每張都是 `has_exif=true, has_gps=true`，處理後 4 張全部變成 `has_exif=false, has_gps=false`，資料夾結構也原樣保留。

**值班工程師 老周**　14:32
批次報告裡的時間是 16.50 毫秒，這個數字會受機器影響吧。

**RustBoy**　14:33
會。這是在這台測試機上，用 4 個工作執行緒處理 4 張小照片的結果，只能當作功能正常完成的紀錄，不代表其他環境的速度。批次報告真正有用的是 `total`、`succeeded`、`failed` 這幾個欄位，以及每一個輸入檔對應到哪一個輸出檔，方便事後核對有沒有漏掉。

**門市營運 PM 小綠**　14:35
另外想問，清完座標的照片，要怎麼證明真的清乾淨了。

**RustBoy**　14:35
最直接的方法是再跑一次檢查。資料庫裡用 `baseniao_img_inspect`，CLI 則用 `baseniao img-inspect clean.jpg`，或是對整個資料夾跑 `baseniao batch img-inspect ./clean_photos -r --report-json ./exif_audit.json`。只要每一筆的 `has_exif` 與 `has_gps` 都是 false，就可以放心交付。把處理前後的檢查結果一起存起來，之後被問到也能拿出紀錄。

**值班工程師 老周**　14:36
補充一個觀察。剛剛那張浮水印圖是 RGBA 格式，代表輸出保留了透明通道。如果後續要把照片疊在公告版面上，這個格式比較好處理。

**RustBoy**　14:37
是的，檢查結果裡 `color_type` 是 Rgba8。若要輸出 JPEG，在 `opts` 裡指定 `format` 即可。

**門市營運 PM 小綠**　14:38
我們的流程會是：先批次清座標，再用 pHash 把重複照片標記出來，最後只對要公開的照片加浮水印。三步都可以在同一個地方完成，這樣很好安排。


**門市營運 PM 小綠**　14:39
這段我會直接轉給門市的同事，他們不用碰 SQL。第一張工單結案。
---

## 工單 2：生出來的碼，掃不掃得出來

**門市系統工程師 阿哲**　14:41
我們的 POS 要印訂單條碼，電子發票要放左側 QR Code，櫃檯還想放一個 TWQR 收款碼。之前用了 3 套不同的小工具，最怕的是產生出來的碼，掃描器讀不到。能不能在資料庫裡產生，順便自己驗一次。

**RustBoy**　14:43
可以。先產一維條碼，Code128 放訂單編號，EAN-13 放商品碼。

```sql
SELECT octet_length(baseniao_barcode_png('QH-ORD-20261220-0042', 'code128')) AS code128_bytes,
       octet_length(baseniao_barcode_png('471008841201', 'ean13')) AS ean13_bytes;
```

```text
 code128_bytes | ean13_bytes
---------------+-------------
         83737 |       39280
```

**門市系統工程師 阿哲**　14:44
我們之前的困擾是，條碼工具在測試環境可以，換到正式環境卻因為缺少某個字型或系統套件而失敗。

**RustBoy**　14:44
這兩套擴充的核心都是純 Rust，沒有外部 C 函式庫依賴，條碼與浮水印用的字型也直接包在裡面。資料庫端只要安裝擴充，CLI 則是單一執行檔，下載解壓就能跑，環境差異會少很多。

**RustBoy**　14:45
再來是台灣電子發票左側 QR Code。輸入發票號碼、民國日期、隨機碼、銷售額、總計、買方與賣方統編，品項可以用 `opts` 帶進去。產完之後，直接把 PNG 丟回 `baseniao_qr_decode` 解碼。

```sql
WITH q AS (
  SELECT baseniao_tw_einvoice_qr_png('QH12345678', '1151220', '7391',
           1200, 1260, '00000000', '24681357',
           '{"size":300,"items":[{"name":"OolongTea","qty":2,"price":630}]}'::jsonb) AS png)
SELECT octet_length(png) AS einvoice_bytes, baseniao_qr_decode(png) AS decoded
FROM q;
```

```json
einvoice_bytes: 3915
{"count": 1, "items": [{"payload":
  "QH1234567811512207391000004b0000004ec0000000024681357000000000000000000000000:**********:1:1:1:OolongTea:2:630",
  "version": 5, "ec_level": "M"}]}
```

**門市系統工程師 阿哲**　14:47
解出來的內容開頭就是發票號碼 QH12345678，後面接著民國日期 1151220 與隨機碼 7391，最後是品項 OolongTea。長度 111 個字元，完整讀回來了。

**門市系統工程師 阿哲**　14:48
電子發票的 QR Code 裡有一段星號，那是什麼。

**RustBoy**　14:48
那是加密驗證資訊的欄位，依照規格以星號分隔。這次示範用的發票號碼、統編與隨機碼都是虛構的，重點在於產生出來的內容能被完整解回來，欄位順序與分隔方式都維持原樣。正式上線時，請依財政部的規格填入真實資料並完成對應的加密欄位。

{{< figure src="/images/novel/v020-qa/03_baseniao_einvoice_code128.png" alt="Code128 訂單條碼 QH-ORD-20261220-0042 與台灣電子發票左側 QR Code" caption="圖 QA-2　PostgreSQL 19.0 以 baseniao 0.2.0 產生的 Code128 訂單條碼（左，83,737 位元組）與台灣電子發票左側 QR Code（右，3,915 位元組）。右側 QR Code 經 baseniao_qr_decode 解回 111 個字元的原始內容。" >}}

**RustBoy**　14:49
TWQR 收款碼也一樣，產生完立刻自檢。

```sql
WITH q AS (SELECT baseniao_twqr_png('004', '001234567890', 1260, 'QH-W51', '{"size":300}') AS png)
SELECT octet_length(png) AS twqr_bytes, baseniao_qr_decode(png) AS decoded FROM q;
```

```json
twqr_bytes: 4588
{"count": 1, "items": [{"payload":
  "TWQRP://%E5%80%8B%E4%BA%BA%E8%BD%89%E5%B8%B3/158/02/V1?D5=004&D6=0000001234567890&D10=901&D1=126000&D9=QH-W51",
  "version": 6, "ec_level": "M"}]}
```

{{< figure src="/images/novel/v020-qa/02_baseniao_twqr.png" alt="baseniao 產生的 TWQR 收款 QR Code" caption="圖 QA-3　PostgreSQL 19.0 以 baseniao_twqr_png 產生的 TWQR 收款碼（294 × 294，4,588 位元組）。解碼後可見銀行代碼 D5=004、金額 D1=126000（即 1,260 元）與備註 D9=QH-W51。" >}}

**門市系統工程師 阿哲**　14:52
金額 1,260 元在碼裡寫成 126000，是以分為單位。銀行代碼 004，帳號補到 16 碼，備註 QH-W51 都在。

**謙哥**　14:53
「生出來」和「掃得出來」放在同一條 SQL 裡，就是最好的自我檢查。以後每次改版，只要跑一次往返解碼，就知道輸出有沒有壞掉。一般 QR Code 也一樣，例如把網址 https://bunko666-cloud.github.io/novel/ 編成 QR Code 再解回來，內容一字不差。

**RustBoy**　14:54
CLI 也有對應指令：`baseniao barcode-png`、`baseniao tw-einvoice-qr`、`baseniao twqr-png`，驗收則用 `baseniao qr-decode`。掃回來的一批碼，也可以用 `baseniao batch qr-decode` 一次整理成 JSON 報告。

**門市系統工程師 阿哲**　14:55
TWQR 如果不帶金額，只放銀行代碼和帳號，可以嗎。

**RustBoy**　14:55
可以。金額和備註都是選填，省略時產生的碼一樣能被解回來。付款人掃描之後再自行輸入金額，適合金額不固定的櫃檯收款。若是固定金額的請款，就像這次一樣把金額一起放進去，付款人比較不容易輸錯。

**門市系統工程師 阿哲**　14:56
3 套工具可以收掉了。第二張工單結案。

**值班工程師 老周**　14:58
條碼的部分我想確認一下，Code128 和 QR Code 的用途怎麼分。

**RustBoy**　14:59
一維條碼適合放短編號，例如訂單號或商品碼，用傳統雷射掃描槍就能讀。QR Code 能放比較多內容，電子發票的品項、TWQR 的銀行代碼與金額，都需要這種容量。兩種都能輸出 PNG，要放進網頁或簡報時，也可以改用 SVG 版本。

**謙哥**　15:00
門市現場最怕的是印出來才發現掃不到。把解碼放在產生的下一步，等於出貨前先自己掃一次。這個習慣值得留下來。

---

## 工單 3：橫式附表被一起清掉了

**文件作業同事 小嵐**　15:03
我這邊有一份 2 頁的週報 PDF。第 1 頁斜斜印著 DRAFT COPY，第 2 頁是一張轉了 90 度的橫式附表，上面有淡淡的 SAMPLE ONLY，兩頁最底下都有一行 Internal Review Only。之前去浮水印的時候，第 2 頁的表格跟著不見。另外我照說明加了關鍵字，跑完沒有報錯，頁尾那行卻還在。

**文件作業同事 小嵐**　15:04
補充一下背景。這份週報每週一早上要寄給區經理，之前為了處理浮水印和橫式附表，常常拖到前一天晚上。如果能一個指令處理完，週一早上就不用趕。

**RustBoy**　15:04
了解。等一下的示範會用一份同樣結構的合成週報，2 頁，第 2 頁是 90 度的橫式附表，確保看到的情況和你描述的一致。

**RustBoy**　15:05
兩個問題我分開看。先請資料庫診斷這份 PDF 裡有哪些浮水印訊號。

```sql
SELECT lingjiaoxiao_pdf_detect_watermarks(pdf) FROM docs;
```

```json
{"suspected": true, "signal_count": 3, "pages_affected": [1, 2],
 "signals": [
  {"kind": "low_alpha_extgstate", "page": 1, "ca": 0.15},
  {"kind": "rotated_text", "page": 1, "text": "DRAFT COPY"},
  {"kind": "low_alpha_extgstate", "page": 2, "ca": 0.15}]}
```

**RustBoy**　15:07
再看你貼的參數。你寫的是 `"patterns"`，正確的欄位名稱是 `"watermark_patterns"`。舊版遇到不認識的欄位會靜默略過，所以沒有報錯，關鍵字也沒有生效。0.2.0 改成嚴格檢查，會直接擋下來。

```sql
SELECT lingjiaoxiao_pdf_strip_watermarks(pdf,
         '{"patterns":["Internal Review Only"]}'::jsonb)
FROM docs;
```

```text
ERROR:  22023: lingjiaoxiao: unknown option 'patterns' (did you mean 'watermark_patterns'?);
valid options: strip_marked_content, strip_ocg, strip_low_alpha, strip_diagonal_text,
strip_repeated_xobjects, watermark_patterns
```

**文件作業同事 小嵐**　15:08
我記得舊版的說明是要把關鍵字寫在 JSON 裡，所以才照著打。

**RustBoy**　15:08
舊版確實只能走 JSON，而且欄位名稱寫錯也不會提醒，這正是你遇到的狀況。0.2.0 一方面讓 JSON 寫錯時立刻報錯，一方面加上 `-p`，兩條路都能用。在資料庫裡呼叫函式時仍然使用 JSON，欄位名稱一樣要寫 `watermark_patterns`。

**文件作業同事 小嵐**　15:09
錯誤訊息直接寫了 did you mean 'watermark_patterns'。早點有這個提示就好了。

**謙哥**　15:10
工具安靜地做錯事，比大聲報錯更難查。把打錯的欄位名稱當場指出來，是這次 0.2.0 很實際的一個改進。

**RustBoy**　15:11
如果不想手寫 JSON，CLI 現在可以直接用 `-p` 帶關鍵字，而且可以重複寫好幾次。

```bash
lingjiaoxiao strip-watermarks weekly_report.pdf \
  -p "Internal Review Only" -o clean.pdf
```

**RustBoy**　15:13
至於橫式附表，0.2.0 只把真正斜角的文字當成斜向浮水印，剛好 90 度或 270 度的橫式表格會被保留，不必再手動關掉 `strip_diagonal_text`。跑完的結果如下。

```sql
SELECT octet_length(pdf) AS before_bytes,
       octet_length(lingjiaoxiao_pdf_strip_watermarks(pdf,
         '{"watermark_patterns":["Internal Review Only"]}'::jsonb)) AS after_bytes
FROM docs;
```

```text
 before_bytes | after_bytes
--------------+-------------
         5375 |        1978
```

```sql
SELECT lingjiaoxiao_pdf_detect_watermarks(
         lingjiaoxiao_pdf_strip_watermarks(pdf,
           '{"watermark_patterns":["Internal Review Only"]}'::jsonb))
FROM docs;
-- {"signals": [], "suspected": false, "signal_count": 0, "pages_affected": []}
```

{{< figure src="/images/novel/v020-qa/04_lingjiaoxiao_landscape_before.png" alt="合成週報 PDF 第 2 頁處理前，90 度橫式附表上有淡色 SAMPLE ONLY 浮水印與頁尾 Internal Review Only" caption="圖 QA-4　處理前的第 2 頁。90 度旋轉的 Exhibit A 每日營收橫式附表上，壓著透明度 0.15 的 SAMPLE ONLY，頁尾有 Internal Review Only - Not For Distribution。" >}}

{{< figure src="/images/novel/v020-qa/05_lingjiaoxiao_landscape_after.png" alt="合成週報 PDF 第 2 頁處理後，橫式附表完整保留，浮水印與頁尾字樣已移除" caption="圖 QA-5　以 lingjiaoxiao 0.2.0 加上 -p 處理後的第 2 頁。SAMPLE ONLY 與頁尾字樣都已消失，Exhibit A 的 7 天數字與 4 家門市合計 386,520、274,310、231,905、329,760 全部完整保留。檔案從 5,375 位元組縮為 1,978 位元組。" >}}

**文件作業同事 小嵐**　15:15
以前遇到橫式附表，我的做法是先把那幾頁拆出來，另外處理，最後再合併回去。一份文件常常要拆成 3 段。

**謙哥**　15:16
拆開再合併，除了多花時間，也容易弄錯頁序。比較好的方向是讓工具本身分得清楚：斜斜的字是浮水印，轉正 90 度的表格是內容。0.2.0 就是照這個方向修正，讓判斷回到工具裡，而不是靠使用者事先拆頁。

**文件作業同事 小嵐**　15:18
我用文字抽取比對過，處理後的檔案裡 DRAFT COPY、SAMPLE ONLY 和 Internal Review Only 都是 0 筆，第 2 頁的表格數字一個不少。第三張工單結案。

**謙哥**　15:19
如果資料夾裡有一整批同樣格式的 PDF，CLI 的 `batch strip-watermarks` 也支援 `-p`，做法和剛才照片批次一樣。

**值班工程師 老周**　15:20
剛剛 CLI 用錯 JSON 欄位時，離開狀態是多少。

**RustBoy**　15:20
離開狀態是 1，而且錯誤訊息和資料庫裡看到的完全相同，一樣會提示 did you mean 'watermark_patterns'。這對寫排程的人很重要，因為排程可以根據離開狀態判斷失敗，不會把沒有處理乾淨的檔案當成成功送出去。改用 `-p` 之後，離開狀態是 0。

**值班工程師 老周**　15:21
第 1 頁的情況也說一下吧，剛剛只看了第 2 頁的圖。

**RustBoy**　15:22
第 1 頁的 DRAFT COPY 是 45 度的斜向灰字，屬於預設就會清除的斜向浮水印。處理後第 1 頁的標題、4 家門市的訂單數與營收表格、頁碼都還在，斜字和頁尾字樣則不見了。兩頁的頁碼 Page 1 / 2 與 Page 2 / 2 也都保留著，因為它們不在關鍵字清單裡。

**文件作業同事 小嵐**　15:23
了解。關鍵字只放真正要刪的字樣，像頁碼這種每頁都有的內容就不要放進去，免得誤刪。

**謙哥**　15:24
對，關鍵字挑得越有特徵越好，太短或太常見的詞容易連帶刪到正文。

---

## 工單 4：亂碼 CSV 與週五的 Excel 週報

**財務分析師 小雨**　15:26
最後一張。門市系統每週匯出的 CSV 用 Excel 打開都是亂碼。另外主管要的週報是 Excel，要有 KPI、表格、長條圖，還要附上 TWQR 收款碼。每週我都要手動貼圖，兩週的版本也很難比對哪一格改了。

**財務分析師 小雨**　15:27
我們主管習慣在週五下午 5 點前收到週報。如果前面的 CSV 清理卡住，後面的圖表就只能全部往後延。所以我希望清理和產報表能接在一起，中間不要再經過人工轉檔。

**謙哥**　15:27
這正是把流程留在資料庫裡的好處。清理後的資料列可以直接成為下一條查詢的輸入，圖表、收款碼和活頁簿都從同一份資料長出來，中間少一次人工接手，就少一次出錯的機會。

**RustBoy**　15:28
亂碼先處理。我做了一份 120 位元組、Big5 編碼的合成 CSV，直接用 UTF-8 讀會失敗。`lingjiaoxiao_csv_clean` 會自動判斷編碼。

```sql
SELECT lingjiaoxiao_csv_clean(pg_read_binary_file('/tmp/weekly_big5.csv'));
```

```json
{
  "detected_encoding": "big5",
  "had_bom": false,
  "row_count": 4,
  "col_count": 4,
  "headers": ["門市", "訂單數", "營收", "退貨"],
  "clean_csv": "門市,訂單數,營收,退貨\n台北東門,1284,386520,17\n台中北屯,962,274310,11\n台南西門,845,231905,9\n高雄港灣,1107,329760,14\n"
}
```

**財務分析師 小雨**　15:29
亂碼的來源我查過，是門市系統在舊版 Windows 上匯出時，預設用了 Big5。每次都要先用記事本另存成 UTF-8，4 家門市就是 4 次。

**謙哥**　15:29
這種重複的人工步驟，最適合交給工具。自動判斷編碼之後，不管來源是 Big5、帶 BOM 的 UTF-8 還是 UTF-16，都能整理成一致的 UTF-8 結果。人只要看 `detected_encoding` 確認判斷是否合理就好。

**財務分析師 小雨**　15:30
`detected_encoding` 是 big5，4 列資料全部變回正常的繁體中文。CLI 的 `lingjiaoxiao csv-clean weekly_big5.csv` 也得到一模一樣的結果。

**謙哥**　15:31
重點是這一步不用先把 CSV 轉檔再匯入。`bytea` 欄位裡的原始位元組，直接在庫內判斷編碼、整理成乾淨的資料列，後面的報表就能接著用。

**RustBoy**　15:33
接著是週報。用一條 SQL，讓八色鳥畫長條圖、產 TWQR，再交給領角鴞組成有樣式的 Excel。

```sql
WITH imgs AS (
  SELECT baseniao_svg_to_png(baseniao_bar_svg(
           ARRAY['Taipei East','Taichung North','Tainan West','Kaohsiung Harbor'],
           ARRAY[386520, 274310, 231905, 329760],
           '{"title":"Qinghe Week 51 Revenue by Store (TWD)","x_label":"Store",
             "y_label":"Revenue","theme":"okabe_ito","width":720,"height":400}'::jsonb),
           2.0) AS chart_png,
         baseniao_twqr_png('004', '001234567890', 1222495, 'QH-W51',
           '{"size":300}') AS twqr_png
)
SELECT lingjiaoxiao_xlsx_compose('{
  "title": "Qinghe Weekly Report W51",
  "accent_color": "#0F766E",
  "sheets": [
    {"name": "週報總覽",
     "title": "青禾門市 第 51 週營收週報",
     "subtitle": "PostgreSQL 19.0 庫內直出",
     "kpis": [{"label": "門市數", "value": "4"},
              {"label": "訂單數", "value": "4,198"},
              {"label": "營收合計", "value": "1,222,495"}],
     "headers": ["門市", "訂單數", "營收", "退貨"],
     "rows": [["台北東門", 1284, 386520, 17], ["台中北屯", 962, 274310, 11],
              ["台南西門", 845, 231905, 9], ["高雄港灣", 1107, 329760, 14]],
     "images": [
       {"image_index": 0, "row": 12, "col": 0, "scale": 0.42, "alt_text": "Week 51 bar chart"},
       {"image_index": 1, "row": 31, "col": 0, "scale": 0.8,  "alt_text": "TWQR"}]},
    {"name": "每日明細",
     "title": "第 51 週每日營收",
     "headers": ["日期", "台北東門", "台中北屯", "台南西門", "高雄港灣"],
     "rows": [["Mon", 52310, 38420, 31205, 45180], ["Tue", 54870, 39115, 32640, 46905],
              ["Wed", 51205, 37980, 30870, 44330], ["Thu", 56940, 40260, 33515, 47210],
              ["Fri", 61380, 43705, 36220, 50845], ["Sat", 58120, 39860, 35410, 49070],
              ["Sun", 51695, 34970, 32045, 46220]]}
  ]
}'::jsonb, ARRAY[chart_png, twqr_png]) AS weekly_xlsx
FROM imgs;
```

```json
xlsx_bytes: 130897
{"sheet_count": 2, "sheet_names": ["週報總覽", "每日明細"], "total_cells": 69,
 "sheets": [{"name": "週報總覽", "rows": 11, "cols": 4, "non_empty_cells": 28},
            {"name": "每日明細", "rows": 9, "cols": 5, "non_empty_cells": 41}]}
```

**RustBoy**　15:36
把產出的 .xlsx 當成 ZIP 解開檢查，裡面有 `xl/media/image1.png`（117,068 位元組）和 `xl/media/image2.png`（4,623 位元組）。前者的 SHA-256 和八色鳥剛畫出來的長條圖完全相同，代表圖片是原樣嵌進去的。

{{< figure src="/images/novel/v020-qa/06_baseniao_weekly_chart.png" alt="八色鳥繪製的第 51 週 4 家門市營收長條圖，okabe_ito 配色" caption="圖 QA-6　嵌入 Excel 週報的八色鳥長條圖（okabe_ito，2 倍解析度 PNG，1,440 × 800，117,068 位元組）。台北東門 386,520 元最高，台南西門 231,905 元最低，台中北屯 274,310 元，高雄港灣 329,760 元。" >}}

**財務分析師 小雨**　15:37
KPI 卡上的數字，例如營收合計 1,222,495，是我要先算好再填進去嗎。

**RustBoy**　15:38
不用。既然報表是在資料庫裡產生，KPI 可以直接由查詢算出來，再用字串組合進 JSON。例如用 `sum` 算出 4 家門市的營收合計，用 `to_char` 加上千分位，就不會出現人工加總的誤差。這次的 1,222,495 就是 386,520、274,310、231,905 與 329,760 相加的結果。

**財務分析師 小雨**　15:39
我用試算表軟體打開，第 1 張工作表有標題色塊、3 張 KPI 卡和表格，下面是長條圖，再下面是 TWQR。第 2 張工作表是每日明細。圖的位置只要調整 `row`、`col` 和 `scale` 就能排好。

**謙哥**　15:40
這裡有個小提醒。剛剛 `0.2.0` 內嵌的 DejaVu Sans 不含中文字型，圖表上的文字建議先用英文或數字，工作表裡的中文標題與欄位則完全正常。

**財務分析師 小雨**　15:40
主管很習慣看中文標題和門市名稱，偶爾還會把台灣與大陸據點的簡體字報表放在一起比。如果圖表跟浮水印都能直接出中文，我們就不用另外換工具重畫了。

**RustBoy**　15:41
這件事剛好可以立刻補齊。我把 `baseniao` 升到 `0.2.1`，把內嵌字型換成子集化壓縮後的**更紗黑體 Mono（Sarasa Mono TC Regular + Bold）**，完整涵蓋 `U+4E00..U+9FFF` 共 20,992 個漢字、注音、假名與全形標點，SVG 標籤截斷也改成依 CJK 雙倍寬度計算，一樣零系統字型依賴。我直接在 PostgreSQL 19.0 跑兩張正體與簡體中文混排的實測圖給大家看。

```sql
-- 1. 正體中文 ＋ 简体中文混排長條圖
SELECT baseniao_svg_to_png(
         baseniao_bar_svg(
           ARRAY['台北總部','台中廠區','上海分部','深圳研发','高雄倉儲','北京运营'],
           ARRAY[148.5, 112.3, 136.0, 124.8, 95.6, 108.2]::float8[],
           '{"title":"八色鳥 v0.2.1 營運對照（正體中文 ＋ 简体中文）",
             "subtitle":"內嵌更紗黑體 Mono（20,992 漢字全收錄）— 台灣與大陸據點績效",
             "y_label":"季度產出（萬元）","theme":"pitta_nympha","show_values":true}'::jsonb
         ), 2.0);
```

{{< figure src="/images/novel/v020-qa/07_baseniao_v021_cjk_bar.png" alt="八色鳥 v0.2.1 正體中文與簡體中文混排長條圖實測" caption="圖 QA-7　PostgreSQL 19.0 以 baseniao 0.2.1 內嵌更紗黑體 Mono 直接輸出的繁簡中文混排長條圖（2 倍解析度 PNG，195 KiB）。主副標題、Y 軸直排標籤與 X 軸的台北總部、台中廠區、上海分部、深圳研发、高雄倉儲、北京运营皆清晰顯示，零方框。" >}}

```sql
-- 2. 中文折線圖 ＋ 繁簡中文斜向半透明浮水印
SELECT baseniao_img_watermark(
         baseniao_svg_to_png(
           baseniao_line_svg(
             ARRAY['1月','2月','3月','4月','5月','6月'],
             ARRAY[42.1, 58.4, 53.2, 71.8, 84.5, 96.3]::float8[],
             '{"title":"月度轉換率趨勢（繁體／简体實測）",
               "subtitle":"更紗黑體 Mono 中文標籤與斜向浮水印驗證",
               "x_label":"月份","y_label":"轉換率 %","theme":"washi"}'::jsonb
           ), 2.0),
         '內部機密 / 内部机密 2026',
         '{"position":"diagonal","opacity":0.28}'::jsonb);
```

{{< figure src="/images/novel/v020-qa/08_baseniao_v021_cjk_watermark.png" alt="八色鳥 v0.2.1 繁簡中文折線圖加上斜向中文浮水印" caption="圖 QA-8　PostgreSQL 19.0 以 baseniao 0.2.1 輸出的繁簡中文折線圖與斜向浮水印 PNG（245 KiB）。同一指令改用獨立 CLI 執行，輸出與 PG 19.0 的 SHA-256 100% 位元一致（7edc7dc78b72c38aed47bd5ff19bd95156be1b7b1673c577f5d5a18bb63737e4）。" >}}

**財務分析師 小雨**　15:41
繁體的「廠區、倉儲、轉換率」跟簡體的「研发、运营、内部机密」全部都正常出來了，連斜向浮水印也能直接打中文。

**謙哥**　15:41
字型一樣包在擴充和 CLI 裡面，裝到任何沒有中文字型的 Linux 伺服器上都能直接出圖，不會再遇到本機正常、上線變方框的老毛病。

**財務分析師 小雨**　15:41
每日明細那張工作表，之後如果要給門市主管另外使用，可以轉成 CSV 嗎。

**RustBoy**　15:41
可以。`lingjiaoxiao_xlsx_to_csv` 能把指定的工作表輸出成 UTF-8 的 CSV，CLI 也有同名的 `xlsx-to-csv`。如果一份週報分散在好幾個活頁簿裡，還可以用 `lingjiaoxiao_xlsx_merge` 合併成多工作表的檔案。這些都在同一套擴充裡，不必另外安裝試算表軟體。

**RustBoy**　15:42
最後是兩週版本的比對。我用 `lingjiaoxiao_xlsx_from_json` 各做一份第 51 週與第 52 週的活頁簿，再用 `lingjiaoxiao_xlsx_diff` 逐格比較。

```sql
SELECT lingjiaoxiao_xlsx_diff(w1, w2, '週報') FROM wk;
```

```json
{"identical": false,
 "summary": {"added": 0, "changed": 3, "removed": 0, "total_changes": 3},
 "changes": [
  {"cell": "A1", "old": "第 51 週", "new": "第 52 週", "kind": "changed"},
  {"cell": "A3", "old": 386520, "new": 394880, "kind": "changed"},
  {"cell": "B3", "old": 1284, "new": 1310, "kind": "changed"}]}
```

**財務分析師 小雨**　15:45
3 處變更，全部用 A1 座標標出來。A1 是標題週次，A3 是台北東門營收從 386,520 變成 394,880，B3 是訂單數從 1,284 變成 1,310。其他門市沒有變動，也就沒有出現在清單裡。

**值班工程師 老周**　15:46
差異比對如果遇到新增或刪除的列，也看得出來嗎。

**RustBoy**　15:46
可以。結果裡的 `summary` 分成 `added`、`changed`、`removed` 三類，這次是新增 0、變更 3、刪除 0。如果下週多了一家門市，就會出現在新增那一類，並標出對應的儲存格位置。

**謙哥**　15:47
以前要比對兩份 Excel，通常得開兩個視窗一格一格看。現在一份差異清單，就能直接附在週報後面。

**財務分析師 小雨**　15:49
第四張工單結案。

**值班工程師 老周**　15:51
Excel 這段如果每週都要產出，可以排程嗎。

**謙哥**　15:52
可以。既然整份週報是一條 SQL 的結果，就能交給資料庫既有的排程工具，每週五固定執行，把結果寫進一個 `bytea` 欄位，或由應用程式取出存成檔案。圖表資料直接來自資料表，不會有手動貼錯數字的問題。

**RustBoy**　15:53
如果週報資料是放在檔案裡，也可以用 CLI 的 `lingjiaoxiao xlsx-from-json` 先產生活頁簿，再用 `lingjiaoxiao xlsx-diff` 比對兩週差異。讀取內容則有 `xlsx-read` 和 `xlsx-to-csv`。

---

## 收尾：同一個下午

**RustBoy**　15:55
四張工單整理一下。照片的座標與重複圖，交給八色鳥的 EXIF 清除與 pHash。條碼、電子發票與 TWQR，也在八色鳥裡產生並往返解碼。PDF 的橫式附表與參數防呆，由領角鴞 0.2.0 處理。亂碼 CSV、Excel 週報與儲存格比對，則是兩套一起完成。

**謙哥**　15:57
四張工單看起來各不相同，背後是同一件事：資料不出庫，運算貼著資料跑。照片、條碼、PDF、CSV 和 Excel 都不必離開資料庫，就能變成可以交付的成品。

**RustBoy**　15:58
而同一套 Rust Core 也同步輸出了獨立 CLI，包含 `batch` 批次模式。不會寫 SQL 的門市同事，也能在自己的電腦上直接處理整個資料夾。

**值班工程師 老周**　15:59
如果有人想自己重跑今天的內容，需要準備什麼。

**RustBoy**　16:00
一個 PostgreSQL 19.0，安裝 `baseniao` 0.2.1 與 `lingjiaoxiao` 0.2.0 兩個擴充，或是下載兩個獨立 CLI。今天用到的樣本都可以自己產生：一張帶 EXIF 與 GPS 的照片、一份 2 頁的 PDF、一份 Big5 的 CSV。每個查詢都放在交易裡，並設定 60 秒的陳述式逾時與 256 MB 的暫存檔上限，避免不小心跑出太大的結果。

**門市營運 PM 小綠**　16:01
下午的照片已經清完座標，準備上公告。

**文件作業同事 小嵐**　16:02
橫式附表那份，這次完整留下來了。

**門市營運 PM 小綠**　16:03
今天最有收穫的是，原來照片、條碼、PDF 和 Excel 可以放在同一個思路下處理。以前我們以為每一種檔案都要找一套不同的工具。

**謙哥**　16:04
工具可以不同，思路最好一致。資料在哪裡，處理就在哪裡完成。需要離開資料庫的時候，再用同一套核心做出來的 CLI 接手，結果才會一致。

頻道在四點過後又恢復安靜。四張工單，一個下午，對話紀錄就留在串裡，誰需要都可以回頭照著跑一次。

---

### 延伸閱讀

- [第十五部：表裡長出來的顏色](/novel/baseniao-the-color-in-the-table/)
- [第十六部：紙背後的印記](/novel/lingjiaoxiao-marks-behind-the-paper/)
- [回到技術小說總覽](/novel/)
