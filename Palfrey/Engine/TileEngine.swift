import Foundation

/// One picture of the page: what goes in each cell that isn't blank. Positions are cells' centres
/// in points.
struct TileFrame: Sendable {
    struct Tile: Sendable {
        var x: Double
        var y: Double
        var colour: Int
        var character: UInt8
        /// A few characters are printed in ink instead of the tile's own pale tone.
        var isInked: Bool
    }

    struct Mark: Sendable {
        var x: Double
        var y: Double
        var character: UInt8
        var isPale: Bool
    }

    /// A small square: a horse's shadow, the echo of where it just was, a year not reached yet.
    struct Dot: Sendable {
        enum Tint: Int, Sendable { case ink, teal, ember }

        var x: Double
        var y: Double
        var size: Double
        var opacity: Double
        var tint = Tint.ink
    }

    struct Dash: Sendable {
        var x: Double
        var y: Double
    }

    var cell = TileGrid.zero
    var tiles: [Tile] = []
    var marks: [Mark] = []
    var dots: [Dot] = []
    var dashes: [Dash] = []
}

struct TileGrid: Equatable, Sendable {
    var width: Double
    var height: Double
    var columns: Int
    var rows: Int

    static let zero = TileGrid(width: 1, height: 1, columns: 0, rows: 0)

    /// Sixty tiles across any iPhone, so the horses are the same drawing on all of them.
    static func fitting(width: Double, height: Double) -> TileGrid {
        guard width > 0, height > 0 else { return .zero }
        let cell = width / 60
        let tall = cell * 1.48
        return TileGrid(width: cell, height: tall, columns: 60, rows: Int((height / tall).rounded(.up)))
    }

    func x(_ column: Int) -> Double { (Double(column) + 0.5) * width }
    func y(_ row: Int) -> Double { (Double(row) + 0.5) * height }
}

/// The whole animation as a function of time, with nothing of SwiftUI in it, so
/// `tools/engine/run.sh` runs the very same code on any machine.
///
/// Five horses run all the way through. A page only says where each should be and how big, and
/// they gallop there, so the pages are one shot rather than five. Everything snaps to the grid:
/// horses and flying tiles only ever fill cells.
final class TileEngine {
    struct Chart {
        var firstColumn: Int
        var columns: Int
        var baseRow: Int
        var tallest: Int
    }

    private struct Cell {
        var column: Int
        var row: Int
        var isPaidIn: Bool
        /// 0 at the first column, 1 at the last.
        var along: Double
        var light: Double
        var colour: Int
    }

    /// A tile of your horse on its way to its place in the chart.
    private struct Flight {
        var fromX: Double
        var fromY: Double
        var colour: Int
        var target: Int
        var leaves: Double
        var lands: Double
        var driftX: Double
        var driftY: Double
    }

    /// Where a horse is, or should be: its middle, the ground under it, its size, and how far it
    /// fades into the distance.
    private struct Place {
        var x: Double
        var ground: Double
        var scale: Double
        var haze: Double
    }

    /// A tile of the chart after it bursts: thrown up, then falling. One in four finds its way to
    /// the pony; the rest are gone by the ground.
    private struct Spark {
        var fromX: Double
        var fromY: Double
        var colour: Int
        var waits: Double
        var speedX: Double
        var speedY: Double
        var lasts: Double
        var home: (x: Double, y: Double)?
    }

    private struct Horse {
        let coat: Coat
        let sway: Double
        var stride: Double
        var now = Place(x: 0, ground: 0, scale: 1, haze: 0)
        var speed = Place(x: 0, ground: 0, scale: 0, haze: 0)
        /// Seconds after the pack comes in.
        let delay: Double
    }

    let isStill: Bool
    private let plates: HorsePlates
    private let palette = TilePalette()

    private(set) var page = Page.welcome
    private(set) var plan = Plan()
    private(set) var grid = TileGrid.zero
    private(set) var chart = Chart(firstColumn: 3, columns: 54, baseRow: 40, tallest: 22)

    private var size = (width: 0.0, height: 0.0)
    /// The ground on the welcome page and under the chart, and on the pages that ask something.
    private var openGround = 0.0
    private var askingGround = 0.0
    private var lastTime = 0.0
    private var clock = 0.0
    private var distance = 0.0
    private var speed = 1.0
    private var ground = 0.0

    private var horses: [Horse] = [
        Horse(coat: .bay, sway: 0.0, stride: 0.0, delay: 0),
        Horse(coat: .black, sway: 1.7, stride: 0.62, delay: 0.10),
        Horse(coat: .chestnut, sway: 3.1, stride: 0.27, delay: 0.20),
        Horse(coat: .grey, sway: 4.4, stride: 0.81, delay: 0.16),
        Horse(coat: .palomino, sway: 5.6, stride: 0.44, delay: 0.26),
    ]
    private var enteredAt = 0.0
    private var chartBegan = 0.0
    /// The chart is being run over by the horses coming back.
    private var isErasing = false

    private var cells: [Cell] = []
    private var cellLands: [Double] = []
    private var flights: [Flight] = []
    private var sparks: [Spark] = []
    private var burstBegan = 0.0

    private var finger: (x: Double, y: Double)?
    private var fingerLast = (x: 0.0, y: 0.0)
    private var give = 0.0
    /// How far a slider at its end has set things alight, 0 to 1.
    private(set) var heat = 0.0
    /// The share of the chart under the finger, or nil for all of it.
    var scrub: Double?
    /// How far the button under the chart has been held, 0 to 1. The chart burns with it.
    var hold = 0.0

    /// The burst: when the pony starts to stand, and when it's whole.
    static let ponyStands = (first: 0.90, last: 1.22)

    /// How far down the page the welcome ground and the foot of the chart are.
    static let openGroundShare = 0.62
    static let strideTime = 0.74
    static let entrance = 1.35
    /// When the first and the last column of the chart are standing, after the tap: what you put
    /// in lands first, then what it grew stacks up on it.
    static let paidInLands = (first: 0.42, last: 1.15)
    static let growthLands = (first: 0.85, last: 2.0)

    init(plates: HorsePlates, isStill: Bool = false) {
        self.plates = plates
        self.isStill = isStill
    }

    // MARK: What the screen tells it

    /// `askingRoom` is what the words and controls need at the foot of the pages that ask
    /// something: the horses stand on it.
    func layOut(width: Double, height: Double, askingRoom: Double) {
        guard width > 0, height > 0 else { return }
        let asking = min(height * 0.585, max(height * 0.3, height - askingRoom))
        guard size.width != width || size.height != height || abs(asking - askingGround) > 0.5 else { return }
        size = (width, height)
        grid = .fitting(width: width, height: height)
        openGround = height * Self.openGroundShare
        askingGround = asking
        let base = Int((openGround / grid.height).rounded()) - 1
        chart = Chart(firstColumn: 3, columns: 54, baseRow: base, tallest: max(8, Int(height * 0.31 / grid.height)))
        flights = []
        if page == .chart { buildChart() }
        settle()
    }

    func show(_ next: Page, plan: Plan, at time: Double) {
        let last = page
        guard next != last || plan != self.plan else { return }
        self.plan = plan
        guard next != last else { return }
        finger = nil
        scrub = nil
        if next == .chart {
            buildChart()
            prepareFlights(at: time)
            page = .chart
            chartBegan = time
            isErasing = false
        } else {
            page = next
            if last == .chart, next == .dayOne {
                flights = []
                isErasing = false
                burstBegan = time
                settle()
                prepareBurst()
            } else if last == .chart {
                flights = []
                isErasing = !isStill
                enteredAt = time
                settle()
            }
        }
    }

    func touch(x: Double, y: Double) { finger = (x, y) }

    func letGo() {
        fingerLast = finger ?? fingerLast
        finger = nil
    }

    /// The pace whose horse is under a tap.
    func pace(atX x: Double, y: Double) -> Pace? {
        guard page == .pace else { return nil }
        return Pace.allCases
            .compactMap { pace -> (pace: Pace, ground: Double)? in
                guard let horse = horses.first(where: { $0.coat == pace.coat }) else { return nil }
                let place = horse.now
                let isNear = abs(x - place.x) < 150 * place.scale
                    && y < place.ground + 16 && y > place.ground - 160 * place.scale
                return isNear ? (pace, place.ground) : nil
            }
            .max { $0.ground < $1.ground }?.pace
    }

    /// How much of the chart is standing, 0 to 1, for the number that counts with it.
    func progress(at time: Double) -> Double {
        // Leaving, the number holds what it said while it fades.
        guard page == .chart, !isStill else { return 1 }
        let (first, last) = Self.growthLands
        return min(1, max(0, (time - chartBegan - first) / (last - first)))
    }

    func isSettled(at time: Double) -> Bool { progress(at: time) >= 1 }

    // MARK: Where the horses go

    private func target(for coat: Coat) -> Place {
        let across = size.width / 393
        let isYours = coat == plan.pace.coat
        switch page {
        case .welcome:
            // The pack, all in sight, each with air round its head.
            let fit = min(across, openGround / 528)
            let down = openGround / 474
            let (x, y, scale, haze): (Double, Double, Double, Double) = switch coat {
            case .bay: (218, 474, 1.17, 0)
            case .black: (120, 372, 0.90, 0.04)
            case .chestnut: (286, 312, 0.77, 0.08)
            case .grey: (108, 250, 0.66, 0.05)
            case .palomino: (268, 206, 0.57, 0.10)
            }
            return Place(x: x * across, ground: y * down, scale: scale * fit, haze: haze)

        case .pace:
            let fit = min(across, askingGround / 498)
            let down = askingGround / 443
            if isYours { return Place(x: 200 * across, ground: askingGround, scale: 1.22 * fit, haze: 0) }
            let waiting = Pace.allCases.filter { $0 != plan.pace }.map(\.coat)
            if coat == waiting[0] { return Place(x: 280 * across, ground: 206 * down, scale: 0.60 * fit, haze: 0.16) }
            if coat == waiting[1] { return Place(x: 112 * across, ground: 256 * down, scale: 0.68 * fit, haze: 0.12) }
            return Place(x: -200 * across, ground: 230 * down, scale: 0.6 * fit, haze: 0.2)

        case .amount:
            let fit = min(across, askingGround / 498)
            if isYours {
                // The more a month, the bigger the horse.
                return Place(x: 197 * across, ground: askingGround, scale: (0.42 + 1.06 * plan.amountShare) * fit, haze: 0)
            }
            return Place(x: -220 * across, ground: horseRow(coat) * askingGround / 443, scale: 0.55 * fit, haze: 0.2)

        case .dayOne:
            let fit = min(across, askingGround / 498)
            // As small as a horse gets, whatever the plan: this is its first day.
            if isYours { return Place(x: 197 * across, ground: askingGround, scale: Self.pony * max(fit, across * 0.92), haze: 0) }
            return Place(x: -220 * across, ground: horseRow(coat) * askingGround / 443, scale: 0.55 * fit, haze: 0.2)

        case .years, .chart:
            let fit = min(across, askingGround / 498)
            if isYours {
                // Closer the longer it runs, its nose kept just inside the page.
                let scale = (1.62 + 0.80 * plan.yearsShare) * fit
                return Place(x: size.width - 10 - 132 * scale, ground: askingGround, scale: scale, haze: 0)
            }
            // The rest are still there at five years, and long gone by fifteen.
            let order = Double(Coat.allCases.filter { $0 != plan.pace.coat }.firstIndex(of: coat) ?? 0)
            let back = page == .chart ? 1.0 : min(1, plan.yearsShare / 0.4)
            guard order < 2 else { return Place(x: -220 * across, ground: 190 * fit, scale: 0.42 * fit, haze: 0.2) }
            return Place(
                x: (64 + order * 128 - back * 330) * across, ground: (184 - order * 8) * askingGround / 443,
                scale: 0.42 * fit, haze: 0.18)
        }
    }

    private static let pony = 0.52
    private static let grown = 1.42

    private func horseRow(_ coat: Coat) -> Double { coat == .palomino || coat == .black ? 206 : 256 }

    /// Everyone where the page wants them, at once.
    private func settle() {
        for index in horses.indices {
            horses[index].now = target(for: horses[index].coat)
            horses[index].speed = Place(x: 0, ground: 0, scale: 0, haze: 0)
        }
        ground = groundTarget
    }

    private var groundTarget: Double { page == .welcome || page == .chart ? openGround : askingGround }

    private func advance(to time: Double) {
        let step = min(0.05, max(0, time - lastTime))
        lastTime = time
        guard !isStill else {
            heat = plan.isFull(on: page) ? 1 : 0
            return settle()
        }
        clock += step
        // A sprung move, so a new answer half way through bends the path instead of restarting it.
        let pull = page == .amount || page == .years ? 8.5 : 5.6
        for index in horses.indices {
            var horse = horses[index]
            let rate = horse.coat == .black ? 1.16 : horse.coat == .palomino ? 0.86 : 1.0
            horse.stride += step * rate * (page == .dayOne ? 0.85 : 1 + 0.3 * heat) / Self.strideTime
            let goal = target(for: horse.coat)
            horse.now.x = Self.spring(horse.now.x, &horse.speed.x, to: goal.x, pull: pull, step: step)
            horse.now.ground = Self.spring(horse.now.ground, &horse.speed.ground, to: goal.ground, pull: pull, step: step)
            horse.now.scale = Self.spring(horse.now.scale, &horse.speed.scale, to: goal.scale, pull: pull, step: step)
            horse.now.haze = Self.spring(horse.now.haze, &horse.speed.haze, to: goal.haze, pull: pull, step: step)
            horses[index] = horse
        }
        ground += (groundTarget - ground) * (1 - exp(-step * 6))

        let wanted = switch page {
        case .welcome, .pace: 1.0
        case .amount: 1.1
        case .years: 1.9
        case .chart: 0.0
        case .dayOne: 0.5
        }
        let isFull = plan.isFull(on: page)
        heat += ((isFull ? 1 : 0) - heat) * (1 - exp(-step / (isFull ? 0.28 : 0.12)))
        if !isFull, heat < 0.01 { heat = 0 }
        speed += (wanted * (1 + 0.6 * heat) - speed) * (1 - exp(-step / (wanted == 0 ? 0.5 : 0.3)))
        if speed < 0.02, wanted == 0 { speed = 0 }
        distance += step * speed * size.width * 1.09
        let held = finger == nil ? 0.0 : 1.0
        give += (held - give) * (1 - exp(-step / (finger == nil ? 0.16 : 0.07)))
        if isErasing, time - enteredAt > Self.entrance { isErasing = false }
    }

    /// Critically damped: quick, and never past its place.
    private static func spring(_ value: Double, _ speed: inout Double, to goal: Double, pull: Double, step: Double) -> Double {
        speed += (pull * pull * (goal - value) - 2 * pull * speed) * step
        return value + speed * step
    }

    /// Fast in, then holding its place.
    private func entranceOffset(_ horse: Horse, at time: Double) -> Double {
        guard !isStill else { return 0 }
        let share = min(1, max(0, (time - enteredAt - horse.delay) / Self.entrance))
        return -size.width * 1.15 * pow(1 - share, 3)
    }

    // MARK: The picture

    func frame(at time: Double) -> TileFrame {
        var frame = TileFrame()
        frame.cell = grid
        guard grid.columns > 0 else { return frame }
        advance(to: time)

        var taken = [Bool](repeating: false, count: grid.columns * grid.rows)
        let since = page == .chart ? time - chartBegan : 0
        // Near horses first: they cover the ones behind.
        let order = horses.indices.sorted { horses[$0].now.ground > horses[$1].now.ground }

        if page == .chart {
            drawFlights(since: since, into: &frame, taken: &taken)
            drawChart(since: since, time: time, erasedUpTo: nil, into: &frame, taken: &taken)
        }
        if page == .dayOne { drawSparks(since: time - burstBegan, into: &frame, taken: &taken) }
        for index in order {
            draw(horses[index], at: time, since: since, into: &frame, taken: &taken)
        }
        for index in order {
            drawShadow(horses[index], at: time, since: since, into: &frame, taken: &taken)
        }
        if isErasing, let yours = horses.first(where: { $0.coat == (page == .welcome ? .bay : plan.pace.coat) }) {
            // The horses come back over the chart, and the chart goes as the nose passes.
            let nose = yours.now.x + entranceOffset(yours, at: time) + 126 * yours.now.scale
            drawChart(since: 99, time: time, erasedUpTo: nose, into: &frame, taken: &taken)
        }
        if page == .dayOne { drawGrown(at: time, into: &frame, taken: &taken) }
        if page == .years { drawPosts(into: &frame, taken: &taken) }
        drawDashes(into: &frame, taken: taken)
        return frame
    }

    // MARK: Horses

    private func pose(_ horse: Horse, back: Int = 0) -> Int {
        let count = plates.poses
        let stride = isStill ? horse.stride + 0.6 : horse.stride
        let now = Int((stride * Double(count)).rounded(.down))
        return ((now - back) % count + count) % count
    }

    /// Where a horse's drawing starts, swaying a little so the pack jostles.
    private func left(of horse: Horse, at time: Double) -> Double {
        let sway = isStill ? 0 : page == .welcome ? 11.0 : page == .pace ? 6 : 0
        return horse.now.x - HorsePlates.width / 2 * horse.now.scale
            + sin(clock * 0.9 + horse.sway) * sway + entranceOffset(horse, at: time)
    }

    private func columns(from left: Double, to right: Double) -> Range<Int> {
        let first = max(0, Int((left / grid.width).rounded(.down)))
        let last = min(grid.columns, Int((right / grid.width).rounded(.up)))
        return first..<max(first, last)
    }

    private func draw(
        _ horse: Horse, at time: Double, since: Double,
        into frame: inout TileFrame, taken: inout [Bool]
    ) {
        let isLeaving = page == .chart && horse.coat == plan.pace.coat
        if isLeaving, isStill || since > 1.4 { return }
        if page == .chart, !isLeaving, isStill || since > 1 { return }
        let isStanding = page == .dayOne && !isStill
        let sinceBurst = time - burstBegan
        let scale = horse.now.scale
        let left = left(of: horse, at: time)
        let top = horse.now.ground - HorsePlates.ground * scale
        let wide = grid.width / scale
        let tall = grid.height / scale
        let now = pose(horse)
        let firstRow = max(0, Int(top / grid.height) - 1)
        let lastRow = min(grid.rows - 1, Int(horse.now.ground / grid.height) + 1)
        guard firstRow <= lastRow else { return }

        for row in firstRow...lastRow {
            for column in columns(from: left - grid.width, to: left + HorsePlates.width * scale + grid.width) {
                let slot = row * grid.columns + column
                if taken[slot] { continue }
                if isLeaving, since >= leaving(column: column, row: row) { continue }
                if isStanding, sinceBurst < standing(column: column, row: row) { continue }
                let x = grid.x(column)
                let y = grid.y(row)
                guard let (fromX, fromY) = partedByFinger(x, y) else { continue }
                let unitX = (fromX - left) / scale
                let unitY = (fromY - top) / scale
                let cover = plates.average(.coverage, pose: now, x: unitX, y: unitY, width: wide, height: tall)
                guard cover > 0.06 else { continue }
                // Even a sliver keeps the horse behind off this cell, so two coats never touch.
                taken[slot] = true
                let black = plates.average(.points, pose: now, x: unitX, y: unitY, width: wide, height: tall) / cover
                if cover > (black > 0.5 ? 0.27 : 0.42) {
                    let light = plates.average(.light, pose: now, x: unitX, y: unitY, width: wide, height: tall) / cover
                    frame.tiles.append(tile(
                        column, row, x, y, coat: horse.coat, light: light, black: black, haze: horse.now.haze, pose: now))
                    continue
                }
                guard cover > 0.1 else { continue }
                // Loose characters where a tile is only partly horse; fewer along the back.
                let chance = Grain.value(column, row, 20 + now)
                if chance < (y < top + 75 * scale ? 0.2 : 0.42) {
                    let character = chance < 0.05 ? "o" : chance < 0.32 ? "'" : "."
                    frame.marks.append(.init(
                        x: x, y: y, character: character.utf8.first!, isPale: horse.coat.isPale || horse.now.haze > 0.09))
                }
            }
        }
    }

    /// The echo of the last strides behind a horse, and its shadow on the ground.
    private func drawShadow(
        _ horse: Horse, at time: Double, since: Double,
        into frame: inout TileFrame, taken: inout [Bool]
    ) {
        if page == .chart, isStill || since > 0.5 { return }
        if page == .dayOne, !isStill, time - burstBegan < Self.ponyStands.last { return }
        let scale = horse.now.scale
        let left = left(of: horse, at: time)
        let top = horse.now.ground - HorsePlates.ground * scale
        let groundRow = Int((horse.now.ground / grid.height).rounded())
        let wide = grid.width / scale
        let tall = grid.height / scale
        let now = pose(horse)
        let before = pose(horse, back: 2)
        let isNear = scale > 0.95
        let deep = isNear ? 4 : scale > 0.7 ? 2 : 1
        let firstRow = max(0, Int(top / grid.height) - 1)
        let lastRow = min(grid.rows - 1, groundRow + deep)
        guard firstRow <= lastRow else { return }

        for row in firstRow...lastRow {
            for column in columns(from: left - 6 * grid.width, to: left + HorsePlates.width * scale) {
                let slot = row * grid.columns + column
                if taken[slot] { continue }
                let x = grid.x(column)
                let y = grid.y(row)
                guard let (fromX, fromY) = partedByFinger(x, y) else { continue }
                let echo = plates.average(
                    .coverage, pose: before, x: (fromX - left) / scale + 4.2 * wide, y: (fromY - top) / scale,
                    width: wide, height: tall)
                if echo > 0.45 {
                    let grain = Grain.value(column, row, 7)
                    let isTeal = grain < 0.3
                    let isEmber = Grain.value(column, row, 70 + now / 2) < heat * 0.55
                    frame.dots.append(.init(
                        x: x, y: y, size: grid.width * (isEmber ? 0.42 : 0.3),
                        opacity: isEmber ? 0.9 : isTeal ? (isNear ? 0.6 : 0.35) : (isNear ? 0.34 : 0.2),
                        tint: isEmber ? .ember : isTeal ? .teal : .ink))
                    taken[slot] = true
                    continue
                }
                let below = row - groundRow
                guard below >= 1, below <= deep else { continue }
                let spread = [0, 0.40, 0.46, 0.38, 0.22][below] * HorsePlates.width * scale * 0.92
                let centre = left + HorsePlates.width / 2 * scale - Double(below) * 3
                let away = abs(x - centre) / spread
                let chance = 1.15 * (1 - away * away * away) - 0.12 * Double(below)
                if away < 1, Grain.value(column, row, 13 + now / 2) < chance {
                    frame.dots.append(.init(
                        x: x, y: y, size: grid.width * (0.36 - 0.035 * Double(below)),
                        opacity: (isNear ? 0.6 : 0.34) - 0.09 * Double(below)))
                    taken[slot] = true
                }
            }
        }
    }

    private func tile(
        _ column: Int, _ row: Int, _ x: Double, _ y: Double,
        coat: Coat, light: Double, black: Double, haze: Double, pose: Int
    ) -> TileFrame.Tile {
        var tone = (light - 0.10) * 1.5 + (Grain.value(column, row, pose) - 0.5) * 0.16
        tone = pow(min(1, max(0, tone)), 0.82)
        tone += (1 - tone) * haze
        let odd = Grain.value(column * 7 + 1, row * 3 + 2, 3 + pose / 4)
        var colour = TilePalette.index(coat: coat, light: tone, points: black)
        if odd < 0.013 {
            let which = Int(Grain.value(row + 5, column + 9, 77 + pose / 4) * Double(TilePalette.oddCount))
            colour = TilePalette.oddIndex(coat: coat, which)
        }
        // At full tilt the mane, the tail and the legs throw sparks.
        if heat > 0, Grain.value(column, row, 80 + pose / 2) < heat * (black > 0.5 ? 0.30 : 0.045) {
            colour = TilePalette.emberIndex(light: 0.25 + 0.7 * Grain.value(column, row, 90 + pose))
        }
        return TileFrame.Tile(
            x: x, y: y, colour: colour, character: character(for: colour, column, row, 11 + pose),
            isInked: odd > 0.97 && palette.tiles[colour].luminance > 0.35)
    }

    private func character(for colour: Int, _ column: Int, _ row: Int, _ seed: Int) -> UInt8 {
        let set = palette.sets[colour]
        return set[Int(Grain.value(column, row, seed) * Double(set.count))]
    }

    /// The pack makes room for a finger: cells near it show what was nearer to it, and the ones
    /// under it show nothing.
    private func partedByFinger(_ x: Double, _ y: Double) -> (Double, Double)? {
        guard give > 0.01 else { return (x, y) }
        let centre = finger ?? fingerLast
        let reach = 78.0
        let hole = 34.0 * give
        let acrossX = x - centre.x
        let acrossY = y - centre.y
        let away = (acrossX * acrossX + acrossY * acrossY).squareRoot()
        if away >= reach { return (x, y) }
        if away <= hole { return nil }
        let source = (away - hole) * reach / (reach - hole)
        return (centre.x + acrossX / away * source, centre.y + acrossY / away * source)
    }

    // MARK: From your horse to the chart

    /// When a cell of the horse lets go, after the tap: from the top, where the number is about to
    /// stand, and from the back.
    private func leaving(column: Int, row: Int) -> Double {
        let along = Double(column) / Double(max(1, grid.columns - 1))
        let first = askingGround * 0.25
        let down = min(1, max(0, (grid.y(row) - first) / max(1, askingGround - first)))
        return 0.03 + 0.34 * along + 0.46 * down + 0.10 * Grain.value(column, row, 62)
    }

    private func landing(_ cell: Cell) -> Double {
        let (first, last) = cell.isPaidIn ? Self.paidInLands : Self.growthLands
        return first + cell.along * (last - first)
    }

    private func buildChart() {
        cells = []
        let sums = plan.sums
        let years = Double(sums.years)
        let most = sums.balance(afterYears: years)
        for index in 0..<chart.columns {
            let along = Double(index) / Double(chart.columns - 1)
            let year = max(years * along, years * 0.02)
            let tall = max(1, Int((sums.balance(afterYears: year) / most * Double(chart.tallest)).rounded()))
            let paid = min(tall, max(1, Int((sums.paidIn(afterYears: year) / most * Double(chart.tallest)).rounded())))
            let column = chart.firstColumn + index
            for step in 0..<tall {
                let row = chart.baseRow - step
                let isPaid = step < paid
                let depth = isPaid ? Double(paid - 1 - step) : Double(tall - 1 - step)
                let grain = Grain.value(column, row, 41) - 0.5
                // Lit along its top edge, as the horses are along their backs.
                let light = max(0.12, 0.90 - depth * (isPaid ? 0.055 : 0.085)) + grain * 0.30
                let coat: Coat = isPaid ? .grey : plan.pace.coat
                var colour = TilePalette.index(coat: coat, light: light, points: 0)
                if Grain.value(column, row, 43) < 0.012 {
                    colour = TilePalette.oddIndex(coat: coat, Int(Grain.value(row, column, 44) * Double(TilePalette.oddCount)))
                }
                cells.append(Cell(column: column, row: row, isPaidIn: isPaid, along: along, light: light, colour: colour))
            }
        }
        cellLands = cells.map { landing($0) }
    }

    /// Pairs the horse's tiles with places in the chart, left to right: some shed at once as what
    /// you put in, then the horse itself becomes what it grew.
    private func prepareFlights(at time: Double) {
        flights = []
        guard !isStill, grid.columns > 0, let yours = horses.first(where: { $0.coat == plan.pace.coat }) else { return }
        var frame = TileFrame()
        var taken = [Bool](repeating: false, count: grid.columns * grid.rows)
        draw(yours, at: time, since: 0, into: &frame, taken: &taken)
        let tiles = frame.tiles.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
        guard !tiles.isEmpty else { return }

        var first = [Double](repeating: .infinity, count: cells.count)
        for isPaidIn in [true, false] {
            let places = cells.indices.filter { cells[$0].isPaidIn == isPaidIn }
            guard !places.isEmpty else { continue }
            let count = isPaidIn ? places.count : max(tiles.count, places.count)
            for index in 0..<count {
                let source = tiles[index * tiles.count / count]
                let target = places[index * places.count / count]
                let seed = isPaidIn ? 1 : 0
                let column = Int(source.x / grid.width)
                let row = Int(source.y / grid.height)
                let due = landing(cells[target]) + (Grain.value(index, seed, 61) - 0.5) * 0.10
                let leaves = isPaidIn ? max(0, due - 0.42 - 0.12 * Grain.value(index, seed, 62)) : leaving(column: column, row: row)
                let lands = max(due, leaves + 0.4)
                flights.append(Flight(
                    fromX: source.x, fromY: source.y, colour: source.colour, target: target,
                    leaves: leaves, lands: lands,
                    // Forward on the wind, and never up into the number.
                    driftX: 14 + 46 * Grain.value(index, seed, 63),
                    driftY: 24 * Grain.value(index, seed, 64)))
                first[target] = min(first[target], lands)
            }
        }
        for index in cells.indices where first[index] < .infinity { cellLands[index] = first[index] }
    }

    private func drawFlights(since: Double, into frame: inout TileFrame, taken: inout [Bool]) {
        for (index, flight) in flights.enumerated() where since >= flight.leaves && since < flight.lands {
            let share = (since - flight.leaves) / (flight.lands - flight.leaves)
            let eased = share * share * (3 - 2 * share)
            // It drops before it travels, so the top of the page clears first.
            let falls = 1 - (1 - share) * (1 - share)
            let target = cells[flight.target]
            let lift = 4 * share * (1 - share)
            let x = flight.fromX + (grid.x(target.column) - flight.fromX) * eased + flight.driftX * lift
            let y = flight.fromY + (grid.y(target.row) - flight.fromY) * falls + flight.driftY * lift
            let column = Int((x / grid.width).rounded(.down))
            let row = Int((y / grid.height).rounded(.down))
            guard column >= 0, row >= 0, column < grid.columns, row < grid.rows else { continue }
            let slot = row * grid.columns + column
            if taken[slot] { continue }
            taken[slot] = true
            let colour = share < 0.55 ? flight.colour : target.colour
            frame.tiles.append(.init(
                x: grid.x(column), y: grid.y(row), colour: colour,
                character: character(for: colour, index, row, 11), isInked: false))
        }
    }

    private func drawChart(
        since: Double, time: Double, erasedUpTo edge: Double?,
        into frame: inout TileFrame, taken: inout [Bool]
    ) {
        for (index, cell) in cells.enumerated() {
            let slot = cell.row * grid.columns + cell.column
            guard cell.row >= 0, cell.row < grid.rows, !taken[slot] else { continue }
            guard isStill || since >= cellLands[index] else { continue }
            let x = grid.x(cell.column)
            if let edge, x < edge + (Grain.value(cell.column, cell.row, 47) - 0.5) * 60 { continue }
            taken[slot] = true
            let y = grid.y(cell.row)
            if let scrub, cell.along > scrub + 0.0001 {
                frame.dots.append(.init(
                    x: x, y: y, size: grid.width * 0.3, opacity: cell.isPaidIn ? 0.26 : 0.42))
                continue
            }
            let beat = idleBeat(cell.column, cell.row, at: time)
            var colour = cell.colour
            var seed = 100 + beat
            // An answer pushed to the end sets the growth alight, from its peak back.
            let flicker = emberBeat(cell.column, cell.row, at: time)
            // Held, the button sets everything alight, what you put in too, from the peak back.
            let spread = min(1, max(0, (cell.along - 1 + 1.35 * hold) / 0.35))
            if hold > 0, Grain.value(cell.column, cell.row, 200 + flicker) < spread {
                colour = TilePalette.emberIndex(light: 0.10 + 0.50 * cell.light + 0.30 * Grain.value(cell.column, cell.row, 500 + flicker))
                seed = 700 + flicker
            } else if plan.fire > 0, !cell.isPaidIn {
                let caught = isStill ? 1 : 1 - pow(1 - min(1, max(0, (since - 1.55) / 1.1)), 3)
                let near = min(1, max(0, (cell.along - (1 - 0.72 * caught * plan.fire)) / 0.55))
                if Grain.value(cell.column, cell.row, 200 + flicker) < near * near * 1.1 {
                    let glint = Grain.value(cell.column, cell.row, 500 + flicker)
                    colour = TilePalette.emberIndex(light: glint > 0.88 ? 0.92 : 0.10 + 0.50 * cell.light + 0.16 * glint)
                    seed = 700 + flicker
                }
            }
            frame.tiles.append(.init(
                x: x, y: y, colour: colour,
                character: character(for: colour, cell.column, cell.row, seed),
                isInked: colour == cell.colour && Grain.value(cell.column, cell.row, 46) > 0.985
                    && palette.tiles[cell.colour].luminance > 0.35))
        }
    }

    // MARK: From the chart to day one

    private func standing(column: Int, row: Int) -> Double {
        let (first, last) = Self.ponyStands
        return first + (last - first) * Grain.value(column, row, 63)
    }

    private func prepareBurst() {
        sparks = []
        guard !isStill, let yours = horses.first(where: { $0.coat == plan.pace.coat }) else { return }
        let left = yours.now.x - 75 * yours.now.scale
        let top = yours.now.ground - 130 * yours.now.scale
        for (index, cell) in cells.enumerated() {
            let x = grid.x(cell.column)
            func chance(_ seed: Int) -> Double { Grain.value(index, cell.row, seed) }
            let away = (x - size.width * 0.52) / size.width
            // Somewhere on the pony's body, for the ones that make it.
            let home = chance(71) < 0.26
                ? (x: left + 150 * yours.now.scale * chance(72), y: top + 75 * yours.now.scale * chance(73)) : nil
            sparks.append(Spark(
                fromX: x, fromY: grid.y(cell.row), colour: cell.colour,
                waits: 0.10 * (1 - cell.along) + 0.05 * chance(74),
                speedX: size.width * (away * 1.1 + 0.7 * (chance(75) - 0.5)),
                speedY: -size.height * (0.30 + 0.78 * chance(76)),
                lasts: home == nil ? 0.55 + 0.75 * chance(77) : 0.95 + 0.25 * chance(77),
                home: home))
        }
    }

    private func drawSparks(since: Double, into frame: inout TileFrame, taken: inout [Bool]) {
        guard !isStill, since < 1.6 else { return }
        let floor = askingGround + 2 * grid.height
        for (index, spark) in sparks.enumerated() {
            let age = max(0, since - spark.waits)
            guard age < spark.lasts else { continue }
            var x = spark.fromX + spark.speedX * age
            var y = spark.fromY + spark.speedY * age + size.height * 0.98 * age * age
            if let home = spark.home {
                let share = min(1, max(0, (age - 0.25) / (spark.lasts - 0.25)))
                let eased = share * share * (3 - 2 * share)
                x += (home.x - x) * eased
                y += (home.y - y) * eased
            }
            guard x >= 0, y >= 0, x < size.width, y < floor else { continue }
            let column = Int(x / grid.width)
            let row = Int(y / grid.height)
            guard column < grid.columns, row < grid.rows else { continue }
            let slot = row * grid.columns + column
            if taken[slot] { continue }
            taken[slot] = true
            // White hot, then cooling to the horse's own colour, then only a dot.
            let cooled = age / spark.lasts
            if spark.home == nil, cooled > 0.72 {
                frame.dots.append(.init(
                    x: grid.x(column), y: grid.y(row), size: grid.width * 0.42, opacity: 0.9 * (1 - cooled) / 0.28 + 0.1, tint: .ember))
                continue
            }
            let isCold = spark.home != nil && cooled > 0.6 + 0.3 * Grain.value(index, 0, 78)
            let colour = isCold
                ? TilePalette.index(coat: plan.pace.coat, light: 0.45, points: 0)
                : TilePalette.emberIndex(light: 0.85 - 0.8 * cooled)
            frame.tiles.append(.init(
                x: grid.x(column), y: grid.y(row), colour: colour,
                character: character(for: colour, index, Int(age * 9), 79), isInked: false))
        }
    }

    /// The horse the pony could become, in small squares, as the chart shows years not reached yet.
    /// It runs in step with the pony, on the same ground.
    private func drawGrown(at time: Double, into frame: inout TileFrame, taken: inout [Bool]) {
        guard let yours = horses.first(where: { $0.coat == plan.pace.coat }) else { return }
        let since = time - burstBegan
        let scale = Self.grown * min(size.width / 393, askingGround / 498)
        let left = size.width / 2 + 3 - HorsePlates.width / 2 * scale
        let top = yours.now.ground - HorsePlates.ground * scale
        let now = pose(yours)
        for row in max(0, Int(top / grid.height))...min(grid.rows - 1, Int(yours.now.ground / grid.height)) {
            for column in 0..<grid.columns where !taken[row * grid.columns + column] {
                // It comes into sight from the pony outwards.
                let away = abs(Double(column) / Double(grid.columns) - 0.5) * 2
                guard isStill || since > 1.55 + 0.75 * away + 0.25 * Grain.value(column, row, 64) else { continue }
                let x = grid.x(column)
                let y = grid.y(row)
                let cover = plates.average(
                    .coverage, pose: now, x: (x - left) / scale, y: (y - top) / scale,
                    width: grid.width / scale, height: grid.height / scale)
                guard cover > 0.36 else { continue }
                taken[row * grid.columns + column] = true
                frame.dots.append(.init(x: x, y: y, size: grid.width * 0.32, opacity: 0.5))
            }
        }
    }

    /// The held button filling with embers, on the page's own columns. `left` is where the button
    /// starts on the page.
    func fuse(share: Double, at time: Double, left: Double, width: Double, height: Double) -> TileFrame {
        var frame = TileFrame()
        frame.cell = grid
        guard grid.columns > 0, share > 0 else { return frame }
        let rows = Int((height / grid.height).rounded(.up))
        let first = Int(left / grid.width)
        let last = min(grid.columns - 1, Int((left + width) / grid.width))
        for column in first...last {
            let along = Double(column - first) / Double(max(1, last - first))
            for row in 0..<rows {
                // A ragged front, and none of it missing once it's full.
                guard along < share * 1.14 - 0.12 * Grain.value(column, row, 65) else { continue }
                let beat = emberBeat(column, row, at: time)
                let isFront = along > share * 1.14 - 0.20
                let light = (isFront ? 0.42 : 0.06) + 0.30 * Grain.value(column, row, 500 + beat)
                let colour = TilePalette.emberIndex(light: light)
                // Plain tiles behind the words, so they stay easy to read.
                let isBehindWords = row >= rows / 2 - 1 && row <= rows / 2 && along > 0.10 && along < 0.90
                frame.tiles.append(.init(
                    x: grid.x(column) - left, y: height / 2 + (Double(row) - Double(rows - 1) / 2) * grid.height,
                    colour: colour, character: isBehindWords ? 32 : character(for: colour, column, row, 700 + beat),
                    isInked: false))
            }
        }
        return frame
    }

    // MARK: Tiles at rest

    /// Nothing made of tiles is ever a picture: about two in three change now and then, each in
    /// its own time, a third as fast as the embers.
    private func idleBeat(_ column: Int, _ row: Int, at time: Double) -> Int {
        guard !isStill, Grain.value(column, row, 45) < 0.65 else { return 0 }
        return Int(time * 1.7 + Grain.value(column, row, 48) * 9)
    }

    private func emberBeat(_ column: Int, _ row: Int, at time: Double) -> Int {
        isStill ? 0 : Int(time * 5 + Grain.value(column, row, 51) * 13)
    }

    // MARK: Sliders

    static let sliderRows = 3

    /// A slider as tiles, on the page's own columns: the horse's coat up to where it is, small
    /// squares for the rest. At its end, embers catch from the handle back, thick by it and thin
    /// far from it, and go on twinkling.
    func slider(share: Double, coat: Coat, heat: Double, at time: Double, height: Double) -> TileFrame {
        var frame = TileFrame()
        frame.cell = grid
        guard grid.columns > 0 else { return frame }
        let handle = Int((share * Double(chart.columns - 1)).rounded())
        for index in 0..<chart.columns where index != handle {
            let along = Double(index) / Double(chart.columns - 1)
            let x = grid.x(chart.firstColumn + index)
            for row in 0..<Self.sliderRows {
                let y = height / 2 + (Double(row) - Double(Self.sliderRows - 1) / 2) * grid.height
                guard index < handle else {
                    frame.dots.append(.init(x: x, y: y, size: grid.width * 0.3, opacity: 0.42))
                    continue
                }
                let calm = idleBeat(index, row, at: time)
                let beat = emberBeat(index, row, at: time)
                // A slow light runs along it towards the handle.
                let sheen = isStill ? 0 : 0.11 * sin(Double(index) * 0.21 - time * 1.9 + Double(row) * 0.35)
                let grain = Grain.value(index, row, 300 + calm)
                var seed = 52 + calm
                // The catch travels back from the handle as the heat rises.
                let reach = 1 - 1.05 * heat
                let near = min(1, max(0, (along - reach) / 0.62))
                var colour = TilePalette.index(coat: coat, light: (coat == .black ? 0.32 : 0.44) + 0.20 * grain + sheen, points: 0)
                if heat > 0.02, Grain.value(index, row, 200 + beat) < near * near * 1.25 {
                    let glint = Grain.value(index, row, 500 + beat)
                    colour = TilePalette.emberIndex(light: glint > 0.84 ? 0.92 : 0.28 + 0.38 * glint)
                    seed = 700 + beat
                }
                frame.tiles.append(.init(
                    x: x, y: y, colour: colour,
                    character: character(for: colour, index, row, seed), isInked: false))
            }
        }
        return frame
    }

    // MARK: Ground going by

    /// A post for every year, counted off behind the horse: up to the years chosen, then again.
    private func drawPosts(into frame: inout TileFrame, taken: inout [Bool]) {
        let spacing = 34
        let run = isStill ? 8 : Int(distance * 0.42 / grid.width)
        let boardRow = Int((askingGround * 0.25 / grid.height).rounded())
        let groundRow = Int((askingGround / grid.height).rounded())
        let first = run / spacing
        for post in first...(first + grid.columns / spacing + 1) {
            let column = post * spacing - run + 8
            let year = post % plan.years + 1
            let text = Array(" \(year) ".utf8)
            for (offset, character) in text.enumerated() {
                let at = column - text.count / 2 + offset
                guard at >= 0, at < grid.columns, !taken[boardRow * grid.columns + at] else { continue }
                taken[boardRow * grid.columns + at] = true
                let colour = TilePalette.index(coat: .grey, light: 0.12, points: 0)
                frame.tiles.append(.init(x: grid.x(at), y: grid.y(boardRow), colour: colour, character: character, isInked: false))
            }
            guard column >= 0, column < grid.columns, boardRow < groundRow else { continue }
            for row in (boardRow + 1)..<groundRow where !taken[row * grid.columns + column] {
                taken[row * grid.columns + column] = true
                frame.dots.append(.init(x: grid.x(column), y: grid.y(row), size: grid.width * 0.3, opacity: 0.4))
            }
        }
    }

    private func drawDashes(into frame: inout TileFrame, taken: [Bool]) {
        let groundRow = Int((ground / grid.height).rounded())
        let run = distance / grid.width
        let firstRow = Int((size.height * 0.122 / grid.height).rounded(.up))
        // The chart keeps the air clear for the number above it.
        let still = min(1, speed)
        for row in firstRow..<min(grid.rows, groundRow + (page == .welcome ? 9 : page == .chart ? 1 : page == .dayOne ? 4 : 5)) {
            let isGround = row >= groundRow
            for column in 0..<grid.columns where !taken[row * grid.columns + column] {
                let along = Int((Double(column) + run * (isGround ? 1 : 0.35)).rounded(.down))
                let clump = 0.5 + 0.5 * sin(Double(along) * 0.061 + Double(row) * 0.37)
                    * sin(Double(along) * 0.027 - Double(row) * 0.21 + 2)
                let chance = isGround
                    ? 0.30 * max(0, clump - 0.3) * (1 - Double(row - groundRow) / 9) * still
                    : 0.42 * max(0, clump - (page == .years ? 0.62 : 0.74)) * still * still
                if Grain.value(along, row, 31) < chance {
                    frame.dashes.append(.init(x: grid.x(column), y: grid.y(row)))
                }
            }
        }
    }
}

/// The same chance for the same cell every time, so nothing flickers on its own.
enum Grain {
    static func value(_ first: Int, _ second: Int, _ seed: Int) -> Double {
        var mixed = UInt32(truncatingIfNeeded: first) &* 374_761_393
        mixed = mixed &+ UInt32(truncatingIfNeeded: second) &* 668_265_263
        mixed = mixed &+ UInt32(truncatingIfNeeded: seed) &* 1_442_695_041
        mixed = (mixed ^ (mixed >> 13)) &* 1_274_126_177
        mixed = (mixed ^ (mixed >> 15)) &* 1_911_520_717
        mixed ^= mixed >> 16
        return Double(mixed) / 4_294_967_296
    }
}
