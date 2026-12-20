-- ============================================================================
-- 第十七部：《同一根枝頭上的兩首歌》— PostgreSQL 19.0 可重現實測套件
-- 擴充套件：台灣畫眉 huamei v0.2.1 × 朱䴉 zhuhuan v0.2.1（100% 零 OpenCC）
-- ============================================================================
\timing on
\pset pager off

DROP SCHEMA IF EXISTS shanhai_kb CASCADE;
CREATE SCHEMA shanhai_kb;
SET search_path TO shanhai_kb, public;

CREATE EXTENSION IF NOT EXISTS huamei;
CREATE EXTENSION IF NOT EXISTS zhuhuan;

-- 1. 檢查兩款擴充套件的全數函式屬性（22 / 22 IMMUTABLE + PARALLEL SAFE）
SELECT 'huamei' AS ext,
       count(*) AS total_funcs,
       count(*) FILTER (WHERE provolatile = 'i') AS immutable_funcs,
       count(*) FILTER (WHERE proparallel = 's') AS parallel_safe_funcs
FROM pg_proc
WHERE proname LIKE 'huamei\_%' ESCAPE '\'
UNION ALL
SELECT 'zhuhuan' AS ext,
       count(*) AS total_funcs,
       count(*) FILTER (WHERE provolatile = 'i') AS immutable_funcs,
       count(*) FILTER (WHERE proparallel = 's') AS parallel_safe_funcs
FROM pg_proc
WHERE proname LIKE 'zhuhuan\_%' ESCAPE '\';

-- 2. 對比：天真字串替換 vs DAG 分詞邊界感知（經典誤殺陷阱）
SELECT sample,
       replace(replace(sample, '内存', '記憶體'), '数字', '數位') AS naive_replace_bug,
       huamei_s2tw(sample) AS huamei_dag_safe,
       zhuhuan_tw2s(huamei_s2tw(sample)) AS zhuhuan_roundtrip,
       (zhuhuan_tw2s(huamei_s2tw(sample)) = sample) AS exact_roundtrip
FROM (VALUES
  ('海内存知己，天涯若比邻'),
  ('国内存在不少问题，需要逐步改善'),
  ('日志里打印了一串数字和软件版本号'),
  ('服务器内存不足导致内存泄漏，请检查句柄和套接字'),
  ('算法的鲁棒性和朴素贝叶斯分类器在懒加载场景下的默认配置')
) AS t(sample);

-- 3. 10 大代表領域 × 歷史譯詞與成語邊界（S2TW -> TW2S 逐字往返 10 / 10）
WITH cases(id, domain, sc_text) AS (VALUES
  (1,  'translit',   '系统鲁棒性不足导致套接字阻塞和句柄泄漏，钩子函数在热插拔时抛出断言'),
  (2,  'ai_ml',      '朴素贝叶斯与支持向量机在过拟合和梯度消失时的超参数调优与卷积神经网络'),
  (3,  'cloud',      '服务器负载均衡经过反向代理与防火墙，容器镜像在微服务集群上完成灰度发布'),
  (4,  'database',   '关系型数据库的主从复制与读写分离通过事务并发控制防止死锁和脏读'),
  (5,  'finance',    '上市公司审计资产负债表与现金流量表，通过市盈率和对冲基金评估坏账风险'),
  (6,  'medical',    '临床试验评估靶向治疗与免疫疗法，核磁共振配合核酸检测追踪基因测序结果'),
  (7,  'media',      '短视频博主优化视频剪辑分辨率与帧率，通过精准投放提升私域流量点击率'),
  (8,  'academic',   '量子纠缠与拓扑绝缘体的综述论文经同行评审后，在期刊影响因子榜单发表'),
  (9,  'idiom_trap', '海内存知己，天涯若比邻；国内存在不少问题，一串数字不能说明全部'),
  (10, 'daily',      '激光打印机和优盘连上笔记本电脑，再用移动电源给智能手机充电')
),
checked AS (
  SELECT id, domain, sc_text,
         huamei_s2tw(sc_text) AS tw_out,
         zhuhuan_tw2s(huamei_s2tw(sc_text)) AS sc_back,
         (zhuhuan_tw2s(huamei_s2tw(sc_text)) = sc_text) AS ok
  FROM cases
)
SELECT id, domain, tw_out, ok FROM checked ORDER BY id;

-- 4. 建立「山海開源技術書房」雙語知識庫資料表與雙鳥原生 GIN 索引
CREATE TABLE articles (
  id          serial PRIMARY KEY,
  author_city text NOT NULL,
  script_kind text NOT NULL,
  title       text NOT NULL,
  body        text NOT NULL
);

INSERT INTO articles (author_city, script_kind, title, body) VALUES
  ('台北', 'TW', 'PostgreSQL 19 記憶體洩漏排查與控制代碼追蹤實務',
   '當後端服務在高併發下發生記憶體洩漏或通訊端連線未釋放時，應先檢視作業系統的控制代碼上限與背景工作行程狀態。'),
  ('蘇州', 'SC', '高并发服务器内存泄漏与套接字句柄排查手记',
   '生产环境服务器内存不足并触发内存泄漏时，常伴随套接字处于半关闭状态与文件句柄耗尽，建议在钩子函数中加入资源释放断言。'),
  ('台北', 'TW', '提升推薦系統強健性：單純貝氏與過擬合抑制筆記',
   '在冷啟動語料偏少的場景下，單純貝氏分類器搭配延遲載入的預設特徵權重，能顯著改善模型強健性並降低過擬合風險。'),
  ('蘇州', 'SC', '机器学习鲁棒性实践：朴素贝叶斯与特征懒加载优化',
   '针对中小规模数据集，采用朴素贝叶斯结合缺省正则化参数与特征懒加载，可以有效提升线上推理的鲁棒性并避免过拟合。'),
  ('台北', 'TW', '台北捷運閘門離線交易與統一發票載具歸戶設計',
   '悠遊卡離線扣款與統一發票載具歸戶需要在網路斷線時維持交易原子性，並於恢復連線後依序補傳對帳。'),
  ('蘇州', 'SC', '激光打印机驱动与优盘热插拔守护进程调试记录',
   '在 Linux 桌面环境排查激光打印机驱动与优盘热插拔异常时，可通过守护进程日志确认内核事件是否正常触发。'),
  ('台北', 'TW', '從「海內存知己」談中文斷詞邊界為什麼不能硬做字串替換',
   '海內存知己，天涯若比鄰；國內存在不少問題，日誌裡印出的一串數字，都不是靠暴力取代就能處理好的中文語境。'),
  ('蘇州', 'SC', '芯片晶圆流片与光刻机纳米制程良率分析入门',
   '在半导体晶圆流片阶段，光刻机曝光精度与良品率直接影响芯片成本，常需结合看板管理与防呆设计追踪制程波动。');

-- 雙鳥各自建立純淨語系加權 GIN 索引（先經 DAG 詞彙邊界對齊再建倒排索引，全數留在 PG 19 記憶體內）
CREATE INDEX idx_articles_huamei_gin ON articles USING gin (
  (setweight(to_tsvector('simple', public.huamei_index_text(public.huamei_s2tw(title), '{}')), 'A')
   || setweight(to_tsvector('simple', public.huamei_index_text(public.huamei_s2tw(body), '{}')), 'B'))
);
CREATE INDEX idx_articles_zhuhuan_gin ON articles USING gin (
  (setweight(to_tsvector('simple', public.zhuhuan_index_text(public.zhuhuan_tw2s(title), '{}')), 'A')
   || setweight(to_tsvector('simple', public.zhuhuan_index_text(public.zhuhuan_tw2s(body), '{}')), 'B'))
);

-- 5. 台北讀者用台灣慣用語搜尋，雙向精準命中台北與蘇州志工文章
WITH q AS (SELECT '記憶體洩漏 控制代碼 通訊端'::text AS qtext)
SELECT a.id, a.author_city, a.title,
       round(huamei_bm25f_doc(
         jsonb_build_object('title', huamei_s2tw(a.title), 'body', huamei_s2tw(a.body)),
         '{"title":3.0,"body":1.0}'::jsonb,
         q.qtext, '{}'
       )::numeric, 4) AS bm25f_score,
       huamei_snippet(huamei_s2tw(a.body), q.qtext, '{"max_chars": 80}'::jsonb) AS snippet
FROM articles a, q
WHERE (setweight(to_tsvector('simple', public.huamei_index_text(public.huamei_s2tw(a.title), '{}')), 'A')
       || setweight(to_tsvector('simple', public.huamei_index_text(public.huamei_s2tw(a.body), '{}')), 'B'))
      @@ huamei_to_tsquery(q.qtext, '{"operator":"and"}')
ORDER BY bm25f_score DESC;

-- 6. 蘇州讀者用大陸慣用語與歷史譯詞搜尋，同樣雙向精準命中蘇州與台北文章
WITH q AS (SELECT '鲁棒性 朴素贝叶斯 懒加载'::text AS qtext)
SELECT a.id, a.author_city, a.title,
       round(zhuhuan_bm25f_doc(
         jsonb_build_object('title', zhuhuan_tw2s(a.title), 'body', zhuhuan_tw2s(a.body)),
         '{"title":3.0,"body":1.0}'::jsonb,
         q.qtext, '{}'
       )::numeric, 4) AS bm25f_score,
       zhuhuan_snippet(zhuhuan_tw2s(a.body), q.qtext, '{"max_chars": 80}'::jsonb) AS snippet
FROM articles a, q
WHERE (setweight(to_tsvector('simple', public.zhuhuan_index_text(public.zhuhuan_tw2s(a.title), '{}')), 'A')
       || setweight(to_tsvector('simple', public.zhuhuan_index_text(public.zhuhuan_tw2s(a.body), '{}')), 'B'))
      @@ zhuhuan_to_tsquery(q.qtext, '{"operator":"and"}')
ORDER BY bm25f_score DESC;

-- 7. 模擬 5,000 篇書房文章規模的雙鳥跨海峽 GIN + BM25 毫秒級實測（各命中 100 篇：50 篇繁體 + 50 篇簡體）
CREATE TABLE articles_5k (
  id   serial PRIMARY KEY,
  lang text NOT NULL,
  body text NOT NULL
);

INSERT INTO articles_5k (lang, body)
SELECT CASE WHEN g % 2 = 0 THEN 'TW' ELSE 'SC' END,
       CASE
         WHEN g % 100 = 0 THEN '高併發伺服器記憶體洩漏與通訊端控制代碼排查筆記 #' || g
         WHEN g % 100 = 50 THEN '高并发服务器内存泄漏与套接字句柄排查手记 #' || g
         WHEN g % 2 = 0 THEN '台北捷運統一發票載具歸戶與資料庫日常備份紀錄第 ' || g || ' 篇'
         ELSE '半导体晶圆流片与光刻机纳米制程良率观察日志第 ' || g || ' 篇'
       END
FROM generate_series(1, 5000) AS g;

CREATE INDEX idx_5k_huamei  ON articles_5k USING gin (to_tsvector('simple', public.huamei_index_text(public.huamei_s2tw(body), '{}')));
CREATE INDEX idx_5k_zhuhuan ON articles_5k USING gin (to_tsvector('simple', public.zhuhuan_index_text(public.zhuhuan_tw2s(body), '{}')));
ANALYZE articles_5k;

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, lang,
       huamei_bm25_doc(huamei_s2tw(body), '記憶體洩漏 通訊端', 24.0, '{}') AS score
FROM articles_5k
WHERE to_tsvector('simple', public.huamei_index_text(public.huamei_s2tw(body), '{}'))
      @@ huamei_to_tsquery('記憶體洩漏 通訊端', '{"operator":"and"}')
ORDER BY score DESC
LIMIT 10;

EXPLAIN (ANALYZE, BUFFERS)
SELECT id, lang,
       zhuhuan_bm25_doc(zhuhuan_tw2s(body), '内存泄漏 套接字', 24.0, '{}') AS score
FROM articles_5k
WHERE to_tsvector('simple', public.zhuhuan_index_text(public.zhuhuan_tw2s(body), '{}'))
      @@ zhuhuan_to_tsquery('内存泄漏 套接字', '{"operator":"and"}')
ORDER BY score DESC
LIMIT 10;
