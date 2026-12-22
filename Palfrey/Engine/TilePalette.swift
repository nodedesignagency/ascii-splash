import Foundation

struct RGB: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        RGB(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }

    var luminance: Double { red * 0.3 + green * 0.59 + blue * 0.11 }
}

enum Coat: Int, CaseIterable, Sendable {
    /// Brown, with black legs, mane and tail. The growth, once it's a chart.
    case bay
    /// The paler horse further off. The money you put in.
    case grey
}

/// Every colour a tile can be, worked out once: a coat's light in steps, by how much of the tile
/// is a black point, then the few odd tiles. A tile carries an index, so the page draws all
/// tiles of one colour in one go.
struct TilePalette: Sendable {
    static let lightSteps = 24
    static let pointSteps = 5
    static let oddCount = 4

    let tiles: [RGB]
    let characters: [RGB]
    /// Which characters suit each colour: dense on dark, open on pale.
    let sets: [[UInt8]]

    static let ink = RGB(0x14100E)

    init() {
        let white = RGB(0xFFFFFF)
        var tiles: [RGB] = []
        for coat in Coat.allCases {
            for point in 0..<Self.pointSteps {
                for step in 0..<Self.lightSteps {
                    let light = Double(step) / Double(Self.lightSteps - 1)
                    let body = Self.ramp(coat == .bay ? Self.bay : Self.grey, light)
                    let points = Self.ramp(coat == .bay ? Self.bayPoints : Self.greyPoints, light)
                    tiles.append(body.mixed(with: points, Double(point) / Double(Self.pointSteps - 1)))
                }
            }
        }
        for coat in Coat.allCases {
            for odd in Self.odd {
                tiles.append(odd.mixed(with: white, coat == .bay ? 0.05 : 0.35))
            }
        }
        self.tiles = tiles
        characters = tiles.map { tile in
            let light = tile.luminance
            if light > 0.76 { return tile.mixed(with: RGB(0x504844), 0.26) }
            return tile.mixed(with: white, light > 0.5 ? 0.62 : 0.74)
        }
        sets = tiles.map { tile in
            let light = tile.luminance
            let set = light > 0.76 ? "##%#" : light > 0.56 ? "%$8X#" : light > 0.36 ? "$X%8t" : light > 0.2 ? "t;:$%" : "@8%;"
            return Array(set.utf8)
        }
    }

    static func index(coat: Coat, light: Double, points: Double) -> Int {
        let step = Int((min(1, max(0, light)) * Double(lightSteps - 1)).rounded())
        let point = Int((min(1, max(0, points)) * Double(pointSteps - 1)).rounded())
        return (coat.rawValue * pointSteps + point) * lightSteps + step
    }

    static func oddIndex(coat: Coat, _ which: Int) -> Int {
        Coat.allCases.count * pointSteps * lightSteps + coat.rawValue * oddCount + which
    }

    private static let odd = [RGB(0x8482B6), RGB(0x2F7D70), RGB(0xC25562), RGB(0xD0793A)]

    private typealias Stop = (at: Double, colour: RGB)
    private static let bay: [Stop] = [
        (0, RGB(0x1B120C)), (0.2, RGB(0x3F2918)), (0.4, RGB(0x6F4E35)), (0.58, RGB(0x94775F)),
        (0.74, RGB(0xB3A598)), (0.88, RGB(0xD3CCC6)), (1, RGB(0xE6E3E0)),
    ]
    private static let bayPoints: [Stop] = [
        (0, RGB(0x0B0B0C)), (0.35, RGB(0x26262A)), (0.65, RGB(0x57575D)), (0.9, RGB(0x93939A)), (1, RGB(0xB9B9BF)),
    ]
    private static let grey: [Stop] = [
        (0, RGB(0x4C5059)), (0.25, RGB(0x7B8089)), (0.5, RGB(0xA3A7AD)), (0.75, RGB(0xC9CBCE)), (1, RGB(0xE6E7E8)),
    ]
    private static let greyPoints: [Stop] = [
        (0, RGB(0x3A3D45)), (0.5, RGB(0x777B84)), (1, RGB(0xB4B7BC)),
    ]

    private static func ramp(_ stops: [Stop], _ value: Double) -> RGB {
        for index in 1..<stops.count where value <= stops[index].at {
            let low = stops[index - 1]
            let high = stops[index]
            return low.colour.mixed(with: high.colour, (value - low.at) / (high.at - low.at))
        }
        return stops[stops.count - 1].colour
    }
}
