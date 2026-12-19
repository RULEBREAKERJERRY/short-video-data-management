-- 先执行 04_seed.sql 和 10_triggers.sql。
-- 最后一步故意触发 ERROR 1644 (45000)，可用 mysql --force 运行到 ROLLBACK。
SET NAMES utf8mb4;
USE short_video;

SET @test_video_id = (SELECT id FROM videos WHERE status = 'PUBLISHED' ORDER BY id LIMIT 1);

SELECT '--- 1. 逻辑删除：触发器应写入一条 DELETE 审计 ---' AS step;
START TRANSACTION;
UPDATE videos SET status = 'DELETED', deleted_at = NOW(3) WHERE id = @test_video_id;
SELECT video_id, action, old_status, new_status, changed_at FROM video_audit WHERE video_id = @test_video_id;
ROLLBACK;

SELECT '--- 2. 回滚后审计同样回滚 ---' AS step;
SELECT COUNT(*) AS audit_rows_after_rollback FROM video_audit WHERE video_id = @test_video_id;

SELECT '--- 3. 只改标题不产生审计 ---' AS step;
START TRANSACTION;
UPDATE videos
SET title = CASE WHEN title = '触发器测试标题' THEN '触发器测试标题 2' ELSE '触发器测试标题' END
WHERE id = @test_video_id;
SELECT COUNT(*) AS audit_rows_after_title_change FROM video_audit WHERE video_id = @test_video_id;
ROLLBACK;

SELECT '--- 4. 触发器清单 ---' AS step;
SELECT trigger_name, action_timing, event_manipulation, event_object_table
FROM information_schema.triggers
WHERE trigger_schema = 'short_video'
ORDER BY trigger_name;

SELECT '--- 5. 已删除作品不允许恢复，预期报 ERROR 1644 (45000) ---' AS step;
START TRANSACTION;
UPDATE videos SET status = 'DELETED', deleted_at = NOW(3) WHERE id = @test_video_id;
UPDATE videos SET status = 'PUBLISHED', deleted_at = NULL WHERE id = @test_video_id;
ROLLBACK;
