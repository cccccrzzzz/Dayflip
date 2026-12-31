import AppKit

/// A printed dial and three narrow moving layers. All geometry is in dial units.
@MainActor
final class BraunFace: DialFace {
    let layer = CALayer()
    private let ink = dialColor(0x1B1C1B)
    private let yellow = dialColor(0xFFBF00)
    private let clock = CALayer()
    private let calendar = CALayer()
    private let hour = CAShapeLayer()
    private let minute = CAShapeLayer()
    private let second = CAShapeLayer()
    private let dateText = CAShapeLayer()
    private var previous: ClockReading?
    private var dateKey: String?

    func update(reading: ClockReading, date: Date?, now: Date, scale: CGFloat, animated: Bool) {
        if clock.superlayer == nil { install() }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let showingDate = date != nil
        if let date { setDate(date) }
        for surface in [layer, clock, calendar] {
            for item in surface.sublayers ?? [] where item.contentsScale != scale {
                item.contentsScale = scale
            }
        }
        for item in [clock, calendar] {
            let opacity: Float = (item === calendar) == showingDate ? 1 : 0
            if animated, !reduced, item.opacity != opacity {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = item.presentation()?.opacity ?? item.opacity
                fade.toValue = opacity
                fade.duration = 0.16
                item.add(fade, forKey: "reveal")
            } else if !animated {
                item.removeAnimation(forKey: "reveal")
            }
            item.opacity = opacity
        }

        let h = (Int(reading.hours) ?? 0) % 12
        let m = Int(reading.minutes) ?? 0
        let step = animated && !reduced && !showingDate && previous.map(reading.follows) == true
        point(hour, ticks: 60 * h + m, count: 720, animated: step)
        point(minute, ticks: m, count: 60, animated: step)
        previous = reading
        second.isHidden = reduced
        if reduced || showingDate {
            second.removeAnimation(forKey: "tick")
        } else {
            tick(from: now)
        }
    }

    private func point(_ hand: CALayer, ticks: Int, count: Int, animated: Bool) {
        let arc = 2 * CGFloat.pi / CGFloat(count)
        let angle = -CGFloat(ticks) * arc
        hand.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        guard animated else { return }
        // Always move clockwise, including the step from :59 to :00.
        let move = CABasicAnimation(keyPath: "transform.rotation.z")
        move.fromValue = angle + arc
        move.toValue = angle
        move.duration = 0.14
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        hand.add(move, forKey: "advance")
    }

    private func tick(from now: Date) {
        let time = now.timeIntervalSinceReferenceDate
        let s = Int(floor(time)) % 60
        point(second, ticks: s, count: 60, animated: false)
        // Core Animation advances a whole minute without waking the process.
        let tick = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tick.values = (0...60).map { -Double(s + $0) * .pi / 30 }
        tick.calculationMode = .discrete
        tick.keyTimes = (0...60).map { NSNumber(value: Double($0) / 60) }
        tick.duration = 60
        tick.repeatCount = .infinity
        tick.beginTime = second.convertTime(CACurrentMediaTime(), from: nil) - (time - floor(time))
        second.add(tick, forKey: "tick")
    }

    private func install() {
        let rim = CAGradientLayer()
        rim.frame = layer.bounds.insetBy(dx: 6, dy: 6)
        rim.cornerRadius = rim.bounds.width / 2
        rim.startPoint = CGPoint(x: 0.35, y: 1)
        rim.endPoint = CGPoint(x: 0.65, y: 0)
        rim.colors = [dialColor(0xFFFEF8), dialColor(0xDAD9D2), dialColor(0xA4A49E)]
        layer.addSublayer(rim)
        let enamel = CALayer()
        enamel.frame = layer.bounds.insetBy(dx: 18, dy: 18)
        enamel.cornerRadius = enamel.bounds.width / 2
        enamel.backgroundColor = dialColor(0xF5F4ED)
        enamel.borderWidth = 2
        enamel.borderColor = dialColor(0xC4C3BA)
        layer.addSublayer(enamel)

        let ticks = CGMutablePath()
        let numerals = CGMutablePath()
        for i in 0..<60 {
            let a = -CGFloat(i) * .pi / 30
            let t = CGAffineTransform(translationX: 500, y: 500).rotated(by: a)
            let major = i.isMultiple(of: 5)
            let width: CGFloat = major ? 9 : 3.5
            let length: CGFloat = major ? 43 : 19
            ticks.addRect(CGRect(x: -width / 2, y: 451 - length, width: width, height: length), transform: t)
            if major {
                let center = CGPoint(x: 0, y: 338).applying(t)
                label(i == 0 ? "12" : String(i / 5), at: center, size: 96, on: numerals)
            }
        }
        DialType.add(ticks, color: ink, to: layer)
        clock.frame = layer.bounds
        layer.addSublayer(clock)
        DialType.add(numerals, color: ink, to: clock)
        hand(hour, width: 35, length: 263, tail: 12, color: ink)
        hand(minute, width: 22, length: 403, tail: 12, color: ink)
        pin(radius: 29, color: ink)
        hand(second, width: 5.5, length: 431, tail: 102, color: yellow)
        pin(radius: 16, color: yellow)
        pin(radius: 6, color: ink)

        calendar.frame = layer.bounds
        calendar.opacity = 0
        layer.addSublayer(calendar)
        DialType.add(CGPath(rect: CGRect(x: 494, y: 363, width: 12, height: 278), transform: nil),
                     color: yellow, to: calendar)
        dateText.frame = layer.bounds
        dateText.fillColor = ink
        calendar.addSublayer(dateText)
    }

    private func hand(_ item: CAShapeLayer, width: CGFloat, length: CGFloat, tail: CGFloat, color: CGColor) {
        item.bounds = CGRect(x: 0, y: 0, width: width, height: length + tail)
        item.position = CGPoint(x: 500, y: 500)
        item.anchorPoint = CGPoint(x: 0.5, y: tail / item.bounds.height)
        item.path = CGPath(rect: item.bounds, transform: nil)
        item.fillColor = color
        item.shadowPath = item.path
        item.shadowOffset = CGSize(width: 0, height: -3)
        item.shadowRadius = 2
        item.shadowOpacity = 0.18
        clock.addSublayer(item)
    }

    private func pin(radius: CGFloat, color: CGColor) {
        let item = CALayer()
        item.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        item.position = CGPoint(x: 500, y: 500)
        item.cornerRadius = radius
        item.backgroundColor = color
        clock.addSublayer(item)
    }

    private func label(_ text: String, at p: CGPoint, size: CGFloat, on path: CGMutablePath,
                       tracking: CGFloat = 0) {
        let font = NSFont(name: "HelveticaNeue-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium)
        let outline = CardArtwork.outlines(text, font: font, tracking: tracking)
        let box = outline.boundingBoxOfPath
        path.addPath(outline, transform: CGAffineTransform(translationX: p.x - box.midX, y: p.y - box.midY))
    }

    private func setDate(_ date: Date) {
        let (month, day) = StatusDate.monthDay(for: date)
        let key = month + day
        guard dateKey != key else { return }
        let path = CGMutablePath()
        for (value, title, x) in [(month, "MONTH", 316.0), (day, "DAY", 684.0)] {
            label(value, at: CGPoint(x: x, y: 546), size: 246, on: path)
            label(title, at: CGPoint(x: x, y: 388), size: 35, on: path, tracking: 6)
        }
        dateText.path = path
        dateKey = key
    }
}
