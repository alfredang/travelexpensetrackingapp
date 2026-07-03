#!/usr/bin/env python3
"""Register the bundle ID + capabilities and mint an App Store provisioning profile
via the App Store Connect API (no portal UI). Prints the profile's entitlements so
we can verify whether the iCloud container made it in.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY_PATH (or run via `set -a; source .env`).
"""
import base64
import json
import os
import plistlib
import re
import subprocess
import sys
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = "com.tertiaryinfotech.travelexpense"
BUNDLE_NAME = "TravelExpense"
PROFILE_NAME = "TravelExpense App Store"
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


def main():
    tok = token()

    # 1. Bundle ID (idempotent)
    st, d = req("GET", f"/bundleIds?filter%5Bidentifier%5D={BUNDLE_ID}", tok=tok)
    existing = [x for x in d.get("data", []) if x["attributes"]["identifier"] == BUNDLE_ID]
    if existing:
        bid = existing[0]["id"]
        print(f"bundleId exists: {bid}")
    else:
        st, d = req("POST", "/bundleIds", {
            "data": {"type": "bundleIds",
                     "attributes": {"identifier": BUNDLE_ID, "name": BUNDLE_NAME,
                                    "platform": "IOS"}}}, tok)
        if st not in (200, 201):
            sys.exit(f"bundleId create failed {st}: {d}")
        bid = d["data"]["id"]
        print(f"bundleId created: {bid}")

    # 2. Capabilities (idempotent-ish; 409 conflict means already there)
    for cap in [
        {"capabilityType": "PUSH_NOTIFICATIONS"},
        {"capabilityType": "ICLOUD",
         "settings": [{"key": "ICLOUD_VERSION", "options": [{"key": "XCODE_6"}]}]},
    ]:
        body = {"data": {"type": "bundleIdCapabilities",
                         "attributes": cap,
                         "relationships": {"bundleId": {"data": {"type": "bundleIds",
                                                                 "id": bid}}}}}
        st, d = req("POST", "/bundleIdCapabilities", body, tok)
        print(f"capability {cap['capabilityType']}: HTTP {st}"
              + ("" if st in (200, 201) else f" {json.dumps(d)[:200]}"))

    # 3. Distribution certificate matching a local Apple Distribution identity
    local = subprocess.run(
        ["bash", "-c",
         'security find-certificate -c "Apple Distribution" -p | openssl x509 -noout -serial'],
        capture_output=True, text=True).stdout
    m = re.search(r"serial=([0-9A-F]+)", local)
    local_serial = m.group(1) if m else None
    print(f"local Apple Distribution serial: {local_serial}")

    st, d = req("GET", "/certificates?filter%5BcertificateType%5D=DISTRIBUTION&limit=50", tok=tok)
    certs = d.get("data", [])
    if not certs:
        sys.exit("no distribution certificate on the account")
    # Include every distribution cert so whichever identity is in the local keychain works.
    cert_ids = [c["id"] for c in certs]
    for c in certs:
        marker = " <-- local match" if (local_serial and
                  c["attributes"].get("serialNumber", "").upper() == local_serial.upper()) else ""
        print(f"cert {c['id']} serial={c['attributes'].get('serialNumber')}{marker}")

    # 4. Delete any prior profile with the same name, then create fresh
    st, d = req("GET", f"/profiles?filter%5Bname%5D={PROFILE_NAME.replace(' ', '%20')}", tok=tok)
    for p in d.get("data", []):
        req("DELETE", f"/profiles/{p['id']}", tok=tok)
        print(f"deleted old profile {p['id']}")

    st, d = req("POST", "/profiles", {
        "data": {"type": "profiles",
                 "attributes": {"name": PROFILE_NAME, "profileType": "IOS_APP_STORE"},
                 "relationships": {
                     "bundleId": {"data": {"type": "bundleIds", "id": bid}},
                     "certificates": {"data": [{"type": "certificates", "id": cid}
                                               for cid in cert_ids]}}}}, tok)
    if st not in (200, 201):
        sys.exit(f"profile create failed {st}: {json.dumps(d)[:500]}")
    content = d["data"]["attributes"]["profileContent"]
    raw = base64.b64decode(content)

    dest = os.path.expanduser(
        "~/Library/Developer/Xcode/UserData/Provisioning Profiles/TravelExpense_App_Store.mobileprovision")
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with open(dest, "wb") as f:
        f.write(raw)
    dest2 = os.path.expanduser(
        "~/Library/MobileDevice/Provisioning Profiles/TravelExpense_App_Store.mobileprovision")
    os.makedirs(os.path.dirname(dest2), exist_ok=True)
    with open(dest2, "wb") as f:
        f.write(raw)
    print(f"profile installed: {dest}")

    # 5. Show the entitlements Apple baked into the profile
    plist = subprocess.run(["security", "cms", "-D", "-i", dest],
                           capture_output=True).stdout
    ents = plistlib.loads(plist).get("Entitlements", {})
    print("profile entitlements:")
    print(json.dumps({k: str(v) for k, v in ents.items()}, indent=2))


if __name__ == "__main__":
    main()
