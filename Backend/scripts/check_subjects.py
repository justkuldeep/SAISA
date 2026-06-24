import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("=== Distinct subjects in attendances ===")
subjects = db.attendances.distinct("subject")
for s in sorted(subjects):
    print(f"  '{s}'")

print("\n=== classType distribution ===")
for ct in ["theory", "practical"]:
    count = db.attendances.count_documents({"classType": ct})
    print(f"  {ct}: {count}")

print("\n=== Subject + classType combos ===")
pipeline = [
    {"$group": {"_id": {"subject": "$subject", "classType": "$classType"}, "count": {"$sum": 1}}},
    {"$sort": {"_id.subject": 1}}
]
for r in db.attendances.aggregate(pipeline):
    print(f"  {r['_id']['subject']:40} | {r['_id']['classType']:10} | {r['count']}")

print("\n=== Sample student attendance (first student) ===")
student = db.users.find_one({"role": "student"})
print(f"Student: {student['name']} ({student['_id']})")
recs = list(db.attendances.find({"student": student["_id"]}).limit(5))
for r in recs:
    print(f"  subject={r.get('subject','')}, classType={r.get('classType','')}, status={r.get('status','')}, date={r.get('date','')}")

client.close()
