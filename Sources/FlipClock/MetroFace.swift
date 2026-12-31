import AppKit

/// The route colours group the local weekday, month and day.
@MainActor
final class MetroFace: DialFace {
    let layer = CALayer()
    private let white = dialColor(0xFAFAF8)
    private let bold = NSFont(name: "HelveticaNeue-Bold", size: 400) ?? .systemFont(ofSize: 400, weight: .bold)
    private let figures = CAShapeLayer()
    private let period = CAShapeLayer()
    private var previous = ""
    private var arrivalCleanup: Task<Void, Never>?

    private let caption = CAShapeLayer()
    private var zoneID = ""
    private var zoneOffset: Int?
    private var city: String?
    private(set) var stationText = ""
    private(set) var splitCaption = false

    private(set) var badgeText = ""
    private let bullets = (0..<8).map { _ in CAShapeLayer() }
    private var glyphs: [Character: CGPath] = [:]
    private static let weekdays = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
    private static let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN",
                                 "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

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
        DialType.add(ink, color: white, to: layer)
        caption.frame = layer.bounds
        caption.fillColor = white
        layer.addSublayer(caption)

        for bullet in bullets {
            bullet.bounds = CGRect(x: 0, y: 0, width: 116, height: 116)
            bullet.cornerRadius = 58
            layer.addSublayer(bullet)
        }
        for face in [figures, period] {
            face.frame = layer.bounds
            face.fillColor = white
            layer.addSublayer(face)
        }
    }

    /// Display the system's English exemplar city. Fixed offsets have no city.
    private func updateStation(zone: TimeZone, at instant: Date) {
        let offset = zone.secondsFromGMT(for: instant)
        guard zoneID != zone.identifier || zoneOffset != offset else { return }
        if zoneID != zone.identifier {
            zoneID = zone.identifier
            city = nil
            if zoneID.contains("/"), !zoneID.hasPrefix("Etc/") {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = zone
                formatter.dateFormat = "VVV"
                let name = formatter.string(from: instant)
                if !name.isEmpty && !name.hasPrefix("Unknown") { city = name }
            }
        }
        zoneOffset = offset
        let utc = Self.offsetText(offset)
        stationText = city.map { "\($0)–\(utc)" } ?? utc
        updateCaption(utc: utc)
    }

    private static func offsetText(_ offset: Int) -> String {
        guard offset != 0 else { return "UTC" }
        let hours = abs(offset) / 3600
        let minutes = abs(offset) / 60 % 60
        let suffix = minutes == 0 ? "" : String(format: ":%02d", minutes)
        return "UTC\(offset < 0 ? "−" : "+")\(hours)\(suffix)"
    }

    private func updateCaption(utc: String) {
        func line(_ label: String, y: CGFloat, height: CGFloat) -> CGPath {
            DialType.path(label, font: bold, tracking: -8,
                          in: CGRect(x: 50, y: y, width: 782, height: height), leftAligned: true)
        }
        let label = line(stationText, y: 49, height: 122)
        splitCaption = false
        // Reserve space for a signed offset at UTC, even in winter.
        let measure = utc == "UTC" && city != nil ? line(stationText + "+0", y: 49, height: 122) : label
        if let city, measure.boundingBoxOfPath.height < 68 {
            let stack = CGMutablePath()
            stack.addPath(line(city, y: 110, height: 78))
            stack.addPath(line(utc, y: 36, height: 52))
            caption.path = stack
            splitCaption = true
        } else {
            caption.path = label
        }
    }

    private func updateBullets(for day: DateComponents, showYear: Bool) {
        guard let weekday = day.weekday, let month = day.month,
              let number = day.day, let year = day.year else { return }

        // Keep the weekday anchored as Space replaces the month and day with the year.
        let suffix = showYear ? String(format: "%04d", year)
                              : Self.months[month - 1] + String(format: "%02d", number)
        let text = Self.weekdays[weekday - 1] + suffix
        guard text != badgeText else { return }
        badgeText = text
        let letters = Array(text)
        for (index, bullet) in bullets.enumerated() {
            bullet.isHidden = index >= letters.count
            guard !bullet.isHidden else { continue }
            let letter = letters[index]
            let isDay = !showYear && index >= 6
            let isYellow = index >= 3 && !isDay
            let gap = (index >= 3 ? 32 : 0) + (isDay ? 32 : 0)
            bullet.position = CGPoint(x: 930 + index * 128 + gap, y: 110)
            bullet.backgroundColor = dialColor(index < 3 ? 0xEE352E : isDay ? 0xB933AD : 0xFCCC0A)
            bullet.fillColor = isYellow ? dialColor(0x090909) : white
            if glyphs[letter] == nil {
                glyphs[letter] = DialType.path(String(letter), font: bold,
                                              in: bullet.bounds.insetBy(dx: 14, dy: 25))
            }
            bullet.path = glyphs[letter]
        }
    }

    func update(reading: ClockReading, date: Date?, scale: CGFloat, animated: Bool) {
        if figures.superlayer == nil { install() }
        let instant = date ?? reading.minuteStart
        updateStation(zone: reading.timeZone, at: instant)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = reading.timeZone
        let day = calendar.dateComponents([.year, .month, .day, .weekday], from: instant)
        updateBullets(for: day, showYear: date != nil)
        let text: String
        if date != nil, let month = day.month, let number = day.day {
            text = String(format: "%02d/%02d", month, number)
        } else {
            text = "\(reading.hours):\(reading.minutes)"
        }
        let marker = date == nil ? reading.period : nil
        for face in [figures, period, caption] where face.contentsScale != scale {
            face.contentsScale = scale
        }
        for bullet in bullets where bullet.contentsScale != scale { bullet.contentsScale = scale }
        if !animated {
            arrivalCleanup?.cancel()
            arrivalCleanup = nil
            figures.removeAnimation(forKey: "arrive")
        }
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
            let start = CACurrentMediaTime()
            arrive.beginTime = figures.convertTime(start, from: nil)
            figures.add(arrive, forKey: "arrive")

            // An occluded display can retain an expired spring until it draws again.
            // Clear only the latest arrival; rapid Space reversals supersede older ones.
            arrivalCleanup?.cancel()
            let deadline = start + arrive.duration
            arrivalCleanup = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(max(0, deadline - CACurrentMediaTime()))) }
                catch { return }
                guard !Task.isCancelled else { return }
                self?.figures.removeAnimation(forKey: "arrive")
                self?.arrivalCleanup = nil
            }
        }
    }
}
