import DispliniKit
import Foundation
import Network

/// An encrypted connection straight from this device to the mail server.
final class MailConnection: MailTransport {
    private static let patience = Duration.seconds(30)
    private let connection: NWConnection

    private init(host: String) {
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 15
        let parameters = NWParameters(tls: NWProtocolTLS.Options(), tcp: tcp)
        connection = NWConnection(host: NWEndpoint.Host(host), port: 993, using: parameters)
    }

    static func open(host: String) async throws -> MailConnection {
        let mail = MailConnection(host: host)
        let connection = mail.connection
        let states = AsyncStream<NWConnection.State> { continuation in
            connection.stateUpdateHandler = { continuation.yield($0) }
        }
        connection.start(queue: .global(qos: .utility))
        for await state in states {
            switch state {
            case .ready:
                return mail
            case .waiting, .failed, .cancelled:
                // Waiting means offline or refused. The next check tries again.
                connection.cancel()
                throw MailError.unreachable
            default:
                continue
            }
        }
        connection.cancel()
        throw CancellationError()
    }

    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if error == nil { continuation.resume() } else { continuation.resume(throwing: MailError.unreachable) }
            })
        }
    }

    func receive() async throws -> Data {
        let connection = connection
        // Closing the connection also ends the wait below.
        let timeout = Task {
            try await Task.sleep(for: Self.patience)
            connection.cancel()
        }
        defer { timeout.cancel() }
        return try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, error in
                if let data, !data.isEmpty {
                    continuation.resume(returning: data)
                } else if error != nil {
                    continuation.resume(throwing: MailError.unreachable)
                } else {
                    continuation.resume(returning: Data())
                }
            }
        }
    }

    func close() { connection.cancel() }
}
