import AppKit
import CoreText

/// One 8-bit grayscale texture per tile. Geometry is in a 1000-unit square.
@MainActor
enum CardArtwork {
    static let cornerFraction: CGFloat = 0.084
    private static let gray = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!
    private static let marker = NSFont.systemFont(ofSize: 103, weight: .bold, width: .condensed) as CTFont

    static func render(_ text: String, period: String?, caption: String? = nil, pixels: CGSize) -> CGImage? {
        guard pixels.width >= 2, pixels.height >= 2,
            let context = CGContext(
                data: nil, width: Int(pixels.width), height: Int(pixels.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: gray,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        else { return nil }

        context.scaleBy(x: pixels.width / 1000, y: pixels.height / 1000)
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(rect)
        let radius = rect.width * cornerFraction
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()

        // The dark stock and the ink both catch a little more light on the lower leaf.
        func shade(_ top: CGFloat, _ bottom: CGFloat) {
            let gradient = CGGradient(
                colorSpace: gray, colorComponents: [top, 1, bottom, 1], locations: nil, count: 2
            )!
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 1000), end: .zero, options: [])
        }
        shade(0.069, 0.052)
        context.saveGState()
        context.addPath(DialDigits.path(for: text))
        context.clip(using: .evenOdd)
        shade(0.875, 0.897)
        context.restoreGState()

        // Variable system fonts can have overlapping contours within a letter.
        if let period {
            context.addPath(labelPath(period))
            context.setFillColor(gray: 0.877, alpha: 1)
            context.fillPath(using: .winding)
        }
        if let caption {
            let path = labelPath(caption, spacing: 19)
            let box = path.boundingBoxOfPath
            context.saveGState()
            context.translateBy(x: 500, y: 940)
            context.scaleBy(x: 0.52, y: 0.52)
            context.translateBy(x: -box.midX, y: -box.midY)
            context.addPath(path)
            context.setFillColor(gray: 0.60, alpha: 1)
            context.fillPath(using: .winding)
            context.restoreGState()
        }

        context.setFillColor(gray: 0, alpha: 0.025)
        context.fill(CGRect(x: 0, y: 500, width: 1000, height: 500))
        let halfGap = max(1, (pixels.height * 0.005).rounded()) * 1000 / pixels.height
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 500 - halfGap, width: 1000, height: 2 * halfGap))
        return context.makeImage()
    }

    private static func labelPath(_ text: String, spacing: CGFloat = 5) -> CGPath {
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(marker, characters, &glyphs, characters.count)
        let label = CGMutablePath()
        var x: CGFloat = 64
        for glyph in glyphs {
            guard let path = CTFontCreatePathForGlyph(marker, glyph, nil) else { continue }
            let box = path.boundingBoxOfPath
            label.addPath(path, transform: .init(translationX: x - box.minX, y: 800))
            x += box.width + spacing
        }
        return label
    }
}
