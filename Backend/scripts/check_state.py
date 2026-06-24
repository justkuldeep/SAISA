import pymongo
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]
print("users:", db.users.count_documents({}))
print("students:", db.users.count_documents({"role": "student"}))
print("faculty:", db.users.count_documents({"role": "eventfaculty"}))
print("coordinators:", db.users.count_documents({"role": "coordinator"}))
print("events:", db.events.count_documents({}))
print("eventattendances:", db.eventattendances.count_documents({}))
print("attendances:", db.attendances.count_documents({}))
print("verificationrequests:", db.verificationrequests.count_documents({}))
print("notifications:", db.notifications.count_documents({}))

# Show sample faculty
print("\nSample faculty:")
for f in db.users.find({"role": "eventfaculty"}, {"name": 1, "email": 1}).limit(3):
    print(" ", f["_id"], f["name"], f["email"])

# Show sample coordinator
print("\nCoordinators:")
for c in db.users.find({"role": "coordinator"}, {"name": 1, "email": 1}):
    print(" ", c["_id"], c["name"], c["email"])

client.close()
