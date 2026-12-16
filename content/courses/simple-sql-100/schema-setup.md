---
title: "簡單 100 道｜書店範例資料"
date: 2026-12-16T20:50:00+08:00
weight: 0
description: "《簡單 100 道》使用的書店範例資料：分類、書籍、訂單三張表，以及建立這些資料的 SQL。"
---

《簡單 100 道》全部題目都用同一家書店。先連到自己的練習資料庫，再執行下面的腳本。

[下載 bookstore-schema.sql](/files/simple-sql-100/bookstore-schema.sql)

![分類、書籍、訂單三張表](/images/courses/simple-sql-100/ch01-00-三張表.png)

- `categories` 分類，5 列。`parent_id` 是上層分類的編號，沒有上層時是空值。
- `books` 書籍，12 列。`category_id` 對到分類。`list_price` 和 `translator` 有幾格是空值。
- `orders` 訂單，14 列。`book_id` 對到書籍。`coupon` 沒有使用優惠時是空值。

空值表示這一格沒有填，不是數字 0，也不是空白文字。

```sql
-- 簡單 100 道：書店範例資料
-- 請先連到自己的練習資料庫，再執行這份腳本。
BEGIN;
SET LOCAL statement_timeout = '30s';
SET LOCAL temp_file_limit = '64MB';

DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS books;
DROP TABLE IF EXISTS categories;

CREATE TABLE categories (
  category_id integer PRIMARY KEY,
  category_name text NOT NULL,
  parent_id integer REFERENCES categories (category_id)
);

CREATE TABLE books (
  book_id integer PRIMARY KEY,
  title text NOT NULL,
  author text NOT NULL,
  category_id integer NOT NULL REFERENCES categories (category_id),
  price numeric(8,2) NOT NULL,
  list_price numeric(8,2),
  published_on date,
  stock integer NOT NULL,
  translator text
);

CREATE TABLE orders (
  order_id integer PRIMARY KEY,
  book_id integer NOT NULL REFERENCES books (book_id),
  customer text NOT NULL,
  qty integer NOT NULL,
  ordered_on date NOT NULL,
  coupon text
);

INSERT INTO categories (category_id, category_name, parent_id) VALUES
  (1, '文學', NULL),
  (2, '小說', 1),
  (3, '科普', NULL),
  (4, '童書', NULL),
  (5, '繪本', 4);

INSERT INTO books (book_id, title, author, category_id, price, list_price, published_on, stock, translator) VALUES
  (1,  '小王子',         '聖修伯里', 5, 280, 320,  '2015-06-12',  8, '周克希'),
  (2,  '夏日練習曲',     '林書宇',   2, 350, 350,  '2021-08-03',  3, NULL),
  (3,  '海邊的卡夫卡',   '村上春樹', 2, 420, 480,  '2013-01-15',  0, '賴明珠'),
  (4,  '時間簡史',       '霍金',     3, 380, 420,  '2010-11-20',  6, '許明賢'),
  (5,  '昆蟲記',         '法布爾',   3, 300, NULL, '2016-04-02',  4, '陳筱卿'),
  (6,  '月亮與六便士',   '毛姆',     2, 320, 360,  '2019-09-09',  5, '傅惟慈'),
  (7,  '好餓的毛毛蟲',   '艾瑞卡爾', 5, 260, 260,  '2012-02-14', 10, '上誼'),
  (8,  '窗邊的小豆豆',   '黑柳徹子', 4, 340, 380,  '2018-07-01',  2, '趙玉皎'),
  (9,  '人類簡史',       '哈拉瑞',   3, 450, 520,  '2020-05-18',  7, '林俊宏'),
  (10, '老人與海',       '海明威',   2, 250, 280,  '2014-10-10',  1, NULL),
  (11, '台灣小吃筆記',   '林美華',   3, 290, 290,  '2022-03-08',  9, NULL),
  (12, '晚安故事',       '王小明',   4, 220, NULL, '2023-12-01',  0, NULL);

INSERT INTO orders (order_id, book_id, customer, qty, ordered_on, coupon) VALUES
  (1,  1, '阿美', 2, '2026-01-05', NULL),
  (2,  3, '志明', 1, '2026-01-06', '新年'),
  (3,  2, '阿美', 1, '2026-01-08', NULL),
  (4,  4, '小華', 3, '2026-02-01', NULL),
  (5,  1, '志明', 1, '2026-02-03', '會員'),
  (6,  6, '小華', 2, '2026-02-14', NULL),
  (7,  9, '阿美', 1, '2026-03-01', NULL),
  (8,  7, '春嬌', 4, '2026-03-02', '兒童節'),
  (9,  3, '志明', 2, '2026-03-20', NULL),
  (10, 8, '小華', 1, '2026-04-04', NULL),
  (11, 2, '春嬌', 1, '2026-04-18', NULL),
  (12, 4, '阿美', 1, '2026-05-01', '會員'),
  (13, 6, '志明', 1, '2026-05-09', NULL),
  (14, 1, '小華', 2, '2026-06-01', NULL);

COMMIT;

```

[回到課程首頁](/courses/simple-sql-100/)　｜　[第 1 章](/courses/simple-sql-100/ch01/)
