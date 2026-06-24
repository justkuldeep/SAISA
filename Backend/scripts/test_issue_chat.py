"""
test_issue_chat.py — final version
Finds a student who: (a) is in a completed event AND (b) has a classCoordinator.
"""
import urllib.request, urllib.error, json, pymongo
from bson import ObjectId

BASE = "http://localhost:5000/api"
PASS = "saisa@123"

def req(method, path, body=None, token=None):
    url = BASE + path
    data = json.dumps(body).encode() if body else None
    headers = {"Content-Type": "application/json"}
    if token: headers["Authorization"] = f"Bearer {token}"
    r = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(r, timeout=8) as resp:
            return resp.status, json.loads(resp.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read())
    except Exception as ex:
        return 0, {"error": str(ex)}

def chk(label, code, d, expect=200):
    sym = "✓" if code == expect else "✗"
    print(f"  {sym} [{code}] {label} — {d.get('message', d.get('error',''))}")
    return code == expect

# ── Find a good test student ──────────────────────────────────────────────────
client = pymongo.MongoClient("mongodb://127.0.0.1:27017/")
db = client["saisa"]

# Get all completed events
completed_events = list(db.events.find({"status": "completed"}))
print(f"Completed events: {len(completed_events)}")

# Find a student who is in one of these events AND has classCoordinator
student = None
event   = None
for ev in completed_events:
    parts = ev.get("participants", [])
    s = db.users.find_one({
        "_id": {"$in": parts},
        "role": "student",
        "classCoordinator": {"$exists": True, "$ne": None}
    })
    if s:
        student = s
        event   = ev
        break

if not student:
    # Fallback: any student in a completed event (no coordinator)
    for ev in completed_events:
        parts = ev.get("participants", [])
        s = db.users.find_one({"_id": {"$in": parts}, "role": "student"})
        if s:
            student = s
            event   = ev
            break

if not student:
    print("ERROR: No student found in any completed event.")
    client.close()
    exit(1)

cc = student.get("classCoordinator") or {}
faculty_id = event.get("assignedFaculty") or event["createdBy"]
faculty = db.users.find_one({"_id": faculty_id})

print(f"Student : {student['name']}  ({student.get('enrollmentNumber','')})")
print(f"  classCoordinator: {cc.get('name','none') if isinstance(cc,dict) else 'none'}")
print(f"Event   : {event['title']}")
print(f"Faculty : {faculty['name']}  ({faculty['email']})")

# Get or create verification request
vr = db.verificationrequests.find_one({
    "student": student["_id"], "event": event["_id"], "day": 1
})
if not vr:
    vr_doc = {
        "_id": ObjectId(), "student": student["_id"], "event": event["_id"],
        "day": 1, "reason": "I was present but marked absent.",
        "status": "pending", "reviewedBy": None, "reviewedAt": None, "facultyNote": "",
    }
    db.verificationrequests.insert_one(vr_doc)
    vr = vr_doc
    print(f"VR      : created {vr['_id']}")
else:
    print(f"VR      : existing {vr['_id']}")

# Wipe old chat for clean test
db.issuechats.delete_many({"verificationRequest": vr["_id"]})
client.close()
vr_id = str(vr["_id"])

# ── Login ─────────────────────────────────────────────────────────────────────
print("\n── LOGIN ─────────────────────────────────────────────────────────────")
_, d = req("POST", "/auth/login",
           {"email": student["email"], "password": PASS, "role": "student"})
student_token = d["data"]["token"]
print(f"  ✓ Student : {d['data']['user']['name']}")

_, d = req("POST", "/auth/login",
           {"email": faculty["email"], "password": PASS, "role": "eventfaculty"})
faculty_token = d["data"]["token"]
print(f"  ✓ Faculty : {d['data']['user']['name']}")

_, d = req("POST", "/auth/login",
           {"email": "admin@college.edu", "password": PASS, "role": "coordinator"})
coord_token = d["data"]["token"]
print(f"  ✓ Coord   : {d['data']['user']['name']}")

# ── Tests ─────────────────────────────────────────────────────────────────────
print(f"\n── ISSUE CHAT TESTS (vr={vr_id}) ────────────────────────────────────")

print("\n[1] Student opens/creates chat...")
code, d = req("GET", f"/issue-chat/{vr_id}", token=student_token)
chk("GET /issue-chat/:id [student]", code, d)
chat_id = d.get("data", {}).get("chat", {}).get("_id", "")
print(f"     chatId={chat_id}")

print("\n[2] Student sends message...")
code, d = req("POST", f"/issue-chat/{vr_id}/message",
              {"text": "Hello, I was present on Day 1. Please check the register."},
              token=student_token)
chk("POST message [student]", code, d, expect=201)

print("\n[3] Faculty views chat...")
code, d = req("GET", f"/issue-chat/{vr_id}", token=faculty_token)
chk("GET /issue-chat/:id [faculty]", code, d)
msgs = d.get("data", {}).get("chat", {}).get("messages", [])
print(f"     {len(msgs)} message(s)")

print("\n[4] Faculty replies...")
code, d = req("POST", f"/issue-chat/{vr_id}/message",
              {"text": "I will check the attendance sheet and update you shortly."},
              token=faculty_token)
chk("POST message [faculty]", code, d, expect=201)

print("\n[5] Coordinator views chat...")
code, d = req("GET", f"/issue-chat/{vr_id}", token=coord_token)
chk("GET /issue-chat/:id [coordinator]", code, d)
msgs = d.get("data", {}).get("chat", {}).get("messages", [])
print(f"     {len(msgs)} message(s) visible to coordinator")
for m in msgs:
    print(f"       [{m.get('senderRole',''):12}] {m.get('senderName',''):25}: {m.get('text','')}")

print("\n[6] Student activity log...")
code, d = req("GET", "/issue-chat/my", token=student_token)
chk("GET /issue-chat/my [student]", code, d)
chats = d.get("data", {}).get("chats", [])
print(f"     {len(chats)} chat(s)")
for c in chats:
    ev = c.get("event") or {}
    print(f"     • {ev.get('title','?'):30} Day:{c.get('day','')} msgs:{c.get('messageCount',0)} unread:{c.get('unreadCount',0)}")

print("\n[7] Faculty activity log...")
code, d = req("GET", "/issue-chat/my", token=faculty_token)
chk("GET /issue-chat/my [faculty]", code, d)
print(f"     {len(d.get('data',{}).get('chats',[]))} chat(s)")

print("\n[8] Join room...")
code, d = req("POST", f"/issue-chat/{vr_id}/join", token=student_token)
chk("POST /issue-chat/:id/join", code, d)
print(f"     roomName={d.get('data',{}).get('roomName','')}")

print("\n[9] Faculty resolves...")
code, d = req("PUT", f"/issue-chat/{vr_id}/resolve", token=faculty_token)
chk("PUT /issue-chat/:id/resolve [faculty]", code, d)

print("\n[10] Student tries to send after resolved (should be 400)...")
code, d = req("POST", f"/issue-chat/{vr_id}/message",
              {"text": "Can I still send?"}, token=student_token)
chk("POST after resolve [expect 400]", code, d, expect=400)

print("\n══════════════════════════════════════════════════════════════════════")
print("  All issue-chat API tests complete.")
