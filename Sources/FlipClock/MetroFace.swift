import AppKit

/// Route colors do double duty as the separator. In 12-hour mode the
/// two route bullets carry A/M or P/M without adding another line.
@MainActor
final class MetroFace: DialFace {
    let layer = CALayer()
    private let font = NSFont(name: "HelveticaNeue-Bold", size: 400) ?? .systemFont(ofSize: 400, weight: .bold)
    private let white = dialColor(0xFAFAF8)
    private let bullets = [CALayer(), CALayer()]
    private let slash = CAShapeLayer()
    private var digits = [CAShapeLayer]()
    private var previous = [Character]()

    private func install() {
        for x: CGFloat in [305, 695, 1305, 1695] {
            let digit = CAShapeLayer()
            digit.frame = CGRect(x: x - 195, y: 120, width: 390, height: 560)
            digit.fillColor = white
            layer.addSublayer(digit)
            digits.append(digit)
        }
        for (index, bullet) in bullets.enumerated() {
            bullet.frame = CGRect(x: 928, y: index == 0 ? 460 : 196, width: 144, height: 144)
            bullet.cornerRadius = 72
            bullet.backgroundColor = dialColor(index == 0 ? 0xEE352E : 0xFCCC0A)
            layer.addSublayer(bullet)
            let letter = CAShapeLayer()
            letter.frame = bullet.bounds
            letter.fillColor = index == 0 ? white : dialColor(0x090909)
            bullet.addSublayer(letter)
        }
        slash.frame = CGRect(x: 913, y: 164, width: 174, height: 472)
        slash.fillColor = white
        slash.path = DialType.path("/", font: font, in: slash.bounds)
        layer.addSublayer(slash)
    }

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool) {
        if digits.isEmpty { install() }
        let parts = date.map { StatusDate.monthDay(for: $0) }
        let hours = reading.hours.count == 1 ? "0" + reading.hours : reading.hours
        let text = Array((parts?.month ?? hours) + (parts?.day ?? reading.minutes))
        let period = date == nil ? reading.period.map(Array.init) : nil
        slash.isHidden = date == nil
        slash.contentsScale = scale
        for (index, bullet) in bullets.enumerated() {
            bullet.isHidden = date != nil
            let label = bullet.sublayers?.first as? CAShapeLayer
            label?.contentsScale = scale
            label?.path = period.map {
                DialType.path(String($0[index]), font: font, in: bullet.bounds.insetBy(dx: 24, dy: 32))
            }
        }
        for (index, digit) in digits.enumerated() {
            digit.contentsScale = scale
            if !animated { digit.removeAnimation(forKey: "arrive") }
            guard previous.isEmpty || previous[index] != text[index] else { continue }
            digit.path = DialType.path(String(text[index]), font: font, in: digit.bounds.insetBy(dx: 16, dy: 42))
            if animated && !previous.isEmpty {
                let arrive = CABasicAnimation(keyPath: "position.y")
                arrive.isAdditive = true
                arrive.fromValue = date == nil ? 24 : -24
                arrive.toValue = 0
                arrive.duration = 0.16
                arrive.timingFunction = CAMediaTimingFunction(name: .easeOut)
                digit.add(arrive, forKey: "arrive")
            }
        }
        previous = text
    }
}
