"""Create the Basic monthly/annual subscriptions next to Pro in App Store Connect.

  python3 tools/iap_create_basic.py [--dry-run]     (same env vars as iap_localize.py)

Safe to re-run: whatever already exists is left alone.
"""
import sys

from iap_localize import API, BUNDLE, DRY, call

PLANS = [  # productId, period, USD price, display name, description
    ("com.port443.kaal.basic.monthly", "ONE_MONTH", "0.99",
     "TaskEra Basic Monthly", "No ads. Billed monthly"),
    ("com.port443.kaal.basic.annual", "ONE_YEAR", "9.99",
     "TaskEra Basic Annual", "No ads. Billed yearly"),
]
LEVEL = 2  # Pro is level 1, so Pro -> Basic is a downgrade


def pages(path):
    while path:
        r = call("GET", path)
        yield r
        path = r.get("links", {}).get("next")


def rows(path):
    return [d for r in pages(path) for d in r["data"]]


def link(kind, id_):
    return {"data": {"type": kind, "id": id_}}


def post(kind, attributes=None, **relationships):
    data = {"type": kind, "relationships": relationships}
    if attributes:
        data["attributes"] = attributes
    return call("POST", f"/{kind}", {"data": data})["data"]


def main():
    app = call("GET", f"/apps?filter[bundleId]={BUNDLE}")["data"][0]
    found = {}
    for g in rows(f"/apps/{app['id']}/subscriptionGroups?limit=50"):
        for s in rows(f"/subscriptionGroups/{g['id']}/subscriptions?limit=50"):
            a = s["attributes"]
            found[a["productId"]] = (g, s)
            print(f"have {a['productId']}: {a.get('subscriptionPeriod')} level {a.get('groupLevel')} {a.get('state')}")
    group = found["com.port443.kaal.pro.monthly"][0]
    print("group:", group["attributes"]["referenceName"])
    territories = [t["id"] for t in rows("/territories?limit=200")]

    for pid, period, usd, name, desc in PLANS:
        sub = found[pid][1] if pid in found else None
        print(f"{pid}: {'exists' if sub else 'missing'}, ${usd}, {len(territories)} territories")
        if DRY:
            continue
        if not sub:
            sub = post("subscriptions",
                       {"name": name, "productId": pid, "subscriptionPeriod": period, "groupLevel": LEVEL},
                       group=link("subscriptionGroups", group["id"]))
            print("  created")
        sid = sub["id"]

        locales = [d["attributes"]["locale"] for d in rows(f"/subscriptions/{sid}/subscriptionLocalizations")]
        if "en-US" not in locales:
            post("subscriptionLocalizations", {"locale": "en-US", "name": name, "description": desc},
                 subscription=link("subscriptions", sid))
            print("  en-US name added")

        try:
            post("subscriptionAvailabilities", {"availableInNewTerritories": True},
                 subscription=link("subscriptions", sid),
                 availableTerritories={"data": [{"type": "territories", "id": t} for t in territories]})
            print("  availability set")
        except RuntimeError as e:
            if ": 409 " not in str(e):
                raise
            print("  availability already set")

        # Apple needs one price per territory: take the US price point and its equivalents.
        base = next(p for p in rows(f"/subscriptions/{sid}/pricePoints?filter[territory]=USA&limit=200")
                    if float(p["attributes"]["customerPrice"]) == float(usd))
        priced = set()
        for r in pages(f"/subscriptions/{sid}/prices?include=territory&limit=200"):
            priced |= {d["relationships"]["territory"]["data"]["id"] for d in r["data"]}
        points = {"USA": base["id"]}
        for p in rows(f"{API}/subscriptionPricePoints/{base['id']}/equalizations?include=territory&limit=200"):
            points[p["relationships"]["territory"]["data"]["id"]] = p["id"]
        fails = 0
        for territory, point in points.items():
            if territory in priced:
                continue
            try:
                post("subscriptionPrices", subscription=link("subscriptions", sid),
                     subscriptionPricePoint=link("subscriptionPricePoints", point))
            except RuntimeError as e:
                fails += 1
                print(f"  {territory} FAIL {e}")
        print(f"  priced {len(points) - len(priced) - fails} new territories, {fails} failures")
        if fails:
            sys.exit(1)


if __name__ == "__main__":
    main()
