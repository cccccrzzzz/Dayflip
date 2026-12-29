import CoreGraphics

/// Original, condensed numerals for the clock. Outlines use a 400 × 760 em box,
/// y down. Curved forms overshoot the cap line and baseline by 10 units.
enum DialDigits {
    static func path(for text: String) -> CGPath {
        let glyphs = text.compactMap { $0.wholeNumberValue }.map(outline)
        let run = CGMutablePath()
        let ones = text.filter { $0 == "1" }.count
        let gap: CGFloat = ones == 2 ? 86 : (ones == 1 ? 54 : 42)
        let width = glyphs.reduce(CGFloat.zero) { $0 + $1.boundingBoxOfPath.width }
            + (glyphs.count > 1 ? gap : 0)
        // A 1 carries most of its ink on the right. Center the ink, not its flag.
        var x: CGFloat = (1000 - width) / 2
        if ones > 0 {
            x -= glyphs.count == 1 || ones == 2 ? 50 : (text.first == "1" ? 27 : 9)
        }
        for glyph in glyphs {
            let box = glyph.boundingBoxOfPath
            run.addPath(glyph, transform: CGAffineTransform(
                a: 1, b: 0, c: 0, d: -1, tx: x - box.minX, ty: 880
            ))
            x += box.width + gap
        }
        return run
    }

    private static func outline(_ number: Int) -> CGPath {
        let p = CGMutablePath()
        func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
        func curve(_ ax: CGFloat, _ ay: CGFloat, _ bx: CGFloat, _ by: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
        }

        // The straight sides and flattened shoulders keep the counters open at a distance.
        func bowl(_ x: CGFloat, _ y: CGFloat, width: CGFloat, height: CGFloat, shoulder: CGFloat) {
            let m = x + width / 2, r = x + width, b = y + height
            let a = width * 0.34, c = shoulder * 0.68
            move(m, y)
            curve(m + a, y, r, y + shoulder - c, r, y + shoulder)
            line(r, b - shoulder)
            curve(r, b - shoulder + c, m + a, b, m, b)
            curve(m - a, b, x, b - shoulder + c, x, b - shoulder)
            line(x, y + shoulder)
            curve(x, y + shoulder - c, m - a, y, m, y)
            p.closeSubpath()
        }

        switch number {
        case 0:
            bowl(0, 0, width: 404, height: 760, shoulder: 215)
            bowl(136, 109, width: 132, height: 542, shoulder: 96)
        case 1:
            move(0, 110)
            curve(106, 105, 153, 76, 184, 10)
            line(302, 10)
            line(302, 750)
            line(164, 750)
            line(164, 205)
            line(0, 205)
            p.closeSubpath()
        case 2:
            move(4, 248)
            line(4, 208)
            curve(4, 66, 65, 0, 203, 0)
            curve(334, 0, 398, 63, 398, 200)
            curve(398, 309, 366, 362, 274, 467)
            line(126, 636)
            line(398, 636)
            line(398, 750)
            line(0, 750)
            line(0, 644)
            curve(0, 598, 22, 560, 68, 505)
            line(199, 349)
            curve(251, 288, 263, 256, 263, 194)
            curve(263, 133, 244, 109, 201, 109)
            curve(155, 109, 137, 133, 137, 201)
            line(137, 248)
            p.closeSubpath()
        case 3:
            move(5, 224)
            line(5, 186)
            curve(5, 62, 69, 0, 203, 0)
            curve(335, 0, 397, 61, 397, 186)
            line(397, 215)
            curve(397, 300, 363, 346, 301, 365)
            curve(373, 383, 406, 436, 406, 527)
            line(406, 559)
            curve(406, 697, 343, 760, 203, 760)
            curve(64, 760, 0, 698, 0, 558)
            line(0, 517)
            line(133, 517)
            line(133, 566)
            curve(133, 626, 152, 652, 202, 652)
            curve(251, 652, 269, 627, 269, 560)
            line(269, 512)
            curve(269, 447, 246, 422, 181, 422)
            line(129, 422)
            line(129, 316)
            line(182, 316)
            curve(238, 316, 262, 290, 262, 234)
            line(262, 188)
            curve(262, 131, 244, 108, 201, 108)
            curve(157, 108, 137, 131, 137, 188)
            line(137, 224)
            p.closeSubpath()
        case 4:
            move(0, 464)
            line(178, 10)
            line(360, 10)
            line(360, 480)
            line(422, 480)
            line(422, 590)
            line(360, 590)
            line(360, 750)
            line(231, 750)
            line(231, 590)
            line(0, 590)
            p.closeSubpath()
            move(107, 480)
            line(235, 480)
            line(235, 135)
            p.closeSubpath()
        case 5:
            move(14, 10)
            line(379, 10)
            line(379, 126)
            line(129, 126)
            line(122, 302)
            curve(147, 270, 184, 249, 244, 249)
            curve(346, 249, 399, 306, 399, 439)
            line(399, 553)
            curve(399, 696, 336, 760, 198, 760)
            curve(60, 760, 0, 699, 0, 565)
            line(0, 522)
            line(132, 522)
            line(132, 567)
            curve(132, 628, 151, 652, 198, 652)
            curve(246, 652, 264, 627, 264, 562)
            line(264, 447)
            curve(264, 381, 246, 356, 198, 356)
            curve(156, 356, 137, 379, 130, 415)
            line(0, 415)
            p.closeSubpath()
        case 6:
            move(400, 183)
            line(400, 197)
            line(271, 197)
            line(271, 187)
            curve(271, 129, 252, 106, 207, 106)
            curve(154, 106, 136, 139, 136, 226)
            line(136, 302)
            curve(163, 270, 200, 252, 254, 252)
            curve(354, 252, 406, 311, 406, 447)
            line(406, 545)
            curve(406, 695, 342, 760, 202, 760)
            curve(63, 760, 0, 695, 0, 545)
            line(0, 235)
            curve(0, 70, 64, 0, 207, 0)
            curve(343, 0, 400, 65, 400, 183)
            p.closeSubpath()
            bowl(136, 354, width: 134, height: 299, shoulder: 97)
        case 7:
            move(0, 10)
            line(390, 10)
            line(390, 120)
            curve(285, 316, 224, 524, 215, 750)
            line(69, 750)
            curve(79, 539, 146, 316, 255, 128)
            line(0, 128)
            p.closeSubpath()
        case 8:
            move(202, 0)
            curve(336, 0, 395, 63, 395, 188)
            line(395, 220)
            curve(395, 298, 363, 343, 312, 365)
            curve(373, 391, 405, 435, 405, 524)
            line(405, 563)
            curve(405, 698, 343, 760, 202, 760)
            curve(61, 760, 0, 698, 0, 563)
            line(0, 524)
            curve(0, 435, 32, 391, 93, 365)
            curve(42, 343, 10, 298, 10, 220)
            line(10, 188)
            curve(10, 63, 68, 0, 202, 0)
            p.closeSubpath()
            bowl(140, 105, width: 125, height: 210, shoulder: 82)
            bowl(134, 418, width: 137, height: 237, shoulder: 88)
        case 9:
            p.addPath(outline(6), transform: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 406, ty: 760))
        default:
            break
        }
        return p
    }
}
