# BookShelfPoster

A way to give a digital library a physical form: pick your favourite books
(audiobooks especially), arrange them on a rendered bookshelf, and export the
result as a print-ready poster.

## Status

Early. The repo currently holds:

- `prototype/` – a throwaway web prototype that proved the look: catalogue
  lookup, spines generated from each cover's palette, spine / face-out / leaning
  books, and a textured bookcase.
- `BookShelfPoster/` – the iOS app (SwiftUI + SwiftData), in progress.

## Roadmap

1. App skeleton and data model
2. Catalogue search and book list
3. Shelf renderer (Core Graphics)
4. Shelf editor
5. Spine and cover capture with the camera
6. Print export

## iCloud sync

The library and shelves sync through the user's private iCloud database (container `iCloud.com.joshuajumbles.BookShelfPoster`). Without an iCloud account, or in a build without the entitlement, the app works from the local store only. The cloud icon on the Library and Shelves screens opens a status sheet with the latest sync activity and a shareable report.

## Running the prototype

```bash
cd prototype
python3 fetch_books.py      # resolves books.txt into books.json + covers/
python3 -m http.server 8765
```

Cover art is downloaded locally and is not part of this repository.
