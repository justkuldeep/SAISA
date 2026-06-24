import pymongo

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("\n" + "="*70)
print("  SAISA – Login Credentials  |  Password for ALL: saisa@123")
print("="*70)

# ── Students (5 samples) ──────────────────────────────────────────────────────
print("\n┌─ STUDENTS (439 total, showing 5) ─────────────────────────────────┐")
students = list(db.users.find(
    {"role": "student"},
    {"name": 1, "email": 1, "enrollmentNumber": 1}
).limit(5))
for s in students:
    print(f"│  Name  : {s['name']}")
    print(f"│  Email : {s['email']}")
    print(f"│  Enroll: {s.get('enrollmentNumber', 'N/A')}")
    print(f"│  Pass  : saisa@123   Role: student")
    print("│")
print("└───────────────────────────────────────────────────────────────────┘")

# ── Faculty (all) ─────────────────────────────────────────────────────────────
print("\n┌─ FACULTY / EVENT FACULTY (31 total, showing 5) ───────────────────┐")
faculty = list(db.users.find(
    {"role": "eventfaculty"},
    {"name": 1, "email": 1}
).limit(5))
for f in faculty:
    print(f"│  Name  : {f['name']}")
    print(f"│  Email : {f['email']}")
    print(f"│  Pass  : saisa@123   Role: eventfaculty")
    print("│")
print("└───────────────────────────────────────────────────────────────────┘")

# ── Coordinators (all) ────────────────────────────────────────────────────────
print("\n┌─ COORDINATORS (2 total) ───────────────────────────────────────────┐")
coords = list(db.users.find(
    {"role": "coordinator"},
    {"name": 1, "email": 1}
))
for c in coords:
    print(f"│  Name  : {c['name']}")
    print(f"│  Email : {c['email']}")
    print(f"│  Pass  : saisa@123   Role: coordinator")
    print("│")
print("└───────────────────────────────────────────────────────────────────┘")

print("\n  ⚠  Select the matching Role tab on the login screen.")
print("="*70 + "\n")

client.close()
