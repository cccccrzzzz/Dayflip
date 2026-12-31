import AppKit

/// One line of fixed-pitch digits. Core Animation blinks the small caret.
@MainActor
final class TerminalFace: DialFace {
    let layer = CALayer()
    private let phosphor = dialColor(0x70EF9E)
    private let period = CAShapeLayer()
    private let cursor = CALayer()
    private var cells = [CAShapeLayer]()
    private var previous = [Character]()
    private let font = NSFont.monospacedSystemFont(ofSize: 545, weight: .regular)
    private let small = NSFont.monospacedSystemFont(ofSize: 54, weight: .medium)

    private func install() {
        for index in 0..<5 {
            let cell = CAShapeLayer()
            cell.frame = CGRect(x: 76 + CGFloat(index) * 322, y: 100, width: 322, height: 560)
            cell.fillColor = phosphor
            layer.addSublayer(cell)
            cells.append(cell)
        }
        period.frame = CGRect(x: 1710, y: 250, width: 184, height: 78)
        period.fillColor = phosphor
        layer.addSublayer(period)
        cursor.frame = CGRect(x: 1710, y: 183, width: 184, height: 29)
        cursor.backgroundColor = phosphor
        layer.addSublayer(cursor)
    }

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool) {
        if cells.isEmpty { install() }
        let parts = date.map { StatusDate.monthDay(for: $0) }
        let marker = parts == nil ? reading.period : nil
        let text = parts.map { "\($0.month)/\($0.day)" } ?? "\(reading.hours):\(reading.minutes)"
        let glyphs = Array(text.count == 4 ? "0" + text : text)
        period.contentsScale = scale
        period.path = marker.map { DialType.path($0, font: small, in: period.bounds) }
        for (index, glyph) in glyphs.enumerated() {
            let cell = cells[index]
            cell.contentsScale = scale
            if !animated { cell.removeAnimation(forKey: "type") }
            guard previous.isEmpty || previous[index] != glyph else { continue }
            let path = CardArtwork.outlines(String(glyph), font: font, tracking: 0)
            let ink = path.boundingBoxOfPath
            var shift = CGAffineTransform(translationX: cell.bounds.midX - ink.midX,
                                          y: cell.bounds.midY - ink.midY)
            cell.path = path.copy(using: &shift)
            if animated {
                let enter = CABasicAnimation(keyPath: "opacity")
                enter.fromValue = 0.32
                enter.toValue = 1
                enter.beginTime = CACurrentMediaTime() + 0.014 * Double(index)
                enter.duration = 0.075
                enter.fillMode = .backwards
                cell.add(enter, forKey: "type")
            }
        }
        previous = glyphs
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            cursor.removeAnimation(forKey: "blink")
        } else if cursor.animation(forKey: "blink") == nil {
            let blink = CAKeyframeAnimation(keyPath: "opacity")
            blink.calculationMode = .discrete
            blink.values = [1, 0, 1]
            blink.keyTimes = [0, 0.55, 1]
            blink.duration = 1.08
            blink.repeatCount = .infinity
            cursor.add(blink, forKey: "blink")
        }
    }
}
