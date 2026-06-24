import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

print("\n=== FacultySubject assignments ===")
assignments = list(db.facultysubjects.find({}, {"faculty": 1, "subject": 1, "semester": 1, "branch": 1, "classType": 1}))
if not assignments:
    print("  NONE FOUND — seeding may have failed")
else:
    for a in assignments:
        # Get faculty name
        faculty = db.users.find_one({"_id": a["faculty"]}, {"name": 1})
        name = faculty["name"] if faculty else str(a["faculty"])
        print(f"  {name} → {a['subject']} | {a['classType']} | Sem {a['semester']} | {a['branch']}")
print(f"\nTotal: {len(assignments)}")
client.close()
