#!/usr/bin/env bash
# 初始化数据库结构和课程演示数据。
#
#   ./scripts/init-database.sh           使用 Docker Compose
#   ./scripts/init-database.sh --local   使用本机项目 MySQL
#   --perf                              追加造数与性能/高级查询（07、08、09、12）
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
cd "$script_dir/.."

target=docker
run_performance=false
for arg in "$@"; do
    case "$arg" in
        --local) target=local ;;
        --perf) run_performance=true ;;
        *) printf '用法：%s [--local] [--perf]\n' "$0" >&2; exit 2 ;;
    esac
done

if [[ "$target" == 'local' ]]; then
    ./scripts/start-mysql-local.sh
    mysql_client=("${MYSQL_BASEDIR:-/usr/local/mysql}/bin/mysql"
        "--defaults-file=$PWD/.local/mysql-native/admin.cnf" --default-character-set=utf8mb4)
else
    echo "==> docker compose up -d --wait mysql"
    docker compose up -d --wait mysql >/dev/null
    mysql_client=(docker compose exec -T mysql sh -c
        'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" --default-character-set=utf8mb4')
fi

run_script() {
    local file="$1"
    echo "==> $file"
    "${mysql_client[@]}" < "$file"
}

# 先升级结构和旧账号，再在空库中导入演示快照。
for n in 01 16 17 02 03 14 15 18 04 05 06 10; do
    run_script "database/${n}"*.sql
done

if [[ "$run_performance" == 'true' ]]; then
    for n in 07 08 09 12; do
        run_script "database/${n}"*.sql
    done
fi

echo "==> 完成"
