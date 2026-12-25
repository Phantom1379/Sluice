# Sluice

Paste a URL. Sluice crawls it for GIFs, images and video, drops them in a
masonry feed, and saves them to Photos. Native iOS, no server, no deps.

Built for iPhone Duo: 2 columns on the cover display, sidebar + 3 columns
unfolded, state survives the fold.

## Build an IPA

Every push to main runs the `build` workflow and publishes the unsigned
`Sluice.ipa` to the rolling release at Releases → latest. Install via
AltStore, SideStore or Sideloadly.

## Layout

| Width | Columns | Nav | Detail |
|---|---|---|---|
| < 520pt | 2 | tab bar | full screen |
| 520-760pt | 3 | sidebar | side panel |
| > 760pt | 4 | sidebar | side panel |

Width-driven, not size class — both Duo displays report regular.
Selection, scroll anchor and crawl progress live in `AppStore`.

## Filters

Text and page chrome are excluded: svg, txt, pdf, json, xml, css, js,
html, rss, ico, plus logo, favicon, sprite, avatar, badge, 1x1,
placeholder, divider, separator.

## Limits

~70% of sites crawl on-device. Hard challenge pages, login walls and
canvas galleries return nothing; each source reports its own health.
Media stays the copyright of its creators.

Builds run on GitHub's macOS runners; expect queue delays at busy times.

Build retriggers: 25 Dec 2026 03:54 UTC, after runner-capacity loss on runs 8 and 9 (attempt 3).
