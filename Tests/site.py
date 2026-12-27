"""Offline checks for the GitHub Pages project site. Run with python3 Tests/site.py."""

import json
import plistlib
import re
from hashlib import sha256
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlsplit
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]
SITE = ROOT / "docs"
HOME = "https://soontobemil.github.io/agent-control/"
REPO = "https://github.com/soontobemil/agent-control"
VERSION = plistlib.loads((ROOT / "Info.plist").read_bytes())["CFBundleShortVersionString"]


class Page(HTMLParser):
    def __init__(self, file):
        super().__init__()
        self.lang = ""
        self.headings = 0
        self.ids = set()
        self.links = []
        self.meta = {}
        self.translations = {}
        self.graph = []
        self.jsonld = False
        self.feed(file.read_text(encoding="utf-8"))
        self.close()

    def handle_starttag(self, tag, attrs):
        attr = dict(attrs)
        if "id" in attr:
            assert attr["id"] not in self.ids, attr
            self.ids.add(attr["id"])
        if tag == "html":
            self.lang = attr["lang"]
        if tag == "h1":
            self.headings += 1
        if tag == "img":
            assert "alt" in attr and "width" in attr and "height" in attr
        if tag == "meta":
            self.meta[attr.get("property", attr.get("name"))] = attr.get("content")
        if tag == "link" and attr.get("rel") == "canonical":
            self.canonical = attr["href"]
        if tag == "link" and "hreflang" in attr:
            self.translations[attr["hreflang"]] = attr["href"]
        if tag == "script":
            if "src" in attr:
                assert attr["src"].split("?")[0] in ("./demo.js", "../demo.js")
                assert "defer" in attr
            else:
                assert attr.get("type") == "application/ld+json"
                self.jsonld = True
        for key in ("href", "src"):
            if key in attr:
                self.links.append(attr[key])

    def handle_data(self, data):
        if self.jsonld:
            self.graph = json.loads(data)["@graph"]

    def handle_endtag(self, tag):
        if tag == "script":
            self.jsonld = False


def asset_url(name):
    return HOME + name + "?v=" + sha256((SITE / name).read_bytes()).hexdigest()[:10]


def check_link(base, link):
    url = urljoin(base, link)
    path = urlsplit(url)
    assert path.scheme == "https", url
    if url.startswith(HOME):
        key = url.split("#")[0].split("?")[0]
        if key.endswith("/"):
            assert key in pages, url
            if path.fragment:
                assert path.fragment in pages[key].ids, url
        else:
            assert (SITE / key[len(HOME):]).is_file(), url
    elif url.startswith(REPO + "/blob/main/"):
        assert (ROOT / path.path.split("/blob/main/", 1)[1]).is_file(), url
    elif path.netloc == urlsplit(HOME).netloc:
        raise AssertionError("Link escapes the project path: " + url)


pages = {}
for file in SITE.rglob("index.html"):
    directory = file.parent.relative_to(SITE).as_posix()
    url = HOME if directory == "." else HOME + directory + "/"
    pages[url] = Page(file)

locations = ElementTree.parse(SITE / "sitemap.xml").findall(".//{*}loc")
assert set(pages) == {loc.text for loc in locations}
assert len(locations) == len(pages) == 4
for name, size in (("agent-control.png", 256), ("favicon.png", 32)):
    image = (SITE / name).read_bytes()
    assert image[:8] == b"\x89PNG\r\n\x1a\n"
    assert image[16:24] == size.to_bytes(4, "big") * 2, name

for url, page in pages.items():
    assets = {urljoin(url, link) for link in page.links}
    for name in ("site.css", "agent-control.png", "favicon.png"):
        assert asset_url(name) in assets, (url, name)
    assert page.canonical == page.meta["og:url"] == url
    assert page.lang == ("ko" if url == HOME + "ko/" else "en")
    assert page.headings == 1 and page.meta["description"]
    assert "noindex" not in page.meta["robots"]
    assert any(entry.get("url") == url and entry.get("@id") == url + "#page"
               for entry in page.graph)
    if url in (HOME, HOME + "ko/"):
        source = (SITE / url[len(HOME):] / "index.html").read_text(encoding="utf-8")
        assert "ac-preview" in page.ids and 'class="ac-fallback"' in source
        assert 'class="ac-window" role="region" hidden' in source
        assert 'data-sort="cpu"' in source and 'data-sort="ram"' in source
        for asset in ("demo.css", "demo.js"):
            version = sha256((SITE / asset).read_bytes()).hexdigest()[:10]
            assert any(link.endswith(asset + "?v=" + version) for link in page.links)
        assert page.translations == {"en": HOME, "ko": HOME + "ko/", "x-default": HOME}
        app = next(n for n in page.graph if n["@type"] == "SoftwareApplication")
        assert app["softwareVersion"] == VERSION and app["sameAs"] == REPO
        assert app["image"] == asset_url("agent-control.png")
        check_link(url, app["installUrl"])
        dmg = f"{REPO}/releases/download/v{VERSION}/Agent-Control-{VERSION}-universal.dmg"
        assert app["downloadUrl"] == dmg and page.links.count(dmg) == 2
        assert dmg + ".sha256" in page.links
        assert f"{REPO}/releases/tag/v{VERSION}" in page.links
        assert "FILE_SIZE" not in source and "<details>" in source
        assert "https://support.apple.com/en-us/102445" in page.links
        for public_file in (ROOT / "README.md", SITE / "Guide.md", SITE / "llms.txt"):
            assert dmg in public_file.read_text(encoding="utf-8")
        commands = (SITE / url[len(HOME):] / "index.html").read_text(encoding="utf-8")
        snippet = commands.split("<pre><code>")[1].split("</code></pre>")[0]
        assert snippet == (ROOT / "README.md").read_text(encoding="utf-8").split("```sh\n")[1].split("\n```")[0]
    for link in page.links + [page.meta["og:image"]]:
        check_link(url, link)

for file in (SITE / "llms.txt", SITE / "Guide.md", ROOT / "README.md"):
    for link in re.findall(r"\]\((https://[^)]+)\)", file.read_text(encoding="utf-8")):
        check_link(HOME, link)
usage = (SITE / "System-Usage.png").read_bytes()
assert int.from_bytes(usage[16:20], "big") == 1010 and int.from_bytes(usage[20:24], "big") == 760
assert asset_url("System-Usage.png") in {
    urljoin(HOME + "monitoring/", link) for link in pages[HOME + "monitoring/"].links
}
for url in (HOME, HOME + "ko/"):
    assert HOME + "monitoring/#system-usage" in [urljoin(url, link) for link in pages[url].links]

    assert HOME + "monitoring/#ask" in [urljoin(url, link) for link in pages[url].links]
    assert "ask" in pages[url].ids
assert "ask" in pages[HOME + "privacy/"].ids
assert asset_url("Ask.png") in {
    urljoin(HOME + "monitoring/", link) for link in pages[HOME + "monitoring/"].links
}

demo = (SITE / "demo.js").read_text(encoding="utf-8")
for forbidden in ("window.openai", "Tweak", "fetch(", "XMLHttpRequest", "WebSocket", "localStorage"):
    assert forbidden not in demo, forbidden
fixture = (SITE / "Projects.png").read_bytes()
assert int.from_bytes(fixture[16:20], "big") == 1010
assert int.from_bytes(fixture[20:24], "big") == 600
assert "Projects.png?v=" + sha256(fixture).hexdigest()[:10] in (SITE / "demo.css").read_text(encoding="utf-8")
print(f"PASS {len(pages)} pages, internal links, anchors, languages, sitemap and v{VERSION} metadata")
