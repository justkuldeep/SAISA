import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

# Find all sem 6 students and check their enrollment patterns
students = list(db.users.find(
    {"role": "student", "semester": 6},
    {"name": 1, "enrollmentNumber": 1, "department": 1}
).sort("enrollmentNumber", 1))

print(f"\n=== Sem 6 Students — enrollment patterns ===")
print(f"Total: {len(students)}\n")

# Group by prefix pattern
from collections import defaultdict
patterns = defaultdict(list)
for s in students:
    e = s.get("enrollmentNumber", "") or ""
    e_upper = e.upper()
    if "AL" in e_upper:
        patterns["AL"].append(e)
    elif "CL" in e_upper:
        patterns["CL"].append(e)
    elif "CS" in e_upper:
        patterns["CS"].append(e)
    elif "CD" in e_upper:
        patterns["CD"].append(e)
    elif "EC" in e_upper:
        patterns["EC"].append(e)
    elif "IT" in e_upper:
        patterns["IT"].append(e)
    else:
        patterns["OTHER"].append(e)

for pat, enrs in sorted(patterns.items()):
    print(f"  {pat}: {len(enrs)} students")
    for e in enrs[:3]:
        print(f"    {e}")
    if len(enrs) > 3:
        print(f"    ... ({len(enrs) - 3} more)")

# Show AL students specifically
al_students = [s for s in students if "AL" in (s.get("enrollmentNumber") or "").upper()]
print(f"\n=== Students with AL in enrollment: {len(al_students)} ===")
for s in al_students:
    print(f"  {s['enrollmentNumber']} | {s['name']} | dept={s.get('department', 'N/A')}")

client.close()
