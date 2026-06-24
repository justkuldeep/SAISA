import urllib.request, json

tests = [
    ("admin@college.edu",                  "saisa@123", "coordinator"),
    ("ratnesh.chaturvedi@iist.com",        "saisa@123", "eventfaculty"),
    ("akshat.mazumdaraiml2023@iist.com",   "saisa@123", "student"),
]

for email, password, role in tests:
    body = json.dumps({"email": email, "password": password, "role": role}).encode()
    req = urllib.request.Request(
        "http://localhost:5000/api/auth/login",
        data=body,
        headers={"Content-Type": "application/json"},
        method="POST"
    )
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.loads(resp.read())
            print(f"✓ [{role}] {email} → LOGIN OK (token: {data['data']['token'][:30]}...)")
    except urllib.error.HTTPError as e:
        body_err = json.loads(e.read())
        print(f"✗ [{role}] {email} → FAILED: {body_err.get('message')}")
    except Exception as ex:
        print(f"✗ [{role}] {email} → ERROR: {ex}")
