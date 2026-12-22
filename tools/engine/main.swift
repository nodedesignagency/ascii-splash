import Foundation

// Checks the engine and records a scripted run through the five pages for tools/engine/render.js.
let folder = CommandLine.arguments[1]
let output = CommandLine.arguments[2]
let plates = HorsePlates(data: try Data(contentsOf: URL(fileURLWithPath: folder + "/horse.bin")))!

func check(_ condition: Bool, _ what: String) {
    print(condition ? "ok   \(what)" : "FAIL \(what)")
    if !condition { exit(1) }
}

var sample = Plan()
check(Int(sample.sums.balance(afterYears: 20).rounded()) == 92_408, "$200 a month for 20 years at 6% is $92,408")
check(sample.sums.paidIn(afterYears: 20) == 48_000, "of which $48,000 was paid in")
sample.amountShare = 0
check(sample.monthly == 5, "the amount slider starts at $5")
sample.amountShare = 1
check(sample.monthly == 500, "and ends at $500")
for step in 0...200 {
    sample.amountShare = Double(step) / 200
    let monthly = sample.monthly
    sample.amountShare = sample.amountShare
    if sample.monthly != monthly { check(false, "$\(monthly) stays put when its own place is set again") }
}

sample.monthly = 5
var stops = 0
while sample.monthly < 500, stops < 100 { sample.stepAmount(up: true); stops += 1 }
check(sample.monthly == 500 && stops == 41, "41 swipes from $5 to $500")
while sample.monthly > 5, stops > 0 { sample.stepAmount(up: false); stops -= 1 }
check(sample.monthly == 5 && stops == 0, "and 41 back")

let calendar = Calendar(identifier: .gregorian)
let december = calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 9))!
let first = calendar.dateComponents([.year, .month, .day], from: Plan.firstDay(after: december))
check(first.year == 2027 && first.month == 1 && first.day == 1, "from 22 December, the first amount goes in on 1 January")

/// One cell never holds two things, nothing leaves the page, and there's always something on it.
func look(_ frame: TileFrame, _ width: Double, _ height: Double, _ what: String) {
    var seen = Set<Int>()
    func claim(_ x: Double, _ y: Double) {
        if x < 0 || x > width || y < 0 || y > height + frame.cell.height { check(false, "\(what): off the page") }
        if !seen.insert(Int(y / frame.cell.height) * 1000 + Int(x / frame.cell.width)).inserted {
            check(false, "\(what): two things in one cell")
        }
    }
    frame.tiles.forEach { claim($0.x, $0.y) }
    frame.marks.forEach { claim($0.x, $0.y) }
    frame.dots.forEach { claim($0.x, $0.y) }
    frame.dashes.forEach { claim($0.x, $0.y) }
}

for (width, height, inset) in [(320.0, 568.0, 0.0), (375, 667, 0), (375, 812, 34), (393, 852, 34), (402, 874, 34), (440, 956, 34)] {
    for isStill in [false, true] {
        let engine = TileEngine(plates: plates, isStill: isStill)
        engine.layOut(width: width, height: height, askingRoom: max(inset + 6, 20) + 315)
        var plan = Plan()
        var time = 0.0
        var fewest = Int.max
        var most = 0
        var emptiest = ""
        // Forward through every page, back through every page, then round from the chart.
        let route: [Page] = [.welcome, .pace, .amount, .years, .chart, .years, .amount, .pace, .welcome, .pace, .amount, .years, .chart, .welcome, .pace, .amount, .years, .chart, .dayOne, .welcome]
        for (index, page) in route.enumerated() {
            plan.pace = Pace(rawValue: index % 3)!
            if page == .amount { plan.amountShare = Double(index % 4) / 3 }
            if page == .years { plan.yearsShare = Double(index % 5) / 4 }
            engine.show(page, plan: plan, at: time)
            for step in 0..<130 {
                let frame = engine.frame(at: time)
                look(frame, width, height, "\(Int(width))x\(Int(height)) \(page)")
                if step > 95 { if frame.tiles.count < fewest { emptiest = "\(page), \(index)" }; fewest = min(fewest, frame.tiles.count); most = max(most, frame.tiles.count) }
                time += 1.0 / 60
            }
        }
        check(fewest > 40, "\(Int(width))x\(Int(height))\(isStill ? " still" : ""): \(fewest) to \(most) tiles, fewest on \(emptiest)")
    }
}

// The run that's drawn.
let engine = TileEngine(plates: plates)
engine.layOut(width: 393, height: 852, askingRoom: 355)
let palette = TilePalette()
func hex(_ colour: RGB) -> String {
    String(format: "#%02x%02x%02x", Int(colour.red * 255 + 0.5), Int(colour.green * 255 + 0.5), Int(colour.blue * 255 + 0.5))
}
var plan = Plan()
func ease(_ time: Double, _ from: Double, _ to: Double) -> Double {
    let share = min(1, max(0, (time - from) / (to - from)))
    return share * share * (3 - 2 * share)
}
let turns: [(at: Double, page: Page)] = [(0, .welcome), (3.6, .pace), (7.8, .amount), (12.0, .years), (16.2, .chart), (22.7, .dayOne), (27.6, .welcome)]
let end = 30.0
var lines = ["{\"tiles\":\(palette.tiles.map(hex)),\"characters\":\(palette.characters.map(hex)),\"swatches\":\(Coat.allCases.map { hex(TilePalette.swatch(of: $0)) }),\"w\":\(engine.grid.width),\"h\":\(engine.grid.height),\"frames\":["]
let started = Date()
var spent = 0.0
let count = Int(end * 60)
func f(_ value: Double) -> String { String(Double(Int(value * 100 + 0.5)) / 100) }
for index in 0..<count {
    let time = Double(index) / 60
    let page = turns.last { $0.at <= time }!.page
    if time >= 4.9 { plan.pace = .bold }
    if time >= 6.2 { plan.pace = .balanced }
    if time >= 8.6, time < 11.6 {
        let from = Plan().amountShare
        plan.amountShare = time < 9.4 ? from - ease(time, 8.6, 9.4) * from : ease(time, 9.6, 11.3)
        if time > 11.3 { plan.monthly = 500 }
    }
    if time >= 12.9, time < 15.8 {
        plan.yearsShare = time < 13.7 ? 0.6 * (1 - ease(time, 12.9, 13.7)) : ease(time, 14.0, 15.6)
    }
    if time >= 2.0, time < 3.1 {
        let share = (time - 2.0) / 1.1
        engine.touch(x: 320 - 240 * share, y: 380 - 60 * sin(share * 3))
    } else { engine.letGo() }
    engine.show(page, plan: plan, at: time)
    engine.scrub = time >= 19.2 && time < 21.2 ? 1 - 0.6 * sin((time - 19.2) / 2 * .pi) : nil
    let hold = time < 21.5 || time >= 22.7 ? 0 : min(1, (time - 21.5) / 1.1)
    engine.hold = hold
    let fuse = engine.fuse(share: hold, at: time, left: 20, width: 353, height: 54)
    let before = Date()
    let frame = engine.frame(at: time)
    spent += Date().timeIntervalSince(before)
    // The slider on show, or the one just left as it fades.
    let isAmount = page == .amount || (page == .years && time < 12.4)
    let slider = engine.slider(
        share: isAmount ? plan.amountShare : plan.yearsShare, coat: plan.pace.coat, heat: engine.heat, at: time, height: 44)
    let years = Double(engine.plan.years) * min(engine.progress(at: time), engine.scrub ?? 1)
    let sums = engine.plan.sums
    let tiles = frame.tiles.map { "\(f($0.x)),\(f($0.y)),\($0.colour),\($0.character),\($0.isInked ? 1 : 0)" }.joined(separator: ",")
    let bar = slider.tiles.map { "\(f($0.x)),\(f($0.y)),\($0.colour),\($0.character),0" }.joined(separator: ",")
    let rest = slider.dots.map { "\(f($0.x)),\(f($0.y))" }.joined(separator: ",")
    let marks = frame.marks.map { "\(f($0.x)),\(f($0.y)),\($0.character),\($0.isPale ? 1 : 0)" }.joined(separator: ",")
    let dots = frame.dots.map { "\(f($0.x)),\(f($0.y)),\(f($0.size)),\(f($0.opacity)),\($0.tint.rawValue)" }.joined(separator: ",")
    let dashes = frame.dashes.map { "\(f($0.x)),\(f($0.y))" }.joined(separator: ",")
    lines.append("\(index == 0 ? "" : ","){\"t\":\(time),\"page\":\(page.rawValue),\"pace\":\(plan.pace.rawValue),\"coat\":\(plan.pace.coat.rawValue),\"line\":\"\(plan.pace.line)\",\"rate\":\(Int((plan.pace.yearlyGrowth * 100).rounded())),\"monthly\":\(plan.monthly),\"amount\":\(plan.amountShare),\"span\":\(plan.years),\"reach\":\(plan.yearsShare),\"years\":\(years),\"balance\":\(sums.balance(afterYears: years)),\"paid\":\(sums.paidIn(afterYears: years)),\"hold\":\(f(hold)),\"fuse\":[\(fuse.tiles.map { "\(f($0.x)),\(f($0.y)),\($0.colour),\($0.character),0" }.joined(separator: ","))],\"fire\":\(plan.fire),\"heat\":\(f(engine.heat)),\"full\":\(plan.isFull(on: page)),\"bar\":[\(bar)],\"rest\":[\(rest)],\"tiles\":[\(tiles)],\"marks\":[\(marks)],\"dots\":[\(dots)],\"dashes\":[\(dashes)]}")
}
print(String(format: "%.2f ms a frame; %.0f s to record", spent * 1000 / Double(count), Date().timeIntervalSince(started)))
lines.append("],\"turns\":[\(turns.map { "[\($0.at),\($0.page.rawValue)]" }.joined(separator: ","))]}")
try lines.joined(separator: "\n").write(toFile: output, atomically: true, encoding: .utf8)
