"""
measure.py - time SQL queries the way the DE04 measurement template asks.

For each query file:
  1. cold run: restart the database container (clears PostgreSQL's own cache),
     then run the query once;
  2. warm runs: run it N more times in one session;
  3. report median, p95 and worst of the warm runs, plus the cold run;
  4. save one EXPLAIN (ANALYZE, BUFFERS) plan next to the numbers.

Honest-measurement rules from Learning Path 9.1:
  * the real statement is run, not wrapped in count(*), and no LIMIT is added;
  * output is discarded with \\o /dev/null so printing does not count;
  * the time is psql's \\timing (server round trip for that statement).

Caveat to state in the report: restarting the container clears PostgreSQL's
buffers but the operating system / Docker VM may still hold file pages in
its own cache, so the "cold" run may be partly warm.

Usage (from the healthtech-lab folder):
    python tools/measure.py --db healthtech_x4  --label "x4 (default)"  queries/source/*.sql
    python tools/measure.py --db healthtech_x12 --label "x12 (3x)"      queries/source/*.sql
Options: --runs 7 (warm runs, default 5)   --no-cold (skip restarts)
Results are appended to results/measurements.csv and results/measurements.md;
plans go to results/plans/.
"""

import argparse
import csv
import glob
import math
import re
import statistics
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

PSQL = ["docker", "compose", "exec", "-T", "db", "psql", "-U", "healthtech", "-X", "-q", "-v", "ON_ERROR_STOP=1"]
TIME_RE = re.compile(r"^Time: ([0-9.]+) ms", re.M)


def run_psql(db: str, script: str) -> str:
    res = subprocess.run(PSQL + ["-d", db, "-f", "-"], input=script, text=True,
                         capture_output=True)
    if res.returncode != 0:
        sys.exit(f"psql failed on {db}:\n{res.stderr}")
    return res.stdout


def restart_db() -> None:
    subprocess.run(["docker", "compose", "restart", "db"], check=True, capture_output=True)
    for _ in range(60):
        ok = subprocess.run(["docker", "compose", "exec", "-T", "db", "pg_isready", "-U", "healthtech"],
                            capture_output=True)
        if ok.returncode == 0:
            time.sleep(1)
            return
        time.sleep(1)
    sys.exit("database did not come back after restart")


def timed(db: str, sql: str, runs: int) -> list:
    script = "\\timing on\n\\o /dev/null\n" + (sql.rstrip().rstrip(";") + ";\n") * runs + "\\o\n"
    times = [float(t) for t in TIME_RE.findall(run_psql(db, script))]
    if len(times) != runs:
        sys.exit(f"expected {runs} timings, got {len(times)}")
    return times


def p95(values: list) -> float:
    s = sorted(values)
    return s[max(0, math.ceil(0.95 * len(s)) - 1)]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--label", required=True, help='scale label, e.g. "x4 (default)"')
    ap.add_argument("--runs", type=int, default=5)
    ap.add_argument("--no-cold", action="store_true")
    ap.add_argument("files", nargs="+")
    a = ap.parse_args()

    files = sorted({f for pattern in a.files for f in glob.glob(pattern)})
    if not files:
        sys.exit("no query files matched")
    out = Path("results"); (out / "plans").mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y-%m-%d %H:%M")

    rows = []
    for f in files:
        sql = Path(f).read_text(encoding="utf-8")
        name = Path(f).stem
        layer = Path(f).parent.name
        print(f"[{a.label}] {layer}/{name} ...", flush=True)
        cold = None
        if not a.no_cold:
            restart_db()
            cold = timed(a.db, sql, 1)[0]
        warm = timed(a.db, sql, a.runs)
        plan = run_psql(a.db, "EXPLAIN (ANALYZE, BUFFERS)\n" + sql.rstrip().rstrip(";") + ";\n")
        (out / "plans" / f"{a.db}__{layer}__{name}.txt").write_text(plan, encoding="utf-8")
        row = dict(when=stamp, db=a.db, scale=a.label, layer=layer, query=name, runs=a.runs,
                   cold_ms=round(cold, 1) if cold is not None else "",
                   median_ms=round(statistics.median(warm), 1), p95_ms=round(p95(warm), 1),
                   worst_ms=round(max(warm), 1), warm_runs_ms=" ".join(f"{t:.1f}" for t in warm))
        rows.append(row)
        print(f"    cold {row['cold_ms']} ms | median {row['median_ms']} | p95 {row['p95_ms']} | worst {row['worst_ms']}")

    csv_path = out / "measurements.csv"
    new = not csv_path.exists()
    with csv_path.open("a", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0]))
        if new:
            w.writeheader()
        w.writerows(rows)

    with (out / "measurements.md").open("a", encoding="utf-8") as fh:
        fh.write(f"\n### {a.label} - {a.db} - {stamp}\n\n")
        fh.write("| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |\n|---|---|---|---|---|---|---|\n")
        for r in rows:
            fh.write(f"| {r['layer']} | {r['query']} | {r['runs']} | {r['median_ms']} | {r['p95_ms']} | {r['worst_ms']} | {r['cold_ms']} |\n")
    print(f"\nwritten: {csv_path}, {out / 'measurements.md'}, {out / 'plans'}")


if __name__ == "__main__":
    main()
