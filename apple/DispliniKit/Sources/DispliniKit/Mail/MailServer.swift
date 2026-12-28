import Foundation

public enum MailError: Error, Equatable {
    case signInRefused
    case unreachable
    case unexpectedAnswer
}

/// Where someone's inbox can be read, derived from their address.
public struct MailServer: Equatable, Sendable {
    public enum Provider: Sendable {
        case iCloud, gmail, other
        /// Microsoft only accepts its own sign-in page, which needs an app registration at Microsoft.
        case microsoft
    }

    public let provider: Provider
    public let host: String
    /// The names to sign in with, in the order to try them.
    public let userNames: [String]

    /// Returns nil when the text is not an email address.
    public init?(address: String) {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !parts[1].hasSuffix("."),
              !parts[1].hasPrefix("."), !address.contains(where: \.isWhitespace)
        else { return nil }
        let domain = parts[1].lowercased()
        switch domain {
        case "icloud.com", "me.com", "mac.com":
            provider = .iCloud
            host = "imap.mail.me.com"
            // Apple asks for the part before the @, and for the whole address if that fails.
            userNames = [String(parts[0]), address]
        case "gmail.com", "googlemail.com":
            provider = .gmail
            host = "imap.gmail.com"
            userNames = [address]
        default:
            let isMicrosoft = ["outlook", "hotmail", "live", "msn"].contains(domain.prefix { $0 != "." })
            provider = isMicrosoft ? .microsoft : .other
            host = "imap.\(domain)"
            userNames = [address]
        }
    }

    /// Google and Apple show app passwords in groups, which people copy with the spaces.
    public func cleaned(password: String) -> String {
        provider == .other ? password : password.filter { !$0.isWhitespace }
    }
}
