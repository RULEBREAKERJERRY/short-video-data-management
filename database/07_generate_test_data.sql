USE short_video;

DROP PROCEDURE IF EXISTS generate_performance_data;
DELIMITER $$
CREATE PROCEDURE generate_performance_data()
BEGIN
    DECLARE i INT DEFAULT 1;
    DECLARE uid BIGINT UNSIGNED;
    DECLARE vid BIGINT UNSIGNED;
    DECLARE default_category_id BIGINT UNSIGNED;
    DECLARE category_count INT DEFAULT 1;

    -- 任一事件写入失败时回滚本批数据，向调用方保留错误原因。
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    SELECT MIN(id), COUNT(*) INTO default_category_id, category_count FROM video_categories;

    WHILE i <= 100 DO
        INSERT INTO users(username, password_hash, nickname, bio, role)
        VALUES (
          CONCAT('perf_user_', LPAD(i, 3, '0')),
          '$2a$10$Fl.ir1bX0.4hVtSFwXSkhuwzrK0EZQdI5dud1MpEwpDz6SFpmHRCi',
          CONCAT('性能用户', i), '批量性能测试账号', 'USER'
        ) ON DUPLICATE KEY UPDATE nickname = VALUES(nickname);
        SET i = i + 1;
    END WHILE;

    SET i = 1;
    WHILE i <= 500 DO
        IF NOT EXISTS (SELECT 1 FROM videos WHERE title = CONCAT('性能测试视频', LPAD(i, 4, '0'))) THEN
            SELECT id INTO uid FROM users
            WHERE username = CONCAT('perf_user_', LPAD(MOD(i - 1, 100) + 1, 3, '0'));
            -- 分类轮转，并按分类匹配真实本地演示视频，保证性能测试视频也可播放与抽帧。
            INSERT INTO videos(author_id, category_id, title, description, file_path, published_at)
            VALUES (
                uid,
                default_category_id + (i - 1) % category_count,
                CONCAT('性能测试视频', LPAD(i, 4, '0')),
                '由可重复运行脚本生成',
                ELT(((i - 1) % 8) * 2 + (FLOOR((i - 1) / 8) % 2) + 1,
                    '/media/videos/life-drinking-cat.webm',       '/media/videos/life-rainy-window.webm',
                    '/media/videos/food-fried-rice.webm',         '/media/videos/food-czech-goulash.webm',
                    '/media/videos/travel-cloudy-beach.webm',     '/media/videos/travel-helsinki-tram.webm',
                    '/media/videos/knowledge-blocked-pendulum.webm', '/media/videos/knowledge-newtons-cradle.webm',
                    '/media/videos/tech-nasa-crew1.webm',         '/media/videos/tech-robot-catching.webm',
                    '/media/videos/music-cave-flute.webm',        '/media/videos/music-digital-handpan.webm',
                    '/media/videos/sports-badminton.webm',        '/media/videos/sports-table-tennis.webm',
                    '/media/videos/other-origami-icosahedron.webm', '/media/videos/other-pottery-wheel.webm'
                ),
                DATE_SUB(NOW(), INTERVAL MOD(i, 30) DAY)
            );
        END IF;
        SET i = i + 1;
    END WHILE;

    UPDATE videos
    SET file_path = ELT((id % 18) + 1,
        '/media/videos/life-drinking-cat.webm',          '/media/videos/life-rainy-window.webm',
        '/media/videos/food-fried-rice.webm',            '/media/videos/food-czech-goulash.webm',
        '/media/videos/travel-cloudy-beach.webm',        '/media/videos/travel-helsinki-tram.webm',
        '/media/videos/knowledge-blocked-pendulum.webm', '/media/videos/knowledge-newtons-cradle.webm',
        '/media/videos/tech-nasa-crew1.webm',            '/media/videos/tech-robot-catching.webm',
        '/media/videos/music-cave-flute.webm',           '/media/videos/music-digital-handpan.webm',
        '/media/videos/sports-badminton.webm',           '/media/videos/sports-table-tennis.webm',
        '/media/videos/other-origami-icosahedron.webm',  '/media/videos/other-pottery-wheel.webm',
        '/media/videos/other-eraser-stop-motion.webm',   '/media/videos/other-domino-stairs.webm'
    )
    WHERE file_path = '/samples/performance.mp4';

    -- 用序号映射实际主键，避免演示数据的自增空洞影响关联。
    DROP TEMPORARY TABLE IF EXISTS perf_users;
    DROP TEMPORARY TABLE IF EXISTS perf_videos;
    CREATE TEMPORARY TABLE perf_users(seq INT PRIMARY KEY, id BIGINT UNSIGNED NOT NULL);
    CREATE TEMPORARY TABLE perf_videos(seq INT PRIMARY KEY, id BIGINT UNSIGNED NOT NULL);
    INSERT INTO perf_users
      SELECT CAST(RIGHT(username, 3) AS UNSIGNED), id FROM users WHERE username LIKE 'perf_user\_%';
    SET i = 1;
    WHILE i <= 500 DO
        SELECT id INTO vid FROM videos WHERE title = CONCAT('性能测试视频', LPAD(i, 4, '0')) LIMIT 1;
        INSERT INTO perf_videos VALUES (i, vid);
        SET i = i + 1;
    END WHILE;

    SET i = 1;
    -- 每个基线用户恰好分配 70 次播放，扩容时保留同一批记录。
    WHILE i <= 7000 DO
        SELECT id INTO uid FROM perf_users WHERE seq = MOD(i - 1, 100) + 1;
        SELECT id INTO vid FROM perf_videos WHERE seq = MOD(i * 37 - 1, 500) + 1;
        -- 时间分布：同一用户的第 k 条记录间隔 100，若直接用 MOD(i,30) 计算天数，
        -- 步长 100 与 30 的最大公约数为 10，用户只会落在 3 个日期上，
        -- 导致「近七天至少三天观看」一类查询恒为空集。
        -- 改用 MOD(i * 7 + FLOOR(i / 100), 30)，步长与 30 互质，可覆盖 30 天。
        INSERT IGNORE INTO play_records(user_id, video_id, started_at, request_id)
        VALUES (uid, vid, DATE_SUB(NOW(), INTERVAL MOD(i * 7 + FLOOR(i / 100), 30) DAY),
                CONCAT('perf-play-', i));
        SET i = i + 1;
    END WHILE;

    SET i = 1;
    WHILE i <= 1000 DO
        SELECT id INTO uid FROM perf_users WHERE seq = MOD(i - 1, 100) + 1;
        SELECT id INTO vid FROM perf_videos WHERE seq = MOD(i * 41 - 1, 500) + 1;
        -- 同一组合允许多次转发，重跑由请求编号去重。
        INSERT IGNORE INTO share_records(user_id, video_id, shared_at, request_id)
        VALUES (uid, vid, DATE_SUB(NOW(), INTERVAL MOD(i, 30) DAY), CONCAT('perf-share-', i));
        SET i = i + 1;
    END WHILE;

    SET i = 1;
    -- 每 100 条为一轮，每名用户在十轮中点赞十部不同的作品。
    WHILE i <= 1000 DO
        SELECT id INTO uid FROM perf_users WHERE seq = MOD(i - 1, 100) + 1;
        SELECT id INTO vid FROM perf_videos WHERE seq = MOD((i - 1) * 7 + FLOOR((i - 1) / 100), 500) + 1;
        INSERT IGNORE INTO video_likes(user_id, video_id) VALUES (uid, vid);
        -- 仅新增关系产生事件，重复候选和重跑均跳过。沿用关系的毫秒时间。
        IF ROW_COUNT() = 1 THEN
            INSERT INTO like_events(user_id, video_id, event_type, occurred_at, request_id)
            SELECT user_id, video_id, 'LIKE', liked_at, CONCAT('perf-like-', i)
            FROM video_likes
            WHERE user_id = uid AND video_id = vid;
        END IF;
        SET i = i + 1;
    END WHILE;

    SET i = 1;
    WHILE i <= 1000 DO
        SELECT id INTO uid FROM perf_users WHERE seq = MOD(i - 1, 100) + 1;
        SELECT id INTO vid FROM perf_videos WHERE seq = MOD((i - 1) * 11 + FLOOR((i - 1) / 100), 500) + 1;
        INSERT IGNORE INTO video_favorites(user_id, video_id) VALUES (uid, vid);
        -- 仅新增关系产生事件，重复候选和重跑均跳过。沿用关系的毫秒时间。
        IF ROW_COUNT() = 1 THEN
            INSERT INTO favorite_events(user_id, video_id, event_type, occurred_at, request_id)
            SELECT user_id, video_id, 'FAVORITE', favorited_at, CONCAT('perf-favorite-', i)
            FROM video_favorites
            WHERE user_id = uid AND video_id = vid;
        END IF;
        SET i = i + 1;
    END WHILE;
    -- 评论 2000 条，其中 10% 已逻辑删除，用于验证评论统计与「删除后仍可追溯」。
    -- comments 没有业务唯一键，用内容前缀判断是否已生成，保证脚本可重复执行。
    IF NOT EXISTS (SELECT 1 FROM comments WHERE content LIKE '性能评论内容%') THEN
        SET i = 1;
        WHILE i <= 2000 DO
            SELECT id INTO uid FROM perf_users WHERE seq = MOD(i - 1, 100) + 1;
            SELECT id INTO vid FROM perf_videos WHERE seq = MOD(i * 13 - 1, 500) + 1;
            INSERT INTO comments(user_id, video_id, content, created_at, is_deleted, deleted_at)
            VALUES (uid, vid, CONCAT('性能评论内容 ', i),
                    DATE_SUB(NOW(), INTERVAL MOD(i, 30) DAY),
                    (MOD(i, 10) = 0),
                    IF(MOD(i, 10) = 0, DATE_SUB(NOW(), INTERVAL MOD(i, 30) DAY) + INTERVAL 1 HOUR, NULL));
            SET i = i + 1;
        END WHILE;
    END IF;

    -- 关注候选 2000 条，排除自关注并去重后得到 1404 对。
    -- 每名用户会产生多个候选目标，其中部分指向同一账号。
    --   2/3 的关注指向 20 个核心用户（保证人人有共同关注）；
    --   1/3 的关注指向全部 100 人里的随机对象（保证二度关注里能出现「非中心」的人）。
    -- 如果所有关注都指向同一批核心用户，二度关注的结果会与一度关注完全重合，
    -- 用 NOT EXISTS 排除已关注的人之后恒为空集。联合主键天然幂等，用 INSERT IGNORE。
    SET i = 1;
    WHILE i <= 2000 DO
        SELECT id INTO uid FROM perf_users WHERE seq = MOD(i - 1, 100) + 1;
        SELECT id INTO vid FROM perf_users
        WHERE seq = IF(MOD(i, 3) = 0,
                       1 + MOD(i * 13, 100),
                       1 + MOD(i * 7 + FLOOR((i - 1) / 100), 20));
        IF uid <> vid THEN
            INSERT IGNORE INTO follow_relations(follower_id, followed_id, followed_at)
            VALUES (uid, vid, DATE_SUB(NOW(), INTERVAL MOD(i, 60) DAY));
            -- 仅新增关系产生事件，重复候选和重跑均跳过。沿用关系的毫秒时间。
            IF ROW_COUNT() = 1 THEN
                INSERT INTO follow_events(follower_id, followed_id, event_type, occurred_at, request_id)
                SELECT follower_id, followed_id, 'FOLLOW', followed_at, CONCAT('perf-follow-', i)
                FROM follow_relations
                WHERE follower_id = uid AND followed_id = vid;
            END IF;
        END IF;
        SET i = i + 1;
    END WHILE;
END$$
DELIMITER ;

-- 批量生成期间关闭逐行提交，临时表只在当前会话使用。
START TRANSACTION;
CALL generate_performance_data();
COMMIT;

