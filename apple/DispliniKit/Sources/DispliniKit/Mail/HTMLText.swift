import Foundation

enum HTMLText {
    private static let skipped: Set<String> = ["script", "style", "head", "title"]
    private static let breaks: Set<String> = [
        "br", "p", "div", "tr", "li", "table", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "hr",
    ]

    /// The readable text of a page, one line for each block.
    static func plain(_ html: String) -> String {
        let bytes = Array(html.utf8)
        var text: [UInt8] = []
        var index = 0
        while index < bytes.count {
            guard bytes[index] == 60 else {
                // Line breaks in the source mean nothing on the page.
                text.append(bytes[index] == 10 || bytes[index] == 13 ? 32 : bytes[index])
                index += 1
                continue
            }
            if bytes[index...].starts(with: Array("<!--".utf8)) {
                index = end(of: "-->", in: bytes, from: index + 4)
                continue
            }
            guard let close = bytes[index...].firstIndex(of: 62) else { break }
            let tag = String(decoding: bytes[(index + 1)..<close], as: UTF8.self).lowercased()
            let isClosing = tag.hasPrefix("/")
            let name = String(tag.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber })
            index = close + 1
            if skipped.contains(name), !isClosing, !tag.hasSuffix("/") {
                index = end(of: "</\(name)", in: bytes, from: index)
                index = bytes[index...].firstIndex(of: 62).map { $0 + 1 } ?? bytes.count
            } else if breaks.contains(name) {
                text.append(10)
            } else if name == "td" || name == "th" {
                text.append(32)
            }
        }
        return tidy(decodeEntities(String(decoding: text, as: UTF8.self)))
    }

    /// The contents of every `<script type="application/ld+json">`, where companies describe a booking for mail apps.
    static func structuredData(in html: String) -> [String] {
        var found: [String] = []
        var rest = html[...]
        while let start = rest.range(of: "<script", options: .caseInsensitive),
              let open = rest[start.upperBound...].firstIndex(of: ">"),
              let close = rest[open...].range(of: "</script", options: .caseInsensitive) {
            if rest[start.upperBound..<open].lowercased().contains("application/ld+json") {
                found.append(String(rest[rest.index(after: open)..<close.lowerBound]))
            }
            rest = rest[close.upperBound...]
        }
        return found
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = text[...]
        while let start = rest.firstIndex(of: "&") {
            result += rest[..<start]
            let after = rest[rest.index(after: start)...]
            if let end = after.prefix(10).firstIndex(of: ";"), let character = character(named: after[..<end]) {
                result.append(character)
                rest = after[after.index(after: end)...]
            } else {
                result.append("&")
                rest = after
            }
        }
        return result + rest
    }

    private static let named: [String: Character] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "euro": "€", "ndash": "–",
        "mdash": "—", "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”", "hellip": "…", "bull": "•",
        "middot": "·", "rarr": "→", "eacute": "é", "Eacute": "É", "egrave": "è", "euml": "ë", "ecirc": "ê",
        "iuml": "ï", "ouml": "ö", "uuml": "ü", "auml": "ä", "agrave": "à", "aacute": "á", "ccedil": "ç",
        "oacute": "ó", "szlig": "ß", "zwnj": "\u{200C}", "shy": "\u{AD}",
    ]

    private static func character(named name: Substring) -> Character? {
        guard name.first == "#" else { return named[String(name)] }
        let digits = name.dropFirst()
        let value = digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return value.flatMap(Unicode.Scalar.init).map(Character.init)
    }

    private static func end(of marker: String, in bytes: [UInt8], from start: Int) -> Int {
        let marker = Array(marker.utf8)
        var index = start
        while index + marker.count <= bytes.count {
            var matches = true
            for offset in marker.indices {
                let byte = bytes[index + offset]
                if (65...90).contains(byte) ? byte + 32 != marker[offset] : byte != marker[offset] {
                    matches = false
                    break
                }
            }
            if matches { return index + marker.count }
            index += 1
        }
        return bytes.count
    }

    /// Single spaces and no empty lines. Also drops the invisible characters that pad a preview.
    private static func tidy(_ text: String) -> String {
        let invisible: Set<Unicode.Scalar> = ["\u{200B}", "\u{200C}", "\u{200D}", "\u{AD}", "\u{34F}", "\u{FEFF}"]
        var visible = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where !invisible.contains(scalar) { visible.append(scalar) }
        return String(visible)
            .split(separator: "\n")
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
