# Sluice

Paste a URL. Sluice crawls it for GIFs, images and video, drops them into an on-device library you can browse, search and sort, and keeps everything private on your phone.

## Features

- **Whole-site crawl** — pastes a URL and follows it across the site, collecting media as it goes
- **Ad filter** — strips ad hosts, ad paths, tracking pixels and ad blocks out of pages before they reach your library
- **On-device AI** — runs small LLMs locally through llama.cpp (no network, no account) to classify, describe and auto-sort what it finds; ships with the Hermes 2 Uncensored 7B model in its catalog
- **Smart search and sort** — filter by kind (GIF / image / video), search by what the AI saw, sort your way
- **Built for iPhone Duo** — 2 columns on the cover display, 3 to 4 unfolded; everything runs on-device

## Media filters

Sluice skips file types that are never media (svg, txt, pdf, json, xml, css, js, html, rss, ico) and ignores logos, favicons, sprites and 1x1 tracking pixels.

About 70% of sites crawl fully on-device; the rest fall back to the app's link resolver.

## Build

The iOS app builds as an unsigned IPA on GitHub Actions. Download the rolling `latest` release and sign it yourself.

Builds run on GitHub's macOS runners; expect queue delays at busy times.

Build retriggers: 25 Dec 2026 09:32 UTC, after run 16 (attempt 4) was killed by runner capacity 15 minutes in; all code fixes were already in place (llama.cpp pinned to v1.2.0, AIEngine signature fix, build script, ad filter).

## License

MIT

Media stays the copyright of its creators.
