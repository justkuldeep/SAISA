import pymongo

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("\n" + "="*65)
print("SAISA – Sample Login Credentials")
print("Default password for ALL migrated users: saisa@123")
print("="*65)

roles = [
    ("student",      "STUDENTS",     5),
    ("eventfaculty", "FACULTY",      3),
    ("coordinator",  "COORDINATORS", 3),
]

for role, label, limit in roles:
    users = list(db.users.find(
        {"role": role},
        {"name": 1, "email": 1, "enrollmentNumber": 1, "role": 1}
    ).limit(limit))

    print(f"\n── {label} ({'role: ' + role}) ──")
    if not users:
        print("  (none found)")
    for u in users:
        enroll = u.get("enrollmentNumber", "")
        enroll_str = f"  Enrollment : {enroll}" if enroll else ""
        print(f"  Name       : {u['name']}")
        print(f"  Email      : {u['email']}")
        if enroll_str:
            print(enroll_str)
        print(f"  Password   : saisa@123")
        print(f"  Role       : {u['role']}")
        print()

print("="*65)
print("NOTE: If a user was registered via /auth/register after migration,")
print("their password is whatever they set during registration.")
print("="*65 + "\n")

client.close()
