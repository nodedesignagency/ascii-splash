import SwiftUI

/// Six pages over one pack of horses drawn in small tiles: the welcome, a pace, an amount, a
/// number of years, what they add up to, and day one. The horse you pick grows with your answers
/// and turns into the chart; the chart bursts, and what lands is the pony you start with.
struct OnboardingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // A fresh stage if the setting changes, so motion never outlives it.
        OnboardingStage(isStill: reduceMotion)
            .id(reduceMotion)
            // The words share the page with a drawing; past this they'd cover it.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
}

@MainActor
private struct OnboardingStage: View {
    let isStill: Bool

    @State private var stage: Stage
    @State private var page: Page
    @State private var plan = Plan()
    @State private var hasArrived = false
    /// They've been to the end, so the next Get started asks everything afresh.
    @State private var hasFinished = false
    @State private var landed = 0
    /// The share of the chart under the finger, or nil when nobody is touching it.
    @State private var scrub: Double?
    @State private var hold = Hold()
    /// The burst, for its haptic.
    @State private var bursts = 0
    /// The room the tallest question needs above the button, growing with the text size.
    @ScaledMetric private var questionHeight: CGFloat = 178

    init(isStill: Bool) {
        self.isStill = isStill
        _stage = State(initialValue: Stage(isStill: isStill))
        let opens: Page = switch ProcessInfo.processInfo.environment["FOAL_OPEN"] {
        case "pace": .pace
        case "amount": .amount
        case "years", "chart", "dayOne": .years
        default: .welcome
        }
        _page = State(initialValue: opens)
    }

    private var sums: Compounding { plan.sums }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let size = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom)
            ZStack(alignment: .top) {
                WovenPage()
                tiles(size: size, bottom: insets.bottom)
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
        .sensoryFeedback(.impact(weight: .light), trigger: page)
        .sensoryFeedback(.impact(weight: .medium), trigger: landed)
        .sensoryFeedback(.impact(weight: .heavy), trigger: bursts)
        .sensoryFeedback(.selection, trigger: plan)
        .sensoryFeedback(.selection, trigger: scrubbedYear)
        .sensoryFeedback(.impact(weight: .heavy), trigger: isFull) { _, isFull in isFull }
        .task {
            hasArrived = true
            let opens = ProcessInfo.processInfo.environment["FOAL_OPEN"]
            guard opens == "chart" || opens == "dayOne" else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if page == .years { page = .chart }
            guard opens == "dayOne" else { return }
            try? await Task.sleep(for: .seconds(3))
            if page == .chart { start() }
        }
        .task(id: page) {
            guard page == .chart, !isStill else { return }
            // Cancelled if they go back before the last tile is down.
            guard (try? await Task.sleep(for: .seconds(TileEngine.growthLands.last))) != nil else { return }
            landed += 1
        }
    }

    // MARK: The drawing

    private func tiles(size: CGSize, bottom: CGFloat) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill)) { timeline in
            TilePage(frame: picture(at: timeline.date, size: size, bottom: bottom, page: page, plan: plan, scrub: scrub))
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in touch(drag.location, width: size.width) }
                .onEnded { drag in letGo(drag) }
        )
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: drawingLabel))
        .accessibilityValue(Text(verbatim: page == .chart ? spoken(years: Double(plan.years) * (scrub ?? 1)) : ""))
        .accessibilityAdjustableAction { direction in
            guard page == .chart else { return }
            let step = 1 / Double(plan.years)
            let now = scrub ?? 1
            switch direction {
            case .increment: scrub = min(1, now + step)
            case .decrement: scrub = max(step, now - step)
            @unknown default: break
            }
        }
    }

    /// The engine is told what the page shows on every frame, so there's one truth: this view's.
    private func picture(at date: Date, size: CGSize, bottom: CGFloat, page: Page, plan: Plan, scrub: Double?) -> TileFrame {
        let time = stage.time(at: date)
        // The button, the gaps round the question, and the horse's shadow.
        let room = footInset(bottom) + 137 + questionHeight
        stage.engine.layOut(width: Double(size.width), height: Double(size.height), askingRoom: Double(room))
        stage.engine.show(page, plan: plan, at: time)
        stage.engine.scrub = page == .chart ? scrub : nil
        stage.engine.hold = page == .chart ? hold.share(at: date) : 0
        return stage.engine.frame(at: time)
    }

    private func touch(_ point: CGPoint, width: CGFloat) {
        guard page == .chart else {
            stage.engine.touch(x: Double(point.x), y: Double(point.y))
            return
        }
        guard stage.engine.isSettled(at: stage.time(at: .now)) else { return }
        let chart = stage.engine.chart
        let column = Double(width) / Double(max(1, stage.engine.grid.columns))
        let share = (Double(point.x) / column - Double(chart.firstColumn) - 0.5) / Double(chart.columns - 1)
        scrub = min(1, max(0.05, share))
    }

    private func letGo(_ drag: DragGesture.Value) {
        stage.engine.letGo()
        scrub = nil
        let isTap = abs(drag.translation.width) < 10 && abs(drag.translation.height) < 10
        guard page == .pace, isTap else { return }
        // The horses are buttons too.
        if let pace = stage.engine.pace(atX: Double(drag.location.x), y: Double(drag.location.y)) {
            plan.pace = pace
        }
    }

    private var scrubbedYear: Int? {
        scrub.map { Int(($0 * Double(plan.years)).rounded()) }
    }

    private var drawingLabel: String {
        switch page {
        case .welcome: "Five horses galloping, drawn in small tiles"
        case .pace: "Three horses galloping, the \(plan.pace.name.lowercased()) one in front"
        case .amount: "Your horse galloping. It grows with the amount"
        case .years: "Your horse galloping, close up"
        case .chart: "Growth over \(plan.years) years"
        case .dayOne: "A small horse galloping, with the big one it could become in dots behind it"
        }
    }

    // MARK: The top

    private func topBar(top: CGFloat) -> some View {
        ZStack {
            HStack(spacing: 6) {
                Image("Logo")
                    .resizable()
                    .scaledToFit()
                    // The height of the word beside it: there are enough horses on the page.
                    .frame(height: 18)
                Text(verbatim: "Foal")
                    .font(.custom(Typeface.medium, size: 20, relativeTo: .headline))
                    .kerning(-0.6)
            }
                .accessibilityElement()
                .accessibilityLabel("Foal")
                .accessibilityAddTraits(.isHeader)
                .shown(!isAsking, after: wait(0.16))
            progress
                .shown(isAsking, after: wait(0.16))
            HStack {
                Button {
                    goBack()
                } label: {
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
            .shown(isAsking, after: wait(0.16))
            HStack {
                Spacer()
                Button {} label: {
                    Text(verbatim: "Log in")
                        .font(.custom(Typeface.medium, size: 15, relativeTo: .subheadline))
                        .kerning(-0.15)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
            .shown(page == .welcome, after: wait(0.16))
        }
        .frame(height: 44)
        .padding(.top, max(top, 20) - 6)
    }

    /// The pages between the first and the last, with a way back and a line showing how far.
    private var isAsking: Bool { page != .welcome && page != .dayOne }

    /// How far along you are: one short line that fills, page by page.
    private var progress: some View {
        let step = min(Page.steps, max(1, page.rawValue))
        let share = Double(step) / Double(Page.steps)
        return Capsule()
            .fill(Theme.hairline)
            .frame(width: 112, height: 3)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(Theme.ink)
                    .frame(width: 112 * share, height: 3)
                    .animation(isStill ? nil : Motion.arrive(0.7), value: page)
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: "Step \(step) of \(Page.steps)"))
    }

    // MARK: The foot

    private func foot(bottom: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Color.clear.allowsHitTesting(false)
                welcomeWords
                    .padding(.bottom, 8)
                    .shown(page == .welcome, after: wait(0.5))
                paceQuestion
                    .shown(page == .pace, after: wait(0.16))
                amountQuestion
                    .shown(page == .amount, after: wait(0.16))
                yearsQuestion
                    .shown(page == .years, after: wait(0.16))
                dayOneWords
                    .accessibilityHidden(page != .dayOne)
                finePrint
                    // Closer to the button than the questions are: it belongs to it.
                    .padding(.bottom, -12)
                    .shown(page == .chart, after: wait(0.35))
            }
            .padding(.bottom, 28)

            Group {
                if page == .chart {
                    HoldButton(
                        hold: $hold, words: "Hold to start with \(money(plan.monthly)) a month",
                        spoken: "Start with \(money(plan.monthly)) a month",
                        picture: fusePicture, onFull: start)
                } else {
                    Button {
                        goOn()
                    } label: {
                        ButtonWords(words: buttonWords)
                            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                }
            }
            // One button takes the other's place at once: they look the same.
            .transition(.identity)
            .padding(.horizontal, 20)
        }
        .padding(.bottom, footInset(bottom))
    }

    /// Under the button: just clear of the home indicator, or a margin on phones without one.
    private func footInset(_ bottom: CGFloat) -> CGFloat { max(bottom + 6, 20) }

    private var buttonWords: String {
        switch page {
        case .welcome: "Get started"
        case .pace, .amount, .years, .chart: "Continue"
        case .dayOne: "Open Foal"
        }
    }

    private var welcomeWords: some View {
        VStack(spacing: 10) {
            Text(verbatim: "Let it run.")
                .font(.custom(Typeface.light, size: 60, relativeTo: .largeTitle))
                .kerning(-3.3)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .arriving(hasArrived, still: isStill, after: 0.75)
            Text(verbatim: "Automatic investing, from $5 a month.")
                .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
                .kerning(-0.16)
                .foregroundStyle(Theme.quiet)
                .arriving(hasArrived, still: isStill, after: 0.87)
        }
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
    }

    /// Day one as three stops on one line: where you are, what's next, and where it's going. The
    /// first is a tile; the others are still dots, as everything not reached yet is.
    private var dayOneWords: some View {
        let first = Plan.firstDay(after: .now)
        let end = Calendar(identifier: .gregorian).date(byAdding: .year, value: plan.years, to: first) ?? first
        return VStack(alignment: .leading, spacing: 0) {
            (Text(verbatim: "Day one. ").foregroundStyle(Theme.ink)
                + Text(verbatim: "Your foal grows when your money does.").foregroundStyle(Theme.quiet))
                .font(.custom(Typeface.light, size: 30, relativeTo: .title))
                .kerning(-1.2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .shown(page == .dayOne, after: wait(1.35))
                .padding(.bottom, 16)
            stop("Today", money(0), isHere: true)
                .shown(page == .dayOne, after: wait(1.55))
            stop(first.formatted(day), "First \(money(plan.monthly))", isHere: false)
                .shown(page == .dayOne, after: wait(1.67))
            stop(
                "\(end.formatted(month)), at \(Int((sums.yearlyGrowth * 100).rounded()))% a year",
                money(sums.balance(afterYears: Double(plan.years))), isHere: false)
                .shown(page == .dayOne, after: wait(1.79))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
    }

    private func stop(_ when: String, _ amount: String, isHere: Bool) -> some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(isHere ? Theme.swatch(plan.pace.coat) : Theme.dot)
                .frame(width: isHere ? 8 : 4, height: isHere ? 12 : 4)
                .frame(width: 8, height: 30)
                .overlay(alignment: .top) {
                    if !isHere {
                        // The way here from the stop above.
                        VStack(spacing: 4) {
                            ForEach(0..<3, id: \.self) { _ in
                                Rectangle().fill(Theme.dot).frame(width: 2, height: 2)
                            }
                        }
                        .offset(y: -6)
                    }
                }
            Text(verbatim: when)
                .foregroundStyle(isHere ? Theme.ink : Theme.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(verbatim: amount)
                .monospacedDigit()
                .lineLimit(1)
        }
        .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
        .kerning(-0.16)
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }

    /// "January 1" and "January 2057", in the words' own language whatever the phone's.
    private var day: Date.FormatStyle {
        .dateTime.month(.wide).day().locale(Locale(identifier: "en_US"))
    }

    private var month: Date.FormatStyle {
        .dateTime.month(.wide).year().locale(Locale(identifier: "en_US"))
    }

    private var paceQuestion: some View {
        VStack(spacing: 0) {
            title("Pick your pace.")
            Text(verbatim: plan.pace.line)
                .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
                .kerning(-0.16)
                .foregroundStyle(Theme.quiet)
                .padding(.top, 6)
            HStack(spacing: 8) {
                ForEach(Pace.allCases, id: \.self) { pace in
                    paceButton(pace)
                }
            }
            .padding(.top, 20)
        }
        .padding(.horizontal, 20)
    }

    private func paceButton(_ pace: Pace) -> some View {
        let isPicked = plan.pace == pace
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            plan.pace = pace
        } label: {
            HStack(spacing: 8) {
                // One tile, in the horse's own colour.
                Rectangle()
                    .fill(Theme.swatch(pace.coat))
                    .frame(width: 8, height: 12)
                Text(verbatim: pace.name)
                    .font(.custom(Typeface.medium, size: 15, relativeTo: .subheadline))
                    .kerning(-0.15)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .background(Theme.page, in: shape)
            .overlay {
                shape.strokeBorder(isPicked ? Theme.ink : Theme.hairline, lineWidth: isPicked ? 1.5 : 1)
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle())
        .accessibilityHint(Text(verbatim: pace.line))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var amountQuestion: some View {
        VStack(spacing: 0) {
            title("How much a month?")
            answer(money(plan.monthly), isFull: plan.isFull(on: .amount))
            TileSlider(
                share: $plan.amountShare, isActive: page == .amount && !isStill, isFull: isFull, picture: sliderPicture,
                label: "Amount a month", value: money(plan.monthly),
                onStep: { up in plan.stepAmount(up: up) })
                .padding(.top, 8)
            ends("$5", "$500")
        }
    }

    private var yearsQuestion: some View {
        VStack(spacing: 0) {
            title("For how long?")
            answer("\(plan.years) years", isFull: plan.isFull(on: .years))
            TileSlider(
                share: $plan.yearsShare, isActive: page == .years && !isStill, isFull: isFull, picture: sliderPicture,
                label: "Years", value: "\(plan.years) years",
                onStep: { up in plan.stepYears(up: up) })
                .padding(.top, 8)
            ends("\(Plan.spans.lowerBound) years", "\(Plan.spans.upperBound) years")
        }
    }

    private func title(_ words: String) -> some View {
        Text(verbatim: words)
            .font(.custom(Typeface.light, size: 34, relativeTo: .title))
            .kerning(-1.53)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
            .allowsHitTesting(false)
    }

    private var isFull: Bool { plan.isFull(on: page) }

    /// The engine draws the sliders too, so their embers and the horse's rise together.
    private func sliderPicture(_ share: Double, _ date: Date, _ height: Double) -> TileFrame {
        let heat = isStill ? (isFull ? 1 : 0) : stage.engine.heat
        return stage.engine.slider(
            share: share, coat: plan.pace.coat, heat: heat, at: stage.time(at: date), height: height)
    }

    private func fusePicture(_ date: Date, _ size: CGSize) -> TileFrame {
        stage.engine.fuse(
            share: hold.share(at: date), at: stage.time(at: date), left: 20,
            width: Double(size.width), height: Double(size.height))
    }

    private func answer(_ words: String, isFull: Bool) -> some View {
        Text(verbatim: words)
            .font(.custom(Typeface.light, size: 56, relativeTo: .largeTitle))
            .kerning(-2.8)
            .monospacedDigit()
            .foregroundStyle(isFull ? Theme.ember : Theme.ink)
            .animation(Motion.arrive(isFull ? 0.5 : 0.2), value: isFull)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .allowsHitTesting(false)
            // The slider under it says the same.
            .accessibilityHidden(true)
    }

    private func ends(_ low: String, _ high: String) -> some View {
        HStack {
            Text(verbatim: low)
            Spacer()
            Text(verbatim: high)
        }
        .font(.custom(Typeface.regular, size: 13, relativeTo: .footnote))
        .foregroundStyle(Theme.quiet)
        .padding(.horizontal, 20)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: The chart's words

    private var finePrint: some View {
        Text(verbatim: "Assumes \(Int((sums.yearlyGrowth * 100).rounded()))% growth a year, compounded monthly. Returns aren’t guaranteed.")
            .font(.custom(Typeface.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Theme.quiet)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .frame(maxWidth: 290)
            .allowsHitTesting(false)
    }

    private func chartWords(size: CGSize) -> some View {
        let cell = TileGrid.fitting(width: Double(size.width), height: Double(size.height))
        // Under the chart's last row, which stands where the welcome page's ground is.
        let base = CGFloat((Double(size.height) * TileEngine.openGroundShare / cell.height).rounded() * cell.height)
        return ZStack(alignment: .top) {
            Color.clear
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill || page != .chart)) { timeline in
                balance(years: years(at: timeline.date))
            }
            .padding(.top, size.height * 0.136)
            .shown(page == .chart, after: wait(1.0))

            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill || page != .chart)) { timeline in
                breakdown(years: years(at: timeline.date))
            }
            .padding(.top, base + 8)
            .padding(.horizontal, 20)
            .shown(page == .chart, after: wait(0.35))
        }
        .allowsHitTesting(false)
    }

    private func years(at date: Date) -> Double {
        let standing = stage.engine.progress(at: stage.time(at: date))
        return Double(plan.years) * min(standing, scrub ?? 1)
    }

    private func balance(years: Double) -> some View {
        let whole = Int(years.rounded())
        return VStack(spacing: 2) {
            Text(verbatim: "\(money(plan.monthly)) a month, after \(whole) \(whole == 1 ? "year" : "years")")
                .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
                .kerning(-0.16)
                .foregroundStyle(Theme.quiet)
            Text(verbatim: money(sums.balance(afterYears: years)))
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
                Text(verbatim: "Today")
                Spacer()
                Text(verbatim: "\(plan.years) years")
            }
            .font(.custom(Typeface.regular, size: 13, relativeTo: .footnote))
            .foregroundStyle(Theme.quiet)
            .padding(.bottom, 20)

            VStack(spacing: 10) {
                row("Growth", sums.growth(afterYears: years), coat: plan.pace.coat, isAlight: plan.fire > 0)
                row("You put in", sums.paidIn(afterYears: years), coat: .grey, isAlight: false)
            }
        }
    }

    private func row(_ name: String, _ amount: Double, coat: Coat, isAlight: Bool) -> some View {
        let colours = [Theme.swatch(coat), isAlight ? Theme.emberBright : Theme.swatch(coat)]
        return HStack(spacing: 10) {
            // One tile, in the colours it has in the chart.
            Rectangle()
                .fill(LinearGradient(colors: colours, startPoint: .leading, endPoint: .trailing))
                .frame(width: 8, height: 12)
            Text(verbatim: name)
            Spacer()
            Text(verbatim: money(amount))
                .monospacedDigit()
        }
        .font(.custom(Typeface.regular, size: 16, relativeTo: .callout))
        .kerning(-0.16)
        .accessibilityElement(children: .combine)
    }

    // MARK: Moving between pages

    /// How long the next words wait for the last ones to go. Nothing waits when nothing moves.
    private func wait(_ seconds: Double) -> Double { isStill ? 0 : seconds }

    private func goOn() {
        scrub = nil
        if page == .welcome, hasFinished {
            plan = Plan()
            hasFinished = false
        }
        if page == .dayOne {
            // Round to the start: there's no app behind this yet.
            hasFinished = true
            page = .welcome
        } else {
            page = Page(rawValue: page.rawValue + 1) ?? .welcome
        }
    }

    /// The button under the chart, held to the end.
    private func start() {
        guard page == .chart else { return }
        scrub = nil
        bursts += 1
        page = .dayOne
        hold = Hold()
    }

    private func goBack() {
        scrub = nil
        hold = Hold()
        page = Page(rawValue: page.rawValue - 1) ?? .welcome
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
    /// Fades in after the last words have gone, and out at once.
    func shown(_ isShown: Bool, after delay: Double) -> some View {
        opacity(isShown ? 1 : 0)
            .animation(isShown ? Motion.arrive(0.4, after: delay) : Motion.leave, value: isShown)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }

    /// Comes up into place once, as the app opens.
    func arriving(_ hasArrived: Bool, still: Bool, after delay: Double) -> some View {
        opacity(hasArrived ? 1 : 0)
            .offset(y: hasArrived || still ? 0 : 12)
            .animation(Motion.arrive(0.6, after: still ? 0 : delay), value: hasArrived)
    }
}

#Preview("Onboarding") {
    let _ = Typeface.register()
    OnboardingView()
}
