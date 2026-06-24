import pymongo

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("\n=== Collections in 'saisa' database ===")
for col in db.list_collection_names():
    count = db[col].count_documents({})
    print(f"  {col}: {count} documents")

print("\n=== Users by role ===")
for role in ["student", "eventfaculty", "coordinator"]:
    count = db.users.count_documents({"role": role})
    print(f"  {role}: {count}")

print("\n=== Sample of ALL users (first 10, any role) ===")
for u in db.users.find({}, {"name":1,"email":1,"role":1,"enrollmentNumber":1}).limit(10):
    print(f"  [{u['role']}] {u['name']} | {u['email']} | enroll={u.get('enrollmentNumber','')}")

client.close()
