"""Localize subscription display name + description (and group name) in App Store Connect.

  ASC_KEY_ID=.. ASC_ISSUER_ID=.. ASC_KEY="$(cat AuthKey.p8)" python3 tools/iap_localize.py [--dry-run]

en-US is left as-is; other English locales copy it. Needs: pip install pyjwt cryptography
"""
import json, os, sys, time, urllib.request, urllib.error
from pathlib import Path
import jwt

BUNDLE = "com.port443.kaal"
GROUP_NAME = "TaskEra Pro"
DRY = "--dry-run" in sys.argv
T = json.loads((Path(__file__).parent / "iap_texts.json").read_text(encoding="utf-8"))
API = "https://api.appstoreconnect.apple.com/v1"


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100,
                       "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY"], "ES256",
                      headers={"kid": os.environ["ASC_KEY_ID"]})


def call(method, path, body=None):
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(),
                                          "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"{method} {path}: {e.code} {e.read().decode()[:400]}")


def upsert(kind, parent_rel, parent_type, parent_id, existing, locale, attrs):
    cur = existing.get(locale)
    if cur and all(cur["attributes"].get(k) == v for k, v in attrs.items()):
        return "same"
    if DRY:
        return "would " + ("update" if cur else "create")
    if cur:
        try:
            call("PATCH", f"/{kind}/{cur['id']}", {"data": {"type": kind, "id": cur["id"], "attributes": attrs}})
        except RuntimeError as e:
            if "UNMODIFIABLE" not in str(e):
                raise
            # Apple locks approved (ACTIVE) texts; the live one stays.
            return "locked, live: " + " / ".join(str(cur["attributes"].get(k)) for k in attrs)
        return "updated"
    call("POST", f"/{kind}", {"data": {"type": kind, "attributes": {**attrs, "locale": locale},
                                       "relationships": {parent_rel: {"data": {"type": parent_type, "id": parent_id}}}}})
    return "created"


def main():
    # Validate Apple's limits up front (name 30, description 45).
    for loc, v in T["locales"].items():
        for k, s in v.items():
            lim = 30 if k.endswith("name") else 45
            assert len(s) <= lim, f"{loc}.{k} is {len(s)} > {lim}: {s}"

    app = call("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"][0]
    groups = call("GET", f"/apps/{app['id']}/subscriptionGroups?include=subscriptions&limit=50")
    subs = [i for i in groups.get("included", []) if i["type"] == "subscriptions"]
    fails = 0

    for g in groups["data"]:
        ex = {d["attributes"]["locale"]: d for d in
              call("GET", f"/subscriptionGroups/{g['id']}/subscriptionGroupLocalizations?limit=200")["data"]}
        name = ex["en-US"]["attributes"]["name"] if "en-US" in ex else GROUP_NAME
        for loc in [*T["locales"], *T["english"]]:
            try:
                r = upsert("subscriptionGroupLocalizations", "subscriptionGroup", "subscriptionGroups",
                           g["id"], ex, loc, {"name": T["locales"].get(loc, {}).get("group_name", name)})
            except RuntimeError as e:
                r, fails = f"FAIL {e}", fails + 1
            print(f"group {g['attributes']['referenceName']:<20} {loc:<8} {r}")

    for s in subs:
        pid = s["attributes"]["productId"]
        kind = "annual" if "annual" in pid or "year" in pid else "monthly"
        ex = {d["attributes"]["locale"]: d for d in
              call("GET", f"/subscriptions/{s['id']}/subscriptionLocalizations?limit=200")["data"]}
        en = ex.get("en-US", {}).get("attributes", {})
        print(f"{pid}: en-US = {en.get('name')!r} / {en.get('description')!r}")
        pre = "basic_" if ".basic." in pid else ""
        todo = {loc: {"name": v[pre + kind + "_name"], "description": v[pre + kind + "_desc"]}
                for loc, v in T["locales"].items()}
        if en:
            todo.update({loc: {"name": en["name"], "description": en.get("description") or ""} for loc in T["english"]})
        for loc, attrs in todo.items():
            try:
                r = upsert("subscriptionLocalizations", "subscription", "subscriptions", s["id"], ex, loc, attrs)
            except RuntimeError as e:
                r, fails = f"FAIL {e}", fails + 1
            print(f"  {loc:<8} {r}")
    print(f"done, {fails} failures")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
