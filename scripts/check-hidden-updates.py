#!/usr/bin/env python3
"""List pinned images with a newer version that Renovate won't offer.

Renovate only compares tags of the same shape (10.11.11 never becomes 12.4, nor
2.0.23 become 2.1.4-alpine) and skips the rest silently. This compares version
numbers whatever the shape. Prints a markdown report; standard library only.
"""
import concurrent.futures
import json
import pathlib
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

# Image -> pattern for tags that look newer but aren't.
IGNORE = {
    "ghcr.io/linuxserver/sonarr": r"5\.14",  # mislabelled 2.0.0.5344 build
}

# A larger major jump is a date or build number, not a release.
MAX_MAJOR_JUMP = 3

VERSION = re.compile(r"^v?(\d+(?:\.\d+)*)([^-]*)(?:-(.*))?$")
UNSTABLE = re.compile(
    r"alpha|beta|rc|dev|nightly|pre|debug|unstable|test|snapshot|version-|\d[ab]\d", re.I)
IMAGE = re.compile(r"^\s*(?:- )?image:\s*(?:&\S+\s+)?['\"]?([\w./-]+:[\w.-]+(?:@sha256:\w+)?)")
KEY = re.compile(r"^(\s*)(?:- )?(repository|tag):\s*(?:&\S+\s+)?['\"]?([\w./-]+(?:@sha256:\w+)?)")


def parse(tag):
    m = VERSION.match(tag)
    return m and (tuple(map(int, m[1].split("."))), m[2], m[3] or "")


def pinned(root):
    """Map image:tag to the files that pin it."""
    found = {}
    for path in sorted(root.rglob("*.yaml")):
        last = {}
        for number, line in enumerate(path.read_text().splitlines()):
            image = None
            if m := IMAGE.match(line):
                image = m[1]
            elif m := KEY.match(line):
                last[m[2]] = (number, m[1], m[3])
                if len(last) == 2:
                    repo, tag = last["repository"], last["tag"]
                    if repo[1] == tag[1] and abs(repo[0] - tag[0]) <= 5:
                        image = f"{repo[2]}:{tag[2]}"
                        last = {}
            if image:
                found.setdefault(image, set()).add(str(path))
    return found


def get(url, headers):
    for attempt in range(5):
        try:
            request = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(request, timeout=40) as response:
                return json.load(response), response.headers
        except urllib.error.HTTPError as error:
            if error.code == 401 and "Authorization" not in headers:
                challenge = dict(re.findall(r'(\w+)="([^"]*)"', error.headers["WWW-Authenticate"]))
                query = urllib.parse.urlencode(
                    {k: v for k, v in challenge.items() if k in ("service", "scope")})
                token, _ = get(f"{challenge['realm']}?{query}", {})
                headers["Authorization"] = f"Bearer {token.get('token') or token['access_token']}"
            elif error.code == 429 and attempt < 4:
                time.sleep(15 * (attempt + 1))
            else:
                raise
    raise RuntimeError("gave up after retries")


def list_tags(name):
    host, _, repo = name.partition("/")
    if not repo or "." not in host:
        host, repo = "docker.io", name
    if host in ("docker.io", "registry.hub.docker.com"):
        host = "registry-1.docker.io"
        repo = repo if "/" in repo else f"library/{repo}"
    url, headers, tags = f"https://{host}/v2/{repo}/tags/list?n=1000", {}, []
    while url:
        body, response = get(url, headers)
        tags += body.get("tags") or []
        link = re.search(r'<([^>]+)>;\s*rel="?next', response.get("Link") or "")
        url = urllib.parse.urljoin(url, link[1]) if link else None
    return tags


def newer_hidden(tag, tags, ignore=None):
    """The newest tag beyond everything Renovate can reach from `tag`, if any."""
    current = parse(tag)
    reachable, best = current[0], None
    for candidate in tags:
        version = parse(candidate)
        if not version or UNSTABLE.search(candidate):
            continue
        if ignore and re.match(ignore, candidate):
            continue
        if any(part >= 20000000 for part in version[0][1:]):  # datestamped build
            continue
        same_shape = len(version[0]) == len(current[0]) and version[1:] == current[1:]
        if same_shape:
            reachable = max(reachable, version[0])
        elif len(version[0]) >= 2 and version[0][0] <= current[0][0] + MAX_MAJOR_JUMP:
            # On equal versions the shortest tag is the most useful to read.
            key = (version[0], -len(candidate))
            if best is None or key > best[0]:
                best = (key, candidate)
    if best and best[0][0] > reachable and best[0][0][:len(reachable)] != reachable:
        return best[1]
    return None


def check(image):
    image, _, digest = image.partition("@")
    name, tag = image.rsplit(":", 1)
    if not parse(tag):
        # Renovate follows a moving tag by its digest.
        return ("ok" if digest else "unversioned"), None
    try:
        hidden = newer_hidden(tag, list_tags(name), IGNORE.get(name))
    except Exception as error:  # one bad registry must not hide the others
        return "failed", str(error)
    return ("hidden", hidden) if hidden else ("ok", None)


def main():
    images = pinned(pathlib.Path("cluster"))
    if not images:
        sys.exit("no pinned images found; run from the repository root")
    names = sorted(images)
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        results = dict(zip(names, pool.map(check, names)))
    by_status = {s: [i for i in names if results[i][0] == s]
                 for s in ("hidden", "failed", "unversioned")}

    print(f"Checked {len(names)} pinned images for newer versions Renovate can't offer, "
          "because their tags have a different shape from the one pinned.\n")
    if by_status["hidden"]:
        print("| Pinned | Newest | File |\n|---|---|---|")
        for image in by_status["hidden"]:
            files = "<br>".join(f"`{f}`" for f in sorted(images[image]))
            print(f"| `{image.partition('@')[0]}` | `{results[image][1]}` | {files} |")
        print("\nChange the tag by hand, to a plain version where there is one. "
              "For a false alarm, add the tag to `IGNORE` in `scripts/check-hidden-updates.py`.")
    else:
        print("Nothing hidden.")
    if by_status["failed"]:
        print("\n**Couldn't check:**\n")
        for image in by_status["failed"]:
            print(f"- `{image}`: {results[image][1]}")
    if by_status["unversioned"]:
        print("\n**No comparable version in the tag:** "
              + ", ".join(f"`{i}`" for i in by_status["unversioned"]))
    # 3 = something to report, distinct from a crash (1).
    sys.exit(3 if by_status["hidden"] or by_status["failed"] else 0)


if __name__ == "__main__":
    main()
