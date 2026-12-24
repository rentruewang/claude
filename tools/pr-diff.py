"""GitHub PR style view of a `git diff`, with diff2html. Split if the viewport is wider than tall, else unified.

Opens the browser if interactive, else prints the html.

Usage:
    python3 pr-diff.py patch <title> <patch>
    python3 pr-diff.py diff <base> <head>"""

import argparse
import html
import json
import pathlib
import re
import subprocess
import sys
import tempfile
import webbrowser


def patch_diff(patch: str) -> str:
    # Drop the trailer from pbpaste-check.py.
    return re.sub(
        r"^-- ?\nend of patch\s*\Z", "", pathlib.Path(patch).read_text(), flags=re.M
    )


def branch_diff(spec: str) -> str:
    return subprocess.run(
        ["git", "diff", spec, "--"], check=True, stdout=subprocess.PIPE, text=True
    ).stdout


def render(title: str, diff: str) -> str:
    # `</` is escaped so that the diff cannot close the script tag.
    return (
        pathlib.Path(__file__)
        .with_suffix(".html")
        .read_text()
        .replace("__TITLE__", html.escape(title))
        .replace("__DIFF__", json.dumps(diff).replace("</", "<\\/"), 1)
    )


def open_browser(page: str) -> bool:
    # Not deleted, as the browser reads it after we exit.
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False) as f:
        f.write(page)
    return webbrowser.open(pathlib.Path(f.name).as_uri())


def parse_args() -> argparse.Namespace:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument(
        "--browser", action="store_true", help="open the browser even if piped"
    )

    parser = argparse.ArgumentParser()
    modes = parser.add_subparsers(dest="mode", required=True)

    patch = modes.add_parser("patch", parents=[common], help="show a patch file")
    patch.add_argument("title")
    patch.add_argument("patch")

    diff = modes.add_parser("diff", parents=[common], help="compare two branches")
    diff.add_argument("base")
    diff.add_argument("head")

    return parser.parse_args()


def main() -> None:
    args = parse_args()

    if args.mode == "patch":
        page = render(args.title, patch_diff(args.patch))
    else:
        # 3 dots: changes in head since it forked from base, like GitHub.
        spec = f"{args.base}...{args.head}"
        page = render(spec, branch_diff(spec))

    # Print if there is no browser.
    if (args.browser or sys.stdout.isatty()) and open_browser(page):
        return

    print(page)


if __name__ == "__main__":
    main()
