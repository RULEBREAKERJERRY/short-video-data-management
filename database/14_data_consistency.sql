-- 在 07 和 09 后各执行一次。只读检查，演示用户可能没有完整历史，单独排除。
USE short_video;

-- 全库物理行数与 09 的汇总口径一致，事件单列，不重复计入关系。
SELECT (SELECT COUNT(*) FROM users) AS users,
       (SELECT COUNT(*) FROM videos) AS videos,
       (SELECT COUNT(*) FROM play_records) AS plays,
       (SELECT COUNT(*) FROM video_likes) AS likes,
       (SELECT COUNT(*) FROM video_favorites) AS favorites,
       (SELECT COUNT(*) FROM share_records) AS shares,
       (SELECT COUNT(*) FROM comments) AS comments,
       (SELECT COUNT(*) FROM follow_relations) AS follows,
       (SELECT COUNT(*) FROM like_events) AS like_events,
       (SELECT COUNT(*) FROM favorite_events) AS favorite_events,
       (SELECT COUNT(*) FROM follow_events) AS follow_events;

-- 统一三种关系的参与方、动作和时间，按操作发起人所属批次核验。
WITH actors AS (
    SELECT id, CASE WHEN username REGEXP '^perf2_' THEN '09' ELSE '07' END AS batch
    FROM users WHERE username REGEXP '^(perf_user_[0-9]{3}|perf2_user_[0-9]{4})$'
), relations AS (
    SELECT 'like' AS kind, user_id AS actor, video_id AS target_id, liked_at AS since_at FROM video_likes
    UNION ALL SELECT 'favorite', user_id, video_id, favorited_at FROM video_favorites
    UNION ALL SELECT 'follow', follower_id, followed_id, followed_at FROM follow_relations
), history AS (
    SELECT 'like' AS kind, user_id AS actor, video_id AS target_id, id, occurred_at, event_type = 'LIKE' AS active_now FROM like_events
    UNION ALL SELECT 'favorite', user_id, video_id, id, occurred_at, event_type = 'FAVORITE' FROM favorite_events
    UNION ALL SELECT 'follow', follower_id, followed_id, id, occurred_at, event_type = 'FOLLOW' FROM follow_events
), ordered_events AS (
    -- 同毫秒按事件编号排序。初始状态为未建立，首次取消也属于异常。
    SELECT h.*,
           LAG(active_now, 1, 0) OVER (
               PARTITION BY kind, actor, target_id ORDER BY occurred_at, id
           ) AS previous_state,
           ROW_NUMBER() OVER (
               PARTITION BY kind, actor, target_id ORDER BY occurred_at DESC, id DESC
           ) AS rn
    FROM history h
), facts AS (
    -- 合并两侧所有键，避免内连接漏掉只有事件或只有当前关系的组合。
    SELECT kind, actor, target_id, 1 AS rel, since_at, 0 AS evt,
           0 AS invalid_step, 0 AS last_active, NULL AS last_time
    FROM relations
    UNION ALL
    SELECT kind, actor, target_id, 0, NULL, 1, active_now = previous_state,
           CASE WHEN rn = 1 THEN active_now ELSE 0 END,
           CASE WHEN rn = 1 THEN occurred_at END
    FROM ordered_events
), pairs AS (
    -- 同一组合只有最新事件决定当前状态，较早事件仅用于检查状态转换。
    -- 已取消的组合允许没有当前行；最后一次建立仍有效时核对建立时间。
    SELECT batch, kind, actor, target_id, SUM(rel) AS current_n, SUM(evt) AS event_n,
           SUM(invalid_step) AS bad_steps, MAX(last_active) AS latest,
           MAX(since_at) AS current_time_value, MAX(last_time) AS event_time_value
    FROM facts JOIN actors ON actors.id = facts.actor
    GROUP BY batch, kind, actor, target_id
)
-- 每批应有三行。前两列数量须对照手册，后五列异常数均应为零。
SELECT batch, kind, SUM(current_n) AS relation_count, SUM(event_n) AS event_count,
       SUM(current_n > 1) AS duplicate_pairs,
       SUM(bad_steps) AS invalid_transitions,
       SUM(current_n <> latest) AS state_mismatches,
       SUM(current_n = 1 AND latest = 1 AND current_time_value <> event_time_value) AS time_mismatches,
       SUM(kind = 'follow' AND actor = target_id) AS self_follows
FROM pairs
GROUP BY batch, kind
ORDER BY batch, kind;
