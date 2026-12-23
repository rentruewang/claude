"""GitHub PR style view of a `git diff`, with diff2html. Split if the viewport is wider than tall, else unified.

Usage: python3 prdiff.py <title> <patch> <out.html>"""

import html, json, re, sys

title, patch, out = sys.argv[1:]
diff = re.sub(
    r"^-- ?\nend of patch\s*\Z", "", open(patch).read(), flags=re.M
)  # pbpaste-check.py trailer
page = f"""<!DOCTYPE html><html><head><meta charset=utf-8><title>{html.escape(title)}</title>
<meta name=viewport content="width=device-width, initial-scale=1">
<link rel=stylesheet href="https://cdn.jsdelivr.net/npm/diff2html@3.4.48/bundles/css/diff2html.min.css">
<link rel=stylesheet href="https://cdn.jsdelivr.net/npm/highlight.js@11.9.0/styles/github-dark.min.css">
<script src="https://cdn.jsdelivr.net/npm/diff2html@3.4.48/bundles/js/diff2html-ui.min.js"></script>
<style>body{{font:14px system-ui,sans-serif;margin:0;padding:20px 28px;color:#e6edf3;background:#0d1117}} h1{{font-size:18px;margin:0 0 12px}}
.d2h-code-line-ctn{{background:none}}
.unified{{padding:8px;-webkit-text-size-adjust:100%}} .unified h1{{font-size:16px;margin:0 0 8px}}
.unified .d2h-diff-table{{font-size:12px}}
.unified .d2h-diff-tbody tr{{position:relative}}
.unified .d2h-code-linenumber{{display:flex;direction:ltr;width:6.4em;height:100%;padding:0;box-sizing:border-box}}
.unified .line-num1,.unified .line-num2{{width:50%;padding:0 3px;box-sizing:border-box;text-align:right}}
.unified .d2h-code-line{{width:auto;padding:0 4px 0 6.8em;white-space:normal}}
.unified .d2h-code-line-ctn{{display:inline;white-space:pre-wrap;overflow-wrap:anywhere}}
.unified .d2h-file-header{{height:auto;padding:4px 8px}}
.unified .d2h-file-name-wrapper{{min-width:0;font-size:13px}}
.unified .d2h-file-name{{white-space:normal;overflow-wrap:anywhere}}
.unified .d2h-file-collapse{{flex:none;font-size:12px;padding:2px 6px}}
.unified .d2h-code-line ins,.unified .d2h-code-line del{{display:inline}}</style>
</head><body><h1>{html.escape(title)}</h1><div id=d></div>
<script>
const diff = {json.dumps(diff).replace("</", "<\\/")};
const cpp = new Map('h cc cxx hh hxx ipp tpp inl cu cuh cppm ixx'.split(' ').map(e => [e, 'cpp']));
const split = matchMedia('(min-aspect-ratio: 1/1)');
function draw() {{
  document.body.classList.toggle('unified', !split.matches);
  new Diff2HtmlUI(document.getElementById('d'), diff, {{
    outputFormat: split.matches ? 'side-by-side' : 'line-by-line', drawFileList: true, fileListToggle: true, fileListStartVisible: true,
    colorScheme: 'dark', fileContentToggle: true, matching: 'lines', diffStyle: 'word', highlight: true, highlightLanguages: cpp, stickyFileHeaders: true
  }}).draw();
}}
split.addEventListener('change', draw);
draw();
</script></body></html>"""
open(out, "w").write(page)
