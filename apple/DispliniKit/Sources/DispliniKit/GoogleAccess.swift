import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Asks Google for data of an account. It only reads.
struct GoogleAccess: Sendable {
    let token: String
    let fetch: WebFetch

    func get(_ address: String, limit: Int) async throws -> (Data, Int) {
        guard let url = URL(string: address) else { throw MailError.unexpectedAnswer }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, status) = try await fetch(request, limit)
        switch status {
        case 401: throw MailError.signInExpired
        case 403 where String(decoding: data, as: UTF8.self).contains("ateLimitExceeded"): throw MailError.unreachable
        case 403: throw MailError.notPermitted
        // Too many questions, or a problem on their side. The next check goes on from here.
        case 429, 500...: throw MailError.unreachable
        default: return (data, status)
        }
    }

    func list<Page: Decodable>(_ type: Page.Type, _ address: String) async throws -> Page {
        let (data, status) = try await get(address, limit: 10_000_000)
        guard status == 200, let page = try? JSONDecoder().decode(type, from: data) else {
            throw MailError.unexpectedAnswer
        }
        return page
    }
}
