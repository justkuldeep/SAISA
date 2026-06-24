import urllib.request, json

BASE = "http://localhost:5000/api"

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

# Login
_, d = req("POST", "/auth/login", {"email": "akshat.mazumdaraiml2023@iist.com", "password": "saisa@123", "role": "student"})
token = d["data"]["token"]
print(f"Logged in as: {d['data']['user']['name']}")

# Test new endpoint
code, d = req("GET", "/attendance/my/subjects", token=token)
print(f"\nGET /attendance/my/subjects → {code}")

if code == 200:
    data = d["data"]
    print(f"  Semester: {data['semester']}")
    print(f"  Overall: {data['overall']['percentage']}% ({data['overall']['present']}/{data['overall']['total']})")
    print(f"  Theory overall: {data['overallTheory']['percentage']}%")
    print(f"  Practical overall: {data['overallPractical']['percentage']}%")

    print(f"\n  THEORY subjects ({len(data['theory'])}):")
    for s in data["theory"]:
        print(f"    {s['subject']:40} {s['percentage']:3}%  P:{s['present']} A:{s['absent']} T:{s['total']}  records:{len(s['records'])}")

    print(f"\n  PRACTICAL subjects ({len(data['practical'])}):")
    for s in data["practical"]:
        print(f"    {s['subject']:40} {s['percentage']:3}%  P:{s['present']} A:{s['absent']} T:{s['total']}  records:{len(s['records'])}")
else:
    print(f"  ERROR: {d}")
