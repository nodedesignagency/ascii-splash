import Foundation

/// What a monthly amount becomes when it's left alone: the numbers behind the chart.
struct Compounding: Sendable {
    var monthly = 200.0
    var years = 20
    var yearlyGrowth = 0.07

    /// Deposits at the end of each month, growth compounded monthly.
    func balance(afterYears years: Double) -> Double {
        let rate = yearlyGrowth / 12
        let months = max(0, years * 12)
        return monthly * (pow(1 + rate, months) - 1) / rate
    }

    func paidIn(afterYears years: Double) -> Double {
        monthly * 12 * max(0, years)
    }

    func growth(afterYears years: Double) -> Double {
        max(0, balance(afterYears: years) - paidIn(afterYears: years))
    }
}
