"""Builds docs/print/user-guide.html (printable) from docs/USER_GUIDE.md.

Run after editing the guide:  python docs/print/make_user_guide.py
"""
import html
import pathlib

here = pathlib.Path(__file__).resolve().parent
md = (here.parent / 'USER_GUIDE.md').read_text(encoding='utf-8')

page = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>KaBarangay User Guide</title>
<script src="https://cdnjs.cloudflare.com/ajax/libs/marked/12.0.2/marked.min.js"></script>
<style>
  :root {{ --navy:#0B1F3A; --teal:#0FA99A; --muted:#64748B; --line:#E5EAF0; }}
  body {{ margin:0; background:#F3F6FA; color:#10243E; font-family: Inter, "Segoe UI", Arial, sans-serif; line-height:1.5; }}
  .bar {{ max-width:190mm; margin:16px auto; display:flex; gap:12px; align-items:center; }}
  .bar button {{ padding:10px 16px; background:var(--teal); color:#fff; border:0; border-radius:8px; font-weight:700; cursor:pointer; }}
  .bar span {{ color:var(--muted); font-size:13px; }}
  main {{ max-width:190mm; margin:0 auto 32px; background:#fff; padding:14mm 16mm; border:1px solid var(--line); border-radius:12px; font-size:11pt; }}
  h1 {{ color:var(--navy); font-size:24pt; margin:0 0 4px; }}
  h2 {{ color:var(--navy); border-bottom:3px solid var(--teal); padding-bottom:4px; margin-top:22px; page-break-after:avoid; }}
  h3 {{ margin:16px 0 4px; page-break-after:avoid; }}
  table {{ border-collapse:collapse; width:100%; margin:8px 0; font-size:10pt; page-break-inside:avoid; }}
  th, td {{ border:1px solid var(--line); padding:5px 7px; text-align:left; vertical-align:top; }}
  th {{ background:#F3F6FA; }}
  code {{ font-family:Consolas, monospace; background:#F3F6FA; padding:1px 4px; border-radius:4px; font-size:95%; }}
  hr {{ border:0; border-top:1px solid var(--line); margin:18px 0; }}
  li {{ margin:2px 0; }}
  @media print {{
    body {{ background:#fff; }}
    .bar {{ display:none; }}
    main {{ border:0; border-radius:0; margin:0; max-width:none; padding:0; }}
    @page {{ size:A4; margin:14mm; }}
    hr {{ display:none; }}
    h2 {{ page-break-before:auto; }}
  }}
  @media (max-width:800px) {{ main {{ padding:16px; margin:0 16px 24px; }} .bar {{ margin:16px; }} }}
</style>
</head>
<body>
<div class="bar"><button onclick="window.print()">Print / Save as PDF</button>
<span>Made from docs/USER_GUIDE.md. Needs internet to display.</span></div>
<main id="guide">Loading the guide...</main>
<script type="text/markdown" id="md">{html.escape(md)}</script>
<script>
  const src = document.getElementById('md').textContent;
  const text = new DOMParser().parseFromString(src, 'text/html').documentElement.textContent;
  document.getElementById('guide').innerHTML = marked.parse(text);
</script>
</body>
</html>
"""
(here / 'user-guide.html').write_text(page, encoding='utf-8')
print('Wrote', here / 'user-guide.html')
