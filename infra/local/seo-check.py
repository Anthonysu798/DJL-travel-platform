#!/usr/bin/env python3
"""Check a running traveler website the way a crawler sees it (server HTML only, no JavaScript).

    python3 infra/local/seo-check.py http://127.0.0.1:3000

Checks robots.txt, sitemap.xml and llms.txt; then, for every sitemap URL: one <title>, a meta description, a
self-referencing canonical, hreflang for the five languages plus x-default, one <h1>, Open Graph tags, and JSON-LD
that parses, has the properties schema.org and Google expect for its type, carries no prices, ratings or reviews,
and uses only text the page shows. Private routes must be noindex and absent from the sitemap.
Standard library only. Exits 1 on any failure.
"""
import html
import json
import re
import sys
import urllib.error
import urllib.request
from html.parser import HTMLParser
from urllib.parse import urlsplit

LANGS = {"en", "fr", "es", "zh-Hans", "zh-Hant", "x-default"}
PRIVATE = ["/account", "/checkout", "/trips", "/trips/example", "/saved"]
REQUIRED = {
    "Organization": ["name", "url", "logo"],
    "WebSite": ["name", "url"],
    "BreadcrumbList": ["itemListElement"],
    "FAQPage": ["mainEntity"],
    "Article": ["headline", "author", "datePublished", "dateModified", "image"],
    "ItemList": ["itemListElement"],
}
BANNED = re.compile(r'"(aggregateRating|review|reviewRating|offers|price|priceRange|lowPrice|highPrice|award)"', re.I)
failures: list[str] = []


def fail(where: str, message: str) -> None:
    failures.append(f"{where}: {message}")


def fetch(url: str) -> tuple[int, str]:
    request = urllib.request.Request(url, headers={"User-Agent": "djl-seo-check"})
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return response.status, response.read().decode("utf-8")
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode("utf-8", "replace")


class Page(HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self.titles: list[str] = []
        self.h1 = 0
        self.meta: dict[str, list[str]] = {}
        self.links: list[dict[str, str]] = []
        self.ld: list[str] = []
        self.text: list[str] = []
        self._in: str | None = None
        self._buffer: list[str] = []
        self._skip = 0

    def handle_starttag(self, tag, attrs):
        a = {k: v or "" for k, v in attrs}
        if tag == "title" and self._skip == 0:
            self._in, self._buffer = "title", []
        elif tag == "h1":
            self.h1 += 1
        elif tag == "meta":
            key = a.get("name") or a.get("property")
            if key:
                self.meta.setdefault(key, []).append(a.get("content", ""))
        elif tag == "link":
            self.links.append(a)
        elif tag == "script" and a.get("type") == "application/ld+json":
            self._in, self._buffer = "ld", []
        elif tag in ("script", "style", "svg"):
            self._skip += 1

    def handle_endtag(self, tag):
        if tag == "title" and self._in == "title":
            self.titles.append("".join(self._buffer).strip())
            self._in = None
        elif tag == "script" and self._in == "ld":
            self.ld.append("".join(self._buffer))
            self._in = None
        elif tag in ("script", "style", "svg") and self._skip:
            self._skip -= 1

    def handle_data(self, data):
        if self._in:
            self._buffer.append(data)
        elif not self._skip:
            self.text.append(data)


def norm(text: str) -> str:
    return re.sub(r"\s+", " ", html.unescape(text)).strip()


def path_of(url: str) -> str:
    parts = urlsplit(url)
    return (parts.path or "/") + (f"?{parts.query}" if parts.query else "")


def check_ld(where: str, blocks: list[str], visible: str, origin_path: str) -> list[str]:
    types: list[str] = []
    for raw in blocks:
        if BANNED.search(raw):
            fail(where, f"JSON-LD carries a price, rating, review or award: {BANNED.search(raw).group(1)}")
        try:
            data = json.loads(raw)
        except json.JSONDecodeError as error:
            fail(where, f"JSON-LD does not parse: {error}")
            continue
        for item in data if isinstance(data, list) else [data]:
            kind = item.get("@type")
            types.append(kind)
            if item.get("@context") != "https://schema.org":
                fail(where, f"{kind}: @context is not https://schema.org")
            for key in REQUIRED.get(kind, []):
                if not item.get(key):
                    fail(where, f"{kind}: missing {key}")
            if kind == "BreadcrumbList":
                for position, element in enumerate(item.get("itemListElement", []), 1):
                    if element.get("position") != position or not element.get("name") or not element.get("item"):
                        fail(where, f"BreadcrumbList item {position} needs position, name and item")
                    elif norm(element["name"]) not in visible:
                        fail(where, f"breadcrumb '{element['name']}' is not visible on the page")
                last = item["itemListElement"][-1]["item"] if item.get("itemListElement") else ""
                if path_of(last) != origin_path:
                    fail(where, f"last breadcrumb {last} is not this page")
            if kind == "FAQPage":
                for question in item.get("mainEntity", []):
                    name = question.get("name", "")
                    answer = (question.get("acceptedAnswer") or {}).get("text", "")
                    if question.get("@type") != "Question" or not name or not answer:
                        fail(where, "FAQPage question needs @type Question, name and acceptedAnswer.text")
                    if norm(name) not in visible:
                        fail(where, f"FAQ question not visible: {name}")
                    for sentence in re.split(r"(?<=[.!?。！？])\s*", norm(answer)):
                        if sentence and sentence not in visible:
                            fail(where, f"FAQ answer text not visible: {sentence[:60]}")
            if kind == "Article":
                if norm(item.get("headline", "")) not in visible:
                    fail(where, "Article headline is not the visible title")
                if path_of(item.get("mainEntityOfPage", "")) != origin_path:
                    fail(where, "Article mainEntityOfPage is not this page")
            if kind == "WebSite" and item.get("potentialAction"):
                template = item["potentialAction"].get("target", {}).get("urlTemplate", "")
                if "{search_term_string}" not in template or item["potentialAction"].get("query-input") != "required name=search_term_string":
                    fail(where, "SearchAction target or query-input is malformed")
    return types


def check_page(base: str, url: str) -> None:
    where = path_of(url)
    status, body = fetch(base + where)
    if status != 200:
        fail(where, f"status {status}")
        return
    page = Page()
    page.feed(body)
    visible = norm(" ".join(page.text))
    if len(page.titles) != 1 or not page.titles[0]:
        fail(where, f"{len(page.titles)} <title> elements")
    description = page.meta.get("description", [])
    if len(description) != 1 or not description[0]:
        fail(where, "missing or repeated meta description")
    robots = ",".join(page.meta.get("robots", []))
    if "noindex" in robots:
        fail(where, f"listed in the sitemap but robots is '{robots}'")
    canonical = [link["href"] for link in page.links if link.get("rel") == "canonical"]
    if len(canonical) != 1 or path_of(canonical[0]) != where:
        fail(where, f"canonical {canonical} is not this URL")
    alternates = {link.get("hreflang") or link.get("hrefLang") for link in page.links if link.get("rel") == "alternate" and (link.get("hreflang") or link.get("hrefLang"))}
    if alternates != LANGS:
        fail(where, f"hreflang set {sorted(a for a in alternates if a)}")
    if page.h1 != 1:
        fail(where, f"{page.h1} <h1> elements")
    for key in ("og:title", "og:description", "og:url", "og:image", "twitter:card"):
        if not page.meta.get(key):
            fail(where, f"missing {key}")
    types = check_ld(where, page.ld, visible, where)
    print(f"checked {where:48} title={page.titles[0][:50]!r} ld={types}" if page.titles else where)


def main() -> int:
    base = (sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:3000").rstrip("/")
    status, robots = fetch(base + "/robots.txt")
    if status != 200 or "Sitemap:" not in robots:
        fail("/robots.txt", "missing or has no Sitemap line")
    for path in ("/account", "/checkout", "/trips", "/backend/"):
        if f"Disallow: {path}" not in robots:
            fail("/robots.txt", f"does not disallow {path}")
    for bot in ("GPTBot", "OAI-SearchBot", "ClaudeBot", "Claude-SearchBot", "PerplexityBot", "Google-Extended"):
        if f"User-Agent: {bot}" not in robots:
            fail("/robots.txt", f"no group for {bot}")
    status, sitemap = fetch(base + "/sitemap.xml")
    urls = [html.unescape(url) for url in re.findall(r"<loc>(.*?)</loc>", sitemap)]
    if status != 200 or not urls:
        fail("/sitemap.xml", "missing or empty")
    paths = {urlsplit(url).path for url in urls}
    for path in PRIVATE:
        if path in paths:
            fail("/sitemap.xml", f"lists private {path}")
    status, llms = fetch(base + "/llms.txt")
    if status != 200 or not llms.startswith("# DJL Travel"):
        fail("/llms.txt", "missing or malformed")
    for link in re.findall(r"\]\((https?://[^)]+)\)", llms):
        if urlsplit(link).path not in paths:
            fail("/llms.txt", f"links to {link}, which is not in the sitemap")
    print(f"robots.txt, sitemap.xml ({len(urls)} URLs), llms.txt fetched")
    for url in urls:
        check_page(base, url)
    for path in PRIVATE:
        status, body = fetch(base + path)
        page = Page()
        page.feed(body)
        robots_meta = ",".join(page.meta.get("robots", []))
        if "noindex" not in robots_meta:
            fail(path, f"private route has robots '{robots_meta}' (status {status})")
        else:
            print(f"checked {path:48} robots={robots_meta}")
    for item in failures:
        print("FAIL", item)
    print(f"{len(urls)} sitemap URLs, {len(PRIVATE)} private routes, {len(failures)} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
