#!/usr/bin/env python3
# Mimic `copy in browser -> pbpaste | git apply`, auto fix with a trailer.
# Usage: pbpaste-check.py <patch>. Prints PASS, FIXED (rewritten in place) or FAIL: <git error>.

import subprocess
import sys
from pathlib import Path

TRAILER = "-- \nend of patch\n"


# What a clipboard copy can do: CRLF -> LF, nbsp -> space, strip trailing whitespace, drop final newline(s).
def mangle(t: str) -> str:
    t = t.replace("\r\n", "\n").replace("\xa0", " ")
    return "\n".join(line.rstrip() for line in t.split("\n")).rstrip()


# Return git's error for the pasted text, None if it parses.
def check(text: str) -> str | None:
    r = subprocess.run(
        ["git", "apply", "--numstat"],
        input=mangle(text).encode(),
        capture_output=True,
    )
    return None if r.returncode == 0 else r.stderr.decode().strip()


def main() -> int:
    if len(sys.argv) != 2:
        sys.exit(f"usage: {sys.argv[0]} <patch>")
    path = Path(sys.argv[1])
    text = path.read_text(encoding="utf-8").replace("\r\n", "\n").replace("\r", "\n")

    if check(text) is None:
        print("PASS")
        return 0

    fixed = text.rstrip("\n") + "\n" + TRAILER
    if (e := check(fixed)) is not None:
        print(f"FAIL: {e}")
        return 1

    path.write_text(fixed, encoding="utf-8")
    print("FIXED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
