"""GitHub PR style view of a `git diff`, with diff2html. Split if the viewport is wider than tall, else unified.

Usage: python3 pr-diff.py <title> <patch> <out.html>"""

import html
import json
import pathlib
import re
import sys

title, patch, out = sys.argv[1:]

# Drop the trailer from pbpaste-check.py.
diff = re.sub(
    r"^-- ?\nend of patch\s*\Z", "", pathlib.Path(patch).read_text(), flags=re.M
)

# `</` is escaped so that the diff cannot close the script tag.
page = (
    pathlib.Path(__file__)
    .with_suffix(".html")
    .read_text()
    .replace("__TITLE__", html.escape(title))
    .replace("__DIFF__", json.dumps(diff).replace("</", "<\\/"), 1)
)
pathlib.Path(out).write_text(page)
