-- 每个规模的计时结束后运行，避免全表统计预先改变被测查询的缓存。
USE short_video;
SET SESSION information_schema_stats_expiry = 0;
ANALYZE TABLE play_records;
SHOW INDEX FROM play_records;

-- 仅核算字段值。三个 BIGINT 共 24 字节，DATETIME(3) 占 7 字节。
-- OCTET_LENGTH 按实际字节计数，不按 VARCHAR 声明上限计算。
SELECT COUNT(*) AS exact_rows,
       AVG(OCTET_LENGTH(request_id)) AS avg_request_bytes,
       31 * COUNT(*) + COALESCE(SUM(OCTET_LENGTH(request_id)), 0) AS payload_bytes
FROM play_records;

-- 分配空间是元数据估值。聚簇索引包含行数据，不再叠加 payload_bytes。
SELECT @@innodb_page_size AS page_bytes, row_format,
       data_length AS clustered_bytes, index_length AS secondary_bytes,
       data_length + index_length AS allocated_bytes
FROM information_schema.tables
WHERE table_schema = DATABASE() AND table_name = 'play_records';

-- 三个对照共用投影和排序，让优化器自行选择访问路径。
SET @u = (SELECT id FROM users WHERE username = 'perf_user_001');
SET @stop = NOW(3);
SET @start = @stop - INTERVAL 15 DAY;
SELECT @u AS target_user, @start AS window_start, @stop AS window_end;

-- F1 仅使用联合索引首列筛选。
EXPLAIN ANALYZE
SELECT id, video_id, started_at FROM play_records
WHERE user_id = @u
ORDER BY started_at DESC;

-- F2 首列等值，第二列范围。
EXPLAIN ANALYZE
SELECT id, video_id, started_at FROM play_records
WHERE user_id = @u AND started_at >= @start AND started_at < @stop
ORDER BY started_at DESC;

-- F3 不限定用户，观察跨用户的时间过滤及全局排序。
EXPLAIN ANALYZE
SELECT id, video_id, started_at FROM play_records
WHERE started_at >= @start AND started_at < @stop
ORDER BY started_at DESC;
