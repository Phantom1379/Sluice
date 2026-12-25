# Sluice

Paste any site or gallery URL. Sluice crawls it for GIFs, images, and video, streams them live into an on-device library you can browse, search, sort, and download, and keeps everything private on your phone.

## Features (v2.1 · iPhone Duo Edition)

- **iPhone Duo native layout** — `UIRequiresFullScreen: false` with tuned breakpoints for the 5.4" outer screen (`466×678 pt`), Split View, and 7.6" inner portrait/landscape screens, preserving your selected item and scroll position across fold/unfold.
- **Preserved gallery URLs & live crawling** — Paste a root domain or a specific gallery/tag URL; results stream into the masonry grid in real time with working Stop, configurable depth (`1–5`), `srcset`/CSS extraction, 6× concurrent validation, and automatic 18+ age-gate dismissal.
- **CDN-aware playback & downloads** — Sends the originating page `Referer` for thumbnails, looping MP4 playback, and streaming disk downloads. Save directly to Apple Photos, batch-save Favorites, or export the raw file to Files/AirDrop.
- **Uncensored local AI** — Optional on-device abliterated Qwen 2.5 GGUF models (`0.5B`, `1.5B`, `7B`) via `llama.cpp` label ambiguous items and expand searches without censoring lawful adult/NSFW content.
- **Built-in privacy** — App Switcher privacy screen hides your feed when backgrounded, and Export to Files lets you keep downloads out of your main Photos library.

## Build

Generate the Xcode project with `xcodegen generate` or push to GitHub Actions (`.github/workflows/build.yml`) to build the unsigned IPA.

## License

MIT
