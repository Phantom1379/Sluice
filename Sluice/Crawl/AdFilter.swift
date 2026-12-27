import Foundation

/// Filters known advertising delivery networks only. URL path words and HTML
/// containers are intentionally not treated as evidence of an advertisement.
enum AdFilter {
    static let blockedHosts: Set<String> = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com", "adservice.google.com",
        "amazon-adsystem.com", "adnxs.com", "rubiconproject.com", "pubmatic.com", "openx.net",
        "criteo.com", "criteo.net", "taboola.com", "outbrain.com", "moatads.com",
        "scorecardresearch.com", "quantserve.com", "zedo.com", "yieldmo.com", "sharethrough.com",
        "teads.tv", "smartadserver.com", "casalemedia.com", "33across.com", "adsafeprotected.com",
        "serving-sys.com", "flashtalking.com", "adform.net", "adroll.com", "bidswitch.net",
        "spotxchange.com", "tremorhub.com", "gumgum.com", "sovrn.com", "lijit.com", "1rx.io",
        "agkn.com", "mathtag.com", "bluekai.com", "demdex.net", "krxd.net", "tapad.com",
        "adsrvr.org", "simpli.fi", "yieldlab.net", "triplelift.com", "nativeads.com",
        "ad-delivery.net", "exoclick.com", "exosrv.com", "juicyads.com", "trafficjunky.net",
        "trafficstars.com", "popads.net", "popcash.net", "propellerads.com"
    ]

    static func isAdURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return blockedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Keep the original document intact so galleries in any page section,
    /// including embedded and script-rendered areas, remain discoverable.
    static func stripNoise(_ html: String) -> String { html }
}
