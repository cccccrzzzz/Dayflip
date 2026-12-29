import AppKit
import CoreText

/// One split-flap module, drawn in a 600 × 1000 design space with the pivot at y = 500.
@MainActor
enum DeparturesArtwork {
    private static let figureFont = NSFont.systemFont(
        ofSize: 720, weight: .bold, width: .compressed
    ) as CTFont
    private static let labelFont = NSFont.systemFont(ofSize: 100, weight: .bold, width: .condensed)
    private static let graySpace = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!

    static func draw(_ c: CGContext, text: String, period: String?, caption: String?) {
        c.saveGState()
        defer { c.restoreGState() }

        let bounds = CGRect(x: 0, y: 0, width: 600, height: 1000)
        let scale = max(abs(c.ctm.d), 0.001)
        let halfGap = max(1, (6 * scale).rounded()) / scale
        func rounded(_ box: CGRect, _ radius: CGFloat) -> CGPath {
            CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        }
        func fill(_ box: CGRect, _ gray: CGFloat, _ alpha: CGFloat = 1) {
            c.setFillColor(gray: gray, alpha: alpha)
            c.fill(box)
        }
        func shade(_ box: CGRect, top: CGFloat, bottom: CGFloat) {
            guard let gradient = CGGradient(
                colorSpace: graySpace, colorComponents: [top, 1, bottom, 1], locations: nil, count: 2
            ) else { return }
            c.drawLinearGradient(
                gradient, start: CGPoint(x: box.midX, y: box.maxY),
                end: CGPoint(x: box.midX, y: box.minY), options: []
            )
        }

        fill(bounds, 0)
        c.addPath(rounded(bounds, 25))
        c.clip()
        shade(bounds, top: 0.245, bottom: 0.068)
        c.addPath(rounded(bounds.insetBy(dx: 2, dy: 2), 23))
        c.clip()
        let upper = CGRect(x: 0, y: 500, width: 600, height: 500)
        shade(upper, top: 0.171, bottom: 0.126)
        shade(CGRect(x: 0, y: 0, width: 600, height: 500), top: 0.139, bottom: 0.098)

        drawFigure(text, in: c)
        if let label = caption ?? period, !label.isEmpty {
            CardArtwork.typeset(
                label, font: labelFont, in: CGRect(x: 56, y: 891, width: 488, height: 61),
                gray: 0.80, context: c, tracking: 5
            )
        }

        // Slightly different reflections distinguish the two leaves at rest.
        fill(upper, 0, 0.053)
        fill(CGRect(x: 0, y: 500 - halfGap, width: 600, height: 2 * halfGap), 0)
        fill(CGRect(x: 0, y: 498 - halfGap, width: 600, height: 2), 1, 0.13)

        for x: CGFloat in [18, 582] {
            let axle = CGRect(x: x - 6, y: 472, width: 12, height: 56)
            c.setFillColor(gray: 0.026, alpha: 1)
            c.addPath(rounded(axle.insetBy(dx: -5, dy: -6), 6))
            c.fillPath()
            c.saveGState()
            c.addPath(rounded(axle, 3))
            c.clip()
            shade(axle, top: 0.32, bottom: 0.105)
            fill(CGRect(x: axle.minX, y: 516, width: axle.width, height: 3), 0.4)
            c.restoreGState()
        }
    }

    private static func glyph(_ character: UniChar) -> CGPath? {
        var code = character
        var index: CGGlyph = 0
        guard CTFontGetGlyphsForCharacters(figureFont, &code, &index, 1) else { return nil }
        return CTFontCreatePathForGlyph(figureFont, index, nil)
    }

    private static func drawFigure(_ text: String, in c: CGContext) {
        guard let character = text.utf16.first, let figure = glyph(character),
              let zero = glyph(48)?.boundingBoxOfPath else { return }
        let box = figure.boundingBoxOfPath
        // Use one scale and baseline across modules. A narrow 1 keeps its natural stem.
        let sx = min(392 / zero.width, 437 / box.width)
        let sy = 732 / zero.height
        let center: CGFloat = text == "1" ? 280 : 300
        let placement = CGAffineTransform(
            a: sx, b: 0, c: 0, d: sy, tx: center - box.midX * sx, ty: 500 - zero.midY * sy
        )
        c.saveGState()
        c.concatenate(placement)
        c.setFillColor(gray: 0.946, alpha: 1)
        c.addPath(figure)
        c.fillPath()
        c.restoreGState()
    }
}
