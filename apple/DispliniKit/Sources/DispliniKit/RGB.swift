import Foundation

/// A colour as numbers, to work out whether text on it can be read.
public struct RGB: Hashable, Sendable {
    /// From 0 to 1, in sRGB.
    public let red: Double, green: Double, blue: Double

    public static let black = RGB(red: 0, green: 0, blue: 0)
    public static let white = RGB(red: 1, green: 1, blue: 1)

    /// Values outside sRGB, which a colour picker can return, move to its edge.
    public init(red: Double, green: Double, blue: Double) {
        (self.red, self.green, self.blue) = (min(1, max(0, red)), min(1, max(0, green)), min(1, max(0, blue)))
    }

    /// Six hexadecimal digits, such as "30C4FF".
    public init?(hex: String) {
        guard hex.count == 6, hex.allSatisfy(\.isHexDigit), let value = UInt32(hex, radix: 16) else { return nil }
        self.init(
            red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255, blue: Double(value & 0xFF) / 255
        )
    }

    public var hex: String {
        [red, green, blue].map { part in
            let digits = String(Int((part * 255).rounded()), radix: 16, uppercase: true)
            return digits.count == 1 ? "0" + digits : digits
        }.joined()
    }

    /// See the WCAG definition of relative luminance.
    private var luminance: Double {
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// From 1, the same, to 21, black on white. Text needs at least 4.5.
    public func contrast(with other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// Black or white, whichever can be read best on this colour.
    public var text: RGB { contrast(with: .black) >= contrast(with: .white) ? .black : .white }

    /// This colour with an amount, from 0 to 1, of another one in it.
    public func mixed(with other: RGB, amount: Double) -> RGB {
        RGB(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }

    /// Four shades of this colour that flow into each other on the card of the current task. `text` can be read on
    /// each of them, also when it is a little see-through.
    public var flowShades: [RGB] {
        let isLight = text == .black
        let shades = isLight
            ? [mixed(with: .white, amount: 0.62), self, mixed(with: .white, amount: 0.3), mixed(with: .black, amount: 0.14)]
            : [mixed(with: vivid, amount: 0.6), self, mixed(with: vivid, amount: 0.35), mixed(with: .black, amount: 0.25)]
        return shades.map { $0.adjusted(towards: isLight ? .white : .black, contrast: 7, on: text) }
    }

    /// For a card of the current task that fills up as time passes: the part that has passed and the part that is
    /// left. The page's own text can be read on both.
    public func fillShades(isNight: Bool) -> (passed: RGB, left: RGB) {
        let card = isNight ? RGB(red: 0.086, green: 0.09, blue: 0.098) : .white
        func shade(_ amount: Double) -> RGB {
            mixed(with: card, amount: amount).adjusted(towards: card, contrast: 7, on: isNight ? .white : .black)
        }
        return (shade(0.55), shade(0.85))
    }

    /// The same hue at its brightest, so that a dark colour also has light in it.
    private var vivid: RGB {
        let most = max(red, green, blue)
        guard most > 0.05 else { return mixed(with: .white, amount: 0.4) }
        return RGB(red: red / most, green: green / most, blue: blue / most).mixed(with: .white, amount: 0.15)
    }

    /// This colour, moved towards `end` only as far as it takes to stand out from `background`.
    public func adjusted(towards end: RGB, contrast wanted: Double, on background: RGB) -> RGB {
        for step in 0..<50 {
            let mixed = self.mixed(with: end, amount: Double(step) / 50)
            // As it is stored, because rounding could take it just below.
            if let stored = RGB(hex: mixed.hex), stored.contrast(with: background) >= wanted { return stored }
        }
        return end
    }
}
