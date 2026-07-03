#!/usr/bin/env python3
"""Mint an Ad Hoc provisioning profile (device installs) via the ASC API and install it
locally. Reuses the bundle ID + distribution certs; includes all ENABLED iOS devices."""
import base64
import json
import os
import subprocess
import sys
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = "com.tertiaryinfotech.travelexpense"
PROFILE_NAME = "TravelExpense AdHoc"
SKILL_JWT = os.path.join(os.path.dirname(__file__),
                         "../.claude/skills/app-store-submission/scripts/asc_jwt.swift")


def token():
    return subprocess.check_output(["swift", SKILL_JWT], text=True).strip()


def req(method, path, body=None, tok=None):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method)
    r.add_header("Authorization", f"Bearer {tok}")
    if data:
        r.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(r) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


tok = token()

st, d = req("GET", f"/bundleIds?filter%5Bidentifier%5D={BUNDLE_ID}", tok=tok)
bid = d["data"][0]["id"]

st, d = req("GET", "/certificates?filter%5BcertificateType%5D=DISTRIBUTION&limit=50", tok=tok)
cert_ids = [c["id"] for c in d["data"]]

st, d = req("GET", "/devices?limit=100&filter%5Bplatform%5D=IOS", tok=tok)
device_ids = [x["id"] for x in d["data"] if x["attributes"]["status"] == "ENABLED"]
print(f"bundle {bid}, certs {cert_ids}, devices {device_ids}")

st, d = req("GET", "/profiles?filter%5Bname%5D=" + PROFILE_NAME.replace(" ", "%20"), tok=tok)
for p in d.get("data", []):
    req("DELETE", f"/profiles/{p['id']}", tok=tok)
    print(f"deleted old profile {p['id']}")

st, d = req("POST", "/profiles", {
    "data": {"type": "profiles",
             "attributes": {"name": PROFILE_NAME, "profileType": "IOS_APP_ADHOC"},
             "relationships": {
                 "bundleId": {"data": {"type": "bundleIds", "id": bid}},
                 "certificates": {"data": [{"type": "certificates", "id": c} for c in cert_ids]},
                 "devices": {"data": [{"type": "devices", "id": i} for i in device_ids]}}}}, tok)
if st not in (200, 201):
    sys.exit(f"profile create failed {st}: {json.dumps(d)[:400]}")
raw = base64.b64decode(d["data"]["attributes"]["profileContent"])
for dest in ["~/Library/Developer/Xcode/UserData/Provisioning Profiles/TravelExpense_AdHoc.mobileprovision",
             "~/Library/MobileDevice/Provisioning Profiles/TravelExpense_AdHoc.mobileprovision"]:
    p = os.path.expanduser(dest)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(raw)
print("AdHoc profile installed")
