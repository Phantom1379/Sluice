# Sluice

Sluice is a native SwiftUI media discovery and download app for iPhone and iPad. Paste a website, gallery, or category URL; it extracts image, GIF, and video candidates, validates them by HTTP response and MIME type, and streams the results into a private on-device library.

## v2.6 · iPhone Duo optimisation

- Adaptive outer-screen, inner-screen, Split View, and wide layouts.
- Native SwiftUI navigation with grid and social-feed presentation modes.
- Deterministic HTML and WebKit media extraction; no AI crawler, classifier, model downloads, or semantic search.
- Filters known advertising delivery networks without discarding first-party media based on URL words, path names, page section, or arbitrary host allowlists.
- MIME-based validation supports custom websites and third-party CDNs.
- Live crawl progress, stop controls, source management, favourites, search, sorting, and media downloads.
- Local library and cache remain on device.

## Build

The project is generated from `project.yml` using XcodeGen:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project Sluice.xcodeproj -scheme Sluice -destination 'generic/platform=iOS' build
```

GitHub Actions builds an **unsigned** iOS IPA on macOS. An unsigned IPA is a build artifact, not directly installable on a physical iPhone; device installation requires Apple code signing and a valid provisioning profile.

## License

MIT
