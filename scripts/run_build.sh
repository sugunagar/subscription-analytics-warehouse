#!/usr/bin/env bash
# Full local build, including the two-load snapshot sequence.
set -euo pipefail
cd "$(dirname "$0")/.."
PY=.venv/bin/python
DBT=.venv/bin/dbt
[ -x "$PY" ] || PY=python3
[ -x "$DBT" ] || DBT=dbt
rm -f warehouse.duckdb
$PY scripts/generate_data.py
$PY scripts/load_raw.py 1
$DBT snapshot --profiles-dir .
$PY scripts/load_raw.py 2
$DBT build --profiles-dir .
