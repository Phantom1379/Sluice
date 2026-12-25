import Foundation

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
        "ad-delivery.net", "mediavine.com", "adthrive.com", "raptive.com"
    ]

    static let blockedPathFragments = [
        "/ads/", "/ad/", "/adserver", "/adservice", "/banners/", "/banner/", "/sponsor/",
        "/sponsored/", "/promo/", "/affiliate/", "/tracking/", "/pixel/", "/beacon/", "/dfp/"
    ]

    static let adWordPattern = #"\b(?:ads?|advert\w*|adslot|adunit|adbox|adwrap|sponsor\w*|promo\w*|dfp|gpt|taboola|outbrain)\b"#

    private static let attributeRegex = try! NSRegularExpression(
        pattern: #"(?:class|id)\s*=\s*["'][^"']*"# + adWordPattern + #"[^"']*['"]"#,
        options: [.caseInsensitive])

    static let blockedBlocks: [String] = [
        #"<script\b[^>]*>.*?</script>"#,
        #"<style\b[^>]*>.*?</style>"#,
        #"<noscript\b[^>]*>.*?</noscript>"#,
        #"<svg\b[^>]*>.*?</svg>"#,
        #"<footer\b[^>]*>.*?</footer>"#,
        #"<aside\b[^>]*>.*?</aside>"#,
        #"<nav\b[^>]*>.*?</nav>"#,
        #"<iframe\b[^>]*>.*?</iframe>"#,
        #"<iframe\b[^>]*/?>"#,
        #"<(?:div|section|span|li)\b[^>]*(?:class|id)\s*=\s*["'][^"']*\b(?:ads?|advert\w*|adslot|adunit|sponsor\w*|promo\w*|dfp|gpt|taboola|outbrain)\b[^"']*["'][^>]*>.*?</(?:div|section|span|li)>"#
    ]

    static func isAdURL(_ url: URL) -> Bool {
        if let host = url.host?.lowercased(),
           blockedHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return true }
        let path = url.path.lowercased()
        if blockedPathFragments.contains(where: { path.contains($0) }) { return true }
        if let query = url.query?.lowercased(),
           query.contains("gclid") || query.contains("adid=") || query.contains("utm_source=ad") { return true }
        return false
    }

    static func stripNoise(_ html: String) -> String {
        var text = html
        for pattern in blockedBlocks {
            text = replace(pattern, in: text)
        }
        return text
    }

    private static func replace(_ pattern: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern,
                                                   options: [.caseInsensitive, .dotMatchesLineSeparators])
        else { return text }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
    }
}
