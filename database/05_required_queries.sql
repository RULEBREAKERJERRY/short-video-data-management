SET NAMES utf8mb4;
USE short_video;

-- 参数示例；实际运行时可按需修改。
SET @user_id = (SELECT id FROM users WHERE username = '像素罐头');
SET @video_id = (SELECT video_id FROM play_records WHERE request_id = 'seed-play-1');
-- 共用一个毫秒级截止时刻。时间区间含起点、不含终点，近七天按今天和前六个自然日计算。
SET @end_time = NOW(3);
SET @start_time = DATE_SUB(@end_time, INTERVAL 30 DAY);
SET @week_start = DATE_SUB(DATE(@end_time), INTERVAL 6 DAY);

-- 1. 先按各自的发生时间筛选，再统一关联作品和作者。评论发表与删除是两次行为。
WITH behavior_detail AS (
    SELECT 'PLAY' AS behavior_type, id AS event_id, video_id, started_at AS occurred_at, NULL AS detail
    FROM play_records
    WHERE user_id = @user_id AND started_at >= @start_time AND started_at < @end_time
    UNION ALL
    SELECT event_type, id, video_id, occurred_at, NULL
    FROM like_events
    WHERE user_id = @user_id AND occurred_at >= @start_time AND occurred_at < @end_time
    UNION ALL
    SELECT event_type, id, video_id, occurred_at, NULL
    FROM favorite_events
    WHERE user_id = @user_id AND occurred_at >= @start_time AND occurred_at < @end_time
    UNION ALL
    SELECT 'SHARE', id, video_id, shared_at, NULL
    FROM share_records
    WHERE user_id = @user_id AND shared_at >= @start_time AND shared_at < @end_time
    UNION ALL
    SELECT 'COMMENT', id, video_id, created_at, content
    FROM comments
    WHERE user_id = @user_id AND created_at >= @start_time AND created_at < @end_time
    UNION ALL
    SELECT 'COMMENT_DELETE', id, video_id, deleted_at, content
    FROM comments
    WHERE user_id = @user_id AND is_deleted = TRUE
      AND deleted_at >= @start_time AND deleted_at < @end_time
)
SELECT b.behavior_type, b.video_id, v.title AS video_title, u.nickname AS author_name,
       b.occurred_at, b.detail
FROM behavior_detail b
JOIN videos v ON v.id = b.video_id
JOIN users u ON u.id = v.author_id
ORDER BY b.occurred_at DESC, b.behavior_type, b.event_id DESC;

-- 2. 指定视频的当前与累计统计。
SELECT v.id, v.title, s.current_like_count, s.current_favorite_count,
       s.valid_comment_count, s.play_count, s.share_count, s.unique_viewer_count
FROM videos v
JOIN v_video_statistics s ON s.video_id = v.id
WHERE v.id = @video_id;

-- 3. 时间范围内播放量最高的三个未删除视频。
SELECT v.id, v.title, COUNT(p.id) AS play_count
FROM videos v
LEFT JOIN play_records p
  ON p.video_id = v.id AND p.started_at >= @start_time AND p.started_at < @end_time
WHERE v.status = 'PUBLISHED'
GROUP BY v.id, v.title
ORDER BY play_count DESC, v.id ASC
LIMIT 3;

-- 4. 每日播放量与去重观看用户数。
SELECT DATE(started_at) AS play_date,
       COUNT(*) AS play_count,
       COUNT(DISTINCT user_id) AS unique_viewer_count
FROM play_records
WHERE started_at >= @start_time AND started_at < @end_time
GROUP BY DATE(started_at)
ORDER BY play_date;

-- 5. 近七天至少在三个不同日期观看过视频的用户。
SELECT u.id, u.username, u.nickname, COUNT(DISTINCT DATE(p.started_at)) AS watched_days
FROM users u
JOIN play_records p ON p.user_id = u.id
WHERE p.started_at >= @week_start AND p.started_at < @end_time
GROUP BY u.id, u.username, u.nickname
HAVING COUNT(DISTINCT DATE(p.started_at)) >= 3
ORDER BY watched_days DESC, u.id;

-- 6. 各作者近七天发布量，以及这些视频在该时间范围内的播放量；包含已删除作品。
SELECT u.id AS author_id, u.nickname,
       COUNT(DISTINCT v.id) AS published_video_count,
       COUNT(p.id) AS play_count
FROM users u
LEFT JOIN videos v
  ON v.author_id = u.id AND v.published_at >= @week_start AND v.published_at < @end_time
LEFT JOIN play_records p
  ON p.video_id = v.id AND p.started_at >= @week_start AND p.started_at < @end_time
GROUP BY u.id, u.nickname
ORDER BY published_video_count DESC, u.id;

