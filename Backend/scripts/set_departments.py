"""
Sets the department field for all students based on their enrollment number pattern.
CL → AI & ML
CS → Computer Science
CD → Data Science
EC → Electronics
IT → Information Technology
"""
import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

mappings = [
    ("CL", "AI & ML"),
    ("AL", "AI & ML"),
    ("CS", "Computer Science"),
    ("CD", "Data Science"),
    ("EC", "Electronics"),
    ("IT", "Information Technology"),
]

total_updated = 0
for code, dept in mappings:
    result = db.users.update_many(
        {
            "role": "student",
            "enrollmentNumber": {"$regex": code, "$options": "i"}
        },
        {"$set": {"department": dept}}
    )
    print(f"  {code} -> {dept}: updated {result.modified_count} students")
    total_updated += result.modified_count

print(f"\nTotal updated: {total_updated} students")

# Verify
print("\n=== Verification (Sem 6 sample) ===")
samples = list(db.users.find(
    {"role": "student", "semester": 6},
    {"name": 1, "enrollmentNumber": 1, "department": 1}
).sort("enrollmentNumber", 1).limit(10))
for s in samples:
    print(f"  {s['enrollmentNumber']} | {s['name']} | {s.get('department', 'NOT SET')}")

client.close()
