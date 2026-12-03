"""
scale_up.py - grow the HealthTech clinical extract for performance testing.

STAND-IN SCRIPT. The lab brief refers to a scale_up.py shipped in the bundle;
this one was written because it was not provided. Say so in the measurement
report.

What it does
------------
Makes N copies of the patient-level data (patients, encounters, diagnoses,
procedures, billing). Each copy gets its ids shifted by a fixed offset, and
every reference is shifted by the same offset, so:

  * every relationship in the sample holds in each copy, and every broken one
    (an orphan id, an empty id) stays broken in each copy;
  * each copy keeps the same dates, codes, text values, blanks and oddities,
    so the data keeps "the same kinds of problems" in the same proportions;
  * per-patient behaviour (visits, readmissions) is identical in every copy,
    so rates do not change with scale, only volume does.

Reference tables (specialties, departments, providers) are copied unchanged:
the same staff and departments handle more patients, which is what growth
looks like for HealthTech.

Caveat: copied patients keep the original names and dates of birth. A
duplicate-patient check run on scaled data will therefore find every patient
N times. Do the data diagnosis on the shipped sample (factor 1) and use the
scaled databases for timings.

Usage
-----
    pip install pandas
    python scale_up.py                 # default factor 4  -> scaled/x4/data/
    python scale_up.py --factor 12     # 3x the default    -> scaled/x12/data/

Default factor 4 takes the sample's ~139k encounters to ~555k, matching the
brief's "about half a million encounters". 3x the default is factor 12.
"""

import argparse
import csv
import shutil
from pathlib import Path

import pandas as pd

DEFAULT_FACTOR = 4

# table -> {column: id family}. A family is a set of columns that refer to the
# same kind of id and must be shifted by the same offset.
SCALED_TABLES = {
    "patients":   {"patient_id": "patient"},
    "encounters": {"encounter_id": "encounter", "patient_id": "patient"},
    "diagnoses":  {"diagnosis_id": "diagnosis", "encounter_id": "encounter"},
    "procedures": {"procedure_id": "procedure", "encounter_id": "encounter"},
    "billing":    {"billing_id": "billing", "encounter_id": "encounter"},
}
REFERENCE_TABLES = ["specialties", "departments", "providers"]


def read_raw(path: Path) -> pd.DataFrame:
    # Read every value as text and keep blanks as blanks, so values are written
    # back exactly as they were (no reformatting of dates, numbers or booleans).
    return pd.read_csv(path, dtype=str, keep_default_na=False)


def compute_offsets(src: Path) -> dict:
    """One offset per id family: a power of ten above every id seen in it."""
    largest = {}
    for table, cols in SCALED_TABLES.items():
        df = read_raw(src / f"{table}.csv")
        for col, family in cols.items():
            vals = pd.to_numeric(df[col].where(df[col] != ""), errors="coerce").abs()
            if vals.notna().any():
                largest[family] = max(largest.get(family, 0), int(vals.max()))
    return {fam: 10 ** len(str(mx)) for fam, mx in largest.items()}


def shift(series: pd.Series, amount: int) -> pd.Series:
    """Add `amount` to every non-blank id; blanks stay blank."""
    if amount == 0:
        return series
    out = series.copy()
    mask = out != ""
    out[mask] = (out[mask].astype("int64") + amount).astype(str)
    return out


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--factor", type=int, default=DEFAULT_FACTOR, help=f"number of copies (default {DEFAULT_FACTOR})")
    p.add_argument("--src", default="data", help="folder with the shipped CSVs (default: data)")
    p.add_argument("--out", default=None, help="output folder (default: scaled/x<factor>/data)")
    args = p.parse_args()

    if args.factor < 1:
        raise SystemExit("--factor must be 1 or more")
    src = Path(args.src)
    out = Path(args.out) if args.out else Path("scaled") / f"x{args.factor}" / "data"
    out.mkdir(parents=True, exist_ok=True)

    offsets = compute_offsets(src)
    print(f"factor {args.factor}; id offsets per copy: {offsets}")

    for table in REFERENCE_TABLES:
        shutil.copyfile(src / f"{table}.csv", out / f"{table}.csv")
        print(f"  {table:<12} copied unchanged")

    for table, cols in SCALED_TABLES.items():
        df = read_raw(src / f"{table}.csv")
        target = out / f"{table}.csv"
        for copy in range(args.factor):
            chunk = df.copy()
            for col, family in cols.items():
                chunk[col] = shift(chunk[col], copy * offsets[family])
            # One copy at a time keeps memory flat even at large factors.
            chunk.to_csv(target, mode="w" if copy == 0 else "a", header=(copy == 0),
                         index=False, quoting=csv.QUOTE_MINIMAL)
        print(f"  {table:<12} {len(df):>9,} -> {len(df) * args.factor:>11,} rows")

    print(f"done: {out}")


if __name__ == "__main__":
    main()
