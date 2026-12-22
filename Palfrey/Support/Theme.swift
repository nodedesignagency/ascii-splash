import CoreText
import SwiftUI

enum Theme {
    static let page = Color(red: 253 / 255, green: 253 / 255, blue: 252 / 255)
    static let ink = Color(red: 20 / 255, green: 16 / 255, blue: 14 / 255)
    static let quiet = Color(red: 102 / 255, green: 98 / 255, blue: 94 / 255)
    static let growth = Color(red: 148 / 255, green: 119 / 255, blue: 95 / 255)
    static let paidIn = Color(red: 163 / 255, green: 167 / 255, blue: 173 / 255)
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
