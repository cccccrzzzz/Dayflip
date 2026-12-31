import AppKit

/// A shell prompt and a fixed-pitch output row. Only a changed glyph gets
/// a new outline. The block cursor blinks in the compositor.
@MainActor
final class TerminalFace: DialFace {
    let layer = CALayer()
    private let phosphor = dialColor(0x59FF91)
    private let command = CAShapeLayer()
    private let period = CAShapeLayer()
    private let cursor = CALayer()
    private var cells = [CAShapeLayer]()
    private var previous = [Character]()
    private let font = NSFont.monospacedSystemFont(ofSize: 534, weight: .medium)
    private let small = NSFont.monospacedSystemFont(ofSize: 54, weight: .medium)

    private func install() {
        let prompt = CardArtwork.outlines("~ %", font: small, tracking: 0)
        var offset = CGAffineTransform(translationX: 70, y: 620)
        DialType.add(prompt.copy(using: &offset)!, color: phosphor, to: layer)
        command.frame = layer.bounds
        command.fillColor = dialColor(0x55BD79)
        layer.addSublayer(command)

        for index in 0..<5 {
            let cell = CAShapeLayer()
            cell.frame = CGRect(x: 38 + CGFloat(index) * 322, y: 56, width: 322, height: 470)
            cell.fillColor = phosphor
            layer.addSublayer(cell)
            cells.append(cell)
        }
        period.frame = layer.bounds
        period.fillColor = phosphor
        layer.addSublayer(period)
        cursor.frame = CGRect(x: 1702, y: 96, width: 222, height: 385)
        cursor.backgroundColor = phosphor
        layer.addSublayer(cursor)
    }

    func update(reading: ClockReading, date: Date?, now: Date, scale: CGFloat, animated: Bool) {
        if cells.isEmpty { install() }
        let parts = date.map { StatusDate.monthDay(for: $0) }
        let marker = parts == nil ? reading.period : nil
        let text = parts.map { "\($0.month)/\($0.day)" } ?? "\(reading.hours):\(reading.minutes)"
        let glyphs = Array(text.count == 4 ? " " + text : text)
        let format = parts != nil ? "%m/%d" : marker == nil ? "%H:%M" : "\"%l:%M %p\""
        var offset = CGAffineTransform(translationX: 202, y: 620)
        command.path = CardArtwork.outlines("date +\(format)", font: small, tracking: 0).copy(using: &offset)
        period.path = marker.map {
            DialType.path($0, font: small, in: CGRect(x: 1710, y: 545, width: 195, height: 85))
        }
        for (index, glyph) in glyphs.enumerated() {
            let cell = cells[index]
            cell.contentsScale = scale
            if !animated { cell.removeAnimation(forKey: "type") }
            guard previous.isEmpty || previous[index] != glyph else { continue }
            let path = CardArtwork.outlines(String(glyph), font: font, tracking: 0)
            var shift = CGAffineTransform(translationX: 161 - path.boundingBoxOfPath.midX, y: 40)
            cell.path = glyph == " " ? nil : path.copy(using: &shift)
            if animated {
                let enter = CABasicAnimation(keyPath: "opacity")
                enter.fromValue = 0.14
                enter.toValue = 1
                enter.beginTime = CACurrentMediaTime() + 0.022 * Double(index)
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
