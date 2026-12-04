#!/usr/bin/env python3
"""HEAD-check every mp4 in the bundled lineup.

This is not a required pull-request check. Run it when you want to confirm
the archive.org files still answer:

    python3 scripts/check_lineup_urls.py

A non-zero exit means at least one URL failed. Redirects to a data node are
followed. A response is accepted when the final status is 200 or 206 and the
content type is video, mp4, or an unspecified binary stream.
"""
import json
import os
import sys
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LINEUP = os.path.join(ROOT, "Sources", "SpelunkrCore", "Resources", "lineup.json")
UA = "spelunkr-lineup-check/1.0"


def download_url(archive_id, filename):
    return "https://archive.org/download/{}/{}".format(
        urllib.parse.quote(archive_id, safe=""),
        urllib.parse.quote(filename, safe=""),
    )


def check(url):
    request = urllib.request.Request(url, method="HEAD", headers={"User-Agent": UA})
    try:
        with urllib.request.urlopen(request, timeout=45) as response:
            status = getattr(response, "status", 200)
            ctype = (response.headers.get("Content-Type") or "").lower()
    except Exception as exc:
        return False, str(exc)
    if status not in (200, 206):
        return False, "HTTP {}".format(status)
    if ctype and "mp4" not in ctype and "video" not in ctype and "octet-stream" not in ctype:
        return False, "content-type {}".format(ctype)
    return True, "HTTP {}".format(status)


def main():
    with open(LINEUP) as handle:
        lineup = json.load(handle)
    jobs = []
    seen = set()
    for channel in lineup["channels"]:
        for item in channel["versions"][0]["items"]:
            key = (item["archiveID"], item["file"])
            if key in seen:
                continue
            seen.add(key)
            jobs.append((channel["id"], item["title"], download_url(item["archiveID"], item["file"])))
    print("Checking {} files".format(len(jobs)), flush=True)
    failed = []
    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = {pool.submit(check, url): (channel, title, url) for channel, title, url in jobs}
        done = 0
        for future in as_completed(futures):
            channel, title, url = futures[future]
            ok, detail = future.result()
            done += 1
            if not ok:
                failed.append((channel, title, detail, url))
                print("FAIL {} {} ({})".format(channel, title, detail), flush=True)
            elif done % 40 == 0:
                print("  {}/{}".format(done, len(jobs)), flush=True)
    print("{} ok, {} failed".format(len(jobs) - len(failed), len(failed)))
    if failed:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
