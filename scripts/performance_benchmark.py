"""从计划脚本复用 SQL。只在隔离的测试容器中运行。"""
import csv
import json
import math
import statistics
import sys
from pathlib import Path
from time import perf_counter_ns

ROOT = Path(__file__).resolve().parents[1]
GROUPS = {"D": ("D", "D2", "D3"), "E": ("E1", "E2", "E3")}


def queries(group):
    # 每个组由 SQL 注释标记，截取普通 SELECT，计时不含 EXPLAIN。
    number = "08" if group == "D" else "15"
    source = next((ROOT / "database").glob(number + "_*.sql")).read_text(encoding="utf8")
    result = {}
    for name in GROUPS[group]:
        marker = "-- benchmark " + name + "\n"
        if source.count(marker) != 1:
            raise ValueError(f"{name}: missing or duplicated SQL marker")
        block = source.split(marker)[1].split("-- benchmark ")[0]
        result[name] = block.split("EXPLAIN ANALYZE\n", 1)[1].split(";", 1)[0]
        if not result[name].startswith("SELECT "):
            raise ValueError(name)
    # 输出相同不能证明各组确实使用了不同的 SQL。另核对每条索引提示。
    if len(set(result.values())) != len(result):
        raise ValueError("Benchmark queries must be distinct")
    if group == "E":
        indexes = ("perf_status", "perf_status_time", "idx_videos_status_time")
        for name, index in zip(GROUPS[group], indexes):
            if f"FORCE INDEX ({index})" not in result[name]:
                raise ValueError(f"{name}: wrong index hint")
    return result


def measure(cur, group, scale, out):
    names = GROUPS[group]
    sql = queries(group)
    # 以第一种写法为基准，结果必须同序且逐字段相同。
    baseline = None
    # D 包含编号、标题与六项指标，E 只保留排序所需的列表投影。
    for name, statement in sql.items():
        cur.execute(statement)
        fields = [col[0] for col in cur.description]
        rows = cur.fetchall()
        if len(rows) != 12 or len(fields) != (8 if group == "D" else 3):
            raise ValueError(f"{name}: unexpected result shape")
        if baseline is None:
            baseline = fields, rows
        elif baseline != (fields, rows):
            raise ValueError(f"{name}: result mismatch")
    # 保存通过校验的基准数据，便于复核排序和所有计数。
    tag = f"{scale}-{group}"
    evidence = dict(verified=list(names), fields=fields, rows=rows, sql=sql)
    (out / f"verified-{tag}.json").write_text(
        json.dumps(evidence, default=str, ensure_ascii=False, indent=2), encoding="utf8")

    # 每个方案独立统计，时间单位统一为毫秒。
    samples = {name: [] for name in names}
    with (out / f"raw-{tag}.csv").open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["round", "position", "name", "ms"])
        # 前五轮预热。每三轮每种方法在每个位置各出现一次。
        for r in range(-5, 30):
            offset = r % len(names)
            for pos, name in enumerate(names[offset:] + names[:offset], 1):
                statement = sql[name]
                start = perf_counter_ns()
                cur.execute(statement)
                data = cur.fetchall()
                ms = (perf_counter_ns() - start) / 1e6
                # 对照与写盘均在计时区间之外。
                if data != baseline[1]:
                    raise ValueError(f"{name}: results changed during measurement")
                if r >= 0:
                    samples[name].append(ms)
                    writer.writerow([r + 1, pos, name, ms])
    with (out / f"summary-{tag}.csv").open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["name", "n", "mean_ms", "median_ms", "min_ms", "max_ms", "p95_ms"])
        for name, values in samples.items():
            # P95 采用最近秩法，30 个样本取第 29 小的观测值。
            p95 = sorted(values)[math.ceil(.95 * len(values)) - 1]
            writer.writerow([name, len(values), statistics.mean(values),
                             statistics.median(values), min(values), max(values), p95])


def chart(out, group):
    # 两个规模使用同一零起点线性坐标，数据标签保留微小差异。
    # 只读取本次运行的汇总，避免混入历史结果。
    series = []
    for scale in ("1w", "10w"):
        with (out / f"summary-{scale}-{group}.csv").open() as f:
            series.append({row["name"]: float(row["median_ms"]) for row in csv.DictReader(f)})
    top = max(max(s.values()) for s in series) or 1
    svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 720 400" font-family="sans-serif">',
           '<rect width="720" height="400" fill="white"/>',
           '<text x="28" y="35" font-size="20">完整查询耗时中位数（ms）</text>']
    colors = ["#17648a", "#ca5727"]
    for i, label in enumerate(["1 万规模", "10 万规模"]):
        svg.append(f'<text x="{480+i*110}" y="35" fill="{colors[i]}">■ {label}</text>')
    # 刻度按本组最大中位数等分。
    for i in range(5):
        y = 340 - 60*i
        svg.append(f'<path d="M90 {y}H700" stroke="#d1dae2"/>')
        svg.append(f'<text x="84" y="{y+5}" text-anchor="end">{top*i/4:.3g}</text>')
    for j, name in enumerate(GROUPS[group]):
        center = 190 + j*200
        svg.append(f'<text x="{center}" y="372" text-anchor="middle">{name}</text>')
        for i, values in enumerate(series):
            x = center - 43 + i*86
            h = values[name]*240/top
            svg.append(f'<rect x="{x-32}" y="{340-h}" width="64" height="{h}" fill="{colors[i]}"/>')
            svg.append(f'<text x="{x}" y="{331-h}" text-anchor="middle">{values[name]:.4g}</text>')
    (out / f"median-{group}.svg").write_text("".join(svg) + "</svg>", encoding="utf8")


if __name__ == "__main__":
    import pymysql

    scale, folder, group = sys.argv[1:]
    # 使用共享网络中的 MySQL 回环地址，建连和关闭不计入样本。
    with pymysql.connect(host="127.0.0.1", user="root", database="short_video",
                         charset="utf8mb4", autocommit=True) as db:
        with db.cursor() as cursor:
            measure(cursor, group, scale, Path(folder))
    # 扩容结束后才具备两组可比较的数据。
    if scale == "10w":
        chart(Path(folder), group)
