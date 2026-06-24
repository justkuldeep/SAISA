"""Migrate legacy SQLite data into Supabase (Postgres) via Supabase REST API.

This imports tables from SQLite into Supabase tables named `legacy_<sqlite_table>`.

Prereqs:
- Apply `supabase/legacy_schema.sql` in Supabase SQL editor.

Env vars required:
- SUPABASE_URL (e.g., https://xxxx.supabase.co)
- SUPABASE_SERVICE_ROLE_KEY (service_role key; keep secret)

Usage (from Backend/):
  python scripts/migrate_sqlite_to_supabase.py --sqlite "Student-data/db_v2.sqlite3"

Optional:
  --include-prefixes administration ai authentication faculty student
  --batch-size 500

Safety:
- This script only writes to `legacy_*` tables.
"""

from __future__ import annotations

import argparse
import json
import os
import sqlite3
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Tuple
from urllib.error import HTTPError
from urllib.request import Request, urlopen


def http_post_json(url: str, headers: Dict[str, str], payload: Any) -> Tuple[int, str]:
    data = json.dumps(payload, default=str).encode("utf-8")
    req = Request(url, data=data, headers=headers, method="POST")
    try:
        with urlopen(req, timeout=60) as resp:
            body = resp.read().decode("utf-8")
            return resp.status, body
    except HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        return e.code, body


def to_jsonable(value: Any) -> Any:
    # sqlite3 returns str/int/float/None already; keep bytes safe.
    if isinstance(value, (bytes, bytearray)):
        return value.hex()
    return value


def main() -> None:
    supabase_url = os.getenv("SUPABASE_URL")
    service_key = os.getenv("SUPABASE_SERVICE_ROLE_KEY")
    if not supabase_url or not service_key:
        print("Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY in environment.")
        sys.exit(2)

    ap = argparse.ArgumentParser()
    ap.add_argument("--sqlite", required=True, help="Path to SQLite file")
    ap.add_argument(
        "--include-prefixes",
        nargs="+",
        default=["administration", "ai", "authentication", "faculty", "student"],
    )
    ap.add_argument("--batch-size", type=int, default=500)
    args = ap.parse_args()

    sqlite_path = Path(args.sqlite)
    con = sqlite3.connect(str(sqlite_path))
    con.row_factory = sqlite3.Row
    cur = con.cursor()

    cur.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
    )
    tables = [r[0] for r in cur.fetchall()]
    include_prefixes = set(args.include_prefixes)
    selected = [t for t in tables if t.split("_", 1)[0] in include_prefixes]

    headers = {
        "apikey": service_key,
        "Authorization": f"Bearer {service_key}",
        "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates",
    }

    total_rows = 0
    for t in selected:
        legacy_table = f"legacy_{t}"
        cur.execute(f"SELECT COUNT(*) AS c FROM '{t}'")
        count = cur.fetchone()[0]
        if count == 0:
            print(f"skip {t}: 0 rows")
            continue

        print(f"migrating {t} -> {legacy_table} ({count} rows)")
        cur.execute(f"SELECT * FROM '{t}'")

        batch: List[Dict[str, Any]] = []
        done = 0
        while True:
            row = cur.fetchone()
            if row is None:
                break
            obj = {k: to_jsonable(row[k]) for k in row.keys()}
            batch.append(obj)
            if len(batch) >= args.batch_size:
                endpoint = f"{supabase_url.rstrip('/')}/rest/v1/{legacy_table}"
                status, body = http_post_json(endpoint, headers, batch)
                if status not in (200, 201):
                    print("ERROR", status, body[:1000])
                    sys.exit(1)
                done += len(batch)
                total_rows += len(batch)
                print(f"  inserted {done}/{count}")
                batch = []

        if batch:
            endpoint = f"{supabase_url.rstrip('/')}/rest/v1/{legacy_table}"
            status, body = http_post_json(endpoint, headers, batch)
            if status not in (200, 201):
                print("ERROR", status, body[:1000])
                sys.exit(1)
            done += len(batch)
            total_rows += len(batch)
            print(f"  inserted {done}/{count}")

    con.close()
    print(f"Done. Total rows sent: {total_rows}")


if __name__ == "__main__":
    main()
