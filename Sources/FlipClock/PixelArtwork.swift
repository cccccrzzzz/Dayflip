import CoreGraphics
import Foundation

/// The still face and its moving fragments share an indexed, top-down raster.
enum PixelArtwork {
    static let side = 96

    // One 10 × 15 glyph per column, in order from zero to nine.
    private static let numbers = """
        ..######.. ....###... ..######.. ..######.. .....####. ########## ...######. ########## ..######.. ..######..
        .########. ...####... .########. .########. ....#####. ########## ..#######. ########## .########. .########.
        ########## ..#####... ########## ########## ...######. ########## .########. ########## ########## ##########
        ###....### .######... ###....### ###....### ..#######. ###....... ####...... .......### ###....### ###....###
        ###....### .##.###... ###....### .......### .####.###. ###....... ###....... .......### ###....### ###....###
        ###....### ....###... .......### .......### ####..###. ###....... ###....... ......#### ###....### ###....###
        ###....### ....###... ..######## ...######. ###...###. ########.. ########.. .....####. .########. ##########
        ###....### ....###... .########. ...#####.. ###...###. #########. #########. ....####.. ..######.. .#########
        ###....### ....###... ########.. ...######. ########## ########## ########## ...####... .########. ..########
        ###....### ....###... ###....... .......### ########## .......### ###....### ...###.... ###....### .......###
        ###....### ....###... ###....... .......### ########## .......### ###....### ...###.... ###....### .......###
        ###....### ....###... ###....... ###....### ......###. ###....### ###....### ...###.... ###....### ......####
        ########## .########. ########## ########## ......###. ########## ########## ...###.... ########## .########.
        .########. .########. ########## .########. ......###. .########. .########. ...###.... .########. .#######..
        ..######.. .########. ########## ..######.. ......###. ..######.. ..######.. ...###.... ..######.. .######...
        """.split(separator: "\n").map { Array($0.utf8) }

    // Five bits per row, with the leftmost stroke in the high bit.
    private static let letters: [Character: [UInt8]] = [
        "A": [14, 17, 17, 31, 17, 17, 17],
        "D": [30, 17, 17, 17, 17, 17, 30],
        "H": [17, 17, 17, 31, 17, 17, 17],
        "M": [17, 27, 21, 21, 17, 17, 17],
        "N": [17, 25, 25, 21, 19, 19, 17],
        "O": [14, 17, 17, 17, 17, 17, 14],
        "P": [30, 17, 17, 30, 16, 16, 16],
        "T": [31, 4, 4, 4, 4, 4, 4],
        "Y": [17, 17, 10, 4, 4, 4, 4]
    ]

    private static let palette: CGColorSpace = {
        let colors: [UInt8] = [
            0x00, 0x00, 0x00, // 0  background
            0x23, 0x33, 0x79, // 1  shadow
            0x05, 0x97, 0x99, // 2  extrusion
            0x50, 0xDE, 0xC7, // 3  lower edge and caption
            0xA3, 0xFF, 0xDF, // 4  face
            0xDF, 0xFF, 0xF0  // 5  highlight
        ]
        return CGColorSpace(indexedBaseSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                            last: colors.count / 3 - 1, colorTable: colors)!
    }()

    static func pixels(text: String, period: String?, caption: String?) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: side * side)
        let digits = text.compactMap(\.wholeNumberValue).filter { (0...9).contains($0) }.prefix(2)
        let left = digits.count == 1 ? 28 : 4
        let ink = UInt8(ascii: "#")
        for (index, digit) in digits.enumerated() {
            for row in numbers.indices {
                for column in 0..<10 {
                    let source = digit * 11 + column
                    guard numbers[row][source] == ink else { continue }
                    let x = left + index * 48 + column * 4
                    let y = 16 + row * 4
                    let top = row == 0 || numbers[row - 1][source] != ink
                    let bottom = row + 1 == numbers.count || numbers[row + 1][source] != ink
                    // Keep adjacent blocks seamless. Extrude only exposed undersides.
                    for line in 0..<(bottom ? 8 : 4) {
                        let color: UInt8 = switch line {
                        case 0 where top: 5
                        case 3 where bottom: 3
                        case 4, 5: 2
                        case 6, 7: 1
                        default: 4
                        }
                        let origin = (y + line) * side + x
                        for offset in 0..<4 { pixels[origin + offset] = color }
                    }
                }
            }
        }

        if let label = caption ?? period {
            let glyphs = label.prefix(5).compactMap { letters[$0] }
            let start = (side - (glyphs.count * 8 - 3)) / 2
            for (i, glyph) in glyphs.enumerated() {
                for (row, bits) in glyph.enumerated() {
                    for col in 0..<5 where bits & (16 >> col) != 0 {
                        pixels[(85 + row) * side + start + i * 8 + col] = 3
                    }
                }
            }
        }
        return pixels
    }

    static func image(_ pixels: [UInt8]) -> CGImage? {
        guard pixels.count == side * side,
              let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: side, space: palette, bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
