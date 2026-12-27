import Foundation

/// Turns what people paste (invites, links, meeting IDs) into web client addresses, and
/// decides which navigations may happen inside the container.
enum ZoomLink {
    static let home = URL(string: "https://app.zoom.us/wc/")!

    /// The address to open for text typed or pasted by the user: a meeting ID, a Zoom link,
    /// or a whole invitation. `nil` when it contains neither.
    static func webClientURL(from text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = text.filter { !$0.isWhitespace && $0 != "-" }
        if isMeetingID(digits) {
            return meetingURL(id: digits, query: [])
        }
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "<>\"()"))
        for token in text.components(separatedBy: separators) {
            let candidate = token.contains("://") ? token : "https://" + token
            guard let url = URL(string: candidate), url.scheme?.lowercased() == "https", isZoomHost(url.host) else {
                continue
            }
            return webClientURL(rewriting: url) ?? url
        }
        return nil
    }

    /// `/j/<id>`, `/w/<id>` and `/s/<id>` links open the Zoom app or a page that offers it.
    /// This is the same meeting in the web client, keeping the passcode and registrant token.
    static func webClientURL(rewriting url: URL) -> URL? {
        let parts = url.pathComponents
        guard isZoomHost(url.host), parts.count == 3, ["j", "w", "s"].contains(parts[1]), isMeetingID(parts[2]) else {
            return nil
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return meetingURL(id: parts[2], query: query.filter { ["pwd", "tk"].contains($0.name) })
    }

    static func isZoomHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host == "zoom.us" || host.hasSuffix(".zoom.us")
    }

    /// True on a meeting's own page, where leaving the page also leaves the meeting.
    static func isMeetingPage(_ url: URL?) -> Bool {
        guard let url, isZoomHost(url.host) else { return false }
        return url.pathComponents.contains("wc") && url.pathComponents.contains(where: isMeetingID)
    }

    private static func isMeetingID(_ text: String) -> Bool {
        (9...11).contains(text.count) && text.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func meetingURL(id: String, query: [URLQueryItem]) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "app.zoom.us"
        components.path = "/wc/\(id)/join"
        components.queryItems = query.isEmpty ? nil : query
        return components.url
    }
}

/// Keeps Zoom inside the container. There is deliberately no outcome that opens another app.
enum NavigationDecision: Equatable {
    case allow
    /// Refused: the address would open the Zoom app or the App Store.
    case block
    /// Load this address from code instead. iOS only hands a link to another app when the
    /// page navigates to it, so loading it ourselves keeps it in the container.
    case load(URL)

    static func decide(_ url: URL, isMainFrame: Bool) -> NavigationDecision {
        switch url.scheme?.lowercased() {
        case "https", "http": break
        case "about", "blob", "data": return .allow
        default: return .block
        }
        if ["apps.apple.com", "itunes.apple.com"].contains(url.host?.lowercased() ?? "") {
            return .block
        }
        guard isMainFrame, ZoomLink.isZoomHost(url.host) else { return .allow }
        if let rewritten = ZoomLink.webClientURL(rewriting: url) {
            return .load(rewritten)
        }
        // The other paths Zoom's app claims in zoom.us/.well-known/apple-app-site-association.
        let first = url.pathComponents.dropFirst().first ?? ""
        return ["j", "ej", "router", "ulclogout"].contains(first) ? .load(url) : .allow
    }
}
