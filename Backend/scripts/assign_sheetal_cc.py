"""
Assigns Ms. Sheetal Mandaloi as classCoordinator for
AIML 6th sem students 0818CL231040 – 0818CL231078.

Sukrati Agrawal (0818CL231001–0818CL231039) is already set — this script
only touches students whose CC is currently NOT SET.
"""
import pymongo
from bson import ObjectId

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

# Fetch Sheetal's _id
sheetal = db.users.find_one(
    {"role": "eventfaculty", "email": "sheetal.mandaloi@iist.com"},
    {"_id": 1, "name": 1}
)
if not sheetal:
    print("ERROR: Ms. Sheetal Mandaloi not found in DB.")
    client.close()
    exit(1)

sheetal_id = sheetal["_id"]
print(f"Found: {sheetal['name']} | _id={sheetal_id}")

# Target enrollment numbers: 0818CL231040 – 0818CL231078
# Build the list (some numbers may be missing, use $regex range approach)
target_enrollments = [f"0818CL2310{str(i).zfill(2)}" for i in range(40, 79)]

result = db.users.update_many(
    {
        "role": "student",
        "enrollmentNumber": {"$in": target_enrollments},
        "classCoordinator": {"$exists": False}   # only set where NOT assigned
    },
    {
        "$set": {
            "classCoordinator": sheetal_id
        }
    }
)

print(f"\nMatched : {result.matched_count} students")
print(f"Modified: {result.modified_count} students")

# Verify
print("\n=== Final assignment for 0818CL231040–0818CL231078 ===")
students = list(db.users.find(
    {"role": "student", "enrollmentNumber": {"$in": target_enrollments}},
    {"enrollmentNumber": 1, "name": 1, "classCoordinator": 1}
).sort("enrollmentNumber", 1))

for s in students:
    cc = s.get("classCoordinator", "NOT SET")
    print(f"  {s['enrollmentNumber']} | {s['name']} | CC={cc}")

print(f"\nDone. {len(students)} students verified.")
client.close()
