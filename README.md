# The World Daily

An international news website built from the public RSS feeds of **BBC News** and **Google News**.

## Files
- `index.html` — the website
- `update-news.ps1` — gets the latest headlines and saves them to `data/news.js` (a copy of each day goes to `data/archive/`)
- `data/briefing.js` — the "Today's briefing" box, which Claude writes each day
- `serve.ps1` — a small local web server for viewing the site

## Daily updates (automatic, in the cloud)
- **07:00 UTC** — GitHub Actions (`.github/workflows/fetch-news.yml`) runs `update_news.py` and commits fresh headlines.
- **08:00 UTC** — a Claude cloud scheduled task reads them, writes `data/briefing.js` and pushes it.
- Every push republishes the site on GitHub Pages: https://shahidipendra53-sys.github.io/world-news/

## Refresh the news by hand (Windows)
```powershell
powershell -ExecutionPolicy Bypass -File D:\Claude\world-news\update-news.ps1
```

## View the site
```powershell
powershell -ExecutionPolicy Bypass -File D:\Claude\world-news\serve.ps1
```
Then open http://localhost:8765
