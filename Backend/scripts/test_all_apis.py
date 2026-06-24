"""
test_all_apis.py
────────────────
Tests every API endpoint used by the Flutter app.
Runs against the live backend at localhost:5000.
"""

import urllib.request, urllib.error, json, sys

BASE = "http://localhost:5000/api"
PASS = "saisa@123"

# ── Helpers ───────────────────────────────────────────────────────────────────
def req(method, path, body=None, token=None):
    url  = BASE + path
    data = json.dumps(body).encode() if body else None
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    r = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(r, timeout=8) as resp:
            return resp.status, json.loads(resp.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read())
    except Exception as ex:
        return 0, {"error": str(ex)}

ok  = lambda code, data: f"  ✓ {code} — {data.get('message','')}"
err = lambda code, data: f"  ✗ {code} — {data.get('message', data.get('error',''))}"
def check(label, code, data, expect=200):
    line = ok(code,data) if code==expect else err(code,data)
    print(f"[{label}] {line}")
    return code == expect, data

passed = 0
failed = 0

def test(label, code, data, expect=200):
    global passed, failed
    ok_flag, _ = check(label, code, data, expect)
    if ok_flag: passed += 1
    else:        failed += 1
    return data

# ── 1. Auth ───────────────────────────────────────────────────────────────────
print("\n── AUTH ──────────────────────────────────────────────────────────────")

# Login as student
c,d = req("POST","/auth/login",{"email":"akshat.mazumdaraiml2023@iist.com","password":PASS,"role":"student"})
d   = test("POST /auth/login [student]", c, d)
student_token = d.get("data",{}).get("token","")
student_id    = d.get("data",{}).get("user",{}).get("_id","")

# Login as faculty
c,d = req("POST","/auth/login",{"email":"ratnesh.chaturvedi@iist.com","password":PASS,"role":"eventfaculty"})
d   = test("POST /auth/login [faculty]", c, d)
faculty_token = d.get("data",{}).get("token","")
faculty_id    = d.get("data",{}).get("user",{}).get("_id","")

# Login as coordinator
c,d = req("POST","/auth/login",{"email":"admin@college.edu","password":PASS,"role":"coordinator"})
d   = test("POST /auth/login [coordinator]", c, d)
coord_token = d.get("data",{}).get("token","")

# GET /auth/me
c,d = req("GET","/auth/me",token=student_token)
test("GET /auth/me", c, d)

# ── 2. Events ─────────────────────────────────────────────────────────────────
print("\n── EVENTS ────────────────────────────────────────────────────────────")

c,d = req("GET","/events?limit=10",token=student_token)
d   = test("GET /events", c, d)
events = d.get("data",{}).get("events",[])
print(f"     → {len(events)} events returned")
event_id = events[0]["_id"] if events else ""

c,d = req("GET",f"/events/{event_id}",token=student_token)
test(f"GET /events/:id", c, d)

c,d = req("GET","/events/my",token=faculty_token)
d   = test("GET /events/my [faculty]", c, d)
my_events = d.get("data",{}).get("events",[])
print(f"     → {len(my_events)} faculty events")
faculty_event_id = my_events[0]["_id"] if my_events else event_id

# ── 3. Attendance (class) ─────────────────────────────────────────────────────
print("\n── ATTENDANCE ────────────────────────────────────────────────────────")

c,d = req("GET","/attendance/dashboard-summary",token=student_token)
d   = test("GET /attendance/dashboard-summary", c, d)
summary = d.get("data",{})
print(f"     → overall: {summary.get('overall',{}).get('percentage',0)}%  theory: {summary.get('theory',{}).get('percentage',0)}%  activity: {summary.get('activity',{}).get('percentage',0)}%")

c,d = req("GET","/attendance/my?limit=5",token=student_token)
d   = test("GET /attendance/my", c, d)
recs = d.get("data",{}).get("records",[])
print(f"     → {len(recs)} records (showing first 5)")

c,d = req("GET",f"/attendance/student/{student_id}",token=coord_token)
d   = test("GET /attendance/student/:id [coordinator]", c, d)
print(f"     → student: {d.get('data',{}).get('student',{}).get('name','')}")

c,d = req("GET","/attendance/summary",token=coord_token)
test("GET /attendance/summary [coordinator]", c, d)

# ── 4. Event Attendance ───────────────────────────────────────────────────────
print("\n── EVENT ATTENDANCE ──────────────────────────────────────────────────")

c,d = req("GET","/event-attendance/my",token=student_token)
d   = test("GET /event-attendance/my [student]", c, d)
activities = d.get("data",{}).get("activities",[])
print(f"     → {len(activities)} activity records for this student")

c,d = req("GET",f"/event-attendance/event/{faculty_event_id}",token=faculty_token)
d   = test("GET /event-attendance/event/:id [faculty]", c, d)
parts = d.get("data",{}).get("participants",[])
print(f"     → {len(parts)} participants in event")

c,d = req("GET","/event-attendance/verification-requests?status=pending",token=faculty_token)
d   = test("GET /event-attendance/verification-requests [faculty]", c, d)
reqs = d.get("data",{}).get("requests",[])
print(f"     → {len(reqs)} pending verification requests")

c,d = req("GET","/event-attendance/coordinator/overview",token=coord_token)
d   = test("GET /event-attendance/coordinator/overview", c, d)
overview = d.get("data",{}).get("overview",[])
print(f"     → {len(overview)} events in overview")
for o in overview[:4]:
    ev = o.get("event",{})
    st = o.get("stats",{})
    print(f"       {ev.get('title','')[:30]:30} | {st.get('attendancePct',0)}% | {st.get('totalParticipants',0)} students")

# ── 5. Notifications ──────────────────────────────────────────────────────────
print("\n── NOTIFICATIONS ─────────────────────────────────────────────────────")

c,d = req("GET","/notifications?limit=5",token=student_token)
d   = test("GET /notifications [student]", c, d)
notifs = d.get("data",{}).get("notifications",[])
unread = d.get("data",{}).get("unreadCount",0)
print(f"     → {len(notifs)} notifications, {unread} unread")

# ── 6. Users ──────────────────────────────────────────────────────────────────
print("\n── USERS ─────────────────────────────────────────────────────────────")

c,d = req("GET","/users/students?limit=5",token=coord_token)
d   = test("GET /users/students [coordinator]", c, d)
studs = d.get("data",{}).get("students",[])
total = d.get("data",{}).get("pagination",{}).get("total",0)
print(f"     → {total} total students, showing {len(studs)}")

c,d = req("GET",f"/users/students/{student_id}",token=coord_token)
test(f"GET /users/students/:id", c, d)

# ── Summary ───────────────────────────────────────────────────────────────────
print("\n" + "="*60)
print(f"  PASSED: {passed}   FAILED: {failed}   TOTAL: {passed+failed}")
print("="*60)
if failed > 0:
    print("  ⚠  Some endpoints failed — check backend logs.")
else:
    print("  ✓  All endpoints working correctly!")
