import SwiftUI

/// A slider made of the page's own tiles, on the page's own columns: tiles up to where you are,
/// small squares for the rest. As wide as the screen, so its columns line up with the horses'.
struct TileSlider: View {
    @Binding var share: Double
    let coat: Coat
    let label: String
    let value: String
    /// One stop up or down, for a swipe with VoiceOver.
    let onStep: (_ up: Bool) -> Void

    private static let first = 3
    private static let count = 54

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                draw(in: context, size: size)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let cell = Double(proxy.size.width) / 60
                        let column = Double(drag.location.x) / cell - Double(Self.first) - 0.5
                        share = min(1, max(0, column / Double(Self.count - 1)))
                    }
            )
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(true)
            case .decrement: onStep(false)
            @unknown default: break
            }
        }
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let wide = size.width / 60
        let tall = wide * 1.48
        let middle = size.height / 2
        let at = Int((share * Double(Self.count - 1)).rounded())
        let shades = TilePalette.swatches(of: coat).map { Color($0) }

        for index in 0..<Self.count where index != at {
            let x = (CGFloat(Self.first + index) + 0.5) * wide
            for row in 0..<2 {
                let y = middle + (row == 0 ? -tall : tall) / 2
                if index < at {
                    let shade = shades[(index * 7 + row * 15 + index * index) % shades.count]
                    let tile = CGRect(x: x - wide / 2 + 0.4, y: y - tall / 2 + 0.45, width: wide - 0.8, height: tall - 0.9)
                    context.fill(Path(tile), with: .color(shade))
                } else {
                    let side = wide * 0.3
                    let dot = CGRect(x: x - side / 2, y: y - side / 2, width: side, height: side)
                    context.fill(Path(dot), with: .color(Theme.dot))
                }
            }
        }
        let thumb = CGRect(x: (CGFloat(Self.first + at) + 0.5) * wide - 3, y: middle - 17, width: 6, height: 34)
        context.fill(Path(roundedRect: thumb, cornerRadius: 3), with: .color(Theme.ink))
    }
}
