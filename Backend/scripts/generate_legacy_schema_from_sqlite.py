"""Generate Postgres (Supabase) DDL for legacy SQLite tables.

Usage (from Backend/):
  python scripts/generate_legacy_schema_from_sqlite.py \
    --sqlite "Student-data/db_v2.sqlite3" \
    --out "supabase/legacy_schema.sql" \
    --include-prefixes administration ai authentication faculty student

Notes:
- This is intended to preserve the SQLite dataset in Supabase under tables named `legacy_<sqlite_table>`.
- It does NOT attempt to recreate every SQLite constraint/index perfectly.
"""

from __future__ import annotations

import argparse
import sqlite3
from pathlib import Path
from typing import Dict, List, Tuple


TYPE_MAP = {
    "integer": "bigint",
    "bigint": "bigint",
    "int": "bigint",
    "smallint": "smallint",
    "varchar": "text",
    "varchar(": "text",
    "char": "text",
    "text": "text",
    "datetime": "timestamptz",
    "timestamp": "timestamptz",
    "date": "date",
    "bool": "boolean",
    "boolean": "boolean",
    "real": "double precision",
    "float": "double precision",
    "numeric": "numeric",
    "decimal": "numeric",
}


def map_type(sqlite_type: str) -> str:
    t = (sqlite_type or "").strip().lower()
    if not t:
        return "text"
    for k, v in TYPE_MAP.items():
        if t == k or t.startswith(k):
            return v
    return "text"


def q_ident(name: str) -> str:
    # conservative quoting for identifiers
    return '"' + name.replace('"', '""') + '"'


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--sqlite", required=True, help="Path to SQLite file")
    ap.add_argument("--out", required=True, help="Output .sql path")
    ap.add_argument(
        "--include-prefixes",
        nargs="+",
        default=["administration", "ai", "authentication", "faculty", "student"],
        help="Only tables with these prefixes will be included",
    )
    args = ap.parse_args()

    sqlite_path = Path(args.sqlite)
    out_path = Path(args.out)

    con = sqlite3.connect(str(sqlite_path))
    cur = con.cursor()

    cur.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
    )
    tables = [r[0] for r in cur.fetchall()]

    include_prefixes = set(args.include_prefixes)
    selected = [t for t in tables if t.split("_", 1)[0] in include_prefixes]

    stmts: List[str] = []
    stmts.append("-- Legacy schema generated from SQLite")
    stmts.append("-- Source: %s" % sqlite_path.as_posix())
    stmts.append("-- Tables included (prefixes): %s" % ", ".join(sorted(include_prefixes)))
    stmts.append("\ncreate extension if not exists pgcrypto;\n")

    for t in selected:
        cur.execute(f"PRAGMA table_info('{t}')")
        cols = cur.fetchall()  # cid, name, type, notnull, dflt_value, pk

        legacy_name = f"legacy_{t}"
        col_lines: List[str] = []
        pk_cols: List[str] = []

        for _, col_name, col_type, notnull, dflt, pk in cols:
            pg_type = map_type(col_type)
            line = f"  {q_ident(col_name)} {pg_type}"
            if notnull:
                line += " not null"
            # defaults are often SQLite-specific; skip except simple numeric/bool/null
            col_lines.append(line)
            if pk:
                pk_cols.append(col_name)

        if pk_cols:
            col_lines.append("  primary key (%s)" % ", ".join(q_ident(c) for c in pk_cols))

        stmts.append(f"create table if not exists public.{q_ident(legacy_name)} (\n" + ",\n".join(col_lines) + "\n);\n")

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(stmts), encoding="utf-8")

    print(f"Wrote {out_path} with {len(selected)} tables.")


if __name__ == "__main__":
    main()
