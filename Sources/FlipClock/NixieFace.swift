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

    private lazy var wires = "0123456789".map { Self.wire($0) }
    private var lit: [Character: CGImage] = [:]
    private var marks: [String: CGImage] = [:]
    lazy var glass = Self.image(440, 800, scale: 1.5) { drawGlass($0) }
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
        c.setShadow(offset: .zero, blur: 50, color: dialColor(0xFD2501))
        stroke(23, 0xFF3200)
        c.setShadow(offset: .zero, blur: 18, color: dialColor(0xFF3F00))
        stroke(19, 0xFF5403)
        c.setShadow(offset: .zero, blur: 8, color: dialColor(0xFF930A))
        stroke(14, 0xFF9C21)
        c.setShadow(offset: .zero, blur: 5, color: dialColor(0xFFBA44))
        stroke(8, 0xFFE19F)
    }

    private func drawGlass(_ c: CGContext) {
        func gradient(_ rect: CGRect, _ colors: [UInt32], radius: CGFloat = 0, vertical: Bool = false) {
            let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            let ramp = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  colors: colors.map { dialColor($0) } as CFArray, locations: nil)!
            c.saveGState()
            c.addPath(path)
            c.clip()
            let end = vertical ? CGPoint(x: rect.minX, y: rect.maxY) : CGPoint(x: rect.maxX, y: rect.minY)
            c.drawLinearGradient(ramp, start: rect.origin, end: end, options: [])
            c.restoreGState()
        }
        func stroke(_ path: CGPath, _ color: UInt32, _ alpha: CGFloat, _ width: CGFloat) {
            c.setStrokeColor(dialColor(color, alpha: alpha))
            c.setLineWidth(width)
            c.addPath(path)
            c.strokePath()
        }
        // The sealed glass nipple, domed shoulder and pinched foot.
        let bulb = CGMutablePath()
        bulb.move(to: CGPoint(x: 55, y: 103))
        bulb.addQuadCurve(to: CGPoint(x: 20, y: 179), control: CGPoint(x: 20, y: 132))
        bulb.addLine(to: CGPoint(x: 20, y: 580))
        bulb.addCurve(to: CGPoint(x: 184, y: 741), control1: CGPoint(x: 20, y: 692), control2: CGPoint(x: 81, y: 728))
        bulb.addCurve(to: CGPoint(x: 220, y: 775), control1: CGPoint(x: 212, y: 744), control2: CGPoint(x: 207, y: 775))
        bulb.addCurve(to: CGPoint(x: 256, y: 741), control1: CGPoint(x: 233, y: 775), control2: CGPoint(x: 228, y: 744))
        bulb.addCurve(to: CGPoint(x: 420, y: 580), control1: CGPoint(x: 359, y: 728), control2: CGPoint(x: 420, y: 692))
        bulb.addLine(to: CGPoint(x: 420, y: 179))
        bulb.addQuadCurve(to: CGPoint(x: 385, y: 103), control: CGPoint(x: 420, y: 132))
        bulb.closeSubpath()
        c.saveGState()
        c.addPath(bulb)
        c.clip()
        gradient(CGRect(x: 20, y: 98, width: 400, height: 680),
                 [0x372320, 0x130F11, 0x21110C, 0x37160A, 0x361406, 0x271108, 0x170E0B, 0x110D0E, 0x3C2520])
        // Top mica disc, steel struts and electrode feedthroughs.
        for x: CGFloat in [66, 374] {
            gradient(CGRect(x: x-4, y: 118, width: 8, height: 550), [0x191516, 0x987054, 0x3E2516, 0x1D1410])
        }
        for y: CGFloat in [165, 656] {
            gradient(CGRect(x: 56, y: y, width: 328, height: 17),
                     [0x251510, 0x855237, 0x37211A, 0x0C0B0A], radius: 6, vertical: true)
        }
        for i in 0..<9 {
            let x = 91 + CGFloat(i) * 32
            gradient(CGRect(x: x, y: 112, width: 6, height: 57), [0x331B10, 0x895638, 0x130F0D])
        }
        // A fine hexagonal anode surrounding the stack of unlit cathodes.
        let mesh = CGMutablePath()
        for row in 0..<30 {
            for column in 0..<15 {
                let x = 74 + CGFloat(column) * 20 + CGFloat(row % 2) * 10
                let y = 184 + CGFloat(row) * 16
                mesh.move(to: CGPoint(x: x, y: y + 5))
                mesh.addLine(to: CGPoint(x: x, y: y - 5))
                mesh.addLine(to: CGPoint(x: x - 10, y: y - 11))
                mesh.move(to: CGPoint(x: x, y: y - 5))
                mesh.addLine(to: CGPoint(x: x + 10, y: y - 11))
            }
        }
        stroke(mesh, 0xD9854D, 0.17, 1.5)
        c.saveGState()
        c.translateBy(x: 220, y: 424)
        for wire in wires {
            stroke(wire, 0x080402, 0.72, 6)
            stroke(wire, 0xBC7048, 0.31, 3)
        }
        c.restoreGState()
        // Long reflected windows on the cylindrical flanks and specular rim.
        let reflection = CGMutablePath()
        reflection.move(to: CGPoint(x: 46, y: 259))
        reflection.addLine(to: CGPoint(x: 46, y: 582))
        reflection.addCurve(to: CGPoint(x: 165, y: 717), control1: CGPoint(x: 46, y: 676), control2: CGPoint(x: 88, y: 697))
        stroke(reflection, 0xFFE8C7, 0.055, 18)
        stroke(reflection, 0xFFF8E6, 0.12, 4)
        let glint = CGMutablePath()
        glint.move(to: CGPoint(x: 394, y: 193))
        glint.addLine(to: CGPoint(x: 394, y: 573))
        glint.addQuadCurve(to: CGPoint(x: 370, y: 663), control: CGPoint(x: 393, y: 631))
        stroke(glint, 0xFFEBD9, 0.13, 7)
        stroke(bulb, 0xFFD2B0, 0.16, 16)
        stroke(bulb, 0xFBF0DD, 0.39, 4)
        c.restoreGState()

        // Brushed metal socket and thin copper retaining rings.
        for i in 0..<7 {
            let x = 76 + CGFloat(i) * 45
            gradient(CGRect(x: x, y: 20, width: 16, height: 52), [0x241815, 0x745037, 0x291A12, 0x100C09], radius: 4)
        }
        let metal: [UInt32] = [0x171516, 0x51443C, 0x272224, 0x191619, 0x121012, 0x0B0B0D, 0x292325, 0x141212]
        gradient(CGRect(x: 32, y: 48, width: 376, height: 87), metal, radius: 17)
        for y: CGFloat in [59, 106] {
            gradient(CGRect(x: 29, y: y, width: 382, height: 11), [0x221914, 0x80543A, 0xCD9269, 0x72422B, 0x422419,
                                                                        0x2E1A13, 0x7D4931, 0x241710], radius: 5)
        }
        for y in stride(from: 75, to: 106, by: 6) {
            c.setFillColor(dialColor(0x000000, alpha: 0.35))
            c.fill(CGRect(x: 34, y: y, width: 372, height: 2))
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
