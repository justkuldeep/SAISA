"""
migrate_sqlite_to_mongo.py
──────────────────────────
Wipes the local MongoDB 'saisa' database and migrates data from
the SQLite file (db_v2.sqlite3) into MongoDB collections that
match the Mongoose models used by the SAISA backend.

Collections created / populated:
  users              ← legacy_authentication_user + legacy_student_studentprofile
                       + legacy_administration_facultyprofile
  events             ← (empty – no legacy events in SQLite)
  attendances        ← legacy_student_attendance
  eventattendances   ← (empty)
  verificationrequests ← (empty)
  notifications      ← (empty)
  activitylogs       ← (empty)

Run:
  python Backend/scripts/migrate_sqlite_to_mongo.py
"""

import sqlite3
import sys
import os
from datetime import datetime, timezone
from bson import ObjectId
import pymongo

# ── Config ────────────────────────────────────────────────────────────────────
SQLITE_PATH = os.path.join(
    os.path.dirname(__file__), "..", "Student-data", "db_v2.sqlite3"
)
MONGO_URI   = "mongodb://127.0.0.1:27017/"
DB_NAME     = "saisa"

# Default hashed password for all migrated users.
# bcrypt hash of "saisa@123"  (cost 12)
DEFAULT_PASSWORD_HASH = (
    "$2b$12$LQv3c1yqBWVHxkd0LHAkCOYz6TiGc.0sMkMvqQ3Ue5VxFhZ9XKXS6"
)

# ── Helpers ───────────────────────────────────────────────────────────────────
def now_utc():
    return datetime.now(timezone.utc)

def sqlite_date(val):
    """Parse a SQLite date string to a Python datetime (UTC)."""
    if not val:
        return now_utc()
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M:%S.%f", "%Y-%m-%d"):
        try:
            dt = datetime.strptime(str(val), fmt)
            return dt.replace(tzinfo=timezone.utc)
        except ValueError:
            continue
    return now_utc()

# ── Connect ───────────────────────────────────────────────────────────────────
print("Connecting to MongoDB …")
client = pymongo.MongoClient(MONGO_URI, serverSelectionTimeoutMS=5000)
try:
    client.admin.command("ping")
    print("  ✓ MongoDB connected")
except Exception as e:
    print(f"  ✗ Cannot reach MongoDB: {e}")
    sys.exit(1)

db = client[DB_NAME]

print(f"\nConnecting to SQLite: {SQLITE_PATH}")
if not os.path.exists(SQLITE_PATH):
    print(f"  ✗ SQLite file not found: {SQLITE_PATH}")
    sys.exit(1)
conn = sqlite3.connect(SQLITE_PATH)
conn.row_factory = sqlite3.Row
cur = conn.cursor()
print("  ✓ SQLite connected")

# ── Step 1: Wipe MongoDB ──────────────────────────────────────────────────────
print(f"\n[1/6] Wiping MongoDB database '{DB_NAME}' …")
for col in db.list_collection_names():
    db.drop_collection(col)
    print(f"  dropped: {col}")
print("  ✓ Database wiped")

# ── Step 2: Read SQLite tables ────────────────────────────────────────────────
print("\n[2/6] Reading SQLite tables …")

def fetch(table):
    try:
        cur.execute(f"SELECT * FROM \"{table}\"")
        rows = cur.fetchall()
        print(f"  {table}: {len(rows)} rows")
        return [dict(r) for r in rows]
    except sqlite3.OperationalError as e:
        print(f"  {table}: SKIP ({e})")
        return []

auth_users      = fetch("authentication_user")
student_profiles = fetch("student_studentprofile")
faculty_profiles = fetch("administration_facultyprofile")
student_attendance = fetch("student_attendance")
student_courses  = fetch("student_course")
student_enrollments = fetch("student_enrollment")

# ── Step 3: Build Users ───────────────────────────────────────────────────────
print("\n[3/6] Migrating users …")

# Index profiles by user_id
sp_by_uid = {p["user_id"]: p for p in student_profiles}
fp_by_uid = {p["user_id"]: p for p in faculty_profiles}

# Map legacy user id → new ObjectId (for attendance FK resolution)
legacy_user_id_to_oid = {}

users_docs = []
for u in auth_users:
    uid  = u["id"]
    role_raw = str(u.get("role", "student")).lower()

    # Map legacy roles to SAISA roles
    if "coord" in role_raw or "admin" in role_raw:
        role = "coordinator"
    elif "faculty" in role_raw or "teacher" in role_raw or "staff" in role_raw:
        role = "eventfaculty"
    else:
        role = "student"

    oid = ObjectId()
    legacy_user_id_to_oid[uid] = oid

    doc = {
        "_id":      oid,
        "name":     u.get("name", "Unknown"),
        "email":    u.get("email", f"user{uid}@saisa.local").lower(),
        "password": DEFAULT_PASSWORD_HASH,
        "role":     role,
        "department": "AI & ML",
        "isActive": True,
        "profileImage": "",
        "createdAt": now_utc(),
        "updatedAt": now_utc(),
    }

    if role == "student" and uid in sp_by_uid:
        sp = sp_by_uid[uid]
        enroll = str(sp.get("enrollment_number", "")).strip().upper()
        doc["enrollmentNumber"] = enroll if enroll else f"MIGR{uid:05d}"
        doc["semester"] = 6   # default – SQLite has no semester field
        doc["department"] = str(sp.get("branch", "AI & ML")).strip() or "AI & ML"

    elif role == "eventfaculty" and uid in fp_by_uid:
        fp = fp_by_uid[uid]
        doc["department"] = str(fp.get("department", "AI & ML")).strip() or "AI & ML"

    users_docs.append(doc)

if users_docs:
    db["users"].insert_many(users_docs)
    print(f"  ✓ Inserted {len(users_docs)} users")
else:
    print("  ! No users to insert")

# ── Step 4: Build course map (for attendance subject names) ───────────────────
print("\n[4/6] Building course map …")
course_map = {c["id"]: c.get("name", "Unknown Subject") for c in student_courses}
print(f"  {len(course_map)} courses indexed")

# ── Step 5: Migrate class attendance ─────────────────────────────────────────
print("\n[5/6] Migrating class attendance …")

# We need a "system" user to act as markedBy for legacy records
# Use the first coordinator, or create a synthetic one
coordinator_oid = None
for doc in users_docs:
    if doc["role"] == "coordinator":
        coordinator_oid = doc["_id"]
        break

if coordinator_oid is None:
    # Create a synthetic coordinator
    coordinator_oid = ObjectId()
    sys_user = {
        "_id":      coordinator_oid,
        "name":     "System (Migration)",
        "email":    "system@saisa.local",
        "password": DEFAULT_PASSWORD_HASH,
        "role":     "coordinator",
        "department": "AI & ML",
        "isActive": True,
        "profileImage": "",
        "createdAt": now_utc(),
        "updatedAt": now_utc(),
    }
    db["users"].insert_one(sys_user)
    print("  Created synthetic coordinator for markedBy")

att_docs = []
skipped_att = 0
for row in student_attendance:
    student_legacy_id = row.get("student_id")
    student_oid = legacy_user_id_to_oid.get(student_legacy_id)
    if not student_oid:
        skipped_att += 1
        continue

    course_id = row.get("course_id")
    subject   = course_map.get(course_id, "Unknown Subject")

    raw_status = str(row.get("status", "present")).lower()
    if raw_status in ("present", "p"):
        status = "present"
    elif raw_status in ("late", "l"):
        status = "late"
    else:
        status = "absent"

    att_date = sqlite_date(row.get("date"))

    att_docs.append({
        "_id":       ObjectId(),
        "student":   student_oid,
        "markedBy":  coordinator_oid,
        "type":      "class",
        "event":     None,
        "subject":   subject,
        "classType": "theory",
        "date":      att_date,
        "status":    status,
        "semester":  6,
        "remarks":   "",
        "verified":  False,
        "verifiedBy": None,
        "verifiedAt": None,
        "createdAt": now_utc(),
        "updatedAt": now_utc(),
    })

if att_docs:
    # Insert in batches of 500
    batch_size = 500
    total_inserted = 0
    for i in range(0, len(att_docs), batch_size):
        db["attendances"].insert_many(att_docs[i:i+batch_size])
        total_inserted += len(att_docs[i:i+batch_size])
    print(f"  ✓ Inserted {total_inserted} attendance records (skipped {skipped_att} with no user match)")
else:
    print(f"  ! No attendance records to insert (skipped {skipped_att})")

# ── Step 6: Create indexes ────────────────────────────────────────────────────
print("\n[6/6] Creating indexes …")

db["users"].create_index("email", unique=True)
db["users"].create_index("enrollmentNumber", sparse=True, unique=True)
db["users"].create_index("role")

db["attendances"].create_index([("student", 1), ("date", -1)])
db["attendances"].create_index([("student", 1), ("type", 1)])
db["attendances"].create_index([("markedBy", 1), ("date", -1)])
db["attendances"].create_index("date")

db["events"].create_index("createdBy")
db["events"].create_index([("date", -1)])
db["events"].create_index("status")

db["eventattendances"].create_index(
    [("student", 1), ("event", 1), ("day", 1)], unique=True
)
db["notifications"].create_index([("recipient", 1), ("isRead", 1)])
db["verificationrequests"].create_index([("student", 1), ("event", 1), ("day", 1)])
db["activitylogs"].create_index([("performedBy", 1), ("createdAt", -1)])

print("  ✓ Indexes created")

# ── Summary ───────────────────────────────────────────────────────────────────
print("\n" + "="*55)
print("Migration complete!")
print(f"  users:       {db['users'].count_documents({})}")
print(f"  attendances: {db['attendances'].count_documents({})}")
print(f"  events:      {db['events'].count_documents({})}")
print("="*55)
print("\nAll migrated users have password: saisa@123")
print("Please change passwords after first login.\n")

conn.close()
client.close()
