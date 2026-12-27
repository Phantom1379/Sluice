# Sluice V2

A ground-up SwiftUI/WebKit rebuild. The legacy Sluice source remains in the repository for reference but is not compiled into this target.

## Current scope

- Deterministic HTML and rendered-WebKit extraction.
- Image, GIF, video and streaming manifest URL discovery.
- HTTP response MIME and file-signature validation.
- Exact URL deduplication; no page-frequency suppression, media keyword blacklists, CDN allowlists or AI classification.
- Narrow ad-network hostname filtering only.
- Separate SFW and NSFW libraries with an explicit 18+ consent gate.
- Adaptive compact and expanded layouts driven by the actual available window width.
- On-device JSON persistence for sources, history and favourites.

Cloud-drive backup, Photos export, advanced media viewer controls, category management and hardware fold-state validation remain follow-up milestones.
