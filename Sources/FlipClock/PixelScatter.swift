import CoreGraphics
import Foundation

/// One indexed strip, independent of screen resolution. No per-particle
/// layers, frame callbacks, or full-size snapshots are needed during playback.
enum PixelScatter {
    static let frameCount = 41
    private static let side = PixelArtwork.side
    private static let block = 4
    private static let width = side * frameCount

    private struct Fragment {
        let x, y: Int
        let color: UInt8
    }

    private static func fragments(_ pixels: [UInt8]) -> [Fragment] {
        var pieces: [Fragment] = []
        for y in stride(from: 0, to: side, by: block) {
            for x in stride(from: 0, to: side, by: block) {
                var ink: UInt8 = 0
                for row in 0..<block {
                    let start = (y + row) * side + x
                    for col in 0..<block { ink = max(ink, pixels[start + col]) }
                }
                if ink != 0 { pieces.append(Fragment(x: x, y: y, color: ink)) }
            }
        }
        return pieces
    }

    static func atlas(from old: CGImage, to new: CGImage) -> CGImage? {
        func bytes(_ image: CGImage) -> [UInt8]? {
            guard image.width == side, image.height == side, image.bytesPerRow == side,
                  image.colorSpace?.model == .indexed, let data = image.dataProvider?.data,
                  CFDataGetLength(data) == side * side else { return nil }
            return Array(data as Data)
        }
        guard let source = bytes(old), let destination = bytes(new),
              let space = old.colorSpace else { return nil }
        let from = fragments(source), to = fragments(destination)
        guard !from.isEmpty, !to.isEmpty else { return nil }
        let count = max(from.count, to.count)
        var strip = [UInt8](repeating: 0, count: width * side)
        // Every display uses the same paths. Unequal glyphs split or share
        // particles so each lit block lands exactly on a destination block.
        var seed: UInt32 = 0x61C5_743B
        func sample() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed >> 8) / 16_777_216
        }
        for i in 0..<count {
            let a = from[i * from.count / count]
            let b = to[i * to.count / count]
            let delay = sample() * 0.19
            let size = sample() < 0.32 ? 1 : 2
            // Each block follows a different curve through a common scatter
            // phase. Keep its path inside the tile, including near the edges.
            func scatter(_ first: Int, _ last: Int) -> Double {
                let midpoint = Double(first + last) / 2
                let limit = Double(side - block)
                let target = midpoint + (sample() - 0.5) * 72
                return (target < 0 ? -target : min(target, 2 * limit - target)) - midpoint
            }
            let dx = scatter(a.x, b.x), dy = scatter(a.y, b.y)
            for frame in 0..<frameCount {
                let t = min(1, max(0, Double(frame) / Double(frameCount - 1) * 1.19 - delay))
                let blend = t * t * (3 - 2 * t)
                let burst = 4 * blend * (1 - blend)
                func axis(_ first: Int, _ last: Int, _ offset: Double) -> Int {
                    let pos = Double(first) + Double(last - first) * blend + offset * burst
                    return min(side - block, max(0, Int(pos.rounded())))
                }
                let x = axis(a.x, b.x, dx), y = axis(a.y, b.y, dy)
                let point = y * width + frame * side + x
                let piece = t < 0.5 ? a : b
                if burst < 0.20 {
                    // Keep the original edges, shadows and small label strokes
                    // intact while they detach and when they settle.
                    let pixels = t < 0.5 ? source : destination
                    for row in 0..<block {
                        let offset = (piece.y + row) * side + piece.x
                        for col in 0..<block where pixels[offset + col] != 0 {
                            strip[point + row * width + col] = pixels[offset + col]
                        }
                    }
                } else {
                    let extent = burst < 0.58 ? 3 : size
                    let origin = point + (extent < 3 ? width + 1 : 0)
                    for row in 0..<extent {
                        for col in 0..<extent { strip[origin + row * width + col] = piece.color }
                    }
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(strip) as CFData) else { return nil }
        return CGImage(width: width, height: side, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: width, space: space, bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
