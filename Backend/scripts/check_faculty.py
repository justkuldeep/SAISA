import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("\n=== All Faculty (eventfaculty role) ===")
faculty = list(db.users.find({"role": "eventfaculty"}, {"name": 1, "email": 1, "_id": 1}).sort("name", 1))
for f in faculty:
    print(f"  {f['name']} | {f['email']} | {f['_id']}")

print(f"\nTotal: {len(faculty)}")
client.close()
