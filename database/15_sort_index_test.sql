-- 仅限独立性能库。三种索引共存，提示限定候选索引，执行计划仍需核实实际访问路径。
USE short_video;
-- E3 使用 02 已建的三列索引。辅助索引随临时容器销毁。
CREATE INDEX perf_status ON videos(status);
CREATE INDEX perf_status_time ON videos(status, published_at DESC);
ANALYZE TABLE videos;

-- benchmark E1
-- 限定 perf_status，比较 Sort、扫描行数与返回顺序。
EXPLAIN ANALYZE
SELECT id, title, published_at
FROM videos FORCE INDEX (perf_status)
WHERE status = 'PUBLISHED'
ORDER BY published_at DESC, id DESC
LIMIT 12;

-- benchmark E2
-- 限定 perf_status_time，比较 Sort、扫描行数与返回顺序。
EXPLAIN ANALYZE
SELECT id, title, published_at
FROM videos FORCE INDEX (perf_status_time)
WHERE status = 'PUBLISHED'
ORDER BY published_at DESC, id DESC
LIMIT 12;

-- benchmark E3
-- 限定 idx_videos_status_time，比较 Sort、扫描行数与返回顺序。
EXPLAIN ANALYZE
SELECT id, title, published_at
FROM videos FORCE INDEX (idx_videos_status_time)
WHERE status = 'PUBLISHED'
ORDER BY published_at DESC, id DESC
LIMIT 12;
