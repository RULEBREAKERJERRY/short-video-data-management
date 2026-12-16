#!/usr/bin/env bash
# 在独立 MySQL 容器中复测。只使用当前脚本创建的容器，不连接宿主机数据库。
set -euo pipefail
cd "$(dirname "$0")/.."
# macOS 使用绝对路径，Windows Git Bash 需显式转换宿主目录。
root=$PWD
if [[ $OSTYPE == msys* || $OSTYPE == cygwin* ]]; then
    root=$(cygpath -m "$PWD")
    export MSYS_NO_PATHCONV=1
fi
docker info >/dev/null
out=$(mktemp -d report/perf-run-XXXXXX)
echo "日志目录 $out"
# 关闭外部网络，不发布端口。镜像中的数据卷只用于此次测试。
# 构建时安装驱动，测试容器只共享数据库的隔离网络。
client=$(docker build -q - <<'IMAGE'
FROM python:3.12-slim
RUN pip install --no-cache-dir PyMySQL==1.1.2
IMAGE
)
cid=$(docker run -d --network none -e MYSQL_ALLOW_EMPTY_PASSWORD=yes mysql:8.0.40 --default-time-zone=+08:00 --innodb-buffer-pool-size=134217728)
cleanup() {
    docker logs "$cid" > "$out/server.log" 2>&1 || true
    docker rm -fv "$cid" >/dev/null
}
trap cleanup EXIT
run_sql() {
    docker exec -i "$cid" mysql -uroot --protocol=tcp -h127.0.0.1  --default-character-set=utf8mb4 --batch --raw "$@"
}
# 初始化期间临时服务仅接受 socket 连接，TCP 可用才开始导入。
for ((i=0; i<120; i++)); do
    if run_sql -e 'SELECT 1' >/dev/null 2>&1; then break; fi
    sleep 1
done
# 保存实际运行环境与脚本校验值，便于复核不同机器上的实验。
{
    date -u
    uname -sm
    docker inspect --format '{{.Image}}' "$cid"
    echo "$client"
    if command -v shasum >/dev/null; then
        shasum -a 256 database/*.sql scripts/performance_benchmark.py scripts/run-perf-mac.sh
    else
        sha256sum database/*.sql scripts/performance_benchmark.py scripts/run-perf-mac.sh
    fi
    run_sql -e 'SELECT VERSION(), @@transaction_isolation, @@innodb_buffer_pool_size, @@time_zone;'
} > "$out/environment.log"
# 不加载事务演示或并发样例，避免改变基线行数。
for file in database/0[1234]_*.sql database/10_*.sql; do
    run_sql < "$file" >> "$out/init.log"
done

benchmark() {
    # 只读挂载查询和驱动，结果写回独立日志目录。
    docker run --rm --network "container:$cid" -v "$root/database:/src/database:ro" -v "$root/scripts:/src/scripts:ro" -v "$root/$out:/out" "$client" python /src/scripts/performance_benchmark.py "$scale" /out "$1"
}
for scale in 1w 10w; do
    if [[ $scale == 1w ]]; then
        run_sql < database/07_generate_test_data.sql > "$out/generate-$scale.log"
    else
        run_sql < database/09_scale_experiment.sql > "$out/generate-$scale.log"
    fi
    # 先检查各批的预期行数，再检查五项异常。缺少整组数据也必须失败。
    check="$out/consistency-$scale.tsv"
    run_sql < database/14_data_consistency.sql > "$check"
    cat "$check"
    # 首张全库计数表包含演示数据，自动断言只读取 batch 开头的第二张表。
    awk -v scale="$scale" '
        BEGIN {
            n["07:like"]=1000; n["07:favorite"]=1000; n["07:follow"]=1404
            if (scale=="10w") {
                n["09:like"]=8000; n["09:favorite"]=6000; n["09:follow"]=2996
            }
        }
        $1=="batch" { body=1; next }
        body {
            k=$1 ":" $2
            if (NF!=9 || !(k in n) || $3!=n[k] || $4!=n[k]) bad=1
            for (i=5;i<=9;i++) if ($i!="0") bad=1
            delete n[k]
        }
        END { for (k in n) bad=1; exit bad+0 }
    ' "$check" || { echo "一致性检查失败，请检查 $check" >&2; exit 1; }
    # E 组在两轮之间移除辅助索引，不改变下一轮 D 组候选索引。
    # 每次 08 都会临时调整外键和索引。完整跑三轮，保留六组执行计划。
    for round in 1 2 3; do
        run_sql < database/08_performance_test.sql > "$out/perf-$scale-$round.log"
    done
    benchmark D
    run_sql < database/15_sort_index_test.sql > "$out/sort-$scale.log"
    # 共享回环接口，使用同一连接测量。仅结果目录可写。
    benchmark E
    run_sql -e 'ALTER TABLE short_video.videos DROP INDEX perf_status, DROP INDEX perf_status_time;'
    # 采集实际索引清单、空间估值以及最左前缀的三组对照计划。
    run_sql < database/16_index_storage.sql > "$out/storage-$scale.log"
done
# 全部计时结束后再触发预期错误，避免影响两轮负载。
run_sql < database/17_integrity_test.sql > "$out/integrity.log"
echo "两轮一致性检查通过，执行计划已保存到 $out"
