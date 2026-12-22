import CoreGraphics
import CoreText
import SwiftUI

/// Draws one `TileFrame`. All tiles of one colour go down in a single call, then their
/// characters, which keeps a page of several hundred tiles cheap at 60 frames a second.
struct TilePage: View {
    let frame: TileFrame

    var body: some View {
        Canvas { context, size in
            context.withCGContext { canvas in
                TileInk.shared.draw(frame, in: canvas, height: size.height)
            }
        }
    }
}

private final class TileInk {
    static let shared = TileInk()

    private let tiles: [CGColor]
    private let characters: [CGColor]
    private let ink = CGColor(srgbRed: 20 / 255, green: 16 / 255, blue: 14 / 255, alpha: 1)
    private let darkMark = CGColor(srgbRed: 42 / 255, green: 37 / 255, blue: 34 / 255, alpha: 1)
    private let paleMark = CGColor(srgbRed: 138 / 255, green: 141 / 255, blue: 147 / 255, alpha: 1)
    private var printed: (width: Double, tile: CTFont, mark: CTFont)?
    private var glyphs = [CGGlyph](repeating: 0, count: 128)

    private init() {
        let palette = TilePalette()
        tiles = palette.tiles.map(Self.colour)
        characters = palette.characters.map(Self.colour)
    }

    private static func colour(_ rgb: RGB) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb.red), green: CGFloat(rgb.green), blue: CGFloat(rgb.blue), alpha: 1)
    }

    func draw(_ frame: TileFrame, in canvas: CGContext, height: CGFloat) {
        let cell = frame.cell
        guard cell.columns > 0 else { return }
        let fonts = printedFonts(for: cell.width)

        canvas.setFillColor(ink.copy(alpha: 0.72) ?? ink)
        canvas.fill(frame.dashes.map { dash in
            CGRect(x: dash.x - cell.width * 0.3, y: dash.y - 0.5, width: cell.width * 0.6, height: 1.1)
        })
        for dot in frame.dots {
            switch dot.tint {
            case .ink: canvas.setFillColor(red: 66 / 255, green: 60 / 255, blue: 56 / 255, alpha: CGFloat(dot.opacity))
            case .teal: canvas.setFillColor(red: 47 / 255, green: 125 / 255, blue: 112 / 255, alpha: CGFloat(dot.opacity))
            case .ember: canvas.setFillColor(red: 228 / 255, green: 100 / 255, blue: 29 / 255, alpha: CGFloat(dot.opacity))
            }
            canvas.fill(CGRect(x: dot.x - dot.size / 2, y: dot.y - dot.size / 2, width: dot.size, height: dot.size))
        }

        var rects = [[CGRect]](repeating: [], count: tiles.count)
        var pale = [Line](repeating: Line(), count: tiles.count)
        var inked = Line()
        for tile in frame.tiles {
            rects[tile.colour].append(CGRect(
                x: tile.x - cell.width / 2 + 0.4, y: tile.y - cell.height / 2 + 0.45,
                width: cell.width - 0.8, height: cell.height - 0.9))
            let glyph = glyphs[Int(tile.character) & 127]
            let spot = position(x: tile.x, y: tile.y, font: fonts.tile, height: height)
            if tile.isInked {
                inked.add(glyph, at: spot)
            } else {
                pale[tile.colour].add(glyph, at: spot)
            }
        }
        for index in tiles.indices where !rects[index].isEmpty {
            canvas.setFillColor(tiles[index])
            canvas.fill(rects[index])
        }

        // Text is drawn from the foot of the page up.
        canvas.saveGState()
        canvas.translateBy(x: 0, y: height)
        canvas.scaleBy(x: 1, y: -1)
        canvas.textMatrix = .identity
        for index in pale.indices {
            pale[index].draw(characters[index], font: fonts.tile, in: canvas)
        }
        inked.draw(ink, font: fonts.tile, in: canvas)
        var dark = Line()
        var light = Line()
        for mark in frame.marks {
            let glyph = glyphs[Int(mark.character) & 127]
            let spot = position(x: mark.x, y: mark.y, font: fonts.mark, height: height)
            if !mark.isPale {
                dark.add(glyph, at: spot)
            } else {
                light.add(glyph, at: spot)
            }
        }
        dark.draw(darkMark, font: fonts.mark, in: canvas)
        light.draw(paleMark, font: fonts.mark, in: canvas)
        canvas.restoreGState()
    }

    private struct Line {
        var glyphs: [CGGlyph] = []
        var positions: [CGPoint] = []

        mutating func add(_ glyph: CGGlyph, at position: CGPoint) {
            glyphs.append(glyph)
            positions.append(position)
        }

        func draw(_ colour: CGColor, font: CTFont, in canvas: CGContext) {
            guard !glyphs.isEmpty else { return }
            canvas.setFillColor(colour)
            CTFontDrawGlyphs(font, glyphs, positions, glyphs.count, canvas)
        }
    }

    /// Where a character's baseline starts so its capitals sit in the middle of the tile. Every
    /// character of the face is 0.6 of its size wide.
    private func position(x: Double, y: Double, font: CTFont, height: CGFloat) -> CGPoint {
        CGPoint(
            x: CGFloat(x) - CTFontGetSize(font) * 0.3,
            y: height - CGFloat(y) - CTFontGetCapHeight(font) / 2)
    }

    private func printedFonts(for width: Double) -> (width: Double, tile: CTFont, mark: CTFont) {
        if let printed, printed.width == width { return printed }
        let name = Typeface.mono as CFString
        let made = (
            width: width,
            tile: CTFontCreateWithName(name, CGFloat(width * 1.36), nil),
            mark: CTFontCreateWithName(name, CGFloat(width * 1.25), nil)
        )
        var letters = (0..<128).map { UniChar($0) }
        CTFontGetGlyphsForCharacters(made.tile, &letters, &glyphs, letters.count)
        printed = made
        return made
    }
}

/// The paper: threads so faint they only show as a texture. Drawn once.
struct WovenPage: View {
    var body: some View {
        Canvas { context, size in
            let thread = Color(red: 60 / 255, green: 50 / 255, blue: 45 / 255)
            for index in 0..<Int(size.width / 2) {
                let weight = Grain.value(index, 1, 9)
                context.fill(
                    Path(CGRect(x: CGFloat(index) * 2, y: 0, width: 0.5, height: size.height)),
                    with: .color(thread.opacity(0.008 + 0.03 * weight * weight)))
            }
            for index in 0..<Int(size.height / 4) {
                let weight = Grain.value(index, 2, 9)
                context.fill(
                    Path(CGRect(x: 0, y: CGFloat(index) * 4, width: size.width, height: 0.5)),
                    with: .color(thread.opacity(0.02 * weight * weight)))
            }
        }
        .background(Theme.page)
    }
}
