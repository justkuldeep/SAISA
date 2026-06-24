"""
seed_events_attendance.py
─────────────────────────
Creates 10 events (4 past, 6 upcoming/ongoing) with:
  - 15 randomly chosen students each
  - Random present/absent attendance per day
  - Notifications for each attendance record
  - Verification requests for some absent students
"""

import pymongo
import random
from datetime import datetime, timezone, timedelta
from bson import ObjectId

# ── Config ────────────────────────────────────────────────────────────────────
MONGO_URI = "mongodb://127.0.0.1:27017/"
DB_NAME   = "saisa"
STUDENTS_PER_EVENT = 15
random.seed(42)   # reproducible

def now():
    return datetime.now(timezone.utc)

def dt(year, month, day, hour=9):
    return datetime(year, month, day, hour, 0, 0, tzinfo=timezone.utc)

# ── Connect ───────────────────────────────────────────────────────────────────
client = pymongo.MongoClient(MONGO_URI)
db     = client[DB_NAME]

# ── Wipe existing events / event-attendance / verification-requests ───────────
print("Wiping old events, eventattendances, verificationrequests …")
db.events.delete_many({})
db.eventattendances.delete_many({})
db.verificationrequests.delete_many({})
# Keep notifications from migration; we'll add new ones
db.notifications.delete_many({"type": "event"})
db.notifications.delete_many({"type": "attendance"})

# ── Load users ────────────────────────────────────────────────────────────────
students    = list(db.users.find({"role": "student"},    {"_id": 1, "name": 1, "enrollmentNumber": 1}))
faculty_all = list(db.users.find({"role": "eventfaculty"}, {"_id": 1, "name": 1}))
coordinator = db.users.find_one({"role": "coordinator"})

print(f"Loaded {len(students)} students, {len(faculty_all)} faculty")

# ── Event definitions ─────────────────────────────────────────────────────────
# 4 PAST  (before 1 June 2026)  → status completed
# 6 FUTURE (2 June – 12 June 2026) → status upcoming / ongoing

EVENT_DEFS = [
    # ── PAST (completed) ──────────────────────────────────────────────────────
    {
        "title":       "Tech Fest 2026",
        "description": "Annual technology festival with workshops, hackathon and project expo.",
        "date":        dt(2026, 4, 15),
        "venue":       "Main Auditorium, Block A",
        "durationDays": 3,
        "status":      "completed",
        "attendanceMarked": True,
    },
    {
        "title":       "AI & ML Symposium",
        "description": "Research paper presentations and panel discussions on AI/ML trends.",
        "date":        dt(2026, 4, 28),
        "venue":       "Seminar Hall, Block B",
        "durationDays": 2,
        "status":      "completed",
        "attendanceMarked": True,
    },
    {
        "title":       "Sports Day 2026",
        "description": "Inter-department sports competition — cricket, football, badminton.",
        "date":        dt(2026, 5, 10),
        "venue":       "College Sports Ground",
        "durationDays": 2,
        "status":      "completed",
        "attendanceMarked": True,
    },
    {
        "title":       "Cultural Night",
        "description": "Annual cultural evening with dance, music and drama performances.",
        "date":        dt(2026, 5, 22),
        "venue":       "Open Air Theatre",
        "durationDays": 1,
        "status":      "completed",
        "attendanceMarked": True,
    },

    # ── UPCOMING / ONGOING (2 June – 12 June 2026) ────────────────────────────
    {
        "title":       "Cloud Computing Workshop",
        "description": "Hands-on workshop on AWS, Azure and GCP fundamentals.",
        "date":        dt(2026, 6, 2),
        "venue":       "Computer Lab 1, Block C",
        "durationDays": 2,
        "status":      "ongoing",
        "attendanceMarked": False,
    },
    {
        "title":       "Entrepreneurship Summit",
        "description": "Startup pitching, mentorship sessions and investor talks.",
        "date":        dt(2026, 6, 4),
        "venue":       "Conference Hall",
        "durationDays": 1,
        "status":      "upcoming",
        "attendanceMarked": False,
    },
    {
        "title":       "Hackathon 2026",
        "description": "36-hour coding hackathon — build solutions for real-world problems.",
        "date":        dt(2026, 6, 6),
        "venue":       "Innovation Lab, Block D",
        "durationDays": 2,
        "status":      "upcoming",
        "attendanceMarked": False,
    },
    {
        "title":       "Data Science Bootcamp",
        "description": "Intensive 3-day bootcamp covering pandas, sklearn and deep learning.",
        "date":        dt(2026, 6, 8),
        "venue":       "Seminar Hall, Block B",
        "durationDays": 3,
        "status":      "upcoming",
        "attendanceMarked": False,
    },
    {
        "title":       "Cybersecurity Awareness Drive",
        "description": "Talks and CTF challenges on ethical hacking and network security.",
        "date":        dt(2026, 6, 10),
        "venue":       "Lecture Hall 3",
        "durationDays": 1,
        "status":      "upcoming",
        "attendanceMarked": False,
    },
    {
        "title":       "Project Expo & Farewell",
        "description": "Final year project demonstrations and farewell ceremony.",
        "date":        dt(2026, 6, 12),
        "venue":       "Main Auditorium, Block A",
        "durationDays": 2,
        "status":      "upcoming",
        "attendanceMarked": False,
    },
]

# ── Seed ──────────────────────────────────────────────────────────────────────
all_notifications = []
all_event_attendances = []
all_verification_requests = []
created_events = []

for idx, edef in enumerate(EVENT_DEFS):
    # Pick faculty (round-robin)
    faculty = faculty_all[idx % len(faculty_all)]

    # Pick 15 random students
    chosen = random.sample(students, STUDENTS_PER_EVENT)
    participant_ids = [s["_id"] for s in chosen]

    event_id = ObjectId()
    event_doc = {
        "_id":             event_id,
        "title":           edef["title"],
        "description":     edef["description"],
        "createdBy":       faculty["_id"],
        "date":            edef["date"],
        "venue":           edef["venue"],
        "participants":    participant_ids,
        "status":          edef["status"],
        "attendanceMarked": edef["attendanceMarked"],
        "maxParticipants": 20,
        "durationDays":    edef["durationDays"],
        "assignedFaculty": faculty["_id"],
        "createdAt":       now(),
        "updatedAt":       now(),
    }
    db.events.insert_one(event_doc)
    created_events.append(event_doc)
    print(f"  ✓ Event [{edef['status']}] '{edef['title']}' — {len(chosen)} students, {edef['durationDays']} day(s)")

    # Notify all participants about the new event
    for s in chosen:
        all_notifications.append({
            "_id":       ObjectId(),
            "recipient": s["_id"],
            "title":     "New Event: " + edef["title"],
            "message":   f"You have been enrolled in '{edef['title']}' on {edef['date'].strftime('%d %b %Y')} at {edef['venue']}.",
            "type":      "event",
            "isRead":    False,
            "relatedId": event_id,
            "relatedModel": "Event",
            "createdAt": now(),
            "updatedAt": now(),
        })

    # ── Mark attendance only for completed events ─────────────────────────────
    if edef["status"] == "completed":
        for day in range(1, edef["durationDays"] + 1):
            for s in chosen:
                # 70% present, 30% absent
                status = "present" if random.random() < 0.70 else "absent"
                att_id = ObjectId()
                att_doc = {
                    "_id":                att_id,
                    "student":            s["_id"],
                    "event":              event_id,
                    "day":                day,
                    "status":             status,
                    "markedBy":           faculty["_id"],
                    "source":             "manual",
                    "verificationRequest": None,
                    "createdAt":          now(),
                    "updatedAt":          now(),
                }
                all_event_attendances.append(att_doc)

                # Notify student
                all_notifications.append({
                    "_id":       ObjectId(),
                    "recipient": s["_id"],
                    "title":     "Event Attendance Marked",
                    "message":   f"Your attendance for '{edef['title']}' Day {day} has been marked as {status}.",
                    "type":      "attendance",
                    "isRead":    False,
                    "relatedId": att_id,
                    "relatedModel": "EventAttendance",
                    "createdAt": now(),
                    "updatedAt": now(),
                })

                # For absent students: 40% chance of a verification request
                if status == "absent" and random.random() < 0.40:
                    req_id = ObjectId()
                    req_status = random.choice(["pending", "approved", "rejected"])
                    reasons = [
                        "I was sick that day.",
                        "Had a family emergency.",
                        "Medical appointment.",
                        "Transport issue.",
                        "Was attending another college event.",
                    ]
                    req_doc = {
                        "_id":        req_id,
                        "student":    s["_id"],
                        "event":      event_id,
                        "day":        day,
                        "reason":     random.choice(reasons),
                        "status":     req_status,
                        "reviewedBy": faculty["_id"] if req_status != "pending" else None,
                        "reviewedAt": now() if req_status != "pending" else None,
                        "facultyNote": "Noted." if req_status == "approved" else ("Insufficient reason." if req_status == "rejected" else ""),
                        "createdAt":  now(),
                        "updatedAt":  now(),
                    }
                    all_verification_requests.append(req_doc)

                    # If approved → update attendance to present
                    if req_status == "approved":
                        for a in all_event_attendances:
                            if (a["student"] == s["_id"] and
                                    a["event"] == event_id and
                                    a["day"] == day):
                                a["status"] = "present"
                                a["source"] = "verification_approved"
                                a["verificationRequest"] = req_id
                                break

# ── Bulk insert ───────────────────────────────────────────────────────────────
if all_event_attendances:
    db.eventattendances.insert_many(all_event_attendances)
    print(f"\n✓ Inserted {len(all_event_attendances)} event attendance records")

if all_verification_requests:
    db.verificationrequests.insert_many(all_verification_requests)
    print(f"✓ Inserted {len(all_verification_requests)} verification requests")

if all_notifications:
    db.notifications.insert_many(all_notifications)
    print(f"✓ Inserted {len(all_notifications)} notifications")

# ── Ensure indexes ────────────────────────────────────────────────────────────
db.eventattendances.create_index(
    [("student", 1), ("event", 1), ("day", 1)], unique=True)
db.eventattendances.create_index([("event", 1), ("day", 1)])
db.verificationrequests.create_index([("student", 1), ("event", 1), ("day", 1)])
db.verificationrequests.create_index([("event", 1), ("status", 1)])
db.notifications.create_index([("recipient", 1), ("isRead", 1)])
db.events.create_index([("date", -1)])
db.events.create_index("status")

# ── Summary ───────────────────────────────────────────────────────────────────
print("\n" + "="*60)
print("SEED COMPLETE")
print(f"  Events              : {db.events.count_documents({})}")
print(f"  Event Attendances   : {db.eventattendances.count_documents({})}")
print(f"  Verification Reqs   : {db.verificationrequests.count_documents({})}")
print(f"  Notifications       : {db.notifications.count_documents({})}")
print("="*60)

print("\nEvent breakdown:")
for e in db.events.find({}, {"title":1,"status":1,"durationDays":1,"date":1}).sort("date",1):
    att_count = db.eventattendances.count_documents({"event": e["_id"]})
    print(f"  [{e['status']:10}] {e['title'][:35]:35} | {e['date'].strftime('%d %b %Y')} | {e['durationDays']}d | {att_count} att records")

client.close()
