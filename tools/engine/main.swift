import Foundation

// Checks the engine and records a scripted run for tools/engine/render.js:
// the horses come in, a finger parts them, Get started, the chart is scrubbed, and they run again.
let folder = CommandLine.arguments[1]
let output = CommandLine.arguments[2]
let still = CommandLine.arguments.count > 3
let plates = HorsePlates(data: try Data(contentsOf: URL(fileURLWithPath: folder + "/horse.bin")))!
let sums = Compounding()

func check(_ condition: Bool, _ what: String) {
    print(condition ? "ok   \(what)" : "FAIL \(what)")
    if !condition { exit(1) }
}
check(Int(sums.balance(afterYears: 20).rounded()) == 104_185, "$200 a month for 20 years is $104,185")
check(sums.paidIn(afterYears: 20) == 48_000, "of which $48,000 was paid in")

for (width, height) in [(320.0, 568.0), (375, 667), (375, 812), (393, 852), (402, 874), (440, 956)] {
    let engine = TileEngine(plates: plates)
    engine.layOut(width: width, height: height)
    var time = 0.0
    var fullest = 0
    var emptiest = Int.max
    while time < 9 {
        if time > 3, engine.scene == .running, time < 6 { engine.showChart(at: time) }
        if time > 6, engine.scene == .chart { engine.runAgain(at: time) }
        let frame = engine.frame(at: time)
        var seen = Set<Int>()
        for tile in frame.tiles {
            let slot = Int(tile.y / frame.cell.height) * 1000 + Int(tile.x / frame.cell.width)
            if !seen.insert(slot).inserted { check(false, "two tiles in one cell at \(time)") }
            if tile.x < 0 || tile.x > width || tile.y < 0 || tile.y > height { check(false, "a tile off the page") }
        }
        if time > 1.6 { fullest = max(fullest, frame.tiles.count); emptiest = min(emptiest, frame.tiles.count) }
        time += 1.0 / 60
    }
    check(emptiest > 150, "\(Int(width))x\(Int(height)): \(emptiest) to \(fullest) tiles, never an empty page")
}

let engine = TileEngine(plates: plates, isStill: still)
engine.layOut(width: 393, height: 852)
let palette = TilePalette()
func hex(_ colour: RGB) -> String {
    String(format: "#%02x%02x%02x", Int(colour.red * 255 + 0.5), Int(colour.green * 255 + 0.5), Int(colour.blue * 255 + 0.5))
}
var lines = ["{\"tiles\":\(palette.tiles.map(hex)),\"characters\":\(palette.characters.map(hex)),\"w\":\(engine.grid.width),\"h\":\(engine.grid.height),\"frames\":["]
let tap = 4.6, back = 10.6, end = 13.0
let started = Date()
var frames = 0
for index in 0..<Int(end * 60) {
    let time = Double(index) / 60
    if time >= 2.5, time < 3.7 {
        let share = (time - 2.5) / 1.2
        engine.touch(x: 330 - 230 * share, y: 360 + 40 * sin(share * 5))
    } else { engine.letGo() }
    if time >= tap, time < back { engine.showChart(at: time) }
    if time >= back { engine.runAgain(at: time) }
    if time >= 7.6, time < 9.6 {
        let share = (time - 7.6) / 2
        engine.scrub = 1 - 0.62 * sin(share * .pi)
    } else { engine.scrub = nil }
    let frame = engine.frame(at: time)
    frames += 1
    let years = 20 * min(engine.progress(at: time), engine.scrub ?? 1)
    func f(_ value: Double) -> String { String(format: "%.1f", value) }
    let tiles = frame.tiles.map { "\(f($0.x)),\(f($0.y)),\($0.colour),\($0.character),\($0.isInked ? 1 : 0)" }.joined(separator: ",")
    let marks = frame.marks.map { "\(f($0.x)),\(f($0.y)),\($0.character),\($0.coat.rawValue)" }.joined(separator: ",")
    let dots = frame.dots.map { "\(f($0.x)),\(f($0.y)),\(String(format: "%.2f", $0.size)),\(String(format: "%.2f", $0.opacity)),\($0.isTeal ? 1 : 0)" }.joined(separator: ",")
    let dashes = frame.dashes.map { "\(f($0.x)),\(f($0.y))" }.joined(separator: ",")
    lines.append("\(index == 0 ? "" : ","){\"t\":\(time),\"chart\":\(engine.scene == .chart),\"years\":\(years),\"balance\":\(sums.balance(afterYears: years)),\"paid\":\(sums.paidIn(afterYears: years)),\"tiles\":[\(tiles)],\"marks\":[\(marks)],\"dots\":[\(dots)],\"dashes\":[\(dashes)]}")
}
print(String(format: "%.2f ms a frame, writing it down included", Date().timeIntervalSince(started) * 1000 / Double(frames)))
lines.append("]}")
try lines.joined(separator: "\n").write(toFile: output, atomically: true, encoding: .utf8)
