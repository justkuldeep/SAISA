"""
fix_passwords.py
────────────────
Re-hashes all migrated users with a real bcrypt hash of "saisa@123".
Uses the same bcrypt cost (12) as the Mongoose User model.
"""
import pymongo
import bcrypt

PASSWORD = b"saisa@123"
COST = 12

print("Generating bcrypt hash (cost=12) for 'saisa@123' ...")
real_hash = bcrypt.hashpw(PASSWORD, bcrypt.gensalt(COST)).decode("utf-8")
print(f"Hash: {real_hash}")

# Verify it works before touching the DB
assert bcrypt.checkpw(PASSWORD, real_hash.encode("utf-8")), "Hash verification failed!"
print("Hash verified ✓")

client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

total = db.users.count_documents({})
print(f"\nUpdating {total} users ...")

result = db.users.update_many({}, {"$set": {"password": real_hash}})
print(f"✓ Updated {result.modified_count} users")

client.close()
print("\nDone. All users now have password: saisa@123")
