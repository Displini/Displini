import Foundation

public enum MailError: Error, Equatable {
    case signInRefused
    case unreachable
    case unexpectedAnswer
    /// The provider wants the person to sign in on its own page again.
    case signInExpired
    /// The keychain has no password for the account, for example after a restore or when the app's signing team changed.
    case passwordMissing
    /// The person left a box empty on the provider's page, or an administrator blocks it.
    case notPermitted
}

/// Where someone's inbox can be read, derived from their address.
public struct MailServer: Equatable, Sendable {
    public enum Provider: String, CaseIterable, Identifiable, Sendable {
        case gmail, iCloud, yahoo, ziggo, kpn, other
        /// Microsoft only accepts its own sign-in page, see `WebSignIn`.
        case microsoft

        public var id: String { rawValue }

        /// The ones that are read over IMAP, with a password.
        public static let withPassword: [Provider] = [.gmail, .iCloud, .yahoo, .ziggo, .kpn, .other]

        /// Whether it refuses the normal password and gives out separate ones for apps.
        public var usesAppPassword: Bool { [.gmail, .iCloud, .yahoo].contains(self) }

        /// The servers to try, in that order.
        fileprivate var hosts: [String] {
            switch self {
            case .gmail: ["imap.gmail.com"]
            case .iCloud: ["imap.mail.me.com"]
            case .yahoo: ["imap.mail.yahoo.com"]
            case .ziggo: ["imap.ziggo.nl"]
            // KPN is moving its customers from the second one to the first.
            case .kpn: ["imap.mailencloud.kpn.com", "imap.kpnmail.nl"]
            case .other, .microsoft: []
            }
        }

        fileprivate init?(domain: String) {
            switch domain {
            case "gmail.com", "googlemail.com":
                self = .gmail
            case "icloud.com", "me.com", "mac.com":
                self = .iCloud
            case "ziggo.nl", "ziggomail.com", "home.nl", "casema.nl", "upcmail.nl", "chello.nl", "quicknet.nl",
                 "a2000.nl", "multiweb.nl":
                self = .ziggo
            case "kpnmail.nl", "kpnplanet.nl", "planet.nl", "wxs.nl", "hetnet.nl", "freeler.nl", "snelnet.net", "on.nl",
                 "onsbrabantnet.nl", "onsmail.nl", "onsnet.nu", "onsneteindhoven.nl", "onsnetnuenen.nl", "xs4all.nl",
                 "telfort.nl", "tip.nl", "tiscali.nl", "tiscalimail.nl":
                self = .kpn
            default:
                switch domain.prefix(while: { $0 != "." }) {
                case "outlook", "hotmail", "live", "msn": self = .microsoft
                case "yahoo", "ymail", "rocketmail": self = .yahoo
                default: return nil
                }
            }
        }
    }

    public let provider: Provider
    /// Where the inbox can be, in the order to try them.
    public let hosts: [String]
    /// The names to sign in with, in the order to try them.
    public let userNames: [String]

    /// Returns nil when the text is not an email address.
    ///
    /// `chosen` is for addresses at someone's own domain, which don't show who runs the mail.
    public init?(address: String, chosen: Provider = .other) {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."), !parts[1].hasSuffix("."),
              !parts[1].hasPrefix("."), !address.contains(where: \.isWhitespace)
        else { return nil }
        let domain = parts[1].lowercased()
        let known = Provider(domain: domain)
        provider = known ?? chosen
        hosts = provider.hosts.isEmpty ? ["imap.\(domain)"] : provider.hosts
        // Apple asks for the part before the @, and for the whole address if that fails.
        userNames = known == .iCloud ? [String(parts[0]), address] : [address]
    }

    /// App passwords are shown in groups, which people copy with the spaces.
    public func cleaned(password: String) -> String {
        provider.usesAppPassword ? password.filter { !$0.isWhitespace } : password
    }
}
