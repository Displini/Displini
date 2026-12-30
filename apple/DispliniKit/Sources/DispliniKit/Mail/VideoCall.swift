import Foundation

/// A link to join an online meeting.
public struct VideoCall: Hashable, Sendable {
    public let name: String
    public let link: String

    /// Reads a stored link. Returns nil for anything that is not a known meeting service.
    public init?(link: String) {
        guard let address = URLComponents(string: link), address.scheme?.lowercased() == "https",
              let host = address.host?.lowercased()
        else { return nil }
        func isAt(_ domain: String) -> Bool { host == domain || host.hasSuffix(".\(domain)") }
        let path = address.path.lowercased()
        func starts(_ prefixes: String...) -> Bool { prefixes.contains(where: path.hasPrefix) }

        // Only links that open a meeting, not the help and settings links around them.
        if isAt("teams.microsoft.com") || isAt("teams.live.com") {
            guard starts("/l/meetup-join/", "/meet/") else { return nil }
            name = "Microsoft Teams"
        } else if isAt("zoom.us") || isAt("zoom.com") {
            guard starts("/j/", "/w/", "/my/") else { return nil }
            name = "Zoom"
        } else if host == "meet.google.com" {
            guard path.range(of: "^/[a-z]{3}-[a-z]{4}-[a-z]{3}$", options: .regularExpression) != nil else { return nil }
            name = "Google Meet"
        } else if isAt("webex.com") {
            guard starts("/meet/", "/join/", "/m/") || path.hasSuffix("/j.php") else { return nil }
            name = "Webex"
        } else {
            return nil
        }
        self.link = link
    }

    /// The first meeting link in a text or a page.
    public static func first(in text: String) -> VideoCall? {
        var rest = text[...]
        while let start = rest.range(of: "https://", options: .caseInsensitive) {
            let link = rest[start.lowerBound...].prefix { !$0.isWhitespace && !"<>\"'\\()[]".contains($0) }
            rest = rest[link.endIndex...]
            let address = HTMLText.decodeEntities(String(link)).trimmingCharacters(in: CharacterSet(charactersIn: ".,;"))
            if let call = VideoCall(link: address) { return call }
            if let original = original(of: address), let call = VideoCall(link: original) { return call }
        }
        return nil
    }

    /// Outlook and Google wrap links in one of their own that checks them first.
    private static func original(of link: String) -> String? {
        guard let address = URLComponents(string: link), let host = address.host?.lowercased(),
              host.hasSuffix("safelinks.protection.outlook.com") || host == "www.google.com"
        else { return nil }
        return address.queryItems?.first { $0.name == "url" || $0.name == "q" }?.value
    }
}
