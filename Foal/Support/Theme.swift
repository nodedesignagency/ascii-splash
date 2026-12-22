import CoreText
import SwiftUI

enum Theme {
    static let page = Color(red: 253 / 255, green: 253 / 255, blue: 252 / 255)
    static let ink = Color(red: 20 / 255, green: 16 / 255, blue: 14 / 255)
    static let quiet = Color(red: 102 / 255, green: 98 / 255, blue: 94 / 255)
    static let hairline = Color(red: 222 / 255, green: 219 / 255, blue: 215 / 255)
    /// Small squares: anything not reached yet.
    static let dot = Color(red: 66 / 255, green: 60 / 255, blue: 56 / 255).opacity(0.42)
    /// A slider's answer when it's at the very end.
    static let ember = Color(red: 196 / 255, green: 70 / 255, blue: 14 / 255)
    /// Its handle.
    static let emberBright = Color(red: 228 / 255, green: 100 / 255, blue: 29 / 255)

    static func swatch(_ coat: Coat) -> Color { Color(TilePalette.swatch(of: coat)) }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// Geist for words, Geist Mono for the tiles' characters (both under the Open Font License).
enum Typeface {
    static let light = "Geist-Light"
    static let regular = "Geist-Regular"
    static let medium = "Geist-Medium"
    static let mono = "GeistMono-Bold"

    static func register() {
        for name in [light, regular, medium, mono] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else {
                assertionFailure("\(name).ttf isn't in the app")
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

enum Motion {
    /// Things arriving: quick off the mark, then settling.
    static func arrive(_ duration: Double, after delay: Double = 0) -> Animation {
        .timingCurve(0.23, 1, 0.32, 1, duration: duration).delay(delay)
    }

    static let leave = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.18)
}
