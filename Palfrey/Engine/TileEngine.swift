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
        var coat: Coat
    }

    /// A small square: a horse's shadow, the echo of where it just was, a year not reached yet.
    struct Dot: Sendable {
        var x: Double
        var y: Double
        var size: Double
        var opacity: Double
        var isTeal: Bool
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
    var left: Double

    static let zero = TileGrid(width: 1, height: 1, columns: 0, rows: 0, left: 0)

    /// Sixty tiles across any iPhone, so the horse is the same drawing on all of them.
    static func fitting(width: Double, height: Double) -> TileGrid {
        guard width > 0, height > 0 else { return .zero }
        let cell = width / 60
        let tall = cell * 1.48
        return TileGrid(width: cell, height: tall, columns: 60, rows: Int((height / tall).rounded(.up)), left: 0)
    }

    func x(_ column: Int) -> Double { left + (Double(column) + 0.5) * width }
    func y(_ row: Int) -> Double { (Double(row) + 0.5) * height }
}

/// The whole animation as a function of time, with nothing of SwiftUI in it, so
/// `tools/engine/run.sh` runs the very same code on any machine.
///
/// Everything snaps to the grid: horses, dust and flying tiles only ever fill cells.
final class TileEngine {
    enum Scene: Equatable { case running, chart }

    struct Chart {
        var firstColumn: Int
        var columns: Int
        var baseRow: Int
        var tallest: Int
    }

    private struct Cell {
        var column: Int
        var row: Int
        var coat: Coat
        /// 0 at the first column, 1 at the last.
        var along: Double
        var colour: Int
    }

    /// A tile of a horse on its way to its place in the chart.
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

    private struct Horse {
        var coat: Coat
        var scale: Double
        var groundRow: Int
        var left: Double
        var phase: Double
    }

    let compounding: Compounding
    let isStill: Bool
    private let plates: HorsePlates
    private let palette = TilePalette()

    private(set) var scene = Scene.running
    private(set) var grid = TileGrid.zero
    private(set) var chart = Chart(firstColumn: 3, columns: 54, baseRow: 40, tallest: 22)

    private var size = (width: 0.0, height: 0.0)
    private var sceneBegan = 0.0
    private var hasRun = false
    private var lastTime = 0.0
    private var stride = 0.0
    private var distance = 0.0
    private var speed = 1.0

    private var cells: [Cell] = []
    private var cellLands: [Double] = []
    private var flights: [Flight] = []
    private var columnLeaves: [[Double]] = []

    private var finger: (x: Double, y: Double)?
    private var give = 0.0
    /// The share of the chart under the finger, or nil for all of it.
    var scrub: Double?

    static let strideTime = 0.74
    static let entrance = 1.35
    /// When the first and the last column are standing, after the tap: what you put in lands
    /// first, from the grey horse, then what it grew stacks up on it, from the bay.
    static func landings(of coat: Coat) -> (first: Double, last: Double) {
        coat == .grey ? (0.42, 1.12) : (0.80, 1.95)
    }

    init(plates: HorsePlates, compounding: Compounding = Compounding(), isStill: Bool = false) {
        self.plates = plates
        self.compounding = compounding
        self.isStill = isStill
    }

    // MARK: What the screen tells it

    func layOut(width: Double, height: Double) {
        guard size.width != width || size.height != height, width > 0, height > 0 else { return }
        size = (width, height)
        grid = .fitting(width: width, height: height)
        let base = Int((height * Self.nearGround / grid.height).rounded())
        chart = Chart(firstColumn: 3, columns: 54, baseRow: base - 1, tallest: max(8, Int(height * 0.262 / grid.height)))
        cells = makeCells()
        cellLands = cells.map { landing($0) }
        // A new size part way through: the chart is simply there.
        flights = []
        columnLeaves = []
    }

    func showChart(at time: Double) {
        guard scene == .running else { return }
        prepareFlights(at: time)
        scene = .chart
        sceneBegan = time
        finger = nil
        scrub = nil
    }

    func runAgain(at time: Double) {
        guard scene == .chart else { return }
        scene = .running
        sceneBegan = time
        hasRun = true
        flights = []
        columnLeaves = []
        scrub = nil
    }

    func touch(x: Double, y: Double) { finger = (x, y) }
    func letGo() {
        fingerLast = finger ?? fingerLast
        finger = nil
    }

    private var fingerLast = (x: 0.0, y: 0.0)

    /// How much of the chart is standing, 0 to 1, for the number that counts with it.
    func progress(at time: Double) -> Double {
        // Leaving, the number holds what it said while it fades.
        guard scene == .chart, !isStill else { return 1 }
        let (first, last) = Self.landings(of: .bay)
        return min(1, max(0, (time - sceneBegan - first) / (last - first)))
    }

    func isSettled(at time: Double) -> Bool { progress(at: time) >= 1 }

    // MARK: The picture

    func frame(at time: Double) -> TileFrame {
        var frame = TileFrame()
        frame.cell = grid
        guard grid.columns > 0 else { return frame }
        advance(to: time)

        var taken = [Bool](repeating: false, count: grid.columns * grid.rows)
        let since = time - sceneBegan

        if scene == .chart {
            drawFlights(since: since, into: &frame, taken: &taken)
            drawChart(since: since, time: time, erasedUpTo: nil, into: &frame, taken: &taken)
            let last = columnLeaves.first?.max() ?? 0
            if !isStill, since < max(last, columnLeaves.last?.max() ?? 0) {
                drawHorses(since: since, into: &frame, taken: &taken)
            }
        } else {
            drawHorses(since: since, into: &frame, taken: &taken)
            if hasRun, !isStill, since < Self.entrance {
                // The horse comes back over the chart, and the chart goes as its nose passes.
                let nose = entranceOffset(since: since, delay: 0) + size.width * 0.96
                drawChart(since: 99, time: time, erasedUpTo: nose, into: &frame, taken: &taken)
            }
        }
        drawDashes(into: &frame, taken: taken)
        return frame
    }

    private func advance(to time: Double) {
        let step = min(0.05, max(0, time - lastTime))
        lastTime = time
        guard !isStill else { return }
        stride += step / Self.strideTime
        let wanted = scene == .running ? 1.0 : 0.0
        speed += (wanted - speed) * (1 - exp(-step / (scene == .running ? 0.2 : 0.5)))
        if speed < 0.02, wanted == 0 { speed = 0 }
        distance += step * speed * size.width * 1.09
        let held = finger == nil ? 0.0 : 1.0
        give += (held - give) * (1 - exp(-step / (finger == nil ? 0.16 : 0.07)))
    }

    // MARK: Horses

    private static let nearGround = 0.556
    private static let farGround = 0.296

    private var horses: [Horse] {
        let fit = min(size.width / 393, size.height / 852 * 1.02)
        let near = 1.42 * fit
        let far = 0.80 * fit
        return [
            Horse(coat: .bay, scale: near, groundRow: Int((size.height * Self.nearGround / grid.height).rounded()),
                  left: (size.width - HorsePlates.width * near) / 2 + 3, phase: 0),
            Horse(coat: .grey, scale: far, groundRow: Int((size.height * Self.farGround / grid.height).rounded()),
                  left: size.width * 0.066 + sin(stride * Self.strideTime * 2 * .pi / 4.44) * 10, phase: 0.44),
        ]
    }

    private func entranceOffset(since: Double, delay: Double) -> Double {
        guard !isStill, scene == .running else { return 0 }
        let share = min(1, max(0, (since - delay) / Self.entrance))
        // Fast in, then holding its place: a long ease-out.
        return -size.width * 1.08 * pow(1 - share, 3)
    }

    private func pose(_ horse: Horse, back: Int = 0) -> Int {
        guard !isStill else { return back == 0 ? 9 : 7 }
        let count = plates.poses
        let now = Int(((stride + horse.phase) * Double(count)).rounded(.down))
        return ((now - back) % count + count) % count
    }

    private func drawHorses(since: Double, into frame: inout TileFrame, taken: inout [Bool]) {
        for (order, horse) in horses.enumerated() {
            let offset = entranceOffset(since: since, delay: order == 0 ? 0 : 0.22)
            draw(horse, order: order, offset: offset, since: since, into: &frame, taken: &taken)
        }
    }

    private func draw(
        _ horse: Horse, order: Int, offset: Double, since: Double,
        into frame: inout TileFrame, taken: inout [Bool]
    ) {
        let left = horse.left + offset
        let top = Double(horse.groundRow) * grid.height - HorsePlates.ground * horse.scale
        let wide = grid.width / horse.scale
        let tall = grid.height / horse.scale
        let now = pose(horse)
        let before = pose(horse, back: 2)
        let isLeaving = scene == .chart && columnLeaves.count > order
        let firstRow = max(0, Int(top / grid.height) - 1)
        let lastRow = min(grid.rows - 1, horse.groundRow + 4)
        guard firstRow <= lastRow else { return }

        for row in firstRow...lastRow {
            for column in 0..<grid.columns {
                let slot = row * grid.columns + column
                if taken[slot] { continue }
                if isLeaving, since >= columnLeaves[order][column] { continue }
                let x = grid.x(column)
                let y = grid.y(row)
                guard let (fromX, fromY) = partedByFinger(x, y) else { continue }
                let unitX = (fromX - left) / horse.scale
                let unitY = (fromY - top) / horse.scale

                let cover = plates.average(.coverage, pose: now, x: unitX, y: unitY, width: wide, height: tall)
                let black = cover > 0.02 ? plates.average(.points, pose: now, x: unitX, y: unitY, width: wide, height: tall) / cover : 0
                if cover > (black > 0.5 ? 0.27 : 0.42) {
                    let light = plates.average(.light, pose: now, x: unitX, y: unitY, width: wide, height: tall) / cover
                    frame.tiles.append(tile(column, row, x, y, coat: horse.coat, light: light, black: black, pose: now))
                    taken[slot] = true
                    continue
                }
                if cover > 0.1 {
                    // Loose characters where a tile is only partly horse; fewer along the back.
                    let chance = Grain.value(column, row, 20 + now)
                    if chance < (y < top + 75 * horse.scale ? 0.2 : 0.42) {
                        let character = chance < 0.05 ? "o" : chance < 0.32 ? "'" : "."
                        frame.marks.append(.init(x: x, y: y, character: character.utf8.first!, coat: horse.coat))
                        taken[slot] = true
                        continue
                    }
                }
                if cover < 0.05 {
                    let echo = plates.average(
                        .coverage, pose: before, x: unitX + 4.2 * wide, y: unitY, width: wide, height: tall)
                    if echo > 0.45 {
                        let teal = Grain.value(column, row, 7) < 0.3
                        let strength = teal ? (order == 0 ? 0.6 : 0.35) : (order == 0 ? 0.34 : 0.2)
                        frame.dots.append(.init(x: x, y: y, size: grid.width * 0.3, opacity: strength, isTeal: teal))
                        taken[slot] = true
                        continue
                    }
                }
                let below = row - horse.groundRow
                if below >= 1, below <= (order == 0 ? 4 : 2) {
                    let spread = [0, 0.40, 0.46, 0.38, 0.22][below] * HorsePlates.width * horse.scale * 0.92
                    let centre = left + HorsePlates.width / 2 * horse.scale - Double(below) * 3
                    let away = abs(x - centre) / spread
                    let chance = 1.15 * (1 - away * away * away) - 0.12 * Double(below)
                    if away < 1, Grain.value(column, row, 13 + now / 2) < chance {
                        frame.dots.append(.init(
                            x: x, y: y, size: grid.width * (0.36 - 0.035 * Double(below)),
                            opacity: (order == 0 ? 0.6 : 0.3) - 0.09 * Double(below), isTeal: false))
                        taken[slot] = true
                    }
                }
            }
        }
    }

    private func tile(
        _ column: Int, _ row: Int, _ x: Double, _ y: Double,
        coat: Coat, light: Double, black: Double, pose: Int
    ) -> TileFrame.Tile {
        var tone = (light - 0.10) * 1.5 + (Grain.value(column, row, pose) - 0.5) * 0.16
        tone = pow(min(1, max(0, tone)), 0.82)
        let odd = Grain.value(column * 7 + 1, row * 3 + 2, 3 + pose / 4)
        var colour = TilePalette.index(coat: coat, light: tone, points: black)
        if odd < 0.013 {
            let which = Int(Grain.value(row + 5, column + 9, 77 + pose / 4) * Double(TilePalette.oddCount))
            colour = TilePalette.oddIndex(coat: coat, which)
        }
        return TileFrame.Tile(
            x: x, y: y, colour: colour, character: character(for: colour, column, row, 11 + pose),
            isInked: odd > 0.97 && palette.tiles[colour].luminance > 0.35)
    }

    private func character(for colour: Int, _ column: Int, _ row: Int, _ seed: Int) -> UInt8 {
        let set = palette.sets[colour]
        return set[Int(Grain.value(column, row, seed) * Double(set.count))]
    }

    /// The herd makes room for a finger: cells near it show what was nearer to it, and the ones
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

    // MARK: From horses to chart

    private func landing(_ cell: Cell) -> Double {
        let (first, last) = Self.landings(of: cell.coat)
        return first + cell.along * (last - first)
    }

    private func makeCells() -> [Cell] {
        var cells: [Cell] = []
        let years = Double(compounding.years)
        let most = compounding.balance(afterYears: years)
        for index in 0..<chart.columns {
            let along = Double(index) / Double(chart.columns - 1)
            let year = max(years * along, 0.4)
            let tall = max(1, Int((compounding.balance(afterYears: year) / most * Double(chart.tallest)).rounded()))
            let paid = min(tall, max(1, Int((compounding.paidIn(afterYears: year) / most * Double(chart.tallest)).rounded())))
            let column = chart.firstColumn + index
            for step in 0..<tall {
                let row = chart.baseRow - step
                let isPaid = step < paid
                let depth = isPaid ? Double(paid - 1 - step) : Double(tall - 1 - step)
                let grain = Grain.value(column, row, 41) - 0.5
                // Lit along its top edge, as the horses are along their backs.
                let light = max(0.12, 0.90 - depth * (isPaid ? 0.055 : 0.085)) + grain * 0.30
                let coat: Coat = isPaid ? .grey : .bay
                var colour = TilePalette.index(coat: coat, light: light, points: 0)
                if Grain.value(column, row, 43) < 0.012 {
                    colour = TilePalette.oddIndex(coat: coat, Int(Grain.value(row, column, 44) * Double(TilePalette.oddCount)))
                }
                cells.append(Cell(column: column, row: row, coat: coat, along: along, colour: colour))
            }
        }
        return cells
    }

    /// Pairs every tile of a horse with a place in the chart, left to right: the grey becomes
    /// what you put in, the bay what it grew. The tail goes first and the head lands last.
    private func prepareFlights(at time: Double) {
        flights = []
        columnLeaves = [[Double]](repeating: [Double](repeating: 0, count: grid.columns), count: 2)
        cellLands = cells.map { landing($0) }
        guard !isStill, grid.columns > 0 else { return }

        for (order, horse) in horses.enumerated() {
            var frame = TileFrame()
            var taken = [Bool](repeating: false, count: grid.columns * grid.rows)
            let offset = entranceOffset(since: time - sceneBegan, delay: order == 0 ? 0 : 0.22)
            draw(horse, order: order, offset: offset, since: 0, into: &frame, taken: &taken)
            let tiles = frame.tiles.sorted { ($0.x, $0.y) < ($1.x, $1.y) }
            let places = cells.indices.filter { cells[$0].coat == horse.coat }
            guard !tiles.isEmpty, !places.isEmpty else { continue }

            var leaves = [Double](repeating: .infinity, count: grid.columns)
            let count = max(tiles.count, places.count)
            for index in 0..<count {
                let source = tiles[index * tiles.count / count]
                let target = places[index * places.count / count]
                let chance = Grain.value(index, order, 61)
                let lands = landing(cells[target]) + (chance - 0.5) * 0.10
                let left = max(0, lands - (horse.coat == .grey ? 0.40 : 0.50) - 0.2 * Grain.value(index, order, 62))
                flights.append(Flight(
                    fromX: source.x, fromY: source.y, colour: source.colour, target: target,
                    leaves: left, lands: lands,
                    // Forward on the wind, and never up into the number.
                    driftX: 20 + 60 * Grain.value(index, order, 63),
                    driftY: horse.coat == .grey ? 30 * Grain.value(index, order, 64) : -8 - 46 * Grain.value(index, order, 64)))
                let column = min(grid.columns - 1, max(0, Int((source.x - grid.left) / grid.width)))
                leaves[column] = min(leaves[column], left)
            }
            // Columns with only shadow or echo go with their neighbour on the left.
            var last = 0.0
            for column in leaves.indices {
                if leaves[column] == .infinity { leaves[column] = last } else { last = leaves[column] }
            }
            columnLeaves[order] = leaves
        }
        var first = [Double](repeating: .infinity, count: cells.count)
        for flight in flights { first[flight.target] = min(first[flight.target], flight.lands) }
        for index in cells.indices where first[index] < .infinity { cellLands[index] = first[index] }
    }

    private func drawFlights(since: Double, into frame: inout TileFrame, taken: inout [Bool]) {
        for (index, flight) in flights.enumerated() where since >= flight.leaves && since < flight.lands {
            let share = (since - flight.leaves) / (flight.lands - flight.leaves)
            let eased = share * share * (3 - 2 * share)
            let target = cells[flight.target]
            let lift = 4 * share * (1 - share)
            let x = flight.fromX + (grid.x(target.column) - flight.fromX) * eased + flight.driftX * lift
            let y = flight.fromY + (grid.y(target.row) - flight.fromY) * eased + flight.driftY * lift
            let column = Int(((x - grid.left) / grid.width).rounded(.down))
            let row = Int((y / grid.height).rounded(.down))
            guard column >= 0, row >= 0, column < grid.columns, row < grid.rows else { continue }
            let slot = row * grid.columns + column
            if taken[slot] { continue }
            taken[slot] = true
            let colour = share < 0.6 ? flight.colour : target.colour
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
                    x: x, y: y, size: grid.width * 0.3, opacity: cell.coat == .bay ? 0.42 : 0.26, isTeal: false))
                continue
            }
            // A character changes now and then, so the chart isn't a picture.
            let beat = isStill ? 0 : Int(time * 0.55 + Grain.value(cell.column, cell.row, 45) * 9)
            frame.tiles.append(.init(
                x: x, y: y, colour: cell.colour,
                character: character(for: cell.colour, cell.column, cell.row, 100 + beat),
                isInked: Grain.value(cell.column, cell.row, 46) > 0.985 && palette.tiles[cell.colour].luminance > 0.35))
        }
    }

    // MARK: Ground going by

    private func drawDashes(into frame: inout TileFrame, taken: [Bool]) {
        let ground = Int((size.height * Self.nearGround / grid.height).rounded())
        let run = distance / grid.width
        let firstRow = Int((size.height * 0.122 / grid.height).rounded(.up))
        // The chart keeps the ground under it, and clears the air for the number above.
        let air = scene == .running ? speed : speed * speed
        for row in firstRow..<min(grid.rows, ground + 9) {
            let isGround = row >= ground
            for column in 0..<grid.columns where !taken[row * grid.columns + column] {
                let along = Int((Double(column) + run * (isGround ? 1 : 0.35)).rounded(.down))
                let clump = 0.5 + 0.5 * sin(Double(along) * 0.061 + Double(row) * 0.37)
                    * sin(Double(along) * 0.027 - Double(row) * 0.21 + 2)
                let chance = isGround
                    ? 0.30 * max(0, clump - 0.3) * (1 - Double(row - ground) / 9) * (scene == .running ? 1 : speed)
                    : 0.42 * max(0, clump - 0.72) * air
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
