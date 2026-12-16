-- =============================================================================
-- 09_scale_experiment.sql
-- 规模扩展实验数据（对应需求 2.3-4「提高实验」）
--   1000 个用户、5000 条视频元数据、合计 10 万条以上播放与互动记录
--
-- 与 07_generate_test_data.sql 的区别：
--   07 用 WHILE 循环逐行插入，适合小规模、可读性好；
--   09 用递归 CTE 集合插入，10 万行只需数秒，并且顺带演示 CTE 的用法。
--
-- 执行前提：已执行 01~04，且 07 已生成过 1 万条基线数据（可共存）。
-- 幂等：重复执行会先清理 perf2_ 前缀的规模数据再重建。
-- =============================================================================
USE short_video;

SET SESSION cte_max_recursion_depth = 300000;

-- 清理、造数和事件写入一起提交。须在独立实例以批处理运行，遇错断开连接回滚。
START TRANSACTION;

-- ---------------------------------------------------------------- 清理旧数据
-- 注意：当前关系表 video_likes / video_favorites 必须先删，
-- 否则外键 fk_*_current_video 会阻止后面删除 videos 行。
DELETE l FROM video_likes l JOIN users u ON u.id = l.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE f FROM video_favorites f JOIN users u ON u.id = f.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE p FROM play_records p JOIN users u ON u.id = p.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE s FROM share_records s JOIN users u ON u.id = s.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE le FROM like_events le JOIN users u ON u.id = le.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE fe FROM favorite_events fe JOIN users u ON u.id = fe.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE c FROM comments c JOIN users u ON u.id = c.user_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE fr FROM follow_relations fr JOIN users u ON u.id = fr.follower_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE fo FROM follow_events fo JOIN users u ON u.id = fo.follower_id WHERE u.username LIKE 'perf2\_user\_%';
DELETE FROM videos WHERE title LIKE '规模测试视频%';
DELETE FROM users WHERE username LIKE 'perf2\_user\_%';

-- ---------------------------------------------------------------- 用户 1000
INSERT INTO users(username, password_hash, nickname, bio, role)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 1000)
SELECT CONCAT('perf2_user_', LPAD(n, 4, '0')),
       '$2a$10$Fl.ir1bX0.4hVtSFwXSkhuwzrK0EZQdI5dud1MpEwpDz6SFpmHRCi',
       CONCAT('规模用户', n), '规模扩展实验账号', 'USER'
FROM seq;

SET @user_base = (SELECT MIN(id) FROM users WHERE username LIKE 'perf2\_user\_%');
SET @cat_base = (SELECT MIN(id) FROM video_categories);
SET @cat_count = (SELECT COUNT(*) FROM video_categories);

-- ---------------------------------------------------------------- 视频 5000
INSERT INTO videos(author_id, category_id, title, description, file_path, published_at)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 5000)
SELECT @user_base + (n - 1) % 1000,
       -- 分类轮转，保证每个分类都有数据，否则「分类内 Top3」这类查询只有一行可看。
       @cat_base + (n - 1) % @cat_count,
       CONCAT('规模测试视频', LPAD(n, 5, '0')),
       '规模扩展实验生成',
       ELT(((n - 1) % 8) * 2 + (FLOOR((n - 1) / 8) % 2) + 1,
           '/media/videos/life-drinking-cat.webm',          '/media/videos/life-rainy-window.webm',
           '/media/videos/food-fried-rice.webm',            '/media/videos/food-czech-goulash.webm',
           '/media/videos/travel-cloudy-beach.webm',        '/media/videos/travel-helsinki-tram.webm',
           '/media/videos/knowledge-blocked-pendulum.webm', '/media/videos/knowledge-newtons-cradle.webm',
           '/media/videos/tech-nasa-crew1.webm',            '/media/videos/tech-robot-catching.webm',
           '/media/videos/music-cave-flute.webm',           '/media/videos/music-digital-handpan.webm',
           '/media/videos/sports-badminton.webm',           '/media/videos/sports-table-tennis.webm',
           '/media/videos/other-origami-icosahedron.webm',  '/media/videos/other-pottery-wheel.webm'
       ),
       DATE_SUB(NOW(), INTERVAL (n % 90) DAY)
FROM seq;

SET @video_base = (SELECT MIN(id) FROM videos WHERE title LIKE '规模测试视频%');

-- ---------------------------------------------------------------- 播放 80000
INSERT INTO play_records(user_id, video_id, started_at, request_id)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 80000)
SELECT @user_base + (n - 1) % 1000,
       @video_base + (n * 37) % 5000,
       DATE_SUB(NOW(), INTERVAL (n % 30) DAY) - INTERVAL (n % 86400) SECOND,
       CONCAT('perf2-play-', n)
FROM seq;

-- ---------------------------------------------------------------- 点赞 8000（当前关系 + 历史事件）
-- 每轮覆盖 1000 名用户，固定用户的目标作品逐轮偏移一位。
-- 仅模拟首次建立关系，重复组合应直接报错，避免静默丢失样本。
INSERT INTO video_likes(user_id, video_id, liked_at)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 8000)
SELECT @user_base + MOD(n - 1, 1000),
       @video_base + MOD(MOD(n - 1, 1000) * 41 + FLOOR((n - 1) / 1000), 5000),
       DATE_SUB(NOW(), INTERVAL (n % 30) DAY)
FROM seq;

-- 从本批实际关系复制时间和双方编号，避免独立生成事件造成偏差。
INSERT INTO like_events(user_id, video_id, event_type, occurred_at, request_id)
SELECT user_id, video_id, 'LIKE', liked_at,
       CONCAT('perf2-like-', user_id, '-', video_id)
FROM video_likes
WHERE user_id BETWEEN @user_base AND @user_base + 999
  AND video_id BETWEEN @video_base AND @video_base + 4999;

-- ---------------------------------------------------------------- 收藏 6000
-- 每轮覆盖 1000 名用户，固定用户的目标作品逐轮偏移一位。
-- 仅模拟首次建立关系，重复组合应直接报错，避免静默丢失样本。
INSERT INTO video_favorites(user_id, video_id, favorited_at)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 6000)
SELECT @user_base + MOD(n - 1, 1000),
       @video_base + MOD(MOD(n - 1, 1000) * 53 + FLOOR((n - 1) / 1000), 5000),
       DATE_SUB(NOW(), INTERVAL (n % 30) DAY)
FROM seq;

-- 从本批实际关系复制时间和双方编号，避免独立生成事件造成偏差。
INSERT INTO favorite_events(user_id, video_id, event_type, occurred_at, request_id)
SELECT user_id, video_id, 'FAVORITE', favorited_at,
       CONCAT('perf2-favorite-', user_id, '-', video_id)
FROM video_favorites
WHERE user_id BETWEEN @user_base AND @user_base + 999
  AND video_id BETWEEN @video_base AND @video_base + 4999;

-- ---------------------------------------------------------------- 转发 4000
INSERT IGNORE INTO share_records(user_id, video_id, shared_at, request_id)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 4000)
SELECT @user_base + (n - 1) % 1000,
       @video_base + (n * 59) % 5000,
       DATE_SUB(NOW(), INTERVAL (n % 30) DAY),
       CONCAT('perf2-share-', n)
FROM seq;

-- ---------------------------------------------------------------- 评论 4000（含 10% 逻辑删除）
INSERT INTO comments(user_id, video_id, content, created_at, is_deleted, deleted_at)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 4000)
SELECT @user_base + (n - 1) % 1000,
       @video_base + (n * 61) % 5000,
       CONCAT('规模测试评论内容 ', n),
       DATE_SUB(NOW(), INTERVAL (n % 30) DAY),
       (n % 10 = 0),
       IF(n % 10 = 0, DATE_SUB(NOW(), INTERVAL (n % 30) DAY) + INTERVAL 1 HOUR, NULL)
FROM seq;

-- ---------------------------------------------------------------- 关注候选 3000
-- 关注图刻意造成「有中心、但不完全是星型」的形状：
--   2/3 的关注指向 20 个核心用户 —— 保证任意两个用户之间都有共同关注；
--   1/3 的关注指向 1000 人里的随机对象 —— 保证二度关注里会出现非中心的人。
-- 若所有关注都指向同一批核心用户，二度关注会被 NOT EXISTS 过滤成空集。
INSERT IGNORE INTO follow_relations(follower_id, followed_id, followed_at)
WITH RECURSIVE seq(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM seq WHERE n < 3000),
edges AS (
    SELECT n,
           @user_base + (n - 1) % 1000 AS follower_id,
           @user_base + IF(MOD(n, 3) = 0,
                           MOD(n * 13, 1000),
                           1 + MOD(n * 7 + FLOOR((n - 1) / 1000) * 13, 20)) AS followed_id
    FROM seq
)
SELECT follower_id, followed_id, DATE_SUB(NOW(), INTERVAL (n % 60) DAY)
FROM edges
WHERE follower_id <> followed_id;

-- 只为去重、排除自关注后的实际关系追加事件。
INSERT INTO follow_events(follower_id, followed_id, event_type, occurred_at, request_id)
SELECT follower_id, followed_id, 'FOLLOW', followed_at,
       CONCAT('perf2-follow-', follower_id, '-', followed_id)
FROM follow_relations
WHERE follower_id BETWEEN @user_base AND @user_base + 999
  AND followed_id BETWEEN @user_base AND @user_base + 999;

-- ANALYZE TABLE 前显式提交，计数按当前关系和作品行为明细统计。
COMMIT;

ANALYZE TABLE users, videos, play_records, video_likes, video_favorites,
              like_events, favorite_events, share_records, comments, follow_relations;

SELECT (SELECT COUNT(*) FROM users) AS users,
       (SELECT COUNT(*) FROM videos) AS videos,
       (SELECT COUNT(*) FROM play_records) AS plays,
       (SELECT COUNT(*) FROM video_likes) AS likes,
       (SELECT COUNT(*) FROM video_favorites) AS favorites,
       (SELECT COUNT(*) FROM share_records) AS shares,
       (SELECT COUNT(*) FROM comments) AS comments,
       (SELECT COUNT(*) FROM follow_relations) AS follows,
       (SELECT COUNT(*) FROM play_records) + (SELECT COUNT(*) FROM video_likes)
         + (SELECT COUNT(*) FROM video_favorites) + (SELECT COUNT(*) FROM share_records)
         + (SELECT COUNT(*) FROM comments) AS interaction_total;
