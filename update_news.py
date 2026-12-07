#!/usr/bin/env python3
"""Fetch the latest international headlines from BBC News and Google News (RSS)
and write them to data/news.js for index.html. Standard library only.
Same output as update-news.ps1 (Windows version).

Usage:  python3 update_news.py
"""
import datetime as dt
import email.utils
import html
import json
import os
import re
import sys
import urllib.request
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(ROOT, "data")
ARCHIVE = os.path.join(DATA, "archive")
MEDIA_NS = "{http://search.yahoo.com/mrss/}"
GN = "https://news.google.com/rss/headlines/section/topic/{}?hl=en-US&gl=US&ceid=US:en"
BBC = "https://feeds.bbci.co.uk/news/{}/rss.xml"

FEEDS = [
    ("BBC News", "World", "Global", BBC.format("world")),
    ("BBC News", "World", "Africa", BBC.format("world/africa")),
    ("BBC News", "World", "Asia", BBC.format("world/asia")),
    ("BBC News", "World", "Europe", BBC.format("world/europe")),
    ("BBC News", "World", "Latin America", BBC.format("world/latin_america")),
    ("BBC News", "World", "Middle East", BBC.format("world/middle_east")),
    ("BBC News", "World", "US & Canada", BBC.format("world/us_and_canada")),
    ("BBC News", "Business", "Global", BBC.format("business")),
    ("BBC News", "Technology", "Global", BBC.format("technology")),
    ("BBC News", "Science", "Global", BBC.format("science_and_environment")),
    ("BBC News", "Health", "Global", BBC.format("health")),
    ("Google News", "World", "Global", GN.format("WORLD")),
    ("Google News", "Business", "Global", GN.format("BUSINESS")),
    ("Google News", "Technology", "Global", GN.format("TECHNOLOGY")),
    ("Google News", "Science", "Global", GN.format("SCIENCE")),
    ("Google News", "Health", "Global", GN.format("HEALTH")),
]


def plain(text):
    if not text:
        return ""
    text = re.sub(r"<[^>]+>", " ", text)
    return re.sub(r"\s+", " ", html.unescape(text)).strip()


def text_of(item, tag):
    el = item.find(tag)
    return (el.text or "").strip() if el is not None else ""


def iso_utc(pub):
    try:
        d = email.utils.parsedate_to_datetime(pub)
        if d.tzinfo is None:
            d = d.replace(tzinfo=dt.timezone.utc)
        return d.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    except Exception:
        return ""


def main():
    os.makedirs(ARCHIVE, exist_ok=True)
    items, seen, errors = [], {}, []

    for source, category, region, url in FEEDS:
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (WorldNewsDaily RSS reader)"})
            with urllib.request.urlopen(req, timeout=30) as r:
                root = ET.fromstring(r.read())
            for it in root.iter("item"):
                title = plain(text_of(it, "title"))
                link = text_of(it, "link")
                if not title or not link:
                    continue
                publisher, summary, image = source, "", ""
                if source == "Google News":
                    src = text_of(it, "source")
                    if src:
                        publisher = src
                        if title.endswith(" - " + src):
                            title = title[: -len(" - " + src)].strip()
                else:
                    summary = plain(text_of(it, "description"))
                    th = it.find(MEDIA_NS + "thumbnail")
                    if th is not None and th.get("url"):
                        image = re.sub(r"/standard/\d+/", "/standard/480/", th.get("url"))

                key = re.sub(r"[^a-z0-9]", "", title.lower())
                if key in seen:
                    if seen[key]["region"] == "Global" and region != "Global":
                        seen[key]["region"] = region
                    continue
                obj = {
                    "title": title, "summary": summary, "link": link, "image": image,
                    "source": source, "publisher": publisher, "category": category,
                    "region": region, "published": iso_utc(text_of(it, "pubDate")),
                }
                seen[key] = obj
                items.append(obj)
            print(f"OK   {source:<11} {category:<10} {region}")
        except Exception as e:  # keep going if one feed fails
            errors.append(f"{source} / {category} / {region}: {e}")
            print(f"FAIL {source} {category} {region}: {e}", file=sys.stderr)

    items.sort(key=lambda x: x["published"], reverse=True)
    payload = {
        "updated": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "count": len(items),
        "errors": errors,
        "items": items,
    }
    body = json.dumps(payload, ensure_ascii=False, indent=1)
    with open(os.path.join(DATA, "news.js"), "w", encoding="utf-8") as f:
        f.write("window.NEWS_DATA = " + body + ";\n")
    today = os.environ.get("NEWS_DATE") or dt.date.today().isoformat()
    with open(os.path.join(ARCHIVE, today + ".json"), "w", encoding="utf-8") as f:
        f.write(body)
    print(f"\nSaved {len(items)} stories to data/news.js ({len(errors)} feed errors).")


if __name__ == "__main__":
    main()
