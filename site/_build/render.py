#!/usr/bin/env python3
"""Renders the limits, guides, and alternatives pages (with their hubs) and /privacy from the data files, rewrites
the homepage nav, footer, and JSON-LD between their markers, and writes sitemap.xml and llms.txt.

    python3 site/_build/render.py
"""
import datetime
import glob
import html
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(__file__))
from compare import COMPARES  # noqa: E402
from guides import GUIDES  # noqa: E402
from limits import CHECKED, LIMITS, VERIFIED  # noqa: E402
from pages import ABOUT, CLI, COMPARISONS, PRIVACY  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..")
SITE = "https://fuelgauge.app"
DOWNLOAD = "https://github.com/coreyhaines31/fuelgauge/releases/latest/download/FuelGauge.dmg"
REPO = "https://github.com/coreyhaines31/fuelgauge"
BREW = "brew install --cask coreyhaines31/tap/fuelgauge"
AGENT_RULE = ("Before starting a long or expensive task, run `fuelgauge status`. If it exits with code 2, a Claude Code, "
              "Codex, or Grok Bot limit is forecast to run out before it resets: tell me which one and when, and ask before "
              "starting, or switch to a cheaper model. `fuelgauge status --json` has the details.")
INSTALL_PROMPT = ("Install Fuel Gauge on my Mac: run `brew install --cask coreyhaines31/tap/fuelgauge`, open Fuel Gauge, "
                  "then run `fuelgauge install-statusline` and `fuelgauge status`."
                  " Then ask me whether future agent sessions should check Fuel Gauge before long tasks. "
                  "Only if I say yes, append this to your own global instructions file "
                  "(~/.claude/CLAUDE.md for Claude Code, ~/.codex/AGENTS.md for Codex), unless it's already there, "
                  "and tell me which file you changed: " + AGENT_RULE)

DOWNLOAD_ICON = ('<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4v11m-5-5 5 5 5-5M5 20h14" fill="none" '
                 'stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>')
GITHUB_ICON = ('<svg viewBox="0 0 16 16" fill="currentColor" aria-hidden="true"><path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 '
               '5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52'
               '-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59'
               '.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82'
               '.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 '
               '.21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8z"/></svg>')
CTAS = (f'<a class="btn" href="{DOWNLOAD}">{DOWNLOAD_ICON}Download for Mac</a>\n'
        f'        <a class="btn-quiet" href="{REPO}">{GITHUB_ICON}View source code</a>')
# Self-hosted Barlow from mac-app-kit site-kit/sections/fonts.html (files in /fonts/).
FONTS = """  <link rel="preload" href="/fonts/barlow-400.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="preload" href="/fonts/barlow-600.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="preload" href="/fonts/barlow-semi-condensed-700.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="preload" href="/fonts/barlow-semi-condensed-600.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="preload" href="/fonts/barlow-semi-condensed-300.woff2" as="font" type="font/woff2" crossorigin>
  <style>
    @font-face {font-family: "Barlow"; font-style: normal; font-weight: 400; font-display: optional; src: url(/fonts/barlow-400.woff2) format("woff2"); unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;}
    @font-face {font-family: "Barlow"; font-style: normal; font-weight: 500; font-display: optional; src: url(/fonts/barlow-500.woff2) format("woff2"); unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;}
    @font-face {font-family: "Barlow"; font-style: normal; font-weight: 600; font-display: optional; src: url(/fonts/barlow-600.woff2) format("woff2"); unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;}
    @font-face {font-family: "Barlow Semi Condensed"; font-style: normal; font-weight: 300; font-display: optional; src: url(/fonts/barlow-semi-condensed-300.woff2) format("woff2"); unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;}
    @font-face {font-family: "Barlow Semi Condensed"; font-style: normal; font-weight: 600; font-display: optional; src: url(/fonts/barlow-semi-condensed-600.woff2) format("woff2"); unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;}
    @font-face {font-family: "Barlow Semi Condensed"; font-style: normal; font-weight: 700; font-display: optional; src: url(/fonts/barlow-semi-condensed-700.woff2) format("woff2"); unicode-range: U+0000-00FF, U+0131, U+0152-0153, U+02BB-02BC, U+02C6, U+02DA, U+02DC, U+0304, U+0308, U+0329, U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD;}
  </style>"""

# The Mac app family, cross-linked from every footer, in the family's order. Fuel Gauge is marked as this site.
FAMILY = [
    ("Fuel Gauge", "https://fuelgauge.app", "Don't hit your limit mid-task", "fuel"),
    ("Spare", "https://spareformac.com", "See what's using your Mac", "spare"),
    ("Disk Forecast", "https://diskforecast.com", "Know before your disk is full", "disk"),
    ("Midnight Oil", "https://midnightoil.app", "Keep your Mac awake", "oil"),
    ("WiFi or ISP", "https://wifiorisp.com", "Is slow internet your Wi-Fi or your ISP?", "wifi"),
    ("Green Room", "https://greenroomformac.com", "Check your camera, mic, and speakers", "green"),
    ("On Hand", "https://onhandformac.com", "A clipboard manager for your Mac", "hand"),
    ("Coat Check", "https://coatcheckformac.com", "Reach the menu bar icons the notch hides", "coat"),
    ("Kill Cord", "https://killcord.app", "See your API spend before the bill does", "kill"),
    ("Exhibit A", "https://exhibitaformac.com", "Mark up a screenshot in a few keystrokes", "exhibit"),
]

COPY_SCRIPT = '''  <script>
    // Copy buttons. Falls back to selecting the text when the clipboard is unavailable.
    document.querySelectorAll("[data-copy]").forEach(button => {
      button.addEventListener("click", async () => {
        const source = document.getElementById(button.dataset.copy);
        try {
          await navigator.clipboard.writeText(source.textContent);
          button.textContent = "Copied";
          setTimeout(() => { button.textContent = "Copy"; }, 2000);
        } catch (_) {
          getSelection().selectAllChildren(source);
        }
      });
    });
  </script>
'''


def esc(t):
    return html.escape(t, quote=True)


def share_image(path):
    """The page's own share image from og_pages.py if it has one, else the homepage's."""
    name = "og/" + path.strip("/").replace("/", "-") + ".png"
    return f"{SITE}/images/{name}" if path != "/" and os.path.exists(os.path.join(ROOT, "images", name)) else f"{SITE}/images/og-video.png"


# Every popover.css rule is scoped to .pop, so only pages that show the panel mockup load it.
POPOVER_CSS = '  <link rel="stylesheet" href="/kit/popover.css">\n'


def head(title, description, path, popover=False):
    return f'''<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{esc(title)}</title>
  <meta name="description" content="{esc(description)}">
  <link rel="canonical" href="{SITE}{path}">
  <meta property="og:title" content="{esc(title)}">
  <meta property="og:description" content="{esc(description)}">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="Fuel Gauge">
  <meta property="og:image" content="{share_image(path)}">
  <meta property="og:image:width" content="1200">
  <meta property="og:image:height" content="630">
  <meta property="og:url" content="{SITE}{path}">
  <meta name="twitter:card" content="summary_large_image">
  <meta name="twitter:image" content="{share_image(path)}">
  <meta name="twitter:title" content="{esc(title)}">
  <meta name="twitter:description" content="{esc(description)}">
  <meta name="theme-color" content="#e7e8e9" media="(prefers-color-scheme: light)">
  <meta name="theme-color" content="#2a2a2c" media="(prefers-color-scheme: dark)">
  <link rel="icon" href="/favicon.ico" sizes="any">
  <link rel="icon" href="/images/favicon.svg" type="image/svg+xml">
  <link rel="apple-touch-icon" href="/images/apple-touch-icon.png">
{FONTS}
  <link rel="stylesheet" href="/kit/brushed.css">
{POPOVER_CSS if popover else ""}  <link rel="stylesheet" href="/site.css">
  <script async src="https://tracerkit.com/t.js" data-key="tk_bsPe2rM_f5F7Q4G8"></script>
  <script src="https://ingest.getuserproof.com/sdk.js" data-site="eb2393e8-b6bf-405b-a82f-9adf86865677" defer></script>
</head>
<body class="bx">
'''


def nav():
    return f'''  <div class="nav">
    <div class="wrap">
      <a class="brand" href="/"><img src="/images/icon.svg" alt="" width="32" height="32"> Fuel Gauge</a>
      <nav>
        <a href="/#how">How it works</a>
        <a class="keep" href="/demo">Live demo</a>
        <a href="/limits">Limits</a>
        <a href="/guides">Guides</a>
        <a href="/compare">Compare</a>
        <a href="/cli">For agents</a>
        <a class="btn" href="{DOWNLOAD}">Download</a>
      </nav>
    </div>
  </div>
'''


def footer_inner():
    limits = "".join(f'<a href="{p["path"]}">{esc(p["short"])}</a>' for p in LIMITS)
    guides = "".join(f'<a href="{p["path"]}">{esc(p["short"])}</a>' for p in GUIDES)
    compare = "".join(f'<a href="{p["path"]}">{esc(p["short"])}</a>' for p in COMPARES)
    compare += "".join(f'<a href="/{p["slug"]}">{esc(p["competitor"])} alternative</a>' for p in COMPARISONS)
    family = "".join(
        f'<li><a href="{url}"{' aria-current="page"' if key == "fuel" else f' title="{esc(desc)}"'}>'
        f'<img src="/images/family/{key}.webp" alt="" width="56" height="56" loading="lazy">{esc(name)}</a></li>'
        for name, url, desc, key in FAMILY)
    return (f'    <div class="foot-links">\n      <div class="wrap">\n'
            f'        <nav class="footer-alts" aria-label="Limits"><a class="label" href="/limits">Limits</a>{limits}</nav>\n'
            f'        <nav class="footer-alts" aria-label="Guides"><a class="label" href="/guides">Guides</a>{guides}</nav>\n'
            f'        <nav class="footer-alts" aria-label="Compare"><a class="label" href="/compare">Compare</a>{compare}</nav>\n'
            f'        <nav class="footer-alts" aria-label="Built by Corey Haines"><a class="label" href="https://corey.co/">Built by Corey Haines</a>'
            f'<a href="https://corey.co/projects#mac-apps">More of my projects</a></nav>\n'
            f'      </div>\n    </div>\n'
            f'    <nav class="bx-family" aria-label="More free Mac apps">\n      <div class="bx-wrap">\n'
            f'        <a class="bx-eyebrow" href="https://github.com/coreyhaines31">More free Mac apps</a>\n'
            f'        <ul>{family}</ul>\n      </div>\n    </nav>\n'
            f'    <div class="bx-footer">\n      <div class="bx-wrap">\n'
            f'        <div><span>© 2026 Corey Haines. Source available under the <a href="{REPO}/blob/main/LICENSE">FSL-1.1-MIT License</a>.</span></div>\n'
            f'        <div><a href="{REPO}">GitHub</a><a href="{REPO}/releases">Releases</a><a href="{REPO}/issues">Issues</a><a href="/about">About</a><a href="/privacy">Privacy</a><a href="/llms.txt">llms.txt</a></div>\n'
            f'      </div>\n    </div>\n')


def footer():
    return f'''  <footer>
{footer_inner()}  </footer>
'''


def homepage():
    with open(os.path.join(ROOT, "index.html")) as f:
        return f.read()


def replace_between(page, start, end, content):
    i, j = page.index(start) + len(start), page.index(end)
    return page[:i] + content + page[j:]


def faq_schema(faqs):
    data = {"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": [
        {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in faqs]}
    return f'<script type="application/ld+json">{json.dumps(data)}</script>'


def render_homepage(panel):
    """The homepage is hand-written. Keep its footer, and its JSON-LD built from its own FAQ, in sync."""
    page = homepage()
    dial = re.search(r'<svg viewBox="0 0 312 104".*?</svg>', panel).group()
    dial = (dial.replace('18 percent left', '40 percent left')
            .replace('x2="96.06" y2="30.03"', 'x2="156" y2="15" transform="rotate(-8.8 156 142)"'))
    page = replace_between(page, '<!-- dial -->\n', '            <!-- /dial -->', f'            {dial}\n')
    faqs = [(html.unescape(q), html.unescape(re.sub(r"<[^>]+>", "", a)))
            for q, a in re.findall(r"<details><summary>(.*?)</summary><p>(.*?)</p></details>", page)]
    app = {"@context": "https://schema.org", "@type": "SoftwareApplication", "name": "Fuel Gauge",
           "operatingSystem": "macOS 14 or later", "applicationCategory": "DeveloperApplication",
           "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
           "downloadUrl": DOWNLOAD, "url": f"{SITE}/", "image": f"{SITE}/images/icon.png",
           "author": {"@type": "Person", "@id": "https://corey.co/#person", "name": "Corey Haines"}}
    schema = f'  <script type="application/ld+json">{json.dumps(app)}</script>\n  {faq_schema(faqs)}\n'
    page = replace_between(page, "<!-- footer -->\n", "    <!-- /footer -->", footer_inner())
    page = re.sub(r'  <div class="nav">.*?\n  </div>\n', nav(), page, count=1, flags=re.S)
    page = replace_between(page, "<!-- schema -->\n", "  <!-- /schema -->", schema)
    with open(os.path.join(ROOT, "index.html"), "w") as f:
        f.write(page)


def breadcrumb_schema(crumbs):
    items = [{"@type": "ListItem", "position": 1, "name": "Fuel Gauge", "item": f"{SITE}/"}]
    items += [{"@type": "ListItem", "position": i + 2, "name": name, "item": f"{SITE}{path}"}
              for i, (name, path) in enumerate(crumbs)]
    data = {"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": items}
    return f'<script type="application/ld+json">{json.dumps(data)}</script>'


def crumbs_html(crumbs):
    """The visible trail above a page's title. The last crumb is the page itself, so it isn't a link."""
    links = [f'<a href="/">Fuel Gauge</a>'] + [f'<a href="{path}">{esc(name)}</a>' for name, path in crumbs[:-1]]
    return f'<nav class="crumbs" aria-label="Breadcrumb">{" <span>›</span> ".join(links)}</nav>'


def write(path, crumbs, body):
    """Writes /a/b as a/b.html, so Vercel's cleanUrls serves it without the extension."""
    body = body.replace("</body>", breadcrumb_schema(crumbs) + "\n</body>", 1)
    target = os.path.join(ROOT, path.strip("/") + ".html")
    os.makedirs(os.path.dirname(target), exist_ok=True)
    with open(target, "w") as f:
        f.write(body)


def table(rows, competitor):
    out = ['        <div class="table-card glass"><div class="table-scroll"><table class="compare">',
           f'          <thead><tr><td></td><th scope="col" class="us">Fuel Gauge</th><th scope="col">{esc(competitor)}</th></tr></thead><tbody>']
    for label, us, them in rows:
        cls = ' class="n"' if them == "—" else ""
        out.append(f'            <tr><th scope="row">{label}</th><td class="us">{us}</td><td{cls}>{them}</td></tr>')
    out.append('          </tbody></table></div></div>')
    out.append(f'        <p class="table-foot">“—” means we couldn\'t confirm it from {esc(competitor)}\'s own materials as of October 2026.</p>')
    return "\n".join(out)


def faq_block(faqs):
    items = "".join(f'          <details><summary>{esc(q)}</summary><p>{esc(a)}</p></details>\n' for q, a in faqs)
    return f'''    <section class="tight lit">
      <div class="wrap">
        <div class="head center head-sm"><h2>Questions</h2></div>
        <div class="faq glass">
{items}        </div>
      </div>
    </section>
'''


def cta(text):
    return f'''    <section class="cta lit">
      <div class="wrap">
        <div class="cta-card glass">
          <img src="/images/icon.svg" alt="" width="96" height="96" loading="lazy">
          <h2>{text}</h2>
          <p>Free for macOS 14 or later · Apple silicon and Intel · No account</p>
          <div class="actions">
            {CTAS}
          </div>
          <div class="copyline"><code id="brew-cta">{BREW}</code><button type="button" class="copy" data-copy="brew-cta">Copy</button></div>
          <p class="fineprint">Open FuelGauge.dmg and drag Fuel Gauge to Applications.</p>
          <details class="ask">
            <summary>Install with a coding agent</summary>
            <div class="prompt-box">
              <button type="button" class="copy" data-copy="install-prompt">Copy</button>
              <pre id="install-prompt">{esc(INSTALL_PROMPT)}</pre>
            </div>
          </details>
        </div>
      </div>
    </section>
'''


def render_comparison(p):
    path = f"/{p['slug']}"
    crumbs = [("Alternatives", "/alternatives"), (p["card_title"] + " alternative", path)]
    parts = [head(p["title"], p["description"], path), nav(), "  <main>\n"]
    parts.append(f'''    <div class="sub-hero">
      <div class="wrap narrow">
        {crumbs_html(crumbs)}
        <div class="eyebrow">{esc(p["eyebrow"])}</div>
        <h1>{p["h1"]}</h1>
        <p class="lede">{p["lede"]}</p>
        <div class="actions">
          {CTAS}
        </div>
        <div class="tldr glass"><h2>The short version</h2><p>{p["tldr"]}</p></div>
      </div>
    </div>
''')
    for sec in p["sections"]:
        cls = "tight" + (" lit" if sec.get("lit") else "")
        body = sec["html"]
        if sec.get("table"):
            body = body.replace("{{TABLE}}", table(sec["table"], p["competitor"]))
        parts.append(f'    <section class="{cls}" id="{sec["id"]}">\n      <div class="wrap narrow"><div class="prose">\n{body}\n      </div></div>\n    </section>\n')
    parts.append(faq_block(p["faqs"]))
    parts.append(cta(p["cta"]))
    parts.append("  </main>\n")
    parts.append(footer())
    parts.append(COPY_SCRIPT)
    parts.append(faq_schema(p["faqs"]) + "\n</body>\n</html>\n")
    write(path, crumbs, "".join(parts))


def facts_table(rows):
    """A two-column facts table: the answers a limits page exists to give, in a form AI overviews quote."""
    out = ['        <div class="table-card glass"><div class="table-scroll"><table class="compare facts"><tbody>']
    for label, value in rows:
        out.append(f'            <tr><th scope="row">{label}</th><td>{value}</td></tr>')
    out.append('          </tbody></table></div></div>')
    return "\n".join(out)


def related_block(links):
    items = "".join(f'<a class="related-card glass" href="{href}"><strong>{esc(title)}</strong><span>{esc(sub)}</span></a>'
                    for title, sub, href in links)
    return f'''    <section class="tight">
      <div class="wrap narrow">
        <h2 class="related-head">Keep reading</h2>
        <div class="related">{items}</div>
      </div>
    </section>
'''


def render_page(p, crumbs):
    """A limits page or a guide: crumbs, title, short answer, sections, FAQ, related links, and the download CTA."""
    path = p["path"]
    parts = [head(p["title"], p["description"], path), nav(), "  <main>\n"]
    answer = f'<div class="tldr glass"><h2>The short answer</h2><p>{p["answer"]}</p></div>' if p.get("answer") else ""
    parts.append(f'''    <div class="sub-hero">
      <div class="wrap narrow">
        {crumbs_html(crumbs)}
        <div class="eyebrow">{esc(p["eyebrow"])}</div>
        <h1>{p["h1"]}</h1>
        <p class="lede">{p["lede"]}</p>
        {answer}
        <p class="demo-link"><a href="/demo">Will your limit last? Try the pace slider →</a></p>
      </div>
    </div>
''')
    for sec in p["sections"]:
        cls = "tight" + (" lit" if sec.get("lit") else "")
        body = sec["html"]
        if sec.get("facts"):
            body = body.replace("{{FACTS}}", facts_table(sec["facts"]))
        parts.append(f'    <section class="{cls}" id="{sec["id"]}">\n      <div class="wrap narrow"><div class="prose">\n{body}\n      </div></div>\n    </section>\n')
    if p.get("faqs"):
        parts.append(faq_block(p["faqs"]))
    if p.get("related"):
        parts.append(related_block(p["related"]))
    parts.append(cta(p.get("cta", "Know if you&#39;ll make it to reset.")))
    parts.append("  </main>\n")
    parts.append(footer())
    parts.append(COPY_SCRIPT)
    parts.append((faq_schema(p["faqs"]) if p.get("faqs") else "") + "\n</body>\n</html>\n")
    write(path, crumbs, "".join(parts))


def render_hub(path, name, title, description, h1, lede, cards, extra=""):
    """A section's index page: a card per page in it."""
    items = "".join(f'<a class="related-card glass" href="{href}"><strong>{esc(t)}</strong><span>{esc(sub)}</span></a>'
                    for t, sub, href in cards)
    body = f'''{head(title, description, path)}{nav()}  <main>
    <div class="sub-hero">
      <div class="wrap narrow">
        {crumbs_html([(name, path)])}
        <h1>{h1}</h1>
        <p class="lede">{lede}</p>
      </div>
    </div>
    <section class="tight" style="padding-top:0">
      <div class="wrap narrow">
{extra}        <div class="related hub">{items}</div>
      </div>
    </section>
{cta("Know if you&#39;ll make it to reset.")}  </main>
{footer()}{COPY_SCRIPT}</body>
</html>
'''
    write(path, [(name, path)], body)


def render_hubs():
    rows = "".join(f'<tr><th scope="row"><a href="{p["path"]}">{esc(p["short"])}</a></th><td>{p["hub_windows"]}</td>'
                   f'<td>{p["hub_reset"]}</td></tr>' for p in LIMITS)
    limits_table = ('        <div class="table-card glass"><div class="table-scroll"><table class="compare">'
                    '<thead><tr><td></td><th scope="col">Limits</th><th scope="col">Resets</th></tr></thead>'
                    f'<tbody>{rows}</tbody></table></div></div>\n'
                    f'        <p class="table-foot">Checked against each provider\'s own help pages: Claude plans on {CHECKED}, the rest on {VERIFIED}.</p>\n')
    render_hub("/limits", "Limits",
               "AI coding usage limits: Claude, Codex, Cursor, Copilot, Grok",
               "How usage limits work on Claude Pro, Max, and Ultra, Claude Code, Codex, Cursor, Grok, and GitHub Copilot: the windows, when each resets, and how to check.",
               "Usage limits, <em>plan by plan.</em>",
               "What each plan limits, when it resets, and how to see what you have left. Checked against the official help pages.",
               [(p["short"], p["card"], p["path"]) for p in LIMITS], limits_table)
    render_hub("/guides", "Guides",
               "Guides: Claude usage, limit resets, and the status line",
               "Short guides for staying inside your Claude Code and Claude plan limits: checking usage, when limits reset, and the Claude Code status line.",
               "Guides for working <em>inside your limits.</em>",
               "How to check what you have left, when it comes back, and how to keep an eye on it while you work.",
               [(p["short"], p["card"], p["path"]) for p in GUIDES])
    render_hub("/compare", "Compare",
               "Compare AI coding plans: Claude Pro vs Max, and more",
               "Side-by-side comparisons of AI coding plans and their usage limits, plus how Fuel Gauge compares with other usage trackers.",
               "Compare plans <em>and tools.</em>",
               "Which plan gives you enough room, and which tool keeps an eye on it.",
               [(p["short"], p["card"], p["path"]) for p in COMPARES]
               + [("Usage tracker alternatives", "CodexBar, ccusage, ccstatusline", "/alternatives")])
    render_hub("/alternatives", "Alternatives",
               "Fuel Gauge compared: CodexBar, ccusage, ccstatusline",
               "How Fuel Gauge compares with CodexBar, ccusage, and ccstatusline for keeping an eye on Claude Code and Codex usage.",
               "How Fuel Gauge <em>compares.</em>",
               "Other good tools track AI coding usage. Here's what each does best, and where Fuel Gauge is different.",
               [(p["competitor"] + " alternative", p["card"], "/" + p["slug"]) for p in COMPARISONS])


# Cursor's CUBE_2D_LIGHT mark (FuelGauge/Assets.xcassets/ToolMarks), drawn in the panel's ink like the others.
CURSOR_MARK = ('<svg class="tmark tmark-cursor" viewBox="0 0 466.73 532.09" aria-hidden="true"><path fill="currentColor" '
               'd="M457.43,125.94L244.42,2.96c-6.84-3.95-15.28-3.95-22.12,0L9.3,125.94c-5.75,3.32-9.3,9.46-9.3,16.11v247.99'
               'c0,6.65,3.55,12.79,9.3,16.11l213.01,122.98c6.84,3.95,15.28,3.95,22.12,0l213.01-122.98c5.75-3.32,9.3-9.46,9.3-16.11'
               'v-247.99c0-6.65-3.55-12.79-9.3-16.11h-.01ZM444.05,151.99l-205.63,356.16c-1.39,2.4-5.06,1.42-5.06-1.36v-233.21'
               'c0-4.66-2.49-8.97-6.53-11.31L24.87,145.67c-2.4-1.39-1.42-5.06,1.36-5.06h411.26c5.84,0,9.49,6.33,6.57,11.39h-.01Z"/></svg>')


def render_demo(mount):
    """Keep the static panel as the no-script fallback and reuse the homepage's SVG defs."""
    page = homepage()
    defs = page[page.index('<body class="bx">\n') + len('<body class="bx">\n'):page.index('  <div class="nav">')]
    marks = {
        "claude": re.search(r'<svg class="tmark" .*?</svg>', mount, re.S).group(0),
        "codex": re.search(r'<svg class="tmark tmark-openai".*?</svg>', mount, re.S).group(0),
        "grok": re.search(r'<svg class="tmark tmark-grokbot".*?</svg>', mount, re.S).group(0),
        "cursor": CURSOR_MARK,
    }
    pop_end = mount.rindex("</div>", 0, mount.rindex("</div>"))
    mount = mount[:pop_end] + '</div><p class="demo-toast" data-demo-toast role="status" hidden></p>' + mount[pop_end:]
    mount = (mount.replace('aria-label="The Fuel Gauge menu bar popover, with sample data"',
                           'aria-label="The Fuel Gauge menu bar panel, interactive, with sample data"')
             .replace('data-pop="fuel">', 'data-pop="fuel" data-demo-pop>', 1)
             .replace('<div class="verdict">', '<div data-demo-body><div class="verdict">', 1)
             .replace('<span class="lo">', '<span class="lo" data-demo-lo>', 1)
             .replace('<span class="ls">', '<span class="ls" data-demo-ls>', 1)
             .replace("Updated 9:41 AM", "Updated 2:00 PM", 1))
    for hook in ("data-demo-pop", "data-demo-body", "data-demo-lo", "data-demo-ls", "data-demo-toast"):
        assert hook in mount, f"/demo: the homepage panel mockup changed, so {hook} wasn't added"
    templates = "".join(f'  <template id="mark-{k}">{v}</template>\n' for k, v in marks.items())
    title = "Fuel Gauge live demo: try the menu bar panel"
    description = ("Try Fuel Gauge in your browser: switch tools, change your pace, and see when your Claude Code, "
                   "Codex, Grok Bot, and Cursor limits would run out.")
    body = f'''{head(title, description, "/demo", popover=True)}{defs}{templates}{nav()}  <main>
    <div class="demo-hero" id="demo">
      <div class="wrap demo-grid">
        <div class="demo-intro">
          <div class="badge"><i></i>Live demo · Sample data</div>
          <h1>Change the pace. <em>Will it last?</em></h1>
          <p class="lede">It’s Tuesday at 2 PM. Try slowing down from 20% to 10% an hour.</p>
        </div>
        <div class="demo-controls glass">
          <div class="ctl">
            <span class="ctl-label" id="ctl-tool">Tool</span>
            <div class="seg" role="group" aria-labelledby="ctl-tool" data-ctl="tool"></div>
          </div>
          <div class="ctl">
            <span class="ctl-label" id="ctl-window">Limit</span>
            <div class="seg" role="group" aria-labelledby="ctl-window" data-ctl="window"></div>
            <p class="ctl-note" data-demo-note hidden></p>
          </div>
          <div class="ctl">
            <div class="ctl-head"><label class="ctl-label" for="demo-pace">Your pace</label><output data-demo-pace for="demo-pace"></output></div>
            <input type="range" id="demo-pace" min="0" max="30" step="0.1" value="20">
            <div class="ctl-ends" aria-hidden="true"><span>Idle</span><span>Flat out</span></div>
          </div>
          <p class="demo-readout" data-demo-readout aria-live="polite"></p>
          <button type="button" class="demo-reset" data-demo-reset>Reset the sample</button>
        </div>
        <div class="demo-panel">
{mount}          <p class="demo-caption">A web demo with sample data. The app shows your real limits, read on your Mac.</p>
        </div>
        <div class="demo-ctas">
          <div class="actions">
            {CTAS}
          </div>
          <div class="copyline"><code id="brew-demo">{BREW}</code><button type="button" class="copy" data-copy="brew-demo">Copy</button></div>
          <p class="fineprint">Free · macOS 14 Sonoma or later · Apple silicon and Intel · No account</p>
        </div>
      </div>
    </div>

    <section class="lit">
      <div class="wrap">
        <div class="head center">
          <h2>What you&#39;re looking at</h2>
          <p>The same panel the app opens from the menu bar, with made-up numbers. The forecast math and the words match the app.</p>
        </div>
        <div class="points glass">
          <div><h3>The verdict on top</h3><p>The limit closest to running out, in plain words, with the meter showing how much of it is left.</p></div>
          <div><h3>Pace decides it</h3><p>Fuel Gauge measures how fast each limit climbed over the last hour, or the last day for weekly ones, and carries that pace to the reset.</p></div>
          <div><h3>Your numbers stay on your Mac</h3><p>The app reads what Claude Code, Codex, and Grok Bot already save on your Mac. Cursor is opt-in. Zero telemetry.</p></div>
        </div>
      </div>
    </section>
{cta("Now see your own limits.")}  </main>
{footer()}{COPY_SCRIPT}  <script src="/demo.js" defer></script>
</body>
</html>
'''
    write("/demo", [("Live demo", "/demo")], body)


def render_privacy():
    render_text_page(PRIVACY, "Privacy")


def render_about():
    render_text_page(ABOUT, "About")


def render_text_page(d, crumb):
    """A plain prose page (privacy, about) in the site's layout."""
    body = f'''{head(d["title"], d["description"], d["path"])}{nav()}  <main>
    <div class="sub-hero">
      <div class="wrap narrow"><h1>{esc(d["h1"])}</h1></div>
    </div>
    <section class="tight" style="padding-top:0">
      <div class="wrap narrow"><div class="prose">
{d["html"]}
      </div></div>
    </section>
  </main>
{footer()}</body>
</html>
'''
    write(d["path"], [(crumb, d["path"])], body)


def last_modified(path):
    """The day a page's file last changed: today if it has changes not yet committed, else its last commit."""
    name = "index.html" if path == "/" else path.strip("/") + ".html"
    git = ["git", "-C", ROOT]
    if subprocess.run(git + ["diff", "--quiet", "HEAD", "--", name], capture_output=True).returncode != 0:
        return datetime.date.today().isoformat()
    day = subprocess.run(git + ["log", "-1", "--format=%cs", "--", name], capture_output=True, text=True).stdout.strip()
    return day or datetime.date.today().isoformat()


def render_sitemap():
    paths = (["/", "/demo", "/limits"] + [p["path"] for p in LIMITS] + ["/guides"] + [p["path"] for p in GUIDES]
             + ["/compare"] + [p["path"] for p in COMPARES]
             + ["/alternatives"] + [f"/{p['slug']}" for p in COMPARISONS] + [CLI["path"], ABOUT["path"], PRIVACY["path"]])
    urls = "".join(f"  <url><loc>{SITE}{p}</loc><lastmod>{last_modified(p)}</lastmod></url>\n" for p in paths)
    with open(os.path.join(ROOT, "sitemap.xml"), "w") as f:
        f.write(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n{urls}</urlset>\n')


def render_llms():
    """/llms.txt: a plain summary of the app, for AI agents and AI search (llmstxt.org)."""
    compare = "\n".join(f"- [Fuel Gauge vs {p['competitor']}]({SITE}/{p['slug']}): {html.unescape(p['tldr'])}" for p in COMPARISONS)
    limits = "\n".join(f"- [{p['short']}]({SITE}{p['path']}): {html.unescape(re.sub(r'<[^>]+>', '', p['answer']))}" for p in LIMITS)
    guides = "\n".join(f"- [{p['short']}]({SITE}{p['path']}): {html.unescape(re.sub(r'<[^>]+>', '', p['answer']))}"
                       for p in GUIDES + COMPARES + [CLI])
    body = f"""# Fuel Gauge

> Fuel Gauge is a free, source-available macOS menu bar app (macOS 14 Sonoma or later) that forecasts whether your Claude Code, Codex, Grok Bot, and Cursor plan limits will last until they reset. It reads only what those tools already save on your Mac, and sends nothing anywhere.

- Install: `{BREW}`, or download {DOWNLOAD}
- Source: {REPO} (FSL-1.1-MIT)
- Live demo: {SITE}/demo is an interactive web copy of the menu bar panel on sample data. Switch tools, change the pace, and see the forecast change. No install needed.
- Limits tracked: Claude Code 5-hour and weekly, Codex, Grok Bot weekly, and Cursor (opt-in: asks cursor.com with the Cursor app's sign-in). Choose which in Settings › Tools.
- How it forecasts: readings come from Claude Code's status line (every time Claude Code replies), Codex's session logs (`~/.codex/sessions`), and Grok Bot's local usage cache. Pace is the climb over the last hour for 5-hour windows and the last day for weekly ones. It waits for 10 minutes of readings on a 5-hour limit and 3 hours on a weekly one, and shows a range, not an exact minute. It's an estimate from recent pace, not a promise.
- Command line: `fuelgauge status` prints the verdict for each limit and exits with code 2 when a limit is forecast to run out before it resets. `fuelgauge status --json` has the details. `fuelgauge history` shows the readings. `fuelgauge install-statusline` adds the forecast under Claude Code's prompt (keeping any existing status line and backing up settings.json), and `fuelgauge uninstall-statusline` removes it.
- Claude Desktop: the extension at https://github.com/coreyhaines31/fuelgauge/releases/latest/download/fuelgauge.mcpb gives Claude two read-only tools, `limits_status` and `limits_history`, that run the same `fuelgauge` command and return short answers. It needs the app installed and never changes Claude Code's settings.
- Install prompt for a coding agent: "{INSTALL_PROMPT}"
- Line for CLAUDE.md or AGENTS.md: "{AGENT_RULE}"
- Uninstall: run `fuelgauge uninstall-statusline` first, then `brew uninstall --cask fuelgauge`.
- Privacy: no browser cookies, no Full Disk Access, zero telemetry. Network requests include update checks, Codex reset checks through the installed Codex CLI and Claude Fable allowance checks through the installed Claude Code (both on by default, with an opt-out), and optional Cursor usage. Details: {SITE}/privacy

## Plan limits, explained

{limits}

## Guides, comparisons, and the command

{guides}

## Compared with other apps

{compare}
"""
    with open(os.path.join(ROOT, "llms.txt"), "w") as f:
        f.write(body)


def check():
    """Fails the build when a page's title or description is a length search results cut off or ignore."""
    problems = []
    for name in sorted(glob.glob(os.path.join(ROOT, "**", "*.html"), recursive=True)):
        if "/_build/" in name:
            continue
        page = open(name).read()
        title = html.unescape(re.search(r"<title>(.*?)</title>", page).group(1))
        desc = html.unescape(re.search(r'name="description" content="(.*?)"', page).group(1))
        if len(title) > 60 or not 50 <= len(desc) <= 160:
            problems.append(f"{os.path.relpath(name, ROOT)}: title {len(title)}, description {len(desc)}")
    if problems:
        sys.exit("Titles must be 60 characters or fewer and descriptions 50 to 160:\n" + "\n".join(problems))


if __name__ == "__main__":
    for p in LIMITS:
        render_page(p, [("Limits", "/limits"), (p["short"], p["path"])])
    for p in GUIDES:
        render_page(p, [("Guides", "/guides"), (p["short"], p["path"])])
    for p in COMPARES:
        render_page(p, [("Compare", "/compare"), (p["short"], p["path"])])
    for p in COMPARISONS:
        render_comparison(p)
    cli = dict(CLI, sections=[dict(s, html=s["html"].replace("{AGENT_RULE}", esc(AGENT_RULE))
                                   .replace("{INSTALL_PROMPT}", esc(INSTALL_PROMPT))) for s in CLI["sections"]])
    render_page(cli, [("For agents", CLI["path"])])
    render_hubs()
    render_about()
    render_privacy()
    with open(os.path.join(os.path.dirname(__file__), 'panel.html')) as f:
        panel = f.read()
    render_demo(panel)
    render_homepage(panel)
    render_sitemap()
    render_llms()
    check()
    print(f"rendered {len(LIMITS)} limits, {len(GUIDES)} guides, {len(COMPARES)} plan comparisons, "
          f"{len(COMPARISONS)} alternatives, /cli, 4 hubs, about, privacy, /demo, "
          "homepage nav/footer/schema, sitemap, llms.txt")
