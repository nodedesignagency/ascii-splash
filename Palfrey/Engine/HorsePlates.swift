import Foundation

/// The gallop, cut from Muybridge's plate of Annie G.: 15 poses of one stride, each as coverage,
/// light on the coat, and a bay's black points (`tools/horse`).
struct HorsePlates: Sendable {
    enum Channel: Int { case coverage, light, points }

    /// Source units across and down, and the row of units the hooves land on.
    static let width = 300.0
    static let ground = 152.5
    /// Source units per stored sample.
    static let sampleSize = 2.0

    let columns: Int
    let rows: Int
    let poses: Int
    private let channels: Int
    private let samples: [UInt8]

    init?(data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count > 8 else { return nil }
        func word(_ index: Int) -> Int { Int(bytes[index * 2]) | Int(bytes[index * 2 + 1]) << 8 }
        columns = word(0)
        rows = word(1)
        poses = word(2)
        channels = word(3)
        guard poses > 0, channels >= 3, bytes.count == 8 + columns * rows * poses * channels else { return nil }
        samples = Array(bytes[8...])
    }

    /// The average over one tile, centred on `x`, `y` (source units), 0 to 1.
    func average(_ channel: Channel, pose: Int, x: Double, y: Double, width: Double, height: Double) -> Double {
        let start = (pose * channels + channel.rawValue) * rows * columns
        let centreX = x / Self.sampleSize - 0.5
        let centreY = y / Self.sampleSize - 0.5
        let spanX = width / Self.sampleSize
        let spanY = height / Self.sampleSize
        return samples.withUnsafeBufferPointer { buffer in
            var total = 0.0
            for across in 0..<3 {
                let sampleX = centreX + (Double(across) - 1) * 0.33 * spanX
                for down in 0..<4 {
                    let sampleY = centreY + (Double(down) - 1.5) * 0.24 * spanY
                    total += bilinear(buffer, start: start, x: sampleX, y: sampleY)
                }
            }
            return total / 12 / 255
        }
    }

    private func bilinear(_ buffer: UnsafeBufferPointer<UInt8>, start: Int, x: Double, y: Double) -> Double {
        let left = Int(x.rounded(.down))
        let top = Int(y.rounded(.down))
        guard left >= -1, top >= -1, left < columns, top < rows else { return 0 }
        let mixX = x - Double(left)
        let mixY = y - Double(top)
        func value(_ column: Int, _ row: Int) -> Double {
            guard column >= 0, row >= 0, column < columns, row < rows else { return 0 }
            return Double(buffer[start + row * columns + column])
        }
        let upper = value(left, top) * (1 - mixX) + value(left + 1, top) * mixX
        let lower = value(left, top + 1) * (1 - mixX) + value(left + 1, top + 1) * mixX
        return upper * (1 - mixY) + lower * mixY
    }
}
