import Foundation

enum AdFilter {
    // Filter only requests to recognisable advertising-network hosts.
    // Do not classify media by path names, query strings, page position or frequency.
    static let blockedHosts: Set<String> = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "adservice.google.com", "amazon-adsystem.com", "adnxs.com",
        "rubiconproject.com", "pubmatic.com", "openx.net", "criteo.com",
        "criteo.net", "taboola.com", "outbrain.com", "moatads.com",
        "scorecardresearch.com", "quantserve.com", "yieldmo.com",
        "sharethrough.com", "teads.tv", "smartadserver.com",
        "casalemedia.com", "33across.com", "adsafeprotected.com",
        "serving-sys.com", "flashtalking.com", "adform.net", "adroll.com",
        "bidswitch.net", "tremorhub.com", "gumgum.com", "sovrn.com",
        "lijit.com", "1rx.io", "agkn.com", "mathtag.com", "demdex.net",
        "krxd.net", "tapad.com", "adsrvr.org", "simpli.fi",
        "yieldlab.net", "triplelift.com", "ad-delivery.net",
        "exoclick.com", "exosrv.com", "juicyads.com", "trafficjunky.net",
        "trafficstars.com", "popads.net", "popcash.net", "propellerads.com"
    ]

    static func isAdURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return blockedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    // Keep the original document intact: broad DOM stripping can remove legitimate media.
    static func stripNoise(_ html: String) -> String { html }
}
