# 短视频数据管理系统

数据库课程设计项目，覆盖视频发布、播放、关注、点赞、收藏、转发、评论、行为追溯与统计分析。

## 技术栈

- Java 11+、Spring Boot 2.7、Spring Security、JWT、MyBatis
- Vue 3、TypeScript、Vite、Element Plus
- MySQL 8.0.29 或更新版本

## 快速启动

完整的本机启动步骤及常用数据库操作见 [docs/本机启动与数据库操作指南.md](docs/本机启动与数据库操作指南.md)。

在仓库根目录按顺序执行：

```bash
# 1. 初始化数据库（空库导入 13 个账号、45 条视频、82 条评论及互动历史）
./scripts/init-database.sh          # 自动识别独立实例或连接 127.0.0.1:3306

# 2. 启动后端（http://localhost:8080）
./scripts/start-backend.sh

# 3. 启动前端（http://localhost:5173）
./scripts/start-frontend.sh
```

> 环境变量可参考根目录 [.env.example](.env.example)。

## 测试账号

初始化账号共 **13 个（编号 `1～13`）**，密码均为 `password`，新注册账号从 `14` 开始依次递增：

| 账号 | 昵称 | 身份 |
|---|---|---|
| `图哔哩值班员` | 图哔哩值班员 | 管理员（ID 1） |
| `今天也在拍` / `像素罐头` / `林岚` / `晚风散步` / `好奇补给站` / `顾舟` / `针脚慢慢` / `锅边一勺` / `走到下一站` / `好奇放大镜` / `桌角工坊` / `拾音的河` | 同登录名 | 演示创作者（ID 2—13） |

空库初始化后共有 **13 个账号、45 条公开视频、82 条评论**，并导入对应的播放、点赞、收藏、转发及关注历史。素材来源与许可见 [storage/videos/README.md](storage/videos/README.md)。

## 数据库脚本

脚本用途与执行顺序见 [database/README.md](database/README.md)。一次性跑完全部脚本：

```bash
./scripts/init-database.sh          # 结构 + 种子 + 必做查询 + 事务 + 触发器（01—06、10）
./scripts/init-database.sh --perf   # 追加造数与性能/高级查询（07、08、09、12）
```

核心内容包括：

- 主键、外键、唯一约束和 `CHECK` 约束
- 当前关系与历史事件分离
- 视频统计普通视图 `v_video_statistics`
- 必做关联查询及四项综合统计查询
- 点赞成功与失败回滚演示存储过程
- 100 用户、500 视频及至少 1 万行为的可重复数据脚本
- 联合索引的 `EXPLAIN ANALYZE` 对比实验
- `video_audit` 审计表与两个 `videos` 触发器
- 两会话并发实验（`scripts/concurrency-test.sh`）
- 窗口函数与递归 CTE 的关系分析查询

## 文件存储

上传视频保存在 `storage/videos/`，数据库只保存 `/media/videos/...` 相对地址。该目录中的运行期上传文件默认不提交版本控制。

## 权限与统计口径

- 普通用户只能修改自己的资料、视频和评论，只能查询自己的完整行为。
- 管理员可以使用行为查询页检索全局记录并查看视频审计台账。
- 视频和评论使用逻辑删除，历史行为不级联删除。
- 点赞、收藏、关注统计当前有效关系；播放和转发统计累计成功记录；评论统计未删除记录。
- 播放、转发与评论请求使用 `Idempotency-Key` 防止同一请求重试造成重复数据。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/本机启动与数据库操作指南.md](docs/本机启动与数据库操作指南.md) | 本机启动步骤与常用数据库操作 |
| [docs/大作业需求说明-短视频数据管理系统.md](docs/大作业需求说明-短视频数据管理系统.md) | 课程大作业题目需求说明 |
| [docs/api.md](docs/api.md) | 接口清单与分页约定 |
| [docs/data-dictionary.md](docs/data-dictionary.md) | 13 张表的完整字段说明 |
| [docs/database-design.md](docs/database-design.md) | 设计原则、关系模式、统计口径、并发与触发器 |
