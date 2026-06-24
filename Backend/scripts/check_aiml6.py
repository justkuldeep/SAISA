import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("\n=== All Coordinators ===")
coords = list(db.users.find({"role": "coordinator"}, {"name": 1, "email": 1, "_id": 1}))
for c in coords:
    print(f"  {c['name']} | {c['email']} | {c['_id']}")

print("\n=== Faculty matching Sukrati or Sheetal ===")
import re
faculty = list(db.users.find(
    {"role": "eventfaculty", "name": {"$regex": "sukrati|sheetal|mandloi", "$options": "i"}},
    {"name": 1, "email": 1, "_id": 1, "role": 1}
))
for f in faculty:
    print(f"  {f['name']} | {f['email']} | {f['_id']} | role={f['role']}")

print("\n=== 6th Sem students with CL23 in enrollment (AIML batch) ===")
aiml6 = list(db.users.find(
    {"role": "student", "semester": 6, "enrollmentNumber": {"$regex": "CL23", "$options": "i"}},
    {"name": 1, "enrollmentNumber": 1, "classCoordinator": 1}
).sort("enrollmentNumber", 1))
print(f"Total: {len(aiml6)}")
for s in aiml6:
    cc = s.get("classCoordinator", "NOT SET")
    print(f"  {s['enrollmentNumber']} | {s['name']} | CC={cc}")

client.close()
