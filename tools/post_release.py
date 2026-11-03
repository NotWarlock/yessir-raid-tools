#!/usr/bin/env python3
"""Build the addon zip and post it, with the changelog entry, to a Discord channel webhook.

Setup (once): in Discord, channel settings > Integrations > Webhooks > New Webhook > Copy URL.
In GitHub: repo Settings > Secrets and variables > Actions > New repository secret,
name DISCORD_WEBHOOK_URL, value the URL. After that every push to main that changes the
version in YessirRaidTools.toc posts a release. Run it by hand from the Actions tab too
(workflow "Release to Discord" > Run workflow).

Local test without posting:  python3 tools/post_release.py --dry-run
"""
import io, json, os, re, sys, urllib.request, urllib.error, uuid, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = "YessirRaidTools"
LIMIT = 3500  # embed descriptions allow 4096; leave room


def version():
    toc = open(os.path.join(ROOT, ADDON, ADDON + ".toc"), encoding="utf-8").read()
    return re.search(r"^## Version:\s*(\S+)", toc, re.M).group(1)


def changelog(ver):
    text = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
    m = re.search(r"^## v" + re.escape(ver) + r"\s*\n(.*?)(?=^## v|\Z)", text, re.M | re.S)
    body = (m.group(1).strip() if m else "No changelog entry for this version.")
    return body if len(body) <= LIMIT else body[:LIMIT].rsplit(" ", 1)[0] + " ..."


def build_zip(ver, out_dir):
    path = os.path.join(out_dir, f"{ADDON}-v{ver}.zip")
    base = os.path.join(ROOT, ADDON)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for d, _, files in os.walk(base):
            for f in sorted(files):
                full = os.path.join(d, f)
                z.write(full, os.path.join(ADDON, os.path.relpath(full, base)))
    return path


def multipart(fields, filename, data):
    b = uuid.uuid4().hex
    out = io.BytesIO()
    for k, v in fields.items():
        out.write(f'--{b}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode())
    out.write(f'--{b}\r\nContent-Disposition: form-data; name="files[0]"; filename="{filename}"\r\n'
              f'Content-Type: application/zip\r\n\r\n'.encode())
    out.write(data)
    out.write(f"\r\n--{b}--\r\n".encode())
    return out.getvalue(), f"multipart/form-data; boundary={b}"


def main():
    dry = "--dry-run" in sys.argv
    ver = version()
    zip_path = build_zip(ver, os.environ.get("RUNNER_TEMP", "/tmp"))
    size = os.path.getsize(zip_path)
    payload = {
        "username": "Yessir Raid Tools",
        "allowed_mentions": {"parse": []},
        "embeds": [{
            "title": f"Yessir Raid Tools v{ver}",
            "description": changelog(ver) + "\n\n**Download:** the zip attached below. Unzip it into `Interface\\AddOns\\` and `/reload`.",
            "color": 0xC8784A,
        }],
    }
    print(f"version {ver}, zip {zip_path} ({size / 1e6:.1f} MB)")
    if size > 8 * 1024 * 1024:
        sys.exit("zip is over 8 MB; Discord webhooks may refuse it")
    if dry:
        print(json.dumps(payload, indent=2))
        return
    url = os.environ.get("DISCORD_WEBHOOK_URL", "").strip()
    if not url:
        print("::warning::DISCORD_WEBHOOK_URL is not set; nothing posted.")
        return
    body, ctype = multipart({"payload_json": json.dumps(payload)}, os.path.basename(zip_path), open(zip_path, "rb").read())
    req = urllib.request.Request(url, data=body, method="POST",
                                 headers={"Content-Type": ctype, "User-Agent": "YessirRaidTools-Release/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            print("posted to Discord:", r.status)
    except urllib.error.HTTPError as e:
        sys.exit(f"Discord refused the post: {e.code} {e.read().decode(errors='replace')[:300]}")


if __name__ == "__main__":
    main()
