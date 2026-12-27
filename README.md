# Sluice

A native iOS media browser. Add a site or gallery URL, discover images, GIFs and videos, then browse and save them locally.

## Interface

- **Feed** — a clean, social-style, vertically scrolling media stream.
- **Grid** — a compact masonry gallery with no captions on the thumbnails.
- **Single** — one media item per swipe, using page-style scrolling.
- **Viewer** — close, previous/next, save to Photos, export/share, copy URL and favourite controls. Video playback and mute controls are included.

The selected browsing mode is remembered on the device. Layout responds to the available window size: compact outer-screen and inner-portrait layouts use the full width; wide landscape layouts can show a source sidebar and detail panel.

## Media discovery

Discovery uses HTML and WebKit extraction plus HTTP MIME validation. It does not use an AI classifier, semantic search expansion, or local model. Media URLs are not rejected because of an unfamiliar CDN, a path containing words such as ad, a small declared size, or repeated appearances across pages. Duplicate URLs are collapsed; only requests to a narrow set of known advertising-network hosts are excluded.

## Build

Generate the Xcode project with xcodegen generate. GitHub Actions builds an unsigned iOS IPA from the codex/sluice-clean-rebuild-duo branch and main.

The IPA is unsigned and must be signed with an Apple development/distribution certificate and provisioning profile before installation on a device.

## License

MIT
