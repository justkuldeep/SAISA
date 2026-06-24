import sqlite3, os

db_path = os.path.join(os.path.dirname(__file__), "..", "Student-data", "db_v2.sqlite3")
conn = sqlite3.connect(db_path)
cur = conn.cursor()

print("=== Distinct roles in authentication_user ===")
cur.execute("SELECT role, COUNT(*) FROM authentication_user GROUP BY role")
for row in cur.fetchall():
    print(f"  '{row[0]}': {row[1]} users")

print("\n=== Sample rows ===")
cur.execute("SELECT id, name, email, role FROM authentication_user LIMIT 15")
for row in cur.fetchall():
    print(f"  id={row[0]} | role='{row[3]}' | {row[1]} | {row[2]}")

conn.close()
