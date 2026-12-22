import Foundation

/// The pages, in order.
enum Page: Int, CaseIterable, Sendable {
    case welcome, pace, amount, years, chart, dayOne

    /// The ones that count as steps: the questions and what they add up to.
    static let steps = 4
}

/// How bold to be. Each pace is one of the horses, with a stride of its own.
enum Pace: Int, CaseIterable, Sendable {
    case steady, balanced, bold

    var name: String {
        switch self {
        case .steady: "Steady"
        case .balanced: "Balanced"
        case .bold: "Bold"
        }
    }

    var line: String {
        switch self {
        case .steady: "Mostly bonds. Smaller ups and downs."
        case .balanced: "Stocks and bonds. Some ups and downs."
        case .bold: "Mostly stocks. Bigger ups and downs."
        }
    }

    /// What the chart assumes a year. Round numbers for the drawing, not a forecast.
    var yearlyGrowth: Double {
        switch self {
        case .steady: 0.04
        case .balanced: 0.06
        case .bold: 0.08
        }
    }

    var coat: Coat {
        switch self {
        case .steady: .palomino
        case .balanced: .bay
        case .bold: .black
        }
    }
}

/// The answers so far. They start somewhere sensible, so every page can be passed with one tap.
struct Plan: Equatable, Sendable {
    static let amounts = 5.0...500.0
    static let spans = 5...30

    var pace = Pace.balanced
    var monthly = 200.0
    var years = 20

    /// Where the amount sits on its slider. The slider's squared, so small amounts get the room.
    var amountShare: Double {
        get { ((monthly - Self.amounts.lowerBound) / (Self.amounts.upperBound - Self.amounts.lowerBound)).squareRoot() }
        set {
            let share = min(1, max(0, newValue))
            let raw = Self.amounts.lowerBound + share * share * (Self.amounts.upperBound - Self.amounts.lowerBound)
            let step = raw < 100 ? 5.0 : raw < 200 ? 10.0 : 25.0
            monthly = min(Self.amounts.upperBound, max(Self.amounts.lowerBound, (raw / step).rounded() * step))
        }
    }

    /// One step along the amounts the slider stops at: by 5 to 100, by 10 to 200, then by 25.
    mutating func stepAmount(up: Bool) {
        let edge = up ? monthly : monthly - 1
        let step = edge < 100 ? 5.0 : edge < 200 ? 10.0 : 25.0
        monthly = min(Self.amounts.upperBound, max(Self.amounts.lowerBound, monthly + (up ? step : -step)))
    }

    mutating func stepYears(up: Bool) {
        years = min(Self.spans.upperBound, max(Self.spans.lowerBound, years + (up ? 1 : -1)))
    }

    var yearsShare: Double {
        get { Double(years - Self.spans.lowerBound) / Double(Self.spans.upperBound - Self.spans.lowerBound) }
        set {
            let share = min(1, max(0, newValue))
            years = Self.spans.lowerBound + Int((share * Double(Self.spans.upperBound - Self.spans.lowerBound)).rounded())
        }
    }

    /// The slider on this page is at its very end.
    func isFull(on page: Page) -> Bool {
        switch page {
        case .amount: monthly >= Self.amounts.upperBound
        case .years: years >= Self.spans.upperBound
        case .welcome, .pace, .chart, .dayOne: false
        }
    }

    /// How far the answers were pushed, for the chart they lead to: one slider at its end, or both.
    var fire: Double {
        switch (isFull(on: .amount), isFull(on: .years)) {
        case (true, true): 1
        case (false, false): 0
        default: 0.62
        }
    }

    /// The day the first amount goes in: the first of next month.
    static func firstDay(after date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Date {
        calendar.nextDate(after: date, matching: DateComponents(day: 1), matchingPolicy: .nextTime) ?? date
    }

    var sums: Compounding {
        Compounding(monthly: monthly, years: years, yearlyGrowth: pace.yearlyGrowth)
    }
}
