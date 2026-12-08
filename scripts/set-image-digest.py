#!/usr/bin/env python3
"""Set an image digest in a Helm values file without reformatting it.

The Build and Mirror workflows call this after an image has been built,
scanned, signed and given an SBOM. Argo CD then deploys the new digest.

    scripts/set-image-digest.py helm/online-boutique/values-dev.yaml frontend sha256:abc...

The service can be any key under `services:`, or the top-level `redis` and
`loadgenerator` blocks. The script only rewrites the matching
`image: { digest: "..." }` line, so comments and layout survive.
"""
import re
import sys

DIGEST = re.compile(r"^sha256:[0-9a-f]{64}$")


def set_digest(text: str, service: str, digest: str) -> str:
    # Top-level block (redis:, loadgenerator:) or a block nested under services:.
    block = re.compile(
        rf"(?m)^(?P<indent>[ ]*){re.escape(service)}:\n"
        rf"(?P<body>(?:(?P=indent)[ ]+.*\n)*?)"
        rf"(?P<line>(?P=indent)[ ]+image: \{{ digest: \")[^\"]*(?P<end>\" \}})"
    )
    new, count = block.subn(
        lambda m: f"{m['indent']}{service}:\n{m['body']}{m['line']}{digest}{m['end']}",
        text,
        count=1,
    )
    if count != 1:
        raise SystemExit(f"error: no `image: {{ digest: \"...\" }}` line found for '{service}'")
    return new


def main() -> None:
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    path, service, digest = sys.argv[1:]
    if not DIGEST.match(digest):
        raise SystemExit(f"error: '{digest}' is not a sha256 digest")
    with open(path) as f:
        text = f.read()
    updated = set_digest(text, service, digest)
    if updated != text:
        with open(path, "w") as f:
            f.write(updated)
        print(f"{service}: {digest}")
    else:
        print(f"{service}: already at {digest}")


if __name__ == "__main__":
    main()
