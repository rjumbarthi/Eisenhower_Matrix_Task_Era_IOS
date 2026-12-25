"""List App Asset Library screenshots by review state; --delete removes the unapproved ones.

Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY and: pip install pyjwt cryptography
"""
import collections, json, os, sys, time, urllib.request, urllib.error
import jwt

API = "https://api.appstoreconnect.apple.com/v1"
KEEP = {"APPROVED", "ACCEPTED"}
DELETE = "--delete" in sys.argv


def call(method, path):
    now = int(time.time())
    tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100,
                      "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY"], "ES256",
                     headers={"kid": os.environ["ASC_KEY_ID"]})
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, method=method, headers={"Authorization": "Bearer " + tok})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{method} {path}: {e.code} {e.read().decode()[:300]}")


app = call("GET", "/apps?filter%5BbundleId%5D=com.port443.kaal")["data"][0]["id"]
lib = call("GET", f"/apps/{app}/assetLibrary")["data"]["id"]
images, url = [], f"/appAssetLibraries/{lib}/images?limit=200"
while url:
    page = call("GET", url)
    images += page["data"]
    url = page.get("links", {}).get("next")

print("total images:", len(images))
for (state, cat), n in sorted(collections.Counter(
        (i["attributes"].get("state"), i["attributes"].get("category")) for i in images).items(), key=str):
    print(f"  {state} / {cat}: {n}")
targets = [i for i in images if i["attributes"].get("state") not in KEEP]
print("not approved:", len(targets))

placed = collections.Counter()
for i in targets:
    for p in call("GET", f"/appAssetLibraryImages/{i['id']}/placements?limit=200")["data"]:
        placed[p["attributes"].get("state")] += 1
print("placements using them:", dict(placed))

if DELETE:
    done, failed = 0, []
    for i in targets:
        try:
            call("DELETE", f"/appAssetLibraryImages/{i['id']}")
            done += 1
        except RuntimeError as e:
            failed.append(str(e))
    print("deleted:", done, "failed:", len(failed))
    for e in failed[:5]:
        print(" ", e)
