# 数据库脚本

数据库版本：MySQL 8.0.29 或更新版本，字符集 `utf8mb4`。

各脚本的用途与依赖如下：

| 顺序 | 脚本 | 作用 | 依赖 |
|---|---|---|---|
| 1 | `01_schema.sql` | 建库、12 张核心业务表、主外键与 `CHECK` | — |
| 2 | `02_indexes.sql` | 17 个二级索引，按列数判重后可重复执行 | 01 |
| 3 | `03_views.sql` | 统计视图 `v_video_statistics` | 01 |
| 4 | `04_seed.sql` | 导入 8 个分类、13 个账号（编号 `1～13`）、45 条公开视频、82 条评论及互动和关注历史 | 01 |
| 5 | `05_required_queries.sql` | 必做关联查询与四项综合统计（查询演示） | 04 |
| 6 | `06_transaction_demo.sql` | 事务成功与回滚存储过程（事务演示） | 04 |
| 7 | `07_generate_test_data.sql` | 1 万条行为 + 2000 评论 + 2000 关注 | 04 |
| 8 | `08_performance_test.sql` | 索引对比与 SQL 改写对比 | 07 |
| 9 | `09_scale_experiment.sql` | 递归 CTE 集合插入，扩到 10 万条行为 | 07 |
| 10 | `10_triggers.sql` | 审计表 `video_audit` 与两个 `videos` 触发器 | 01 |
| 11 | `11_concurrency.sql` | 并发实验测试夹具与单会话对照演示 | 01 |
| 12 | `12_advanced_queries.sql` | 窗口函数与递归 CTE 五条查询 | 07 + 09 |
| 13 | `13_trigger_test.sql` | 验证审计、回滚和逻辑删除不可逆 | 04 + 10 |

基础初始化和性能实验分别运行以下命令（详细本机配置见 [../docs/本机启动与数据库操作指南.md](../docs/本机启动与数据库操作指南.md)）：

```bash
# 初始化结构和演示数据（自动识别本机独立实例或连接 127.0.0.1:3306）
./scripts/init-database.sh

# 追加造数与性能、进阶查询（07、08、09、12）
./scripts/init-database.sh --perf
```

`04_seed.sql` 在空库中一次写入整份快照；已含用户、视频或分类的库会跳过快照导入。快照保留记录 ID 和时间，复建的账号统一使用演示密码 `password`。并发和审计实验按需单独执行 `11_concurrency.sql` 和 `13_trigger_test.sql`。

`13_trigger_test.sql` 用于人工验收。先确认库中有已发布作品，再核对删除后是否新增一条 DELETE 审计、回滚后记录数是否恢复、只改标题时记录数是否不变。最后一步尝试恢复已删除作品，预期收到 `ERROR 1644 (45000)`。使用 `--force` 可继续执行最后的回滚，需同时检查是否有其他错误。

```bash
mysql -h 127.0.0.1 -P 3306 -u root -p --force < database/13_trigger_test.sql
```

## 可重复执行的实现方式

- 建表用 `CREATE TABLE IF NOT EXISTS`；
- 索引用 `rebuild_videos_index` 存储过程，比对 `information_schema.STATISTICS` 的列数后决定是否重建；
- 视图用 `CREATE OR REPLACE`；
- 种子快照在空库中通过单个事务导入；
- 造数脚本用 `NOT EXISTS` 与特征串（如 `content LIKE '性能评论内容%'`）判重，重复执行不会翻倍。
