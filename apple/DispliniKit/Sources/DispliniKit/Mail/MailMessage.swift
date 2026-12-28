import Foundation

/// The parts of an email that can hold an event.
public struct MailMessage: Sendable {
    public private(set) var subject = ""
    /// The sender's name, or the address when there is no name.
    public private(set) var sender = ""
    /// What the message says, without markup.
    public private(set) var text = ""
    public private(set) var html = ""
    /// Attached invitations, in iCalendar format.
    public private(set) var invitations: [String] = []
    /// Whether it was sent to a mailing list. Newsletters are, but so are some confirmations.
    public private(set) var isBulk = false
    /// The first link to an online meeting.
    public private(set) var videoCall: VideoCall?

    /// Reads a message as it was sent. One that was cut off gives what is there.
    public init(raw: Data) {
        let root = MIMEPart([UInt8](raw)[...])
        subject = HeaderText.decode(root.headers["subject"] ?? "")
        sender = Self.name(from: root.headers["from"] ?? "")
        isBulk = root.headers["list-unsubscribe"] != nil
        var plain: [String] = [], markup: [String] = []
        collect(root, depth: 0, plain: &plain, markup: &markup)
        html = markup.joined(separator: "\n")
        text = plain.joined(separator: "\n")
        videoCall = VideoCall.first(in: text) ?? VideoCall.first(in: html)
        // Some senders only put "view this in your browser" in the plain version.
        let readable = HTMLText.plain(html)
        if readable.count > text.count * 2 || text.isBlankText { text = readable }
    }

    private mutating func collect(_ part: MIMEPart, depth: Int, plain: inout [String], markup: inout [String]) {
        guard depth < 8 else { return }
        if part.type.hasPrefix("multipart/") {
            for child in part.children.prefix(40) { collect(child, depth: depth + 1, plain: &plain, markup: &markup) }
        } else if part.type == "text/calendar" || part.type == "application/ics" || part.fileName.hasSuffix(".ics") {
            invitations.append(part.text)
        } else if part.isAttachment {
            return
        } else if part.type == "text/html" {
            markup.append(part.text)
        } else if part.type == "text/plain" {
            plain.append(part.text)
        }
    }

    private static func name(from header: String) -> String {
        guard let bracket = header.lastIndex(of: "<") else { return HeaderText.decode(header) }
        let name = HeaderText.decode(String(header[..<bracket]))
            .trimmingCharacters(in: CharacterSet(charactersIn: "\" ").union(.whitespacesAndNewlines))
        guard name.isEmpty else { return name }
        return header[header.index(after: bracket)...].trimmingCharacters(in: CharacterSet(charactersIn: "> "))
    }
}

extension String {
    var isBlankText: Bool { allSatisfy(\.isWhitespace) }
}

private struct MIMEPart {
    let headers: [String: String]
    let type: String
    private let parameters: [String: String]
    private let body: ArraySlice<UInt8>

    init(_ bytes: ArraySlice<UInt8>) {
        var headers: [String: String] = [:]
        var name: String?
        var position = bytes.startIndex
        while position < bytes.endIndex {
            let end = bytes[position...].firstIndex(of: 10) ?? bytes.endIndex
            var line = bytes[position..<end]
            position = min(end + 1, bytes.endIndex)
            if line.last == 13 { line = line.dropLast() }
            if line.isEmpty { break }
            let text = String(decoding: line, as: UTF8.self)
            if text.first == " " || text.first == "\t" {
                // A long header continues on the next line.
                if let name { headers[name]? += " " + text.trimmingCharacters(in: .whitespaces) }
            } else if let colon = text.firstIndex(of: ":") {
                let key = text[..<colon].lowercased()
                name = headers[key] == nil ? key : nil
                if name != nil {
                    headers[key] = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                }
            }
        }
        self.headers = headers
        body = bytes[position...]
        (type, parameters) = Self.split(headers["content-type"] ?? "text/plain")
    }

    var isAttachment: Bool { headers["content-disposition"]?.lowercased().hasPrefix("attachment") ?? false }

    var fileName: String {
        let disposition = Self.split(headers["content-disposition"] ?? "").parameters
        return (disposition["filename"] ?? parameters["name"] ?? "").lowercased()
    }

    var children: [MIMEPart] {
        guard let boundary = parameters["boundary"], !boundary.isEmpty else { return [] }
        let marker = [UInt8]("--\(boundary)".utf8)
        var parts: [MIMEPart] = []
        var start: Int?
        var position = body.startIndex
        while position < body.endIndex {
            let end = body[position...].firstIndex(of: 10) ?? body.endIndex
            let next = min(end + 1, body.endIndex)
            if body[position..<end].starts(with: marker) {
                if let start { parts.append(MIMEPart(body[start..<position])) }
                start = next
                if body[position..<end].dropFirst(marker.count).starts(with: [45, 45]) { return parts }
            }
            position = next
        }
        if let start, start < body.endIndex { parts.append(MIMEPart(body[start...])) }
        return parts
    }

    var text: String {
        let bytes: [UInt8]
        switch headers["content-transfer-encoding"]?.lowercased() {
        case "base64": bytes = Base64Text.decode(body)
        case "quoted-printable": bytes = QuotedPrintable.decode(body)
        default: bytes = Array(body)
        }
        return Charset.string(bytes, charset: parameters["charset"])
    }

    /// Splits `text/plain; charset="utf-8"` into its value and parameters.
    private static func split(_ header: String) -> (value: String, parameters: [String: String]) {
        var pieces: [String] = [""]
        var isQuoted = false
        for character in header {
            if character == "\"" {
                isQuoted.toggle()
            } else if character == ";", !isQuoted {
                pieces.append("")
            } else {
                pieces[pieces.count - 1].append(character)
            }
        }
        var parameters: [String: String] = [:]
        for piece in pieces.dropFirst() {
            guard let equals = piece.firstIndex(of: "=") else { continue }
            let key = piece[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
            parameters[key] = piece[piece.index(after: equals)...].trimmingCharacters(in: .whitespaces)
        }
        return (pieces[0].trimmingCharacters(in: .whitespaces).lowercased(), parameters)
    }
}

enum Charset {
    static func string(_ bytes: [UInt8], charset: String?) -> String {
        let data = Data(bytes)
        let encoding: String.Encoding? = switch charset?.lowercased() {
        // Browsers and mail apps read both of these as Windows text, because senders mix them up.
        case "iso-8859-1", "latin1", "windows-1252", "cp1252": .windowsCP1252
        case "iso-8859-2": .isoLatin2
        case "windows-1250": .windowsCP1250
        case "windows-1251": .windowsCP1251
        case "utf-16": .utf16
        default: nil
        }
        if let encoding, let text = String(data: data, encoding: encoding) { return text }
        return String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .windowsCP1252)
            ?? String(decoding: bytes, as: UTF8.self)
    }
}

enum Base64Text {
    /// Decodes whole groups of four, so that a message that was cut off keeps its start.
    static func decode(_ bytes: some Sequence<UInt8>) -> [UInt8] {
        var characters = bytes.filter { byte in
            switch byte {
            case 48...57, 65...90, 97...122, 43, 47: true
            default: false
            }
        }
        if characters.count % 4 == 1 { characters.removeLast() }
        while characters.count % 4 != 0 { characters.append(61) }
        return Data(base64Encoded: Data(characters)).map { [UInt8]($0) } ?? []
    }
}

enum QuotedPrintable {
    static func decode(_ bytes: some Collection<UInt8>, underscoreIsSpace: Bool = false) -> [UInt8] {
        let bytes = Array(bytes)
        var result: [UInt8] = []
        result.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 61 {
                if index + 2 < bytes.count, let high = hex(bytes[index + 1]), let low = hex(bytes[index + 2]) {
                    result.append(high * 16 + low)
                    index += 3
                    continue
                }
                // An equals sign at the end of a line joins it to the next one.
                var next = index + 1
                while next < bytes.count, [9, 13, 32].contains(bytes[next]) { next += 1 }
                if next >= bytes.count || bytes[next] == 10 {
                    index = next + 1
                    continue
                }
            }
            result.append(underscoreIsSpace && byte == 95 ? 32 : byte)
            index += 1
        }
        return result
    }

    private static func hex(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 48...57: byte - 48
        case 65...70: byte - 55
        case 97...102: byte - 87
        default: nil
        }
    }
}

enum HeaderText {
    /// Decodes words such as `=?utf-8?Q?Caf=C3=A9?=`.
    static func decode(_ header: String) -> String {
        guard header.contains("=?") else { return header }
        var result = ""
        var rest = header[...]
        var lastWasEncoded = false
        while let start = rest.range(of: "=?") {
            let fields = rest[start.upperBound...].split(separator: "?", maxSplits: 3, omittingEmptySubsequences: false)
            guard fields.count == 4, fields[3].first == "=" else { break }
            let gap = rest[..<start.lowerBound]
            // Spaces between two encoded words are not part of the text.
            if !(lastWasEncoded && gap.allSatisfy(\.isWhitespace)) { result += gap }
            let bytes = fields[1].lowercased() == "b"
                ? Base64Text.decode(fields[2].utf8)
                : QuotedPrintable.decode(Array(fields[2].utf8), underscoreIsSpace: true)
            result += Charset.string(bytes, charset: String(fields[0]))
            lastWasEncoded = true
            rest = fields[3].dropFirst()
        }
        return result + rest
    }
}
