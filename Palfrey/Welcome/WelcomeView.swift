import SwiftUI

/// The welcome screen: two horses galloping in small photo-coloured tiles. "Get started" turns
/// them into what $200 a month becomes when it's left to run.
struct WelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // A fresh stage if the setting changes, so motion never outlives it.
        WelcomeStage(isStill: reduceMotion)
            .id(reduceMotion)
    }
}

/// Holds the engine and its clock.
@MainActor
private final class Stage {
    let engine: TileEngine
    private var began: Date?

    init(isStill: Bool) {
        guard let url = Bundle.main.url(forResource: "horse", withExtension: "bin"),
              let data = try? Data(contentsOf: url),
              let plates = HorsePlates(data: data)
        else { fatalError("horse.bin is missing from the app, or isn't the file tools/horse makes") }
        engine = TileEngine(plates: plates, isStill: isStill)
    }

    func time(at date: Date) -> Double {
        if began == nil { began = date }
        return date.timeIntervalSince(began ?? date)
    }

    func frame(at date: Date, size: CGSize) -> TileFrame {
        engine.layOut(width: Double(size.width), height: Double(size.height))
        return engine.frame(at: time(at: date))
    }
}

@MainActor
private struct WelcomeStage: View {
    let isStill: Bool

    @State private var stage: Stage
    @State private var showsChart = false
    @State private var hasArrived = false
    @State private var landed = 0
    /// The share of the twenty years under the finger, or nil when nobody is touching the chart.
    @State private var scrub: Double?

    init(isStill: Bool) {
        self.isStill = isStill
        _stage = State(initialValue: Stage(isStill: isStill))
    }

    private var sums: Compounding { stage.engine.compounding }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let size = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom)
            ZStack(alignment: .top) {
                WovenPage()
                tiles(size: size)
                topBar(top: insets.top)
                chartWords(size: size)
                foot(bottom: insets.bottom)
            }
            .frame(width: size.width, height: size.height)
            // Out from the safe area to the screen's own edges.
            .offset(x: -insets.leading, y: -insets.top)
        }
        .background(Theme.page.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        // The words share the page with a drawing of a fixed size; past this they'd cover it.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.impact(weight: .light), trigger: showsChart)
        .sensoryFeedback(.impact(weight: .medium), trigger: landed)
        .sensoryFeedback(.selection, trigger: scrubbedYear)
        .task {
            hasArrived = true
            guard ProcessInfo.processInfo.environment["PALFREY_OPEN"] == "chart" else { return }
            try? await Task.sleep(for: .seconds(1.6))
            openChart()
        }
        .task(id: showsChart) {
            guard showsChart, !isStill else { return }
            // Cancelled if they go back before the last tile is down.
            guard (try? await Task.sleep(for: .seconds(TileEngine.landings(of: .bay).last))) != nil else { return }
            landed += 1
        }
    }

    // MARK: The drawing

    private func tiles(size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill)) { timeline in
            TilePage(frame: picture(at: timeline.date, size: size, showsChart: showsChart, scrub: scrub))
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in touch(drag.location, width: size.width) }
                .onEnded { _ in
                    stage.engine.letGo()
                    scrub = nil
                }
        )
        .accessibilityElement()
        .accessibilityLabel(showsChart ? "Growth over \(sums.years) years" : "Two horses galloping, drawn in small tiles")
        .accessibilityValue(showsChart ? spoken(years: Double(sums.years) * (scrub ?? 1)) : "")
        .accessibilityAdjustableAction { direction in
            guard showsChart else { return }
            let step = 1 / Double(sums.years)
            let now = scrub ?? 1
            switch direction {
            case .increment: scrub = min(1, now + step)
            case .decrement: scrub = max(step, now - step)
            @unknown default: break
            }
        }
    }

    /// `showsChart` is passed in so a still page is drawn again when it changes.
    private func picture(at date: Date, size: CGSize, showsChart: Bool, scrub: Double?) -> TileFrame {
        stage.engine.scrub = showsChart ? scrub : nil
        return stage.frame(at: date, size: size)
    }

    private func touch(_ point: CGPoint, width: CGFloat) {
        guard showsChart else {
            stage.engine.touch(x: Double(point.x), y: Double(point.y))
            return
        }
        guard stage.engine.isSettled(at: stage.time(at: .now)) else { return }
        let chart = stage.engine.chart
        let column = Double(width) / Double(max(1, stage.engine.grid.columns))
        let share = (Double(point.x) / column - Double(chart.firstColumn) - 0.5) / Double(chart.columns - 1)
        scrub = min(1, max(0.05, share))
    }

    private var scrubbedYear: Int? {
        scrub.map { Int(($0 * Double(sums.years)).rounded()) }
    }

    // MARK: Words

    private func topBar(top: CGFloat) -> some View {
        ZStack {
            Text("Palfrey")
                .font(.custom(Typeface.medium, size: 17, relativeTo: .headline))
                .kerning(-0.34)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(action: closeChart) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Back")
                Spacer()
            }
            .padding(.leading, 6)
            .shown(showsChart, arriving: Motion.arrive(0.4, after: 0.35))
        }
        .frame(height: 44)
        .padding(.top, max(top, 20) - 6)
    }

    private func chartWords(size: CGSize) -> some View {
        let cell = TileGrid.fitting(width: Double(size.width), height: Double(size.height))
        let base = CGFloat(Double(chartBase(size: size) + 1) * cell.height)
        return ZStack(alignment: .top) {
            Color.clear
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill || !showsChart)) { timeline in
                balance(years: years(at: timeline.date))
            }
            .padding(.top, size.height * 0.136)
            .shown(showsChart, arriving: Motion.arrive(0.4, after: isStill ? 0 : 0.75))

            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill || !showsChart)) { timeline in
                breakdown(years: years(at: timeline.date))
            }
            .padding(.top, base + 8)
            .padding(.horizontal, 20)
            .shown(showsChart, arriving: Motion.arrive(0.4, after: isStill ? 0 : 0.35))
        }
        .allowsHitTesting(false)
    }

    /// Before the first frame is drawn the engine doesn't know the screen yet.
    private func chartBase(size: CGSize) -> Int {
        stage.engine.layOut(width: Double(size.width), height: Double(size.height))
        return stage.engine.chart.baseRow
    }

    private func years(at date: Date) -> Double {
        let standing = stage.engine.progress(at: stage.time(at: date))
        return Double(sums.years) * min(standing, scrub ?? 1)
    }

    private func balance(years: Double) -> some View {
        let whole = Int(years.rounded())
        return VStack(spacing: 2) {
            Text("\(money(sums.monthly)) a month, after \(whole) \(whole == 1 ? "year" : "years")")
                .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
                .kerning(-0.16)
                .foregroundStyle(Theme.quiet)
            Text(money(sums.balance(afterYears: years)))
                .font(.custom(Typeface.light, size: 64, relativeTo: .largeTitle))
                .kerning(-3.2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .monospacedDigit()
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }

    private func breakdown(years: Double) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("Today")
                Spacer()
                Text("\(sums.years) years")
            }
            .font(.custom(Typeface.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Theme.quiet)
            .padding(.bottom, 20)

            VStack(spacing: 10) {
                row("Growth", sums.growth(afterYears: years), colour: Theme.growth)
                row("You put in", sums.paidIn(afterYears: years), colour: Theme.paidIn)
            }
            .padding(.bottom, 22)

            Text(verbatim: "Assumes \(Int((sums.yearlyGrowth * 100).rounded()))% growth a year, compounded monthly. Returns aren’t guaranteed.")
                .font(.custom(Typeface.regular, size: 13, relativeTo: .footnote))
                .foregroundStyle(Theme.quiet)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .frame(maxWidth: 290)
        }
    }

    private func row(_ name: String, _ amount: Double, colour: Color) -> some View {
        HStack(spacing: 10) {
            // One tile, in the colour it has in the chart.
            Rectangle()
                .fill(colour)
                .frame(width: 8, height: 12)
            Text(name)
            Spacer()
            Text(money(amount))
                .monospacedDigit()
        }
        .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
        .kerning(-0.16)
        .accessibilityElement(children: .combine)
    }

    private func foot(bottom: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 10) {
                Text("Let it run.")
                    .font(.custom(Typeface.light, size: 60, relativeTo: .largeTitle))
                    .kerning(-3.3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .arriving(hasArrived, still: isStill, after: 0.75)
                Text("Automatic investing, from $5 a month.")
                    .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
                    .kerning(-0.16)
                    .foregroundStyle(Theme.quiet)
                    .arriving(hasArrived, still: isStill, after: 0.87)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 36)
            .shown(!showsChart, arriving: Motion.arrive(0.5, after: isStill ? 0 : 0.5))
            .allowsHitTesting(false)

            Button {
                if showsChart { closeChart() } else { openChart() }
            } label: {
                Text(showsChart ? "Start with \(money(sums.monthly)) a month" : "Get started")
                    .font(.custom(Typeface.medium, size: 17, relativeTo: .headline))
                    .kerning(-0.17)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 54)
                    .background(Theme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 20)
            .padding(.bottom, 8)

            Button {} label: {
                Text("I have an account")
                    .font(.custom(Typeface.medium, size: 15, relativeTo: .subheadline))
                    .kerning(-0.15)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .shown(!showsChart, arriving: Motion.arrive(0.4))
        }
        .padding(.bottom, bottom + 16)
    }

    // MARK: Turning into the chart and back

    private func openChart() {
        guard !showsChart else { return }
        stage.engine.showChart(at: stage.time(at: .now))
        scrub = nil
        showsChart = true
    }

    private func closeChart() {
        guard showsChart else { return }
        stage.engine.runAgain(at: stage.time(at: .now))
        scrub = nil
        showsChart = false
    }

    private func money(_ amount: Double) -> String {
        amount.formatted(.currency(code: "USD").precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))
    }

    private func spoken(years: Double) -> String {
        "After \(Int(years.rounded())) years, \(money(sums.balance(afterYears: years)))"
    }
}

/// Dims and gives a little under the finger.
private struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.16), value: configuration.isPressed)
    }
}

private extension View {
    /// Fades in on its own time, and out at once.
    func shown(_ isShown: Bool, arriving: Animation) -> some View {
        opacity(isShown ? 1 : 0)
            .animation(isShown ? arriving : Motion.leave, value: isShown)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }

    /// Comes up into place once, as the page opens.
    func arriving(_ hasArrived: Bool, still: Bool, after delay: Double) -> some View {
        opacity(hasArrived ? 1 : 0)
            .offset(y: hasArrived || still ? 0 : 12)
            .animation(Motion.arrive(0.6, after: still ? 0 : delay), value: hasArrived)
    }
}

#Preview("Welcome") {
    let _ = Typeface.register()
    WelcomeView()
}
