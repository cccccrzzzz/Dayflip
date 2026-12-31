import AppKit
import CoreText

/// One byte per pixel, including the indexed amber display. Each design is 1000 units tall.
enum CardArtwork {
    private static let gray = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!

    static func render(_ text: String, period: String?, caption: String? = nil,
                       pixels: CGSize, style: ClockStyle = .classic) -> CGImage? {
        guard pixels.width >= 2, pixels.height >= 2,
            let context = CGContext(
                data: nil, width: Int(pixels.width), height: Int(pixels.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: gray,
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        else { return nil }

        let separator = style == .mono && (text == ":" || text == "/")
        let width: CGFloat = separator ? 180 : (style == .departures ? 600 : 1000)
        context.scaleBy(x: pixels.width / width, y: pixels.height / 1000)
        context.setFillColor(gray: style == .mono ? 1 : 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: 1000))
        switch style {
        case .classic:
            drawClassic(context, text: text, period: period, caption: caption, pixels: pixels)
        case .ghost:
            drawGhost(context, text: text, period: period, caption: caption)
        case .departures:
            DeparturesArtwork.draw(context, text: text, period: period, caption: caption)
        case .mono:
            if separator { drawSeparator(context, date: text == "/") }
            else { drawMono(context, text: text, period: period, caption: caption) }
        case .matrix:
            MatrixArtwork.draw(context, text: text, period: period, caption: caption)
        case .studio:
            StudioArtwork.draw(context, text: text, period: period, caption: caption)
        case .pixel:
            return PixelArtwork.image(PixelArtwork.pixels(text: text, period: period, caption: caption))
        case .glass, .braun, .terminal, .nixie, .word, .metro:
            return nil
        }
        guard let image = context.makeImage() else { return nil }
        return style == .matrix ? amberImage(image) : image
    }

    private static func drawClassic(_ context: CGContext, text: String, period: String?,
                                    caption: String?, pixels: CGSize) {
        let rect = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let radius = rect.width * 0.084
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
    }

    private static func drawGhost(_ c: CGContext, text: String, period: String?, caption: String?) {
        c.setFillColor(gray: 0.96, alpha: 1)
        c.addPath(DialDigits.path(for: text))
        c.fillPath(using: .evenOdd)
        if let label = caption ?? period {
            typeset(label, font: .systemFont(ofSize: 60, weight: .medium),
                    in: CGRect(x: 250, y: 19, width: 500, height: 44),
                    gray: 0.68, context: c, tracking: 12)
        }
    }

    private static func drawSeparator(_ c: CGContext, date: Bool) {
        c.setFillColor(gray: 0.09, alpha: 1)
        if date {
            c.move(to: CGPoint(x: 16, y: 240))
            c.addLine(to: CGPoint(x: 37, y: 240))
            c.addLine(to: CGPoint(x: 164, y: 760))
            c.addLine(to: CGPoint(x: 143, y: 760))
            c.closePath()
            c.fillPath()
        } else {
            for y: CGFloat in [360, 640] {
                c.fillEllipse(in: CGRect(x: 68, y: y - 22, width: 44, height: 44))
            }
        }
    }

    private static func drawMono(_ c: CGContext, text: String, period: String?, caption: String?) {
        // A tabular font keeps the baseline and the width of each position constant.
        let font = NSFont.monospacedDigitSystemFont(ofSize: 760, weight: .thin)
        let path = outlines(text, font: font, tracking: -28)
        let box = path.boundingBoxOfPath
        if !box.isEmpty {
            c.saveGState()
            c.translateBy(x: 500 - box.midX, y: 500 - font.capHeight / 2)
            c.setFillColor(gray: 0.09, alpha: 1)
            c.addPath(path)
            c.fillPath()
            c.restoreGState()
        }
        if let label = caption ?? period {
            typeset(label, font: .systemFont(ofSize: 60, weight: .medium),
                    in: CGRect(x: 240, y: 95, width: 520, height: 44),
                    gray: 0.32, context: c, tracking: 12)
        }
    }

    private static let amber: CGColorSpace? = {
        var table = [UInt8]()
        for index in 0...255 {
            let t = Double(index) / 255
            table.append(UInt8(min(255, (t * 330).rounded())))
            table.append(UInt8((pow(t, 1.35) * 191).rounded()))
            table.append(UInt8((pow(t, 4) * 73).rounded()))
        }
        return CGColorSpace(indexedBaseSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                            last: 255, colorTable: table)
    }()

    private static func amberImage(_ image: CGImage) -> CGImage {
        guard let amber, let provider = image.dataProvider else { return image }
        return CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: image.bytesPerRow, space: amber, bitmapInfo: image.bitmapInfo,
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) ?? image
    }

    // CA expands an indexed image the first time it is submitted. Do that once
    // on the drawing task for the manual clock's spare, never on a Space event.
    static func preparedMatrixImage(_ image: CGImage) -> CGImage {
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: format) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    static func typeset(_ text: String, font: NSFont, in box: CGRect,
                        gray: CGFloat, context: CGContext, tracking: CGFloat = 0) {
        let path = outlines(text, font: font, tracking: tracking)
        let ink = path.boundingBoxOfPath
        guard !ink.isEmpty else { return }
        let fit = min(box.width / ink.width, box.height / ink.height)
        context.saveGState()
        context.translateBy(x: box.midX, y: box.midY)
        context.scaleBy(x: fit, y: fit)
        context.translateBy(x: -ink.midX, y: -ink.midY)
        context.addPath(path)
        context.setFillColor(gray: gray, alpha: 1)
        context.fillPath()
        context.restoreGState()
    }

    static func outlines(_ text: String, font: NSFont, tracking: CGFloat) -> CGPath {
        let path = CGMutablePath()
        var x: CGFloat = 0
        for var character in text.utf16 {
            var glyph = CGGlyph()
            guard CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) else { continue }
            if let outline = CTFontCreatePathForGlyph(font, glyph, nil) {
                path.addPath(outline, transform: CGAffineTransform(translationX: x, y: 0))
            }
            // Whitespace has an advance even when there is no ink.
            x += CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, nil, 1) + tracking
        }
        return path
    }

    private static func labelPath(_ text: String, spacing: CGFloat = 5) -> CGPath {
        let marker = NSFont.systemFont(ofSize: 103, weight: .bold, width: .condensed) as CTFont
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
