import AppKit

@MainActor
enum MatrixArtwork {
    // Digits 0 through 9, each nine columns wide, separated by a single space.
    private static let rows = [
        "..#####.. ....##... ..#####.. ..#####.. .....###. ######### ..#####.. ######### ..#####.. ..#####..",
        ".#######. ...###... .#######. .#######. .....###. ######### .#######. ######### .#######. .#######.",
        "###...### ..####... ###...### ###...### ....####. ##....... ###...### .......## ###...### ###...###",
        "##.....## .#####... ##.....## ##.....## ....####. ##....... ##.....## .......## ##.....## ##.....##",
        "##.....## ###.##... .......## .......## ...#####. ##....... ##....... ......### ##.....## ##.....##",
        "##.....## ##..##... .......## .......## ...##.##. ##....... ##....... ......##. ##.....## ##.....##",
        "##.....## ....##... ......### ......### ..###.##. ##.####.. ##.####.. .....###. ###...### ##.....##",
        "##.....## ....##... .....###. ...#####. ..##..##. ########. ########. .....##.. .#######. ###...###",
        "##.....## ....##... ....###.. ...#####. .###..##. ###...### ###...### ....###.. .#######. .########",
        "##.....## ....##... ...###... ......### ###...##. .......## ##.....## ....##... ###...### ..####.##",
        "##.....## ....##... ..###.... .......## ######### .......## ##.....## ...###... ##.....## .......##",
        "##.....## ....##... .###..... .......## ######### .......## ##.....## ...##.... ##.....## .......##",
        "##.....## ....##... ###...... ##.....## ......##. ##.....## ##.....## ..###.... ##.....## ##.....##",
        "###...### ....##... ##....... ###...### ......##. ###...### ###...### ..##..... ###...### ###...###",
        ".#######. .######## ######### .#######. ......##. .#######. .#######. ..##..... .#######. .#######.",
        "..#####.. .######## ######### ..#####.. ......##. ..#####.. ..#####.. ..##..... ..#####.. ..#####..",
    ].map { line in line.map { $0 == "#" } }

    static func draw(_ c: CGContext, text: String, period: String?, caption: String?) {
        let digits = text.compactMap(\.wholeNumberValue).filter { $0 < 10 }.prefix(2)
        guard !digits.isEmpty else { return }
        c.saveGState()
        defer { c.restoreGState() }

        let dark = CGMutablePath()
        let rim = CGMutablePath()
        let lamp = CGMutablePath()
        let core = CGMutablePath()
        let pitch: CGFloat = 48
        let columns = 9
        let stride = columns + 2
        let span = (digits.count - 1) * stride + columns - 1
        let left = 500 - CGFloat(span) * pitch / 2
        // The hinge falls in the gap between the two central rows.
        let top = 500 + CGFloat(rows.count - 1) * pitch / 2

        for (index, digit) in digits.enumerated() {
            for (row, mask) in rows.enumerated() {
                let y = top - CGFloat(row) * pitch
                for column in 0..<columns {
                    let x = left + CGFloat(index * stride + column) * pitch
                    let bulb = CGRect(x: x - 19.5, y: y - 19.5, width: 39, height: 39)
                    if mask[digit * (columns + 1) + column] {
                        rim.addEllipse(in: bulb)
                        lamp.addEllipse(in: bulb.insetBy(dx: 2, dy: 2))
                        core.addEllipse(in: bulb.insetBy(dx: 8, dy: 8).offsetBy(dx: 0, dy: 1))
                    } else {
                        dark.addEllipse(in: bulb.insetBy(dx: 1, dy: 1))
                    }
                }
            }
        }

        // One fill per intensity across the entire card.
        func fill(_ path: CGPath, _ gray: CGFloat) {
            c.setFillColor(gray: gray, alpha: 1)
            c.addPath(path)
            c.fillPath()
        }
        fill(dark, 0.08)
        fill(rim, 0.70)
        fill(lamp, 0.91)
        fill(core, 0.99)

        if let label = caption ?? period {
            CardArtwork.typeset(
                label, font: .monospacedSystemFont(ofSize: 56, weight: .semibold),
                in: CGRect(x: 80, y: 32, width: 840, height: 54),
                gray: 0.78, context: c, tracking: 10
            )
        }
    }
}
