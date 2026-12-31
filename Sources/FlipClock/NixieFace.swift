import AppKit

/// Four wire numerals and a punctuation mark. Only changed digits light up.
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
            for x: CGFloat in [290, 710, 1290, 1710] {
                let cathode = CALayer()
                cathode.frame = CGRect(x: x - 230, y: 50, width: 460, height: 700)
                layer.addSublayer(cathode)
                cathodes.append(cathode)
            }
            separator.frame = CGRect(x: 860, y: 75, width: 280, height: 650)
            layer.addSublayer(separator)
        }

        let calendar = date.map { StatusDate.monthDay(for: $0) }
        let hours = reading.hours.count == 1 ? "0" + reading.hours : reading.hours
        let digits = Array((calendar?.month ?? hours) + (calendar?.day ?? reading.minutes))
        let next = date != nil ? "/" : (reading.period ?? "")
        if indicator != next {
            separator.contents = artwork.separator(next)
            indicator = next
        }
        for (index, digit) in digits.enumerated() {
            guard previous.isEmpty || digit != previous[index] else { continue }
            let cathode = cathodes[index]
            cathode.removeAllAnimations()
            if animated && !previous.isEmpty {
                let strike = CABasicAnimation(keyPath: "opacity")
                strike.fromValue = 0.68
                strike.toValue = 1
                strike.duration = 0.14
                strike.timingFunction = CAMediaTimingFunction(name: .easeOut)
                cathode.add(strike, forKey: "strike")
            }
            cathode.contents = artwork.glow(digit)
        }
        previous = digits
    }
}

/// All screens share at most ten digit images and four separator images.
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
    private(set) var preparation: Task<Void, Never>?

    /// The first Space press should only exchange textures. Both displays
    /// wait for the same short drawing job when the clock has just opened.
    func prepare(digits: Set<Character>) {
        guard preparation == nil else { return }
        let missing = digits.filter { lit[$0] == nil }
        let needsMark = marks["/"] == nil
        guard needsMark || !missing.isEmpty else { return }
        let drawing = Task.detached(priority: .userInitiated) {
            var images = [Character: CGImage]()
            for digit in missing {
                images[digit] = Self.drawGlow(digit)
            }
            return (images, needsMark ? Self.drawMark("/") : nil)
        }
        preparation = Task { [weak self] in
            let (digits, mark) = await drawing.value
            self?.lit.merge(digits) { existing, _ in existing }
            if let mark { self?.marks["/"] = mark }
            self?.preparation = nil
        }
    }

    nonisolated private static func image(_ width: Int, _ height: Int,
                                          draw: (CGContext) -> Void) -> CGImage? {
        // Match the compositor's BGRA layout when exchanging several digits at once.
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: format) else { return nil }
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
        image(224, 520) { c in
            let wire = CGMutablePath()
            if text == "/" {
                wire.move(to: CGPoint(x: 58, y: 99))
                wire.addLine(to: CGPoint(x: 166, y: 421))
            } else {
                for y: CGFloat in [181, 339] {
                    wire.addEllipse(in: CGRect(x: 106, y: y - 6, width: 12, height: 12))
                }
            }
            energize(wire, in: c)
            if !text.isEmpty && text != "/" {
                let label = CardArtwork.outlines(text, font: .monospacedSystemFont(ofSize: 30, weight: .medium),
                                                 tracking: 5)
                c.translateBy(x: 112 - label.boundingBoxOfPath.midX, y: 68 - label.boundingBoxOfPath.midY)
                c.addPath(label)
                c.setFillColor(dialColor(0xEC8449))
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
        c.setShadow(offset: .zero, blur: 45, color: dialColor(0xFF3603))
        stroke(16, 0xFC3904)
        c.setShadow(offset: .zero, blur: 18, color: dialColor(0xFF3F00))
        stroke(12, 0xFF6107)
        c.setShadow(offset: .zero, blur: 8, color: dialColor(0xFF930A))
        stroke(8, 0xFFA128)
        c.setShadow(offset: .zero, blur: 5, color: dialColor(0xFFBA44))
        stroke(4.5, 0xFFE8B7)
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
