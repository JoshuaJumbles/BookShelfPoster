#!/usr/bin/env python3
"""Resolve books.txt into books.json + covers/ using public catalogue APIs.

Cover fallback order: Apple ebook (portrait) -> Apple audiobook (square) -> none.
Dimensions: Open Library page count -> thickness estimate; otherwise the
renderer invents plausible ones.
"""
import json, os, re, sys, time, urllib.parse, urllib.request

ROOT = os.path.dirname(os.path.abspath(__file__))
COVERS = os.path.join(ROOT, "covers")
UA = {"User-Agent": "bookshelf-poster-prototype/0.1"}


def get(url, binary=False, tries=3, timeout=15):
    for i in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
                data = r.read()
                return data if binary else json.loads(data)
        except Exception as e:  # rate limit or network blip: back off and retry
            print(f"   retry ({e})", file=sys.stderr)
            if i + 1 < tries:
                time.sleep(5 * (i + 1))
    return None


def norm(s):
    return re.sub(r"[^a-z0-9 ]", "", s.lower())


def itunes(title, author, media):
    q = urllib.parse.urlencode({"term": f"{title} {author}", "media": media, "limit": 8})
    res = get(f"https://itunes.apple.com/search?{q}") or {}
    want = norm(title.split(":")[0])
    surname = norm(author).split()[-1] if author else ""
    for r in res.get("results", []):
        name = norm(r.get("trackName") or r.get("collectionName") or "")
        if want in name and surname in norm(r.get("artistName", "")):
            return r
    return None


def open_library(title, author):
    q = urllib.parse.urlencode({"title": title, "author": author, "limit": 1,
                                "fields": "number_of_pages_median,first_publish_year"})
    res = get(f"https://openlibrary.org/search.json?{q}", tries=1, timeout=12) or {}
    docs = res.get("docs") or [{}]
    return docs[0]


def main():
    os.makedirs(COVERS, exist_ok=True)
    books = []
    for line in open(os.path.join(ROOT, "books.txt"), encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        title, _, author = [p.strip() for p in line.partition("|")]
        slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")
        print(title)
        book = {"id": slug, "title": title, "author": author, "cover": None,
                "coverKind": None, "hiRes": None, "pages": None, "year": None}

        for media, kind in (("ebook", "portrait"), ("audiobook", "square")):
            hit = itunes(title, author, media)
            time.sleep(1.5)
            if not hit or not hit.get("artworkUrl100"):
                continue
            art = hit["artworkUrl100"]
            img = get(art.replace("100x100bb", "700x700bb"), binary=True)
            if img:
                path = os.path.join(COVERS, slug + ".jpg")
                open(path, "wb").write(img)
                book.update(cover=f"covers/{slug}.jpg", coverKind=kind,
                            hiRes=art.replace("100x100bb", "10000x10000bb"))
                break

        ol = open_library(title, author)
        time.sleep(1)
        book["pages"] = ol.get("number_of_pages_median")
        book["year"] = ol.get("first_publish_year")
        books.append(book)

    json.dump(books, open(os.path.join(ROOT, "books.json"), "w"), indent=1)
    missing = [b["title"] for b in books if not b["cover"]]
    print(f"\n{len(books)} books, {len(missing)} without cover: {missing}")


if __name__ == "__main__":
    main()
