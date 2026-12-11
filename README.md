# 短视频数据管理系统

数据库课程设计项目，覆盖视频发布、播放、关注、点赞、收藏、转发、评论、行为追溯与统计分析。

## 技术栈

- Java 11、Spring Boot 2.7、Spring Security、JWT、MyBatis
- Vue 3、TypeScript、Vite、Element Plus
- MySQL 8.0.29 或更新版本（实测 8.0.40）

> 当前开发机为 Java 11，因此采用支持 Java 11 的 Spring Boot 2.7。业务结构与 Spring Boot 3 方案一致。

## 快速启动

### 1. 启动数据库

如果当前工作区已迁入本机 MySQL，在仓库根目录运行：

```bash
./scripts/start-mysql-local.sh
```

本机项目实例使用 `127.0.0.1:3308/short_video`。`./scripts/start-backend.sh` 会识别已准备好的本机实例并连接该端口。通过 `DB_URL` 启动时，以指定的连接地址为准。

首次初始化本机项目库可运行 `./scripts/init-database.sh --local`。演示快照会在空库中导入，之后可用同一命令升级已有库的结构。

#### 使用 Docker Compose 的启动方式

在仓库根目录启动 MySQL。默认配置可直接使用。

```bash
docker compose up -d --wait mysql
```

MySQL 首次创建数据卷时会自动执行 `01_schema.sql` 至 `04_seed.sql` 和 `10_triggers.sql`，包括视频审计表及触发器。

已有数据卷可在数据库启动后运行以下脚本，将旧版演示账号更新到下方的名称。账号 ID、密码和关联记录均会保留。

```bash
docker compose exec -T mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD"' < database/15_rename_demo_users.sql
docker compose exec -T mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD"' < database/18_refresh_demo_usernames.sql
```

已有数据卷可直接补装审计表和触发器，原有数据与审计记录会保留。在仓库根目录运行：

```bash
docker compose up -d --wait mysql
docker compose exec -T mysql sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4' < database/10_triggers.sql
```

### 2. 启动后端

已有数据库升级时，请先执行 `database/17_video_covers.sql` 添加视频封面字段。该脚本可重复执行，首次建库已包含此字段。

需要 Java 11+ 和 Maven 3.8+：

```bash
cd backend
export JAVA_HOME="$(/usr/libexec/java_home -v 11)" # macOS 多 JDK 环境需要
mvn spring-boot:run
```

也可以在项目根目录执行 `./scripts/start-backend.sh`，脚本会在 macOS 上自动选择 Java 11。使用本机项目实例且直接运行 Maven 时，执行 `DB_PORT=3308 mvn spring-boot:run`。

后端默认地址：`http://localhost:8080`。

### 3. 启动前端

需要 Node.js 18+：

```bash
cd frontend
npm install
npm run dev
```

访问 `http://localhost:5173`。

## 测试账号

初始化账号的密码均为 `password`：

| 账号 | 昵称 | 身份 |
|---|---|---|
| `图哔哩值班员` | 图哔哩值班员 | 管理员 |
| `今天也在拍` / `像素罐头` | 今天也在拍 / 像素罐头 | 普通用户 |
| `林岚` / `晚风散步` / `好奇补给站` / `顾舟` | 林岚 / 晚风散步 / 好奇补给站 / 顾舟 | 演示创作者（普通用户） |
| `针脚慢慢` / `锅边一勺` / `走到下一站` / `好奇放大镜` / `桌角工坊` / `拾音的河` | 同登录名 | 演示创作者（普通用户） |
| `随手拍阿满` / `man` | 同登录名 | 本地注册账号的演示副本（普通用户） |

这些账号仅供本地课程演示，正式部署前必须修改密码与 JWT 密钥。

空库初始化后共有 **15 个账号、45 条公开视频、82 条评论**，并导入对应的播放、点赞、收藏、转发及关注历史。记录的 ID 和业务时间来自同一份演示快照。素材来源与许可见 [storage/videos/README.md](storage/videos/README.md)。

## 数据库脚本

脚本用途与执行顺序见 [database/README.md](database/README.md)。一次性跑完全部脚本：

```bash
./scripts/init-database.sh          # 结构 + 种子 + 演示（01—06、10、11、13—16、18）
./scripts/init-database.sh --perf   # 追加造数与性能/高级查询（07、08、09、12）
```

核心内容包括：

- 主键、外键、唯一约束和 `CHECK` 约束
- 当前关系与历史事件分离
- 视频统计普通视图
- 必做关联查询及四项综合统计查询
- 点赞成功与失败回滚演示
- 100 用户、500 视频及至少 1 万行为的可重复数据脚本
- 联合索引的 `EXPLAIN ANALYZE` 对比实验
- `video_audit` 审计表与两个 `videos` 触发器
- 两会话并发实验（`scripts/concurrency-test.sh`）
- 窗口函数与递归 CTE 的关系分析查询

## 文件存储

上传视频保存在 `storage/videos/`，数据库只保存 `/media/videos/...` 相对地址。该目录中的运行期文件默认不提交版本控制。

## 权限与统计口径

- 普通用户只能修改自己的资料、视频和评论，只能查询自己的完整行为。
- 管理员可以使用行为查询页检索全局记录。
- 视频和评论使用逻辑删除，历史行为不级联删除。
- 点赞、收藏、关注统计当前有效关系；播放和转发统计累计成功记录；评论统计未删除记录。
- 播放、转发请求使用 `Idempotency-Key` 防止同一请求重试造成重复数据。

## 文档

| 文档 | 内容 |
|---|---|
| [docs/development-log.md](docs/development-log.md) | **开发文档**：三轮开发的过程、改动、验证、技术决策与踩坑记录 |
| [docs/report/短视频数据管理系统-课程设计报告.md](docs/report/短视频数据管理系统-课程设计报告.md) | 课程设计报告（Word 版同目录 `.docx`） |
| [docs/database-design.md](docs/database-design.md) | 设计原则、关系模式、统计口径、并发与触发器 |
| [docs/data-dictionary.md](docs/data-dictionary.md) | 13 张表的完整字段说明 |
| [docs/api.md](docs/api.md) | 接口清单与分页约定 |
| [docs/test-and-acceptance.md](docs/test-and-acceptance.md) | 测试与验收清单 |

报告与插图可用脚本重新生成（需 pandoc、python-docx、Pillow）：

```bash
python3 scripts/make_report_figures.py
python3 scripts/build_report_docx.py
```

