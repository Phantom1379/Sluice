import Foundation

enum AdHostFilter {
    private static let hosts: Set<String> = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "amazon-adsystem.com", "adnxs.com", "rubiconproject.com", "pubmatic.com",
        "openx.net", "criteo.com", "criteo.net", "taboola.com", "outbrain.com",
        "moatads.com", "scorecardresearch.com", "quantserve.com", "zedo.com",
        "yieldmo.com", "sharethrough.com", "teads.tv", "smartadserver.com",
        "casalemedia.com", "33across.com", "adsafeprotected.com", "adform.net",
        "adroll.com", "bidswitch.net", "exoclick.com", "exosrv.com",
        "juicyads.com", "trafficjunky.net", "trafficstars.com", "popads.net",
        "popcash.net", "propellerads.com"
    ]

    static func isAdvertisingHost(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
