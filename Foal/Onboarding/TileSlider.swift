import SwiftUI

/// A slider made of the page's own tiles, on the page's own columns, so it's as wide as the
/// screen. The engine draws the run; this adds the handle and the finger.
@MainActor
struct TileSlider: View {
    @Binding var share: Double
    /// On show and moving.
    let isActive: Bool
    /// At its very end, alight.
    let isFull: Bool
    let picture: @MainActor (_ share: Double, _ date: Date, _ height: Double) -> TileFrame
    let label: String
    let value: String
    /// One stop up or down, for a swipe with VoiceOver.
    let onStep: @MainActor (_ up: Bool) -> Void

    private static let first = 3
    private static let count = 54

    var body: some View {
        GeometryReader { proxy in
            let cell = proxy.size.width / 60
            let column = CGFloat(Self.first) + CGFloat((share * Double(Self.count - 1)).rounded()) + 0.5
            ZStack(alignment: .topLeading) {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !isActive)) { timeline in
                    TilePage(frame: picture(share, timeline.date, Double(proxy.size.height)))
                }
                Capsule()
                    .fill(isFull ? Theme.emberBright : Theme.ink)
                    .frame(width: 7, height: 42)
                    .animation(Motion.arrive(isFull ? 0.4 : 0.2), value: isFull)
                    .offset(x: column * cell - 3.5, y: (proxy.size.height - 42) / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let place = Double(drag.location.x / cell) - Double(Self.first) - 0.5
                        share = min(1, max(0, place / Double(Self.count - 1)))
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
}
