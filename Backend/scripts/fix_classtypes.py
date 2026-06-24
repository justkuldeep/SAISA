"""
fix_classtypes.py
─────────────────
Sets classType = 'practical' for all Lab subjects.
Also defines the canonical semester-6 subject list with proper types.
"""
import pymongo

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

# Subjects that are practical/lab
LAB_SUBJECTS = [
    "Cloud Computing Lab",
    "Computer Networks Lab",
    "Image and Video Processing Lab",
    "Theory of Computation Lab",
    "Minor Lab",
]

# Fix classType for lab subjects
result = db.attendances.update_many(
    {"subject": {"$in": LAB_SUBJECTS}},
    {"$set": {"classType": "practical"}}
)
print(f"Fixed classType for lab subjects: {result.modified_count} records updated")

# Verify
print("\n=== Updated classType distribution ===")
for ct in ["theory", "practical"]:
    count = db.attendances.count_documents({"classType": ct})
    print(f"  {ct}: {count}")

print("\n=== Subject + classType (updated) ===")
pipeline = [
    {"$group": {"_id": {"subject": "$subject", "classType": "$classType"}, "count": {"$sum": 1}}},
    {"$sort": {"_id.classType": 1, "_id.subject": 1}}
]
for r in db.attendances.aggregate(pipeline):
    print(f"  [{r['_id']['classType']:10}] {r['_id']['subject']:40} | {r['count']} records")

client.close()
print("\nDone.")
