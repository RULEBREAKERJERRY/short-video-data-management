-- 仅在隔离测试库造数完成后运行。每次只捕获预期错误，其余错误交给外层处理。
USE short_video;
DROP PROCEDURE IF EXISTS verify_integrity;
DELIMITER $$
CREATE PROCEDURE verify_integrity()
BEGIN
    DECLARE actor_id BIGINT UNSIGNED;
    DECLARE work_id BIGINT UNSIGNED;
    DECLARE missing_id BIGINT UNSIGNED;
    DECLARE rejected BOOLEAN DEFAULT FALSE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    -- 从已存在的点赞关系选取合法的参与方，保证每个反例只违反目标规则。
    START TRANSACTION;
    SELECT l.user_id, l.video_id INTO actor_id, work_id
    FROM video_likes l JOIN videos v ON v.id = l.video_id
    WHERE v.status = 'PUBLISHED' LIMIT 1;
    IF work_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Missing published like fixture';
    END IF;
    -- 隔离库无并发写入，当前最大主键的后继值必定没有父行。
    SELECT MAX(id) + 1 INTO missing_id FROM videos;

    -- 每项使用局部处理器，避免其他测试的错误被同一个处理器吞掉。
    -- duplicate_like：预期 MySQL 错误 1062，语句意外成功时立即中止。
    SET rejected = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR 1062 SET rejected = TRUE;
        INSERT INTO video_likes(user_id, video_id) VALUES (actor_id, work_id);
    END;
    IF NOT rejected THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'duplicate_like unexpectedly accepted';
    END IF;
    SELECT 'duplicate_like' AS test_case, 1062 AS observed_errno;

    -- missing_video：预期 MySQL 错误 1452，语句意外成功时立即中止。
    SET rejected = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR 1452 SET rejected = TRUE;
        INSERT INTO video_likes(user_id, video_id) VALUES (actor_id, missing_id);
    END;
    IF NOT rejected THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'missing_video unexpectedly accepted';
    END IF;
    SELECT 'missing_video' AS test_case, 1452 AS observed_errno;

    -- self_follow：预期 MySQL 错误 3819，语句意外成功时立即中止。
    SET rejected = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR 3819 SET rejected = TRUE;
        INSERT INTO follow_relations(follower_id, followed_id) VALUES (actor_id, actor_id);
    END;
    IF NOT rejected THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'self_follow unexpectedly accepted';
    END IF;
    SELECT 'self_follow' AS test_case, 3819 AS observed_errno;

    -- blank_comment：预期 MySQL 错误 3819，语句意外成功时立即中止。
    SET rejected = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR 3819 SET rejected = TRUE;
        INSERT INTO comments(user_id, video_id, content) VALUES (actor_id, work_id, '   ');
    END;
    IF NOT rejected THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'blank_comment unexpectedly accepted';
    END IF;
    SELECT 'blank_comment' AS test_case, 3819 AS observed_errno;

    -- 保持旧状态为公开，避免触发禁止恢复作品的 BEFORE UPDATE 规则。
    -- invalid_deletion：预期 MySQL 错误 3819，语句意外成功时立即中止。
    SET rejected = FALSE;
    BEGIN
        DECLARE CONTINUE HANDLER FOR 3819 SET rejected = TRUE;
        UPDATE videos SET status = 'DELETED', deleted_at = NULL WHERE id = work_id;
    END;
    IF NOT rejected THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'invalid_deletion unexpectedly accepted';
    END IF;
    SELECT 'invalid_deletion' AS test_case, 3819 AS observed_errno;

    -- 即使所有检查通过也不保留测试写入。自增编号可能产生空洞。
    ROLLBACK;
END$$
DELIMITER ;
CALL verify_integrity();
DROP PROCEDURE verify_integrity;
