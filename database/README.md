# 数据库脚本

数据库版本：MySQL 8.0.29 或更新版本（实测 8.0.40），字符集 `utf8mb4`。

各脚本的用途与依赖如下：

| 顺序 | 脚本 | 作用 | 依赖 |
|---|---|---|---|
| 1 | `01_schema.sql` | 建库、12 张表、主外键与 `CHECK` | — |
| 2 | `02_indexes.sql` | 17 个二级索引，按列数判重后可重复执行 | 01 |
| 3 | `03_views.sql` | 统计视图 `v_video_statistics` | 01 |
| 4 | `04_seed.sql` | 导入 8 个分类、15 个账号、45 条公开视频、82 条评论及互动和关注历史 | 01 |
| 5 | `05_required_queries.sql` | 必做关联查询与四项综合统计（查询演示） | 04 |
| 6 | `06_transaction_demo.sql` | 事务成功与回滚存储过程（事务演示） | 04 |
| 7 | `07_generate_test_data.sql` | 1 万条行为 + 2000 评论 + 2000 关注 | 04 |
| 8 | `08_performance_test.sql` | 索引对比与 SQL 改写对比 | 07 |
| 9 | `09_scale_experiment.sql` | 递归 CTE 集合插入，扩到 10 万条行为 | 07 |
| 10 | `10_triggers.sql` | 审计表 `video_audit` 与两个 `videos` 触发器 | 01 |
| 11 | `11_concurrency.sql` | 并发实验测试夹具与单会话对照演示 | 01 |
| 12 | `12_advanced_queries.sql` | 窗口函数与递归 CTE 五条查询 | 07 + 09 |
| 13 | `13_trigger_demo.sql` | 验证审计、回滚和逻辑删除不可逆 | 04 + 10 |
| 14 | `14_repair_seed_encoding.sql` | 修复旧版 Docker 库中以 latin1 导入的种子文本 | 01 |
| 15 | `15_rename_demo_users.sql` | 将已有演示账号原地改名为 Tom、Jerry，保留账号 ID 和历史记录 | 01 |
| 16 | `16_comment_idempotency.sql` | 为已有数据库增加评论请求去重键 | 01 |
| 17 | `17_video_covers.sql` | 为已有数据库增加可选视频封面 | 01 |
| 18 | `18_refresh_demo_usernames.sql` | 将已有的 7 个演示账号更新为新版账号名和同名昵称 | 01、15 |

基础初始化和性能实验分别运行以下命令。

```bash
# 使用 Docker Compose 初始化结构和演示数据
./scripts/init-database.sh

# 使用本机项目 MySQL 初始化结构和演示数据
./scripts/init-database.sh --local

# 追加造数与性能、进阶查询（07、08、09、12）
./scripts/init-database.sh --perf
```

`04_seed.sql` 在空库中一次写入整份快照。已含用户、视频或分类的库会跳过快照导入。快照保留记录 ID 和时间，复建的账号统一使用演示密码 `password`。并发和审计实验按需单独执行 `11_concurrency.sql` 和 `13_trigger_demo.sql`。

Docker Compose 首次创建数据卷时执行 `01`—`04` 和 `10`。已有库可按[快速启动](../README.md#快速启动)单独运行 `10_triggers.sql` 补齐审计结构。

已有库可按同一启动说明依次执行 `15_rename_demo_users.sql` 和 `18_refresh_demo_usernames.sql` 更新演示账号。目标账号名若已被占用，唯一约束会拒绝该次更新。

已有数据库升级到支持评论去重的后端前，在 MySQL 客户端执行 `16_comment_idempotency.sql`。脚本支持重复执行，保留已有评论及其编号。

旧版 Docker 数据卷如出现种子数据乱码，可在仓库根目录执行以下命令原地修复。脚本可重复执行，保留作品编号和互动记录。如果正确与乱码的同名分类同时存在，会将作品关联迁至正确分类并合并重复项。

```bash
docker exec -i short-video-mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD"' < database/14_repair_seed_encoding.sql
```

触发器演示位于 `13_trigger_demo.sql`。最后一步会故意抛 `ERROR 1644 (45000)`，演示已删除作品不可恢复。手工执行可用 `--force` 继续执行最后的回滚：

```bash
mysql -uroot --force < database/13_trigger_demo.sql
```

## 可重复执行的实现方式

- 建表用 `CREATE TABLE IF NOT EXISTS`；
- 索引用 `rebuild_videos_index` 存储过程，比对 `information_schema.STATISTICS` 的列数后决定是否重建（列定义从 2 列改到 3 列时只判"索引存在"会跳过）；
- 视图用 `CREATE OR REPLACE`；
- 种子快照在空库中通过单个事务导入；
- 造数脚本用 `NOT EXISTS` 与特征串（如 `content LIKE '性能评论内容%'`）判重，重复执行不会翻倍。
