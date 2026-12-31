import AppKit

/// Glass and electrodes are fixed. A minute tick only changes the contents
/// of the cathodes that have switched on or off.
@MainActor
final class NixieFace: DialFace {
    let layer = CALayer()
    private let artwork = NixieArtwork.shared()
    private var cathodes: [CALayer] = []
    private let separator = CALayer()
    private var previous: [Character] = []
    private var indicator: String?

    var preparation: Task<Void, Never>? { artwork.preparation }

    func prepare(month: String, day: String) {
        artwork.prepare(digits: Set(month + day))
    }

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool) {
        if cathodes.isEmpty {
            for x: CGFloat in [240, 702, 1298, 1760] {
                let glass = CALayer()
                glass.frame = CGRect(x: x - 220, y: 0, width: 440, height: 800)
                glass.contents = artwork.glass
                layer.addSublayer(glass)
                let cathode = CALayer()
                cathode.frame = CGRect(x: 36, y: 144, width: 368, height: 560)
                glass.addSublayer(cathode)
                cathodes.append(cathode)

                // The screen and reflections physically cross the lit wire.
                let lens = CALayer()
                lens.frame = glass.bounds
                lens.contents = artwork.lens
                glass.addSublayer(lens)
            }
            separator.frame = CGRect(x: 912, y: 174, width: 176, height: 500)
            layer.addSublayer(separator)
        }

        let calendar = date.map { StatusDate.monthDay(for: $0) }
        let hours = reading.hours.count == 1 ? "0" + reading.hours : reading.hours
        let digits = Array((calendar?.month ?? hours) + (calendar?.day ?? reading.minutes))
        let next = date != nil ? "M/D" : (reading.period ?? "")
        if indicator != next {
            separator.contents = artwork.separator(next)
            indicator = next
        }
        for (index, digit) in digits.enumerated() {
            guard previous.isEmpty || digit != previous[index] else { continue }
            let cathode = cathodes[index]
            cathode.removeAllAnimations()
            if animated && !previous.isEmpty {
                let strike = CAKeyframeAnimation(keyPath: "opacity")
                strike.values = [1, 0.28, 1, 0.84, 1]
                strike.keyTimes = [0, 0.28, 0.55, 0.68, 1]
                strike.duration = 0.18
                cathode.add(strike, forKey: "strike")
            }
            cathode.contents = artwork.glow(digit)
        }
        previous = digits
    }
}

/// All screens share the same tube and at most ten small transparent images.
/// The last face to leave this style releases the entire set.
@MainActor
private final class NixieArtwork {
    private static weak var active: NixieArtwork?
    static func shared() -> NixieArtwork {
        if let active { return active }
        let instance = NixieArtwork()
        active = instance
        return instance
    }

    private var lit: [Character: CGImage] = [:]
    private var marks: [String: CGImage] = [:]
    // Exactly two static surfaces for all tubes, even with multiple displays.
    lazy var glass = Self.image(440, 800, scale: 1.25) { Tube($0).drawBack() }
    lazy var lens = Self.image(440, 800, scale: 1.5) { Tube($0).drawFront() }
    private(set) var preparation: Task<Void, Never>?

    /// The first Space press should only exchange textures. Both displays
    /// wait for the same short drawing job when the clock has just opened.
    func prepare(digits: Set<Character>) {
        guard preparation == nil else { return }
        let missing = digits.filter { lit[$0] == nil }
        let needsMark = marks["M/D"] == nil
        guard needsMark || !missing.isEmpty else { return }
        let drawing = Task.detached(priority: .userInitiated) {
            var images = [Character: CGImage]()
            for digit in missing {
                images[digit] = Self.drawGlow(digit)
            }
            return (images, needsMark ? Self.drawMark("M/D") : nil)
        }
        preparation = Task { [weak self] in
            let (digits, mark) = await drawing.value
            self?.lit.merge(digits) { existing, _ in existing }
            if let mark { self?.marks["M/D"] = mark }
            self?.preparation = nil
        }
    }

    nonisolated private static func image(_ width: Int, _ height: Int, scale: CGFloat = 1,
                                          draw: (CGContext) -> Void) -> CGImage? {
        // Match the compositor's BGRA layout when exchanging several digits at once.
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let c = CGContext(data: nil, width: Int(CGFloat(width) * scale),
                                height: Int(CGFloat(height) * scale), bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: format) else { return nil }
        c.scaleBy(x: scale, y: scale)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        draw(c)
        return c.makeImage()
    }

    func glow(_ digit: Character) -> CGImage? {
        if let cached = lit[digit] { return cached }
        let result = Self.drawGlow(digit)
        lit[digit] = result
        return result
    }

    nonisolated private static func drawGlow(_ digit: Character) -> CGImage? {
        image(368, 560) { c in
            c.translateBy(x: 184, y: 280)
            energize(wire(digit), in: c)
        }
    }

    func separator(_ text: String) -> CGImage? {
        if let cached = marks[text] { return cached }
        let result = Self.drawMark(text)
        marks[text] = result
        return result
    }

    nonisolated private static func drawMark(_ text: String) -> CGImage? {
        image(176, 500) { c in
            let wire = CGMutablePath()
            if text == "M/D" {
                wire.move(to: CGPoint(x: 44, y: 133))
                wire.addLine(to: CGPoint(x: 132, y: 367))
            } else {
                for y: CGFloat in [169, 331] {
                    wire.addEllipse(in: CGRect(x: 80, y: y - 8, width: 16, height: 16))
                }
            }
            energize(wire, in: c)
            if !text.isEmpty {
                let label = CardArtwork.outlines(text, font: .monospacedSystemFont(ofSize: 38, weight: .medium),
                                                 tracking: 5)
                c.translateBy(x: 88 - label.boundingBoxOfPath.midX, y: 28 - label.boundingBoxOfPath.midY)
                c.addPath(label)
                c.setFillColor(dialColor(0xED8747))
                c.fillPath()
            }
        }
    }

    nonisolated private static func energize(_ path: CGPath, in c: CGContext) {
        c.saveGState()
        defer { c.restoreGState() }
        func stroke(_ width: CGFloat, _ color: UInt32) {
            c.addPath(path)
            c.setStrokeColor(dialColor(color))
            c.setLineWidth(width)
            c.strokePath()
        }
        c.setShadow(offset: .zero, blur: 56, color: dialColor(0xFF2300))
        stroke(24, 0xF63701)
        c.setShadow(offset: .zero, blur: 22, color: dialColor(0xFF3400))
        stroke(18, 0xFF5306)
        c.setShadow(offset: .zero, blur: 11, color: dialColor(0xFF7100))
        stroke(13, 0xFF8D12)
        c.setShadow(offset: .zero, blur: 5, color: dialColor(0xFFAB24))
        stroke(8, 0xFFCD64)
        stroke(4, 0xFFFAEB)
    }

    /// Static materials in the same coordinates as the envelope. The two
    /// surfaces are baked once so no gradients, shadows or mesh paths need
    /// to be composited individually on a tick.
    private struct Tube {
        let c: CGContext
        let bulb: CGPath
        let space = CGColorSpace(name: CGColorSpace.sRGB)!

        init(_ context: CGContext) {
            c = context
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 55, y: 103))
            p.addQuadCurve(to: CGPoint(x: 20, y: 179), control: CGPoint(x: 20, y: 132))
            p.addLine(to: CGPoint(x: 20, y: 580))
            p.addCurve(to: CGPoint(x: 184, y: 741), control1: CGPoint(x: 20, y: 692), control2: CGPoint(x: 81, y: 728))
            p.addCurve(to: CGPoint(x: 220, y: 775), control1: CGPoint(x: 212, y: 744), control2: CGPoint(x: 207, y: 775))
            p.addCurve(to: CGPoint(x: 256, y: 741), control1: CGPoint(x: 233, y: 775), control2: CGPoint(x: 228, y: 744))
            p.addCurve(to: CGPoint(x: 420, y: 580), control1: CGPoint(x: 359, y: 728), control2: CGPoint(x: 420, y: 692))
            p.addLine(to: CGPoint(x: 420, y: 179))
            p.addQuadCurve(to: CGPoint(x: 385, y: 103), control: CGPoint(x: 420, y: 132))
            p.closeSubpath()
            bulb = p
        }

        func stroke(_ path: CGPath, _ color: UInt32, _ alpha: CGFloat, _ width: CGFloat) {
            c.addPath(path)
            c.setStrokeColor(dialColor(color, alpha: alpha))
            c.setLineWidth(width)
            c.strokePath()
        }

        func band(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ colors: [UInt32],
                  radius: CGFloat = 0, vertical: Bool = false) {
            c.saveGState()
            let rect = CGRect(x: x, y: y, width: w, height: h)
            c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.clip()
            let colors = colors.map { dialColor($0) } as CFArray
            let ramp = CGGradient(colorsSpace: space, colors: colors, locations: nil)!
            let end = vertical ? CGPoint(x: x, y: y + h) : CGPoint(x: x + w, y: y)
            c.drawLinearGradient(ramp, start: rect.origin, end: end, options: [])
            c.restoreGState()
        }

        func light(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ color: UInt32,
                   _ alpha: CGFloat, tilt: CGFloat = 0) {
            c.saveGState()
            c.translateBy(x: x, y: y)
            c.rotate(by: tilt)
            c.scaleBy(x: rx, y: ry)
            c.clip(to: CGRect(x: -1, y: -1, width: 2, height: 2))
            let stops = [alpha, alpha * 0.38, 0].map { dialColor(color, alpha: $0) } as CFArray
            let ramp = CGGradient(colorsSpace: space, colors: stops, locations: nil)!
            c.drawRadialGradient(ramp, startCenter: .zero, startRadius: 0,
                                 endCenter: .zero, endRadius: 1, options: [])
            c.restoreGState()
        }

        func drawBack() {
            c.saveGState()
            c.addPath(bulb)
            c.clip()
            band(20, 100, 400, 680, [0x0F1117, 0x202126, 0x130F0F, 0x190E0D, 0x23100A,
                                      0x1A100D, 0x0D0B0B, 0x221A19, 0x0D0D13])
            light(220, 420, 221, 370, 0xC83700, 0.25)
            light(220, 685, 182, 56, 0xFF4E03, 0.32)
            light(220, 150, 198, 62, 0xFF4800, 0.49)
            light(220, 764, 30, 41, 0xBA754A, 0.68)

            // Leads, mica spacers, retaining clips and the dark cathode stack.
            for x in stride(from: 87, through: 351, by: 33) {
                band(CGFloat(x), 112, 6, 77, [0x4D2413, 0xFFC57C, 0x9F5129, 0x2C150F])
            }
            for x: CGFloat in [62, 367] {
                band(x, 118, 11, 560, [0x140F0D, 0xAA7256, 0xFFE1B1, 0x7F4028, 0x190E0C], radius: 5)
                light(x + 5, 418, 24, 285, 0xF4550E, 0.36)
                for y: CGFloat in [192, 633] {
                    band(x - 3, y, 17, 14, [0x3A2422, 0xCA9875, 0x4B2C20, 0x1D1514], radius: 3)
                }
            }
            for y: CGFloat in [164, 654] {
                band(52, y, 336, 20, [0x0A0604, 0x9F5031, 0x271717, 0x3B231B, 0xA76C49, 0x180C0A],
                     radius: 7, vertical: true)
                light(218, y + 10, 165, 16, 0xFF6A13, 0.46)
                for x: CGFloat in [68, 372] {
                    band(x - 4, y + 6, 8, 8, [0x1B100B, 0xD7B290, 0x29160D], radius: 4, vertical: true)
                }
            }
            c.saveGState()
            c.translateBy(x: 220, y: 424)
            for digit in "0123456789" {
                let wire = NixieArtwork.wire(digit)
                stroke(wire, 0x0A0605, 0.85, 6.5)
                stroke(wire, 0xAE7154, 0.50, 3.6)
                stroke(wire, 0x27150E, 0.85, 2)
            }
            c.restoreGState()
            c.restoreGState()
            socket()
        }

        private func socket() {
            for x in stride(from: 76, through: 346, by: 45) {
                band(CGFloat(x), 18, 16, 48, [0x241815, 0xBE8A5B, 0x674226, 0x130E0B], radius: 5)
            }
            let steel: [UInt32] = [0x0E0D10, 0x322E2C, 0x746158, 0x37302F, 0x302320, 0x191516,
                                    0x100F13, 0x292323, 0x443834, 0x161517, 0x08080A]
            let copper: [UInt32] = [0x1C0F0A, 0x865235, 0xF6C99C, 0xAA643D, 0x5B2C18, 0x351A0F,
                                     0x160F0C, 0x4B2518, 0xC48050, 0x72402A, 0x26130F]
            band(32, 48, 376, 87, steel, radius: 17)
            for y in stride(from: 72, to: 107, by: 4) {
                c.setFillColor(dialColor(0x000000, alpha: 0.56))
                c.fill(CGRect(x: 34, y: y, width: 372, height: 2))
            }
            for y: CGFloat in [56, 107] {
                band(29, y, 382, 13, copper, radius: 5)
                band(33, y + 9, 374, 1.4, [0x724B33, 0xFFE6C1, 0x7C422B, 0x3B2318, 0xF2B476, 0x462315])
                band(34, y, 372, 2.4, [0x190D08, 0x512C1D, 0x130A08, 0x3E2416, 0x130807])
            }
            light(216, 134, 180, 18, 0xFF4D02, 0.34)
            band(46, 133, 348, 2, [0x633721, 0xFFA054, 0xA6430E, 0x8E441D, 0x3D1F12])
        }

        func drawFront() {
            screen()
            c.saveGState()
            c.addPath(bulb)
            c.clip()
            c.clip(to: CGRect(x: 0, y: 135, width: 440, height: 665))
            // Two soft boxes, one tall and narrow and one high on the dome,
            // reflected in the front and back surfaces of the curved glass.
            let left = CGMutablePath()
            left.move(to: CGPoint(x: 43, y: 225))
            left.addCurve(to: CGPoint(x: 47, y: 590), control1: CGPoint(x: 38, y: 286), control2: CGPoint(x: 38, y: 547))
            left.addCurve(to: CGPoint(x: 158, y: 716), control1: CGPoint(x: 50, y: 668), control2: CGPoint(x: 100, y: 697))
            left.addCurve(to: CGPoint(x: 62, y: 591), control1: CGPoint(x: 90, y: 680), control2: CGPoint(x: 68, y: 655))
            left.addQuadCurve(to: CGPoint(x: 43, y: 225), control: CGPoint(x: 44, y: 303))
            c.setFillColor(dialColor(0xDCE7F8, alpha: 0.14))
            c.addPath(left)
            c.fillPath()
            stroke(bulb, 0xC7D3DE, 0.08, 25)
            stroke(bulb, 0xDFB796, 0.21, 8)
            stroke(bulb, 0xFFF4D7, 0.70, 2.5)
            for x: CGFloat in [24, 416] {
                light(x, 400, 22, 285, 0xDF4400, 0.59)
                light(x, 315, 3, 200, 0xFFD398, 0.80)
                light(x, 173, 27, 51, 0xFFE0C9, 0.31)
            }
            light(42, 547, 17, 216, 0xD7EDFF, 0.40)
            light(46, 541, 3, 159, 0xFFFEF8, 0.80)
            light(78, 666, 62, 11, 0xF1F5FF, 0.63, tilt: 0.86)
            light(112, 699, 49, 5, 0xFFFFFF, 0.92, tilt: 0.44)
            light(115, 715, 46, 2.7, 0xD3E8FF, 0.72, tilt: 0.43)
            light(142, 711, 65, 22, 0xB4C0CB, 0.39, tilt: 0.31)
            light(160, 730, 35, 3, 0xFFF1CE, 0.88, tilt: 0.20)
            light(211, 756, 5, 17, 0xFFFFFF, 0.75, tilt: -0.4)
            light(217, 766, 4, 5, 0xFFFFFF, 0.92)
            light(339, 693, 58, 11, 0xFBA063, 0.64, tilt: -0.49)
            light(371, 666, 34, 3, 0xFFE7CB, 0.81, tilt: -0.81)
            light(394, 511, 8, 175, 0xFFD1AA, 0.40)
            light(395, 566, 2.7, 108, 0xFFF8E0, 0.78)
            light(403, 355, 4, 182, 0xD9EAFF, 0.57)
            light(218, 594, 175, 83, 0xFFF1C1, 0.046, tilt: -0.29)
            c.restoreGState()
        }

        private func screen() {
            let mesh = CGMutablePath()
            // Bow the anode around the wire stack. The cells foreshorten
            // at the edges and each shared wall is drawn only once.
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let arc = x / 155
                return CGPoint(x: 220 + 155 * sin(arc), y: y + 5 * (1 - cos(arc)))
            }
            for row in 0...28 {
                for column in -10...10 {
                    let x = CGFloat(column) * 20 + CGFloat(row % 2) * 10
                    let y = 181 + CGFloat(row) * 17.2
                    mesh.move(to: point(x, y + 5.7))
                    mesh.addLine(to: point(x, y - 5.7))
                    mesh.addLine(to: point(x - 10, y - 11.5))
                    mesh.move(to: point(x, y - 5.7))
                    mesh.addLine(to: point(x + 10, y - 11.5))
                }
            }
            c.saveGState()
            // Avoid constructing thousands of round end caps on the fine mesh.
            c.setLineCap(.butt)
            c.setLineJoin(.bevel)
            c.clip(to: CGRect(x: 70, y: 184, width: 300, height: 471))
            stroke(mesh, 0x210C02, 0.215, 1.22)
            c.translateBy(x: -0.2, y: 0.8)
            stroke(mesh, 0xE88F55, 0.235, 0.95)
            c.restoreGState()
        }
    }

    /// Single continuous bent wires, drawn around the centre of the tube.
    nonisolated private static func wire(_ digit: Character) -> CGPath {
        let path = CGMutablePath()
        func start(_ x: CGFloat, _ y: CGFloat) { path.move(to: CGPoint(x: x, y: y)) }
        func line(_ x: CGFloat, _ y: CGFloat) { path.addLine(to: CGPoint(x: x, y: y)) }
        func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
        }
        switch digit {
        case "0":
            path.addRoundedRect(in: CGRect(x: -111, y: -202, width: 222, height: 404),
                                cornerWidth: 111, cornerHeight: 118)
        case "1":
            start(-88, 110); line(11, 200); line(11, -202)
        case "2":
            start(-107, 110); curve(-88, 261, 126, 213, 108, 84)
            curve(101, 6, -50, -66, -111, -201); line(112, -201)
        case "3":
            start(-105, 133); curve(-60, 246, 99, 210, 99, 104)
            curve(99, 46, 58, 11, -20, 11); curve(163, 11, 140, -201, -1, -201)
            curve(-58, -201, -96, -173, -113, -119)
        case "4":
            start(71, -202); line(71, 201); line(-120, -66); line(122, -66)
        case "5":
            start(97, 201); line(-89, 201); line(-105, 17)
            curve(-26, 87, 112, 53, 112, -73); curve(112, -216, -61, -247, -111, -134)
        case "6", "9":
            start(77, 198); curve(-19, 142, -112, 16, -112, -85)
            curve(-112, -240, 111, -240, 111, -85); curve(111, 64, -105, 64, -112, -85)
            if digit == "9" {
                var rotation = CGAffineTransform(rotationAngle: .pi)
                return path.copy(using: &rotation)!
            }
        case "7":
            start(-110, 201); line(110, 201); curve(33, 62, -34, -53, -47, -201)
        case "8":
            start(0, 10); curve(126, 10, 126, 201, 0, 201); curve(-126, 201, -126, 10, 0, 10)
            curve(150, 10, 150, -201, 0, -201); curve(-150, -201, -150, 10, 0, 10)
        default: break
        }
        return path
    }
}
