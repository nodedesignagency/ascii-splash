import SwiftUI

/// A press that has to last. It fills while a finger is down and drains when it lifts, from
/// wherever it had got to.
struct Hold: Equatable {
    static let time = 1.1
    private static let drain = 0.35

    private(set) var pressed: Date?
    private var released: Date?
    private var from = 0.0

    func share(at date: Date) -> Double {
        if let pressed { return min(1, from + max(0, date.timeIntervalSince(pressed)) / Self.time) }
        if let released { return max(0, from - max(0, date.timeIntervalSince(released)) / Self.drain) }
        return 0
    }

    /// How long until it's full, from the press.
    var remaining: Double { (1 - from) * Self.time }

    mutating func press(at date: Date) {
        guard pressed == nil else { return }
        from = share(at: date)
        pressed = date
        released = nil
    }

    mutating func release(at date: Date) {
        guard pressed != nil else { return }
        from = share(at: date)
        released = date
        pressed = nil
    }
}

/// The button under the chart: hold it and it fills with embers. With VoiceOver, or any other
/// way of pressing that can't hold, one press is enough.
@MainActor
struct HoldButton: View {
    @Binding var hold: Hold
    let words: String
    /// What VoiceOver says: there's nothing to hold there.
    let spoken: String
    let picture: @MainActor (_ date: Date, _ size: CGSize) -> TileFrame
    let onFull: @MainActor () -> Void

    @State private var ticks = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ButtonWords(words: words)
            .background {
                GeometryReader { proxy in
                    TimelineView(.animation(minimumInterval: 1.0 / 60, paused: hold == Hold())) { timeline in
                        TilePage(frame: picture(timeline.date, proxy.size))
                    }
                }
                .background(Theme.ink)
            }
            .clipShape(shape)
            .contentShape(shape)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        // Sliding well off the button lets go of it, as any button does.
                        if abs(drag.translation.height) > 60 {
                            hold.release(at: .now)
                        } else if hold.pressed == nil, drag.translation == .zero {
                            hold.press(at: .now)
                        }
                    }
                    .onEnded { _ in hold.release(at: .now) }
            )
            .sensoryFeedback(.impact(weight: .light), trigger: ticks)
            .task(id: hold.pressed) { await fill() }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onFull() }
    }

    /// Ticks as it fills, then goes. Lifting the finger cancels it.
    private func fill() async {
        guard hold.pressed != nil else { return }
        let steps = max(1, Int((hold.remaining / Hold.time * 6).rounded(.up)))
        for _ in 0..<steps {
            guard (try? await Task.sleep(for: .seconds(hold.remaining / Double(steps)))) != nil else { return }
            ticks += 1
        }
        guard hold.pressed != nil else { return }
        onFull()
    }
}

/// The main button's words, sized the same whichever button they're on.
struct ButtonWords: View {
    let words: String

    var body: some View {
        Text(verbatim: words)
            .font(.custom(Typeface.medium, size: 17, relativeTo: .headline))
            .kerning(-0.17)
            .monospacedDigit()
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
    }
}
