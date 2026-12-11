#!/usr/bin/env bash
# 初始化数据库结构和课程演示数据（纯本机 MySQL 模式）。
#
#   ./scripts/init-database.sh           自动识别本机项目实例（.local/mysql-native）或标准本机 MySQL（127.0.0.1:3306）
#   ./scripts/init-database.sh --local   强制使用本机项目实例（.local/mysql-native，端口 3308）
#   --perf                               追加造数与性能/高级查询（07、08、09、12）
#
# 标准本机 MySQL 连接参数可通过环境变量覆盖：
#   MYSQL_BIN（默认自动查找 mysql）
#   MYSQL_HOST（默认 127.0.0.1）
#   MYSQL_PORT（默认 3306）
#   MYSQL_USER（默认 root）
#   MYSQL_PASSWORD（默认空；如需密码可设为对应值）
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
cd "$script_dir/.."

mode=auto
run_performance=false
for arg in "$@"; do
    case "$arg" in
        --local) mode=native ;;
        --perf) run_performance=true ;;
        *) printf '用法：%s [--local] [--perf]\n' "$0" >&2; exit 2 ;;
    esac
done

if [[ "$mode" == 'native' || ( "$mode" == 'auto' && -f "$PWD/.local/mysql-native/ready" ) ]]; then
    ./scripts/start-mysql-local.sh
    mysql_client=("${MYSQL_BASEDIR:-/usr/local/mysql}/bin/mysql"
        "--defaults-file=$PWD/.local/mysql-native/admin.cnf" --default-character-set=utf8mb4)
else
    mysql_bin="${MYSQL_BIN:-$(command -v mysql || echo /usr/local/mysql/bin/mysql)}"
    if [[ ! -x "$mysql_bin" ]]; then
        echo "找不到 mysql 客户端，请安装 MySQL 8.0.29+ 或设置 MYSQL_BIN。" >&2
        exit 1
    fi
    mysql_client=("$mysql_bin" -h "${MYSQL_HOST:-127.0.0.1}" -P "${MYSQL_PORT:-3306}"
        -u "${MYSQL_USER:-root}" --default-character-set=utf8mb4)
    if [[ -n "${MYSQL_PASSWORD:-}" ]]; then
        export MYSQL_PWD="$MYSQL_PASSWORD"
    fi
fi

run_script() {
    local file="$1"
    echo "==> $file"
    "${mysql_client[@]}" < "$file"
}

for n in 01 02 03 04 05 06 10; do
    run_script "database/${n}"*.sql
done

if [[ "$run_performance" == 'true' ]]; then
    for n in 07 08 09 12; do
        run_script "database/${n}"*.sql
    done
fi

echo "==> 完成"
