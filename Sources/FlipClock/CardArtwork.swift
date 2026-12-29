import AppKit
import CoreText

/// One monochrome texture per tile. All geometry is in a 1000 × 920 design space.
@MainActor
enum CardArtwork {
    static let aspect: CGFloat = 1000 / 920
    private static let gray = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
    private static let digits = NSFont.monospacedDigitSystemFont(ofSize: 600, weight: .bold) as CTFont
    private static let marker = NSFont.systemFont(ofSize: 68, weight: .bold) as CTFont

    static func render(_ text: String, period: String?, pixels: CGSize) -> CGImage? {
        guard pixels.width >= 2, pixels.height >= 2,
            let context = CGContext(
                data: nil, width: Int(pixels.width), height: Int(pixels.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: gray,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        else { return nil }

        context.scaleBy(x: pixels.width / 1000, y: pixels.height / 920)
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 920)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(rect)

        func gradient(_ path: CGPath, _ levels: [CGFloat]) {
            let colors = levels.map { CGColor(colorSpace: gray, components: [$0, 1])! }
            let shading = CGGradient(colorsSpace: gray, colors: colors as CFArray, locations: nil)!
            let box = path.boundingBoxOfPath
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.drawLinearGradient(
                shading, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            context.restoreGState()
        }

        func rounded(_ box: CGRect, radius: CGFloat) -> CGPath {
            CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }

        gradient(rounded(rect, radius: 76), [0.245, 0.105, 0.09])
        let face = rounded(rect.insetBy(dx: 1.5, dy: 2), radius: 75)
        gradient(face, [0.158, 0.119, 0.099])
        gradient(numerals(text), [0.986, 0.955, 0.935])

        if let period {
            let label = CGMutablePath()
            var x: CGFloat = 61
            for glyph in paths(for: period, font: marker) {
                let bounds = glyph.boundingBoxOfPath
                label.addPath(glyph, transform: .init(translationX: x - bounds.minX, y: 811))
                x += bounds.width + 5
            }
            gradient(label, [0.91, 0.84])
        }

        // Shadow above the pivot and a narrow reflection on the lip of the lower leaf.
        context.saveGState()
        context.addPath(face)
        context.clip()
        context.setFillColor(gray: 0, alpha: 0.091)
        context.fill(CGRect(x: 0, y: 460, width: 1000, height: 460))
        let halfGap = max(1, (pixels.height * 0.005).rounded()) * 920 / pixels.height
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 460 - halfGap, width: 1000, height: 2 * halfGap))
        context.setFillColor(gray: 1, alpha: 0.12)
        context.fill(CGRect(x: 0, y: 458 - halfGap, width: 1000, height: 2))
        context.restoreGState()

        for x: CGFloat in [20, 980] {
            let pin = CGRect(x: x - 7, y: 430, width: 14, height: 60)
            gradient(rounded(pin.insetBy(dx: -4, dy: -5), radius: 6), [0.03, 0.015, 0.058])
            gradient(rounded(pin, radius: 3), [0.15, 0.27, 0.16, 0.09])
        }
        return context.makeImage()
    }

    private static func paths(for text: String, font: CTFont) -> [CGPath] {
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
        return glyphs.compactMap { CTFontCreatePathForGlyph(font, $0, nil) }
    }

    private static func numerals(_ text: String) -> CGPath {
        let path = CGMutablePath()
        let glyphs = paths(for: text, font: digits)
        let zero = paths(for: "0", font: digits)[0].boundingBoxOfPath
        let sx = 360 / zero.width
        let sy = 640 / zero.height
        for (index, glyph) in glyphs.enumerated() {
            let center: CGFloat = glyphs.count == 1 ? 500 : (index == 0 ? 295 : 705)
            let box = glyph.boundingBoxOfPath
            let transform = CGAffineTransform(
                a: sx, b: 0, c: 0, d: sy,
                tx: center - box.midX * sx, ty: 460 - zero.midY * sy
            )
            path.addPath(glyph, transform: transform)
        }
        return path
    }
}
