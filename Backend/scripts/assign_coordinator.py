"""
assign_coordinator.py
─────────────────────
Assigns Sukrati Agrawal as classCoordinator for students
with enrollment numbers 0818CL231001 – 0818CL231039.

Adds a new field  classCoordinator: { _id, name, email }
to each matching user document.
"""
import pymongo
import re

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

# ── Find Sukrati Agrawal ──────────────────────────────────────────────────────
sukrati = db.users.find_one({
    "role": "eventfaculty",
    "name": {"$regex": "Sukrati", "$options": "i"}
})

if not sukrati:
    print("ERROR: Sukrati Agrawal not found in database.")
    client.close()
    exit(1)

print(f"Found: {sukrati['name']}  |  {sukrati['email']}  |  {sukrati['_id']}")

# ── Build the list of enrollment numbers 0818CL231001 – 0818CL231039 ─────────
target_enrollments = [f"0818CL23{str(i).zfill(4)}" for i in range(1001, 1040)]
print(f"\nTarget enrollments: {target_enrollments[0]} → {target_enrollments[-1]}  ({len(target_enrollments)} numbers)")

# ── Preview matching students ─────────────────────────────────────────────────
matches = list(db.users.find(
    {"enrollmentNumber": {"$in": target_enrollments}},
    {"name": 1, "enrollmentNumber": 1, "classCoordinator": 1}
).sort("enrollmentNumber", 1))

print(f"\nMatching students found: {len(matches)}")
for s in matches:
    cc = s.get("classCoordinator", {})
    cc_name = cc.get("name", "—") if isinstance(cc, dict) else "—"
    print(f"  {s['enrollmentNumber']}  {s['name'][:35]:35}  coordinator={cc_name}")

# ── Apply update ──────────────────────────────────────────────────────────────
coordinator_embed = {
    "_id":   sukrati["_id"],
    "name":  sukrati["name"],
    "email": sukrati["email"],
}

result = db.users.update_many(
    {"enrollmentNumber": {"$in": target_enrollments}},
    {"$set": {"classCoordinator": coordinator_embed}}
)

print(f"\n✓ Updated {result.modified_count} student records")

# ── Verify ────────────────────────────────────────────────────────────────────
verified = db.users.count_documents({
    "enrollmentNumber": {"$in": target_enrollments},
    "classCoordinator._id": sukrati["_id"]
})
print(f"✓ Verified: {verified} students now have Sukrati Agrawal as classCoordinator")

# ── Show final state ──────────────────────────────────────────────────────────
print("\nFinal state (first 5):")
for s in db.users.find(
    {"enrollmentNumber": {"$in": target_enrollments}},
    {"name": 1, "enrollmentNumber": 1, "classCoordinator": 1}
).sort("enrollmentNumber", 1).limit(5):
    cc = s.get("classCoordinator", {})
    print(f"  {s['enrollmentNumber']}  {s['name'][:35]:35}  → {cc.get('name','')}")

client.close()
print("\nDone.")
