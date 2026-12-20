#!/usr/bin/env python3
"""
Zero-dependency App Store Connect API helper (Python 3 stdlib + openssl).
Works identically on Linux and macOS GitHub Actions runners.

Environment variables required:
  ASC_ISSUER_ID   - App Store Connect API Issuer ID (UUID)
  ASC_KEY_ID      - App Store Connect API Key ID (10 chars)
  ASC_KEY_PATH    - Path to AuthKey_<KEY_ID>.p8 file

Commands:
  ensure-bundle-id <bundle_id> <name>
  check-app <bundle_id>
  next-build-number <bundle_id>
  ensure-internal-group <bundle_id> [group_name]
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE_URL = "https://api.appstoreconnect.apple.com"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_to_raw_es256(der: bytes) -> bytes:
    if len(der) < 8 or der[0] != 0x30:
        raise ValueError("Invalid DER ECDSA signature")
    idx = 2
    if der[1] & 0x80:
        idx += der[1] & 0x7F
    if der[idx] != 0x02:
        raise ValueError("Expected ASN.1 INTEGER for r")
    r_len = der[idx + 1]
    r_bytes = der[idx + 2 : idx + 2 + r_len]
    idx = idx + 2 + r_len
    if der[idx] != 0x02:
        raise ValueError("Expected ASN.1 INTEGER for s")
    s_len = der[idx + 1]
    s_bytes = der[idx + 2 : idx + 2 + s_len]
    r_int = int.from_bytes(r_bytes, "big")
    s_int = int.from_bytes(s_bytes, "big")
    return r_int.to_bytes(32, "big") + s_int.to_bytes(32, "big")


def make_jwt() -> str:
    issuer_id = os.environ["ASC_ISSUER_ID"].strip()
    key_id = os.environ["ASC_KEY_ID"].strip()
    key_path = os.environ["ASC_KEY_PATH"].strip()

    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {
        "iss": issuer_id,
        "iat": now - 30,
        "exp": now + 1140,
        "aud": "appstoreconnect-v1",
    }
    signing_input = (
        b64url(json.dumps(header, separators=(",", ":")).encode("utf-8"))
        + "."
        + b64url(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
    ).encode("ascii")

    proc = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", key_path],
        input=signing_input,
        capture_output=True,
        check=True,
    )
    raw_sig = der_to_raw_es256(proc.stdout)
    return signing_input.decode("ascii") + "." + b64url(raw_sig)


def api_request(method: str, path: str, body: dict = None) -> dict:
    token = make_jwt()
    url = BASE_URL + path
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/json")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as exc:
        err_body = exc.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"ASC API {method} {path} failed ({exc.code}): {err_body}")


def ensure_bundle_id(bundle_id: str, name: str) -> str:
    q = urllib.parse.urlencode({"filter[identifier]": bundle_id})
    res = api_request("GET", f"/v1/bundleIds?{q}")
    for item in res.get("data", []):
        if item.get("attributes", {}).get("identifier") == bundle_id:
            print(f"Bundle ID already registered: {bundle_id} (id={item['id']})")
            return item["id"]

    created = api_request(
        "POST",
        "/v1/bundleIds",
        {
            "data": {
                "type": "bundleIds",
                "attributes": {
                    "identifier": bundle_id,
                    "name": name,
                    "platform": "IOS",
                },
            }
        },
    )
    bid = created["data"]["id"]
    print(f"Registered new Bundle ID: {bundle_id} (id={bid})")
    return bid


def find_app(bundle_id: str):
    q = urllib.parse.urlencode({"filter[bundleId]": bundle_id})
    res = api_request("GET", f"/v1/apps?{q}")
    for item in res.get("data", []):
        if item.get("attributes", {}).get("bundleId") == bundle_id:
            return item
    return None


def next_build_number(bundle_id: str) -> int:
    app = find_app(bundle_id)
    if not app:
        return 1
    app_id = app["id"]
    q = urllib.parse.urlencode({"filter[app]": app_id, "sort": "-uploadedDate", "limit": "20"})
    res = api_request("GET", f"/v1/builds?{q}")
    max_num = 0
    for b in res.get("data", []):
        ver = str(b.get("attributes", {}).get("version", "0"))
        if ver.isdigit():
            max_num = max(max_num, int(ver))
    return max_num + 1


def ensure_internal_group(bundle_id: str, group_name: str = "Internal Testers"):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    res = api_request("GET", f"/v1/apps/{app_id}/betaGroups")
    group_id = None
    for g in res.get("data", []):
        attrs = g.get("attributes", {})
        if attrs.get("isInternalGroup"):
            group_id = g["id"]
            print(f"Internal beta group already exists: {attrs.get('name')} (id={group_id})")
            break

    if not group_id:
        created = api_request(
            "POST",
            "/v1/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {
                        "name": group_name,
                        "isInternalGroup": True,
                        "hasAccessToAllBuilds": True,
                    },
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}}
                    },
                }
            },
        )
        group_id = created["data"]["id"]
        print(f"Created internal beta group with automatic build access: {group_id}")

    # Automatically invite all team users (Account Holder / Admin) if not already in group
    existing = api_request("GET", f"/v1/betaGroups/{group_id}/betaTesters").get("data", [])
    existing_emails = {
        (t.get("attributes", {}).get("email") or "").lower()
        for t in existing
    }
    users = api_request("GET", "/v1/users").get("data", [])
    for u in users:
        attrs = u.get("attributes", {})
        email = (attrs.get("username") or "").strip()
        if not email or email.lower() in existing_emails:
            continue
        first = attrs.get("firstName") or "Team"
        last = attrs.get("lastName") or "Tester"
        try:
            invited = api_request(
                "POST",
                "/v1/betaTesters",
                {
                    "data": {
                        "type": "betaTesters",
                        "attributes": {
                            "email": email,
                            "firstName": first,
                            "lastName": last,
                        },
                        "relationships": {
                            "betaGroups": {
                                "data": [{"type": "betaGroups", "id": group_id}]
                            }
                        },
                    }
                },
            )
            print(f"Invited internal tester {email} (id={invited['data']['id']})")
        except Exception as exc:
            print(f"Skipping tester {email}: {exc}")


def list_builds(bundle_id: str):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    q = urllib.parse.urlencode({"filter[app]": app_id, "sort": "-uploadedDate", "limit": "10"})
    res = api_request("GET", f"/v1/builds?{q}")
    print(f"=== TestFlight Builds for {bundle_id} (app_id={app_id}) ===")
    for b in res.get("data", []):
        a = b.get("attributes", {})
        print(
            f"  - Build {a.get('version')} | state={a.get('processingState')} | "
            f"expired={a.get('expired')} | uploaded={a.get('uploadedDate')}"
        )


def inspect_and_disable_xcode_cloud(bundle_id: str, disable: bool = True):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    q = urllib.parse.urlencode({"filter[app]": app_id})
    products = api_request("GET", f"/v1/ciProducts?{q}").get("data", [])
    if not products:
        print(f"No Xcode Cloud ciProducts found for {bundle_id} (app_id={app_id}).")
        return

    for prod in products:
        pid = prod["id"]
        pname = prod.get("attributes", {}).get("name")
        print(f"=== Xcode Cloud Product: {pname} (id={pid}) ===")
        workflows = api_request("GET", f"/v1/ciProducts/{pid}/workflows").get("data", [])
        if not workflows:
            print("  (No workflows configured)")
            continue
        for wf in workflows:
            wid = wf["id"]
            attrs = wf.get("attributes", {})
            wname = attrs.get("name")
            enabled = attrs.get("isEnabled")
            print(f"  Workflow: {wname} (id={wid}) | isEnabled={enabled}")

            # Show recent build runs for visibility
            try:
                runs = api_request("GET", f"/v1/ciWorkflows/{wid}/buildRuns?limit=5").get("data", [])
                for r in runs:
                    ra = r.get("attributes", {})
                    print(
                        f"    - Run #{ra.get('number')} | progress={ra.get('executionProgress')} | "
                        f"status={ra.get('completionStatus')} | started={ra.get('startedDate')}"
                    )
            except Exception as exc:
                print(f"    (Could not fetch buildRuns: {exc})")

            if disable and enabled:
                try:
                    updated = api_request(
                        "PATCH",
                        f"/v1/ciWorkflows/{wid}",
                        {
                            "data": {
                                "type": "ciWorkflows",
                                "id": wid,
                                "attributes": {"isEnabled": False},
                            }
                        },
                    )
                    new_enabled = updated.get("data", {}).get("attributes", {}).get("isEnabled")
                    print(f"  ✅ Disabled Xcode Cloud workflow '{wname}' (isEnabled={new_enabled})")
                except Exception as exc:
                    print(f"  ⚠️ Failed to disable workflow '{wname}': {exc}")


def check_review(bundle_id: str, submission_id: str = ""):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    a_attrs = app.get("attributes", {})
    print(f"=== App Store Review Status for {bundle_id} (app_id={app_id}) ===")
    print(
        f"  App Name={a_attrs.get('name')} | primaryLocale={a_attrs.get('primaryLocale')} | "
        f"sku={a_attrs.get('sku')}"
    )

    # 1. App Store Versions + Build + AppStoreReviewDetail
    versions_res = api_request(
        "GET",
        f"/v1/apps/{app_id}/appStoreVersions?include=build,appStoreReviewDetail&limit=10",
    )
    included_map = {
        (inc.get("type"), inc.get("id")): inc
        for inc in versions_res.get("included", [])
    }
    print("\n--- App Store Versions ---")
    for v in versions_res.get("data", []):
        va = v.get("attributes", {})
        rels = v.get("relationships", {})
        b_ref = (rels.get("build") or {}).get("data")
        b_ver = None
        if b_ref:
            b_obj = included_map.get((b_ref.get("type"), b_ref.get("id")), {})
            b_ver = b_obj.get("attributes", {}).get("version")
        print(
            f"  Version {va.get('versionString')} (id={v['id']}) | "
            f"appStoreState={va.get('appStoreState')} | build={b_ver} | "
            f"releaseType={va.get('releaseType')} | created={va.get('createdDate')}"
        )

        # App Review Detail (Notes + Contact completeness + Attachments)
        d_ref = (rels.get("appStoreReviewDetail") or {}).get("data")
        detail_obj = None
        if d_ref:
            detail_obj = included_map.get((d_ref.get("type"), d_ref.get("id")))
        if not detail_obj:
            try:
                detail_obj = api_request(
                    "GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail"
                ).get("data")
            except Exception as exc:
                print(f"    (Could not fetch appStoreReviewDetail: {exc})")

        if detail_obj:
            da = detail_obj.get("attributes", {})
            contact_ok = all(
                bool((da.get(k) or "").strip())
                for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
            )
            notes = da.get("notes") or ""
            print(
                f"    ReviewDetail id={detail_obj['id']} | contactComplete={contact_ok} | "
                f"demoAccountRequired={da.get('demoAccountRequired')} | notesLen={len(notes)}"
            )
            if notes:
                print("    --- Review Notes ---")
                for line in notes.splitlines():
                    print(f"      {line}")
                print("    --- End Review Notes ---")
            else:
                print("    ⚠️ Review Notes is EMPTY!")

            try:
                atts = api_request(
                    "GET",
                    f"/v1/appStoreReviewDetails/{detail_obj['id']}/appStoreReviewAttachments",
                ).get("data", [])
                print(f"    Review Attachments ({len(atts)}):")
                for att in atts:
                    aa = att.get("attributes", {})
                    st = (aa.get("assetDeliveryState") or {}).get("state")
                    errs = (aa.get("assetDeliveryState") or {}).get("errors")
                    print(
                        f"      - {aa.get('fileName')} | size={aa.get('fileSize')} | "
                        f"state={st} | errors={errs}"
                    )
            except Exception as exc:
                print(f"    (Could not fetch review attachments: {exc})")

    # 2. Review Submissions (all recent + specific submission_id if given)
    print("\n--- Review Submissions ---")
    try:
        subs_res = api_request(
            "GET",
            f"/v1/apps/{app_id}/reviewSubmissions?include=items&limit=10",
        )
        sub_inc = {
            (inc.get("type"), inc.get("id")): inc
            for inc in subs_res.get("included", [])
        }
        for s in subs_res.get("data", []):
            sa = s.get("attributes", {})
            print(
                f"  Submission id={s['id']} | platform={sa.get('platform')} | "
                f"state={sa.get('state')} | submittedDate={sa.get('submittedDate')}"
            )
            item_refs = ((s.get("relationships") or {}).get("items") or {}).get("data", [])
            for iref in item_refs:
                iobj = sub_inc.get((iref.get("type"), iref.get("id")), {})
                ia = iobj.get("attributes", {})
                irels = iobj.get("relationships", {})
                targets = [
                    f"{k}:{v['data']['type']}/{v['data']['id']}"
                    for k, v in irels.items()
                    if isinstance(v, dict) and v.get("data")
                ]
                print(
                    f"    - Item id={iref.get('id')} | state={ia.get('state')} | "
                    f"targets={', '.join(targets) or 'n/a'}"
                )
    except Exception as exc:
        print(f"  (Could not list reviewSubmissions: {exc})")

    if submission_id:
        print(f"\n--- Direct Submission Lookup ({submission_id}) ---")
        try:
            sres = api_request(
                "GET", f"/v1/reviewSubmissions/{submission_id}?include=items"
            )
            s = sres.get("data", {})
            sa = s.get("attributes", {})
            print(
                f"  id={s.get('id')} | state={sa.get('state')} | "
                f"submittedDate={sa.get('submittedDate')} | platform={sa.get('platform')}"
            )
            for inc in sres.get("included", []):
                if inc.get("type") == "reviewSubmissionItems":
                    ia = inc.get("attributes", {})
                    print(f"    - Item id={inc.get('id')} | state={ia.get('state')}")
        except Exception as exc:
            print(f"  (Direct lookup failed: {exc})")


def main():
    if len(sys.argv) < 2:
        print(
            "Usage: asc_helper.py <ensure-bundle-id|check-app|next-build-number|"
            "ensure-internal-group|list-apps|list-builds|disable-xcode-cloud|"
            "check-xcode-cloud|check-review> ..."
        )
        sys.exit(2)
    cmd = sys.argv[1]
    if cmd == "ensure-bundle-id":
        ensure_bundle_id(sys.argv[2], sys.argv[3])
    elif cmd == "check-app":
        app = find_app(sys.argv[2])
        if app:
            attrs = app.get("attributes", {})
            print(f"FOUND app_id={app['id']} name={attrs.get('name')} bundleId={attrs.get('bundleId')}")
            sys.exit(0)
        else:
            print(f"NOT_FOUND bundleId={sys.argv[2]}")
            sys.exit(3)
    elif cmd == "next-build-number":
        print(next_build_number(sys.argv[2]))
    elif cmd == "ensure-internal-group":
        gname = sys.argv[3] if len(sys.argv) > 3 else "Internal Testers"
        ensure_internal_group(sys.argv[2], gname)
    elif cmd == "list-apps":
        res = api_request("GET", "/v1/apps?limit=50")
        for item in res.get("data", []):
            a = item.get("attributes", {})
            print(f"  - {a.get('name')} | {a.get('bundleId')} | id={item['id']}")
    elif cmd == "list-builds":
        list_builds(sys.argv[2])
    elif cmd == "check-xcode-cloud":
        inspect_and_disable_xcode_cloud(sys.argv[2], disable=False)
    elif cmd == "disable-xcode-cloud":
        inspect_and_disable_xcode_cloud(sys.argv[2], disable=True)
    elif cmd == "check-review":
        sub_id = sys.argv[3] if len(sys.argv) > 3 else ""
        check_review(sys.argv[2], sub_id)
    else:
        print(f"Unknown command: {cmd}")
        sys.exit(2)


if __name__ == "__main__":
    main()
