import AppKit

/// A station sign with local clock time. The route bullets are part of
/// the fixed sign, independent of the changing time and date.
@MainActor
final class MetroFace: DialFace {
    let layer = CALayer()
    private let white = dialColor(0xFAFAF8)
    private let bold = NSFont(name: "HelveticaNeue-Bold", size: 400) ?? .systemFont(ofSize: 400, weight: .bold)
    private let figures = CAShapeLayer()
    private let period = CAShapeLayer()
    private var previous = ""

    private func install() {
        let ink = CGMutablePath()
        ink.addRect(CGRect(x: 50, y: 884, width: 1900, height: 24))
        // Straight-sided diagonal wayfinding arrow.
        ink.move(to: CGPoint(x: 1552, y: 780))
        for (x, y) in [(1948, 780), (1948, 384), (1854, 384), (1854, 619),
                       (1572, 337), (1506, 403), (1788, 685), (1552, 685)] {
            ink.addLine(to: CGPoint(x: x, y: y))
        }
        ink.closeSubpath()
        ink.addPath(DialType.path("Times Sq–42 St", font: bold, tracking: -8,
                                  in: CGRect(x: 50, y: 42, width: 784, height: 136), leftAligned: true))
        DialType.add(ink, color: white, to: layer)

        let bullets: [(String, UInt32)] = [
            ("1", 0xEE352E), ("2", 0xEE352E), ("3", 0xEE352E), ("7", 0xB933AD),
            ("N", 0xFCCC0A), ("Q", 0xFCCC0A), ("R", 0xFCCC0A), ("W", 0xFCCC0A), ("S", 0x808183)
        ]
        for (index, route) in bullets.enumerated() {
            let roundel = CGRect(x: 872 + 121 * index, y: 55, width: 110, height: 110)
            let bullet = CALayer()
            bullet.frame = roundel
            bullet.cornerRadius = 55
            bullet.backgroundColor = dialColor(route.1)
            layer.addSublayer(bullet)
            let letter = DialType.path(route.0, font: bold, in: bullet.bounds.insetBy(dx: 13, dy: 23))
            DialType.add(letter, color: route.1 == 0xFCCC0A ? dialColor(0x090909) : white, to: bullet)
        }
        for face in [figures, period] {
            face.frame = layer.bounds
            face.fillColor = white
            layer.addSublayer(face)
        }
    }

    func update(reading: ClockReading, date: Date?, now: Date, scale: CGFloat, animated: Bool) {
        if figures.superlayer == nil { install() }
        let parts = date.map { StatusDate.monthDay(for: $0) }
        let text = parts.map { "\($0.month)/\($0.day)" } ?? "\(reading.hours):\(reading.minutes)"
        let marker = date == nil ? reading.period : nil
        for face in [figures, period] { face.contentsScale = scale }
        if !animated { figures.removeAnimation(forKey: "arrive") }
        let key = text + (marker ?? "")
        guard key != previous else { return }
        previous = key
        let box = CGRect(x: 48, y: 235, width: marker == nil ? 1360 : 1140, height: 560)
        figures.path = DialType.path(text, font: bold, tracking: 0, in: box, leftAligned: true)
        period.path = marker.map {
            DialType.path($0, font: bold, tracking: -9, in: CGRect(x: 1242, y: 300, width: 174, height: 92))
        }
        if animated {
            let arrive = CASpringAnimation(keyPath: "position.x")
            arrive.fromValue = (figures.presentation()?.position.x ?? figures.position.x) + (date == nil ? 54 : -54)
            arrive.toValue = figures.position.x
            arrive.stiffness = 410
            arrive.damping = 38
            arrive.duration = 0.34
            figures.add(arrive, forKey: "arrive")
        }
    }
}
