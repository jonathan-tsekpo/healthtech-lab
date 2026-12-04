# HealthTech Analytics - Reporting Layer

A separate reporting layer (schema `reporting`) built beside HealthTech's clinical schema on
PostgreSQL 16. It answers Dr Mensah's four questions from pre-shaped tables, refreshes on a
documented schedule, and never alters the clinical schema (it only reads it).

## Deliverables at a glance

| # | Deliverable | File |
|---|---|---|
| 1 | Written diagnosis: four questions timed as-is + findings ranked by risk | `data_findings.md` |
| 2 | Working reporting layer: ERD, DDL, load/refresh, timings at default and 3x | `docs/erd.md`, `reporting/`, `measurement_report.md` |
| 3 | Decision notes: ADRs + NoSQL memo | `decisions/` |
| 4 | One-page memo to Dr Mensah | `client_memo.md` |
| 5 | Improvement beyond the brief (built) | `improvement.md`, `reporting/03_health_check.sql` |

Evidence produced by the scripts is in `results/` (findings counts, refresh runs, timings, query plans).

## Contents

| Path | What it is |
|---|---|
| `docker-compose.yml`, `.env.example` | PostgreSQL 16, 1 CPU, 1 GB, shared_buffers=128MB. Password only in `.env` (git-ignored). |
| `schema.sql`, `load.sql` | Clinical extract scripts as provided (not modified). The CSVs in `data/` come from the lab bundle and are **not committed**: they are treated as patient data. |
| `scale_up.py`, `requirements.txt` | Stand-in scale script (the bundle did not include one): copies patient-level data N times with shifted ids. Default factor 4, 3x = factor 12. Needs pandas (`pip install -r requirements.txt`). See "Scaled test data" below. |
| `diagnosis/` | Deliverable 1 queries: relationship checks and findings counts; `03_review_checks.sql` produces the evidence for figures added in the final review. |
| `queries/source/` | The four questions against the clinical schema as-is (before). |
| `queries/reporting/` | The four questions against the reporting layer (after). |
| `queries/reporting_fact/` | Same, from the fact table without pre-computed tables (what pre-computing bought). |
| `queries/indexes_only/` | Same, against an indexed copy of the clinical tables (would indexes alone be enough?). |
| `reporting/01_ddl.sql` | Reporting layer DDL. |
| `reporting/02_refresh.sql` | Load / refresh logic (idempotent, one transaction, advisory lock, refresh log). |
| `reporting/03_health_check.sql` | Improvement beyond the brief: trust check before a meeting. |
| `bench/indexes_only_test.sql` | Benchmark harness (not part of the reporting layer): builds the indexed copy for the indexes-only comparison; runs only on the x4/x12 test databases. |
| `schedule/` | The nightly 02:00 job: a cron line (Linux/macOS) and a script that registers the Windows scheduled task. |
| `results/` | Evidence: findings_counts.txt, refresh_runs.txt, review_checks.txt, measurements.md/.csv, plans/. |
| `practice/` | Learning Path exercises; `10_refresh_practice.sql` reproduces the two-refresh race. |
| `tools/measure.py` | Measurement script: 1 cold + N warm runs; median, p95, worst; plans saved. |
| `docs/erd.md`, `docs/images/` | ERDs (Mermaid source, with PNG exports). `erd_source_clinical.png`: the clinical schema as extracted, 8 tables, no foreign keys declared. `erd_reporting_star.png`: the reporting star, one row per encounter in `fact_encounter`, with date, specialty, department, Type 2 provider and patient dimensions, and diagnosis/procedure bridges. |
| `data_findings.md` | Deliverable 1 findings memo. |
| `measurement_report.md` | Before/after timings at default scale and 3x. |
| `decisions/` | ADRs and the NoSQL memo. |
| `client_memo.md` | One-page memo to Dr Mensah. |
| `improvement.md` | Improvement beyond the brief. |

## Reproduce from scratch

```powershell
copy .env.example .env            # then set POSTGRES_PASSWORD in .env
docker compose up -d
docker compose exec -T db psql -U healthtech -d healthtech -v ON_ERROR_STOP=1 -f schema.sql
docker compose exec -T db psql -U healthtech -d healthtech -v ON_ERROR_STOP=1 -f load.sql

python scale_up.py                # scaled/x4/data
python scale_up.py --factor 12    # scaled/x12/data
docker compose exec db createdb -U healthtech healthtech_x4
docker compose exec -w /work/scaled/x4 db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f /work/schema.sql
docker compose exec -w /work/scaled/x4 db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f /work/load.sql
#   (repeat for healthtech_x12 with scaled/x12)

# reporting layer
docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f reporting/01_ddl.sql
docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f reporting/02_refresh.sql
docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f reporting/03_health_check.sql

# measurements: all four designs at both sizes (the indexes-only set needs the indexed copy first)
docker compose exec -T db psql -U healthtech -d healthtech_x4  -v ON_ERROR_STOP=1 -f bench/indexes_only_test.sql
docker compose exec -T db psql -U healthtech -d healthtech_x12 -v ON_ERROR_STOP=1 -f bench/indexes_only_test.sql
python tools/measure.py --db healthtech_x4  --label "x4 (default)" "queries/source/*.sql" "queries/indexes_only/*.sql" "queries/reporting_fact/*.sql" "queries/reporting/*.sql"
python tools/measure.py --db healthtech_x12 --label "x12 (3x)"     "queries/source/*.sql" "queries/indexes_only/*.sql" "queries/reporting_fact/*.sql" "queries/reporting/*.sql"
```

On bash (Linux/macOS) the steps are the same except the first line: `cp .env.example .env`.
All `docker compose` and `python` commands are identical in both shells.

## Refresh schedule

`reporting/02_refresh.sql` runs **nightly at 02:00** (outside clinical hours), followed by the health
check. The job definitions are in `schedule/`: `refresh_nightly.cron` for a Linux/macOS host
(`crontab schedule/refresh_nightly.cron`) and `register_windows_task.ps1` for Windows
(`powershell -ExecutionPolicy Bypass -File schedule/register_windows_task.ps1`). Neither is installed
yet: switching the schedule on is one command for the hospital's team. It is safe to re-run after a failure, and a second
copy started while one is running exits without changes. Before a meeting, run
`reporting/03_health_check.sql`: GREEN means the numbers are current and reconcile.

## Scaled test data

The brief needs timings at the default volume (about half a million encounters) and at three times
it. The shipped sample has 138,688 encounters, so `scale_up.py` writes whole-patient copies: factor 4
gives 554,752 encounters (default) and factor 12 gives 1,664,256 (3x, roughly six years of 20%
growth). Each copy shifts every id by a power of ten above all ids seen, including broken references,
so copies never collide, and every data problem keeps the same rate at every size. The output is
deterministic.

Handle it with care:

- **Disk:** the CSVs under `scaled/` took 812 MB for both sizes together (factor 4 and factor 12). They are build artefacts:
  git-ignored, never committed, and safe to delete once loaded (`Remove-Item -Recurse scaled` in PowerShell, `rm -rf scaled` in bash).
- **Personal fields:** the copies carry the same names and dates of birth as the source extract. Run it
  only on a test machine, never alongside production, and mask names and birth dates first if the
  scaled data will leave that machine.
- **Alternative considered:** scaling inside the database (`INSERT ... SELECT` with id offsets) avoids
  the CSVs entirely. I kept the file-based script because it reuses the provided `load.sql` unchanged
  and can be rerun without leftovers; in-database scaling is the better choice if disk space is tight.

## AI use

I used an AI assistant to explain some difficult concepts practically, draft SQL, scripts and some of the written documents from
my decisions, and check figures; every design decision and its reasoning are my own, every result was
produced by running the code on my machine, and I have reviewed every file and can explain it.

## Appendix: checks used as evidence

```sql
-- provider versions by how they are known (ADR-004)
SELECT history_source, count(*) AS versions, count(DISTINCT provider_id) AS providers
  FROM reporting.dim_provider WHERE provider_id <> -1 GROUP BY 1 ORDER BY 2 DESC;
-- versions meet with no gap and no overlap (expect 0)
SELECT count(*) FROM (SELECT valid_to, lead(valid_from) OVER (PARTITION BY provider_id ORDER BY valid_from) AS nf
                        FROM reporting.dim_provider) x WHERE nf IS NOT NULL AND nf <> valid_to + 1;
-- refresh history and reconciliation
SELECT * FROM reporting.refresh_log ORDER BY run_id DESC;
```
